"""Pruebas del espejo Python de Fase 3 (settlement_reference).

Mapas controlados construidos a mano (WorldData/GridData +
MinesweeperGame.from_prebuilt con peligros conocidos) más integración
con generate_match de Fase 2. Cantidades y ticks exactos según la spec:
movimiento 220 milésimas/tick (5 ticks por casilla), recolección
10 ticks/unidad (7 con taller), producción por periodo, etc.
"""
import unittest

from minesweeper_reference import (
    GridData, MinesweeperGame, TileContent, TileState, compute_numbers,
)
from world_reference import (
    Biome, DiscoveryRegistry, ResourceType, WorldData, generate_match,
)
from settlement_reference import (
    BUILDING_CATALOG, SettlementSim, ResourceBank, adjacent4,
    cell_center_milli, demolish_refund, find_path, hp_max_for_level,
    is_transitable, production_period_for_level, upgrade_cost,
    validate_placement,
)

WOOD = ResourceType.WOOD
STONE = ResourceType.STONE
IRON = ResourceType.IRON
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL


def make_sim(width=20, height=20, start=(10, 10), biomes=None,
             blocked=(), deposits=None, dangers=(), hidden=(),
             flagged=(), auto=False, resources=None):
    """Sim sobre mapa controlado: pradera revelada salvo lo indicado."""
    world = WorldData(width, height, 1)
    world.start_cell = world.index(*start)
    for idx, biome in (biomes or {}).items():
        world.biomes[idx] = biome
    for idx in blocked:
        world.blocked[idx] = 1
    for idx, (resource, amount) in (deposits or {}).items():
        world.resources[idx] = resource
        world.resource_amounts[idx] = amount
    grid = GridData(width, height)
    for idx in dangers:
        grid.contents[idx] = TileContent.DANGER
    compute_numbers(grid)
    revealed = []
    for idx in range(width * height):
        if world.blocked[idx]:
            grid.states[idx] = TileState.BLOCKED
        elif idx in flagged:
            grid.states[idx] = TileState.FLAGGED
        elif idx in hidden or idx in dangers:
            grid.states[idx] = TileState.HIDDEN
        else:
            grid.states[idx] = TileState.REVEALED
            revealed.append(idx)
    game = MinesweeperGame.from_prebuilt(grid, len(dangers), 1)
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


def send_others_far(sim, keep=1):
    """Ocupa a los demás trabajadores con órdenes move a esquinas."""
    corners = [idx(sim, 0, 0), idx(sim, sim.world.width - 1, 0),
               idx(sim, 0, sim.world.height - 1),
               idx(sim, sim.world.width - 1, sim.world.height - 1)]
    n = 0
    for worker_id in sorted(sim.workers):
        if worker_id == keep:
            continue
        ok, reason = sim.order_move(worker_id, corners[n])
        assert ok, reason
        n += 1


def build_now(sim, building_id, cell, builder=1):
    """Coloca y completa la obra en 1 tick (progreso pre-cargado solo
    como preparación; la finalización pasa por la lógica real)."""
    send_others_far(sim, keep=builder)
    adjacent = [n for n in adjacent4(cell, sim.world.width,
                                     sim.world.height)
                if is_transitable(sim.world, sim.grid, sim.registry,
                                  sim.building_cells, n)]
    teleport(sim, builder, sorted(adjacent)[0])
    ok, reason = sim.place_building(building_id, cell)
    assert ok, reason
    building = [b for b in sim.buildings.values()
                if b.cell == cell][0]
    building.build_progress = building.build_work - 1
    sim.tick()
    assert building.state == "built", building.state
    return building


def numbers_invariant(test, sim):
    grid = sim.grid
    for cell in range(grid.width * grid.height):
        expected = sum(1 for n in grid.neighbor_indices(cell)
                       if grid.is_danger(n))
        test.assertEqual(grid.numbers[cell], expected)


class TestEconomy(unittest.TestCase):
    def test_can_afford_and_atomic_spend(self):
        bank = ResourceBank({WOOD: 50, STONE: 10}, capacity=200)
        self.assertTrue(bank.can_afford({WOOD: 50, STONE: 10}))
        self.assertFalse(bank.can_afford({WOOD: 51}))
        self.assertFalse(bank.spend({WOOD: 50, STONE: 11}))
        # Atómico: no gastó nada.
        self.assertEqual(bank.amount(WOOD), 50)
        self.assertEqual(bank.amount(STONE), 10)
        self.assertTrue(bank.spend({WOOD: 50, STONE: 10}))
        self.assertEqual(bank.amount(WOOD), 0)
        self.assertEqual(bank.amount(STONE), 0)

    def test_spend_never_negative(self):
        bank = ResourceBank({WOOD: 5}, capacity=200)
        for _ in range(3):
            bank.spend({WOOD: 5})
        self.assertEqual(bank.amount(WOOD), 0)
        self.assertFalse(bank.spend({WOOD: 1}))
        self.assertEqual(bank.amount(WOOD), 0)

    def test_add_clamps_to_capacity(self):
        bank = ResourceBank({WOOD: 190}, capacity=200)
        self.assertEqual(bank.add(WOOD, 25), 10)
        self.assertEqual(bank.amount(WOOD), 200)
        self.assertEqual(bank.add(WOOD, 5), 0)
        self.assertEqual(bank.add(STONE, 500), 200)

    def test_capacity_drop_conserves_stored(self):
        bank = ResourceBank({WOOD: 350}, capacity=400)
        bank.set_capacity(200)
        self.assertEqual(bank.amount(WOOD), 350)  # se conserva
        self.assertEqual(bank.add(WOOD, 10), 0)   # no añade
        bank.spend({WOOD: 200})
        self.assertEqual(bank.amount(WOOD), 150)
        self.assertEqual(bank.add(WOOD, 100), 50)  # hasta la capacidad
        self.assertEqual(bank.amount(WOOD), 200)

    def test_catalog_complete(self):
        expected = {
            "command_center", "house", "warehouse", "farm", "mine",
            "barracks", "defensive_tower", "wall", "gate", "workshop",
            "smithy", "watchtower",
        }
        self.assertEqual(set(BUILDING_CATALOG), expected)
        for entry in BUILDING_CATALOG.values():
            for field in ("id", "name", "cost", "build_work", "hp",
                          "buildable", "max_level", "pop_bonus",
                          "capacity_bonus", "dropoff", "producer",
                          "production_period", "terrain", "prereq"):
                self.assertIn(field, entry)
        self.assertEqual(BUILDING_CATALOG["house"]["cost"], {WOOD: 30})
        self.assertEqual(BUILDING_CATALOG["wall"]["max_level"], 1)
        self.assertFalse(BUILDING_CATALOG["command_center"]["buildable"])

    def test_level_formulas(self):
        self.assertEqual(hp_max_for_level("house", 1), 120)
        self.assertEqual(hp_max_for_level("house", 2), 180)
        self.assertEqual(hp_max_for_level("house", 3), 240)
        self.assertEqual(production_period_for_level(20, 1), 20)
        self.assertEqual(production_period_for_level(20, 2), 16)
        self.assertEqual(production_period_for_level(20, 3), 13)
        self.assertEqual(upgrade_cost("house", 1), {WOOD: 30})
        self.assertEqual(upgrade_cost("house", 2), {WOOD: 60})
        self.assertEqual(demolish_refund("house"), {WOOD: 15})
        self.assertEqual(demolish_refund("warehouse"),
                         {WOOD: 20, STONE: 5})


