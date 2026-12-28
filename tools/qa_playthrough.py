#!/usr/bin/env python3
"""QA Fase 9: partidas completas simuladas con un jugador guionizado.

Juega la campaña entera (regiones I->VI, llevando reliquias/cartas y
recompensa como hace el juego) y una partida libre larga (Estándar
40x30) hasta derrotar a Vorath, usando SOLO la API pública de la sim
espejo (tests/reference/): reveal_cell, toggle_flag, place_building,
order_gather/hunt/recruit/train_worker, order_units_*, play_card,
choose_card, order_enter_dungeon y órdenes de mazmorra. Nada de
spawn_* de depuración ni lectura de peligros ocultos: la deducción
usa solo números revelados y banderas propias.

Jugador razonable documentado (heurísticas):
- Ritmo humano: decide cada 10 ticks (1 s de juego) y hace como
  máximo 3 clics de revelar/bandera por segundo; el resto de órdenes
  (construir/reclutar/cartas) también salen de esa decisión de 1 s.
  Sin este ritmo el guion revelaría el mapa entero en el tick 0.
- Buscaminas: deducción exacta de una restricción y de subconjuntos
  (si A c B, B-A tiene need(B)-need(A) peligros). Marca peligros
  deducidos y revela seguras deducidas, primero las cercanas al
  centro. Si no hay deducción y hace falta explorar (objetivo de
  revelado o mazmorra sin descubrir), usa Paso de Niebla/Juicio si
  los tiene; si no, revela la oculta fronteriza de menor riesgo
  estimado (need/ocultas de sus restricciones) solo con ejército en
  radio de emboscada (3, explorador 5) para que un fallo sea
  emboscada y no derrota. Nunca adivina sin protección.
- Economía: auto-asignación activada (defecto del juego); órdenes
  de recolección prioritarias solo para recursos escasos (hierro,
  oro, cristal, alimento) por debajo de objetivo; caza fauna
  pacífica cercana si falta alimento/cristal; entrena trabajadores
  hasta el objetivo del perfil si hay población y comida.
- Construcción por necesidad: casa si falta población, cuartel
  (prerrequisito casa), granja, almacén si hay presión de capacidad
  (o mejora de almacén/casa, que cuesta lo mismo que otra nueva en
  nivel 1->2), mina junto a hierro, taller, herrería, atalaya hacia
  lo inexplorado, torres defensivas en anillo del centro, segundo
  cuartel si el ejército objetivo es grande (colas en paralelo).
  No levanta murallas/puertas: defiende con ejército+torres (la
  colocación de murallas es trabajo del fuzzing).
- Ejército: mezcla táctica por déficit contra la composición del
  perfil (guerreros/lanceros delante, arqueros/magos detrás,
  1 explorador); recluta en todos los cuarteles con cola <3.
- Combate: defiende junto al centro enfocando al enemigo más
  cercano al centro; ataca campamentos solo con ventaja de potencia
  >=1.3x y sin oleada inminente; mazmorra solo con 6 unidades y
  potencia suficiente para su nivel, sin oleada inminente, se retira
  si la vida media cae <35 %; esquiva el golpe telegrafiado de
  Vorath/guardián y el aliento de Vharok saliendo del círculo;
  contra Vharok en vuelo solo arqueros/magos (el cuerpo a cuerpo
  espera junto al centro o limpia llamadas), en tierra todos.
- Cartas: juega las útiles según contexto (curación si falta vida,
  daño si hay grupo, economía si falta recurso, filo/muro en
  combate serio, revelado si falta explorar) y elige draft por
  preferencia táctica.

Limitación honesta: un guion no es un humano. Deduce sin errores y
reacciona cada segundo exacto, pero no improvisa ni usa murallas;
si fracasa, primero se sospecha del guion y solo después del
balance (ver docs/qa-fase9-playthrough.md).

Uso: python3 tools/qa_playthrough.py [--json] [--only REGION]
     [--free-seed N] [--max-ticks N]
Salida: tabla por región + partida libre; código 0 si campaña y
partida libre se completan, 1 en caso contrario.
"""
import argparse
import json
import os
import sys
import time
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tests", "reference"))

from campaign_reference import LEVELS, LEVEL_ORDER, CampaignState
from combat_reference import UNIT_CATALOG, wave_composition
from minesweeper_reference import GameStatus, MinesweeperGame, TileState
from progression_reference import CARD_CATALOG
from settlement_reference import BUILDING_CATALOG, SettlementSim, adjacent8
from world_reference import (
    Biome, DiscoveryRegistry, ResourceType, generate_match,
)

WOOD, STONE, IRON, GOLD, FOOD, CRYSTAL = (
    ResourceType.WOOD, ResourceType.STONE, ResourceType.IRON,
    ResourceType.GOLD, ResourceType.FOOD, ResourceType.CRYSTAL)
RES_NAMES = {1: "madera", 2: "piedra", 3: "hierro", 4: "oro",
             5: "alimento", 6: "cristal"}
DECISION_TICKS = 10          # 1 decisión por segundo de juego
CLICKS_PER_DECISION = 3      # revelar/bandera: ritmo humano
MELEE = ("guerrero", "explorador", "lancero", "caballeria")
RANGED = ("arquero", "mago")
DRAFT_PREFERENCE = (
    "juicio_del_velo", "corazon_del_reino", "filo_consagrado",
    "lluvia_de_flechas", "muro_de_sombras", "vendaje_de_campo",
    "cosecha_negra", "veta_menor", "paso_de_niebla",
    "manos_incansables", "marcha_de_ceniza", "reparacion_urgente")
DISCARD_PREFERENCE = (
    "reparacion_urgente", "marcha_de_ceniza", "paso_de_niebla",
    "manos_incansables", "veta_menor", "cosecha_negra")


