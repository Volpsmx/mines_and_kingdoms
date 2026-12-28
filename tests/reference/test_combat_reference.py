"""Pruebas del espejo Python de Fase 4 (ejército y combate).

Cantidades y ticks exactos según combat_reference: daño mitigado
max(1, bruto-armadura), mágico mitiga armadura//2, enfriamientos en
ticks, proyectiles con posición/velocidad/impacto, oleadas y jefe
por fases, emboscada de peligro con/sin ejército y determinismo.
"""
import unittest

from combat_reference import (
    BOSS_WAVE, ENEMY_CATALOG, UNIT_CATALOG, building_damage,
    camp_composition, mitigated_damage, wave_composition,
)
from minesweeper_reference import GameStatus, TileState
from settlement_reference import BuildingInstance
from test_settlement_reference import build_now, idx, make_sim, teleport
from world_reference import ResourceType

WOOD = ResourceType.WOOD
STONE = ResourceType.STONE
IRON = ResourceType.IRON
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL


def rich(sim, amount=150):
    for resource in (WOOD, STONE, IRON, GOLD, FOOD, CRYSTAL):
        sim.bank.amounts[int(resource)] = amount
    sim.bank.set_capacity(1000)
    return sim


def insert_building(sim, instance_id, building_id, cell):
    building = BuildingInstance(instance_id, building_id, cell,
                                state="built")
    sim.buildings[instance_id] = building
    sim.grid.states[cell] = TileState.OCCUPIED
    return building


class TestCatalogsAndDamage(unittest.TestCase):
    def test_six_units_distinct_roles_and_stats(self):
        self.assertEqual(
            list(UNIT_CATALOG),
            ["guerrero", "arquero", "explorador", "lancero",
             "caballeria", "mago"])
        roles = {e["role"] for e in UNIT_CATALOG.values()}
        self.assertEqual(len(roles), 6)
        for entry in UNIT_CATALOG.values():
            for field in ("hp", "damage", "armor", "range_milli",
                          "cooldown_ticks", "speed_milli", "cost",
                          "train_ticks", "pop_cost", "upkeep_food"):
                self.assertIn(field, entry)
        self.assertIn(CRYSTAL, UNIT_CATALOG["mago"]["cost"])
        self.assertGreater(UNIT_CATALOG["caballeria"]["speed_milli"],
                           UNIT_CATALOG["guerrero"]["speed_milli"])
        self.assertGreater(UNIT_CATALOG["arquero"]["range_milli"],
                           UNIT_CATALOG["guerrero"]["range_milli"])

    def test_six_enemies_distinct_roles(self):
        self.assertEqual(
            list(ENEMY_CATALOG),
            ["trasgo", "orco", "esqueleto", "troll", "arana", "bestia"])
        self.assertTrue(ENEMY_CATALOG["trasgo"]["flee_low_hp"])
        self.assertGreater(ENEMY_CATALOG["troll"]["siege_bonus"], 10)
        self.assertGreater(ENEMY_CATALOG["esqueleto"]["range_milli"],
                           3000)
        self.assertIn("poison", ENEMY_CATALOG["arana"]["tags"])
        self.assertIn("beast", ENEMY_CATALOG["bestia"]["tags"])

    def test_mitigated_damage_exact(self):
        self.assertEqual(mitigated_damage(12, 3), 9)
        self.assertEqual(mitigated_damage(5, 9), 1)
        self.assertEqual(mitigated_damage(14, 3, "magic"), 13)
        self.assertEqual(mitigated_damage(14, 4, "magic"), 12)
        self.assertEqual(building_damage(22, 18, "wall"), 37)
        self.assertEqual(building_damage(6, 0, "command_center"), 4)