class TestPlacement(unittest.TestCase):
    def test_valid_placement_charges_and_creates_task(self):
        sim = make_sim()
        cell = idx(sim, 12, 10)
        self.assertEqual(sim.placement_reason("house", cell), "")
        self.assertEqual(sim.place_building("house", cell), (True, "ok"))
        self.assertEqual(sim.bank.amount(WOOD), 30)  # 60 - 30
        building = [b for b in sim.buildings.values()
                    if b.building_id == "house"][0]
        self.assertEqual(building.state, "site")
        self.assertEqual(building.build_progress, 0)
        self.assertEqual(sim.grid.states[cell], TileState.OCCUPIED)
        tasks = [t for t in sim.tasks.values() if t.kind == "build"]
        self.assertEqual(len(tasks), 1)
        self.assertEqual(tasks[0].priority, 5)
        self.assertEqual(tasks[0].max_workers, 3)
        self.assertIn(("building_placed", building.instance_id, cell),
                      sim.events)
        # Efectos solo al completar: población sigue en 5.
        self.assertEqual(sim.pop_cap, 5)

    def test_unknown_and_not_buildable(self):
        sim = make_sim()
        cell = idx(sim, 12, 10)
        self.assertEqual(sim.place_building("castle", cell),
                         (False, "unknown_building"))
        self.assertEqual(sim.place_building("command_center", cell),
                         (False, "not_buildable"))
        # Orden: unknown/not_buildable antes que out_of_bounds.
        self.assertEqual(sim.placement_reason("castle", -1),
                         "unknown_building")
        self.assertEqual(sim.placement_reason("command_center", -1),
                         "not_buildable")

    def test_out_of_bounds(self):
        sim = make_sim()
        self.assertEqual(sim.placement_reason("house", -1),
                         "out_of_bounds")
        self.assertEqual(sim.placement_reason("house", 400),
                         "out_of_bounds")

    def test_not_discovered(self):
        sim = make_sim(hidden={idx(make_sim(), 15, 15)})
        cell = idx(sim, 15, 15)
        self.assertFalse(sim.registry.is_discovered(cell))
        self.assertEqual(sim.placement_reason("house", cell),
                         "not_discovered")

    def test_not_revealed_hidden_and_flagged(self):
        sim = make_sim(hidden={315}, flagged={316})
        # 315 = (15,15), 316 = (16,15): descubiertas a mano, no reveladas.
        sim.registry.discovered[315] = 1
        sim.registry.discovered[316] = 1
        self.assertEqual(sim.placement_reason("house", 315),
                         "not_revealed")
        self.assertEqual(sim.placement_reason("house", 316),
                         "not_revealed")

    def test_blocked_terrain(self):
        sim = make_sim(blocked={idx(make_sim(), 12, 10)})
        cell = idx(sim, 12, 10)
        self.assertTrue(sim.registry.is_discovered(cell))
        self.assertEqual(sim.placement_reason("house", cell),
                         "blocked_terrain")

    def test_deposit_present(self):
        sim = make_sim(deposits={212: (WOOD, 50)})
        self.assertEqual(sim.placement_reason("house", 212),
                         "deposit_present")

    def test_occupied(self):
        sim = make_sim()
        self.assertEqual(
            sim.placement_reason("house", sim.world.start_cell),
            "occupied")
        cell = idx(sim, 12, 10)
        sim.place_building("house", cell)
        self.assertEqual(sim.placement_reason("house", cell), "occupied")

    def test_invalid_terrain_farm(self):
        sim = make_sim(biomes={212: Biome.FOREST, 213: Biome.COAST})
        self.assertEqual(sim.placement_reason("farm", 212),
                         "invalid_terrain")
        self.assertEqual(sim.placement_reason("farm", 213), "")
        self.assertEqual(sim.placement_reason("farm", 214), "")  # pradera

    def test_invalid_terrain_mine_and_adjacent_deposit(self):
        sim = make_sim(deposits={233: (STONE, 50), 254: (WOOD, 50)})
        # 212 pradera sin depósito piedra/hierro adyacente (233 es (13,11),
        # adyacente diagonal de 212=(12,10): sí vale).
        self.assertEqual(sim.placement_reason("mine", 212), "")
        # 216=(16,10): adyacentes (8) sin piedra/hierro.
        self.assertEqual(sim.placement_reason("mine", 216),
                         "invalid_terrain")
        sim2 = make_sim(biomes={212: Biome.MOUNTAIN, 213: Biome.DESERT,
                                214: Biome.SNOW})
        for cell in (212, 213, 214):
            self.assertEqual(sim2.placement_reason("mine", cell), "")

    def test_invalid_terrain_river_general(self):
        sim = make_sim(biomes={212: Biome.RIVER, 213: Biome.WATER})
        self.assertEqual(sim.placement_reason("house", 212),
                         "invalid_terrain")
        # Agua sin bloquear a mano: terreno inválido general.
        self.assertEqual(sim.placement_reason("house", 213),
                         "invalid_terrain")

    def test_missing_prereq_barracks(self):
        sim = make_sim(resources={WOOD: 200, STONE: 200, IRON: 50})
        cell = idx(sim, 12, 10)
        self.assertEqual(sim.placement_reason("barracks", cell),
                         "missing_prereq")
        # Una casa en obra no basta: debe estar en pie.
        sim.place_building("house", idx(sim, 8, 10))
        self.assertEqual(sim.placement_reason("barracks", cell),
                         "missing_prereq")
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        house.state = "built"
        self.assertEqual(sim.placement_reason("barracks", cell), "")

    def test_cannot_afford(self):
        sim = make_sim(resources={WOOD: 10})
        self.assertEqual(sim.placement_reason("house", idx(sim, 12, 10)),
                         "cannot_afford")
        self.assertEqual(sim.bank.amount(WOOD), 10)  # sin cobro parcial

    def test_blocks_path_bottleneck(self):
        # Muro de bloqueadas en x=4 con un hueco en (4,2); depósito al
        # otro lado. Construir en el hueco deja el depósito inalcanzable.
        width = 9
        blocked = {y * width + 4 for y in range(5) if y != 2}
        deposit = 2 * width + 7
        sim = make_sim(width=width, height=5, start=(1, 2),
                       blocked=blocked, deposits={deposit: (WOOD, 50)})
        gap = 2 * width + 4
        self.assertEqual(sim.placement_reason("wall", gap), "blocks_path")
        self.assertEqual(sim.place_building("wall", gap),
                         (False, "blocks_path"))
        # Fuera del cuello de botella sí se puede.
        self.assertEqual(sim.placement_reason("wall", 0), "")
        self.assertEqual(sim.place_building("wall", 0), (True, "ok"))

    def test_validate_placement_function_direct(self):
        sim = make_sim()
        reason = validate_placement(
            sim.world, sim.grid, sim.registry, sim.bank,
            list(sim.buildings.values()), "house", idx(sim, 12, 10))
        self.assertEqual(reason, "")


