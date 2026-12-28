"""Pruebas de Fase 8: campaña, tutorial, dragón y guardado.

Cada objetivo es una métrica real de la sim; los modificadores se
comprueban aplicados (mazmorras, fauna, oleadas, recursos,
desbloqueos), el tutorial solo avanza con la acción correcta, el
dragón por fases con telegrafiado y debilidades exactas, y la
prueba reina de guardado también dentro de campaña.
"""
import json
import os
import tempfile
import unittest
from collections import Counter

from campaign_reference import (
    LEVELS, LEVEL_ORDER, TUTORIAL_EVENTS, CampaignState,
    difficulty_score, dragon_attacker_bonus, dragon_damage_taken,
    dragon_phase, evaluate_objectives, level_won,
)
from combat_reference import (
    DRAGON_BREATH_TELEGRAPH_TICKS, DRAGON_CALL_PHASE2,
    DRAGON_CALL_PHASE3, DRAGON_FLIGHT_TICKS,
)
from minesweeper_reference import MinesweeperGame
from save_reference import (
    SAVE_VERSION, SaveSlots, document_to_text, parse_document,
    payload_checksum, sim_from_text, sim_to_document,
)
from settlement_reference import SettlementSim
from world_reference import (
    Biome, DiscoveryRegistry, ResourceType, generate_match,
    generate_world,
)


def campaign_config(level_id, state=None):
    level = LEVELS[level_id]
    state = state or CampaignState()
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


def build_level_sim(level_id, state=None):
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


class TestCatalog(unittest.TestCase):
    def test_six_levels_in_order_with_growing_difficulty(self):
        self.assertEqual(len(LEVEL_ORDER), 6)
        scores = [difficulty_score(level_id)
                  for level_id in LEVEL_ORDER]
        self.assertEqual(scores, sorted(scores))
        self.assertLess(scores[0], scores[-1])

    def test_unlocks_grow_and_final_has_everything(self):
        buildings = [len(LEVELS[x]["allowed_buildings"])
                     for x in LEVEL_ORDER]
        units = [len(LEVELS[x]["allowed_units"]) for x in LEVEL_ORDER]
        self.assertEqual(buildings, sorted(buildings))
        self.assertEqual(units, sorted(units))
        self.assertEqual(buildings[-1], 11)
        self.assertEqual(units[-1], 6)

    def test_every_level_generates_solvable_match(self):
        for level_id in LEVEL_ORDER:
            with self.subTest(level=level_id):
                sim = build_level_sim(level_id)
                self.assertEqual(
                    len(sim.dungeons),
                    LEVELS[level_id]["dungeon_count"])

    def test_biome_bias_is_measurable(self):
        cases = [
            ({"moisture": 140, "temperature": -20}, Biome.FOREST),
            ({"moisture": 180, "elevation": -20}, Biome.SWAMP),
            ({"elevation": 70}, Biome.MOUNTAIN),
            ({"temperature": -180}, Biome.SNOW),
            ({"temperature": 120, "moisture": -120}, Biome.DESERT),
        ]
        for bias, biome in cases:
            with self.subTest(biome=biome):
                plain = Counter()
                biased = Counter()
                for seed in range(8101, 8109):
                    plain.update(generate_world(40, 30, seed).biomes)
                    biased.update(
                        generate_world(40, 30, seed, bias).biomes)
                self.assertGreater(biased[biome], plain[biome])


class TestProgress(unittest.TestCase):
    def test_unlock_order_and_completion(self):
        state = CampaignState()
        self.assertTrue(state.is_unlocked(0))
        self.assertFalse(state.is_unlocked(1))
        state.complete_level(
            "vigilia_nace", ["ojo_del_explorador"],
            ["cosecha_negra", "paso_de_niebla", "filo_consagrado",
             "juicio_del_velo"], {1: 40, 4: 20})
        self.assertTrue(state.is_unlocked(1))
        self.assertFalse(state.is_unlocked(2))
        self.assertTrue(state.is_completed("vigilia_nace"))
        # Viajan reliquias y hasta 3 cartas; recompensa pendiente.
        self.assertEqual(state.carried_relics, ["ojo_del_explorador"])
        self.assertEqual(len(state.carried_cards), 3)
        self.assertEqual(state.pending_bonus, {1: 40, 4: 20})
        self.assertFalse(state.campaign_completed)

    def test_final_level_completes_campaign(self):
        state = CampaignState()
        for level_id in LEVEL_ORDER:
            state.complete_level(level_id, [], [], {})
        self.assertTrue(state.campaign_completed)
        self.assertEqual(state.unlocked_level_index, 5)

    def test_objectives_evaluation(self):
        # Objetivos de la región I tras el balance de Fase 9
        # (antes 35 %/2 edificios: ya cumplidos al nacer).
        self.assertFalse(level_won("vigilia_nace",
                                   {"reveal_percent": 75,
                                    "buildings_built": 3}))
        self.assertTrue(level_won("vigilia_nace",
                                  {"reveal_percent": 75,
                                   "buildings_built": 4}))
        rows = evaluate_objectives("corona_ceniza",
                                   {"dragon_defeated": 0})
        self.assertEqual(rows, [("dragon_defeated", 1, 0, False)])