class TestRecruitment(unittest.TestCase):
    def make_barracks(self):
        sim = rich(make_sim())
        build_now(sim, "house", idx(sim, 8, 10))
        rich(sim)
        barracks = build_now(sim, "barracks", idx(sim, 12, 10))
        rich(sim)
        return sim, barracks

    def test_recruit_cost_time_and_spawn(self):
        sim, barracks = self.make_barracks()
        food_before = sim.bank.amount(FOOD)
        ok, reason = sim.order_recruit(barracks.instance_id, "guerrero")
        self.assertTrue(ok, reason)
        self.assertEqual(sim.bank.amount(FOOD), food_before - 20)
        self.assertEqual(sim.bank.amount(IRON), 140)
        self.assertEqual(sim.recruit_queue_count(), 1)
        self.assertEqual(sim.population, 4)  # 3 trabajadores + cola
        sim.run_ticks(99)
        self.assertEqual(sim.alive_units, [])
        sim.tick()  # tick 100: entrenamiento completo
        self.assertEqual(len(sim.alive_units), 1)
        unit = sim.alive_units[0]
        self.assertEqual(unit.type_id, "guerrero")
        self.assertIn(unit.cell_idx,
                      [idx(sim, 12, 9), idx(sim, 11, 10),
                       idx(sim, 13, 10), idx(sim, 12, 11)])
        self.assertIn(("unit_recruited", unit.unit_id, "guerrero",
                       barracks.instance_id), sim.events)

    def test_recruit_rejections(self):
        sim, barracks = self.make_barracks()
        self.assertEqual(sim.order_recruit(999, "guerrero"),
                         (False, "unknown_instance"))
        house = [b for b in sim.buildings.values()
                 if b.building_id == "house"][0]
        self.assertEqual(sim.order_recruit(house.instance_id, "guerrero"),
                         (False, "not_barracks"))
        self.assertEqual(sim.order_recruit(barracks.instance_id, "dragon"),
                         (False, "unknown_unit"))
        sim.bank.amounts[int(FOOD)] = 0
        self.assertEqual(sim.order_recruit(barracks.instance_id, "guerrero"),
                         (False, "cannot_afford"))

    def test_recruit_population_cap_and_queue_max(self):
        sim, barracks = self.make_barracks()
        # Población: centro 5 + casa 4 = 9; 3 trabajadores.
        for _ in range(5):
            ok, reason = sim.order_recruit(barracks.instance_id,
                                           "guerrero")
            self.assertTrue(ok, reason)
        self.assertEqual(sim.order_recruit(barracks.instance_id,
                                           "guerrero"),
                         (False, "queue_full"))
        sim2, barracks2 = self.make_barracks()
        # Caballería cuesta 2 de población: 3 + 2+2+2 = 9, la 4.ª no.
        for _ in range(3):
            ok, reason = sim2.order_recruit(barracks2.instance_id,
                                            "caballeria")
            self.assertTrue(ok, reason)
        self.assertEqual(sim2.order_recruit(barracks2.instance_id,
                                            "caballeria"),
                         (False, "population_cap"))

    def test_cancel_recruit_refunds_full(self):
        sim, barracks = self.make_barracks()
        sim.order_recruit(barracks.instance_id, "mago")
        crystal = sim.bank.amount(CRYSTAL)
        ok, _ = sim.cancel_recruit(barracks.instance_id)
        self.assertTrue(ok)
        self.assertEqual(sim.bank.amount(CRYSTAL), crystal + 8)
        self.assertEqual(sim.cancel_recruit(barracks.instance_id),
                         (False, "queue_empty"))

    def test_barracks_level_trains_faster(self):
        sim, barracks = self.make_barracks()
        barracks.level = 3  # preparación: nivel ya alcanzado
        sim.order_recruit(barracks.instance_id, "guerrero")
        # ceil(100*100/150) = 67 ticks.
        self.assertEqual(
            sim.recruit_queues[barracks.instance_id][0][1], 67)

    def test_losing_barracks_cancels_queue_half_refund(self):
        sim, barracks = self.make_barracks()
        sim.order_recruit(barracks.instance_id, "guerrero")
        food = sim.bank.amount(FOOD)
        sim.damage_building(barracks.instance_id, 10000)
        self.assertEqual(sim.recruit_queue_count(), 0)
        self.assertEqual(sim.bank.amount(FOOD), food + 10)