class TestPathfinding(unittest.TestCase):
    def test_straight_path_exact_cost(self):
        sim = make_sim(width=7, height=5, start=(0, 2))
        result = find_path(sim.world, sim.grid, sim.registry, set(),
                           14, 20)
        self.assertEqual(result["path"], [15, 16, 17, 18, 19, 20])
        self.assertEqual(result["cost"], 60)  # 6 casillas pradera x10

    def test_no_route(self):
        blocked = {y * 7 + 3 for y in range(5)}
        sim = make_sim(width=7, height=5, start=(0, 2), blocked=blocked)
        result = find_path(sim.world, sim.grid, sim.registry, set(),
                           14, 20)
        self.assertEqual(result, {"path": [], "cost": -1})

    def test_biome_cost_detour(self):
        # Directo por montaña: 18*3 + 10 = 64. Rodeo por pradera: 60.
        biomes = {6: Biome.MOUNTAIN, 7: Biome.MOUNTAIN,
                  8: Biome.MOUNTAIN}  # (1,1),(2,1),(3,1) en 5x3
        sim = make_sim(width=5, height=3, start=(0, 1), biomes=biomes)
        result = find_path(sim.world, sim.grid, sim.registry, set(),
                           5, 9)
        self.assertEqual(result["cost"], 60)
        # Desempate determinista: rodeo norte (índices menores).
        self.assertEqual(result["path"], [0, 1, 2, 3, 4, 9])

    def test_goal_adjacent_ok(self):
        sim = make_sim(width=7, height=5, start=(0, 2))
        goal = 17  # (3,2), ocupado por edificio
        result = find_path(sim.world, sim.grid, sim.registry, {goal},
                           16, goal, goal_adjacent_ok=True)
        self.assertEqual(result, {"path": [], "cost": 0})  # ya adyacente
        result = find_path(sim.world, sim.grid, sim.registry, {goal},
                           14, goal, goal_adjacent_ok=True)
        self.assertEqual(result["path"], [15, 16])
        self.assertEqual(result["cost"], 20)
        # Sin goal_adjacent_ok no hay ruta a casilla con edificio.
        result = find_path(sim.world, sim.grid, sim.registry, {goal},
                           14, goal)
        self.assertEqual(result["cost"], -1)

    def test_hidden_and_flagged_not_transitable(self):
        sim = make_sim(width=7, height=5, start=(0, 2),
                       hidden={17}, flagged={18})
        sim.registry.discovered[17] = 1
        sim.registry.discovered[18] = 1
        for goal in (17, 18):
            result = find_path(sim.world, sim.grid, sim.registry, set(),
                               14, goal)
            self.assertEqual(result["cost"], -1)

    def test_start_inside_building_can_exit(self):
        sim = make_sim(width=7, height=5, start=(3, 2))
        start = sim.world.start_cell
        result = find_path(sim.world, sim.grid, sim.registry, {start},
                           start, 20)
        self.assertEqual(result["cost"], 30)
        self.assertEqual(result["path"][-1], 20)

    def test_deposit_cell_transitable_river_cost(self):
        sim = make_sim(width=7, height=5, start=(0, 2),
                       deposits={17: (WOOD, 10)},
                       biomes={15: Biome.RIVER})
        result = find_path(sim.world, sim.grid, sim.registry, set(),
                           14, 17)
        self.assertEqual(result["path"], [15, 16, 17])
        self.assertEqual(result["cost"], 20 + 10 + 10)  # río 20


class TestConstruction(unittest.TestCase):
    def test_build_with_three_builders_exact(self):
        sim = make_sim()
        cell = idx(sim, 12, 10)
        teleport(sim, 1, idx(sim, 12, 9))
        teleport(sim, 2, idx(sim, 11, 10))
        teleport(sim, 3, idx(sim, 13, 10))
        sim.place_building("house", cell)
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        sim.run_ticks(33)
        self.assertEqual(house.build_progress, 99)  # 3/tick
        self.assertEqual(house.state, "site")
        self.assertEqual(sim.pop_cap, 5)  # efecto aún no
        sim.tick()  # el primer constructor cruza el umbral y libera
        self.assertEqual(house.state, "built")
        self.assertEqual(house.build_progress, 100)
        self.assertEqual(sim.pop_cap, 9)
        self.assertTrue(all(w.state == "IDLE"
                            for w in sim.workers.values()))
        completed = [e for e in sim.events
                     if e[0] == "building_completed"]
        self.assertEqual(len(completed), 1)

    def test_build_with_one_builder_exact(self):
        sim = make_sim()
        send_others_far(sim, keep=1)
        cell = idx(sim, 12, 10)
        teleport(sim, 1, idx(sim, 11, 10))
        sim.place_building("house", cell)
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        sim.run_ticks(99)
        self.assertEqual(house.build_progress, 99)
        self.assertEqual(house.state, "site")
        sim.tick()
        self.assertEqual(house.state, "built")
        self.assertEqual(sim.pop_cap, 9)

    def test_warehouse_capacity_only_when_built(self):
        sim = make_sim()
        cell = idx(sim, 12, 10)
        sim.place_building("warehouse", cell)
        self.assertEqual(sim.capacity, 200)
        warehouse = [b for b in sim.buildings.values()
                     if b.building_id == "warehouse"][0]
        warehouse.build_progress = warehouse.build_work - 1
        teleport(sim, 1, idx(sim, 11, 10))
        send_others_far(sim, keep=1)
        sim.tick()
        self.assertEqual(warehouse.state, "built")
        self.assertEqual(sim.capacity, 400)

    def test_builder_travels_to_site(self):
        sim = make_sim()
        cell = idx(sim, 14, 10)
        sim.place_building("wall", cell)  # work 40, piedra 10
        wall = [b for b in sim.buildings.values()
                if b.building_id == "wall"][0]
        sim.run_ticks(300)
        self.assertEqual(wall.state, "built")
        # La muralla bloquea el paso (celda con edificio).
        result = find_path(sim.world, sim.grid, sim.registry,
                           sim.building_cells, idx(sim, 13, 10), cell)
        self.assertEqual(result["cost"], -1)


