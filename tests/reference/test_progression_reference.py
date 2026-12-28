"""Pruebas del espejo Python de Fase 5 (mazmorras, cartas, reliquias,
progresión, experiencia y puerta de muralla).

Cantidades exactas según progression_reference: entradas 3/5/8,
interiores alcanzables por BFS, trampas con conteo exacto, botín de
cofre/guardián, 12 cartas con efecto y rechazos, 8 reliquias con
apilado, objetivos/renombre, XP/niveles y puerta por facción.
"""
import unittest

from combat_reference import BUILDING_ARMOR, ENEMY_CATALOG
from minesweeper_reference import TileState
from progression_reference import (
    CARD_CATALOG, CARD_ORDER, DUNGEON_CATALOG, DUNGEON_ORDER,
    GUARDIAN_CATALOG, OBJECTIVE_CATALOG, RELIC_CATALOG, RELIC_ORDER,
    build_deck, chest_loot, dungeon_count_for_area,
    dungeon_level_for, dungeon_type_for_biome,
    generate_dungeon_interior, guardian_reward,
    kingdom_level_for_renown, trap_stats, unit_level_for_xp,
)
from minesweeper_reference import SeededRng
from settlement_reference import (
    BUILDING_CATALOG, BuildingInstance, adjacent4, cell_center_milli,
    find_path, is_transitable,
)
from test_combat_reference import insert_building, rich
from test_settlement_reference import build_now, idx, make_sim, teleport
from world_reference import Biome, ResourceType

WOOD = ResourceType.WOOD
STONE = ResourceType.STONE
IRON = ResourceType.IRON
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL


