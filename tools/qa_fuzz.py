#!/usr/bin/env python3
"""QA Fase 9: fuzzing/estrés de la sim espejo con órdenes aleatorias
legales e invariantes comprobados periódicamente.

Cobertura por defecto:
- Partidas libres en los 3 tamaños del juego (24x18, 40x30, 64x48)
  con varias semillas y densidades/oleadas de game.gd.
- Las 6 regiones de campaña con su semilla/config reales.
- Cada partida: miles de ticks con órdenes aleatorias LEGALES
  (revelar casillas deducidas seguras o adivinar solo con protección
  de emboscada, banderas, construir en celdas válidas según
  placement_reason, demoler/mejorar/reparar, recolectar, cazar,
  entrenar, reclutar, mover/atacar/patrullar/parar unidades, cartas,
  draft, entrar/salir de mazmorra y órdenes interiores). Las órdenes
  que la sim rechaza con motivo cuentan como legales intentadas; lo
  que no debe pasar nunca es una excepción o un invariante roto.

Invariantes (cada N ticks y al final):
1. Números del buscaminas exactos: numbers[i] = peligros en las 8
   adyacentes, para todo i.
2. Recursos: 0 <= amounts[r]; amounts[r] <= capacidad salvo la
   regla documentada de capacidad que baja (perder almacén conserva
   lo almacenado): se comprueba amounts[r] <= max(capacidad,
   máximo histórico observado tras una bajada) y que add() nunca
   supera la capacidad vigente (vía bank.space).
3. Población <= límite (pop_cap) contando colas.
4. Sin tareas duplicadas incompatibles: un trabajador en como
   máximo una tarea, assigned_worker_ids sin duplicados y coherente
   con worker.task_id, asignados <= max_workers, una sola tarea
   gather por depósito y una sola build/repair/work_at por edificio.
5. Entidades dentro del mapa: posiciones en milésimas y celdas de
   trabajadores/unidades/enemigos/criaturas/proyectiles en rango;
   unidades en mazmorra dentro del interior.
6. Edificios sin solapar: celdas distintas, estado OCCUPIED, y el
   centro de mando único si existe.
7. Vida coherente: 0 <= hp <= hp_max en todo lo vivo; muertos hp=0.
8. Guardado ida y vuelta (save_reference) en puntos aleatorios:
   sim -> documento -> texto -> sim cargada; snapshot idéntico tras
   cargar y tras seguir K ticks en ambas copias.
9. Determinismo: snapshot reproducible no se exige entre partidas
   (órdenes aleatorias con semilla propia registrada).

Toda violación se reporta con semilla, tamaño/región, tick y la
semilla del RNG de órdenes para reproducirla:
  python3 tools/qa_fuzz.py --seed N --size 40x30 (etc.)

Uso: python3 tools/qa_fuzz.py [--quick] [--json]
     [--seed N --size WxH | --region ID] [--ticks N]
Código de salida 0 si no hay violaciones ni excepciones.
"""
import argparse
import json
import os
import random
import sys
import time
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tests", "reference"))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from campaign_reference import LEVELS, LEVEL_ORDER, CampaignState
from minesweeper_reference import GameStatus, TileState
from save_reference import document_to_text, sim_from_text, \
    sim_to_document
from qa_playthrough import build_campaign_sim, build_free_sim, cheb

BUILDING_IDS = ("house", "warehouse", "farm", "mine", "barracks",
                "defensive_tower", "wall", "gate", "workshop",
                "smithy", "watchtower")
UNIT_IDS = ("guerrero", "arquero", "explorador", "lancero",
            "caballeria", "mago")


class Violation(Exception):
    pass


