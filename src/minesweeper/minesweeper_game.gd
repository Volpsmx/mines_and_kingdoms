class_name MinesweeperGame
extends RefCounted
## Reglas puras de una partida de Fase 1 sobre GridData.
## Espejo exacto de tests/reference (MinesweeperGame).
##
## Regla del núcleo de Fase 1: revelar un peligro es derrota y revelar
## todo lo seguro es victoria. En fases posteriores el diseño cambia la
## derrota a daño/emboscada (docs/01-diseno-juego.md §1 y §6).
##
## Emite señales propias; la presentación las reenvía a EventBus.

signal tile_revealed(cell: Vector2i)
signal tile_flagged(cell: Vector2i, flagged: bool)
signal board_won
signal board_lost

enum Status { PLAYING, WON, LOST }

var grid: GridData
var danger_count: int
var seed_value: int
var max_attempts: int
var status: Status = Status.PLAYING
var generated: bool = false
var generation_attempts: int = 0
var flag_count: int = 0
var revealed_safe: int = 0
var exploded_cell: int = -1


func _init(board_width: int, board_height: int, dangers: int,
		seed_input: int,
		attempts_limit: int = BoardGenerator.DEFAULT_MAX_ATTEMPTS) -> void:
	grid = GridData.new(board_width, board_height)
	danger_count = dangers
	seed_value = seed_input
	max_attempts = attempts_limit


## Partida con peligros ya colocados por MatchGenerator (Fase 2).
## La generación no se repite en el primer revelado: el tablero ya es
## resoluble desde la zona inicial y su primera casilla es 0.
static func from_prebuilt(grid_in: GridData, danger_count_in: int,
		seed_input: int) -> MinesweeperGame:
	var game: MinesweeperGame = MinesweeperGame.new(
			grid_in.width, grid_in.height, danger_count_in, seed_input)
	game.grid = grid_in
	game.generated = true
	return game


func total_safe() -> int:
	var blocked: int = 0
	for state: int in grid.states:
		if state == GridData.TileState.BLOCKED:
			blocked += 1
	return grid.cell_count() - blocked - danger_count


func dangers_remaining() -> int:
	return danger_count - flag_count


## Revela una casilla; devuelve los índices recién revelados.
## La generación ocurre en el primer revelado (primera casilla segura).
## Si la generación agota los intentos, devuelve vacío y generated
## sigue en false: la presentación debe ofrecer otra semilla.
func reveal(idx: int) -> PackedInt32Array:
	var empty: PackedInt32Array = PackedInt32Array()
	if status != Status.PLAYING:
		return empty
	if grid.states[idx] == GridData.TileState.REVEALED \
			or grid.states[idx] == GridData.TileState.FLAGGED \
			or grid.states[idx] == GridData.TileState.BLOCKED:
		return empty
	if not generated:
		generation_attempts = BoardGenerator.generate_dangers(
				grid, seed_value, danger_count, idx, max_attempts)
		if generation_attempts < 0:
			return empty
		generated = true
	if grid.is_danger(idx):
		grid.states[idx] = GridData.TileState.REVEALED
		exploded_cell = idx
		status = Status.LOST
		tile_revealed.emit(grid.coords(idx))
		board_lost.emit()
		return PackedInt32Array([idx])
	var revealed: PackedByteArray = PackedByteArray()
	revealed.resize(grid.cell_count())
	for i: int in range(grid.cell_count()):
		if grid.states[i] == GridData.TileState.REVEALED:
			revealed[i] = 1
	var known: PackedByteArray = PackedByteArray()
	known.resize(grid.cell_count())
	var newly: PackedInt32Array = MinesweeperSolver.flood_reveal(
			grid, idx, revealed, known)
	for new_idx: int in newly:
		grid.states[new_idx] = GridData.TileState.REVEALED
		tile_revealed.emit(grid.coords(new_idx))
	revealed_safe += newly.size()
	if revealed_safe >= total_safe():
		status = Status.WON
		board_won.emit()
	return newly


## Marca/desmarca. Marcar no revela ni cambia números.
## Devuelve true si el estado cambió.
func toggle_flag(idx: int) -> bool:
	if status != Status.PLAYING:
		return false
	if grid.states[idx] == GridData.TileState.HIDDEN:
		grid.states[idx] = GridData.TileState.FLAGGED
		flag_count += 1
		tile_flagged.emit(grid.coords(idx), true)
		return true
	if grid.states[idx] == GridData.TileState.FLAGGED:
		grid.states[idx] = GridData.TileState.HIDDEN
		flag_count -= 1
		tile_flagged.emit(grid.coords(idx), false)
		return true
	return false