def spawn_near_dungeon(sim, dungeon_id, types):
    dungeon = sim.dungeons[dungeon_id]
    width = sim.world.width
    cells = []
    for cell in range(width * sim.world.height):
        dist = max(abs(cell % width - dungeon.cell % width),
                   abs(cell // width - dungeon.cell // width))
        if dist <= 2 and sim._transitable(cell):
            cells.append((dist, cell))
    cells.sort()
    unit_ids = []
    for i, type_id in enumerate(types):
        ok, reason = sim.spawn_unit(type_id, cells[i][1])
        assert ok, reason
        unit_ids.append(max(sim.units))
    return unit_ids


def enter(sim, dungeon_id=1, types=("guerrero",)):
    unit_ids = spawn_near_dungeon(sim, dungeon_id, types)
    ok, reason = sim.order_enter_dungeon(dungeon_id, unit_ids)
    assert ok, reason
    return unit_ids


def give_card(sim, card_id):
    sim.hand = [card_id]
    return sim


class TestCatalogs(unittest.TestCase):
    def test_dungeon_types_and_guardians(self):
        self.assertEqual(list(DUNGEON_CATALOG), list(DUNGEON_ORDER))
        self.assertEqual(
            [DUNGEON_CATALOG[t]["guardian_id"] for t in DUNGEON_ORDER],
            ["guardian_raices", "capataz_mina_muerta",
             "sacerdotisa_ahogada", "rey_de_arena"])
        for entry in GUARDIAN_CATALOG.values():
            self.assertIn(entry["call_type"], ENEMY_CATALOG)
        self.assertEqual(dungeon_type_for_biome(Biome.FOREST),
                         "cripta_bosque")
        self.assertEqual(dungeon_type_for_biome(Biome.MOUNTAIN),
                         "mina_abandonada")
        self.assertEqual(dungeon_type_for_biome(Biome.SWAMP),
                         "templo_pantano")
        self.assertEqual(dungeon_type_for_biome(Biome.DESERT),
                         "tumba_desierto")
        self.assertEqual(dungeon_count_for_area(500), 3)
        self.assertEqual(dungeon_count_for_area(501), 5)
        self.assertEqual(dungeon_count_for_area(1500), 5)
        self.assertEqual(dungeon_count_for_area(1501), 8)
        self.assertEqual(dungeon_level_for(0, Biome.PLAINS), 1)
        self.assertEqual(dungeon_level_for(8, Biome.PLAINS), 2)
        self.assertEqual(dungeon_level_for(8, Biome.MOUNTAIN), 3)
        self.assertEqual(dungeon_level_for(100, Biome.DESERT), 5)

    def test_card_catalog_12_rarities_categories(self):
        self.assertEqual(list(CARD_CATALOG), list(CARD_ORDER))
        rarities = [CARD_CATALOG[c]["rarity"] for c in CARD_ORDER]
        self.assertEqual(rarities.count("comun"), 6)
        self.assertEqual(rarities.count("rara"), 4)
        self.assertEqual(rarities.count("epica"), 2)
        categories = {CARD_CATALOG[c]["category"] for c in CARD_ORDER}
        self.assertEqual(categories, {"economia", "militar", "defensa",
                                      "exploracion", "trabajadores",
                                      "habilidad"})
        for entry in CARD_CATALOG.values():
            self.assertTrue(entry["description"])
            self.assertTrue(entry["cost"])
        deck = build_deck(SeededRng(7))
        self.assertEqual(len(deck), 28)
        self.assertEqual(deck.count("cosecha_negra"), 3)
        self.assertEqual(deck.count("filo_consagrado"), 2)
        self.assertEqual(deck.count("juicio_del_velo"), 1)
        self.assertEqual(deck, build_deck(SeededRng(7)))

    def test_relic_and_objective_catalogs(self):
        self.assertEqual(list(RELIC_CATALOG), list(RELIC_ORDER))
        self.assertEqual(len(RELIC_ORDER), 8)
        self.assertEqual(len(OBJECTIVE_CATALOG), 8)
        self.assertEqual(kingdom_level_for_renown(0), 1)
        self.assertEqual(kingdom_level_for_renown(50), 2)
        self.assertEqual(kingdom_level_for_renown(519), 5)
        self.assertEqual(kingdom_level_for_renown(520), 6)
        self.assertEqual(unit_level_for_xp(29), 1)
        self.assertEqual(unit_level_for_xp(30), 2)
        self.assertEqual(unit_level_for_xp(240), 5)
        self.assertEqual(unit_level_for_xp(9999), 5)


class TestDungeonEntrances(unittest.TestCase):
    def test_counts_by_area(self):
        self.assertEqual(len(make_sim(20, 20).dungeons), 3)
        self.assertEqual(len(make_sim(40, 30).dungeons), 5)
        self.assertEqual(len(make_sim(64, 48).dungeons), 8)

    def test_entrances_safe_separated_and_typed(self):
        biomes = {i: Biome.FOREST for i in range(400)}
        sim = make_sim(biomes=biomes, dangers=[idx(make_sim(), 2, 2)],
                       deposits={idx(make_sim(), 3, 3): (WOOD, 50)})
        cells = [d.cell for d in sim.dungeons.values()]
        self.assertEqual(len(set(cells)), 3)
        for dungeon in sim.dungeons.values():
            self.assertFalse(sim.grid.is_danger(dungeon.cell))
            self.assertEqual(sim.world.resources[dungeon.cell],
                             ResourceType.NONE)
            dist = max(abs(dungeon.cell % 20 - 10),
                       abs(dungeon.cell // 20 - 10))
            self.assertGreaterEqual(dist, 8)
            self.assertEqual(dungeon.dungeon_type, "cripta_bosque")
            self.assertEqual(dungeon.level, 2)
        for i, a in enumerate(cells):
            for b in cells[i + 1:]:
                self.assertGreaterEqual(
                    max(abs(a % 20 - b % 20), abs(a // 20 - b // 20)), 8)

    def test_danger_visible_only_when_discovered(self):
        sim = make_sim()
        cell = sim.dungeons[1].cell
        sim2 = make_sim(hidden=[cell])
        info = sim2.dungeon_info(1)
        self.assertFalse(info["discovered"])
        self.assertIsNone(info["danger_level"])
        self.assertIsNone(info["dungeon_type"])
        info2 = sim.dungeon_info(1)
        self.assertEqual(info2["danger_level"], 2)
        self.assertEqual(info2["name"], "Cripta del Bosque")
        self.assertIsNone(sim.dungeon_info(999))

    def test_no_building_on_entrance(self):
        sim = rich(make_sim())
        cell = sim.dungeons[1].cell
        self.assertEqual(sim.placement_reason("house", cell),
                         "dungeon_entrance")
        self.assertEqual(sim.place_building("house", cell),
                         (False, "dungeon_entrance"))


class TestDungeonInteriorGeneration(unittest.TestCase):
    def test_reachable_many_seeds(self):
        for seed in range(40):
            for dungeon_type in DUNGEON_ORDER:
                for level in (1, 3, 5):
                    interior = generate_dungeon_interior(
                        seed * 31 + 7, dungeon_type, level)
                    reachable = interior.reachable_from_entrance()
                    for cell in range(interior.width * interior.height):
                        if interior.floor[cell]:
                            self.assertIn(cell, reachable)
                    self.assertIn(interior.guardian_cell, reachable)
                    for chest in interior.chests.values():
                        self.assertIn(chest.cell, reachable)
                    self.assertGreaterEqual(len(interior.rooms), 4)
                    self.assertEqual(len(interior.chests),
                                     2 + level // 2)
                    self.assertEqual(len(interior.traps), 4 + 2 * level)
                    guardian = interior.guardian()
                    self.assertTrue(guardian.is_guardian)
                    self.assertEqual(
                        guardian.type_id,
                        DUNGEON_CATALOG[dungeon_type]["guardian_id"])
                    enemies = [e for e in interior.alive_enemies()
                                if not e.is_guardian]
                    self.assertEqual(len(enemies), 3 + 2 * level)
                    for enemy in enemies:
                        self.assertIn(
                            enemy.type_id,
                            DUNGEON_CATALOG[dungeon_type]["enemy_pool"])

    def test_rooms_do_not_overlap(self):
        interior = generate_dungeon_interior(123, "mina_abandonada", 4)
        rooms = interior.rooms
        for i, (ax, ay, aw, ah) in enumerate(rooms):
            for (bx, by, bw, bh) in rooms[i + 1:]:
                overlap = not (ax + aw + 1 <= bx or bx + bw + 1 <= ax
                               or ay + ah + 1 <= by or by + bh + 1 <= ay)
                self.assertFalse(overlap)

    def test_trap_numbers_exact(self):
        interior = generate_dungeon_interior(99, "templo_pantano", 3)
        for cell in range(interior.width * interior.height):
            if not interior.floor[cell]:
                continue
            x, y = interior.coords(cell)
            expected = sum(
                1 for trap in interior.traps.values() if trap.active
                and max(abs(interior.coords(trap.cell)[0] - x),
                        abs(interior.coords(trap.cell)[1] - y)) == 1)
            self.assertEqual(interior.trap_number(cell), expected)
        trap = next(iter(interior.traps.values()))
        trap.active = False
        x, y = interior.coords(trap.cell)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                cell = interior.index(x + dx, y + dy)
                expected = sum(
                    1 for t in interior.traps.values() if t.active
                    and max(abs(interior.coords(t.cell)[0] - (x + dx)),
                            abs(interior.coords(t.cell)[1] - (y + dy)))
                    == 1)
                self.assertEqual(interior.trap_number(cell), expected)

    def test_generation_deterministic(self):
        a = generate_dungeon_interior(555, "tumba_desierto", 2)
        b = generate_dungeon_interior(555, "tumba_desierto", 2)
        self.assertEqual(bytes(a.floor), bytes(b.floor))
        self.assertEqual(a.rooms, b.rooms)
        self.assertEqual(
            [(e.type_id, e.cell_idx, e.hp) for e in a.alive_enemies()],
            [(e.type_id, e.cell_idx, e.hp) for e in b.alive_enemies()])


class TestExpedition(unittest.TestCase):
    def test_enter_validation_reasons(self):
        sim = make_sim()
        self.assertEqual(sim.order_enter_dungeon(999, [1]),
                         (False, "unknown_dungeon"))
        self.assertEqual(sim.order_enter_dungeon(1, []),
                         (False, "no_units"))
        self.assertEqual(sim.order_enter_dungeon(1, [1] * 7),
                         (False, "too_many_units"))
        sim.spawn_unit("guerrero", idx(sim, 10, 9))
        self.assertEqual(sim.order_enter_dungeon(1, [1, 1]),
                         (False, "duplicate_unit"))
        self.assertEqual(sim.order_enter_dungeon(1, [99]),
                         (False, "unknown_unit"))
        self.assertEqual(sim.order_enter_dungeon(1, [1]),
                         (False, "unit_too_far"))
        unit_ids = enter(sim, 1, ("guerrero",))
        sim.spawn_unit("guerrero", idx(sim, 1, 14))
        self.assertEqual(sim.order_enter_dungeon(2, [2]),
                         (False, "expedition_active"))
        self.assertTrue(sim.units[unit_ids[0]].in_dungeon)
        # Órdenes exteriores no mueven unidades dentro.
        self.assertEqual(sim.order_units_move(unit_ids, idx(sim, 5, 5)),
                         (False, "unknown_unit"))

    def test_enter_not_discovered(self):
        sim = make_sim()
        cell = sim.dungeons[1].cell
        sim2 = make_sim(hidden=[cell])
        unit_ids = spawn_near_dungeon(sim2, 1, ("guerrero",))
        self.assertEqual(sim2.order_enter_dungeon(1, unit_ids),
                         (False, "dungeon_not_discovered"))

    def test_orders_and_reasons(self):
        sim = make_sim()
        unit_ids = enter(sim, 1, ("guerrero", "arquero"))
        interior = sim.dungeons[1].ensure_interior()
        self.assertEqual(sim.order_dungeon_move(unit_ids, -1),
                         (False, "out_of_bounds"))
        wall = next(i for i in range(interior.width * interior.height)
                    if not interior.floor[i])
        self.assertEqual(sim.order_dungeon_move(unit_ids, wall),
                         (False, "not_floor"))
        self.assertEqual(sim.order_dungeon_attack(unit_ids, 999),
                         (False, "unknown_enemy"))
        self.assertEqual(sim.order_dungeon_exit(unit_ids),
                         (False, "not_at_entrance"))
        self.assertEqual(sim.order_dungeon_hold(unit_ids), (True, "ok"))
        info = sim.active_dungeon_info()
        self.assertEqual(info["dungeon_id"], 1)
        self.assertIn(interior.entrance_cell, info["trap_numbers"])
        self.assertTrue(any(info["visible"]))
        # Mover a una casilla de suelo cercana y volver retirándose.
        state = sim.active_expedition.unit_states[unit_ids[0]]
        goal = next(c for c in range(interior.width * interior.height)
                    if interior.floor[c] and c != state.cell_idx
                    and sim._dungeon_path(interior, state.cell_idx, c))
        self.assertEqual(sim.order_dungeon_move([unit_ids[0]], goal),
                         (True, "ok"))
        for _ in range(300):
            sim.tick()
            if state.cell_idx == goal and not state.path:
                break
        self.assertEqual(state.cell_idx, goal)
        self.assertEqual(sim.order_dungeon_retreat(unit_ids),
                         (True, "ok"))
        for _ in range(600):
            sim.tick()
            if sim.active_expedition is None:
                break
        self.assertIsNone(sim.active_expedition)
        for unit_id in unit_ids:
            self.assertFalse(sim.units[unit_id].in_dungeon)
            self.assertEqual(sim.units[unit_id].cell_idx,
                             sim.dungeons[1].cell)
        self.assertIn(("dungeon_exited", 1, "exited"), sim.events)
        self.assertEqual(sim.order_dungeon_hold(unit_ids),
                         (False, "no_expedition"))

    def test_complete_expedition_first_clear_and_reentry(self):
        sim = rich(make_sim())
        unit_ids = enter(sim, 1, ("guerrero", "guerrero", "arquero"))
        dungeon = sim.dungeons[1]
        interior = dungeon.ensure_interior()
        for enemy in interior.alive_enemies():
            if not enemy.is_guardian:
                enemy.alive = False  # preparación
        guardian = interior.guardian()
        guardian.hp = 5  # preparación: golpe final por lógica real
        sim.bank.amounts[int(GOLD)] = 0
        sim.bank.amounts[int(CRYSTAL)] = 0
        self.assertEqual(sim.order_dungeon_attack(unit_ids,
                                                  guardian.enemy_id),
                         (True, "ok"))
        for _ in range(3000):
            sim.tick()
            if dungeon.cleared:
                break
        self.assertTrue(dungeon.cleared)
        self.assertFalse(guardian.alive)
        # Recompensa nivel 2: oro 80 + objetivo primera_reliquia 40.
        self.assertEqual(guardian_reward(2)[GOLD], 80)
        self.assertEqual(sim.bank.amount(GOLD), 120)
        # Cristales: recompensa 5 + objetivo primera_mazmorra 5.
        self.assertEqual(sim.bank.amount(CRYSTAL), 10)
        self.assertEqual(len(sim.relics_owned), 1)
        self.assertIsNotNone(sim.active_draft)
        self.assertEqual(sim.active_draft["source"], "dungeon")
        self.assertEqual(len(sim.active_draft["options"]), 3)
        self.assertIn(("dungeon_cleared", 1), sim.events)
        self.assertIn("primera_mazmorra", sim.completed_objectives)
        # Salir y reentrar: sin recompensa repetida.
        sim.order_dungeon_retreat(unit_ids)
        for _ in range(600):
            sim.tick()
            if sim.active_expedition is None:
                break
        gold = sim.bank.amount(GOLD)
        ok, reason = sim.order_enter_dungeon(1, unit_ids)
        self.assertTrue(ok, reason)
        sim.run_ticks(10)
        self.assertEqual(sim.bank.amount(GOLD), gold)
        self.assertEqual(len(sim.relics_owned), 1)

    def test_wipe_and_reentry_persistence(self):
        sim = make_sim()
        unit_ids = enter(sim, 1, ("guerrero",))
        dungeon = sim.dungeons[1]
        interior = dungeon.ensure_interior()
        enemy = next(e for e in interior.alive_enemies()
                     if not e.is_guardian)
        enemy.hp -= 7  # preparación: daño persistente
        unit = sim.units[unit_ids[0]]
        unit.hp = 1
        state = sim.active_expedition.unit_states[unit_ids[0]]
        enemy.cell_idx = state.cell_idx
        enemy.pos_milli_x = state.pos_milli_x
        enemy.pos_milli_y = state.pos_milli_y
        enemy.aggro = True
        for _ in range(200):
            sim.tick()
            if sim.active_expedition is None:
                break
        self.assertIsNone(sim.active_expedition)
        self.assertFalse(unit.alive)
        self.assertFalse(dungeon.cleared)
        self.assertIn(("dungeon_wipe", 1), sim.events)
        # Reentrada: el enemigo conserva el daño (la unidad llegó a
        # golpearlo antes de morir, así que es <= max-7).
        hp_after_wipe = enemy.hp
        self.assertLessEqual(hp_after_wipe, enemy.hp_max - 7)
        unit_ids2 = enter(sim, 1, ("guerrero",))
        self.assertEqual(enemy.hp, hp_after_wipe)

    def test_chest_loot_exact_and_retreat_conserves(self):
        sim = rich(make_sim())
        unit_ids = enter(sim, 1, ("guerrero",))
        dungeon = sim.dungeons[1]
        interior = dungeon.ensure_interior()
        for enemy in interior.alive_enemies():
            enemy.alive = False  # preparación
        chest = interior.chests[1]
        sim.bank.amounts[int(GOLD)] = 0
        sim.order_dungeon_move(unit_ids, chest.cell)
        for _ in range(2000):
            sim.tick()
            if chest.looted:
                break
        self.assertTrue(chest.looted)
        expected = chest_loot("cripta_bosque", 2)
        self.assertEqual(expected[GOLD], 50)
        self.assertEqual(sim.bank.amount(GOLD), 50)
        sim.order_dungeon_retreat(unit_ids)
        for _ in range(1000):
            sim.tick()
            if sim.active_expedition is None:
                break
        self.assertEqual(sim.bank.amount(GOLD), 50)
        self.assertEqual(sim.units[unit_ids[0]].cell_idx, dungeon.cell)

    def test_trap_trigger_exact_damage(self):
        sim = make_sim()
        unit_ids = enter(sim, 1, ("guerrero",))
        interior = sim.dungeons[1].ensure_interior()
        trap = next(t for t in interior.traps.values()
                    if t.trap_type == "pinchos")
        state = sim.active_expedition.unit_states[unit_ids[0]]
        # Preparación: junto a la trampa; el paso y el daño son reales.
        tx, ty = interior.coords(trap.cell)
        adjacent = next(
            interior.index(x, y)
            for x, y in ((tx, ty - 1), (tx + 1, ty), (tx, ty + 1),
                         (tx - 1, ty))
            if interior.is_floor(interior.index(x, y)))
        state.cell_idx = adjacent
        state.pos_milli_x = (adjacent % interior.width) * 1000 + 500
        state.pos_milli_y = (adjacent // interior.width) * 1000 + 500
        hp_before = sim.units[unit_ids[0]].hp
        sim.order_dungeon_move(unit_ids, trap.cell)
        for _ in range(100):
            sim.tick()
            if trap.triggered:
                break
        self.assertTrue(trap.triggered)
        self.assertFalse(trap.active)
        # Pinchos nivel 2: 12 bruto - 4 armadura = 8.
        self.assertEqual(trap_stats("pinchos", 2)["damage"], 12)
        self.assertEqual(sim.units[unit_ids[0]].hp, hp_before - 8)

    def test_explorer_reveals_and_disarms_trap(self):
        sim = make_sim()
        unit_ids = enter(sim, 1, ("explorador",))
        interior = sim.dungeons[1].ensure_interior()
        trap = next(iter(interior.traps.values()))
        state = sim.active_expedition.unit_states[unit_ids[0]]
        tx, ty = interior.coords(trap.cell)
        adjacent = next(
            interior.index(x, y)
            for x, y in ((tx, ty - 1), (tx + 1, ty), (tx, ty + 1),
                         (tx - 1, ty))
            if 0 <= x < interior.width and 0 <= y < interior.height
            and interior.is_floor(interior.index(x, y)))
        state.cell_idx = adjacent
        state.pos_milli_x = (adjacent % interior.width) * 1000 + 500
        state.pos_milli_y = (adjacent // interior.width) * 1000 + 500
        for enemy in interior.alive_enemies():
            enemy.alive = False
        sim.tick()
        self.assertTrue(trap.revealed)
        sim.run_ticks(29)
        self.assertTrue(trap.disabled)
        self.assertFalse(trap.active)
        self.assertIn(("dungeon_trap_disabled", 1, trap.trap_id,
                       unit_ids[0]), sim.events)

    def test_guardian_phases_call_and_slam(self):
        sim = make_sim()
        unit_ids = enter(sim, 1, ("guerrero",))
        interior = sim.dungeons[1].ensure_interior()
        guardian = interior.guardian()
        for enemy in interior.alive_enemies():
            if not enemy.is_guardian:
                enemy.alive = False
        guardian.hp = guardian.hp_max * 60 // 100  # preparación
        sim._guardian_phase_check(guardian)
        self.assertEqual(guardian.phase, 2)
        called = [e for e in interior.alive_enemies()
                  if not e.is_guardian]
        self.assertEqual(len(called), 2)
        for enemy in called:
            enemy.alive = False
        guardian.hp = guardian.hp_max * 30 // 100
        sim._guardian_phase_check(guardian)
        self.assertEqual(guardian.phase, 3)
        state = sim.active_expedition.unit_states[unit_ids[0]]
        state.cell_idx = guardian.cell_idx
        state.pos_milli_x = guardian.pos_milli_x
        state.pos_milli_y = guardian.pos_milli_y
        guardian.slam_counter = 99
        guardian.aggro = True
        hp_before = sim.units[unit_ids[0]].hp
        sim.tick()
        self.assertTrue(any(e[0] == "dungeon_guardian_slam_telegraphed"
                            for e in sim.events))
        sim.run_ticks(15)
        self.assertTrue(any(e[0] == "dungeon_guardian_slam"
                            for e in sim.events))
        # Golpe nivel 2: 35 bruto - 4 armadura = 31 (más ataques).
        self.assertGreaterEqual(hp_before - sim.units[unit_ids[0]].hp,
                                31)

    def test_exterior_ticks_during_expedition(self):
        sim = make_sim()
        enter(sim, 1, ("guerrero",))
        sim.next_wave_tick = 5
        sim.run_ticks(5)
        self.assertEqual(sim.active_wave_index, 1)
        self.assertIsNotNone(sim.active_expedition)


class TestCards(unittest.TestCase):
    def test_initial_hand_and_deck(self):
        sim = make_sim()
        self.assertEqual(len(sim.hand), 2)
        self.assertEqual(len(sim.deck), 26)
        sim2 = make_sim()
        self.assertEqual(sim.hand, sim2.hand)

    def test_draft_choose_queue_and_hand_full(self):
        sim = make_sim()
        sim._queue_draft("wave")
        self.assertEqual(len(sim.active_draft["options"]), 3)
        sim._queue_draft("camp")
        self.assertEqual(sim.draft_queue, ["camp"])
        option = sim.active_draft["options"][0]
        self.assertEqual(sim.choose_card("cosecha_negra")
                         if option != "cosecha_negra" else (False, "x"),
                         (False, "not_in_draft")
                         if option != "cosecha_negra" else (False, "x"))
        ok, reason = sim.choose_card(option)
        self.assertTrue(ok, reason)
        self.assertIn(option, sim.hand)
        self.assertEqual(sim.active_draft["source"], "camp")
        # Mano llena: exige descarte.
        sim.hand = list(CARD_ORDER[:5])
        option2 = sim.active_draft["options"][0]
        self.assertEqual(sim.choose_card(option2), (False, "hand_full"))
        self.assertEqual(sim.choose_card(option2, "juicio_del_velo"),
                         (False, "discard_not_in_hand"))
        ok, reason = sim.choose_card(option2, sim.hand[0])
        self.assertTrue(ok, reason)
        self.assertEqual(len(sim.hand), 5)
        self.assertIsNone(sim.active_draft)
        self.assertEqual(sim.choose_card(option2), (False, "no_draft"))

    def test_discard_and_draw(self):
        sim = make_sim()
        card = sim.hand[0]
        ok, _ = sim.discard_card(card)
        self.assertTrue(ok)
        self.assertEqual(len(sim.hand), 2)  # roba reemplazo
        self.assertIn(card, sim.discard_pile)
        self.assertEqual(sim.discard_card("juicio_del_velo")
                         if "juicio_del_velo" not in sim.hand
                         else (False, "x"),
                         (False, "not_in_hand")
                         if "juicio_del_velo" not in sim.hand
                         else (False, "x"))
        sim.hand = list(CARD_ORDER[:5])
        self.assertEqual(sim.draw_card(), (False, "hand_full"))

    def test_play_rejections(self):
        sim = rich(make_sim())
        self.assertEqual(sim.play_card("dragon"), (False, "unknown_card"))
        sim.hand = ["cosecha_negra"]
        self.assertEqual(sim.play_card("veta_menor"),
                         (False, "not_in_hand"))
        sim.bank.amounts[int(GOLD)] = 0
        self.assertEqual(sim.play_card("cosecha_negra"),
                         (False, "cannot_afford"))
        sim.hand = ["paso_de_niebla"]
        self.assertEqual(sim.play_card("paso_de_niebla"),
                         (False, "invalid_target"))
        self.assertEqual(sim.play_card("paso_de_niebla", 99999),
                         (False, "out_of_bounds"))
        sim.hand = ["vendaje_de_campo"]
        self.assertEqual(sim.play_card("vendaje_de_campo"),
                         (False, "no_valid_target"))
        sim.hand = ["lluvia_de_flechas"]
        self.assertEqual(sim.play_card("lluvia_de_flechas"),
                         (False, "no_valid_target"))

    def test_economy_cards_exact(self):
        sim = rich(make_sim(), 100)
        give_card(sim, "cosecha_negra")
        ok, reason = sim.play_card("cosecha_negra")
        self.assertTrue(ok, reason)
        self.assertEqual(sim.bank.amount(GOLD), 95)
        self.assertEqual(sim.bank.amount(FOOD), 140)
        self.assertEqual(sim.bank.amount(WOOD), 120)
        self.assertEqual(len(sim.hand), 1)  # robó reemplazo
        give_card(sim, "veta_menor")
        sim.play_card("veta_menor")
        self.assertEqual(sim.bank.amount(WOOD), 110)
        self.assertEqual(sim.bank.amount(STONE), 125)
        self.assertEqual(sim.bank.amount(IRON), 110)

    def test_heal_and_repair_cards(self):
        sim = rich(make_sim())
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.units[1].hp = 80
        give_card(sim, "vendaje_de_campo")
        sim.play_card("vendaje_de_campo")
        self.assertEqual(sim.units[1].hp, 90)  # tope vida máxima
        house = insert_building(sim, 90, "house", idx(sim, 6, 6))
        house.hp = 10
        give_card(sim, "reparacion_urgente")
        sim.play_card("reparacion_urgente")
        self.assertEqual(house.hp, 70)
        sim.units[1].hp = 10
        house.hp = 10
        give_card(sim, "corazon_del_reino")
        sim.play_card("corazon_del_reino")
        self.assertEqual(sim.units[1].hp, 90)
        self.assertEqual(house.hp, 120)
        self.assertEqual(sim._modifier("unit_armor"), 3)

    def test_reveal_card_never_reveals_danger(self):
        danger = idx(make_sim(), 5, 5)
        hidden = [idx(make_sim(), x, y) for x in range(3, 8)
                  for y in range(3, 8)]
        sim = rich(make_sim(dangers=[danger], hidden=hidden))
        give_card(sim, "paso_de_niebla")
        ok, reason = sim.play_card("paso_de_niebla", danger)
        self.assertTrue(ok, reason)
        self.assertEqual(sim.grid.states[danger], TileState.HIDDEN)
        self.assertEqual(sim.grid.states[idx(sim, 4, 5)],
                         TileState.REVEALED)

    def test_worker_and_speed_modifier_cards_expiry(self):
        sim = rich(make_sim())
        self.assertEqual(sim.gather_ticks, 10)
        give_card(sim, "manos_incansables")
        sim.play_card("manos_incansables")
        self.assertEqual(sim._modifier("worker_speed_percent"), 50)
        self.assertEqual(sim.gather_ticks, 7)
        give_card(sim, "marcha_de_ceniza")
        sim.play_card("marcha_de_ceniza")
        self.assertEqual(sim._modifier("unit_speed_percent"), 40)
        self.assertEqual(sim._modifier("worker_speed_percent"), 60)
        # Expiración exacta: jugadas en tick 0, duran 600 ticks.
        sim.tick_count = 599
        self.assertEqual(sim._modifier("unit_speed_percent"), 40)
        sim.tick_count = 600
        self.assertEqual(sim._modifier("unit_speed_percent"), 0)

    def test_damage_and_armor_modifier_cards(self):
        sim = rich(make_sim())
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 6, 5))
        give_card(sim, "filo_consagrado")
        sim.play_card("filo_consagrado")
        sim.tick()
        # Guerrero: 12+4=16 bruto - 3 armadura = 13.
        self.assertEqual(sim.enemies[1].hp, 95 - 13)
        # Orco golpea al guerrero el mismo tick: 12-4=8.
        self.assertEqual(sim.units[1].hp, 90 - 8)
        give_card(sim, "muro_de_sombras")
        sim.play_card("muro_de_sombras")
        self.assertEqual(sim._modifier("building_armor"), 3)
        self.assertEqual(sim._unit_armor_total(sim.units[1]), 6)
        house = insert_building(sim, 91, "house", idx(sim, 7, 7))
        sim._damage_building_combat(house, 12, 2)
        # 12+2 - 0 armadura casa - 3 carta = 11.
        self.assertEqual(house.hp, 120 - 11)

    def test_rain_and_judgment_cards(self):
        sim = rich(make_sim())
        sim.spawn_enemy("trasgo", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 15, 15))
        give_card(sim, "lluvia_de_flechas")
        sim.play_card("lluvia_de_flechas")
        self.assertEqual(sim.enemies[1].hp, 35 - 25)
        self.assertEqual(sim.enemies[2].hp, 95 - 22)  # 25-3 armadura
        give_card(sim, "juicio_del_velo")
        sim.play_card("juicio_del_velo", idx(sim, 15, 15))
        # Mágico 60 - armadura//2=1 -> 59; el trasgo queda fuera.
        self.assertEqual(sim.enemies[2].hp, 73 - 59)
        self.assertEqual(sim.enemies[1].hp, 10)

    def test_draft_triggers_wave_camp_boss(self):
        sim = rich(make_sim())
        sim.next_wave_tick = 5
        sim.run_ticks(5)
        for enemy in list(sim.alive_enemies):
            sim._damage_enemy(enemy, 10000, "physical", "test")
        sim.tick()
        self.assertEqual(sim.active_draft["source"], "wave")
        sim2 = rich(make_sim())
        sim2.next_camp_tick = 1
        sim2.tick()
        camp = next(iter(sim2.camps.values()))
        for guard_id in camp.guard_ids:
            sim2._damage_enemy(sim2.enemies[guard_id], 10000,
                               "physical", "test")
        sim2.tick()
        self.assertEqual(sim2.active_draft["source"], "camp")
        sim3 = rich(make_sim())
        sim3.spawn_enemy("vorath", idx(sim3, 15, 15))
        sim3._damage_enemy(sim3.enemies[1], 10000, "physical", "test")
        self.assertEqual(sim3.active_draft["source"], "boss")
        self.assertEqual(len(sim3.relics_owned), 1)


class TestRelics(unittest.TestCase):
    def test_grant_duplicate_unknown_exhausted(self):
        sim = rich(make_sim())
        self.assertEqual(sim.grant_relic("dragon"),
                         (False, "unknown_relic"))
        self.assertEqual(sim.grant_relic("filo_de_ceniza"), (True, "ok"))
        self.assertEqual(sim.grant_relic("filo_de_ceniza"),
                         (False, "duplicate_relic"))
        for relic_id in RELIC_ORDER:
            sim.grant_relic(relic_id)
        self.assertEqual(len(sim.relics_owned), 8)
        gold, crystal = sim.bank.amount(GOLD), sim.bank.amount(CRYSTAL)
        sim._grant_next_relic("dungeon")
        self.assertEqual(sim.bank.amount(GOLD), gold + 60)
        self.assertEqual(sim.bank.amount(CRYSTAL), crystal + 5)
        self.assertTrue(any(e[0] == "relic_exhausted_reward"
                            for e in sim.events))

    def test_capacity_damage_armor_relics(self):
        sim = make_sim()
        self.assertEqual(sim.capacity, 200)
        sim.grant_relic("corazon_de_piedra")
        self.assertEqual(sim.capacity, 300)
        sim.grant_relic("filo_de_ceniza")
        sim.grant_relic("escudo_del_umbral")
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 6, 5))
        sim.tick()
        # Guerrero 12+3-3=12; orco 12-(4+2)=6.
        self.assertEqual(sim.enemies[1].hp, 95 - 12)
        self.assertEqual(sim.units[1].hp, 90 - 6)

    def test_gold_loot_relic(self):
        sim = make_sim()
        sim.grant_relic("moneda_del_cuervo")
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("trasgo", idx(sim, 6, 5))
        gold = sim.bank.amount(GOLD)
        sim._damage_enemy(sim.enemies[1], 10000, "physical", "test", 1)
        self.assertEqual(sim.bank.amount(GOLD), gold + 6)  # 4 + 2

    def test_dungeon_loot_and_trap_relic(self):
        sim = rich(make_sim())
        sim.grant_relic("ojo_del_explorador")
        unit_ids = enter(sim, 1, ("guerrero",))
        interior = sim.dungeons[1].ensure_interior()
        for enemy in interior.alive_enemies():
            enemy.alive = False
        chest = interior.chests[1]
        sim.bank.amounts[int(GOLD)] = 0
        sim.order_dungeon_move(unit_ids, chest.cell)
        for _ in range(2000):
            sim.tick()
            if chest.looted:
                break
        # Cofre oro 50 -> +25 ojo = 75 (sin moneda del cuervo).
        self.assertEqual(sim.bank.amount(GOLD), 75)

    def test_watch_bell_relic(self):
        sim = make_sim()
        sim.grant_relic("campana_de_vigia")
        sim.next_wave_tick = 1000
        sim.tick_count = 99
        sim.tick()
        self.assertTrue(any(e[0] == "wave_warning" for e in sim.events))
        tower = insert_building(sim, 92, "defensive_tower",
                                idx(sim, 5, 10))
        sim.spawn_enemy("esqueleto", idx(sim, 11, 10))
        sim._update_towers()
        # Alcance 5000+1000=6000: dispara a 6 casillas.
        self.assertEqual(len(sim.projectiles), 1)

    def test_mist_cloak_relic(self):
        danger = idx(make_sim(), 10, 5)
        sim = make_sim(dangers=[danger])
        sim.grant_relic("manto_de_niebla")
        sim.spawn_unit("guerrero", idx(sim, 9, 10))  # Chebyshev 5
        ok, _reason, outcome = sim.reveal_cell(danger)
        self.assertTrue(ok)
        self.assertEqual(outcome, "ambush")
        sim2 = make_sim(dangers=[danger])
        sim2.spawn_unit("guerrero", idx(sim2, 9, 10))
        _ok, _r, outcome2 = sim2.reveal_cell(danger)
        self.assertEqual(outcome2, "lost")

    def test_antivenom_relic(self):
        sim = make_sim()
        sim.grant_relic("frasco_antiveneno")
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("arana", idx(sim, 6, 5))
        sim.tick()
        unit = sim.units[1]
        self.assertEqual(unit.slow_ticks, 19)  # 20 - 1 del tick
        hp = unit.hp
        unit.poison_ticks = 40
        unit.poison_counter = 0
        sim.run_ticks(20)
        # Sin daño de veneno (la araña puede seguir golpeando: se
        # retira para aislar el veneno).
        self.assertLessEqual(unit.hp, hp)
        sim.enemies[1].alive = False
        hp = unit.hp
        unit.poison_ticks = 40
        unit.poison_counter = 0
        sim.run_ticks(20)
        self.assertEqual(unit.hp, hp)

    def test_modifier_stacking_caps(self):
        sim = rich(make_sim())
        sim.grant_relic("filo_de_ceniza")
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        for _ in range(3):
            give_card(sim, "filo_consagrado")
            sim.play_card("filo_consagrado")
        # Reliquia 3 + cartas 12 -> tope +10.
        self.assertEqual(sim._unit_bonus_damage(sim.units[1]), 10)


class TestProgressionAndXP(unittest.TestCase):
    def test_objectives_and_renown_wave(self):
        sim = rich(make_sim())
        sim.next_wave_tick = 5
        sim.run_ticks(5)
        for enemy in list(sim.alive_enemies):
            sim._damage_enemy(enemy, 10000, "physical", "test")
        sim.tick()
        self.assertIn("primera_oleada", sim.completed_objectives)
        # Renombre: oleada 10 + objetivo 20.
        self.assertEqual(sim.renown, 30)
        state = {o["id"]: o for o in sim.objectives_state()}
        self.assertTrue(state["primera_oleada"]["completed"])
        self.assertEqual(state["primera_oleada"]["progress"], 1)

    def test_kingdom_level_up_event(self):
        sim = make_sim()
        sim._add_renown(50)
        self.assertEqual(sim.kingdom_level, 2)
        self.assertIn(("kingdom_level_up", 2), sim.events)

    def test_xp_kill_and_assist(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_unit("guerrero", idx(sim, 5, 7))
        sim.spawn_unit("guerrero", idx(sim, 18, 18))
        sim.order_units_hold([2, 3])  # asistencias sin rematar
        sim.spawn_enemy("trasgo", idx(sim, 6, 5))
        for _ in range(40):
            sim.tick()
            if not sim.enemies[1].alive:
                break
        # Guerrero mata al trasgo (12-0=12 por golpe, 35 vida: 3).
        self.assertFalse(sim.enemies[1].alive)
        self.assertEqual(sim.units[1].xp, 10)
        self.assertEqual(sim.units[2].xp, 5)  # asistencia cercana
        self.assertEqual(sim.units[3].xp, 0)  # lejos

    def test_level_up_bonuses_exact(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        unit = sim.units[1]
        unit.hp = 50
        sim._award_xp(unit, 80)  # nivel 3 de golpe
        self.assertEqual(unit.level, 3)
        self.assertEqual(unit.hp_max, 90 + 18)
        self.assertEqual(unit.hp, 50 + 18)
        self.assertEqual(sim._unit_bonus_damage(unit), 4)
        self.assertEqual(sim._unit_armor_total(unit), 5)
        self.assertIn(("unit_level_up", 1, 2), sim.events)
        self.assertIn(("unit_level_up", 1, 3), sim.events)
        sim.spawn_enemy("orco", idx(sim, 6, 5))
        sim.tick()
        # Daño nivel 3: 12+4-3=13.
        self.assertEqual(sim.enemies[1].hp, 95 - 13)


class TestGate(unittest.TestCase):
    def test_gate_catalog(self):
        entry = BUILDING_CATALOG["gate"]
        self.assertTrue(entry["buildable"])
        self.assertTrue(entry["gate"])
        self.assertEqual(entry["prereq"], "wall")
        self.assertEqual(entry["hp"], 180)
        self.assertEqual(entry["cost"], {STONE: 15, IRON: 5})
        self.assertEqual(BUILDING_ARMOR["gate"], 2)

    def corridor_sim(self, gate_state="built"):
        sim = rich(make_sim())
        for y in range(20):
            if y == 10:
                continue
            insert_building(sim, 100 + y, "wall", idx(sim, 12, y))
        gate = BuildingInstance(200, "gate", idx(sim, 12, 10),
                                state=gate_state)
        sim.buildings[200] = gate
        sim.grid.states[idx(sim, 12, 10)] = TileState.OCCUPIED
        return sim, gate

    def test_player_passes_hostile_blocked(self):
        sim, _gate = self.corridor_sim()
        player = sim._find_path(idx(sim, 5, 10), idx(sim, 15, 10),
                                False, "player")
        self.assertGreaterEqual(player["cost"], 0)
        self.assertIn(idx(sim, 12, 10), player["path"])
        hostile = sim._find_path(idx(sim, 5, 10), idx(sim, 15, 10),
                                 False, "hostile")
        self.assertEqual(hostile["cost"], -1)
        self.assertTrue(sim._transitable(idx(sim, 12, 10), "player"))
        self.assertFalse(sim._transitable(idx(sim, 12, 10), "hostile"))
        # API directa con gate_cells explícito.
        self.assertTrue(is_transitable(
            sim.world, sim.grid, sim.registry, sim.building_cells,
            idx(sim, 12, 10), sim.gate_cells))

    def test_gate_site_blocks_player(self):
        sim, _gate = self.corridor_sim(gate_state="site")
        player = sim._find_path(idx(sim, 5, 10), idx(sim, 15, 10),
                                False, "player")
        self.assertEqual(player["cost"], -1)

    def test_worker_and_unit_cross_gate(self):
        sim, _gate = self.corridor_sim()
        teleport(sim, 1, idx(sim, 5, 10))
        ok, reason = sim.order_move(1, idx(sim, 15, 10))
        self.assertTrue(ok, reason)
        sim.run_ticks(80)
        self.assertEqual(sim.workers[1].cell_idx, idx(sim, 15, 10))
        sim.spawn_unit("guerrero", idx(sim, 5, 10))
        ok, reason = sim.order_units_move([1], idx(sim, 15, 10))
        self.assertTrue(ok, reason)
        sim.run_ticks(80)
        self.assertEqual(sim.units[1].cell_idx, idx(sim, 15, 10))

    def test_enemy_sieges_gate(self):
        sim, gate = self.corridor_sim()
        # Orco al este; el centro de mando (10,10) queda al oeste.
        sim.spawn_enemy("orco", idx(sim, 15, 10))
        sim.run_ticks(80)
        # El orco no cruza: asedia la puerta (12+2-2=12 por golpe).
        self.assertLess(gate.hp, 180)
        self.assertGreater(sim.enemies[1].cell_idx % 20, 12)
        self.assertEqual((180 - gate.hp) % 12, 0)

    def test_gate_placement_does_not_enclose(self):
        sim = rich(make_sim())
        for y in range(20):
            if y == 10:
                continue
            insert_building(sim, 100 + y, "wall", idx(sim, 12, y))
        insert_building(sim, 300, "warehouse", idx(sim, 15, 10))
        # Muralla en el hueco: encerraría el almacén del este.
        self.assertEqual(sim.placement_reason("wall", idx(sim, 12, 10)),
                         "blocks_path")
        # Puerta en el hueco: válida (deja pasar al jugador).
        self.assertEqual(sim.placement_reason("gate", idx(sim, 12, 10)),
                         "")
        ok, reason = sim.place_building("gate", idx(sim, 12, 10))
        self.assertTrue(ok, reason)

    def test_gate_requires_wall_prereq(self):
        sim = rich(make_sim())
        self.assertEqual(sim.placement_reason("gate", idx(sim, 12, 10)),
                         "missing_prereq")
        build_now(sim, "wall", idx(sim, 12, 12))
        rich(sim)
        self.assertEqual(sim.placement_reason("gate", idx(sim, 12, 10)),
                         "")


class TestDeterminismPhase5(unittest.TestCase):
    def run_scenario(self):
        sim = rich(make_sim())
        unit_ids = enter(sim, 1, ("guerrero", "explorador"))
        interior = sim.dungeons[1].ensure_interior()
        chest = interior.chests[1]
        sim.order_dungeon_move(unit_ids, chest.cell)
        sim._queue_draft("wave")
        sim.choose_card(sim.active_draft["options"][0])
        sim.run_ticks(120)
        sim.order_dungeon_retreat(unit_ids)
        sim.run_ticks(120)
        return sim

    def test_same_orders_same_snapshot_and_events(self):
        a = self.run_scenario()
        b = self.run_scenario()
        self.assertEqual(a.snapshot(), b.snapshot())
        self.assertEqual(a.events, b.events)


if __name__ == "__main__":
    unittest.main()
