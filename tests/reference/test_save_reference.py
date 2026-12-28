"""Pruebas del espejo Python de Fase 7 (save_reference).

Prueba reina: simular N ticks con órdenes, guardar, cargar y
simular M ticks más produce el mismo estado exacto (snapshot) que
simular N+M sin guardar, en los tres tamaños y también con una
expedición activa dentro de una mazmorra.
"""
import json
import os
import tempfile
import unittest

from minesweeper_reference import MinesweeperGame, TileState
from world_reference import (
    DiscoveryRegistry, ResourceType, generate_match,
)
from settlement_reference import SettlementSim
from save_reference import (
    AUTOSAVE_PERIOD_TICKS, AUTOSAVE_SLOT, SAVE_VERSION, SaveError,
    SaveSlots, autosave_due, document_to_text, parse_document,
    payload_checksum, sim_from_text, sim_to_document,
)

SIZES = [(24, 18, 0.12), (40, 30, 0.14), (64, 48, 0.15)]


def build_sim(width, height, density, seed):
    match = generate_match(width, height, seed, density)
    assert match is not None
    game = MinesweeperGame.from_prebuilt(
        match.grid, match.danger_count, match.world.seed)
    registry = DiscoveryRegistry(match.world)
    registry.register_revealed(game.reveal(match.world.start_cell))
    return SettlementSim(match.world, match.grid, game, registry)


def scripted_orders(sim):
    """Órdenes reales sobre la partida generada (deterministas)."""
    world, registry, grid = sim.world, sim.registry, sim.grid
    deposits = [i for i in range(world.width * world.height)
                if world.resources[i] != ResourceType.NONE
                and world.resource_amounts[i] > 0
                and registry.is_discovered(i)
                and grid.states[i] == TileState.REVEALED]
    if deposits:
        sim.order_gather(deposits[0])
    houses = [i for i in range(world.width * world.height)
              if sim.placement_reason("house", i) == ""]
    if houses:
        sim.place_building("house", houses[0])
    sim.order_train_worker()


