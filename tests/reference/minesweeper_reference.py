"""Implementación de referencia en Python de la lógica pura de Fase 1.

Replica exactamente los algoritmos de GDScript:
- src/core/seeded_rng.gd      -> SeededRng (xorshift32)
- src/grid/grid_data.gd       -> GridData / TileState / TileContent
- src/minesweeper/minesweeper_game.gd -> MinesweeperGame
- src/minesweeper/minesweeper_solver.gd -> is_solvable
- src/generation/board_generator.gd -> generate_dangers

Sin Godot en la máquina, esta referencia permite ejecutar de verdad las
pruebas de los algoritmos. No prueba el GDScript en motor.
"""
from collections import deque
from enum import IntEnum


class TileState(IntEnum):
    HIDDEN = 0
    REVEALED = 1
    FLAGGED = 2
    BLOCKED = 3
    OCCUPIED = 4


class TileContent(IntEnum):
    EMPTY = 0
    DANGER = 1


class GameStatus(IntEnum):
    PLAYING = 0
    WON = 1
    LOST = 2


MASK32 = 0xFFFFFFFF


class SeededRng:
    """xorshift32 determinista, idéntico en Python y GDScript."""

    def __init__(self, seed: int) -> None:
        state = seed & MASK32
        self._state = state if state != 0 else 0x9E3779B9

    def next_u32(self) -> int:
        x = self._state
        x ^= (x << 13) & MASK32
        x &= MASK32
        x ^= x >> 17
        x ^= (x << 5) & MASK32
        x &= MASK32
        self._state = x
        return x

    def randbelow(self, bound: int) -> int:
        if bound <= 0:
            raise ValueError("bound debe ser positivo")
        # Rechazo para evitar sesgo de módulo; mismo método en GDScript.
        limit = (1 << 32) - ((1 << 32) % bound)
        while True:
            value = self.next_u32()
            if value < limit:
                return value % bound

    def shuffle(self, items: list) -> None:
        for i in range(len(items) - 1, 0, -1):
            j = self.randbelow(i + 1)
            items[i], items[j] = items[j], items[i]


def derive_attempt_seed(seed: int, attempt: int) -> int:
    return (seed + attempt * 0x9E3779B9) & MASK32


