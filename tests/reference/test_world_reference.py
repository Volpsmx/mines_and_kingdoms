"""Pruebas de la referencia Python de Fase 2 (mundo y exploración).

Ejecutar: python3 -m unittest discover -s tests/reference -v
"""
import time
import unittest
from collections import Counter, deque

from minesweeper_reference import GameStatus, MinesweeperGame, TileState, is_solvable
from world_reference import (
    BASIC_RESOURCES, Biome, DiscoveryRegistry, ResourceType,
    START_DANGER_RADIUS, START_RESOURCE_RADIUS, danger_forbidden_mask,
    fbm, generate_match, generate_world, hash32, value_noise,
)

SIZES = [(24, 18, 0.12), (40, 30, 0.14), (64, 48, 0.15)]


def world_signature(world):
    return (bytes(world.biomes), bytes(world.blocked),
            bytes(world.resources), tuple(world.resource_amounts),
            world.start_cell, world.seed)


class TestNoise(unittest.TestCase):
    def test_hash_deterministic_and_varies(self):
        # Vector compartido con value_noise.gd (_mul32 por mitades).
        self.assertEqual(hash32(3, 7, 4), 2518074431)
        self.assertEqual(hash32(3, 7, 42), hash32(3, 7, 42))
        values = {hash32(x, y, 42) for x in range(20) for y in range(20)}
        self.assertGreater(len(values), 390)

    def test_value_noise_range_and_determinism(self):
        for i in range(200):
            v = value_noise(i * 0.37, i * 0.91, 1234)
            self.assertGreaterEqual(v, 0.0)
            self.assertLess(v, 1.0)
            self.assertEqual(v, value_noise(i * 0.37, i * 0.91, 1234))

    def test_fbm_range(self):
        for i in range(200):
            v = fbm(i * 0.11, i * 0.23, 999)
            self.assertGreaterEqual(v, 0.0)
            self.assertLess(v, 1.0)


