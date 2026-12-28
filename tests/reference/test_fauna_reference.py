"""Pruebas de la fauna cazable (addendum de Fase 3).

Mapas controlados construidos a mano, como test_settlement_reference:
bosque/pradera revelados salvo lo indicado, bolsillos de celdas
bloqueadas para fijar depredadores (sus vecinas ortogonales bloqueadas
impiden el paso casilla a casilla) y un recinto cerrado para la caza
en zona. Cantidades y ticks exactos según la spec de fauna.
"""
import unittest

from minesweeper_reference import (
    GridData, MinesweeperGame, TileState, compute_numbers,
)
from world_reference import (
    Biome, DiscoveryRegistry, ResourceType, WorldData,
)
from fauna_reference import (
    CREATURE_ATTACK_TICKS, FAUNA_BY_ID, FAUNA_CATALOG,
    FAUNA_MAX_CREATURES, FAUNA_MIN_CAMP_DISTANCE,
    FAUNA_SPAWN_PERIOD_TICKS, HUNT_ATTACK_TICKS, HUNT_DAMAGE,
    HUNT_MAX_WORKERS, HUNT_ZONE_RADIUS, WANDER_RADIUS,
    WANDER_RETARGET_TICKS, WORKER_FLEE_HP, WORKER_REGEN_TICKS,
    chebyshev,
)
from settlement_reference import SettlementSim, cell_center_milli

WOOD = ResourceType.WOOD
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL


def make_sim(width=20, height=20, start=(10, 10), fill=None, biomes=None,
             blocked=(), deposits=None, hidden=(), seed=1, auto=False,
             resources=None):
    """Sim sobre mapa controlado: pradera revelada salvo lo indicado."""
    world = WorldData(width, height, seed)
    world.start_cell = world.index(*start)
    if fill is not None:
        for i in range(width * height):
            world.biomes[i] = fill
    for idx, biome in (biomes or {}).items():
        world.biomes[idx] = biome
    for idx in blocked:
        world.blocked[idx] = 1
    for idx, (resource, amount) in (deposits or {}).items():
        world.resources[idx] = resource
        world.resource_amounts[idx] = amount
    grid = GridData(width, height)
    compute_numbers(grid)
    revealed = []
    for idx in range(width * height):
        if world.blocked[idx]:
            grid.states[idx] = TileState.BLOCKED
        elif idx in hidden:
            grid.states[idx] = TileState.HIDDEN
        else:
            grid.states[idx] = TileState.REVEALED
            revealed.append(idx)
    game = MinesweeperGame.from_prebuilt(grid, 0, seed)
    registry = DiscoveryRegistry(world)
    registry.register_revealed(revealed)
    sim = SettlementSim(world, grid, game, registry)
    sim.set_auto_assign(auto)
    if resources:
        for resource, amount in resources.items():
            sim.bank.amounts[int(resource)] = amount
    return sim


def idx(sim, x, y):
    return sim.world.index(x, y)


def teleport(sim, worker_id, cell):
    worker = sim.workers[worker_id]
    worker.cell_idx = cell
    worker.pos_milli_x, worker.pos_milli_y = cell_center_milli(
        cell, sim.world.width)
    return worker


def pocket_blocked(sim, x=16, y=10):
    """Vecinas ortogonales bloqueadas: la criatura de (x, y) no puede
    dar ningún paso (las diagonales quedan libres para cazadores)."""
    return [idx(sim, x - 1, y), idx(sim, x + 1, y),
            idx(sim, x, y - 1), idx(sim, x, y + 1)]


def run_until(sim, predicate, max_ticks):
    for _ in range(max_ticks):
        if predicate():
            return True
        sim.tick()
    return predicate()


