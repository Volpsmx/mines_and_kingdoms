class_name GridData
extends RefCounted
## Datos puros del tablero (módulo grid). Sin nodos ni presentación.
## No calcula números de peligro: eso es minesweeper. Solo estructura,
## coordenadas y vecindad (8 direcciones), según el contrato del módulo.

enum TileState { HIDDEN, REVEALED, FLAGGED, BLOCKED, OCCUPIED }
enum TileContent { EMPTY, DANGER }

var width: int
var height: int
var states: PackedByteArray = PackedByteArray()
var contents: PackedByteArray = PackedByteArray()
## Peligros adyacentes reales por casilla; lo rellena minesweeper.
var numbers: PackedByteArray = PackedByteArray()

var _neighbors: Array[PackedInt32Array] = []


func _init(board_width: int, board_height: int) -> void:
	assert(board_width > 0 and board_height > 0)
	width = board_width
	height = board_height
	var count: int = width * height
	states.resize(count)
	contents.resize(count)
	numbers.resize(count)
	_neighbors.resize(count)
	for idx: int in range(count):
		_neighbors[idx] = _compute_neighbors(idx)


func cell_count() -> int:
	return width * height


func index(x: int, y: int) -> int:
	return y * width + x


func coords(idx: int) -> Vector2i:
	return Vector2i(idx % width, idx / width)


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func neighbor_indices(idx: int) -> PackedInt32Array:
	return _neighbors[idx]


func state(idx: int) -> TileState:
	return TileState.values()[states[idx]]


func is_danger(idx: int) -> bool:
	return contents[idx] == TileContent.DANGER


func _compute_neighbors(idx: int) -> PackedInt32Array:
	var cell: Vector2i = coords(idx)
	var result: PackedInt32Array = PackedInt32Array()
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx: int = cell.x + dx
			var ny: int = cell.y + dy
			if in_bounds(nx, ny):
				result.append(index(nx, ny))
	return result