class TestGather(unittest.TestCase):
    def test_gather_and_transport_exact_amounts(self):
        # Mapa grande: los otros trabajadores tardan >215 ticks en ir
        # a las esquinas y volver, así no se suman a la recolección.
        deposit = 20 * 40 + 22
        sim = make_sim(width=40, height=40, start=(20, 20),
                       deposits={deposit: (WOOD, 25)},
                       resources={WOOD: 0})
        send_others_far(sim, keep=1)
        worker = teleport(sim, 1, deposit)  # sobre el depósito
        self.assertEqual(sim.order_gather(deposit), (True, "ok"))
        sim.run_ticks(9)
        self.assertEqual(worker.carry_amount, 0)
        self.assertEqual(sim.world.resource_amounts[deposit], 25)
        sim.tick()  # tick 10: primera unidad
        self.assertEqual(worker.carry_amount, 1)
        self.assertEqual(worker.carry_resource, WOOD)
        self.assertEqual(sim.world.resource_amounts[deposit], 24)
        sim.run_ticks(90)  # tick 100: carga llena (10)
        self.assertEqual(worker.carry_amount, 10)
        self.assertEqual(sim.world.resource_amounts[deposit], 15)
        self.assertEqual(worker.state, "RETURNING")
        sim.run_ticks(5)  # 1 casilla al dropoff y entrega
        self.assertEqual(sim.bank.amount(WOOD), 10)
        self.assertEqual(worker.carry_amount, 0)
        self.assertEqual(worker.cell_idx, idx(sim, 21, 20))
        sim.run_ticks(5)  # vuelta al depósito
        self.assertEqual(worker.cell_idx, deposit)
        self.assertEqual(worker.state, "WORKING")
        sim.run_ticks(100)  # segunda carga completa
        self.assertEqual(worker.carry_amount, 10)
        self.assertEqual(sim.world.resource_amounts[deposit], 5)
        sim.run_ticks(5)
        self.assertEqual(sim.bank.amount(WOOD), 20)

    def test_deposit_exhausted_task_completes_after_delivery(self):
        sim = make_sim(deposits={212: (WOOD, 3)}, resources={WOOD: 0})
        send_others_far(sim, keep=1)
        worker = teleport(sim, 1, 212)
        sim.order_gather(212)
        sim.run_ticks(30)
        self.assertEqual(worker.carry_amount, 3)
        self.assertEqual(sim.world.resources[212], ResourceType.NONE)
        self.assertEqual(sim.world.resource_amounts[212], 0)
        # La tarea sigue abierta hasta entregar.
        self.assertTrue(any(t.kind == "gather"
                            for t in sim.tasks.values()))
        sim.run_ticks(5)
        self.assertEqual(sim.bank.amount(WOOD), 3)
        self.assertEqual(worker.state, "IDLE")
        self.assertFalse(any(t.kind == "gather"
                             for t in sim.tasks.values()))
        self.assertTrue(any(e[0] == "task_completed"
                            for e in sim.events))

    def test_assignment_never_exceeds_max_workers(self):
        sim = make_sim(deposits={212: (WOOD, 100)})
        sim.order_gather(212)
        sim.tick()
        task = [t for t in sim.tasks.values() if t.kind == "gather"][0]
        self.assertEqual(len(task.assigned_worker_ids), 2)
        idle = [w for w in sim.workers.values() if w.state == "IDLE"]
        self.assertEqual(len(idle), 1)
        sim.run_ticks(50)
        self.assertLessEqual(len(task.assigned_worker_ids), 2)

    def test_order_gather_rejections(self):
        sim = make_sim(deposits={212: (WOOD, 10)}, hidden={315})
        self.assertEqual(sim.order_gather(-1), (False, "out_of_bounds"))
        self.assertEqual(sim.order_gather(315),
                         (False, "not_discovered"))
        self.assertEqual(sim.order_gather(idx(sim, 12, 12)),
                         (False, "no_deposit"))
        # Depósito descubierto pero oculto.
        sim.world.resources[315] = WOOD
        sim.world.resource_amounts[315] = 10
        sim.registry.discovered[315] = 1
        self.assertEqual(sim.order_gather(315), (False, "not_revealed"))

    def test_duplicate_gather_order_raises_priority(self):
        sim = make_sim(deposits={212: (WOOD, 100)})
        sim.order_gather(212)
        sim.order_gather(212)
        tasks = [t for t in sim.tasks.values() if t.kind == "gather"]
        self.assertEqual(len(tasks), 1)
        self.assertEqual(tasks[0].priority, 10)

    def test_waiting_when_bank_full_then_delivers(self):
        sim = make_sim(deposits={212: (WOOD, 5)},
                       resources={WOOD: 200})
        send_others_far(sim, keep=1)
        worker = teleport(sim, 1, 212)
        sim.order_gather(212)
        sim.run_ticks(50)  # recoge 5
        self.assertEqual(worker.carry_amount, 5)
        sim.run_ticks(5)  # llega al dropoff, no cabe
        self.assertEqual(worker.state, "WAITING")
        self.assertEqual(worker.carry_amount, 5)
        self.assertEqual(sim.bank.amount(WOOD), 200)
        sim.bank.spend({WOOD: 5})
        sim.tick()  # reintenta y entrega
        self.assertEqual(sim.bank.amount(WOOD), 200)
        self.assertEqual(worker.carry_amount, 0)
        self.assertEqual(worker.state, "IDLE")

    def test_workshop_speeds_gather(self):
        sim = make_sim(deposits={232: (WOOD, 50)})
        build_now(sim, "workshop", idx(sim, 12, 10))
        self.assertEqual(sim.gather_ticks, 7)
        worker = teleport(sim, 1, 232)
        sim.order_gather(232)
        sim.run_ticks(6)
        self.assertEqual(worker.carry_amount, 0)
        sim.tick()  # 7 ticks/unidad con taller
        self.assertEqual(worker.carry_amount, 1)

    def test_auto_assign_creates_gather(self):
        sim = make_sim(deposits={212: (WOOD, 50)}, auto=True,
                       resources={WOOD: 0})
        sim.tick()
        tasks = [t for t in sim.tasks.values() if t.kind == "gather"]
        self.assertEqual(len(tasks), 1)
        self.assertEqual(tasks[0].priority, 0)
        self.assertEqual(len(tasks[0].assigned_worker_ids), 2)
        sim.run_ticks(400)
        self.assertEqual(sim.bank.amount(WOOD), 50)
        self.assertEqual(sim.world.resource_amounts[212], 0)

    def test_assignment_priority_player_over_auto_build(self):
        sim = make_sim(deposits={212: (WOOD, 100)})
        sim.place_building("house", idx(sim, 8, 10))  # build prioridad 5
        sim.order_gather(212)  # jugador prioridad 10
        sim.tick()
        gather = [t for t in sim.tasks.values()
                  if t.kind == "gather"][0]
        build = [t for t in sim.tasks.values() if t.kind == "build"][0]
        self.assertEqual(gather.assigned_worker_ids, [1, 2])
        self.assertEqual(build.assigned_worker_ids, [3])

    def test_auto_assign_off_leaves_idle(self):
        sim = make_sim(deposits={212: (WOOD, 50)}, auto=False)
        sim.run_ticks(20)
        self.assertEqual(sim.tasks, {})
        self.assertTrue(all(w.state == "IDLE"
                            for w in sim.workers.values()))