class TestFaunaCatalog(unittest.TestCase):
    def test_catalog_exact_values_and_order(self):
        self.assertEqual([e["id"] for e in FAUNA_CATALOG],
                         ["brumol", "barrocolmillos", "sombraulla",
                          "cristaluna"])
        self.assertEqual(sum(e["spawn_weight"] for e in FAUNA_CATALOG),
                         100)
        brumol = FAUNA_BY_ID["brumol"]
        self.assertEqual(brumol["name"], "Brumol")
        self.assertEqual(brumol["biomes"],
                         (Biome.PLAINS, Biome.FOREST))
        self.assertEqual((brumol["hp"], brumol["speed_milli"],
                          brumol["flee_speed_milli"]), (10, 140, 210))
        self.assertEqual(brumol["loot"], {FOOD: 8})
        self.assertEqual((brumol["damage"], brumol["spawn_weight"]),
                         (0, 50))
        barro = FAUNA_BY_ID["barrocolmillos"]
        self.assertEqual(barro["biomes"], (Biome.SWAMP, Biome.FOREST))
        self.assertEqual((barro["hp"], barro["speed_milli"],
                          barro["flee_speed_milli"]), (30, 110, 150))
        self.assertEqual(barro["loot"], {FOOD: 14, GOLD: 3})
        self.assertEqual((barro["damage"], barro["spawn_weight"]),
                         (0, 25))
        sombra = FAUNA_BY_ID["sombraulla"]
        self.assertEqual(sombra["name"], "Sombraúlla")
        self.assertEqual(sombra["biomes"],
                         (Biome.FOREST, Biome.SNOW, Biome.MOUNTAIN))
        self.assertEqual((sombra["hp"], sombra["speed_milli"],
                          sombra["flee_speed_milli"]), (40, 170, 0))
        self.assertEqual(sombra["loot"],
                         {FOOD: 10, GOLD: 6, CRYSTAL: 1})
        self.assertEqual((sombra["damage"], sombra["spawn_weight"]),
                         (4, 15))
        cristaluna = FAUNA_BY_ID["cristaluna"]
        self.assertEqual(cristaluna["biomes"],
                         (Biome.DESERT, Biome.SNOW))
        self.assertEqual((cristaluna["hp"], cristaluna["speed_milli"],
                          cristaluna["flee_speed_milli"]),
                         (16, 190, 260))
        self.assertEqual(cristaluna["loot"], {CRYSTAL: 3, FOOD: 4})
        self.assertEqual((cristaluna["damage"],
                          cristaluna["spawn_weight"]), (0, 10))
        # Solo los 6 recursos existentes en el botín.
        for entry in FAUNA_CATALOG:
            for resource in entry["loot"]:
                self.assertIn(int(resource), range(1, 7))

    def test_constants_exact(self):
        self.assertEqual(FAUNA_SPAWN_PERIOD_TICKS, 300)
        self.assertEqual(FAUNA_MAX_CREATURES, 12)
        self.assertEqual(FAUNA_MIN_CAMP_DISTANCE, 6)
        self.assertEqual(HUNT_MAX_WORKERS, 2)
        self.assertEqual(HUNT_DAMAGE, 5)
        self.assertEqual(HUNT_ATTACK_TICKS, 15)
        self.assertEqual(CREATURE_ATTACK_TICKS, 20)
        self.assertEqual(WORKER_FLEE_HP, 8)
        self.assertEqual(WORKER_REGEN_TICKS, 50)
        self.assertEqual(WANDER_RETARGET_TICKS, 200)
        self.assertEqual(WANDER_RADIUS, 4)
        self.assertEqual(HUNT_ZONE_RADIUS, 6)


class TestSpawnCreatureApi(unittest.TestCase):
    def test_validation_reasons(self):
        sim = make_sim(fill=Biome.FOREST,
                       deposits={idx(make_sim(), 18, 10): (WOOD, 10)},
                       hidden=[idx(make_sim(), 18, 18)])
        self.assertEqual(sim.spawn_creature("dragon", idx(sim, 16, 10)),
                         (False, "unknown_creature"))
        self.assertEqual(sim.spawn_creature("brumol", -1),
                         (False, "out_of_bounds"))
        self.assertEqual(sim.spawn_creature("brumol", 400),
                         (False, "out_of_bounds"))
        # Oculta y no descubierta (lejos de reveladas bloqueadas).
        self.assertEqual(sim.spawn_creature("brumol", idx(sim, 18, 18)),
                         (False, "not_discovered"))
        # Centro de mando: descubierta pero no transitable.
        self.assertEqual(
            sim.spawn_creature("brumol", sim.world.start_cell),
            (False, "not_transitable"))
        # Cristaluna no vive en bosque.
        self.assertEqual(sim.spawn_creature("cristaluna",
                                            idx(sim, 16, 10)),
                         (False, "invalid_biome"))
        # A menos de 6 Chebyshev del campamento (10, 10).
        self.assertEqual(sim.spawn_creature("brumol", idx(sim, 15, 10)),
                         (False, "too_close_to_camp"))
        # Casilla con depósito.
        self.assertEqual(sim.spawn_creature("brumol", idx(sim, 18, 10)),
                         (False, "occupied"))
        # Válida: hp completo, centro de casilla, evento.
        self.assertEqual(sim.spawn_creature("brumol", idx(sim, 16, 10)),
                         (True, "ok"))
        creature = sim.creatures[1]
        self.assertEqual((creature.hp, creature.hp_max), (10, 10))
        self.assertEqual((creature.pos_milli_x, creature.pos_milli_y),
                         cell_center_milli(idx(sim, 16, 10), 20))
        self.assertIn(("creature_spawned", 1, "brumol",
                       idx(sim, 16, 10)), sim.events)
        # Segunda criatura en la misma casilla.
        self.assertEqual(sim.spawn_creature("brumol", idx(sim, 16, 10)),
                         (False, "occupied"))