class TestWorldGeneration(unittest.TestCase):
    def test_same_seed_same_world(self):
        a = generate_world(40, 30, 20261223)
        b = generate_world(40, 30, 20261223)
        self.assertIsNotNone(a)
        self.assertEqual(world_signature(a), world_signature(b))
        self.assertEqual(a.elevation, b.elevation)
        self.assertEqual(a.moisture, b.moisture)

    def test_different_seeds_different_worlds(self):
        signatures = {world_signature(generate_world(40, 30, 1000 + s * 37))
                      for s in range(10)}
        self.assertEqual(len(signatures), 10)

    def test_guarantees_all_sizes(self):
        for width, height, _density in SIZES:
            for s in range(8):
                world = generate_world(width, height, 7000 + s * 101)
                self.assertIsNotNone(world)
                self.assertGreaterEqual(
                    world.playable_count / (width * height), 0.55)
                water = sum(1 for b in world.biomes if b == Biome.WATER)
                self.assertLessEqual(water / (width * height), 0.40)
                self.assertGreaterEqual(world.start_cell, 0)
                self.assertFalse(world.blocked[world.start_cell])
                self.assertIn(world.biomes[world.start_cell],
                              (Biome.PLAINS, Biome.FOREST))
                self.assertEqual(
                    world.resources[world.start_cell], ResourceType.NONE)

    def test_biome_distribution_sane(self):
        # Distribución agregada en 30 semillas estándar: todos los
        # biomas aparecen y ninguno domina de forma absurda.
        totals = Counter()
        cells = 0
        for s in range(30):
            world = generate_world(40, 30, 1000 + s * 37)
            totals.update(world.biomes)
            cells += 40 * 30
        fractions = {Biome(b): totals[b] / cells for b in totals}
        for biome in Biome:
            self.assertIn(biome, fractions, f"falta bioma {biome}")
        self.assertTrue(0.08 < fractions[Biome.PLAINS] < 0.32)
        self.assertTrue(0.12 < fractions[Biome.FOREST] < 0.40)
        self.assertTrue(0.10 < fractions[Biome.WATER] < 0.40)
        self.assertTrue(0.03 < fractions[Biome.MOUNTAIN] < 0.25)
        self.assertLess(fractions[Biome.SNOW], 0.15)
        self.assertLess(fractions[Biome.DESERT], 0.18)
        self.assertLess(fractions[Biome.SWAMP], 0.12)
        self.assertGreater(fractions[Biome.RIVER], 0.001)

    def test_snow_desert_adjacency_rare(self):
        # Nieve (frío) y desierto (calor seco) no deben pegarse sin
        # banda intermedia: adyacencias casi nulas en 20 mundos.
        adjacencies = 0
        snow_cells = 0
        for s in range(20):
            world = generate_world(40, 30, 3000 + s * 53)
            for idx in range(40 * 30):
                if world.biomes[idx] != Biome.SNOW:
                    continue
                snow_cells += 1
                x, y = world.coords(idx)
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < 40 and 0 <= ny < 30 and \
                            world.biomes[world.index(nx, ny)] == Biome.DESERT:
                        adjacencies += 1
        self.assertGreater(snow_cells, 0)
        self.assertLess(adjacencies / snow_cells, 0.02)

    def test_rivers_reach_water_or_border(self):
        # Cada componente de río toca agua/costa o el borde del mapa.
        for s in range(12):
            world = generate_world(40, 30, 4000 + s * 71)
            seen = set()
            for idx in range(40 * 30):
                if world.biomes[idx] != Biome.RIVER or idx in seen:
                    continue
                component = []
                queue = deque([idx])
                seen.add(idx)
                while queue:
                    cell = queue.popleft()
                    component.append(cell)
                    x, y = world.coords(cell)
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < 40 and 0 <= ny < 30:
                            ni = world.index(nx, ny)
                            if world.biomes[ni] == Biome.RIVER \
                                    and ni not in seen:
                                seen.add(ni)
                                queue.append(ni)
                reaches = False
                for cell in component:
                    x, y = world.coords(cell)
                    if x == 0 or y == 0 or x == 39 or y == 29:
                        reaches = True
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < 40 and 0 <= ny < 30 and \
                                world.biomes[world.index(nx, ny)] in \
                                (Biome.WATER, Biome.COAST):
                            reaches = True
                self.assertTrue(
                    reaches,
                    f"río sin salida a agua/borde, semilla {4000 + s * 71}")

    def test_resources_rules(self):
        for s in range(10):
            world = generate_world(40, 30, 6000 + s * 89)
            deposits = Counter()
            for idx in range(40 * 30):
                rtype = world.resources[idx]
                if rtype == ResourceType.NONE:
                    self.assertEqual(world.resource_amounts[idx], 0)
                    continue
                deposits[rtype] += 1
                # Nunca en bloqueadas ni en agua.
                self.assertFalse(world.blocked[idx])
                self.assertNotEqual(world.biomes[idx], Biome.WATER)
                self.assertGreater(world.resource_amounts[idx], 0)
            # Hay depósitos de los seis recursos en conjunto razonable
            # y los raros son minoría frente a madera/alimentos.
            self.assertGreater(deposits[ResourceType.WOOD], 0)
            self.assertGreater(deposits[ResourceType.FOOD], 0)
            self.assertLess(deposits[ResourceType.CRYSTAL],
                            deposits[ResourceType.WOOD])
            self.assertLess(deposits[ResourceType.GOLD],
                            deposits[ResourceType.STONE])

    def test_basic_resources_near_start(self):
        for width, height, _density in SIZES:
            for s in range(6):
                world = generate_world(width, height, 8000 + s * 97)
                sx, sy = world.coords(world.start_cell)
                radius = START_RESOURCE_RADIUS
                nearby = {
                    world.resources[world.index(nx, ny)]
                    for ny in range(max(0, sy - radius),
                                    min(height, sy + radius + 1))
                    for nx in range(max(0, sx - radius),
                                    min(width, sx + radius + 1))
                }
                for basic, _biomes, _amount in BASIC_RESOURCES:
                    self.assertIn(
                        basic, nearby,
                        f"falta {basic} cerca del inicio en {width}x{height}")

    def test_all_playable_reachable_from_start(self):
        for width, height, _density in SIZES:
            world = generate_world(width, height, 424242)
            seen = {world.start_cell}
            queue = deque([world.start_cell])
            while queue:
                cell = queue.popleft()
                x, y = world.coords(cell)
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < width and 0 <= ny < height:
                            ni = world.index(nx, ny)
                            if not world.blocked[ni] and ni not in seen:
                                seen.add(ni)
                                queue.append(ni)
            self.assertEqual(len(seen), world.playable_count)
            # Todo depósito es alcanzable.
            for idx in range(width * height):
                if world.resources[idx] != ResourceType.NONE:
                    self.assertIn(idx, seen)