class TestWorkersAndTraining(unittest.TestCase):
    def test_initial_state(self):
        sim = make_sim()
        self.assertEqual(len(sim.workers), 3)
        self.assertEqual(sim.population, 3)
        self.assertEqual(sim.pop_cap, 5)
        self.assertEqual(sim.capacity, 200)
        self.assertEqual(sim.bank.amounts, [0, 60, 30, 0, 20, 40, 0])
        command = sim.command_center
        self.assertEqual(command.cell, sim.world.start_cell)
        self.assertEqual(command.state, "built")
        self.assertEqual(command.hp, 500)
        # Adyacentes de menor índice: norte, oeste, este.
        cells = [sim.workers[i].cell_idx for i in (1, 2, 3)]
        self.assertEqual(cells, [idx(sim, 10, 9), idx(sim, 9, 10),
                                 idx(sim, 11, 10)])
        for worker in sim.workers.values():
            self.assertEqual(worker.hp, 30)
            self.assertEqual(worker.state, "IDLE")

    def test_train_worker_cost_and_spawn_timing(self):
        sim = make_sim()
        self.assertEqual(sim.order_train_worker(), (True, "ok"))
        self.assertEqual(sim.bank.amount(FOOD), 20)  # 40 - 20
        self.assertEqual(sim.bank.amount(GOLD), 15)  # 20 - 5
        self.assertEqual(sim.population, 4)  # cuenta la cola
        sim.run_ticks(99)
        self.assertEqual(len(sim.workers), 3)
        sim.tick()  # tick 100: spawn
        self.assertEqual(len(sim.workers), 4)
        self.assertEqual(sim.workers[4].cell_idx, idx(sim, 10, 9))
        self.assertIn(("worker_trained", 4), sim.events)
        self.assertEqual(sim.population, 4)

    def test_train_population_cap_and_cost(self):
        sim = make_sim(resources={FOOD: 200, GOLD: 200})
        self.assertEqual(sim.order_train_worker(), (True, "ok"))
        self.assertEqual(sim.order_train_worker(), (True, "ok"))
        self.assertEqual(sim.population, 5)
        self.assertEqual(sim.order_train_worker(),
                         (False, "population_cap"))
        sim2 = make_sim(resources={FOOD: 10, GOLD: 200})
        self.assertEqual(sim2.order_train_worker(),
                         (False, "cannot_afford"))
        self.assertEqual(sim2.train_queue, [])

    def test_train_queue_fifo_sequential(self):
        sim = make_sim(resources={FOOD: 200, GOLD: 200})
        sim.order_train_worker()
        sim.order_train_worker()
        sim.run_ticks(100)
        self.assertEqual(len(sim.workers), 4)
        sim.run_ticks(99)
        self.assertEqual(len(sim.workers), 4)
        sim.tick()
        self.assertEqual(len(sim.workers), 5)

    def test_train_spawn_waits_for_free_adjacent(self):
        sim = make_sim()
        for cell in adjacent4(sim.world.start_cell, 20, 20):
            sim.grid.states[cell] = TileState.HIDDEN
        sim.order_train_worker()
        sim.run_ticks(150)
        self.assertEqual(len(sim.workers), 3)
        self.assertEqual(sim.train_queue, [0])
        sim.grid.states[idx(sim, 11, 10)] = TileState.REVEALED
        sim.tick()
        self.assertEqual(len(sim.workers), 4)
        self.assertEqual(sim.workers[4].cell_idx, idx(sim, 11, 10))

    def test_move_order_and_completion(self):
        sim = make_sim()
        target = idx(sim, 13, 10)
        self.assertEqual(sim.order_move(1, target), (True, "ok"))
        # Desde (10,9): ruta de 4 casillas = 20 ticks de movimiento.
        sim.run_ticks(19)
        self.assertEqual(sim.workers[1].state, "MOVING")
        sim.tick()
        self.assertEqual(sim.workers[1].state, "IDLE")
        self.assertEqual(sim.workers[1].cell_idx, target)
        self.assertEqual(sim.order_move(99, target),
                         (False, "unknown_worker"))
        self.assertEqual(sim.order_move(1, sim.world.start_cell),
                         (False, "not_transitable"))
        self.assertEqual(sim.order_move(1, -5), (False, "out_of_bounds"))

    def test_stop_worker_frees_task(self):
        sim = make_sim(deposits={212: (WOOD, 100)})
        sim.order_gather(212)
        sim.tick()
        worker = sim.workers[1]
        self.assertNotEqual(worker.state, "IDLE")
        self.assertEqual(sim.order_stop_worker(1), (True, "ok"))
        self.assertEqual(worker.state, "IDLE")
        task = [t for t in sim.tasks.values() if t.kind == "gather"][0]
        self.assertNotIn(1, task.assigned_worker_ids)
        self.assertEqual(sim.order_stop_worker(99),
                         (False, "unknown_worker"))

    def test_movement_position_milli(self):
        sim = make_sim()
        worker = teleport(sim, 1, idx(sim, 10, 12))
        sim.order_move(1, idx(sim, 11, 12))
        sim.tick()
        self.assertEqual(worker.pos_milli_x, 10 * 1000 + 500 + 220)
        self.assertEqual(worker.pos_milli_y, 12 * 1000 + 500)
        sim.run_ticks(4)
        self.assertEqual(worker.cell_idx, idx(sim, 11, 12))
        self.assertEqual(worker.pos_milli_x, 11 * 1000 + 500)


class TestFood(unittest.TestCase):
    def test_food_consumption_period(self):
        sim = make_sim(resources={FOOD: 10})
        sim.tick_count = 599
        sim.tick()  # tick 600: 1 alimento por trabajador (3)
        self.assertEqual(sim.bank.amount(FOOD), 7)
        self.assertFalse(sim.starving)

    def test_starving_when_food_insufficient(self):
        sim = make_sim(resources={FOOD: 2})
        sim.tick_count = 599
        sim.tick()
        self.assertEqual(sim.bank.amount(FOOD), 0)  # consume lo que hay
        self.assertTrue(sim.starving)
        # Siguiente periodo con pago completo: deja de pasar hambre.
        sim.bank.amounts[int(FOOD)] = 10
        sim.tick_count = 1199
        sim.tick()
        self.assertEqual(sim.bank.amount(FOOD), 7)
        self.assertFalse(sim.starving)

    def test_hunger_halves_work_progress(self):
        sim = make_sim()
        sim.starving = True
        cell = idx(sim, 12, 10)
        teleport(sim, 1, idx(sim, 12, 9))
        teleport(sim, 2, idx(sim, 11, 10))
        teleport(sim, 3, idx(sim, 13, 10))
        sim.place_building("house", cell)
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        sim.tick()  # tick 1 impar: sin progreso con hambre
        self.assertEqual(house.build_progress, 0)
        sim.tick()  # tick 2 par: 3 constructores
        self.assertEqual(house.build_progress, 3)
        sim.tick()
        self.assertEqual(house.build_progress, 3)
        sim.tick()
        self.assertEqual(house.build_progress, 6)