class TestAutoSpawn(unittest.TestCase):
    def test_no_creatures_at_start_first_at_tick_300(self):
        sim = make_sim(fill=Biome.FOREST)
        self.assertEqual(sim.creatures, {})
        sim.run_ticks(299)
        self.assertEqual(sim.creatures, {})
        sim.tick()  # tick 300: primer intento (semilla 1 -> brumol)
        self.assertEqual(len(sim.alive_creatures), 1)
        creature = sim.alive_creatures[0]
        self.assertEqual(creature.type_id, "brumol")
        self.assertIn(("creature_spawned", creature.creature_id,
                       "brumol", creature.cell_idx), sim.events)

    def test_spawn_only_valid_biome_discovered_far_from_camp(self):
        # Mitad bosque (x >= 10), mitad desierto; una franja oculta.
        biomes = {i: Biome.FOREST for i in range(400) if i % 20 >= 10}
        biomes.update({i: Biome.DESERT for i in range(400)
                       if i % 20 < 10})
        hidden = [i for i in range(400) if i // 20 >= 18]
        for seed in (1, 2, 3, 6, 17, 42):
            sim = make_sim(biomes=biomes, hidden=hidden, seed=seed)
            sim.run_ticks(300)
            for creature in sim.alive_creatures:
                cell = creature.cell_idx
                self.assertTrue(sim.registry.is_discovered(cell))
                self.assertEqual(sim.grid.states[cell],
                                 TileState.REVEALED)
                self.assertIn(Biome(sim.world.biomes[cell]),
                              creature.definition["biomes"])
                self.assertGreaterEqual(
                    chebyshev(cell, sim.world.start_cell, 20),
                    FAUNA_MIN_CAMP_DISTANCE)
                self.assertEqual(sim.world.resources[cell],
                                 ResourceType.NONE)
                self.assertNotIn(cell, sim.building_cells)

    def test_cap_scales_with_discovered_playable(self):
        # Todo descubierto: 400 jugables -> min(12, 2 + 400//120) = 5.
        sim = make_sim(fill=Biome.FOREST)
        self.assertEqual(sim.fauna_cap, 5)
        # Solo el corredor y=10 descubierto: 20 jugables -> tope 2.
        hidden = [i for i in range(400) if i // 20 != 10]
        sim = make_sim(hidden=hidden)
        self.assertEqual(sim.fauna_cap, 2)
        # Mapa grande todo descubierto: techo 12.
        sim = make_sim(width=40, height=40, start=(20, 20),
                       fill=Biome.FOREST)
        self.assertEqual(sim.fauna_cap, FAUNA_MAX_CREATURES)

    def test_spawn_attempt_skipped_at_cap(self):
        sim = make_sim(fill=Biome.FOREST)
        self.assertEqual(sim.fauna_cap, 5)
        for x, y in ((16, 10), (17, 10), (18, 10), (16, 12), (18, 12)):
            self.assertEqual(sim.spawn_creature("brumol",
                                                idx(sim, x, y)),
                             (True, "ok"))
        sim.run_ticks(300)
        # En el tope: el intento del tick 300 no crea la sexta.
        self.assertEqual(len(sim.alive_creatures), 5)
        spawned = [e for e in sim.events
                   if e[0] == "creature_spawned"]
        self.assertEqual(len(spawned), 5)


class TestDeterminismFauna(unittest.TestCase):
    def scripted(self, seed):
        sim = make_sim(width=30, height=30, start=(15, 15),
                       fill=Biome.FOREST, seed=seed)
        sim.run_ticks(301)
        if sim.alive_creatures:
            sim.order_hunt(sim.alive_creatures[0].creature_id)
        sim.run_ticks(699)
        sim.order_hunt_zone(idx(sim, 20, 20))
        sim.run_ticks(1000)
        return sim

    def test_determinism_2000_ticks_with_fauna(self):
        first = self.scripted(7)
        second = self.scripted(7)
        self.assertEqual(first.tick_count, 2000)
        spawned = [e for e in first.events
                   if e[0] == "creature_spawned"]
        self.assertGreaterEqual(len(spawned), 3)
        self.assertTrue(first.alive_creatures)
        self.assertEqual(first.snapshot(), second.snapshot())
        self.assertEqual(first.events, second.events)


class TestHunt(unittest.TestCase):
    def test_hunt_predator_exact_loot_and_ticks(self):
        # Sombraúlla fijada en bolsillo; dos cazadores en diagonales.
        # Golpes en ticks 15/30/45/60: 2 cazadores x 5 x 4 = 40 hp.
        sim = make_sim(fill=Biome.FOREST,
                       blocked=pocket_blocked(make_sim()))
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        teleport(sim, 1, idx(sim, 15, 9))
        teleport(sim, 2, idx(sim, 15, 11))
        self.assertEqual(sim.order_hunt(1), (True, "ok"))
        self.assertTrue(run_until(
            sim, lambda: not sim.creatures[1].alive, 200))
        self.assertEqual(sim.tick_count, 60)
        # Botín exacto: alimentos 40+10, oro 20+6, cristales 0+1.
        self.assertEqual(sim.bank.amount(FOOD), 50)
        self.assertEqual(sim.bank.amount(GOLD), 26)
        self.assertEqual(sim.bank.amount(CRYSTAL), 1)
        self.assertIn(("creature_hunted", 1, "sombraulla"), sim.events)
        # Daño del depredador en ticks 20 y 40 (en el 60 muere antes
        # del paso de fauna): 30 - 2*4 = 22.
        self.assertEqual(sim.workers[1].hp, 22)
        self.assertEqual(sim.workers[2].hp, 22)
        # Tarea completada y cazadores IDLE.
        self.assertFalse(any(t.kind == "hunt"
                             for t in sim.tasks.values()))
        self.assertEqual(sim.workers[1].state, "IDLE")
        self.assertEqual(sim.workers[2].state, "IDLE")

    def test_hunt_prey_chase_corridor_exact_loot(self):
        # Pasillo: el brumol huye (210) y el cazador (220) lo alcanza
        # y lo sigue dentro de la adyacencia hasta golpear.
        hidden = [i for i in range(400) if i // 20 != 10]
        sim = make_sim(hidden=hidden)
        sim.spawn_creature("brumol", idx(sim, 16, 10))
        self.assertEqual(sim.order_hunt(1), (True, "ok"))
        self.assertTrue(run_until(
            sim, lambda: not sim.creatures[1].alive, 300))
        self.assertLessEqual(sim.tick_count, 300)
        self.assertEqual(sim.bank.amount(FOOD), 48)  # 40 + 8

    def test_order_hunt_validation_and_no_duplicate(self):
        sim = make_sim(fill=Biome.FOREST)
        self.assertEqual(sim.order_hunt(99),
                         (False, "unknown_creature"))
        sim.spawn_creature("brumol", idx(sim, 16, 10))
        self.assertEqual(sim.order_hunt(1), (True, "ok"))
        self.assertEqual(sim.order_hunt(1), (True, "ok"))
        hunts = [t for t in sim.tasks.values() if t.kind == "hunt"]
        self.assertEqual(len(hunts), 1)
        self.assertEqual(hunts[0].priority, 10)
        self.assertEqual(hunts[0].max_workers, HUNT_MAX_WORKERS)
        # Muerta: creature_dead (no unknown).
        sim.creatures[1].hp = 1
        teleport(sim, 1, idx(sim, 15, 10))
        self.assertTrue(run_until(
            sim, lambda: not sim.creatures[1].alive, 300))
        self.assertEqual(sim.order_hunt(1), (False, "creature_dead"))

    def test_assignment_at_most_two_hunters(self):
        sim = make_sim(fill=Biome.FOREST)
        sim.spawn_creature("barrocolmillos", idx(sim, 16, 10))
        sim.order_hunt(1)
        sim.tick()
        hunt = [t for t in sim.tasks.values() if t.kind == "hunt"][0]
        self.assertEqual(hunt.assigned_worker_ids, [1, 2])
        self.assertEqual(sim.workers[3].state, "IDLE")

    def test_loot_clamped_by_capacity(self):
        # Alimentos a 3 del tope y oro lleno: el exceso se pierde.
        sim = make_sim(fill=Biome.FOREST,
                       blocked=pocket_blocked(make_sim()),
                       resources={FOOD: 197, GOLD: 200})
        sim.spawn_creature("barrocolmillos", idx(sim, 16, 10))
        sim.creatures[1].hp = 5  # preparación: un golpe lo mata
        teleport(sim, 1, idx(sim, 15, 9))
        teleport(sim, 2, idx(sim, 15, 11))
        sim.order_hunt(1)
        self.assertTrue(run_until(
            sim, lambda: not sim.creatures[1].alive, 100))
        # Botín alimentos 14 -> solo entran 3; oro 3 -> no entra nada.
        self.assertEqual(sim.bank.amount(FOOD), 200)
        self.assertEqual(sim.bank.amount(GOLD), 200)


class TestFleeAndWander(unittest.TestCase):
    def test_prey_flees_predator_does_not(self):
        # Misma preparación: objetivo de deambulación al este y
        # trabajador al este a Chebyshev 2. La presa huye hacia el
        # oeste a su velocidad de huida; el depredador sigue
        # deambulando hacia el este a su velocidad normal.
        sim = make_sim()  # pradera
        sim.spawn_creature("brumol", idx(sim, 16, 10))
        creature = sim.creatures[1]
        creature.wander_target_idx = idx(sim, 19, 10)
        creature.wander_counter = 1
        teleport(sim, 1, idx(sim, 18, 10))
        start_x, start_y = creature.pos_milli_x, creature.pos_milli_y
        sim.tick()
        # Se mueve a velocidad de huida y nunca hacia el trabajador.
        moved = abs(creature.pos_milli_x - start_x) \
            + abs(creature.pos_milli_y - start_y)
        self.assertEqual(moved, 210)
        self.assertLessEqual(creature.pos_milli_x, start_x)
        # Y acaba fuera del radio de amenaza (Chebyshev > 2).
        self.assertTrue(run_until(
            sim,
            lambda: chebyshev(creature.cell_idx, idx(sim, 18, 10),
                              20) >= 3,
            30))

        sim = make_sim(fill=Biome.FOREST)
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        creature = sim.creatures[1]
        creature.wander_target_idx = idx(sim, 19, 10)
        creature.wander_counter = 1
        teleport(sim, 1, idx(sim, 18, 10))
        start_x = creature.pos_milli_x
        sim.tick()
        self.assertEqual(creature.pos_milli_x - start_x, 170)

    def test_wander_stays_on_transitable_discovered(self):
        sim = make_sim(fill=Biome.FOREST)
        sim.spawn_creature("brumol", idx(sim, 16, 10))
        creature = sim.creatures[1]
        for _ in range(1000):
            sim.tick()
            self.assertTrue(sim.registry.is_discovered(
                creature.cell_idx))
            self.assertEqual(sim.grid.states[creature.cell_idx],
                             TileState.REVEALED)
            self.assertNotIn(creature.cell_idx, sim.building_cells)


class TestPredatorAndWorkerHp(unittest.TestCase):
    def test_predator_damages_adjacent_non_hunter(self):
        # Trabajador IDLE en diagonal al depredador fijado: daño en
        # el tick 20 aunque no cace.
        sim = make_sim(fill=Biome.FOREST,
                       blocked=pocket_blocked(make_sim()))
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        teleport(sim, 1, idx(sim, 15, 9))
        sim.run_ticks(19)
        self.assertEqual(sim.workers[1].hp, 30)
        sim.tick()  # tick 20
        self.assertEqual(sim.workers[1].hp, 26)

    def test_hunter_flees_at_low_hp_and_waits_for_regen(self):
        # Semilla 3: huida limpia sin daño extra por el camino.
        sim = make_sim(fill=Biome.FOREST, seed=3)
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        hunter = teleport(sim, 1, idx(sim, 15, 10))
        hunter.hp = 12
        sim.workers[2].hp = 1  # no elegibles para cazar (hp <= 8)
        sim.workers[3].hp = 1
        sim.order_hunt(1)
        fled_at = arrived_at = reassigned_at = None
        for _ in range(400):
            sim.tick()
            task = sim.tasks.get(hunter.task_id)
            if hunter.hp <= WORKER_FLEE_HP:
                # Nunca asignado a cazar con hp <= 8.
                self.assertFalse(task is not None
                                 and task.kind == "hunt")
            if fled_at is None and hunter.fleeing:
                fled_at = sim.tick_count
                self.assertEqual(hunter.hp, 8)  # 12 - 4 en tick 20
                self.assertEqual(hunter.state, "RETURNING")
                hunt = [t for t in sim.tasks.values()
                        if t.kind == "hunt"][0]
                self.assertEqual(hunt.assigned_worker_ids, [])
            if fled_at and arrived_at is None and not hunter.fleeing \
                    and hunter.state == "IDLE":
                arrived_at = sim.tick_count
                self.assertEqual(hunter.hp, 8)  # sin regenerar huyendo
                self.assertLessEqual(
                    chebyshev(hunter.cell_idx, sim.world.start_cell,
                              20), 1)
            if arrived_at and hunter.task_id >= 0:
                reassigned_at = sim.tick_count
                self.assertGreater(hunter.hp, WORKER_FLEE_HP)
                break
        self.assertEqual(fled_at, 20)
        self.assertIsNotNone(arrived_at)
        self.assertIsNotNone(reassigned_at)

    def test_worker_death_frees_task_and_drops_population(self):
        # Recolectando en diagonal al depredador fijado, con hp 4:
        # el golpe del tick 20 lo mata.
        deposit = idx(make_sim(), 15, 9)
        sim = make_sim(fill=Biome.FOREST,
                       blocked=pocket_blocked(make_sim()),
                       deposits={deposit: (WOOD, 50)})
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        worker = teleport(sim, 1, deposit)
        worker.hp = 4
        worker.carry_resource = WOOD
        worker.carry_amount = 5
        sim.order_move(2, idx(sim, 0, 0))
        sim.order_move(3, idx(sim, 0, 19))
        self.assertEqual(sim.order_gather(deposit), (True, "ok"))
        self.assertEqual(sim.population, 3)
        self.assertTrue(run_until(sim, lambda: not worker.alive, 60))
        self.assertEqual(sim.tick_count, 20)
        self.assertEqual(worker.hp, 0)
        self.assertEqual(worker.carry_amount, 0)  # carga perdida
        self.assertEqual(sim.population, 2)
        self.assertIn(("worker_died", 1), sim.events)
        gather = [t for t in sim.tasks.values()
                  if t.kind == "gather"][0]
        self.assertEqual(gather.assigned_worker_ids, [])
        # No se puede ordenar a un muerto.
        self.assertEqual(sim.order_move(1, idx(sim, 10, 12)),
                         (False, "unknown_worker"))
        self.assertEqual(sim.order_stop_worker(1),
                         (False, "unknown_worker"))

    def test_hp_regeneration_exact_ticks(self):
        sim = make_sim()
        worker = sim.workers[1]
        worker.hp = 20
        sim.run_ticks(49)
        self.assertEqual(worker.hp, 20)
        sim.tick()  # 50 ticks elegibles: +1
        self.assertEqual(worker.hp, 21)
        sim.run_ticks(50)
        self.assertEqual(worker.hp, 22)

    def test_no_regeneration_while_hunting(self):
        sim = make_sim(fill=Biome.FOREST,
                       blocked=pocket_blocked(make_sim()))
        sim.spawn_creature("sombraulla", idx(sim, 16, 10))
        sim.creatures[1].hp = 1000  # preparación: la caza no acaba
        hunter = teleport(sim, 1, idx(sim, 15, 9))
        hunter.hp = 20
        teleport(sim, 2, idx(sim, 15, 11))
        sim.order_hunt(1)
        sim.run_ticks(19)  # antes del daño del depredador (tick 20)
        self.assertEqual(hunter.hp, 20)
        self.assertEqual(hunter.regen_counter, 0)


class TestHuntZone(unittest.TestCase):
    def test_zone_validation_and_no_duplicate(self):
        sim = make_sim(hidden=[idx(make_sim(), 18, 18)])
        self.assertEqual(sim.order_hunt_zone(-1),
                         (False, "out_of_bounds"))
        self.assertEqual(sim.order_hunt_zone(idx(sim, 18, 18)),
                         (False, "not_discovered"))
        self.assertEqual(sim.order_hunt_zone(idx(sim, 16, 10)),
                         (True, "ok"))
        self.assertEqual(sim.order_hunt_zone(idx(sim, 16, 10)),
                         (True, "ok"))
        zones = [t for t in sim.tasks.values() if t.kind == "hunt"]
        self.assertEqual(len(zones), 1)
        self.assertEqual(zones[0].zone_cell, idx(sim, 16, 10))

    def test_zone_without_prey_completes(self):
        sim = make_sim(fill=Biome.FOREST)
        sim.order_hunt_zone(idx(sim, 16, 10))
        sim.tick()  # limpieza: sin presas en la zona, completa
        self.assertFalse(any(t.kind == "hunt"
                             for t in sim.tasks.values()))
        self.assertTrue(any(e[0] == "task_completed"
                            for e in sim.events))

    def test_zone_retargets_and_finishes(self):
        # Recinto cerrado dentro de la zona con dos barrocolmillos;
        # un tercero fuera de la zona no se toca.
        base = make_sim()
        blocked = []
        for x in range(13, 20):
            blocked += [idx(base, x, 7), idx(base, x, 13)]
        for y in range(7, 14):
            blocked += [idx(base, 13, y), idx(base, 19, y)]
        sim = make_sim(fill=Biome.FOREST, blocked=blocked)
        sim.spawn_creature("barrocolmillos", idx(sim, 16, 10))
        sim.spawn_creature("barrocolmillos", idx(sim, 18, 12))
        sim.spawn_creature("barrocolmillos", idx(sim, 10, 18))
        teleport(sim, 1, idx(sim, 14, 10))
        teleport(sim, 2, idx(sim, 14, 11))
        self.assertEqual(sim.order_hunt_zone(idx(sim, 16, 10)),
                         (True, "ok"))
        self.assertTrue(run_until(
            sim,
            lambda: not any(t.kind == "hunt"
                            for t in sim.tasks.values()),
            1000))
        self.assertFalse(sim.creatures[1].alive)
        self.assertFalse(sim.creatures[2].alive)
        self.assertTrue(sim.creatures[3].alive)  # fuera de la zona
        hunted = [e for e in sim.events if e[0] == "creature_hunted"]
        self.assertEqual(len(hunted), 2)
        # Botín exacto de dos barrocolmillos.
        self.assertEqual(sim.bank.amount(FOOD), 40 + 28)
        self.assertEqual(sim.bank.amount(GOLD), 20 + 6)


class TestFaunaRegeneration(unittest.TestCase):
    def test_fauna_regenerates_after_hunting_under_cap(self):
        sim = make_sim(fill=Biome.FOREST)
        sim.spawn_creature("brumol", idx(sim, 16, 10))
        sim.creatures[1].hp = 5  # preparación: muere de un golpe
        sim.order_hunt(1)
        dead_at = None
        spawned = 1
        for _ in range(3000):
            sim.tick()
            self.assertLessEqual(len(sim.alive_creatures),
                                 sim.fauna_cap)
            if dead_at is None and not sim.creatures[1].alive:
                dead_at = sim.tick_count
            spawned = len([e for e in sim.events
                           if e[0] == "creature_spawned"])
            if dead_at is not None and spawned >= 2:
                break
        self.assertIsNotNone(dead_at)
        self.assertGreaterEqual(spawned, 2)
        self.assertTrue(sim.alive_creatures)


if __name__ == "__main__":
    unittest.main()