def cheb(a, b, width):
    return max(abs(a % width - b % width), abs(a // width - b // width))


def campaign_config(level_id, state):
    """Mismo config que construye game.gd / test_campaign_reference."""
    level = LEVELS[level_id]
    bonus = dict(level["start_bonus"])
    for resource, amount in state.pending_bonus.items():
        bonus[resource] = bonus.get(resource, 0) + amount
    return {
        "level_id": level_id,
        "campaign_state": state,
        "allowed_buildings": list(level["allowed_buildings"]),
        "allowed_units": list(level["allowed_units"]),
        "dungeon_count": level["dungeon_count"],
        "fauna_cap_bonus": level["fauna_cap_bonus"],
        "first_wave_tick": level["first_wave_tick"],
        "wave_interval_ticks": level["wave_interval_ticks"],
        "camp_first_tick": level["camp_first_tick"],
        "camp_interval_ticks": level["camp_interval_ticks"],
        "dragon_tick": level["dragon_tick"],
        "dragon_reveal_percent": level["dragon_reveal_percent"],
        "start_bonus": bonus,
    }


def build_campaign_sim(level_id, state):
    level = LEVELS[level_id]
    match = generate_match(
        level["width"], level["height"], level["seed"],
        level["density_percent"] / 100.0, level["bias"])
    assert match is not None, level_id
    game = MinesweeperGame.from_prebuilt(
        match.grid, match.danger_count, match.world.seed)
    registry = DiscoveryRegistry(match.world)
    registry.register_revealed(game.reveal(match.world.start_cell))
    return SettlementSim(
        match.world, match.grid, game, registry,
        level["wave_percent"], campaign_config(level_id, state))


def build_free_sim(seed, width=40, height=30, density=0.14,
                   wave_percent=100):
    """Partida libre Estándar: mismos parámetros que game.gd."""
    match = generate_match(width, height, seed, density)
    assert match is not None, seed
    game = MinesweeperGame.from_prebuilt(
        match.grid, match.danger_count, match.world.seed)
    registry = DiscoveryRegistry(match.world)
    registry.register_revealed(game.reveal(match.world.start_cell))
    return SettlementSim(match.world, match.grid, game, registry,
                         wave_percent)


# ------------------------------------------------------------ perfiles
# workers/army: objetivos de planificación (no trampas: se pagan y
# se entrenan en la sim). composition: pesos de la mezcla.
PROFILES = {
    "vigilia_nace": dict(workers=6, army=6, reveal_goal=80,
                         composition={"guerrero": 3, "arquero": 3},
                         towers=0, barracks=1, dungeon=False,
                         camp=False, max_ticks=14400),
    "bosque_ceniza": dict(workers=8, army=10, reveal_goal=60,
                          composition={"guerrero": 3, "arquero": 3,
                                       "lancero": 3, "explorador": 1},
                          towers=0, barracks=1, dungeon=False,
                          camp=False, max_ticks=21600),
    "pantano_velo": dict(workers=9, army=13, reveal_goal=55,
                         composition={"guerrero": 3, "arquero": 4,
                                      "lancero": 3, "caballeria": 2,
                                      "explorador": 1},
                         towers=2, barracks=1, dungeon=True,
                         camp=False, max_ticks=32400),
    "marca_piedra": dict(workers=10, army=16, reveal_goal=50,
                         composition={"guerrero": 3, "arquero": 4,
                                      "lancero": 4, "mago": 2,
                                      "caballeria": 2, "explorador": 1},
                         towers=2, barracks=2, dungeon=True,
                         camp=True, max_ticks=32400),
    "nieve_vigilia": dict(workers=11, army=18, reveal_goal=45,
                          composition={"guerrero": 3, "arquero": 5,
                                       "lancero": 4, "mago": 3,
                                       "caballeria": 2, "explorador": 1},
                          towers=3, barracks=2, dungeon=True,
                          camp=True, max_ticks=43200),
    # VI es una carrera con madera escasa (desierto): ejército
    # eficiente en población/madera y nada de edificios secundarios.
    "corona_ceniza": dict(workers=9, army=17, reveal_goal=45,
                          composition={"guerrero": 2, "arquero": 6,
                                       "lancero": 4, "mago": 2,
                                       "caballeria": 2, "explorador": 1},
                          towers=0, barracks=2, dungeon=False,
                          camp=False, max_ticks=21600,
                          skip=("farm", "mine", "workshop", "smithy",
                                "watchtower", "warehouse")),
    "libre": dict(workers=11, army=20, reveal_goal=55,
                  composition={"guerrero": 3, "arquero": 5,
                               "lancero": 4, "mago": 3,
                               "caballeria": 4, "explorador": 1},
                  towers=3, barracks=2, dungeon=True,
                  camp=True, max_ticks=54000),
}


class ScriptedPlayer:
    def __init__(self, sim, profile, label):
        self.sim = sim
        self.profile = profile
        self.label = label
        self.stats = Counter()
        self.safe_queue = []
        self.danger_queue = []
        self.deduce_at = 0
        self.deposit_cache_at = -1
        self.deposits = []
        self.last_focus_tick = -100
        self.last_focus_target = -1
        self.dungeon_attempts = Counter()
        self.dungeon_cooldown_until = 0
        self.camp_cooldown_until = 0
        self.guess_cooldown_until = 0
        self.rally_cell = None
        self.notes = []
        self.build_cooldown = {}
        self.expedition_goal = None  # (dungeon_id, cell, until)
        self.expedition_since = None  # (dungeon_id, tick)
        self.reveal_target_cache = (0, -1, None)
        self.breach_cooldown_until = 0
        self.breach_target = -1

    # ------------------------------------------------ utilidades
    @property
    def center(self):
        building = self.sim.command_center
        return building.cell if building else self.sim.world.start_cell

    def bank(self, resource):
        return self.sim.bank.amount(resource)

    def buildings(self, building_id=None, built=None):
        result = [b for b in self.sim.buildings.values()
                  if building_id is None or b.building_id == building_id]
        if built is not None:
            result = [b for b in result if b.is_built == built]
        return result

    def army(self):
        return self.sim.exterior_units

    def army_power(self, units=None):
        """Potencia bruta aprox: suma daño/enfriamiento (por tick)."""
        units = self.army() if units is None else units
        return sum(UNIT_CATALOG[u.type_id]["damage"]
                   / UNIT_CATALOG[u.type_id]["cooldown_ticks"]
                   for u in units)

    def wave_imminent(self, margin=900):
        sim = self.sim
        return sim.active_wave_index > 0 or \
            sim.tick_count >= sim.next_wave_tick - margin

    def drain_events(self):
        for event in self.sim.events:
            kind = event[0]
            self.stats["ev_" + str(kind)] += 1
            if kind == "ambush":
                self.stats["ambushes"] += 1
            elif kind == "unit_died":
                self.stats["unit_deaths"] += 1
            elif kind == "worker_died":
                self.stats["worker_deaths"] += 1
            elif kind == "enemy_died":
                self.stats["enemy_deaths"] += 1
            elif kind == "building_destroyed":
                self.stats["buildings_destroyed"] += 1
            elif kind == "dragon_breath_telegraphed":
                self.stats["breath_telegraphs"] += 1
            elif kind == "dragon_breath":
                self.stats["breaths"] += 1
        self.sim.events.clear()

    # ------------------------------------------------ buscaminas
    def deduce(self):
        """Seguras/peligros deducidos solo de números y banderas."""
        sim = self.sim
        grid = sim.grid
        constraints = []
        frontier = set()
        for idx in range(grid.width * grid.height):
            if grid.states[idx] != TileState.REVEALED:
                continue
            hidden = []
            flagged = 0
            for n in grid.neighbor_indices(idx):
                if grid.states[n] == TileState.HIDDEN:
                    hidden.append(n)
                elif grid.states[n] == TileState.FLAGGED:
                    flagged += 1
            if hidden:
                constraints.append((frozenset(hidden),
                                    grid.numbers[idx] - flagged))
                frontier.update(hidden)
        safe, danger = set(), set()
        for hidden, need in constraints:
            if need <= 0:
                safe |= hidden
            elif need >= len(hidden):
                danger |= hidden
        # Subconjuntos: A c B => B-A contiene need(B)-need(A).
        by_size = sorted(constraints, key=lambda c: len(c[0]))
        for i, (h1, n1) in enumerate(by_size):
            for h2, n2 in by_size[i + 1:]:
                if len(h2) == len(h1) or not h1 < h2:
                    continue
                diff, dn = h2 - h1, n2 - n1
                if dn <= 0:
                    safe |= diff
                elif dn >= len(diff):
                    danger |= diff
        safe -= danger
        danger -= safe
        center, width = self.center, sim.world.width
        self.safe_queue = sorted(
            (c for c in safe if grid.states[c] == TileState.HIDDEN),
            key=lambda c: (cheb(c, center, width), c))
        self.danger_queue = sorted(
            (c for c in danger if grid.states[c] == TileState.HIDDEN),
            key=lambda c: (cheb(c, center, width), c))
        self._frontier = frontier
        self._constraints = constraints

    def explore_needed(self):
        sim = self.sim
        if sim.reveal_percent() < self.profile["reveal_goal"]:
            return True
        if self.profile["dungeon"] and not self.discovered_dungeons(
                only_uncleared=True):
            return True
        return False

    def discovered_dungeons(self, only_uncleared=False):
        result = []
        for dungeon in self.sim.dungeons.values():
            if only_uncleared and dungeon.cleared:
                continue
            if self.sim.registry.is_discovered(dungeon.cell):
                result.append(dungeon)
        return sorted(result, key=lambda d: (d.level, d.dungeon_id))

    def minesweeper_step(self):
        sim = self.sim
        if sim.game.status != GameStatus.PLAYING:
            return
        if sim.game.status == GameStatus.PLAYING and \
                sim.tick_count >= self.deduce_at:
            self.deduce()
            self.deduce_at = sim.tick_count + 50
        clicks = CLICKS_PER_DECISION
        # Región VI: revelar el 50 % despierta a Vharok antes de
        # tiempo (la intro lo avisa). Hasta tener ejército o estar
        # cerca del tick de llegada, parar 5 puntos antes (un flood
        # puede saltar varios puntos de golpe).
        dragon_guard = sim.dragon_tick > 0 and not sim.dragon_spawned \
            and sim.tick_count < sim.dragon_tick - 600 \
            and len(self.army()) < 16 \
            and sim.reveal_percent() >= sim.dragon_reveal_percent - 5
        # Banderas primero si sobran peligros deducidos cerca.
        while clicks > 0 and self.danger_queue:
            cell = self.danger_queue.pop(0)
            if sim.grid.states[cell] == TileState.HIDDEN:
                if sim.game.toggle_flag(cell):
                    sim.note_flag_placed()
                    self.stats["flags"] += 1
                    clicks -= 1
        while clicks > 0 and self.safe_queue and not dragon_guard:
            cell = self.safe_queue.pop(0)
            if sim.grid.states[cell] != TileState.HIDDEN:
                continue
            ok, _why, result = sim.reveal_cell(cell)
            clicks -= 1
            self.stats["reveals"] += 1
            if result in ("ambush", "lost"):
                self.stats["deduction_failures"] += 1
                self.notes.append(
                    "tick %d: revelado deducido -> %s (¡error del "
                    "guion o de la sim!)" % (sim.tick_count, result))
            if not ok:
                break
        if clicks <= 0 or dragon_guard or not self.explore_needed():
            return
        # Sin deducción: carta de revelado o adivinanza protegida.
        if self.try_reveal_card():
            return
        if sim.tick_count < self.guess_cooldown_until:
            return
        self.guess_frontier()

    def try_reveal_card(self):
        sim = self.sim
        for card_id in ("paso_de_niebla", "juicio_del_velo"):
            if card_id not in sim.hand:
                continue
            entry = CARD_CATALOG[card_id]
            if not sim.bank.can_afford(entry["cost"]):
                continue
            if card_id == "juicio_del_velo" and not sim.alive_enemies:
                continue  # guardar el Juicio para combate
            target = self.best_reveal_target(entry["reveal_radius"])
            if target is None:
                continue
            ok, _ = sim.play_card(card_id, target)
            if ok:
                self.stats["cards_played"] += 1
                self.deduce_at = 0
                return True
        return False

    def best_reveal_target(self, radius):
        sim = self.sim
        cached_tick, cached_radius, cached = self.reveal_target_cache
        if cached_radius == radius and \
                sim.tick_count - cached_tick < 300:
            return cached
        width, height = sim.world.width, sim.world.height
        center = self.center
        best, best_key = None, None
        for idx in range(width * height):
            if sim.grid.states[idx] != TileState.HIDDEN:
                continue
            if cheb(idx, center, width) > 14:
                continue
            hidden = 0
            cx, cy = idx % width, idx // width
            for y in range(max(0, cy - radius),
                           min(height, cy + radius + 1)):
                for x in range(max(0, cx - radius),
                               min(width, cx + radius + 1)):
                    if sim.grid.states[y * width + x] == \
                            TileState.HIDDEN:
                        hidden += 1
            key = (hidden, -cheb(idx, center, width))
            if best_key is None or key > best_key:
                best, best_key = idx, key
        result = best if best_key and best_key[0] >= 6 else None
        self.reveal_target_cache = (sim.tick_count, radius, result)
        return result

    def guess_frontier(self):
        """Adivina la fronteriza de menor riesgo SOLO con protección
        de emboscada; sin ejército espera (un humano paciente)."""
        sim = self.sim
        if not hasattr(self, "_constraints"):
            self.deduce()
        risk = {}
        for hidden, need in self._constraints:
            if not hidden:
                continue
            estimate = max(0, need) / len(hidden)
            for cell in hidden:
                risk[cell] = max(risk.get(cell, 0.0), estimate)
        if not risk:
            return
        width = sim.world.width
        protectors = []
        for unit in self.army():
            radius = 5 if unit.type_id == "explorador" else 3
            if sim.has_relic("manto_de_niebla"):
                radius += 2
            protectors.append((unit.cell_idx, radius))
        if not protectors:
            return
        candidates = [
            (risk[cell], cheb(cell, self.center, width), cell)
            for cell in risk
            if sim.grid.states[cell] == TileState.HIDDEN
            and any(cheb(cell, ucell, width) <= radius
                    for ucell, radius in protectors)]
        if not candidates:
            # Acercar el ejército a la frontera de menor riesgo.
            cell = min(risk, key=lambda c: (risk[c], c))
            self.move_army_toward(cell)
            self.guess_cooldown_until = sim.tick_count + 200
            return
        candidates.sort()
        cell = candidates[0][2]
        ok, _why, result = sim.reveal_cell(cell)
        self.stats["guesses"] += 1
        if result == "ambush":
            self.stats["guess_ambushes"] += 1
        elif result == "lost":
            self.stats["guess_lost"] += 1
        self.deduce_at = 0
        self.guess_cooldown_until = sim.tick_count + 100

    def move_army_toward(self, cell):
        """Attack-move a una casilla transitable cercana a `cell`."""
        sim = self.sim
        units = [u.unit_id for u in self.army()]
        if not units:
            return False
        target = self.nearest_transitable(cell, max_radius=4)
        if target is None:
            return False
        ok, _ = sim.order_units_attack_move(units, target)
        return ok

    def nearest_transitable(self, cell, max_radius=6):
        sim = self.sim
        width, height = sim.world.width, sim.world.height
        cx, cy = cell % width, cell // width
        best = None
        for radius in range(max_radius + 1):
            for y in range(max(0, cy - radius),
                           min(height, cy + radius + 1)):
                for x in range(max(0, cx - radius),
                               min(width, cx + radius + 1)):
                    idx = y * width + x
                    if sim._transitable(idx):
                        key = (max(abs(x - cx), abs(y - cy)), idx)
                        if best is None or key < best[0]:
                            best = (key, idx)
            if best is not None:
                return best[1]
        return None

    # ------------------------------------------------ economía
    def refresh_deposits(self):
        sim = self.sim
        if sim.tick_count - self.deposit_cache_at < 200:
            return
        self.deposit_cache_at = sim.tick_count
        width = sim.world.width
        self.deposits = []
        for idx in range(width * sim.world.height):
            resource = sim.world.resources[idx]
            if resource and sim.world.resource_amounts[idx] > 0 \
                    and sim.grid.states[idx] == TileState.REVEALED:
                self.deposits.append(
                    (int(resource), cheb(idx, self.center, width), idx))
        self.deposits.sort()

    def gather_step(self):
        """Órdenes prioritarias para recursos escasos bajo objetivo."""
        sim = self.sim
        self.refresh_deposits()
        cap = sim.bank.capacity
        targets = {IRON: min(90, cap * 3 // 4),
                   GOLD: min(90, cap * 3 // 4),
                   CRYSTAL: min(28, cap // 4),
                   FOOD: min(130, cap * 3 // 4)}
        # Madera/piedra solo si escasean de verdad (la auto-asignación
        # ya va a los depósitos cercanos).
        # Sin cuartel, la madera es prioritaria hasta pagarlo
        # (60): con el umbral genérico de 35 la región I se quedó
        # en 55 de madera para siempre y nunca levantó el cuartel
        # (medido tras cambiar la colocación de edificios).
        if self.bank(WOOD) < 35 or (
                not self.buildings("barracks")
                and self.bank(WOOD) < 75):
            targets[WOOD] = 90
        if self.bank(STONE) < 25 or (
                not self.buildings("barracks")
                and self.bank(STONE) < 45):
            targets[STONE] = 80
        busy = {t.target_cell for t in sim.tasks.values()
                if t.kind == "gather"}
        gathering = Counter()
        for task in sim.tasks.values():
            if task.kind == "gather":
                resource = sim.world.resources[task.target_cell]
                if resource:
                    gathering[int(resource)] += 1
        for resource, target in sorted(
                targets.items(),
                key=lambda kv: self.bank(kv[0]) / max(1, kv[1])):
            if self.bank(resource) >= target:
                continue
            if gathering[int(resource)] >= 2:
                continue
            for res, _dist, cell in self.deposits:
                if res != int(resource) or cell in busy:
                    continue
                ok, _ = sim.order_gather(cell)
                if ok:
                    self.stats["gather_orders"] += 1
                    gathering[res] += 1
                    busy.add(cell)
                break

    def hunt_step(self):
        sim = self.sim
        if any(t.kind == "hunt" for t in sim.tasks.values()):
            return
        workers = [w for w in sim.workers.values() if w.alive]
        if len(workers) < 5 or self.wave_imminent(300):
            return
        want_food = self.bank(FOOD) < 110
        want_crystal = self.bank(CRYSTAL) < 12
        if not (want_food or want_crystal):
            return
        width = sim.world.width
        candidates = []
        for creature in sim.alive_creatures:
            entry = creature.definition
            if entry["damage"] > 0:
                continue  # fauna segura: nada de depredadores
            if cheb(creature.cell_idx, self.center, width) > 14:
                continue
            loot = entry["loot"]
            value = 0
            if want_food:
                value += loot.get(FOOD, 0)
            if want_crystal:
                value += loot.get(CRYSTAL, 0) * 6
            if value > 0:
                candidates.append((-value, creature.creature_id))
        if candidates:
            candidates.sort()
            ok, _ = sim.order_hunt(candidates[0][1])
            if ok:
                self.stats["hunt_orders"] += 1

    def train_workers_step(self):
        sim = self.sim
        workers = sum(1 for w in sim.workers.values() if w.alive)
        if workers + len(sim.train_queue) >= self.profile["workers"]:
            return
        if len(sim.train_queue) >= 2:
            return
        if sim.population >= sim.pop_cap:
            return
        if self.bank(FOOD) < 45 or self.bank(GOLD) < 12:
            return
        ok, _ = sim.order_train_worker()
        if ok:
            self.stats["workers_trained"] += 1

    # ------------------------------------------------ construcción
    def allowed(self, building_id):
        return not self.sim.building_locked_by_campaign(building_id)

    def placement_candidates(self, building_id):
        """Celdas reveladas sin depósito en anillo 2..8 del centro,
        ordenadas por distancia (torres: anillo 3..5; atalaya: hacia
        lo inexplorado; mina: junto a hierro primero)."""
        sim = self.sim
        width, height = sim.world.width, sim.world.height
        center = self.center
        cx, cy = center % width, center // width
        dungeon_cells = {d.cell for d in sim.dungeons.values()}
        candidates = []
        for y in range(max(0, cy - 9), min(height, cy + 10)):
            for x in range(max(0, cx - 9), min(width, cx + 10)):
                idx = y * width + x
                dist = max(abs(x - cx), abs(y - cy))
                if building_id == "defensive_tower":
                    if not 3 <= dist <= 5:
                        continue
                elif not 2 <= dist <= 8:
                    continue
                # Corredores cardinales libres: construir en anillo
                # completo encerró al ejército entre edificios y
                # banderas en la partida libre (medido).
                if x == cx or y == cy:
                    continue
                if sim.grid.states[idx] != TileState.REVEALED:
                    continue
                if sim.world.resources[idx] or idx in dungeon_cells:
                    continue
                if idx in sim.building_cells:
                    continue
                score = dist
                if building_id == "mine":
                    near_iron = any(
                        sim.world.resources[n] == IRON
                        and sim.world.resource_amounts[n] > 0
                        for n in sim.grid.neighbor_indices(idx))
                    score = (0 if near_iron else 20) + dist
                elif building_id == "watchtower":
                    hidden = 0
                    for ny in range(max(0, y - 3),
                                    min(height, y + 4)):
                        for nx in range(max(0, x - 3),
                                        min(width, x + 4)):
                            if sim.grid.states[ny * width + nx] == \
                                    TileState.HIDDEN:
                                hidden += 1
                    score = -hidden
                elif building_id == "defensive_tower":
                    # Repartir torres: penalizar cercanía a otra torre.
                    towers = self.buildings("defensive_tower")
                    if towers:
                        nearest = min(cheb(idx, t.cell, width)
                                      for t in towers)
                        score = dist - min(nearest, 6)
                candidates.append((score, idx))
        candidates.sort()
        return [idx for _score, idx in candidates]

    def try_build(self, building_id):
        sim = self.sim
        if not self.allowed(building_id):
            return False
        if sim.tick_count < self.build_cooldown.get(building_id, 0):
            return False
        entry = BUILDING_CATALOG[building_id]
        if not sim.bank.can_afford(entry["cost"]):
            return False
        for cell in self.placement_candidates(building_id)[:60]:
            if sim.placement_reason(building_id, cell) == "":
                ok, _ = sim.place_building(building_id, cell)
                if ok:
                    self.stats["buildings_placed"] += 1
                    return True
                return False
        # Sin celda válida ahora: no re-escanear cada segundo
        # (placement_reason hace BFS de bloqueo por candidata).
        self.build_cooldown[building_id] = sim.tick_count + 300
        return False

    def try_upgrade(self, building_id):
        sim = self.sim
        for building in sorted(self.buildings(building_id, built=True),
                               key=lambda b: (b.level, b.instance_id)):
            if building.upgrading or building.level >= \
                    building.definition["max_level"]:
                continue
            ok, _ = sim.order_upgrade(building.instance_id)
            if ok:
                self.stats["upgrades"] += 1
                return True
            return False
        return False

    def pop_needed(self):
        profile = self.profile
        army_pop = sum(UNIT_CATALOG[t]["pop_cost"]
                       for t, n in self.target_composition().items()
                       for _ in range(n))
        return profile["workers"] + army_pop + 3

    def target_composition(self):
        """Composición objetivo escalada al tamaño de ejército."""
        weights = {t: n for t, n in
                   self.profile["composition"].items()
                   if not self.sim.unit_locked_by_campaign(t)}
        total_weight = sum(weights.values())
        target = {}
        assigned = 0
        for type_id, weight in sorted(weights.items()):
            count = self.profile["army"] * weight // total_weight
            target[type_id] = count
            assigned += count
        # Repartir el resto por mayor peso (arqueros primero).
        order = sorted(weights, key=lambda t: (-weights[t], t))
        i = 0
        while assigned < self.profile["army"] and order:
            target[order[i % len(order)]] += 1
            assigned += 1
            i += 1
        if "explorador" in target:
            target["explorador"] = min(target["explorador"], 1)
        return {t: n for t, n in target.items() if n > 0}

    def build_step(self):
        sim = self.sim
        # Priorizar obras en curso (clic del jugador en la obra).
        for building in self.buildings(built=False):
            sim.order_build(building.instance_id)
            # Si ningún obrero está en la obra porque todos están en
            # recolección/granja perpetuas, liberar uno: la
            # auto-asignación solo reparte ociosos y la obra quedaba
            # parada para siempre (cuartel de la región I, medido).
            task = next((t for t in sim.tasks.values()
                         if t.kind == "build"
                         and t.building_instance_id
                         == building.instance_id), None)
            if task is not None and not task.assigned_worker_ids:
                for worker in sim.workers.values():
                    if not worker.alive or worker.task_id < 0:
                        continue
                    current = sim.tasks.get(worker.task_id)
                    if current is not None and current.kind in (
                            "gather", "work_at", "hunt"):
                        sim.order_stop_worker(worker.worker_id)
                        self.stats["workers_freed_for_build"] += 1
                        break
        sites = len(self.buildings(built=False))
        upgrading = sum(1 for b in sim.buildings.values()
                        if b.upgrading)
        if sites + upgrading >= 2:
            return  # no abrir más frentes de los que se pueden obrar
        profile = self.profile
        houses = self.buildings("house")
        barracks = self.buildings("barracks")
        # Capacidad proyectada contando obras y mejoras en curso.
        projected_cap = sim.pop_cap + sum(
            b.definition["pop_bonus"] for b in houses if not b.is_built)
        projected_cap += sum(
            b.definition["pop_bonus"] for b in houses if b.upgrading)
        # 1) Primera casa (prerrequisito del cuartel).
        if not houses:
            if self.try_build("house"):
                return
        # 2) Cuartel antes que vivienda extra: sin ejército la
        # primera oleada arrasa (medido en la región II). Si aún no
        # se puede pagar, se ahorra: gastar la madera en granja/
        # vivienda/atalaya retrasa el cuartel hasta morir (medido
        # en la región III).
        if not barracks and any(b.is_built for b in houses):
            if self.try_build("barracks"):
                return
            self.refresh_deposits()
            iron_available = self.bank(IRON) >= 10 or any(
                res == int(IRON) for res, _d, _c in self.deposits)
            if iron_available:
                return
        # 3) Granja.
        if "farm" not in profile.get("skip", ()) \
                and not self.buildings("farm"):
            if self.try_build("farm"):
                return
        # 4) Vivienda cuando la población aprieta de verdad o ya
        # hay cuartel y se planifica el ejército completo.
        if projected_cap < self.pop_needed() and \
                sim.population >= projected_cap - 4:
            if self.try_build("house"):
                return
            if houses and all(b.is_built and not b.upgrading
                              for b in houses) \
                    and self.try_upgrade("house"):
                return
        # 4) Almacén bajo presión de capacidad o el primero.
        cap = sim.bank.capacity
        pressure = any(sim.bank.amounts[r] >= cap * 0.88
                       for r in (1, 2, 3, 5))
        warehouses = self.buildings("warehouse")
        if "warehouse" not in profile.get("skip", ()) \
                and cap < 900 and (pressure or
                          (not warehouses and sim.tick_count > 600)):
            if self.try_build("warehouse"):
                return
            if warehouses and self.try_upgrade("warehouse"):
                return
        # 5) Producción y utilidades según desbloqueo.
        if "mine" not in profile.get("skip", ()) and self.allowed("mine") and not self.buildings("mine") \
                and sim.tick_count > 900:
            if self.try_build("mine"):
                return
        if "workshop" not in profile.get("skip", ()) and self.allowed("workshop") and not self.buildings("workshop") \
                and sim.tick_count > 1200:
            if self.try_build("workshop"):
                return
        if "smithy" not in profile.get("skip", ()) and self.allowed("smithy") and not self.buildings("smithy") \
                and self.bank(IRON) >= 35 and sim.tick_count > 2400:
            if self.try_build("smithy"):
                return
        if "watchtower" not in profile.get("skip", ()) and self.allowed("watchtower") \
                and not self.buildings("watchtower") \
                and self.bank(CRYSTAL) >= 6 \
                and sim.reveal_percent() < profile["reveal_goal"]:
            if self.try_build("watchtower"):
                return
        # 5b) Segundo cuartel temprano si el ejército objetivo es
        # grande: las colas en paralelo mandan (carrera del dragón).
        if len(barracks) < profile["barracks"] and barracks and \
                any(b.is_built for b in barracks) \
                and profile["army"] >= 18 and sim.tick_count < 6000:
            if self.try_build("barracks"):
                return
        # 6) Torres defensivas del perfil.
        if self.allowed("defensive_tower") and \
                len(self.buildings("defensive_tower")) \
                < profile["towers"] and sim.tick_count > 1500:
            if self.try_build("defensive_tower"):
                return
        # 7) Segundo cuartel para colas en paralelo.
        if len(barracks) < profile["barracks"] and barracks and \
                any(b.is_built for b in barracks) \
                and len(self.army()) >= 5:
            if self.try_build("barracks"):
                return
        # 8) Segunda granja si la población es grande.
        if "farm" not in profile.get("skip", ()) \
                and len(self.buildings("farm")) < 2 and sim.population >= 22 \
                and self.bank(FOOD) < 90:
            if self.try_build("farm"):
                return
        # 9) Mejoras tardías con excedente: cuartel y torres.
        if sim.tick_count > 6000 and self.bank(WOOD) > 120 \
                and self.bank(STONE) > 90:
            if self.try_upgrade("barracks"):
                return
            if self.try_upgrade("defensive_tower"):
                return

    def repair_step(self):
        sim = self.sim
        damaged = [b for b in sim.buildings.values()
                   if b.is_built and b.hp < b.hp_max * 0.75]
        if not damaged or sim.alive_enemies:
            return
        damaged.sort(key=lambda b: b.hp / b.hp_max)
        ok, _ = sim.order_repair(damaged[0].instance_id)
        if ok:
            self.stats["repair_orders"] += 1

    # ------------------------------------------------ reclutamiento
    def recruit_step(self):
        sim = self.sim
        barracks = [b for b in self.buildings("barracks", built=True)]
        if not barracks:
            return
        target = self.target_composition()
        current = Counter(u.type_id for u in sim.alive_units)
        queued = Counter()
        for queue in sim.recruit_queues.values():
            for type_id, _ticks in queue:
                queued[type_id] += 1
        total = sum(current.values()) + sum(queued.values())
        if total >= self.profile["army"]:
            return
        for building in barracks:
            queue = sim.recruit_queues.get(building.instance_id, [])
            if len(queue) >= 3:
                continue
            # Tipo con mayor déficit relativo que se pueda pagar.
            deficits = sorted(
                target.items(),
                key=lambda kv: (-(kv[1] - current[kv[0]]
                                   - queued[kv[0]]), kv[0]))
            for type_id, wanted in deficits:
                if current[type_id] + queued[type_id] >= wanted:
                    continue
                entry = UNIT_CATALOG[type_id]
                if sim.population + entry["pop_cost"] > sim.pop_cap:
                    continue
                if not sim.bank.can_afford(entry["cost"]):
                    continue
                ok, _ = sim.order_recruit(building.instance_id, type_id)
                if ok:
                    self.stats["recruit_orders"] += 1
                    queued[type_id] += 1
                    total += 1
                    break

    # ------------------------------------------------ cartas
    def draft_step(self):
        sim = self.sim
        if sim.active_draft is None:
            return
        options = sim.active_draft["options"]
        choice = next((c for c in DRAFT_PREFERENCE if c in options),
                      options[0])
        discard = None
        if len(sim.hand) >= 5:
            discard = next(
                (c for c in DISCARD_PREFERENCE if c in sim.hand),
                sim.hand[0])
        ok, _ = sim.choose_card(choice, discard)
        if ok:
            self.stats["drafts_chosen"] += 1

    def cards_step(self):
        sim = self.sim
        units = sim.alive_units
        missing_hp = sum(u.hp_max - u.hp for u in units)
        center = sim.command_center
        center_missing = (center.hp_max - center.hp) if center else 0
        building_missing = sum(b.hp_max - b.hp
                               for b in sim.buildings.values()
                               if b.is_built)
        enemies = [e for e in sim.alive_enemies
                   if sim.registry.is_discovered(e.cell_idx)]
        boss = sim.boss
        in_dungeon = sim.active_expedition is not None
        serious = boss is not None or len(enemies) >= 5 or in_dungeon
        for card_id in list(sim.hand):
            entry = CARD_CATALOG[card_id]
            if not sim.bank.can_afford(entry["cost"]):
                continue
            play, target = False, -1
            if card_id == "cosecha_negra":
                play = self.bank(FOOD) < 70 or self.bank(WOOD) < 50
            elif card_id == "veta_menor":
                play = self.bank(IRON) < 25 or self.bank(STONE) < 40
            elif card_id == "vendaje_de_campo":
                play = missing_hp >= (40 if in_dungeon else 70)
            elif card_id == "reparacion_urgente":
                play = building_missing >= 120 or center_missing >= 60
            elif card_id == "manos_incansables":
                play = sim.tick_count < 9000 and len(
                    [w for w in sim.workers.values() if w.alive]) >= 5
            elif card_id == "filo_consagrado":
                play = serious
            elif card_id == "muro_de_sombras":
                play = serious or center_missing >= 40
            elif card_id == "lluvia_de_flechas":
                play = len(enemies) >= 4
            elif card_id == "marcha_de_ceniza":
                play = boss is not None and len(self.army()) >= 8
            elif card_id == "corazon_del_reino":
                play = missing_hp >= 160 or center_missing >= 120
            elif card_id == "juicio_del_velo":
                cluster = self.densest_enemy_cluster(enemies, 3)
                if cluster is not None and cluster[1] >= 3:
                    play, target = True, cluster[0]
                elif boss is not None and boss.type_id == \
                        "dragon_ceniza":
                    play, target = True, boss.cell_idx
            elif card_id == "paso_de_niebla":
                continue  # lo gestiona minesweeper_step
            if play:
                ok, _ = sim.play_card(card_id, target)
                if ok:
                    self.stats["cards_played"] += 1
                    return  # una carta por segundo como máximo

    def densest_enemy_cluster(self, enemies, radius):
        sim = self.sim
        width = sim.world.width
        best = None
        for enemy in enemies:
            count = sum(1 for other in enemies
                        if cheb(other.cell_idx, enemy.cell_idx, width)
                        <= radius)
            if best is None or count > best[1]:
                best = (enemy.cell_idx, count)
        return best

    # ------------------------------------------------ combate
    def escape_cell(self, unit_cell, danger_cell, min_dist=4):
        """Casilla transitable alejándose del círculo telegrafiado."""
        sim = self.sim
        width, height = sim.world.width, sim.world.height
        ux, uy = unit_cell % width, unit_cell // width
        dx, dy = ux - danger_cell % width, uy - danger_cell // width
        if dx == 0 and dy == 0:
            dx = 1
        step_x = (dx > 0) - (dx < 0)
        step_y = (dy > 0) - (dy < 0)
        for dist in range(min_dist, min_dist + 4):
            for ox, oy in ((step_x * dist, step_y * dist),
                           (step_x * dist, 0), (0, step_y * dist),
                           (-step_y * dist, step_x * dist),
                           (step_y * dist, -step_x * dist)):
                x, y = ux + ox, uy + oy
                if 0 <= x < width and 0 <= y < height:
                    idx = y * width + x
                    if sim._transitable(idx) and \
                            cheb(idx, danger_cell, width) >= 4:
                        return idx
        return self.nearest_transitable(unit_cell, max_radius=3)

    def dodge_step(self):
        """Salir de círculos telegrafiados (aliento/golpe de jefe).
        Devuelve True si ha dado órdenes de esquiva este segundo."""
        sim = self.sim
        width = sim.world.width
        dodged = False
        for enemy in sim.alive_enemies:
            danger_cell, radius = -1, 0
            if enemy.type_id == "dragon_ceniza" and \
                    enemy.breath_telegraph_ticks > 0:
                danger_cell, radius = enemy.breath_cell, 3
            elif enemy.is_boss and enemy.slam_telegraph_ticks > 0:
                danger_cell, radius = enemy.slam_cell, 3
            if danger_cell < 0:
                continue
            for unit in self.army():
                if cheb(unit.cell_idx, danger_cell, width) <= radius:
                    dest = self.escape_cell(unit.cell_idx, danger_cell)
                    if dest is not None:
                        ok, _ = sim.order_units_move(
                            [unit.unit_id], dest)
                        if ok:
                            dodged = True
                            self.stats["dodge_orders"] += 1
            for worker in sim.workers.values():
                if worker.alive and cheb(
                        worker.cell_idx, danger_cell, width) <= radius:
                    dest = self.escape_cell(worker.cell_idx,
                                            danger_cell)
                    if dest is not None:
                        sim.order_move(worker.worker_id, dest)
                        dodged = True
        return dodged

    def focus_target(self):
        """Enemigo prioritario: jefe, luego el más cercano al centro
        entre oleada/emboscada/llamada (campamentos solo si se
        decide atacarlos aparte)."""
        sim = self.sim
        width = sim.world.width
        enemies = [e for e in sim.alive_enemies
                   if e.objective != "camp"]
        if not enemies:
            return None
        boss = sim.boss
        if boss is not None and boss in enemies:
            return boss
        return min(enemies,
                   key=lambda e: (cheb(e.cell_idx, self.center, width),
                                  e.hp, e.enemy_id))

    def worker_safety_step(self):
        """Evacuar trabajadores con enemigos de oleada cerca: la sim
        no los hace huir solos y un jugador razonable los retira."""
        sim = self.sim
        threats = [e for e in sim.alive_enemies
                   if e.objective != "camp"]
        if not threats:
            return
        width = sim.world.width
        rally = self.rally()
        if rally is None:
            return
        for worker in sim.workers.values():
            if not worker.alive or worker.fleeing:
                continue
            if cheb(worker.cell_idx, self.center, width) <= 3:
                continue
            if any(cheb(worker.cell_idx, e.cell_idx, width) <= 6
                   for e in threats):
                task = sim.tasks.get(worker.task_id)
                if task is not None and task.kind == "move":
                    continue
                ok, _ = sim.order_move(worker.worker_id, rally)
                if ok:
                    self.stats["worker_evacuations"] += 1

    def breach_step(self, army, target):
        """Enemigo en bolsa desconectada (oleada/campamento pueden
        nacer en celdas reveladas sin camino al centro: medido en la
        partida libre, un orco de oleada 5 quedó inalcanzable tras
        banderas). Un humano abre paso revelando el peligro
        embanderado que bloquea, con el ejército protegiendo la
        emboscada. Busca camino de coste mínimo donde cruzar una
        bandera cuesta 1 y abre la primera."""
        sim = self.sim
        if sim.tick_count < self.breach_cooldown_until:
            # No pisar el movimiento de brecha con la orden de
            # ataque mientras el ejército se acerca a la bandera.
            return self.breach_target == target.enemy_id
        self.breach_cooldown_until = sim.tick_count + 300
        width, height = sim.world.width, sim.world.height
        # ¿Alcanzable ya por algún soldado?
        for unit in army[:4]:
            # Camino directo a la celda del enemigo, no a una
            # adyacente: con adyacente el chequeo daba "alcanzable"
            # y el ejército quedaba atacando sin poder llegar
            # (medido en la partida libre).
            path = sim._find_path(unit.cell_idx, target.cell_idx, False)
            if path["cost"] >= 0:
                self.breach_target = -1
                return False
        from collections import deque
        start = army[0].cell_idx
        goal = target.cell_idx
        dist = {start: 0}
        parent = {start: -1}
        queue = deque([start])
        while queue:
            idx = queue.popleft()
            if idx == goal:
                break
            x, y = idx % width, idx // width
            for nx, ny in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
                if not (0 <= nx < width and 0 <= ny < height):
                    continue
                n = ny * width + nx
                if sim.grid.states[n] == TileState.FLAGGED:
                    cost = dist[idx] + 1
                elif sim._transitable(n) or n == goal:
                    cost = dist[idx]
                else:
                    continue
                if n not in dist or cost < dist[n]:
                    dist[n] = cost
                    parent[n] = idx
                    if cost == dist[idx]:
                        queue.appendleft(n)
                    else:
                        queue.append(n)
        if goal not in dist or dist[goal] == 0:
            return False
        path = []
        node = goal
        while node != -1:
            path.append(node)
            node = parent[node]
        path.reverse()
        flagged = [c for c in path
                   if sim.grid.states[c] == TileState.FLAGGED]
        if not flagged:
            return False
        cell = flagged[0]
        self.breach_target = target.enemy_id
        near = [u for u in army
                if cheb(u.cell_idx, cell, width) <= 5]
        if len(near) >= 3:
            sim.game.toggle_flag(cell)  # desembanderar
            ok, _motivo, result = sim.reveal_cell(cell)
            self.stats["barrier_breaches"] += 1
            self.deduce_at = 0
            return ok
        # Acercar el ejército a la bandera que bloquea, por el lado
        # alcanzable del camino calculado (la celda anterior).
        staging = path[path.index(cell) - 1]
        # Órdenes individuales: la formación en grupo alrededor de
        # una celda junto a la barrera incluye destinos
        # inalcanzables y la sim rechaza la orden entera (medido).
        moved = 0
        for unit in army:
            ok, _ = sim.order_units_attack_move(
                [unit.unit_id], staging)
            moved += 1 if ok else 0
        return moved > 0

    def combat_step(self):
        sim = self.sim
        self.worker_safety_step()
        if self.dodge_step():
            self.last_focus_tick = -100  # re-enfocar tras esquivar
            return
        army = self.army()
        if not army:
            return
        target = self.focus_target()
        if target is not None:
            # Contra Vharok en vuelo el cuerpo a cuerpo no llega:
            # espera junto al centro o limpia enemigos de llamada.
            if target.type_id == "dragon_ceniza" and \
                    target.dragon_flying:
                ranged = [u.unit_id for u in army
                          if u.type_id in RANGED]
                melee = [u for u in army if u.type_id in MELEE]
                others = [e for e in sim.alive_enemies
                          if e is not target and e.objective != "camp"]
                if ranged:
                    sim.order_units_attack(ranged, target.enemy_id)
                if melee and others:
                    sim.order_units_attack(
                        [u.unit_id for u in melee],
                        min(others, key=lambda e: e.hp).enemy_id)
                elif melee:
                    rally = self.rally()
                    if rally is not None and any(
                            cheb(u.cell_idx, self.center,
                                 sim.world.width) > 4 for u in melee):
                        sim.order_units_move(
                            [u.unit_id for u in melee], rally)
                return
            if self.breach_step(army, target):
                return
            if target.enemy_id != self.last_focus_target or \
                    sim.tick_count - self.last_focus_tick >= 100:
                ok, _ = sim.order_units_attack(
                    [u.unit_id for u in army], target.enemy_id)
                if ok:
                    self.last_focus_target = target.enemy_id
                    self.last_focus_tick = sim.tick_count
            return
        # Sin enemigos de oleada: campamento o mazmorra o rally.
        if self.camp_step():
            return
        if self.dungeon_step():
            return
        # Reagruparse junto al centro si el ejército está lejos y
        # viene oleada.
        if self.wave_imminent(1200):
            rally = self.rally()
            width = sim.world.width
            far = [u.unit_id for u in army
                   if cheb(u.cell_idx, self.center, width) > 5]
            if rally is not None and far:
                sim.order_units_attack_move(far, rally)

    def rally(self):
        if self.rally_cell is None or \
                not self.sim._transitable(self.rally_cell):
            self.rally_cell = self.nearest_transitable(
                self.center, max_radius=3)
        return self.rally_cell

    def camp_step(self):
        sim = self.sim
        if not self.profile["camp"]:
            return False
        if sim.tick_count < self.camp_cooldown_until:
            return False
        if self.wave_imminent(900):
            return False
        camps = [c for c in sim.camps.values() if not c.cleared]
        if not camps:
            return False
        camp = camps[0]
        guards = [sim.enemies[g] for g in camp.guard_ids
                  if g in sim.enemies and sim.enemies[g].alive]
        if not guards:
            return False
        guard_power = sum(
            e.definition()["damage"] / e.definition()["cooldown_ticks"]
            for e in guards)
        army = self.army()
        if len(army) < 6 or self.army_power() < guard_power * 1.35:
            return False
        # Atacar al guardia más cercano; el resto entra en vista.
        width = sim.world.width
        target = min(guards,
                     key=lambda e: cheb(e.cell_idx, self.center, width))
        ok, _ = sim.order_units_attack(
            [u.unit_id for u in army], target.enemy_id)
        if ok:
            self.stats["camp_attacks"] += 1
            self.camp_cooldown_until = sim.tick_count + 300
            return True
        return False

    # ------------------------------------------------ mazmorra
    def dungeon_step(self):
        sim = self.sim
        if sim.active_expedition is not None:
            return self.expedition_step()
        if not self.profile["dungeon"]:
            return False
        if sim.tick_count < self.dungeon_cooldown_until:
            return False
        if self.wave_imminent(1200):
            return False
        dungeons = self.discovered_dungeons(only_uncleared=True)
        if not dungeons:
            return False
        dungeon = dungeons[0]
        army = self.army()
        # Potencia exigida según nivel (guardián 240-320 PV escalado
        # + 3+2*nivel enemigos). Entrar pronto con party de cuerpo a
        # cuerpo fue un wipe medido en la región V: se exige ejército
        # de reserva en casa y más potencia tras cada intento fallido.
        attempts = self.dungeon_attempts[dungeon.dungeon_id]
        required_power = 5.5 + 1.1 * dungeon.level + 1.5 * attempts
        if len(army) < 10 or self.army_power() < required_power:
            return False
        party = self.select_party(army)
        if party is None:
            return False
        width = sim.world.width
        near = [u for u in party
                if cheb(u.cell_idx, dungeon.cell, width) <= 2]
        if len(near) < len(party):
            target = self.nearest_transitable(dungeon.cell,
                                              max_radius=2)
            if target is None:
                return False
            ok, _ = sim.order_units_attack_move(
                [u.unit_id for u in party], target)
            return ok
        ok, _why = sim.order_enter_dungeon(
            dungeon.dungeon_id, [u.unit_id for u in party])
        if ok:
            self.stats["dungeon_entries"] += 1
            self.dungeon_attempts[dungeon.dungeon_id] += 1
            return True
        return False

    def select_party(self, army):
        """Party equilibrada de 6: 2 tanques, 2 arqueros, 1 mago y
        1 lancero/caballería si hay; explorador solo de relleno."""
        candidates = [u for u in army if u.hp >= u.hp_max * 0.55]
        if len(candidates) < 6:
            candidates = sorted(army, key=lambda u: -u.hp / u.hp_max)
        if len(candidates) < 6:
            return None
        def score(unit):
            entry = UNIT_CATALOG[unit.type_id]
            return unit.hp / unit.hp_max + 0.1 * unit.level \
                + entry["damage"] / entry["cooldown_ticks"] * 0.05
        quotas = (("guerrero", 2), ("arquero", 2), ("mago", 1),
                  ("lancero", 1), ("caballeria", 1), ("guerrero", 1),
                  ("arquero", 1), ("lancero", 1), ("explorador", 1))
        party, used = [], set()
        for type_id, count in quotas:
            if len(party) >= 6:
                break
            pool = sorted(
                (u for u in candidates
                 if u.type_id == type_id and u.unit_id not in used),
                key=lambda u: -score(u))
            for unit in pool[:count]:
                if len(party) < 6:
                    party.append(unit)
                    used.add(unit.unit_id)
        if len(party) < 6:
            rest = sorted(
                (u for u in candidates if u.unit_id not in used),
                key=lambda u: -score(u))
            party.extend(rest[:6 - len(party)])
        if sum(u.hp / u.hp_max for u in party) / len(party) < 0.6:
            return None
        return party

    def expedition_step(self):
        sim = self.sim
        info = sim.active_dungeon_info()
        if info is None:
            return False
        expedition = sim.active_expedition
        unit_ids = [uid for uid in expedition.unit_ids
                    if sim.units[uid].alive]
        if not unit_ids:
            return True
        units = [sim.units[uid] for uid in unit_ids]
        avg_hp = sum(u.hp / u.hp_max for u in units) / len(units)
        guardian = info["guardian"]
        guardian_alive = guardian is not None and guardian["alive"]
        # Vigilancia de expedición: si el grupo lleva demasiado
        # dentro sin limpiar (oscilación de exploración, objetivo
        # inalcanzable), se retira y reintenta más tarde en vez de
        # quedarse miles de ticks mientras las oleadas golpean.
        dungeon_id = sim.active_expedition.dungeon_id
        if self.expedition_since is None or \
                self.expedition_since[0] != dungeon_id:
            self.expedition_since = (dungeon_id, sim.tick_count)
        inside_ticks = sim.tick_count - self.expedition_since[1]
        if (guardian_alive and inside_ticks > 1800) or \
                (not guardian_alive and inside_ticks > 2400):
            sim.order_dungeon_retreat(unit_ids)
            self.stats["dungeon_watchdog_retreats"] += 1
            self.dungeon_cooldown_until = sim.tick_count + 1200
            self.expedition_since = None
            self.expedition_goal = None
            return True
        # Retirada si el grupo está roto y el guardián sigue en pie.
        if guardian_alive and (avg_hp < 0.45 or len(units) <= 3):
            sim.order_dungeon_retreat(unit_ids)
            self.stats["dungeon_retreats"] += 1
            self.dungeon_cooldown_until = sim.tick_count + 2400
            return True
        # Esquivar el golpe del guardián.
        if guardian_alive and guardian["slam_telegraph_ticks"] > 0:
            width = info["width"]
            for uid in unit_ids:
                state = expedition.unit_states[uid]
                if cheb(state.cell_idx, guardian["slam_cell"],
                        width) <= 2:
                    dest = self.dungeon_escape(info, state.cell_idx,
                                               guardian["slam_cell"])
                    if dest is not None:
                        sim.order_dungeon_move([uid], dest)
            return True
        enemies = info["enemies"]
        if enemies:
            # Enfocar al visible de menos vida (guardián incluido
            # solo si es el único o está a tiro de todos).
            target = min(enemies, key=lambda e: (e["hp"],
                                                 e["enemy_id"]))
            sim.order_dungeon_attack(unit_ids, target["enemy_id"])
            return True
        chests = [c for c in info["chests"] if not c["looted"]]
        if chests:
            return self.expedition_move(info, unit_ids,
                                        chests[0]["cell"])
        if not guardian_alive:
            # Limpiar cofres visibles y salir.
            sim.order_dungeon_retreat(unit_ids)
            return True
        # Explorar: casilla de suelo visible fronteriza (vecina no
        # visible) más cercana al grupo, evitando números de trampa
        # altos si se puede. Compromiso con el objetivo: reordenar
        # cada segundo a la frontera más cercana hacía oscilar al
        # grupo entre dos fronteras sin avanzar (medido en V).
        frontier = self.dungeon_frontier(info, unit_ids)
        if frontier is not None:
            return self.expedition_move(info, unit_ids, frontier)
        sim.order_dungeon_retreat(unit_ids)
        return True

    def expedition_move(self, info, unit_ids, cell):
        sim = self.sim
        dungeon_id = sim.active_expedition.dungeon_id
        goal = self.expedition_goal
        states = [sim.active_expedition.unit_states[uid]
                  for uid in unit_ids]
        reached = any(st.cell_idx == cell for st in states)
        if goal is not None and goal[0] == dungeon_id \
                and sim.tick_count < goal[2] and not reached \
                and goal[1] != cell:
            # Seguir con el objetivo comprometido si el grupo se
            # está moviendo hacia él.
            if any(st.order == "move" and st.path for st in states):
                return True
            cell = goal[1]
        ok, _ = sim.order_dungeon_move(unit_ids, cell)
        if ok:
            self.expedition_goal = (dungeon_id, cell,
                                    sim.tick_count + 600)
        return True

    def dungeon_frontier(self, info, unit_ids):
        sim = self.sim
        width, height = info["width"], info["height"]
        visible, floor = info["visible"], info["floor"]
        states = [sim.active_expedition.unit_states[uid]
                  for uid in unit_ids]
        best, best_key = None, None
        for idx in range(width * height):
            if not visible[idx] or not floor[idx]:
                continue
            x, y = idx % width, idx // width
            frontier = False
            for nx, ny in ((x, y - 1), (x + 1, y), (x, y + 1),
                           (x - 1, y)):
                if 0 <= nx < width and 0 <= ny < height and \
                        not visible[ny * width + nx]:
                    frontier = True
                    break
            if not frontier:
                continue
            dist = min(cheb(idx, s.cell_idx, width) for s in states)
            trap_risk = info["trap_numbers"].get(idx, 0)
            key = (dist + 3 * trap_risk, idx)
            if best_key is None or key < best_key:
                best, best_key = idx, key
        return best

    def dungeon_escape(self, info, unit_cell, danger_cell):
        width, height = info["width"], info["height"]
        visible, floor = info["visible"], info["floor"]
        best, best_key = None, None
        for idx in range(width * height):
            if not visible[idx] or not floor[idx]:
                continue
            if cheb(idx, danger_cell, width) < 3:
                continue
            key = (cheb(idx, unit_cell, width), idx)
            if best_key is None or key < best_key:
                best, best_key = idx, key
        return best

    # ------------------------------------------------ bucle
    def decide(self):
        self.drain_events()
        self.draft_step()
        self.minesweeper_step()
        self.gather_step()
        self.hunt_step()
        self.train_workers_step()
        self.build_step()
        self.repair_step()
        self.recruit_step()
        self.cards_step()
        self.combat_step()
        self.drain_events()


def summarize(sim, player, label, outcome, wall_seconds):
    center = sim.command_center
    buildings = Counter(b.building_id for b in sim.buildings.values()
                        if b.is_built)
    sites = sum(1 for b in sim.buildings.values() if not b.is_built)
    units = Counter(u.type_id for u in sim.alive_units)
    workers_alive = sum(1 for w in sim.workers.values() if w.alive)
    return {
        "label": label,
        "outcome": outcome,
        "ticks": sim.tick_count,
        "minutes": round(sim.tick_count / 600, 1),
        "wall_seconds": round(wall_seconds, 1),
        "reveal_percent": sim.reveal_percent(),
        "resources": {RES_NAMES[r]: sim.bank.amounts[r]
                      for r in range(1, 7)},
        "capacity": sim.bank.capacity,
        "population": sim.population,
        "pop_cap": sim.pop_cap,
        "workers_alive": workers_alive,
        "units": dict(units),
        "units_total": sum(units.values()),
        "buildings": dict(buildings),
        "building_sites": sites,
        "center_hp": center.hp if center else 0,
        "center_hp_max": center.hp_max if center else 500,
        "waves_cleared": sim.waves_cleared_count,
        "camps_cleared": sim.camps_cleared_count,
        "dungeons_cleared": sim.dungeons_cleared_count,
        "relics": list(sim.relics_owned),
        "hand": list(sim.hand),
        "renown": sim.renown,
        "kingdom_level": sim.kingdom_level,
        "boss_defeated": sim.boss_defeated,
        "dragon_defeated": sim.dragon_defeated,
        "objectives": sim.campaign_status().get("objectives", []),
        "stats": dict(player.stats),
        "notes": player.notes,
    }


def play(sim, profile, label, done_when, max_ticks=None,
         progress=False):
    player = ScriptedPlayer(sim, profile, label)
    limit = max_ticks or profile["max_ticks"]
    started = time.time()
    outcome = "timeout"
    while sim.tick_count < limit:
        if progress and sim.tick_count % 3000 < DECISION_TICKS:
            print("  [%s tick %d] oleadas %d/%d mazm %d ejército %d "
                  "trab %d centro %s enemigos %d expedición %s" % (
                      label, sim.tick_count, sim.waves_cleared_count,
                      sim.active_wave_index,
                      sim.dungeons_cleared_count,
                      len(sim.alive_units),
                      sum(1 for w in sim.workers.values() if w.alive),
                      sim.command_center.hp
                      if sim.command_center else 0,
                      len(sim.alive_enemies),
                      sim.active_expedition is not None),
                  file=sys.stderr)
        player.decide()
        outcome = done_when(sim)
        if outcome:
            break
        for _ in range(DECISION_TICKS):
            sim.tick()
            outcome = done_when(sim)
            if outcome:
                break
        if outcome:
            break
    else:
        outcome = done_when(sim) or "timeout"
    player.drain_events()
    return summarize(sim, player, label, outcome,
                     time.time() - started), player


def campaign_done(sim):
    if sim.campaign_outcome:
        return sim.campaign_outcome  # victory / defeat
    if sim.settlement_defeated or sim.game.status == GameStatus.LOST:
        return "defeat"
    return None


def free_done(sim):
    if sim.settlement_defeated or sim.game.status == GameStatus.LOST:
        return "defeat"
    if sim.boss_defeated and sim.dungeons_cleared_count >= 1 \
            and sim.waves_cleared_count >= 5:
        return "victory"
    return None


def print_summary(row):
    print("%-28s %-8s %6d ticks (%5.1f min)  centro %d/%d  "
          "oleadas %d camp %d mazm %d  unidades %d  trab %d  "
          "bajas U/T %d/%d enemigos %d" % (
              row["label"], row["outcome"], row["ticks"],
              row["minutes"], row["center_hp"], row["center_hp_max"],
              row["waves_cleared"], row["camps_cleared"],
              row["dungeons_cleared"], row["units_total"],
              row["workers_alive"],
              row["stats"].get("unit_deaths", 0),
              row["stats"].get("worker_deaths", 0),
              row["stats"].get("enemy_deaths", 0)))
    print("    recursos %s cap %d pob %d/%d revelado %d%%" % (
        row["resources"], row["capacity"], row["population"],
        row["pop_cap"], row["reveal_percent"]))
    print("    edificios %s unidades %s reliquias %s" % (
        row["buildings"], row["units"], row["relics"]))
    if row["objectives"]:
        print("    objetivos %s" % (row["objectives"],))
    for note in row["notes"]:
        print("    NOTA: %s" % note)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--only", choices=list(LEVEL_ORDER) + ["libre"])
    parser.add_argument("--free-seed", type=int, default=20261223)
    parser.add_argument("--max-ticks", type=int)
    parser.add_argument("--progress", action="store_true")
    args = parser.parse_args(argv)

    results = []
    state = CampaignState()
    campaign_ok = True
    for level_id in LEVEL_ORDER:
        if args.only and args.only != level_id:
            # Saltar región: completar en el perfil para llevar
            # reliquias/cartas vacías (solo para depurar una región).
            state.complete_level(level_id, state.carried_relics,
                                 state.carried_cards,
                                 LEVELS[level_id]["reward"])
            continue
        sim = build_campaign_sim(level_id, state)
        label = LEVELS[level_id]["name"]
        row, _player = play(sim, PROFILES[level_id], label,
                            campaign_done, args.max_ticks,
                            args.progress)
        row["level_id"] = level_id
        row["carried_relics"] = list(state.carried_relics)
        row["carried_cards"] = list(state.carried_cards)
        row["pending_bonus"] = {RES_NAMES[r]: n for r, n in
                                state.pending_bonus.items()}
        results.append(row)
        if not args.json:
            print_summary(row)
        if row["outcome"] != "victory":
            campaign_ok = False
            if not args.only:
                break
    free_ok = True
    if not args.only or args.only == "libre":
        sim = build_free_sim(args.free_seed)
        row, _player = play(sim, PROFILES["libre"],
                            "Partida libre Estándar 40x30 (semilla %d)"
                            % args.free_seed,
                            free_done, args.max_ticks, args.progress)
        row["level_id"] = "libre"
        results.append(row)
        if not args.json:
            print_summary(row)
        free_ok = row["outcome"] == "victory"
    if args.json:
        print(json.dumps(results, ensure_ascii=False, indent=1))
    ok = campaign_ok and free_ok and \
        (args.only is not None or len(results) == 7)
    if not args.json:
        print("RESULTADO: %s (campaña %s, libre %s)" % (
            "OK" if ok else "FALLO",
            "completa" if campaign_ok else "incompleta",
            "completa" if free_ok else "incompleta"))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
