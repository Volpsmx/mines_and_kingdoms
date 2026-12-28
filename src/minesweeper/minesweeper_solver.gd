class_name MinesweeperSolver
extends RefCounted
## Reglas matemáticas puras del buscaminas: números, flood fill y
## verificador de resolubilidad por deducción (sin adivinar).
## Espejo exacto de tests/reference/minesweeper_reference.py.
## Sin nodos, sin presentación, sin EventBus.

var _grid: GridData
var _revealed: PackedByteArray
var _known_danger: PackedByteArray
var _unknown_count: PackedInt32Array
var _remaining: PackedInt32Array
var _constraint_active: PackedByteArray
var _state_queue: Array[int] = []
var _constraint_queue: Array[int] = []
var _revealed_safe: int = 0
var _known_count: int = 0


## El número de cada casilla = peligros reales en sus 8 vecinas.
## Se deriva siempre de los datos; nadie lo altera arbitrariamente.
static func compute_numbers(grid: GridData) -> void:
	for idx: int in range(grid.cell_count()):
		var total: int = 0
		for n: int in grid.neighbor_indices(idx):
			if grid.is_danger(n):
				total += 1
		grid.numbers[idx] = total


## Revela start y, si su número es 0, la zona conectada y su borde
## numerado. No revela marcadas, bloqueadas ni peligros conocidos.
## Devuelve los índices recién revelados.
static func flood_reveal(
		grid: GridData, start: int,
		revealed: PackedByteArray,
		known_danger: PackedByteArray) -> PackedInt32Array:
	var newly: PackedInt32Array = PackedInt32Array()
	var stack: Array[int] = [start]
	while not stack.is_empty():
		var idx: int = stack.pop_back()
		if revealed[idx] == 1 or known_danger[idx] == 1:
			continue
		if grid.states[idx] == GridData.TileState.FLAGGED \
				or grid.states[idx] == GridData.TileState.BLOCKED:
			continue
		revealed[idx] = 1
		newly.append(idx)
		if grid.numbers[idx] == 0 and not grid.is_danger(idx):
			for n: int in grid.neighbor_indices(idx):
				if revealed[n] == 0:
					stack.append(n)
	return newly


## True si el tablero se resuelve desde start solo por deducción:
## restricción simple, subconjuntos entre restricciones y conteo global.
static func is_solvable(
		grid: GridData, start: int, total_dangers: int) -> bool:
	var solver: MinesweeperSolver = MinesweeperSolver.new()
	return solver._solve(grid, start, total_dangers)


func _solve(grid: GridData, start: int, total_dangers: int) -> bool:
	_grid = grid
	var count: int = grid.cell_count()
	_revealed = PackedByteArray()
	_revealed.resize(count)
	_known_danger = PackedByteArray()
	_known_danger.resize(count)
	_unknown_count = PackedInt32Array()
	_unknown_count.resize(count)
	_remaining = PackedInt32Array()
	_remaining.resize(count)
	_constraint_active = PackedByteArray()
	_constraint_active.resize(count)
	_state_queue.clear()
	_constraint_queue.clear()
	_revealed_safe = 0
	_known_count = 0

	var total_safe: int = 0
	for i: int in range(count):
		if not grid.is_danger(i) \
				and grid.states[i] != GridData.TileState.BLOCKED:
			total_safe += 1

	_reveal_safe(start)
	while _revealed_safe < total_safe:
		if not _propagate():
			return false
		if _revealed_safe >= total_safe:
			break
		if not _apply_subset_and_global(total_dangers):
			return false
	return true


func _recompute_constraint(idx: int) -> bool:
	var unknown: int = 0
	var known: int = 0
	for n: int in _grid.neighbor_indices(idx):
		if _known_danger[n] == 1:
			known += 1
		elif _revealed[n] == 0 \
				and _grid.states[n] != GridData.TileState.BLOCKED:
			unknown += 1
	var new_remaining: int = int(_grid.numbers[idx]) - known
	var changed: bool = unknown != _unknown_count[idx] \
			or new_remaining != _remaining[idx]
	_unknown_count[idx] = unknown
	_remaining[idx] = new_remaining
	return changed


func _activate_constraint(idx: int) -> void:
	if _grid.numbers[idx] == 0 or _grid.is_danger(idx):
		return
	_constraint_active[idx] = 1
	_recompute_constraint(idx)
	_constraint_queue.append(idx)


func _reveal_safe(idx: int) -> void:
	var newly: PackedInt32Array = flood_reveal(
			_grid, idx, _revealed, _known_danger)
	for new_idx: int in newly:
		_revealed_safe += 1
		_state_queue.append(new_idx)
		_activate_constraint(new_idx)


func _mark_danger(idx: int) -> void:
	if _known_danger[idx] == 1 or _revealed[idx] == 1:
		return
	_known_danger[idx] = 1
	_known_count += 1
	_state_queue.append(idx)


