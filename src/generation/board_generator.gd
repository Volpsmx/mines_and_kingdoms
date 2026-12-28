class_name BoardGenerator
extends RefCounted
## Generación de peligros reproducible por semilla. Fase 1: tablero
## plano. Fase 2: además acepta una máscara de casillas prohibidas
## (depósitos, río/costa, radio inicial) que nunca reciben peligro.
## Espejo exacto de tests/reference (generate_dangers).

const DEFAULT_MAX_ATTEMPTS: int = 1000


## Coloca los peligros DESPUÉS de conocer el primer clic, excluyendo esa
## casilla y sus vecinas: la primera casilla siempre tiene número 0.
## Exige tablero resoluble por deducción (MinesweeperSolver); si un
## intento no resuelve, regenera con semilla derivada determinista
## (intento k usa SeededRng.derive_attempt_seed(seed, k)).
## Devuelve los intentos usados, o -1 si agota max_attempts.
static func generate_dangers(
		grid: GridData, seed_value: int, danger_count: int,
		first_cell: int, max_attempts: int = DEFAULT_MAX_ATTEMPTS,
		forbidden: PackedByteArray = PackedByteArray()) -> int:
	var excluded: Dictionary = {first_cell: true}
	for n: int in grid.neighbor_indices(first_cell):
		excluded[n] = true
	var candidates: PackedInt32Array = PackedInt32Array()
	for i: int in range(grid.cell_count()):
		if not excluded.has(i) \
				and grid.states[i] != GridData.TileState.BLOCKED \
				and (forbidden.is_empty() or forbidden[i] == 0):
			candidates.append(i)
	if danger_count < 0 or danger_count > candidates.size():
		return -1
	for attempt: int in range(max_attempts):
		var rng: SeededRng = SeededRng.new(
				SeededRng.derive_attempt_seed(seed_value, attempt))
		var shuffled: PackedInt32Array = candidates.duplicate()
		rng.shuffle_ints(shuffled)
		for k: int in range(danger_count):
			grid.contents[shuffled[k]] = GridData.TileContent.DANGER
		MinesweeperSolver.compute_numbers(grid)
		if MinesweeperSolver.is_solvable(grid, first_cell, danger_count):
			return attempt + 1
		for k: int in range(danger_count):
			grid.contents[shuffled[k]] = GridData.TileContent.EMPTY
	return -1
