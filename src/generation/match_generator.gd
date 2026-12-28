class_name MatchGenerator
extends RefCounted
## Orquesta la partida completa de Fase 2 (módulo generation, lógica
## pura): mundo procedural + peligros resolubles desde el campamento.
## Espejo exacto de tests/reference (world_reference.generate_match).
##
## La densidad se aplica sobre casillas jugables (no bloqueadas). Los
## peligros excluyen la máscara prohibida del mundo (bloqueadas,
## depósitos, río/costa, radio inicial) y se exige tablero resoluble
## por deducción desde la zona inicial con el solver de Fase 1. Si un
## mundo agota los intentos de peligros, se regenera el mundo con
## semilla derivada; si todo se agota devuelve null y la presentación
## pide otra semilla.

const DANGER_ATTEMPTS_PER_WORLD: int = 250
const MAX_MATCH_WORLDS: int = 8


## Resultado de una partida generada.
class MatchData:
	extends RefCounted
	var world: WorldData
	var grid: GridData
	var danger_count: int
	var danger_attempts: int
	var worlds_tried: int

	func _init(world_in: WorldData, grid_in: GridData,
			danger_count_in: int, danger_attempts_in: int,
			worlds_tried_in: int) -> void:
		world = world_in
		grid = grid_in
		danger_count = danger_count_in
		danger_attempts = danger_attempts_in
		worlds_tried = worlds_tried_in


## Dificultad: fracción de la densidad original de peligros.
## 1.0 = como antes; 0.25 = una cuarta parte de las minas.
const DANGER_SCALE: float = 0.25


static func generate_match(board_width: int, board_height: int,
		seed_value: int, density: float,
		bias: Dictionary = {}) -> MatchData:
	for world_try: int in range(MAX_MATCH_WORLDS):
		var base_seed: int = seed_value if world_try == 0 \
				else SeededRng.derive_attempt_seed(
					seed_value, 9000 + world_try)
		var world: WorldData = WorldGenerator.generate_world(
				board_width, board_height, base_seed, bias)
		if world == null:
			continue
		var grid: GridData = GridData.new(board_width, board_height)
		for idx: int in range(world.cell_count()):
			if world.blocked[idx] == 1:
				grid.states[idx] = GridData.TileState.BLOCKED
		# Redondeo mitad-hacia-arriba, espejo de la referencia Python.
		var danger_count: int = int(floor(
				density * DANGER_SCALE * float(world.playable_count) + 0.5))
		var forbidden: PackedByteArray = \
				WorldGenerator.danger_forbidden_mask(world)
		var candidate_count: int = 0
		for idx: int in range(world.cell_count()):
			if forbidden[idx] == 0 \
					and grid.states[idx] != GridData.TileState.BLOCKED:
				candidate_count += 1
		if danger_count < 0 or danger_count > candidate_count:
			continue
		var attempts: int = BoardGenerator.generate_dangers(
				grid, world.seed_value, danger_count, world.start_cell,
				DANGER_ATTEMPTS_PER_WORLD, forbidden)
		if attempts < 0:
			continue
		return MatchData.new(world, grid, danger_count, attempts,
				world_try + 1)
	return null