func _unknown_neighbors(idx: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for n: int in _grid.neighbor_indices(idx):
		if _revealed[n] == 0 and _known_danger[n] == 0 \
				and _grid.states[n] != GridData.TileState.BLOCKED:
			result.append(n)
	return result


## Procesa las colas de propagación. False si hay contradicción.
func _propagate() -> bool:
	var state_head: int = 0
	var constraint_head: int = 0
	while state_head < _state_queue.size() \
			or constraint_head < _constraint_queue.size():
		while state_head < _state_queue.size():
			var changed: int = _state_queue[state_head]
			state_head += 1
			for n: int in _grid.neighbor_indices(changed):
				if _constraint_active[n] == 0:
					continue
				if _recompute_constraint(n):
					if _remaining[n] < 0 \
							or _remaining[n] > _unknown_count[n]:
						return false
					_constraint_queue.append(n)
		while constraint_head < _constraint_queue.size():
			var idx: int = _constraint_queue[constraint_head]
			constraint_head += 1
			if _unknown_count[idx] == 0:
				continue
			if _remaining[idx] == 0:
				for n: int in _unknown_neighbors(idx):
					_reveal_safe(n)
			elif _remaining[idx] == _unknown_count[idx]:
				for n: int in _unknown_neighbors(idx):
					_mark_danger(n)
	_state_queue.clear()
	_constraint_queue.clear()
	return true


## Reglas de subconjunto y conteo global cuando la propagación simple
## se atasca. False si no deduce nada nuevo (haría falta adivinar).
func _apply_subset_and_global(total_dangers: int) -> bool:
	var count: int = _grid.cell_count()
	var constraint_cells: Array[PackedInt32Array] = []
	var constraint_rems: Array[int] = []
	var seen_keys: Dictionary = {}
	for idx: int in range(count):
		if _constraint_active[idx] == 1 and _unknown_count[idx] > 0:
			var cells: PackedInt32Array = _unknown_neighbors(idx)
			if cells.is_empty():
				continue
			var sorted_cells: PackedInt32Array = cells.duplicate()
			sorted_cells.sort()
			var key_parts: PackedStringArray = PackedStringArray()
			for cell: int in sorted_cells:
				key_parts.append(str(cell))
			var key: String = ",".join(key_parts)
			if seen_keys.has(key):
				continue
			seen_keys[key] = true
			constraint_cells.append(sorted_cells)
			constraint_rems.append(_remaining[idx])

	var safe: Dictionary = {}
	var danger: Dictionary = {}

	# Pares de restricciones que comparten al menos una casilla.
	var by_cell: Dictionary = {}
	for pos: int in range(constraint_cells.size()):
		for cell: int in constraint_cells[pos]:
			if not by_cell.has(cell):
				by_cell[cell] = []
			(by_cell[cell] as Array).append(pos)
	var seen_pairs: Dictionary = {}
	for cell: int in by_cell.keys():
		var positions: Array = by_cell[cell]
		for a_pos: int in positions:
			for b_pos: int in positions:
				if a_pos >= b_pos:
					continue
				var pair_key: int = a_pos * 100000 + b_pos
				if seen_pairs.has(pair_key):
					continue
				seen_pairs[pair_key] = true
				_apply_subset_pair(
						constraint_cells[a_pos], constraint_rems[a_pos],
						constraint_cells[b_pos], constraint_rems[b_pos],
						safe, danger)

	# Conteo global de peligros restantes.
	var unknown_all: PackedInt32Array = PackedInt32Array()
	for i: int in range(count):
		if _revealed[i] == 0 and _known_danger[i] == 0 \
				and _grid.states[i] != GridData.TileState.BLOCKED:
			unknown_all.append(i)
	var global_remaining: int = total_dangers - _known_count
	if global_remaining == 0:
		for cell: int in unknown_all:
			safe[cell] = true
	elif global_remaining == unknown_all.size():
		for cell: int in unknown_all:
			danger[cell] = true

	for cell: int in safe.keys():
		if danger.has(cell):
			return false
	var applied: bool = false
	for cell: int in danger.keys():
		if _revealed[cell] == 0 and _known_danger[cell] == 0:
			_mark_danger(cell)
			applied = true
	for cell: int in safe.keys():
		if _revealed[cell] == 0 and _known_danger[cell] == 0:
			_reveal_safe(cell)
			applied = true
	return applied


func _apply_subset_pair(
		a_cells: PackedInt32Array, a_rem: int,
		b_cells: PackedInt32Array, b_rem: int,
		safe: Dictionary, danger: Dictionary) -> void:
	var diff: PackedInt32Array = PackedInt32Array()
	var diff_rem: int = 0
	if _is_subset(a_cells, b_cells) and a_cells.size() < b_cells.size():
		diff = _difference(b_cells, a_cells)
		diff_rem = b_rem - a_rem
	elif _is_subset(b_cells, a_cells) and b_cells.size() < a_cells.size():
		diff = _difference(a_cells, b_cells)
		diff_rem = a_rem - b_rem
	else:
		return
	if diff_rem == 0:
		for cell: int in diff:
			safe[cell] = true
	elif diff_rem == diff.size():
		for cell: int in diff:
			danger[cell] = true


static func _is_subset(
		small: PackedInt32Array, big: PackedInt32Array) -> bool:
	var big_set: Dictionary = {}
	for cell: int in big:
		big_set[cell] = true
	for cell: int in small:
		if not big_set.has(cell):
			return false
	return true


static func _difference(
		big: PackedInt32Array, small: PackedInt32Array) -> PackedInt32Array:
	var small_set: Dictionary = {}
	for cell: int in small:
		small_set[cell] = true
	var result: PackedInt32Array = PackedInt32Array()
	for cell: int in big:
		if not small_set.has(cell):
			result.append(cell)
	return result