def check_invariants(sim, context, state):
    """Devuelve nº de invariantes comprobados; Violation si rompe."""
    checks = 0
    width, height = sim.world.width, sim.world.height
    count = width * height

    def fail(message):
        raise Violation("%s tick=%d: %s" % (context, sim.tick_count,
                                            message))

    # 1. Números exactos.
    grid = sim.grid
    for idx in range(count):
        expected = sum(1 for n in grid.neighbor_indices(idx)
                       if grid.is_danger(n))
        if grid.numbers[idx] != expected:
            fail("número inexacto en %d: %d != %d"
                 % (idx, grid.numbers[idx], expected))
        checks += 1
    # Peligros coherentes con el contador del juego.
    dangers = sum(1 for i in range(count) if grid.is_danger(i))
    if dangers != sim.game.danger_count:
        fail("danger_count %d != peligros reales %d"
             % (sim.game.danger_count, dangers))
    checks += 1
    # 2. Recursos.
    cap = sim.bank.capacity
    if cap < state.get("last_capacity", cap):
        # Bajada de capacidad: lo almacenado se conserva (regla).
        state["over_cap_allowance"] = max(
            state.get("over_cap_allowance", 0),
            max(sim.bank.amounts[1:7]))
    state["last_capacity"] = cap
    allowance = max(cap, state.get("over_cap_allowance", 0))
    for resource in range(1, 7):
        amount = sim.bank.amounts[resource]
        if amount < 0:
            fail("recurso %d negativo: %d" % (resource, amount))
        if amount > allowance:
            fail("recurso %d=%d sobre capacidad %d sin regla"
                 % (resource, amount, cap))
        if sim.bank.space(resource) != max(0, cap - amount):
            fail("space() incoherente en recurso %d" % resource)
        checks += 3
    # 3. Población <= límite, salvo la regla de perder vivienda:
    # si el límite baja (casa/centro destruido) nadie es expulsado,
    # pero no se puede crecer por encima del nuevo límite.
    if sim.pop_cap < state.get("last_pop_cap", sim.pop_cap):
        state["pop_allowance"] = max(
            state.get("pop_allowance", 0), sim.population)
    state["last_pop_cap"] = sim.pop_cap
    pop_limit = max(sim.pop_cap, state.get("pop_allowance", 0))
    if sim.population > pop_limit:
        fail("población %d > límite %d" % (sim.population, pop_limit))
    checks += 1
    # 4. Tareas.
    seen_workers = {}
    gather_cells = Counter()
    building_tasks = Counter()
    for task in sim.tasks.values():
        if len(task.assigned_worker_ids) != \
                len(set(task.assigned_worker_ids)):
            fail("tarea %d con trabajadores duplicados" % task.task_id)
        if len(task.assigned_worker_ids) > task.max_workers:
            fail("tarea %d sobre su máximo" % task.task_id)
        checks += 2
        for worker_id in task.assigned_worker_ids:
            if worker_id in seen_workers:
                fail("trabajador %d en dos tareas (%d y %d)"
                     % (worker_id, seen_workers[worker_id],
                        task.task_id))
            seen_workers[worker_id] = task.task_id
            worker = sim.workers.get(worker_id)
            if worker is None or worker.task_id != task.task_id:
                fail("asignación incoherente tarea %d trabajador %d"
                     % (task.task_id, worker_id))
            checks += 2
        if task.kind == "gather":
            gather_cells[task.target_cell] += 1
        if task.kind in ("build", "repair", "work_at"):
            building_tasks[(task.kind, task.building_instance_id)] += 1
    for cell, n in gather_cells.items():
        if n > 1:
            fail("depósito %d con %d tareas gather" % (cell, n))
        checks += 1
    for key, n in building_tasks.items():
        if n > 1:
            fail("edificio %s con %d tareas %s" % (key[1], n, key[0]))
        checks += 1
    for worker in sim.workers.values():
        if worker.alive and worker.task_id >= 0 \
                and worker.task_id not in sim.tasks:
            fail("trabajador %d apunta a tarea inexistente %d"
                 % (worker.worker_id, worker.task_id))
        checks += 1
    # 5/7. Entidades en mapa y vida coherente.
    def check_entity(entity, label, max_x, max_y, cell_limit):
        nonlocal checks
        if not (0 <= entity.pos_milli_x < max_x * 1000
                and 0 <= entity.pos_milli_y < max_y * 1000):
            fail("%s fuera del mapa en (%d,%d)"
                 % (label, entity.pos_milli_x, entity.pos_milli_y))
        if not 0 <= entity.cell_idx < cell_limit:
            fail("%s con celda fuera del mapa: %d"
                 % (label, entity.cell_idx))
        checks += 2

    for worker in sim.workers.values():
        check_entity(worker, "trabajador %d" % worker.worker_id,
                     width, height, count)
        if worker.alive and not 0 < worker.hp <= 30:
            fail("trabajador vivo con hp %d" % worker.hp)
        if not worker.alive and worker.hp != 0:
            fail("trabajador muerto con hp %d" % worker.hp)
        checks += 2
    for unit in sim.units.values():
        if not unit.in_dungeon:
            check_entity(unit, "unidad %d" % unit.unit_id,
                         width, height, count)
        if unit.alive and not 0 < unit.hp <= unit.hp_max:
            fail("unidad viva con hp %d/%d" % (unit.hp, unit.hp_max))
        if not unit.alive and unit.hp != 0:
            fail("unidad muerta con hp %d" % unit.hp)
        checks += 2
    for enemy in sim.enemies.values():
        check_entity(enemy, "enemigo %d" % enemy.enemy_id,
                     width, height, count)
        if enemy.alive and not 0 < enemy.hp <= enemy.hp_max:
            fail("enemigo vivo con hp %d/%d" % (enemy.hp, enemy.hp_max))
        checks += 2
    for creature in sim.creatures.values():
        check_entity(creature, "criatura %d" % creature.creature_id,
                     width, height, count)
        checks += 1
    for projectile in sim.projectiles.values():
        if projectile.alive:
            check_entity(projectile, "proyectil %d"
                         % projectile.projectile_id,
                         width, height, count)
    if sim.active_expedition is not None:
        interior = sim.active_dungeon.ensure_interior()
        for unit_id, ustate in \
                sim.active_expedition.unit_states.items():
            check_entity(ustate, "unidad mazmorra %d" % unit_id,
                         interior.width, interior.height,
                         interior.width * interior.height)
    # 6. Edificios sin solapar.
    cells = [b.cell for b in sim.buildings.values()]
    if len(cells) != len(set(cells)):
        fail("edificios solapados: %s" % (cells,))
    checks += 1
    centers = [b for b in sim.buildings.values()
               if b.building_id == "command_center"]
    if len(centers) > 1:
        fail("más de un centro de mando")
    checks += 1
    for building in sim.buildings.values():
        if not 0 <= building.cell < count:
            fail("edificio fuera del mapa")
        if grid.states[building.cell] != TileState.OCCUPIED:
            fail("edificio %d sin estado OCCUPIED (estado %s)"
                 % (building.instance_id, grid.states[building.cell]))
        if building.is_built and not 0 < building.hp <= building.hp_max:
            fail("edificio en pie con hp %d/%d"
                 % (building.hp, building.hp_max))
        checks += 3
    # Números de trampa de mazmorras generadas: exactos.
    for dungeon in sim.dungeons.values():
        if dungeon.interior is None:
            continue
        interior = dungeon.interior
        for idx in range(interior.width * interior.height):
            if not interior.floor[idx]:
                continue
            x, y = interior.coords(idx)
            expected = 0
            for trap in interior.traps.values():
                if not trap.active:
                    continue
                tx, ty = interior.coords(trap.cell)
                if max(abs(tx - x), abs(ty - y)) == 1:
                    expected += 1
            if interior.trap_number(idx) != expected:
                fail("número de trampa inexacto en mazmorra %d celda %d"
                     % (dungeon.dungeon_id, idx))
            checks += 1
    # Mano/mazo de cartas coherentes.
    if len(sim.hand) > 5:
        fail("mano con %d cartas" % len(sim.hand))
    checks += 1
    return checks