class TestProduction(unittest.TestCase):
    def test_farm_production_exact(self):
        sim = make_sim()
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.bank.amounts[int(FOOD)] = 0
        sim.run_ticks(19)
        self.assertEqual(sim.bank.amount(FOOD), 0)
        self.assertEqual(farm.production_progress, 19)
        sim.tick()  # periodo 20: +1 alimento
        self.assertEqual(sim.bank.amount(FOOD), 1)
        self.assertEqual(farm.production_progress, 0)
        sim.run_ticks(20)
        self.assertEqual(sim.bank.amount(FOOD), 2)
        # El trabajador está dentro de la granja.
        self.assertEqual(sim.workers[1].cell_idx, farm.cell)
        self.assertEqual(sim.workers[1].state, "WORKING")

    def test_farm_pauses_when_bank_full(self):
        sim = make_sim()
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.bank.amounts[int(FOOD)] = 200
        sim.run_ticks(30)
        self.assertEqual(sim.bank.amount(FOOD), 200)
        self.assertEqual(farm.production_progress, 20)  # detenido
        sim.bank.spend({FOOD: 1})
        sim.tick()
        self.assertEqual(sim.bank.amount(FOOD), 200)
        self.assertEqual(farm.production_progress, 0)

    def test_mine_produces_stone(self):
        cell = idx(make_sim(), 12, 10)
        sim = make_sim(biomes={cell: Biome.MOUNTAIN})
        mine = build_now(sim, "mine", cell)
        sim.bank.amounts[int(STONE)] = 0
        sim.run_ticks(29)
        self.assertEqual(sim.bank.amount(STONE), 0)
        sim.tick()  # periodo 30
        self.assertEqual(sim.bank.amount(STONE), 1)
        self.assertEqual(mine.production_progress, 0)

    def test_mine_produces_iron_with_adjacent_iron_deposit(self):
        cell = 212
        iron_deposit = idx(make_sim(), 13, 11)
        sim = make_sim(biomes={cell: Biome.MOUNTAIN},
                       deposits={iron_deposit: (IRON, 5)})
        build_now(sim, "mine", cell)
        sim.bank.amounts[int(IRON)] = 0
        sim.bank.amounts[int(STONE)] = 0
        sim.run_ticks(39)
        self.assertEqual(sim.bank.amount(IRON), 0)
        sim.tick()  # periodo 40 con hierro adyacente
        self.assertEqual(sim.bank.amount(IRON), 1)
        self.assertEqual(sim.bank.amount(STONE), 0)
        # El depósito no se consume.
        self.assertEqual(sim.world.resource_amounts[iron_deposit], 5)

    def test_smithy_production_exact(self):
        sim = make_sim(resources={WOOD: 100, STONE: 100, IRON: 10})
        build_now(sim, "smithy", idx(sim, 12, 10))
        sim.bank.amounts[int(WOOD)] = 10
        sim.bank.amounts[int(IRON)] = 3
        sim.bank.amounts[int(GOLD)] = 0
        sim.run_ticks(39)
        self.assertEqual(sim.bank.amount(GOLD), 0)
        sim.tick()  # 1 hierro + 1 madera -> 2 oro cada 40
        self.assertEqual(sim.bank.amount(IRON), 2)
        self.assertEqual(sim.bank.amount(WOOD), 9)
        self.assertEqual(sim.bank.amount(GOLD), 2)

    def test_smithy_waits_for_inputs(self):
        sim = make_sim(resources={WOOD: 100, STONE: 100, IRON: 10})
        smithy = build_now(sim, "smithy", idx(sim, 12, 10))
        sim.bank.amounts[int(WOOD)] = 10
        sim.bank.amounts[int(IRON)] = 0
        sim.bank.amounts[int(GOLD)] = 0
        sim.run_ticks(50)
        self.assertEqual(sim.bank.amount(GOLD), 0)
        self.assertEqual(sim.bank.amount(WOOD), 10)  # no consumió
        self.assertEqual(smithy.production_progress, 40)
        sim.bank.add(IRON, 1)
        sim.tick()
        self.assertEqual(sim.bank.amount(GOLD), 2)
        self.assertEqual(sim.bank.amount(IRON), 0)
        self.assertEqual(sim.bank.amount(WOOD), 9)

    def test_work_at_task_persists_and_stop_exits(self):
        sim = make_sim()
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.run_ticks(5)
        self.assertEqual(sim.workers[1].cell_idx, farm.cell)
        self.assertEqual(sim.order_stop_worker(1), (True, "ok"))
        # Sale a la adyacente transitable de menor índice.
        self.assertEqual(sim.workers[1].cell_idx, idx(sim, 12, 9))
        self.assertEqual(sim.workers[1].state, "IDLE")
        tasks = [t for t in sim.tasks.values() if t.kind == "work_at"]
        self.assertEqual(len(tasks), 1)  # la tarea sigue abierta
        self.assertEqual(tasks[0].max_workers, 1)

    def test_no_production_without_worker(self):
        sim = make_sim()
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.bank.amounts[int(FOOD)] = 0
        sim.tick()  # entra el trabajador
        sim.order_stop_worker(1)
        sim.order_move(1, idx(sim, 19, 19))
        progress = farm.production_progress
        sim.run_ticks(30)
        self.assertEqual(sim.bank.amount(FOOD), 0)
        self.assertEqual(farm.production_progress, progress)


class TestUpgrade(unittest.TestCase):
    def test_house_upgrade_effects_and_cost(self):
        sim = make_sim(resources={WOOD: 200})
        house = build_now(sim, "house", idx(sim, 12, 10))
        self.assertEqual(sim.pop_cap, 9)
        wood_before = sim.bank.amount(WOOD)
        self.assertEqual(sim.order_upgrade(house.instance_id),
                         (True, "ok"))
        self.assertEqual(sim.bank.amount(WOOD), wood_before - 30)
        self.assertTrue(house.upgrading)
        self.assertEqual(house.level, 1)
        self.assertEqual(sim.pop_cap, 9)  # efecto viejo hasta completar
        house.upgrade_progress = house.upgrade_work - 1
        sim.tick()
        self.assertEqual(house.level, 2)
        self.assertFalse(house.upgrading)
        self.assertEqual(sim.pop_cap, 13)  # 5 + 4*2
        self.assertEqual(house.hp_max, 180)
        self.assertEqual(house.hp, 180)  # 120 + (180-120)

    def test_upgrade_to_level3(self):
        sim = make_sim(resources={WOOD: 500})
        # Capacidad 200: el banco no puede pasar de ahí al gastar.
        sim.bank.amounts[int(WOOD)] = 200
        house = build_now(sim, "house", idx(sim, 12, 10))
        sim.order_upgrade(house.instance_id)
        house.upgrade_progress = house.upgrade_work - 1
        sim.tick()
        self.assertEqual(house.level, 2)
        sim.bank.amounts[int(WOOD)] = 200
        wood_before = sim.bank.amount(WOOD)
        self.assertEqual(sim.order_upgrade(house.instance_id),
                         (True, "ok"))
        self.assertEqual(sim.bank.amount(WOOD), wood_before - 60)
        house.upgrade_progress = house.upgrade_work - 1
        sim.tick()
        self.assertEqual(house.level, 3)
        self.assertEqual(sim.pop_cap, 17)
        self.assertEqual(house.hp_max, 240)
        self.assertEqual(sim.order_upgrade(house.instance_id),
                         (False, "max_level"))

    def test_upgrade_rejections(self):
        sim = make_sim()
        self.assertEqual(sim.order_upgrade(999),
                         (False, "unknown_instance"))
        wall = build_now(sim, "wall", idx(sim, 8, 10))
        self.assertEqual(sim.order_upgrade(wall.instance_id),
                         (False, "max_level"))
        sim.place_building("house", idx(sim, 12, 10))
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        self.assertEqual(sim.order_upgrade(house.instance_id),
                         (False, "not_built"))
        sim2 = make_sim(resources={WOOD: 200})
        sim2.bank.amounts[int(WOOD)] = 200
        house2 = build_now(sim2, "house", idx(sim2, 12, 10))
        sim2.order_upgrade(house2.instance_id)
        self.assertEqual(sim2.order_upgrade(house2.instance_id),
                         (False, "already_upgrading"))
        sim3 = make_sim()
        house3 = build_now(sim3, "house", idx(sim3, 12, 10))
        sim3.bank.amounts[int(WOOD)] = 10
        self.assertEqual(sim3.order_upgrade(house3.instance_id),
                         (False, "cannot_afford"))

    def test_warehouse_upgrade_capacity(self):
        sim = make_sim(resources={WOOD: 200, STONE: 200})
        warehouse = build_now(sim, "warehouse", idx(sim, 12, 10))
        self.assertEqual(sim.capacity, 400)
        self.assertEqual(sim.order_upgrade(warehouse.instance_id),
                         (True, "ok"))
        self.assertEqual(sim.capacity, 400)  # hasta completar
        warehouse.upgrade_progress = warehouse.upgrade_work - 1
        sim.tick()
        self.assertEqual(warehouse.level, 2)
        self.assertEqual(sim.capacity, 600)

    def test_farm_upgrade_shortens_period(self):
        sim = make_sim(resources={WOOD: 200})
        sim.bank.amounts[int(WOOD)] = 200
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.tick()  # trabajador dentro produciendo
        self.assertEqual(sim.order_upgrade(farm.instance_id),
                         (True, "ok"))
        farm.upgrade_progress = farm.upgrade_work - 1
        # Constructor: trabajador 2 liberado junto a la granja.
        sim.order_stop_worker(2)
        teleport(sim, 2, idx(sim, 12, 9))
        sim.tick()
        self.assertEqual(farm.level, 2)
        farm.production_progress = 0
        sim.bank.amounts[int(FOOD)] = 0
        sim.run_ticks(15)
        self.assertEqual(sim.bank.amount(FOOD), 0)
        sim.tick()  # periodo nivel 2: floor(20*100/125) = 16
        self.assertEqual(sim.bank.amount(FOOD), 1)