class TestMatchIntegration(unittest.TestCase):
    def _check_match(self, width, height, density, seed):
        match = generate_match(width, height, seed, density)
        self.assertIsNotNone(match, f"sin partida {width}x{height} {seed}")
        world, grid = match.world, match.grid
        # Conteo exacto de peligros según densidad sobre jugables.
        self.assertEqual(match.danger_count,
                         int(density * world.playable_count + 0.5))
        dangers = [i for i in range(width * height) if grid.is_danger(i)]
        self.assertEqual(len(dangers), match.danger_count)
        forbidden = danger_forbidden_mask(world)
        sx, sy = world.coords(world.start_cell)
        for idx in dangers:
            # Sin peligros en prohibidas: bloqueadas, depósitos,
            # río/costa y radio inicial.
            self.assertFalse(forbidden[idx])
            self.assertFalse(world.blocked[idx])
            self.assertEqual(world.resources[idx], ResourceType.NONE)
            self.assertNotIn(world.biomes[idx],
                             (Biome.RIVER, Biome.COAST, Biome.WATER))
            x, y = world.coords(idx)
            self.assertGreater(
                max(abs(x - sx), abs(y - sy)), START_DANGER_RADIUS)
        # Primera casilla (campamento) con número 0.
        self.assertEqual(grid.numbers[world.start_cell], 0)
        self.assertFalse(grid.is_danger(world.start_cell))
        # Invariante numérico intacto sobre el mundo generado.
        for idx in range(width * height):
            expected = sum(1 for n in grid.neighbor_indices(idx)
                           if grid.is_danger(n))
            self.assertEqual(grid.numbers[idx], expected)
        # Bloqueadas del mundo = bloqueadas del tablero.
        for idx in range(width * height):
            self.assertEqual(
                bool(world.blocked[idx]),
                grid.states[idx] == TileState.BLOCKED)
        # Resolubilidad reverificada de forma independiente.
        self.assertTrue(
            is_solvable(grid, world.start_cell, match.danger_count))
        return match

    def test_match_small_many_seeds(self):
        for s in range(10):
            self._check_match(24, 18, 0.12, 11000 + s * 113)

    def test_match_standard_seeds(self):
        for s in range(6):
            self._check_match(40, 30, 0.14, 12000 + s * 127)

    def test_match_large_seeds(self):
        for s in range(3):
            self._check_match(64, 48, 0.15, 13000 + s * 139)

    def test_match_deterministic(self):
        a = generate_match(40, 30, 20261223, 0.14)
        b = generate_match(40, 30, 20261223, 0.14)
        self.assertEqual(world_signature(a.world), world_signature(b.world))
        self.assertEqual(bytes(a.grid.contents), bytes(b.grid.contents))
        self.assertEqual(a.danger_attempts, b.danger_attempts)
        self.assertEqual(a.worlds_tried, b.worlds_tried)

    def test_prebuilt_game_reveals_start_without_regenerating(self):
        match = generate_match(24, 18, 20261223, 0.12)
        game = MinesweeperGame.from_prebuilt(
            match.grid, match.danger_count, 20261223)
        contents_before = bytes(match.grid.contents)
        newly = game.reveal(match.world.start_cell)
        self.assertGreater(len(newly), 1)  # apertura en cascada desde 0
        self.assertEqual(bytes(match.grid.contents), contents_before)
        self.assertEqual(game.status, GameStatus.PLAYING)
        self.assertEqual(game.revealed_safe, len(newly))

    def test_generation_timing_reported(self):
        # Solo mide e imprime; el límite es holgado para no ser frágil.
        for width, height, density in SIZES:
            start = time.time()
            match = generate_match(width, height, 987654, density)
            elapsed = time.time() - start
            print(f"generación {width}x{height}: {elapsed * 1000:.0f} ms, "
                  f"intentos de peligro {match.danger_attempts}, "
                  f"mundos {match.worlds_tried}")
            self.assertLess(elapsed, 30.0)


class TestDiscovery(unittest.TestCase):
    def test_registry_tracks_biomes_and_resources(self):
        match = generate_match(24, 18, 20261223, 0.12)
        world = match.world
        registry = DiscoveryRegistry(world)
        self.assertEqual(registry.discovered_count, 0)
        newly = registry.register_revealed([world.start_cell])
        self.assertIn(world.start_cell, newly)
        self.assertTrue(registry.is_discovered(world.start_cell))
        self.assertIn(world.biomes[world.start_cell],
                      registry.biomes_seen)
        # Registrar de nuevo no duplica.
        self.assertEqual(registry.register_revealed([world.start_cell]),
                         [])
        # Un depósito revelado se registra por tipo.
        deposit = next(i for i in range(24 * 18)
                       if world.resources[i] != ResourceType.NONE)
        registry.register_revealed([deposit])
        self.assertIn(world.resources[deposit], registry.resources_seen)
        self.assertGreaterEqual(registry.resource_cells_seen, 1)

    def test_blocked_adjacent_becomes_discovered(self):
        world = generate_world(40, 30, 13579)
        registry = DiscoveryRegistry(world)
        # Busca una jugable adyacente a una bloqueada.
        target = None
        for idx in range(40 * 30):
            if world.blocked[idx]:
                continue
            x, y = world.coords(idx)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < 40 and 0 <= ny < 30:
                        ni = world.index(nx, ny)
                        if world.blocked[ni]:
                            target = (idx, ni)
                            break
                if target:
                    break
            if target:
                break
        self.assertIsNotNone(target)
        cell, blocked_cell = target
        newly = registry.register_revealed([cell])
        self.assertIn(blocked_cell, newly)
        self.assertTrue(registry.is_discovered(blocked_cell))


if __name__ == "__main__":
    unittest.main()