def save_roundtrip(sim, context, follow_ticks=120):
    """Guardar->cargar = snapshot idéntico, y seguir K ticks en la
    original y en la cargada produce el mismo snapshot."""
    text = document_to_text(sim_to_document(sim, 0, sim.world.seed, 0))
    loaded, _presentation = sim_from_text(text)
    if loaded.snapshot() != sim.snapshot():
        raise Violation("%s tick=%d: snapshot tras cargar difiere"
                        % (context, sim.tick_count))
    for _ in range(follow_ticks):
        sim.tick()
        loaded.tick()
    if loaded.snapshot() != sim.snapshot():
        raise Violation(
            "%s tick=%d: snapshot tras seguir %d ticks difiere"
            % (context, sim.tick_count, follow_ticks))
    return len(text)


class RandomPlayer:
    """Órdenes aleatorias legales con RNG propio sembrado."""

    def __init__(self, sim, rng):
        self.sim = sim
        self.rng = rng
        self.orders = Counter()
        self.rejected = Counter()

    def record(self, kind, result):
        self.orders[kind] += 1
        if isinstance(result, tuple) and result and not result[0]:
            self.rejected["%s:%s" % (kind, result[1])] += 1

    def safe_reveal_candidates(self):
        """Ocultas deducidas seguras por una restricción (need=0) y
        peligros deducidos para banderas; sin mirar contenidos."""
        sim, grid = self.sim, self.sim.grid
        safe, danger = set(), set()
        for idx in range(grid.width * grid.height):
            if grid.states[idx] != TileState.REVEALED:
                continue
            hidden = [n for n in grid.neighbor_indices(idx)
                      if grid.states[n] == TileState.HIDDEN]
            if not hidden:
                continue
            flagged = sum(1 for n in grid.neighbor_indices(idx)
                          if grid.states[n] == TileState.FLAGGED)
            need = grid.numbers[idx] - flagged
            if need <= 0:
                safe.update(hidden)
            elif need >= len(hidden):
                danger.update(hidden)
        return sorted(safe - danger), sorted(danger - safe)

    def try_random_build(self, building_id):
        sim, rng = self.sim, self.rng
        count = sim.world.width * sim.world.height
        revealed = [i for i in range(count)
                    if sim.grid.states[i] == TileState.REVEALED
                    and not sim.world.resources[i]]
        rng.shuffle(revealed)
        for cell in revealed[:60]:
            if sim.placement_reason(building_id, cell) == "":
                self.record("build",
                            sim.place_building(building_id, cell))
                return True
        self.orders["build_no_cell"] += 1
        return False

    def step(self):
        sim, rng = self.sim, self.rng
        width, height = sim.world.width, sim.world.height
        count = width * height
        action = rng.random()
        if action < 0.16:
            safe, danger = self.safe_reveal_candidates()
            roll = rng.random()
            if danger and roll < 0.35:
                cell = rng.choice(danger)
                if sim.game.toggle_flag(cell):
                    sim.note_flag_placed()
                self.orders["flag"] += 1
            elif safe:
                cell = rng.choice(safe)
                self.record("reveal_safe", sim.reveal_cell(cell))
            elif sim.exterior_units and rng.random() < 0.5:
                # Adivinanza protegida: oculta junto a ejército.
                unit = rng.choice(sim.exterior_units)
                radius = 5 if unit.type_id == "explorador" else 3
                hidden = [i for i in range(count)
                          if sim.grid.states[i] == TileState.HIDDEN
                          and cheb(i, unit.cell_idx, width) <= radius]
                if hidden:
                    self.record("reveal_guess",
                                sim.reveal_cell(rng.choice(hidden)))
        elif action < 0.30:
            # Sesgo a lo básico para que el azar llegue a tener
            # cuartel/ejército y cubra combate y mazmorras; sigue
            # siendo aleatorio y legal.
            has_barracks = any(
                b.building_id == "barracks"
                for b in sim.buildings.values())
            has_house = any(b.building_id == "house" and b.is_built
                            for b in sim.buildings.values())
            if not has_house:
                building_id = "house"
            elif not has_barracks and rng.random() < 0.75:
                building_id = "barracks"
            else:
                building_id = rng.choice(
                    ("house", "farm", "warehouse",
                     "defensive_tower") + BUILDING_IDS)
            self.try_random_build(building_id)
        elif action < 0.38:
            deposits = [i for i in range(count)
                        if sim.world.resources[i]
                        and sim.world.resource_amounts[i] > 0
                        and sim.grid.states[i] == TileState.REVEALED]
            if deposits:
                self.record("gather",
                            sim.order_gather(rng.choice(deposits)))
        elif action < 0.44:
            self.record("train_worker", sim.order_train_worker())
        elif action < 0.56:
            barracks = [b for b in sim.buildings.values()
                        if b.building_id == "barracks" and b.is_built]
            if barracks:
                self.record("recruit", sim.order_recruit(
                    rng.choice(barracks).instance_id,
                    rng.choice(UNIT_IDS)))
            else:
                # Sin cuartel, intentar levantarlo en vez de perder
                # la orden: si no, el azar nunca recluta y combate/
                # mazmorra quedan sin fuzzing (medido: 0 reclutas).
                self.orders["recruit_no_barracks"] += 1
                has_house = any(
                    b.building_id == "house" and b.is_built
                    for b in sim.buildings.values())
                self.try_random_build(
                    "barracks" if has_house else "house")
        elif action < 0.68:
            units = sim.exterior_units
            if units:
                chosen = rng.sample(
                    units, min(len(units), rng.randint(1, 6)))
                ids = [u.unit_id for u in chosen]
                roll = rng.random()
                enemies = sim.alive_enemies
                if enemies and roll < 0.45:
                    self.record("units_attack", sim.order_units_attack(
                        ids, rng.choice(enemies).enemy_id))
                elif roll < 0.65:
                    cell = rng.randrange(count)
                    self.record("units_attack_move",
                                sim.order_units_attack_move(ids, cell))
                elif roll < 0.8:
                    cell = rng.randrange(count)
                    self.record("units_move",
                                sim.order_units_move(ids, cell))
                elif roll < 0.9:
                    self.record("units_hold", sim.order_units_hold(ids))
                else:
                    cell = rng.randrange(count)
                    self.record("units_patrol",
                                sim.order_units_patrol(ids, cell))
        elif action < 0.73:
            creatures = sim.alive_creatures
            if creatures and rng.random() < 0.7:
                self.record("hunt", sim.order_hunt(
                    rng.choice(creatures).creature_id))
            else:
                cell = rng.randrange(count)
                self.record("hunt_zone", sim.order_hunt_zone(cell))
        elif action < 0.79:
            if sim.active_draft is not None:
                options = sim.active_draft["options"]
                discard = rng.choice(sim.hand) \
                    if len(sim.hand) >= 5 and sim.hand else None
                self.record("choose_card", sim.choose_card(
                    rng.choice(options), discard))
            elif sim.hand:
                card_id = rng.choice(sim.hand)
                self.record("play_card", sim.play_card(
                    card_id, rng.randrange(count)))
        elif action < 0.85:
            buildings = [b for b in sim.buildings.values()
                         if b.building_id != "command_center"]
            if buildings:
                building = rng.choice(buildings)
                roll = rng.random()
                if roll < 0.4:
                    self.record("upgrade", sim.order_upgrade(
                        building.instance_id))
                elif roll < 0.7:
                    self.record("repair", sim.order_repair(
                        building.instance_id))
                elif roll < 0.85:
                    self.record("build_priority", sim.order_build(
                        building.instance_id))
                else:
                    self.record("demolish", sim.demolish_building(
                        building.instance_id))
        elif action < 0.92:
            self.dungeon_action()
        else:
            workers = [w for w in sim.workers.values() if w.alive]
            if workers:
                worker = rng.choice(workers)
                if rng.random() < 0.5:
                    self.record("worker_move", sim.order_move(
                        worker.worker_id, rng.randrange(count)))
                else:
                    self.record("worker_stop",
                                sim.order_stop_worker(worker.worker_id))

    def dungeon_action(self):
        sim, rng = self.sim, self.rng
        if sim.active_expedition is not None:
            info = sim.active_dungeon_info()
            unit_ids = [uid for uid in sim.active_expedition.unit_ids
                        if sim.units[uid].alive]
            if not unit_ids or info is None:
                return
            roll = rng.random()
            if info["enemies"] and roll < 0.5:
                self.record("dungeon_attack", sim.order_dungeon_attack(
                    unit_ids,
                    rng.choice(info["enemies"])["enemy_id"]))
            elif roll < 0.75:
                floor = [i for i in range(info["width"] * info["height"])
                         if info["floor"][i] and info["visible"][i]]
                if floor:
                    self.record("dungeon_move",
                                sim.order_dungeon_move(
                                    unit_ids, rng.choice(floor)))
            elif roll < 0.9:
                self.record("dungeon_hold",
                            sim.order_dungeon_hold(unit_ids))
            else:
                self.record("dungeon_retreat",
                            sim.order_dungeon_retreat(unit_ids))
            return
        discovered = [d for d in sim.dungeons.values()
                      if sim.registry.is_discovered(d.cell)
                      and not d.cleared]
        units = sim.exterior_units
        if not discovered or len(units) < 3:
            self.orders["dungeon_none"] += 1
            return
        dungeon = rng.choice(discovered)
        party = rng.sample(units, min(6, len(units)))
        width = sim.world.width
        near = [u for u in party
                if cheb(u.cell_idx, dungeon.cell, width) <= 2]
        if len(near) < len(party):
            # Acercarse a la entrada (celda transitable cercana).
            target = None
            for radius in range(3):
                cells = [i for i in range(width * sim.world.height)
                         if cheb(i, dungeon.cell, width) <= radius
                         and sim._transitable(i)]
                if cells:
                    target = rng.choice(cells)
                    break
            if target is not None:
                self.record("dungeon_approach",
                            sim.order_units_attack_move(
                                [u.unit_id for u in party], target))
            return
        self.record("dungeon_enter", sim.order_enter_dungeon(
            dungeon.dungeon_id, [u.unit_id for u in party]))