class TestDemolishDamageRepair(unittest.TestCase):
    def test_demolish_built_refund_and_free_cell(self):
        sim = make_sim()
        house = build_now(sim, "house", idx(sim, 12, 10))
        wood_before = sim.bank.amount(WOOD)
        self.assertEqual(sim.demolish_building(house.instance_id),
                         (True, "ok"))
        self.assertEqual(sim.bank.amount(WOOD), wood_before + 15)
        self.assertEqual(sim.grid.states[house.cell], TileState.REVEALED)
        self.assertEqual(sim.pop_cap, 5)
        self.assertNotIn(house.instance_id, sim.buildings)
        self.assertIn(("building_destroyed", house.instance_id,
                       house.cell), sim.events)
        # La casilla queda libre para construir otra vez.
        self.assertEqual(sim.placement_reason("house", house.cell), "")

    def test_demolish_site_cancels_task(self):
        sim = make_sim()
        sim.place_building("house", idx(sim, 12, 10))
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        sim.tick()  # constructores asignados
        self.assertEqual(sim.demolish_building(house.instance_id),
                         (True, "ok"))
        self.assertEqual(sim.bank.amount(WOOD), 60 - 30 + 15)
        self.assertFalse(any(t.kind == "build"
                             for t in sim.tasks.values()))
        self.assertTrue(all(w.state == "IDLE"
                            for w in sim.workers.values()))

    def test_demolish_command_and_unknown(self):
        sim = make_sim()
        self.assertEqual(
            sim.demolish_building(sim.command_center.instance_id),
            (False, "cannot_demolish_command_center"))
        self.assertEqual(sim.demolish_building(999),
                         (False, "unknown_instance"))

    def test_demolish_warehouse_capacity_drop_conserves(self):
        sim = make_sim()
        warehouse = build_now(sim, "warehouse", idx(sim, 12, 10))
        self.assertEqual(sim.capacity, 400)
        sim.bank.amounts[int(WOOD)] = 350
        sim.demolish_building(warehouse.instance_id)
        self.assertEqual(sim.capacity, 200)
        self.assertEqual(sim.bank.amount(WOOD), 350)  # conservado
        self.assertEqual(sim.bank.add(WOOD, 10), 0)

    def test_damage_and_destroy_building(self):
        sim = make_sim()
        farm = build_now(sim, "farm", idx(sim, 12, 10))
        sim.tick()  # trabajador dentro
        self.assertEqual(sim.damage_building(farm.instance_id, 40),
                         (True, "ok"))
        self.assertEqual(farm.hp, 60)
        self.assertEqual(sim.damage_building(farm.instance_id, 60),
                         (True, "ok"))
        self.assertNotIn(farm.instance_id, sim.buildings)
        self.assertEqual(sim.grid.states[farm.cell], TileState.REVEALED)
        self.assertFalse(any(t.kind == "work_at"
                             for t in sim.tasks.values()))
        self.assertEqual(sim.workers[1].state, "IDLE")
        self.assertEqual(sim.damage_building(999, 10),
                         (False, "unknown_instance"))
        self.assertEqual(sim.damage_building(farm.instance_id, 0),
                         (False, "unknown_instance"))

    def test_destroy_command_center_defeat(self):
        sim = make_sim()
        command = sim.command_center
        self.assertEqual(sim.damage_building(command.instance_id, 500),
                         (True, "ok"))
        self.assertTrue(sim.settlement_defeated)
        self.assertEqual(sim.pop_cap, 0)
        self.assertEqual(sim.capacity, 0)
        self.assertEqual(sim.order_train_worker(),
                         (False, "no_command_center"))

    def test_repair_exact_wood_consumption(self):
        sim = make_sim()
        house = build_now(sim, "house", idx(sim, 12, 10))
        sim.damage_building(house.instance_id, 50)
        self.assertEqual(house.hp, 70)
        sim.bank.amounts[int(WOOD)] = 10
        self.assertEqual(sim.order_repair(house.instance_id),
                         (True, "ok"))
        sim.run_ticks(24)  # 2 hp/tick, aún sin consumir madera
        self.assertEqual(house.hp, 118)
        self.assertEqual(sim.bank.amount(WOOD), 10)
        sim.tick()  # tick 25: consume 1 madera y completa
        self.assertEqual(house.hp, 120)
        self.assertEqual(sim.bank.amount(WOOD), 9)
        self.assertFalse(any(t.kind == "repair"
                             for t in sim.tasks.values()))

    def test_repair_stalls_without_wood(self):
        sim = make_sim()
        house = build_now(sim, "house", idx(sim, 12, 10))
        sim.damage_building(house.instance_id, 100)
        sim.bank.amounts[int(WOOD)] = 0
        sim.order_repair(house.instance_id)
        sim.run_ticks(30)
        # 24 ticks efectivos (20 + 48); el 25 exige madera y se detiene.
        self.assertEqual(house.hp, 68)
        self.assertTrue(any(t.kind == "repair"
                            for t in sim.tasks.values()))
        sim.bank.add(WOOD, 1)
        sim.tick()
        self.assertEqual(house.hp, 70)
        self.assertEqual(sim.bank.amount(WOOD), 0)

    def test_repair_rejections(self):
        sim = make_sim()
        house = build_now(sim, "house", idx(sim, 12, 10))
        self.assertEqual(sim.order_repair(house.instance_id),
                         (False, "not_damaged"))
        self.assertEqual(sim.order_repair(999),
                         (False, "unknown_instance"))
        sim.place_building("house", idx(sim, 8, 10))
        site = [b for b in sim.buildings.values()
                if b.state == "site"][0]
        self.assertEqual(sim.order_repair(site.instance_id),
                         (False, "not_built"))