class TestTutorial(unittest.TestCase):
    def test_advances_only_with_real_action_in_order(self):
        state = CampaignState()
        self.assertFalse(state.note_tutorial_event("flag_placed"))
        self.assertEqual(state.tutorial_step, 0)
        for event in TUTORIAL_EVENTS:
            self.assertTrue(state.note_tutorial_event(event))
        self.assertFalse(state.tutorial_active())
        self.assertFalse(state.note_tutorial_event("tile_revealed"))

    def test_skip_and_hints_once(self):
        state = CampaignState()
        state.skip_tutorial()
        self.assertFalse(state.note_tutorial_event("tile_revealed"))
        self.assertTrue(state.note_hint("first_ambush"))
        self.assertFalse(state.note_hint("first_ambush"))

    def test_out_of_order_actions_credited_in_cascade(self):
        # El jugador caza, juega carta y limpia oleada antes de que
        # toque: al llegar a esos pasos se acreditan sin repetir.
        sim = build_level_sim("vigilia_nace")
        sim.creatures_hunted_count = 1
        sim.cards_played_count = 1
        sim.waves_cleared_count = 1
        sim.units_recruited_count = 1
        for event in ("tile_revealed", "flag_placed",
                      "gather_ordered", "house_built",
                      "barracks_built"):
            sim._note_tutorial(event)
        # unit_recruited..card_played en cascada; se detiene en
        # dungeon_entered, aún no hecho.
        self.assertEqual(
            TUTORIAL_EVENTS[sim.campaign.tutorial_step],
            "dungeon_entered")
        sim.dungeons_entered_count = 1
        sim._note_tutorial("dungeon_entered")
        self.assertFalse(sim.campaign.tutorial_active())


class TestSimIntegration(unittest.TestCase):
    def test_modifiers_applied_for_real(self):
        state = CampaignState()
        state.carried_relics = ["ojo_del_explorador"]
        state.carried_cards = ["cosecha_negra"]
        state.pending_bonus = {4: 25}
        sim = build_level_sim("bosque_ceniza", state)
        level = LEVELS["bosque_ceniza"]
        self.assertEqual(sim.next_wave_tick, level["first_wave_tick"])
        self.assertEqual(sim.wave_interval_ticks,
                         level["wave_interval_ticks"])
        self.assertEqual(sim.next_camp_tick, level["camp_first_tick"])
        self.assertEqual(len(sim.dungeons), level["dungeon_count"])
        self.assertEqual(sim.fauna_cap_bonus, level["fauna_cap_bonus"])
        # Madera inicial 60 + bonus 30; oro 20 + 20 + pendiente 25.
        self.assertEqual(sim.bank.amount(ResourceType.WOOD), 90)
        self.assertEqual(sim.bank.amount(ResourceType.GOLD), 65)
        self.assertIn("ojo_del_explorador", sim.relics_owned)
        self.assertIn("cosecha_negra", sim.hand)
        self.assertLessEqual(len(sim.hand), 5)

    def test_locked_building_and_unit_rejected(self):
        sim = build_level_sim("vigilia_nace")
        center = sim.command_center.cell
        # Torre defensiva no existe en la región I.
        self.assertEqual(
            sim.placement_reason("defensive_tower", center),
            "locked_by_campaign")
        self.assertFalse(sim.building_locked_by_campaign("house"))
        self.assertTrue(sim.unit_locked_by_campaign("mago"))
        self.assertFalse(sim.unit_locked_by_campaign("arquero"))

    def test_free_mode_has_no_locks_or_objectives(self):
        match = generate_match(24, 18, 8101, 0.10)
        game = MinesweeperGame.from_prebuilt(
            match.grid, match.danger_count, match.world.seed)
        registry = DiscoveryRegistry(match.world)
        registry.register_revealed(game.reveal(match.world.start_cell))
        sim = SettlementSim(match.world, match.grid, game, registry)
        self.assertFalse(sim.is_campaign())
        self.assertFalse(sim.building_locked_by_campaign("smithy"))
        self.assertEqual(sim.campaign_status()["active"], False)

    def test_level_victory_unlocks_next_and_carries(self):
        state = CampaignState()
        sim = build_level_sim("vigilia_nace", state)
        # Objetivos tras balance Fase 9: revelar 75 % y 4 edificios.
        sim.buildings_completed_count = 4
        sim.game.revealed_safe = sim.game.total_safe * 3 // 4 + 1
        sim._campaign_check()
        self.assertEqual(sim.campaign_outcome, "victory")
        self.assertTrue(state.is_unlocked(1))
        self.assertEqual(state.pending_bonus,
                         LEVELS["vigilia_nace"]["reward"])
        self.assertIn(("campaign_level_completed", "vigilia_nace"),
                      sim.events)

    def test_level_defeat_keeps_previous_unlocks(self):
        state = CampaignState()
        state.unlocked_level_index = 2
        sim = build_level_sim("pantano_velo", state)
        sim.settlement_defeated = True
        sim._campaign_check()
        self.assertEqual(sim.campaign_outcome, "defeat")
        self.assertEqual(state.unlocked_level_index, 2)