def run_game(sim, label, order_seed, ticks, check_every=250,
             save_points=2):
    rng = random.Random(order_seed)
    player = RandomPlayer(sim, rng)
    state = {}
    checks = 0
    saves = 0
    save_bytes = 0
    # Puntos tempranos: con órdenes aleatorias el centro suele
    # caer hacia el tick 4000 y un punto tardío nunca llegaba
    # (solo 7/30 guardados en la primera pasada completa).
    save_at = sorted(rng.randrange(500, 2500)
                     for _ in range(save_points)) if ticks > 1000 else []
    started = time.time()
    outcome = "ticks_completados"
    tick = 0
    while tick < ticks:
        # Una orden aleatoria cada ~20 ticks (2 s de juego).
        if tick % 20 == 0:
            player.step()
        sim.tick()
        tick += 1
        if sim.settlement_defeated:
            outcome = "centro_destruido"
            break
        if sim.game.status == GameStatus.LOST:
            outcome = "peligro_revelado"
            break
        if sim.campaign_outcome:
            outcome = "campana_" + sim.campaign_outcome
            break
        if tick % check_every == 0:
            checks += check_invariants(sim, label, state)
        if save_at and tick >= save_at[0]:
            save_at.pop(0)
            save_bytes += save_roundtrip(sim, label)
            saves += 1
            tick = sim.tick_count  # el ida-y-vuelta avanzó la sim
    checks += check_invariants(sim, label, state)
    return {
        "label": label,
        "order_seed": order_seed,
        "ticks": sim.tick_count,
        "outcome": outcome,
        "invariant_checks": checks,
        "save_roundtrips": saves,
        "save_bytes": save_bytes,
        "orders": dict(player.orders),
        "rejected": dict(player.rejected.most_common(8)),
        "waves_cleared": sim.waves_cleared_count,
        "dungeons_cleared": sim.dungeons_cleared_count,
        "units_alive": len(sim.alive_units),
        "workers_alive": sum(1 for w in sim.workers.values()
                             if w.alive),
        "wall_seconds": round(time.time() - started, 1),
    }