class TestUpkeep(unittest.TestCase):
    def test_upkeep_charged_with_food_period(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_unit("caballeria", idx(sim, 6, 5))
        self.assertEqual(sim.military_upkeep, 3)  # 1 + 2
        sim.bank.amounts[int(FOOD)] = 100
        sim.tick_count = 599
        sim.tick()  # tick 600: 3 trabajadores + 3 manutención
        self.assertEqual(sim.bank.amount(FOOD), 94)
        self.assertFalse(sim.military_starving)

    def test_military_starvation_halves_damage_and_speed(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 6, 5))
        sim.bank.amounts[int(FOOD)] = 2  # no alcanza 3+1
        sim.tick_count = 599
        sim.tick()
        self.assertTrue(sim.starving)
        self.assertTrue(sim.military_starving)
        self.assertEqual(sim.bank.amount(FOOD), 0)
        # Daño guerrero con hambre: max(1, 12//2)=6, menos armadura 3.
        self.assertEqual(sim.enemies[1].hp, 95 - 3)


class TestOrdersAndMovement(unittest.TestCase):
    def test_move_order_arrives_and_idles(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        ok, reason = sim.order_units_move([1], idx(sim, 8, 5))
        self.assertTrue(ok, reason)
        sim.run_ticks(30)
        unit = sim.units[1]
        self.assertEqual(unit.cell_idx, idx(sim, 8, 5))
        self.assertEqual(unit.order, "idle")

    def test_group_move_formation_distinct_cells(self):
        sim = make_sim()
        for i in range(4):
            sim.spawn_unit("guerrero", idx(sim, 3, 3 + i))
        ok, reason = sim.order_units_move([1, 2, 3, 4], idx(sim, 12, 12))
        self.assertTrue(ok, reason)
        dests = [sim.units[i].dest_cell for i in (1, 2, 3, 4)]
        self.assertEqual(len(set(dests)), 4)
        sim.run_ticks(120)
        cells = {sim.units[i].cell_idx for i in (1, 2, 3, 4)}
        self.assertEqual(len(cells), 4)

    def test_attack_move_engages_on_the_way(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 3, 5))
        sim.spawn_enemy("trasgo", idx(sim, 7, 5))
        sim.order_units_attack_move([1], idx(sim, 12, 5))
        for _ in range(300):
            sim.tick()
            if not sim.enemies[1].alive:
                break
        self.assertFalse(sim.enemies[1].alive)

    def test_hold_does_not_chase(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 8, 5))
        sim.order_units_hold([1])
        start = sim.units[1].cell_idx
        sim.run_ticks(5)
        self.assertEqual(sim.units[1].cell_idx, start)
        self.assertEqual(sim.units[1].state, "holding")

    def test_patrol_ping_pong(self):
        sim = make_sim()
        sim.spawn_unit("explorador", idx(sim, 5, 5))
        sim.order_units_patrol([1], idx(sim, 9, 5))
        seen = set()
        for _ in range(200):
            sim.tick()
            seen.add(sim.units[1].cell_idx)
        self.assertIn(idx(sim, 9, 5), seen)
        self.assertIn(idx(sim, 5, 5), seen)
        self.assertEqual(sim.units[1].order, "patrol")

    def test_attack_order_and_rejections(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("trasgo", idx(sim, 10, 5))
        self.assertEqual(sim.order_units_attack([99], 1),
                         (False, "unknown_unit"))
        self.assertEqual(sim.order_units_attack([1], 99),
                         (False, "unknown_enemy"))
        ok, _ = sim.order_units_attack([1], 1)
        self.assertTrue(ok)
        for _ in range(300):
            sim.tick()
            if not sim.enemies[1].alive:
                break
        self.assertFalse(sim.enemies[1].alive)
        self.assertEqual(sim.order_units_attack([1], 1),
                         (False, "enemy_dead"))

    def test_separation_pushes_apart(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.run_ticks(10)
        a, b = sim.units[1], sim.units[2]
        dist = abs(a.pos_milli_x - b.pos_milli_x)
        self.assertGreaterEqual(dist, 600)

    def test_explorer_reveals_safe_adjacent_never_danger(self):
        sim = make_sim(hidden=[5 * 20 + 6, 6 * 20 + 6],
                       dangers=[6 * 20 + 5])
        sim.spawn_unit("explorador", idx(sim, 5, 5))
        sim.run_ticks(20)
        self.assertEqual(sim.grid.states[idx(sim, 6, 5)],
                         TileState.REVEALED)
        self.assertEqual(sim.grid.states[idx(sim, 5, 6)],
                         TileState.HIDDEN)
        self.assertEqual(sim.game.status, GameStatus.PLAYING)


class TestCombatExact(unittest.TestCase):
    def test_melee_duel_exact_ticks_and_loot(self):
        sim = rich(make_sim())
        sim.bank.amounts[int(GOLD)] = 0
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 6, 5))
        sim.tick()
        # Guerrero: 12-3=9. Orco: 12-4=8.
        self.assertEqual(sim.enemies[1].hp, 86)
        self.assertEqual(sim.units[1].hp, 82)
        for _ in range(100):
            sim.tick()
            if not sim.enemies[1].alive:
                break
        # Golpes del guerrero en ticks 1,11,...,101: 11*9=99 >= 95.
        self.assertEqual(sim.tick_count, 101)
        self.assertFalse(sim.enemies[1].alive)
        # Orco golpeó en 1,12,...,100: 10*8=80; 90-80=10.
        self.assertEqual(sim.units[1].hp, 10)
        self.assertEqual(sim.bank.amount(GOLD), 10)  # botín del orco

    def test_archer_projectile_travel_and_impact(self):
        sim = make_sim()
        sim.spawn_unit("arquero", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 9, 5))
        # El orco persigue al arquero; el proyectil vuela 600/tick.
        sim.tick()
        projectile = sim.projectiles[1]
        self.assertTrue(projectile.alive)
        self.assertEqual(projectile.pos_milli_x, 5500 + 600)
        for _ in range(20):
            sim.tick()
            if sim.enemies[1].hp < 95:
                break
        self.assertEqual(sim.enemies[1].hp, 95 - 7)  # 10-3 armadura

    def test_mage_aoe_splash_half(self):
        sim = make_sim()
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_unit("mago", idx(sim, 5, 5))
        sim.spawn_enemy("orco", idx(sim, 8, 5))
        sim.spawn_enemy("trasgo", idx(sim, 8, 6))
        for _ in range(30):
            sim.tick()
            if sim.enemies[1].hp < 95:
                break
        # Objetivo: 14 - 3//2 = 13. Salpicadura: 7 - 0 = 7.
        self.assertEqual(sim.enemies[1].hp, 82)
        self.assertEqual(sim.enemies[2].hp, 28)

    def test_lancer_bonus_vs_beast_not_orc(self):
        sim = make_sim()
        sim.spawn_unit("lancero", idx(sim, 5, 5))
        sim.spawn_enemy("bestia", idx(sim, 6, 5))
        sim.tick()
        self.assertEqual(sim.enemies[1].hp, 140 - 18)  # 10+10-2
        sim2 = make_sim()
        sim2.spawn_unit("lancero", idx(sim2, 5, 5))
        sim2.spawn_enemy("orco", idx(sim2, 6, 5))
        sim2.tick()
        self.assertEqual(sim2.enemies[1].hp, 95 - 7)  # 10-3, sin bonus

    def test_cavalry_charge_bonus_after_moving(self):
        sim = make_sim()
        sim.spawn_unit("caballeria", idx(sim, 2, 5))
        sim.spawn_enemy("orco", idx(sim, 12, 5))
        sim.order_units_attack([1], 1)
        hp_before = None
        for _ in range(200):
            hp_before = sim.enemies[1].hp
            sim.tick()
            if sim.enemies[1].hp < hp_before:
                break
        # Carga: 16+12-3 = 25 en el primer golpe tras correr.
        self.assertEqual(hp_before - sim.enemies[1].hp, 25)

    def test_spider_slow_and_poison(self):
        sim = make_sim()
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("arana", idx(sim, 6, 5))
        sim.tick()
        unit = sim.units[1]
        self.assertEqual(unit.hp, 86)  # 8-4
        self.assertGreater(unit.slow_ticks, 0)
        self.assertGreater(unit.poison_ticks, 0)
        sim.run_ticks(9)  # tick 10: segundo mordisco + veneno
        self.assertEqual(unit.hp, 86 - 4 - 1)

    def test_tower_kills_skeleton_in_exact_ticks(self):
        sim = rich(make_sim())
        build_now(sim, "defensive_tower", idx(sim, 5, 10))
        sim.bank.set_capacity(1000)
        sim.bank.amounts[int(GOLD)] = 0
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_enemy("esqueleto", idx(sim, 7, 10))
        # Torre: daño 18-1=17, cd 15, proyectil 700, distancia 2000:
        # impactos en ticks 3, 18 y 33. Esqueleto hp 50: muere al 33.
        sim.run_ticks(32)
        self.assertTrue(sim.enemies[1].alive)
        self.assertEqual(sim.enemies[1].hp, 16)
        sim.tick()
        self.assertFalse(sim.enemies[1].alive)
        self.assertEqual(sim.bank.amount(GOLD), 8)
        # El esqueleto disparó al centro: 9-2=7 por impacto (2 veces).
        self.assertEqual(sim.command_center.hp, 500 - 14)

    def test_wall_blocks_and_falls_then_enemy_crosses(self):
        blocked = [i for i in range(400)
                   if i % 20 == 8 and i // 20 != 10]
        sim = make_sim(blocked=blocked)
        wall = insert_building(sim, 99, "wall", idx(sim, 8, 10))
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_enemy("orco", idx(sim, 5, 10))
        sim.run_ticks(10)
        enemy = sim.enemies[1]
        self.assertEqual(enemy.ai_state, "siege")
        self.assertEqual(enemy.target_id, 99)
        # Primer golpe al tick 10: 12+2-3 = 11.
        self.assertEqual(wall.hp, 250 - 11)
        for _ in range(400):
            sim.tick()
            if 99 not in sim.buildings:
                break
        self.assertNotIn(99, sim.buildings)
        # Caída la muralla, el orco cruza hacia el centro de mando.
        for _ in range(200):
            sim.tick()
            if enemy.cell_idx % 20 >= 8:
                break
        self.assertGreaterEqual(enemy.cell_idx % 20, 8)

    def test_enemy_kills_worker_and_unit_death_event(self):
        sim = make_sim()
        sim.spawn_enemy("orco", idx(sim, 10, 9))
        worker = sim.workers[1]
        teleport(sim, 1, idx(sim, 10, 9))
        for _ in range(200):
            sim.tick()
            if not worker.alive:
                break
        self.assertFalse(worker.alive)
        self.assertIn(("worker_died", 1), sim.events)


class TestEnemyAI(unittest.TestCase):
    def test_goblin_flees_at_low_hp_and_escapes(self):
        sim = make_sim()
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("trasgo", idx(sim, 9, 5))
        enemy = sim.enemies[1]
        enemy.hp = 8  # <= 25% de 35
        sim.tick()
        self.assertEqual(enemy.ai_state, "flee")
        for _ in range(100):
            sim.tick()
            if enemy.escaped:
                break
        self.assertTrue(enemy.escaped)
        self.assertFalse(enemy.alive)

    def test_skeleton_keeps_min_range(self):
        sim = make_sim()
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_unit("guerrero", idx(sim, 5, 5))
        sim.spawn_enemy("esqueleto", idx(sim, 6, 5))
        sim.order_units_hold([1])
        start_x = sim.enemies[1].pos_milli_x
        sim.run_ticks(10)
        self.assertGreater(sim.enemies[1].pos_milli_x, start_x)

    def test_wave_enemy_marches_to_command(self):
        sim = make_sim()
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 0, 0))
        sim.spawn_enemy("orco", idx(sim, 18, 10), objective="wave")
        enemy = sim.enemies[1]
        start = enemy.cell_idx
        sim.run_ticks(30)
        self.assertLess(enemy.cell_idx % 20, start % 20)
        self.assertEqual(enemy.target_kind, "building")

    def test_camp_guards_patrol_and_leash(self):
        sim = make_sim()
        sim.next_camp_tick = 1
        sim.tick()
        self.assertEqual(len(sim.camps), 1)
        camp = list(sim.camps.values())[0]
        self.assertEqual(len(camp.guard_ids),
                         len(camp_composition(1)))
        for guard_id in camp.guard_ids:
            guard = sim.enemies[guard_id]
            self.assertEqual(guard.objective, "camp")
        sim.run_ticks(100)
        for guard_id in camp.guard_ids:
            guard = sim.enemies[guard_id]
            if guard.alive:
                dist = max(abs(guard.cell_idx % 20 - camp.cell_idx % 20),
                           abs(guard.cell_idx // 20
                               - camp.cell_idx // 20))
                self.assertLessEqual(dist, 9)

    def test_camp_cleared_reward(self):
        sim = rich(make_sim())
        sim.bank.amounts[int(GOLD)] = 0
        sim.next_camp_tick = 1
        sim.tick()
        camp = list(sim.camps.values())[0]
        for guard_id in camp.guard_ids:
            sim._damage_enemy(sim.enemies[guard_id], 10000,
                              "physical", "test")
        sim.tick()
        self.assertTrue(camp.cleared)
        self.assertGreaterEqual(sim.bank.amount(GOLD), 30)
        self.assertIn(("camp_cleared", camp.camp_id), sim.events)


class TestWaves(unittest.TestCase):
    def test_wave_composition_scaling(self):
        wave1 = wave_composition(1)
        self.assertEqual(wave1, ["trasgo"] * 5)
        wave3 = wave_composition(3)
        self.assertEqual(wave3.count("trasgo"), 9)
        self.assertEqual(wave3.count("orco"), 2)
        self.assertEqual(wave3.count("bestia"), 1)
        wave5 = wave_composition(BOSS_WAVE)
        self.assertEqual(wave5.count("vorath"), 1)
        self.assertEqual(wave5.count("troll"), 1)
        hard = wave_composition(3, 130)
        self.assertEqual(hard.count("trasgo"), 12)  # ceil(9*1.3)
        easy = wave_composition(3, 80)
        self.assertEqual(easy.count("trasgo"), 8)  # ceil(9*0.8)

    def test_wave_warning_then_spawn_far_from_camp(self):
        sim = make_sim()
        sim.next_wave_tick = 700
        sim.run_ticks(100)
        warnings = [e for e in sim.events if e[0] == "wave_warning"]
        self.assertEqual(warnings, [("wave_warning", 1, 600)])
        sim.run_ticks(600)
        self.assertEqual(sim.active_wave_index, 1)
        self.assertEqual(len(sim.alive_enemies), 5)
        for enemy in sim.alive_enemies:
            dist = max(abs(enemy.cell_idx % 20 - 10),
                       abs(enemy.cell_idx // 20 - 10))
            self.assertGreaterEqual(dist, 10)

    def test_wave_cleared_reward_and_next_warning(self):
        sim = rich(make_sim())
        sim.bank.amounts[int(GOLD)] = 0
        sim.next_wave_tick = 10
        sim.run_ticks(10)
        self.assertEqual(sim.active_wave_index, 1)
        for enemy in list(sim.alive_enemies):
            sim._damage_enemy(enemy, 10000, "physical", "test")
        sim.tick()
        self.assertEqual(sim.active_wave_index, 0)
        self.assertEqual(sim.next_wave_index, 2)
        # Botín trasgos 5*4=20 + bonus oleada 10+5=15 + objetivo
        # Fase 5 primera_oleada +30 de oro.
        self.assertEqual(sim.bank.amount(GOLD), 65)
        self.assertIn(("wave_cleared", 1), sim.events)
        self.assertGreater(sim.next_wave_tick, sim.tick_count + 600)

    def test_wave_delayed_without_discovered_far_cells(self):
        hidden = [i for i in range(400)
                  if max(abs(i % 20 - 10), abs(i // 20 - 10)) >= 3]
        sim = make_sim(hidden=hidden)
        sim.next_wave_tick = 10
        sim.run_ticks(10)
        self.assertEqual(sim.active_wave_index, 0)
        self.assertIn(("wave_delayed", 1), sim.events)
        self.assertEqual(sim.next_wave_tick, 110)

    def test_spawn_candidates_require_path_to_center(self):
        # Fase 9: una bolsa revelada rodeada de banderas no es
        # candidata de aparición (soft-lock de oleada medido).
        sim = make_sim()
        pocket = idx(sim, 18, 18)
        for x, y in ((17, 18), (19, 18), (18, 17), (18, 19)):
            sim.grid.states[idx(sim, x, y)] = TileState.FLAGGED
        candidates = sim._spawn_candidates(3)
        self.assertNotIn(pocket, candidates)
        self.assertIn(idx(sim, 18, 2), candidates)


class TestBoss(unittest.TestCase):
    def make_boss(self):
        sim = rich(make_sim())
        for w in (1, 2, 3):
            teleport(sim, w, idx(sim, 19, 19))
        sim.spawn_enemy("vorath", idx(sim, 5, 5))
        return sim, sim.enemies[1]

    def test_boss_phase2_calls_goblins(self):
        sim, boss = self.make_boss()
        sim.spawn_unit("guerrero", idx(sim, 6, 5))
        boss.hp = 500  # 55%: fase 2 al recibir daño
        sim.tick()
        self.assertEqual(boss.boss_phase, 2)
        goblins = [e for e in sim.alive_enemies
                   if e.type_id == "trasgo"]
        self.assertEqual(len(goblins), 4)
        self.assertIn(("boss_phase_changed", "vorath", 2), sim.events)

    def test_boss_phase3_fury_and_telegraphed_slam(self):
        sim, boss = self.make_boss()
        sim.spawn_unit("guerrero", idx(sim, 6, 5))
        unit = sim.units[1]
        unit.hp = 5000
        unit.hp_max = 5000
        boss.hp = 200  # 22%: furia
        telegraph_tick = None
        slam_tick = None
        hp_before_slam = None
        for _ in range(200):
            hp_before_slam = unit.hp
            sim.tick()
            if telegraph_tick is None and any(
                    e[0] == "boss_slam_telegraphed" for e in sim.events):
                telegraph_tick = sim.tick_count
            if any(e[0] == "boss_slam" for e in sim.events):
                slam_tick = sim.tick_count
                break
        self.assertEqual(boss.boss_phase, 3)
        self.assertEqual(telegraph_tick, 120)
        self.assertEqual(slam_tick, 140)
        # Golpe de área: 35-4 armadura = 31 (más posibles trasgos).
        self.assertGreaterEqual(hp_before_slam - unit.hp, 31)

    def test_boss_death_reward(self):
        sim, boss = self.make_boss()
        sim.bank.amounts[int(GOLD)] = 0
        sim.bank.amounts[int(CRYSTAL)] = 0
        sim._damage_enemy(boss, 10000, "physical", "test")
        self.assertTrue(sim.boss_defeated)
        # Botín 120 + objetivos Fase 5: vorath_derrotado +80 y
        # primera_reliquia +40 (Vorath concede una reliquia).
        self.assertEqual(sim.bank.amount(GOLD), 240)
        self.assertEqual(sim.bank.amount(CRYSTAL), 10)
        self.assertIn(("boss_defeated", "vorath"), sim.events)


class TestAmbush(unittest.TestCase):
    def test_danger_without_army_is_defeat(self):
        sim = make_sim(dangers=[5 * 20 + 10])
        ok, _reason, outcome = sim.reveal_cell(idx(sim, 10, 5))
        self.assertTrue(ok)
        self.assertEqual(outcome, "lost")
        self.assertEqual(sim.game.status, GameStatus.LOST)

    def test_danger_with_army_near_is_ambush_not_defeat(self):
        sim = make_sim(dangers=[5 * 20 + 10])
        self.assertEqual(sim.grid.numbers[idx(sim, 10, 6)], 1)
        sim.spawn_unit("guerrero", idx(sim, 10, 7))
        ok, _reason, outcome = sim.reveal_cell(idx(sim, 10, 5))
        self.assertTrue(ok)
        self.assertEqual(outcome, "ambush")
        self.assertEqual(sim.game.status, GameStatus.PLAYING)
        # Daño de emboscada: 15-4 armadura = 11.
        self.assertEqual(sim.units[1].hp, 90 - 11)
        types = sorted(e.type_id for e in sim.alive_enemies)
        self.assertEqual(types, ["orco", "trasgo", "trasgo"])
        # El peligro salió del tablero y los números son exactos.
        self.assertEqual(sim.game.danger_count, 0)
        self.assertEqual(sim.grid.numbers[idx(sim, 10, 6)], 0)
        self.assertEqual(sim.grid.states[idx(sim, 10, 5)],
                         TileState.REVEALED)
        for cell in range(400):
            expected = sum(1 for n in sim.grid.neighbor_indices(cell)
                           if sim.grid.is_danger(n))
            self.assertEqual(sim.grid.numbers[cell], expected)

    def test_ambush_radius_and_explorer_radius(self):
        # Guerrero a Chebyshev 4: no protege.
        sim = make_sim(dangers=[5 * 20 + 10])
        sim.spawn_unit("guerrero", idx(sim, 10, 9))
        _ok, _r, outcome = sim.reveal_cell(idx(sim, 10, 5))
        self.assertEqual(outcome, "lost")
        # Explorador a Chebyshev 5: sí protege.
        sim2 = make_sim(dangers=[5 * 20 + 10])
        sim2.spawn_unit("explorador", idx(sim2, 15, 5))
        _ok, _r, outcome2 = sim2.reveal_cell(idx(sim2, 10, 5))
        self.assertEqual(outcome2, "ambush")

    def test_safe_reveal_through_sim(self):
        sim = make_sim(hidden=[3 * 20 + 3])
        ok, _r, outcome = sim.reveal_cell(idx(sim, 3, 3))
        self.assertTrue(ok)
        self.assertEqual(outcome, "revealed")
        self.assertEqual(sim.reveal_cell(idx(sim, 3, 3)),
                         (False, "already_revealed", "none"))


class TestDeterminism(unittest.TestCase):
    def scripted_battle(self):
        sim = rich(make_sim())
        sim.spawn_unit("guerrero", idx(sim, 4, 5))
        sim.spawn_unit("arquero", idx(sim, 4, 6))
        sim.spawn_unit("mago", idx(sim, 4, 7))
        sim.spawn_unit("caballeria", idx(sim, 4, 8))
        sim.spawn_enemy("orco", idx(sim, 12, 5), objective="wave")
        sim.spawn_enemy("trasgo", idx(sim, 12, 6), objective="wave")
        sim.spawn_enemy("esqueleto", idx(sim, 13, 7), objective="wave")
        sim.spawn_enemy("arana", idx(sim, 12, 8), objective="wave")
        sim.order_units_attack_move([1, 2, 3, 4], idx(sim, 11, 6))
        sim.run_ticks(400)
        return sim

    def test_scripted_battle_reproducible_exact(self):
        first = self.scripted_battle()
        second = self.scripted_battle()
        self.assertEqual(first.snapshot(), second.snapshot())
        self.assertEqual(
            [(e[0],) for e in first.events],
            [(e[0],) for e in second.events])


if __name__ == "__main__":
    unittest.main()