class TestDragon(unittest.TestCase):
    def test_phase_thresholds(self):
        self.assertEqual(dragon_phase(2400, 2400), 1)
        self.assertEqual(dragon_phase(1440, 2400), 2)
        self.assertEqual(dragon_phase(720, 2400), 3)

    def test_weaknesses_exact(self):
        # En vuelo el cuerpo a cuerpo no llega.
        self.assertEqual(
            dragon_damage_taken(30, 7, "physical", "guerrero", True),
            0)
        # Arquero en vuelo: armadura 7+3 contra físico.
        self.assertEqual(
            dragon_damage_taken(30, 7, "physical", "arquero", True),
            20)
        # Mago en vuelo: magia ignora el bonus (armadura/2 = 3).
        self.assertEqual(
            dragon_damage_taken(30, 7, "magic", "mago", True), 27)
        # En tierra armadura 7-3 = 4.
        self.assertEqual(
            dragon_damage_taken(30, 7, "physical", "lancero", False),
            26)
        self.assertEqual(dragon_attacker_bonus("lancero", False), 18)
        self.assertEqual(dragon_attacker_bonus("lancero", True), 0)
        self.assertEqual(dragon_attacker_bonus("arquero", True), 8)
        self.assertEqual(dragon_attacker_bonus("mago", True), 6)
        self.assertEqual(dragon_attacker_bonus("guerrero", False), 0)

    def _final_sim(self):
        state = CampaignState()
        state.unlocked_level_index = 5
        return build_level_sim("corona_ceniza", state), state

    def test_spawn_schedule_and_flight_cycle(self):
        sim, _state = self._final_sim()
        sim.dragon_tick = 5
        sim.run_ticks(5)
        self.assertTrue(sim.dragon_spawned)
        dragon = [e for e in sim.enemies.values()
                  if e.type_id == "dragon_ceniza"][0]
        self.assertTrue(dragon.dragon_flying)
        self.assertIn(("dragon_arrived", dragon.anchor_cell),
                      sim.events)
        # Tras el ciclo de vuelo aterriza.
        for _ in range(DRAGON_FLIGHT_TICKS + 30):
            sim.tick()
            if not dragon.dragon_flying:
                break
        self.assertFalse(dragon.dragon_flying)

    def test_breath_telegraph_then_impact(self):
        sim, _state = self._final_sim()
        center = sim.command_center
        spawn_cell = next(
            idx for idx in range(sim.world.width * sim.world.height)
            if sim._transitable(idx, "hostile")
            and abs(idx % sim.world.width
                    - center.cell % sim.world.width) <= 3
            and abs(idx // sim.world.width
                    - center.cell // sim.world.width) <= 3
            and idx != center.cell)
        ok, _reason = sim.spawn_enemy("dragon_ceniza", spawn_cell)
        self.assertTrue(ok)
        dragon = [e for e in sim.enemies.values()
                  if e.type_id == "dragon_ceniza"][0]
        dragon.dragon_flying = False
        dragon.breath_counter = 10 ** 6
        hp_before = center.hp
        sim._update_enemy(dragon)
        self.assertEqual(dragon.breath_telegraph_ticks,
                         DRAGON_BREATH_TELEGRAPH_TICKS)
        self.assertTrue(any(
            event[0] == "dragon_breath_telegraphed"
            for event in sim.events))
        for _ in range(DRAGON_BREATH_TELEGRAPH_TICKS):
            sim._update_enemy(dragon)
        self.assertTrue(any(event[0] == "dragon_breath"
                            for event in sim.events))
        # El centro estaba en el radio: recibió daño de edificio.
        self.assertLess(sim.command_center.hp, hp_before)

    def test_calls_by_phase_and_kill_completes_campaign(self):
        sim, state = self._final_sim()
        center = sim.command_center
        spawn_cell = next(
            idx for idx in range(sim.world.width * sim.world.height)
            if sim._transitable(idx, "hostile")
            and abs(idx % sim.world.width
                    - center.cell % sim.world.width) <= 4
            and abs(idx // sim.world.width
                    - center.cell // sim.world.width) <= 4
            and idx != center.cell)
        sim.spawn_enemy("dragon_ceniza", spawn_cell)
        dragon = [e for e in sim.enemies.values()
                  if e.type_id == "dragon_ceniza"][0]
        before = len(sim.enemies)
        sim._damage_enemy(dragon, 1000, "magic", "mago")
        self.assertEqual(dragon.boss_phase, 2)
        self.assertEqual(len(sim.enemies) - before,
                         len(DRAGON_CALL_PHASE2))
        before = len(sim.enemies)
        sim._damage_enemy(dragon, 800, "magic", "mago")
        self.assertEqual(dragon.boss_phase, 3)
        self.assertEqual(len(sim.enemies) - before,
                         len(DRAGON_CALL_PHASE3))
        gold_before = sim.bank.amount(ResourceType.GOLD)
        sim._damage_enemy(dragon, 5000, "magic", "mago")
        self.assertTrue(sim.dragon_defeated)
        self.assertFalse(dragon.alive)
        self.assertGreater(sim.bank.amount(ResourceType.GOLD),
                           gold_before)
        self.assertEqual(sim.campaign_outcome, "victory")
        self.assertTrue(state.campaign_completed)


class TestCampaignSave(unittest.TestCase):
    def test_profile_roundtrip_and_backup(self):
        with tempfile.TemporaryDirectory() as directory:
            slots = SaveSlots(directory)
            state = CampaignState()
            state.complete_level("vigilia_nace", ["manto_de_niebla"],
                                 ["paso_de_niebla"], {1: 40})
            state.tutorial_step = 4
            slots.save_campaign_profile(state, saved_at_unix=123)
            loaded = slots.load_campaign_profile()
            self.assertEqual(loaded.unlocked_level_index, 1)
            self.assertEqual(loaded.carried_relics, ["manto_de_niebla"])
            self.assertEqual(loaded.tutorial_step, 4)
            # Corromper el principal: recupera la copia .bak.
            slots.save_campaign_profile(state, saved_at_unix=124)
            with open(os.path.join(directory, "campaign.json"),
                      "w", encoding="utf-8") as handle:
                handle.write("{roto")
            recovered = slots.load_campaign_profile()
            self.assertIsNotNone(recovered)
            self.assertEqual(recovered.unlocked_level_index, 1)

    def test_king_save_load_continue_in_campaign(self):
        state_a = CampaignState()
        reference = build_level_sim("bosque_ceniza", state_a)
        reference.run_ticks(500)
        expected = reference.snapshot()

        state_b = CampaignState()
        interrupted = build_level_sim("bosque_ceniza", state_b)
        interrupted.run_ticks(250)
        interrupted.campaign.tutorial_step = 3
        document = sim_to_document(
            interrupted, difficulty_index=0,
            seed_value=LEVELS["bosque_ceniza"]["seed"],
            saved_at_unix=1700000000, stats={})
        self.assertEqual(document["save_version"], SAVE_VERSION)
        self.assertEqual(
            document["metadata"]["campaign_level_id"],
            "bosque_ceniza")
        loaded, _presentation = sim_from_text(
            document_to_text(document))
        self.assertEqual(loaded.snapshot(), interrupted.snapshot())
        self.assertEqual(loaded.campaign.tutorial_step, 3)
        # La referencia también avanza el tutorial igual para comparar
        # el resto del estado tras continuar.
        reference.campaign.tutorial_step = 3
        loaded.run_ticks(250)
        self.assertEqual(loaded.snapshot(), reference.snapshot())
        self.assertEqual(expected[0], 500)

    def test_v2_migration_defaults_to_free_mode(self):
        sim = build_level_sim("vigilia_nace")
        document = sim_to_document(sim, 0, 8101, 0, {})
        # Rebajar a v2: quitar campos de campaña/dragón y re-firmar.
        payload = document["payload"]
        props = payload["sim"]["props"]
        for name in list(props):
            if name.startswith("campaign") or name.startswith(
                    "dragon") or name in (
                    "allowed_buildings", "allowed_units",
                    "dungeon_count_override", "fauna_cap_bonus",
                    "wave_interval_ticks", "camp_interval_ticks",
                    "buildings_completed_count",
                    "units_recruited_count", "cards_played_count",
                    "creatures_hunted_count"):
                del props[name]
        document["save_version"] = 2
        document["checksum"] = payload_checksum(payload)
        migrated = parse_document(json.dumps(document))
        self.assertEqual(migrated["save_version"], 3)
        loaded, _presentation = sim_from_text(json.dumps(document))
        self.assertIsNone(loaded.campaign)
        self.assertEqual(loaded.campaign_level_id, "")
        self.assertFalse(loaded.dragon_spawned)


if __name__ == "__main__":
    unittest.main()