def default_plan(quick=False):
    """(label, builder, ticks) por defecto."""
    plan = []
    sizes = [(24, 18, 0.12, 80), (40, 30, 0.14, 100),
             (64, 48, 0.15, 130)]
    seeds = [11, 20261223, 777] if not quick else [11]
    for width, height, density, wave in sizes:
        for seed in seeds:
            plan.append((
                "libre %dx%d semilla %d" % (width, height, seed),
                (lambda s=seed, w=width, h=height, d=density, wp=wave:
                 build_free_sim(s, w, h, d, wp)),
                6000 if quick else 12000))
    for level_id in LEVEL_ORDER:
        plan.append((
            "campaña %s" % LEVELS[level_id]["name"],
            (lambda lid=level_id:
             build_campaign_sim(lid, CampaignState())),
            6000 if quick else 12000))
    return plan


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--seed", type=int)
    parser.add_argument("--size", default="40x30")
    parser.add_argument("--region", choices=list(LEVEL_ORDER))
    parser.add_argument("--ticks", type=int)
    args = parser.parse_args(argv)

    if args.region:
        plan = [("campaña %s" % LEVELS[args.region]["name"],
                 lambda: build_campaign_sim(args.region,
                                            CampaignState()),
                 args.ticks or 12000)]
    elif args.seed is not None:
        width, height = (int(x) for x in args.size.split("x"))
        density = {(24, 18): (0.12, 80), (40, 30): (0.14, 100),
                   (64, 48): (0.15, 130)}.get((width, height),
                                              (0.14, 100))
        plan = [("libre %dx%d semilla %d" % (width, height, args.seed),
                 lambda: build_free_sim(args.seed, width, height,
                                        density[0], density[1]),
                 args.ticks or 12000)]
    else:
        plan = default_plan(args.quick)
        if args.ticks:
            plan = [(label, builder, args.ticks)
                    for label, builder, _t in plan]

    results, violations = [], []
    for index, (label, builder, ticks) in enumerate(plan):
        order_seed = 900001 + index * 7919
        try:
            sim = builder()
            row = run_game(sim, label, order_seed, ticks)
            results.append(row)
            if not args.json:
                print("%-38s %-18s ticks %6d  invariantes %7d  "
                      "guardados %d  oleadas %d mazm %d  (%.1fs)" % (
                          label, row["outcome"], row["ticks"],
                          row["invariant_checks"],
                          row["save_roundtrips"],
                          row["waves_cleared"],
                          row["dungeons_cleared"],
                          row["wall_seconds"]))
        except Violation as error:
            violations.append(str(error))
            print("VIOLACIÓN en %s (semilla órdenes %d): %s"
                  % (label, order_seed, error))
        except Exception as error:  # excepción = fallo del fuzzing
            import traceback
            traceback.print_exc()
            violations.append("%s: %r" % (label, error))
            print("EXCEPCIÓN en %s (semilla órdenes %d): %r"
                  % (label, order_seed, error))
    total_ticks = sum(r["ticks"] for r in results)
    total_checks = sum(r["invariant_checks"] for r in results)
    total_saves = sum(r["save_roundtrips"] for r in results)
    total_orders = sum(sum(r["orders"].values()) for r in results)
    if args.json:
        print(json.dumps({"results": results,
                          "violations": violations},
                         ensure_ascii=False, indent=1))
    print("FUZZING: %d partidas, %d ticks, %d órdenes, %d "
          "invariantes, %d guardados ida-y-vuelta, %d violaciones"
          % (len(results), total_ticks, total_orders, total_checks,
             total_saves, len(violations)),
          file=sys.stderr if args.json else sys.stdout)
    return 0 if not violations and results else 1


if __name__ == "__main__":
    raise SystemExit(main())