class GridData:
    """Datos puros del tablero. No calcula números: eso es minesweeper."""

    def __init__(self, width: int, height: int) -> None:
        if width <= 0 or height <= 0:
            raise ValueError("dimensiones positivas")
        self.width = width
        self.height = height
        count = width * height
        self.states = bytearray(count)      # TileState
        self.contents = bytearray(count)    # TileContent
        self.numbers = bytearray(count)     # peligros adyacentes reales
        self._neighbors = [self._compute_neighbors(i) for i in range(count)]

    def index(self, x: int, y: int) -> int:
        return y * self.width + x

    def coords(self, idx: int) -> tuple[int, int]:
        return (idx % self.width, idx // self.width)

    def in_bounds(self, x: int, y: int) -> bool:
        return 0 <= x < self.width and 0 <= y < self.height

    def neighbor_indices(self, idx: int) -> list[int]:
        return self._neighbors[idx]

    def _compute_neighbors(self, idx: int) -> list[int]:
        x, y = self.coords(idx)
        result = []
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                nx, ny = x + dx, y + dy
                if self.in_bounds(nx, ny):
                    result.append(self.index(nx, ny))
        return result

    def state(self, idx: int) -> TileState:
        return TileState(self.states[idx])

    def is_danger(self, idx: int) -> bool:
        return self.contents[idx] == TileContent.DANGER


def compute_numbers(grid: GridData) -> None:
    for idx in range(grid.width * grid.height):
        grid.numbers[idx] = sum(
            1 for n in grid.neighbor_indices(idx) if grid.is_danger(n)
        )


def flood_reveal(grid: GridData, start: int, revealed: bytearray,
                 known_danger: bytearray) -> list[int]:
    """Revela start y, si su número es 0, la zona conectada y su borde.

    No revela marcadas ni peligros conocidos. Devuelve índices nuevos.
    """
    newly: list[int] = []
    stack = [start]
    while stack:
        idx = stack.pop()
        if revealed[idx] or known_danger[idx]:
            continue
        if grid.states[idx] in (TileState.FLAGGED, TileState.BLOCKED):
            continue
        revealed[idx] = 1
        newly.append(idx)
        if grid.numbers[idx] == 0 and not grid.is_danger(idx):
            for n in grid.neighbor_indices(idx):
                if not revealed[n]:
                    stack.append(n)
    return newly


def is_solvable(grid: GridData, start: int, total_dangers: int) -> bool:
    """Verificador de resolubilidad por deducción, sin adivinar.

    Reglas: restricción simple (todo seguro / todo peligro), subconjuntos
    entre restricciones y conteo global de peligros restantes.
    """
    count = grid.width * grid.height
    revealed = bytearray(count)
    known_danger = bytearray(count)
    # Restricciones vivas por casilla numerada revelada.
    unknown_count = [0] * count
    remaining = [0] * count
    constraint_active = bytearray(count)

    total_safe = sum(
        1 for i in range(count)
        if not grid.is_danger(i) and grid.states[i] != TileState.BLOCKED
    )
    revealed_safe = 0
    known_count = 0

    state_queue: deque[int] = deque()       # casillas cuyo estado cambió
    constraint_queue: deque[int] = deque()  # restricciones a evaluar

    def recompute_constraint(idx: int) -> bool:
        unknown = 0
        known = 0
        for n in grid.neighbor_indices(idx):
            if known_danger[n]:
                known += 1
            elif not revealed[n] and grid.states[n] != TileState.BLOCKED:
                unknown += 1
        new_remaining = grid.numbers[idx] - known
        changed = (unknown != unknown_count[idx]
                   or new_remaining != remaining[idx])
        unknown_count[idx] = unknown
        remaining[idx] = new_remaining
        return changed

    def activate_constraint(idx: int) -> None:
        if grid.numbers[idx] == 0 or grid.is_danger(idx):
            return
        constraint_active[idx] = 1
        recompute_constraint(idx)
        constraint_queue.append(idx)

    def reveal_safe(idx: int) -> None:
        nonlocal revealed_safe
        for new_idx in flood_reveal(grid, idx, revealed, known_danger):
            revealed_safe += 1
            state_queue.append(new_idx)
            activate_constraint(new_idx)

    def mark_danger(idx: int) -> None:
        nonlocal known_count
        if known_danger[idx] or revealed[idx]:
            return
        known_danger[idx] = 1
        known_count += 1
        state_queue.append(idx)

    def unknown_neighbors(idx: int) -> list[int]:
        return [
            n for n in grid.neighbor_indices(idx)
            if not revealed[n] and not known_danger[n]
            and grid.states[n] != TileState.BLOCKED
        ]

    def propagate() -> bool:
        """Procesa colas; False si aparece contradicción."""
        while state_queue or constraint_queue:
            while state_queue:
                changed = state_queue.popleft()
                for n in grid.neighbor_indices(changed):
                    if not constraint_active[n]:
                        continue
                    if recompute_constraint(n):
                        if remaining[n] < 0 or remaining[n] > unknown_count[n]:
                            return False
                        constraint_queue.append(n)
            while constraint_queue:
                idx = constraint_queue.popleft()
                if unknown_count[idx] == 0:
                    continue
                if remaining[idx] == 0:
                    for n in unknown_neighbors(idx):
                        reveal_safe(n)
                elif remaining[idx] == unknown_count[idx]:
                    for n in unknown_neighbors(idx):
                        mark_danger(n)
        return True

    reveal_safe(start)
    while revealed_safe < total_safe:
        if not propagate():
            return False
        if revealed_safe >= total_safe:
            break
        # Atascado con reglas simples: subconjuntos + conteo global.
        constraints: dict[frozenset, int] = {}
        for idx in range(count):
            if constraint_active[idx] and unknown_count[idx] > 0:
                key = frozenset(unknown_neighbors(idx))
                if key:
                    constraints[key] = remaining[idx]
        safe: set[int] = set()
        danger: set[int] = set()
        items = list(constraints.items())
        by_cell: dict[int, list[int]] = {}
        for pos, (cells, _rem) in enumerate(items):
            for cell in cells:
                by_cell.setdefault(cell, []).append(pos)
        seen_pairs: set[tuple[int, int]] = set()
        for positions in by_cell.values():
            for a_pos in positions:
                for b_pos in positions:
                    if a_pos >= b_pos or (a_pos, b_pos) in seen_pairs:
                        continue
                    seen_pairs.add((a_pos, b_pos))
                    a_cells, a_rem = items[a_pos]
                    b_cells, b_rem = items[b_pos]
                    if a_cells < b_cells:
                        diff, diff_rem = b_cells - a_cells, b_rem - a_rem
                    elif b_cells < a_cells:
                        diff, diff_rem = a_cells - b_cells, a_rem - b_rem
                    else:
                        continue
                    if diff_rem == 0:
                        safe.update(diff)
                    elif diff_rem == len(diff):
                        danger.update(diff)
        unknown_all = [
            i for i in range(count)
            if not revealed[i] and not known_danger[i]
            and grid.states[i] != TileState.BLOCKED
        ]
        global_remaining = total_dangers - known_count
        if global_remaining == 0:
            safe.update(unknown_all)
        elif global_remaining == len(unknown_all):
            danger.update(unknown_all)
        safe = {c for c in safe if not revealed[c] and not known_danger[c]}
        danger = {c for c in danger if not revealed[c] and not known_danger[c]}
        if safe & danger:
            return False
        if not safe and not danger:
            return False
        for idx in danger:
            mark_danger(idx)
        for idx in safe:
            reveal_safe(idx)
    return True


def generate_dangers(grid: GridData, seed: int, danger_count: int,
                     first_cell: int, max_attempts: int = 1000,
                     forbidden: bytearray | None = None) -> int:
    """Coloca peligros tras conocer el primer clic.

    Excluye la primera casilla y sus vecinos (garantiza número 0 ahí) y
    exige tablero resoluble por deducción. Determinista por semilla:
    intento k usa derive_attempt_seed(seed, k). Devuelve intentos usados.
    Lanza RuntimeError si agota max_attempts sin tablero resoluble.
    """
    excluded = {first_cell, *grid.neighbor_indices(first_cell)}
    candidates = [
        i for i in range(grid.width * grid.height)
        if i not in excluded and grid.states[i] != TileState.BLOCKED
        and not (forbidden and forbidden[i])
    ]
    if danger_count < 0 or danger_count > len(candidates):
        raise ValueError("danger_count fuera de rango")
    for attempt in range(max_attempts):
        rng = SeededRng(derive_attempt_seed(seed, attempt))
        shuffled = list(candidates)
        rng.shuffle(shuffled)
        chosen = shuffled[:danger_count]
        for idx in chosen:
            grid.contents[idx] = TileContent.DANGER
        compute_numbers(grid)
        if is_solvable(grid, first_cell, danger_count):
            return attempt + 1
        for idx in chosen:
            grid.contents[idx] = TileContent.EMPTY
    raise RuntimeError(
        f"sin tablero resoluble en {max_attempts} intentos "
        f"({grid.width}x{grid.height}, {danger_count} peligros)"
    )


class MinesweeperGame:
    """Reglas puras de una partida de Fase 1.

    Derrota al revelar un peligro y victoria al revelar todo lo seguro:
    regla del núcleo jugable de Fase 1. En fases posteriores el diseño
    cambia la derrota a daño/emboscada (docs/01 §1 y §6).
    """

    def __init__(self, width: int, height: int, danger_count: int,
                 seed: int, max_attempts: int = 1000) -> None:
        self.grid = GridData(width, height)
        self.danger_count = danger_count
        self.seed = seed
        self.max_attempts = max_attempts
        self.status = GameStatus.PLAYING
        self.generated = False
        self.generation_attempts = 0
        self.flag_count = 0
        self.revealed_safe = 0
        self.exploded_cell = -1

    @property
    def total_safe(self) -> int:
        blocked = sum(
            1 for s in self.grid.states if s == TileState.BLOCKED
        )
        return self.grid.width * self.grid.height - blocked - self.danger_count

    @property
    def dangers_remaining(self) -> int:
        return self.danger_count - self.flag_count

    def reveal(self, idx: int) -> list[int]:
        """Revela una casilla; devuelve índices recién revelados."""
        if self.status != GameStatus.PLAYING:
            return []
        if self.grid.states[idx] in (TileState.REVEALED, TileState.FLAGGED,
                                      TileState.BLOCKED):
            return []
        if not self.generated:
            self.generation_attempts = generate_dangers(
                self.grid, self.seed, self.danger_count, idx,
                self.max_attempts,
            )
            self.generated = True
        if self.grid.is_danger(idx):
            self.grid.states[idx] = TileState.REVEALED
            self.exploded_cell = idx
            self.status = GameStatus.LOST
            return [idx]
        revealed = bytearray(self.grid.width * self.grid.height)
        for i, state in enumerate(self.grid.states):
            if state == TileState.REVEALED:
                revealed[i] = 1
        known = bytearray(self.grid.width * self.grid.height)
        newly = flood_reveal(self.grid, idx, revealed, known)
        for new_idx in newly:
            self.grid.states[new_idx] = TileState.REVEALED
        self.revealed_safe += len(newly)
        if self.revealed_safe >= self.total_safe:
            self.status = GameStatus.WON
        return newly

    @classmethod
    def from_prebuilt(cls, grid: GridData, danger_count: int,
                      seed: int) -> "MinesweeperGame":
        """Partida con peligros ya colocados por MatchGenerator (Fase 2).

        La generación no se repite en el primer revelado: el tablero ya
        es resoluble desde la zona inicial y su primera casilla es 0.
        """
        game = cls(grid.width, grid.height, danger_count, seed)
        game.grid = grid
        game.generated = True
        return game

    def toggle_flag(self, idx: int) -> bool:
        """Marca/desmarca; True si el estado cambió. Marcar no revela."""
        if self.status != GameStatus.PLAYING:
            return False
        state = self.grid.states[idx]
        if state == TileState.HIDDEN:
            self.grid.states[idx] = TileState.FLAGGED
            self.flag_count += 1
            return True
        if state == TileState.FLAGGED:
            self.grid.states[idx] = TileState.HIDDEN
            self.flag_count -= 1
            return True
        return False
