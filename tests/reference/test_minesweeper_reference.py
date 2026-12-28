"""Suite de pruebas de la lógica pura de Fase 1 (referencia Python).

Ejecutar: python3 -m unittest discover -s tests/reference -v
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

from minesweeper_reference import (  # noqa: E402
    GameStatus, GridData, MinesweeperGame, SeededRng, TileContent,
    TileState, compute_numbers, flood_reveal, generate_dangers,
    is_solvable,
)


def board_with_dangers(width, height, dangers):
    grid = GridData(width, height)
    for idx in dangers:
        grid.contents[idx] = TileContent.DANGER
    compute_numbers(grid)
    return grid


class TestSeededRng(unittest.TestCase):
    def test_same_seed_same_sequence(self):
        a = [SeededRng(42).next_u32() for _ in range(1)]
        rng_a, rng_b = SeededRng(42), SeededRng(42)
        self.assertEqual([rng_a.next_u32() for _ in range(100)],
                         [rng_b.next_u32() for _ in range(100)])
        self.assertEqual(len(a), 1)

    def test_different_seeds_different_sequence(self):
        rng_a, rng_b = SeededRng(1), SeededRng(2)
        self.assertNotEqual([rng_a.next_u32() for _ in range(20)],
                            [rng_b.next_u32() for _ in range(20)])

    def test_seed_zero_is_usable(self):
        rng = SeededRng(0)
        values = [rng.next_u32() for _ in range(10)]
        self.assertTrue(any(v != 0 for v in values))

    def test_randbelow_bounds(self):
        rng = SeededRng(7)
        for bound in (1, 2, 3, 10, 3072):
            for _ in range(200):
                self.assertTrue(0 <= rng.randbelow(bound) < bound)


class TestNumbers(unittest.TestCase):
    def test_known_board_numbers(self):
        # 3x3 con peligro en el centro: todas las demás valen 1.
        grid = board_with_dangers(3, 3, [4])
        self.assertEqual(list(grid.numbers), [1, 1, 1, 1, 0, 1, 1, 1, 1])

    def test_corner_and_edge_counts(self):
        # Peligros en las 4 esquinas de 4x4.
        grid = board_with_dangers(4, 4, [0, 3, 12, 15])
        self.assertEqual(grid.numbers[grid.index(1, 1)], 1)  # solo (0,0)
        self.assertEqual(grid.numbers[grid.index(2, 1)], 1)  # solo (3,0)
        self.assertEqual(grid.numbers[grid.index(1, 0)], 1)
        self.assertEqual(grid.numbers[grid.index(0, 1)], 1)

    def test_number_invariant_random_boards(self):
        for seed in range(50):
            game = MinesweeperGame(24, 18, 52, seed)
            game.reveal(game.grid.index(12, 9))
            grid = game.grid
            for idx in range(24 * 18):
                expected = sum(1 for n in grid.neighbor_indices(idx)
                               if grid.is_danger(n))
                self.assertEqual(grid.numbers[idx], expected)


class TestFloodFill(unittest.TestCase):
    def test_flood_exact_zone_and_border(self):
        # 5x5, peligros en la columna derecha: revelar (0,0) abre todo
        # menos la columna de peligros.
        dangers = [grid_idx for grid_idx in (4, 9, 14, 19, 24)]
        grid = board_with_dangers(5, 5, dangers)
        revealed = bytearray(25)
        newly = flood_reveal(grid, 0, revealed, bytearray(25))
        self.assertEqual(sorted(newly),
                         [i for i in range(25) if i not in dangers])

    def test_flood_stops_at_numbers(self):
        # Peligro central en 5x5: el anillo numerado se revela, no más allá
        # de lo conectado por ceros... en este tablero todo es borde/cero.
        grid = board_with_dangers(5, 5, [12])
        revealed = bytearray(25)
        newly = flood_reveal(grid, 0, revealed, bytearray(25))
        self.assertNotIn(12, newly)
        self.assertEqual(len(newly), 24)

    def test_flood_respects_flags(self):
        grid = board_with_dangers(5, 5, [24])
        grid.states[6] = TileState.FLAGGED
        revealed = bytearray(25)
        newly = flood_reveal(grid, 0, revealed, bytearray(25))
        self.assertNotIn(6, newly)


class TestGeneration(unittest.TestCase):
    def test_first_cell_always_zero_many_seeds(self):
        for seed in range(1000):
            game = MinesweeperGame(24, 18, 52, seed)
            first = game.grid.index(12, 9)
            game.reveal(first)
            self.assertEqual(game.grid.numbers[first], 0)
            self.assertFalse(game.grid.is_danger(first))
            for n in game.grid.neighbor_indices(first):
                self.assertFalse(game.grid.is_danger(n))

    def test_first_cell_corner_safe(self):
        for seed in range(100):
            game = MinesweeperGame(24, 18, 52, seed)
            game.reveal(0)
            self.assertEqual(game.grid.numbers[0], 0)

    def test_same_seed_same_board(self):
        boards = []
        for _ in range(2):
            game = MinesweeperGame(40, 30, 180, 12345)
            game.reveal(game.grid.index(20, 15))
            boards.append(bytes(game.grid.contents))
        self.assertEqual(boards[0], boards[1])

    def test_different_seeds_different_boards(self):
        boards = set()
        for seed in range(20):
            game = MinesweeperGame(24, 18, 52, seed)
            game.reveal(game.grid.index(12, 9))
            boards.add(bytes(game.grid.contents))
        self.assertEqual(len(boards), 20)

    def test_exact_danger_count(self):
        for width, height, count in ((24, 18, 52), (40, 30, 180),
                                      (64, 48, 553)):
            game = MinesweeperGame(width, height, count, 99)
            game.reveal(game.grid.index(width // 2, height // 2))
            placed = sum(1 for c in game.grid.contents
                         if c == TileContent.DANGER)
            self.assertEqual(placed, count)

    def test_generated_boards_are_solvable(self):
        # El generador ya exige resolubilidad; se verifica de nuevo de
        # forma independiente sobre el tablero final.
        for seed in range(30):
            game = MinesweeperGame(24, 18, 52, seed)
            first = game.grid.index(12, 9)
            game.reveal(first)
            fresh = GridData(24, 18)
            fresh.contents = bytearray(game.grid.contents)
            compute_numbers(fresh)
            self.assertTrue(is_solvable(fresh, first, 52))

    def test_solver_rejects_guess_board(self):
        # 2x2 con 1 peligro: tras revelar una esquina queda adivinanza.
        grid = board_with_dangers(2, 2, [3])
        self.assertFalse(is_solvable(grid, 0, 1))

    def test_generation_attempts_reported(self):
        game = MinesweeperGame(24, 18, 52, 5)
        game.reveal(game.grid.index(12, 9))
        self.assertGreaterEqual(game.generation_attempts, 1)


class TestGameRules(unittest.TestCase):
    def test_flag_does_not_reveal(self):
        game = MinesweeperGame(24, 18, 52, 3)
        idx = game.grid.index(5, 5)
        self.assertTrue(game.toggle_flag(idx))
        self.assertEqual(game.grid.state(idx), TileState.FLAGGED)
        self.assertEqual(game.reveal(idx), [])
        self.assertEqual(game.grid.state(idx), TileState.FLAGGED)
        self.assertTrue(game.toggle_flag(idx))
        self.assertEqual(game.grid.state(idx), TileState.HIDDEN)

    def test_danger_counter(self):
        game = MinesweeperGame(24, 18, 52, 3)
        self.assertEqual(game.dangers_remaining, 52)
        game.toggle_flag(0)
        game.toggle_flag(1)
        self.assertEqual(game.dangers_remaining, 50)
        game.toggle_flag(0)
        self.assertEqual(game.dangers_remaining, 51)

    def test_defeat_on_danger(self):
        game = MinesweeperGame(24, 18, 52, 11)
        game.reveal(game.grid.index(12, 9))
        danger = next(i for i in range(24 * 18) if game.grid.is_danger(i))
        game.toggle_flag(danger)  # marcada no explota
        self.assertEqual(game.status, GameStatus.PLAYING)
        game.toggle_flag(danger)
        game.reveal(danger)
        self.assertEqual(game.status, GameStatus.LOST)
        self.assertEqual(game.exploded_cell, danger)
        # Tras perder, no se puede seguir jugando.
        safe = next(i for i in range(24 * 18)
                    if not game.grid.is_danger(i)
                    and game.grid.state(i) == TileState.HIDDEN)
        self.assertEqual(game.reveal(safe), [])

    def test_victory_revealing_all_safe(self):
        game = MinesweeperGame(24, 18, 52, 17)
        game.reveal(game.grid.index(12, 9))
        for idx in range(24 * 18):
            if not game.grid.is_danger(idx):
                game.reveal(idx)
        self.assertEqual(game.status, GameStatus.WON)
        self.assertEqual(game.revealed_safe, game.total_safe)

    def test_reveal_revealed_cell_is_noop(self):
        game = MinesweeperGame(24, 18, 52, 23)
        first = game.grid.index(12, 9)
        game.reveal(first)
        self.assertEqual(game.reveal(first), [])

    def test_minimum_board(self):
        game = MinesweeperGame(9, 9, 10, 1)
        game.reveal(game.grid.index(4, 4))
        self.assertEqual(game.grid.numbers[game.grid.index(4, 4)], 0)

    def test_large_board_no_errors(self):
        game = MinesweeperGame(64, 48, 553, 2026)
        newly = game.reveal(game.grid.index(32, 24))
        self.assertGreater(len(newly), 1)
        self.assertEqual(game.status, GameStatus.PLAYING)

    def test_blocked_cells_excluded(self):
        game = MinesweeperGame(24, 18, 52, 31)
        blocked = game.grid.index(0, 0)
        game.grid.states[blocked] = TileState.BLOCKED
        self.assertEqual(game.reveal(blocked), [])
        self.assertFalse(game.generated)
        game.reveal(game.grid.index(12, 9))
        self.assertFalse(game.grid.is_danger(blocked))
        self.assertEqual(game.total_safe, 24 * 18 - 1 - 52)


if __name__ == "__main__":
    unittest.main(verbosity=2)