class TestWatchtower(unittest.TestCase):
    def test_reveals_only_safe_hidden_and_keeps_numbers(self):
        width = 15
        tower_cell = 7 * width + 7
        dangers = {5 * width + 5, 9 * width + 9}
        hidden = set()
        for y in range(5, 10):
            for x in range(5, 10):
                hidden.add(y * width + x)
        # Cruz adyacente y la propia casilla: reveladas para construir.
        for cell in (tower_cell, 6 * width + 7, 7 * width + 6,
                     7 * width + 8, 8 * width + 7,
                     5 * width + 7):  # pasillo norte hasta la obra
            hidden.discard(cell)
        flagged = {7 * width + 5}
        hidden.discard(7 * width + 5)
        sim = make_sim(width=width, height=15, start=(2, 2),
                       dangers=dangers, hidden=hidden, flagged=flagged,
                       resources={WOOD: 200, STONE: 200, CRYSTAL: 10})
        sim.registry.discovered[7 * width + 5] = 1
        numbers_before = bytes(sim.grid.numbers)
        states_before = bytes(sim.grid.states)
        revealed_safe_before = sim.game.revealed_safe
        tower = build_now(sim, "watchtower", tower_cell)
        # Números intactos e invariante numérico global.
        self.assertEqual(bytes(sim.grid.numbers), numbers_before)
        numbers_invariant(self, sim)
        # Peligros siguen ocultos; marcada sigue marcada.
        for cell in dangers:
            self.assertEqual(sim.grid.states[cell], TileState.HIDDEN)
        self.assertEqual(sim.grid.states[7 * width + 5],
                         TileState.FLAGGED)
        # Seguras ocultas en radio Chebyshev 3: reveladas.
        for cell in hidden:
            if cell in dangers:
                continue
            self.assertEqual(sim.grid.states[cell], TileState.REVEALED,
                             cell)
            self.assertTrue(sim.registry.is_discovered(cell))
        # Edificios siguen OCCUPIED (el flood no los pisa).
        self.assertEqual(sim.grid.states[tower_cell],
                         TileState.OCCUPIED)
        self.assertEqual(sim.grid.states[sim.world.start_cell],
                         TileState.OCCUPIED)
        # revealed_safe solo crece con casillas seguras nuevas.
        newly = sum(1 for cell in range(width * 15)
                    if states_before[cell] == TileState.HIDDEN
                    and sim.grid.states[cell] == TileState.REVEALED)
        self.assertEqual(sim.game.revealed_safe,
                         revealed_safe_before + newly)
        self.assertGreater(newly, 0)
        self.assertEqual(tower.state, "built")


def run_scripted_match(seed):
    """Partida Fase 2 real + órdenes guionizadas + 2000 ticks."""
    match = generate_match(24, 18, seed, 0.12)
    world, grid = match.world, match.grid
    game = MinesweeperGame.from_prebuilt(grid, match.danger_count,
                                         world.seed)
    registry = DiscoveryRegistry(world)
    registry.register_revealed(game.reveal(world.start_cell))
    sim = SettlementSim(world, grid, game, registry)
    deposits = [i for i in range(24 * 18)
                if world.resources[i] != ResourceType.NONE
                and world.resource_amounts[i] > 0
                and registry.is_discovered(i)
                and grid.states[i] == TileState.REVEALED]
    if deposits:
        sim.order_gather(deposits[0])
    houses = [i for i in range(24 * 18)
              if sim.placement_reason("house", i) == ""]
    if houses:
        sim.place_building("house", houses[0])
    for tick in range(2000):
        if tick == 500:
            sim.order_train_worker()
        if tick == 1000:
            farms = [i for i in range(24 * 18)
                     if sim.placement_reason("farm", i) == ""]
            if farms:
                sim.place_building("farm", farms[0])
        sim.tick()
    return sim


class TestDeterminismAndIntegration(unittest.TestCase):
    def test_determinism_2000_ticks_same_seed_same_orders(self):
        first = run_scripted_match(20261223)
        second = run_scripted_match(20261223)
        self.assertEqual(first.tick_count, 2000)
        self.assertEqual(first.snapshot(), second.snapshot())
        self.assertEqual(first.events, second.events)
        numbers_invariant(self, first)

    def test_integration_generate_match(self):
        match = generate_match(24, 18, 20261223, 0.12)
        world, grid = match.world, match.grid
        game = MinesweeperGame.from_prebuilt(grid, match.danger_count,
                                             world.seed)
        registry = DiscoveryRegistry(world)
        registry.register_revealed(game.reveal(world.start_cell))
        sim = SettlementSim(world, grid, game, registry)
        sim.set_auto_assign(False)
        self.assertEqual(sim.command_center.cell, world.start_cell)
        self.assertEqual(len(sim.workers), 3)
        self.assertEqual(sim.bank.amounts, [0, 60, 30, 0, 20, 40, 0])
        # Depósito no descubierto: orden rechazada.
        undiscovered = [i for i in range(24 * 18)
                        if world.resources[i] != ResourceType.NONE
                        and world.resource_amounts[i] > 0
                        and not registry.is_discovered(i)]
        self.assertTrue(undiscovered)
        self.assertEqual(sim.order_gather(undiscovered[0]),
                         (False, "not_discovered"))
        # Depósito descubierto alcanzable: se recolecta de verdad.
        reachable = []
        for i in range(24 * 18):
            if world.resources[i] != ResourceType.NONE \
                    and world.resource_amounts[i] > 0 \
                    and registry.is_discovered(i) \
                    and grid.states[i] == TileState.REVEALED:
                result = find_path(world, grid, registry,
                                   sim.building_cells,
                                   sim.workers[1].cell_idx, i)
                if result["cost"] >= 0:
                    reachable.append(i)
        self.assertTrue(reachable)
        deposit = reachable[0]
        resource = ResourceType(world.resources[deposit])
        amount_before = world.resource_amounts[deposit]
        bank_before = sim.bank.amount(resource)
        self.assertEqual(sim.order_gather(deposit), (True, "ok"))
        sim.run_ticks(1500)
        gathered = amount_before - world.resource_amounts[deposit]
        self.assertGreater(gathered, 0)
        # Lo recolectado está en el banco o en carga de un trabajador.
        carried = sum(w.carry_amount for w in sim.workers.values()
                      if w.carry_resource == resource)
        self.assertEqual(sim.bank.amount(resource) - bank_before
                         + carried, gathered)
        numbers_invariant(self, sim)

    def test_full_cycle_gather_build_produce(self):
        # Sin madera suficiente para la granja (25): primero recolectar.
        sim = make_sim(deposits={idx(make_sim(), 14, 10): (WOOD, 30)},
                       resources={WOOD: 10, FOOD: 0})
        deposit = idx(sim, 14, 10)
        self.assertEqual(sim.placement_reason("farm", idx(sim, 12, 10)),
                         "cannot_afford")
        sim.order_gather(deposit)
        farm = None
        for _ in range(4000):
            sim.tick()
            if farm is None and sim.bank.amount(WOOD) >= 25:
                ok, reason = sim.place_building("farm", idx(sim, 12, 10))
                self.assertTrue(ok, reason)
                farm = [b for b in sim.buildings.values()
                        if b.building_id == "farm"][0]
            if farm is not None and farm.state == "built" \
                    and sim.bank.amount(FOOD) >= 1:
                break
        self.assertIsNotNone(farm)
        self.assertEqual(farm.state, "built")
        self.assertGreaterEqual(sim.bank.amount(FOOD), 1)
        self.assertEqual(sim.world.resource_amounts[deposit], 0)
        numbers_invariant(self, sim)


if __name__ == "__main__":
    unittest.main()