class TestRoundTripExact(unittest.TestCase):
    def test_save_load_continue_equals_uninterrupted_all_sizes(self):
        for width, height, density in SIZES:
            with self.subTest(size=(width, height)):
                reference = build_sim(width, height, density, 20261223)
                scripted_orders(reference)
                reference.run_ticks(700)
                expected = reference.snapshot()

                interrupted = build_sim(width, height, density,
                                        20261223)
                scripted_orders(interrupted)
                interrupted.run_ticks(400)
                document = sim_to_document(
                    interrupted, difficulty_index=1,
                    seed_value=20261223, saved_at_unix=1700000000,
                    stats={"enemies_killed": 3})
                loaded, presentation = sim_from_text(
                    document_to_text(document))
                self.assertEqual(presentation["difficulty_index"], 1)
                self.assertEqual(presentation["stats"],
                                 {"enemies_killed": 3})
                self.assertEqual(loaded.snapshot(),
                                 interrupted.snapshot())
                loaded.run_ticks(300)
                self.assertEqual(loaded.snapshot(), expected)
                # Identidad compartida preservada tras cargar.
                self.assertIs(loaded.grid, loaded.game.grid)
                self.assertIs(loaded.world, loaded.registry.world)

    def test_save_inside_dungeon_round_trip(self):
        sim = build_sim(24, 18, 0.12, 777)
        for resource in range(7):
            sim.bank.amounts[resource] = 500
        sim.bank.set_capacity(2000)
        # Cuartel construido a mano + unidades junto a una entrada.
        dungeon = sim.dungeons[sorted(sim.dungeons)[0]]
        cells = [i for i in range(24 * 18)
                 if sim.grid.states[i] == TileState.REVEALED
                 and not sim.world.blocked[i]
                 and i != dungeon.cell]
        # Descubre la entrada y su entorno para poder entrar
        # (preparación de la prueba; la expedición usa la lógica real).
        dx, dy = dungeon.cell % 24, dungeon.cell // 24
        revealed = []
        for cy in range(max(0, dy - 3), min(18, dy + 4)):
            for cx in range(max(0, dx - 3), min(24, dx + 4)):
                cell = cy * 24 + cx
                if sim.grid.states[cell] == TileState.HIDDEN \
                        and not sim.grid.is_danger(cell) \
                        and not sim.world.blocked[cell]:
                    sim.grid.states[cell] = TileState.REVEALED
                    revealed.append(cell)
        sim.registry.register_revealed(revealed + [dungeon.cell])
        cells = [i for i in range(24 * 18)
                 if sim.grid.states[i] == TileState.REVEALED
                 and not sim.world.blocked[i]
                 and i != dungeon.cell]
        near = [c for c in cells
                if max(abs(c % 24 - dungeon.cell % 24),
                       abs(c // 24 - dungeon.cell // 24)) <= 2]
        self.assertTrue(near)
        unit_ids = []
        for i, type_id in enumerate(
                ("guerrero", "arquero", "explorador")):
            ok, reason = sim.spawn_unit(type_id, near[i % len(near)])
            self.assertTrue(ok, reason)
            unit_ids.append(max(sim.units))
        ok, reason = sim.order_enter_dungeon(dungeon.dungeon_id,
                                             unit_ids)
        self.assertTrue(ok, reason)
        sim.run_ticks(120)
        self.assertIsNotNone(sim.active_expedition)
        expected_sim = sim
        document = sim_to_document(sim, seed_value=777)
        loaded, _ = sim_from_text(document_to_text(document))
        self.assertEqual(loaded.snapshot(), expected_sim.snapshot())
        self.assertIsNotNone(loaded.active_expedition)
        loaded.run_ticks(200)
        expected_sim.run_ticks(200)
        self.assertEqual(loaded.snapshot(), expected_sim.snapshot())

    def test_metadata_contents(self):
        sim = build_sim(24, 18, 0.12, 42)
        sim.run_ticks(50)
        document = sim_to_document(sim, difficulty_index=0,
                                   seed_value=42,
                                   saved_at_unix=1700000000)
        meta = document["metadata"]
        self.assertEqual(document["save_version"], SAVE_VERSION)
        self.assertEqual(meta["seed_value"], 42)
        self.assertEqual(meta["tick"], 50)
        self.assertEqual(meta["play_seconds"], 5)
        self.assertEqual((meta["width"], meta["height"]), (24, 18))
        self.assertFalse(meta["in_dungeon"])


class TestCorruptionAndMigration(unittest.TestCase):
    def setUp(self):
        self.sim = build_sim(24, 18, 0.12, 99)
        self.sim.run_ticks(30)
        self.document = sim_to_document(self.sim, seed_value=99)
        self.text = document_to_text(self.document)

    def test_corrupt_json_rejected(self):
        with self.assertRaises(SaveError) as ctx:
            sim_from_text("{esto no es json")
        self.assertEqual(ctx.exception.reason, "corrupt_json")

    def test_checksum_mismatch_rejected(self):
        document = json.loads(self.text)
        document["payload"]["presentation"]["seed_value"] = 12345
        with self.assertRaises(SaveError) as ctx:
            sim_from_text(json.dumps(document))
        self.assertEqual(ctx.exception.reason, "checksum_mismatch")

    def test_future_version_rejected(self):
        document = json.loads(self.text)
        document["save_version"] = SAVE_VERSION + 1
        with self.assertRaises(SaveError) as ctx:
            sim_from_text(json.dumps(document))
        self.assertEqual(ctx.exception.reason, "version_future")

    def test_unknown_class_rejected(self):
        document = json.loads(self.text)
        document["payload"]["sim"]["$obj"] = "ClaseInventada"
        document["checksum"] = payload_checksum(document["payload"])
        with self.assertRaises(SaveError) as ctx:
            sim_from_text(json.dumps(document))
        self.assertEqual(ctx.exception.reason, "unknown_class")

    def test_v1_migration_loads_and_continues(self):
        document = json.loads(self.text)
        # Simula el formato v1: sin metadata/checksum y sin los
        # campos posteriores de la sim.
        document["save_version"] = 1
        document.pop("metadata")
        document.pop("checksum")
        props = document["payload"]["sim"]["props"]
        for name in ("active_modifiers", "draft_queue",
                     "active_draft", "completed_objectives",
                     "impacts", "military_starving",
                     "wave_warning_announced"):
            props.pop(name, None)
        migrated = parse_document(json.dumps(document))
        self.assertEqual(migrated["save_version"], 3)
        self.assertEqual(migrated["metadata"]["migrated_from"], 1)
        loaded, _ = sim_from_text(json.dumps(document))
        self.assertEqual(loaded.active_modifiers, [])
        self.assertIsNone(loaded.active_draft)
        loaded.run_ticks(100)
        self.sim.run_ticks(100)
        self.assertEqual(loaded.snapshot(), self.sim.snapshot())


class TestSlotsAndAutosave(unittest.TestCase):
    def test_slots_autosave_delete_and_recovery(self):
        with tempfile.TemporaryDirectory() as tmp:
            slots = SaveSlots(tmp)
            self.assertEqual(slots.list_slots(), [{}, {}, {}, {}])
            with self.assertRaises(SaveError) as ctx:
                slots.load(1)
            self.assertEqual(ctx.exception.reason, "slot_empty")

            sim = build_sim(24, 18, 0.12, 1234)
            sim.run_ticks(80)
            meta = slots.save(1, sim, difficulty_index=0,
                              seed_value=1234,
                              saved_at_unix=1700000000)
            self.assertEqual(meta["tick"], 80)
            info = slots.slot_info(1)
            self.assertEqual(info["seed_value"], 1234)
            self.assertEqual(info["save_version"], SAVE_VERSION)

            sim.run_ticks(40)
            slots.save(1, sim, seed_value=1234)   # crea .bak (tick 80)
            slots.save(AUTOSAVE_SLOT, sim, seed_value=1234)
            loaded, _, recovered = slots.load(1)
            self.assertFalse(recovered)
            self.assertEqual(loaded.tick_count, 120)
            auto, _, _ = slots.load(AUTOSAVE_SLOT)
            self.assertEqual(auto.tick_count, 120)

            # Corrompe el principal: recupera la copia .bak (tick 80).
            path = os.path.join(tmp, "slot_1.json")
            with open(path, "w", encoding="utf-8") as handle:
                handle.write("{corrupto")
            self.assertEqual(slots.slot_info(1),
                             {"corrupt": "corrupt_json"})
            loaded, _, recovered = slots.load(1)
            self.assertTrue(recovered)
            self.assertEqual(loaded.tick_count, 80)

            self.assertTrue(slots.delete(1))
            self.assertEqual(slots.slot_info(1), {})
            self.assertFalse(slots.delete(1))
            with self.assertRaises(SaveError) as ctx:
                slots.save(9, sim)
            self.assertEqual(ctx.exception.reason, "invalid_slot")

    def test_autosave_policy(self):
        self.assertFalse(autosave_due(0, AUTOSAVE_PERIOD_TICKS - 1))
        self.assertTrue(autosave_due(0, AUTOSAVE_PERIOD_TICKS))
        self.assertTrue(autosave_due(100, 101, ["wave_started"]))
        self.assertTrue(autosave_due(100, 101, ["dungeon_cleared"]))
        self.assertFalse(autosave_due(100, 101, ["card_drawn"]))


if __name__ == "__main__":
    unittest.main()
