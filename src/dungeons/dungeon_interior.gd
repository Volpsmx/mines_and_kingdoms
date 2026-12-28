class_name DungeonInterior
extends RefCounted
## Interior generado de una mazmorra (Fase 5, datos puros): suelo y
## muros, salas, entrada, cofres, trampas y enemigos persistentes
## entre expediciones. Lo genera DungeonGenerator por semilla
## derivada; la expedición por tick vive en SettlementSim. Espejo de
## progression_reference.DungeonInterior.

var width: int
var height: int
var dungeon_type: StringName
var level: int
var seed_value: int
var floor_cells: PackedByteArray
var rooms: Array = []  # Rect2i por sala
var entrance_cell: int = -1
var guardian_cell: int = -1
var guardian_enemy_id: int = -1
var chests: Dictionary = {}  # chest_id -> DungeonChest
var traps: Dictionary = {}  # trap_id -> DungeonTrap
var enemies: Dictionary = {}  # enemy_id -> DungeonEnemy
var explored: PackedByteArray
var visible: PackedByteArray
var generation_attempts: int = 1
var repairs: int = 0
var next_enemy_id: int = 1


func _init(p_width: int, p_height: int, p_dungeon_type: StringName,
		p_level: int, p_seed: int) -> void:
	width = p_width
	height = p_height
	dungeon_type = p_dungeon_type
	level = p_level
	seed_value = p_seed
	floor_cells = PackedByteArray()
	floor_cells.resize(width * height)
	explored = PackedByteArray()
	explored.resize(width * height)
	visible = PackedByteArray()
	visible.resize(width * height)


func index(x: int, y: int) -> int:
	return y * width + x


func coords(idx: int) -> Vector2i:
	return Vector2i(idx % width, idx / width)


func is_floor(idx: int) -> bool:
	return idx >= 0 and idx < width * height and floor_cells[idx] == 1


func alive_enemies() -> Array:
	var result: Array = []
	var ids: Array = enemies.keys()
	ids.sort()
	for enemy_id in ids:
		var enemy: DungeonEnemy = enemies[enemy_id]
		if enemy.alive:
			result.append(enemy)
	return result


func guardian() -> DungeonEnemy:
	return enemies.get(guardian_enemy_id, null)


func trap_at(cell: int) -> DungeonTrap:
	for trap_id in traps.keys():
		var trap: DungeonTrap = traps[trap_id]
		if trap.cell == cell and trap.active:
			return trap
	return null


## Trampas activas en las 8 adyacentes (conteo exacto, espejo del
## número del buscaminas pero solo interior).
func trap_number(cell: int) -> int:
	var at: Vector2i = coords(cell)
	var count: int = 0
	for trap_id in traps.keys():
		var trap: DungeonTrap = traps[trap_id]
		if not trap.active:
			continue
		var trap_at_coords: Vector2i = coords(trap.cell)
		if maxi(absi(trap_at_coords.x - at.x),
				absi(trap_at_coords.y - at.y)) == 1:
			count += 1
	return count


## BFS de suelo alcanzable desde la entrada (garantía del generador).
func reachable_from_entrance() -> Dictionary:
	var seen: Dictionary = {}
	if not is_floor(entrance_cell):
		return seen
	var queue: Array[int] = [entrance_cell]
	seen[entrance_cell] = true
	var head: int = 0
	while head < queue.size():
		var cell: int = queue[head]
		head += 1
		var at: Vector2i = coords(cell)
		var offsets: Array[Vector2i] = [Vector2i(0, -1),
				Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for offset: Vector2i in offsets:
			var nx: int = at.x + offset.x
			var ny: int = at.y + offset.y
			if nx < 0 or nx >= width or ny < 0 or ny >= height:
				continue
			var idx: int = index(nx, ny)
			if floor_cells[idx] == 1 and not seen.has(idx):
				seen[idx] = true
				queue.append(idx)
	return seen
