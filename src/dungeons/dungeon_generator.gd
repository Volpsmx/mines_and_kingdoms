class_name DungeonGenerator
extends RefCounted
## Generación determinista del interior de mazmorra (Fase 5, puro).
## Rejilla (18+2*nivel) x (14+2*nivel); salas rectangulares no
## solapadas (con 1 de separación) unidas por pasillos en L entre
## centros ordenados por (x, y); entrada = centro de la sala más
## cercana a (0,0), guardián = sala más lejana de la entrada.
## Cofres 2+nivel/2, trampas 4+2*nivel, enemigos 3+2*nivel del pool
## del tipo, colocados sobre suelo barajado con distancias mínimas a
## la entrada y relajación determinista. Garantía BFS: si algún suelo
## no es alcanzable desde la entrada se talla un pasillo en L
## (horizontal primero) hasta la primera celda inalcanzable en orden
## de índice y se repite (repairs cuenta las tallas). Si una
## generación no logra 4 salas se reintenta con semilla derivada
## (seed + intento*0x9E3779B9) hasta 20 veces. El consumo de RNG es
## idéntico al espejo Python (progression_reference): salas,
## pasillos, barajado de suelo y colocación cofres->trampas->enemigos.


static func generate(seed_value: int, dungeon_type: StringName,
		level: int) -> DungeonInterior:
	var interior: DungeonInterior = null
	for attempt: int in range(20):
		var attempt_seed: int = (seed_value
				+ attempt * 0x9E3779B9) & 0xFFFFFFFF
		interior = _generate_once(attempt_seed, dungeon_type, level)
		interior.generation_attempts = attempt + 1
		if interior.rooms.size() >= 4:
			break
	return interior


static func _generate_once(seed_value: int,
		dungeon_type: StringName, level: int) -> DungeonInterior:
	var width: int = 18 + 2 * level
	var height: int = 14 + 2 * level
	var interior: DungeonInterior = DungeonInterior.new(width, height,
			dungeon_type, level, seed_value)
	var rng: SeededRng = SeededRng.new(seed_value)
	var target_rooms: int = 5 + level
	var rooms: Array = []
	for attempt: int in range(200):
		if rooms.size() >= target_rooms:
			break
		var room_w: int = 3 + rng.randbelow(4)
		var room_h: int = 3 + rng.randbelow(3)
		var room_x: int = 1 + rng.randbelow(width - room_w - 1)
		var room_y: int = 1 + rng.randbelow(height - room_h - 1)
		var room: Rect2i = Rect2i(room_x, room_y, room_w, room_h)
		var overlaps: bool = false
		for other in rooms:
			if _rooms_overlap(room, other):
				overlaps = true
				break
		if overlaps:
			continue
		rooms.append(room)
	interior.rooms = rooms
	for room in rooms:
		_carve_room(interior, room)
	var centers: Array[int] = []
	for room in rooms:
		var rect: Rect2i = room
		centers.append(interior.index(rect.position.x + rect.size.x / 2,
				rect.position.y + rect.size.y / 2))
	var entrance_room: int = 0
	var best_entrance_key: int = -1
	for i: int in range(rooms.size()):
		var key: int = absi(centers[i] % width) + absi(centers[i] / width)
		if best_entrance_key < 0 or key < best_entrance_key:
			best_entrance_key = key
			entrance_room = i
	interior.entrance_cell = centers[entrance_room]
	var entrance_at: Vector2i = interior.coords(interior.entrance_cell)
	var guardian_room: int = 0
	var best_guardian_key: int = -1
	for i: int in range(rooms.size()):
		var key: int = absi(centers[i] % width - entrance_at.x) \
				+ absi(centers[i] / width - entrance_at.y)
		if key > best_guardian_key:
			best_guardian_key = key
			guardian_room = i
	interior.guardian_cell = centers[guardian_room]
	var ordered: Array[int] = centers.duplicate()
	ordered.sort_custom(func(a: int, b: int) -> bool:
		if a % width != b % width:
			return a % width < b % width
		if a / width != b / width:
			return a / width < b / width
		return a < b)
	for i: int in range(ordered.size() - 1):
		_carve_corridor(interior, ordered[i], ordered[i + 1],
				rng.randbelow(2) == 0)
	var shuffled: PackedInt32Array = PackedInt32Array()
	for idx: int in range(width * height):
		if interior.floor_cells[idx] == 1:
			shuffled.append(idx)
	rng.shuffle_ints(shuffled)
	var used: Dictionary = {interior.entrance_cell: true,
			interior.guardian_cell: true}
	var entrance_room_cells: Dictionary = {}
	var entrance_rect: Rect2i = rooms[entrance_room]
	for cy: int in range(entrance_rect.position.y,
			entrance_rect.position.y + entrance_rect.size.y):
		for cx: int in range(entrance_rect.position.x,
				entrance_rect.position.x + entrance_rect.size.x):
			entrance_room_cells[interior.index(cx, cy)] = true
	var chest_count: int = 2 + level / 2
	var chest_cells: Array[int] = _place(interior, shuffled, used,
			entrance_room_cells, chest_count, 3, true)
	for i: int in range(chest_cells.size()):
		interior.chests[i + 1] = DungeonChest.new(i + 1, chest_cells[i])
		used[chest_cells[i]] = true
	var trap_count: int = 4 + 2 * level
	var trap_cells: Array[int] = _place(interior, shuffled, used,
			entrance_room_cells, trap_count, 2, false)
	for i: int in range(trap_cells.size()):
		interior.traps[i + 1] = DungeonTrap.new(i + 1, trap_cells[i],
				DungeonCatalog.TRAP_ORDER[
						i % DungeonCatalog.TRAP_ORDER.size()])
		used[trap_cells[i]] = true
	var enemy_count: int = 3 + 2 * level
	var pool: Array = DungeonCatalog.get_entry(
			dungeon_type).get("enemy_pool", [])
	var enemy_cells: Array[int] = _place(interior, shuffled, used,
			entrance_room_cells, enemy_count, 4, true)
	for i: int in range(enemy_cells.size()):
		var type_id: StringName = StringName(pool[i % pool.size()])
		var enemy: DungeonEnemy = DungeonEnemy.new(
				interior.next_enemy_id, type_id, enemy_cells[i], width,
				DungeonCatalog.scaled_enemy_stats(type_id, level),
				false, interior.guardian_cell)
		interior.enemies[enemy.enemy_id] = enemy
		interior.next_enemy_id += 1
		used[enemy_cells[i]] = true
	var guardian_id: StringName = StringName(DungeonCatalog.get_entry(
			dungeon_type).get("guardian_id", &""))
	var guardian: DungeonEnemy = DungeonEnemy.new(
			interior.next_enemy_id, guardian_id,
			interior.guardian_cell, width,
			DungeonCatalog.scaled_guardian_stats(guardian_id, level),
			true, interior.guardian_cell)
	interior.enemies[guardian.enemy_id] = guardian
	interior.guardian_enemy_id = guardian.enemy_id
	interior.next_enemy_id += 1
	_repair_reachability(interior)
	return interior


static func _place(interior: DungeonInterior,
		shuffled: PackedInt32Array, used: Dictionary,
		entrance_room_cells: Dictionary, count: int,
		min_entrance_dist: int,
		avoid_entrance_room: bool) -> Array[int]:
	var chosen: Array[int] = []
	for relax: int in range(2):
		for cell: int in shuffled:
			if chosen.size() >= count:
				return chosen
			if used.has(cell) or chosen.has(cell):
				continue
			if relax == 0:
				if _chebyshev(interior, cell,
						interior.entrance_cell) < min_entrance_dist:
					continue
				if avoid_entrance_room \
						and entrance_room_cells.has(cell):
					continue
			chosen.append(cell)
	return chosen


static func _chebyshev(interior: DungeonInterior, a: int,
		b: int) -> int:
	return maxi(absi(a % interior.width - b % interior.width),
			absi(a / interior.width - b / interior.width))


static func _carve_room(interior: DungeonInterior,
		room: Rect2i) -> void:
	for cy: int in range(room.position.y,
			room.position.y + room.size.y):
		for cx: int in range(room.position.x,
				room.position.x + room.size.x):
			interior.floor_cells[interior.index(cx, cy)] = 1


static func _carve_corridor(interior: DungeonInterior, a: int,
		b: int, horizontal_first: bool) -> void:
	var start: Vector2i = interior.coords(a)
	var goal: Vector2i = interior.coords(b)
	var x: int = start.x
	var y: int = start.y
	interior.floor_cells[interior.index(x, y)] = 1
	if horizontal_first:
		while x != goal.x:
			x += 1 if goal.x > x else -1
			interior.floor_cells[interior.index(x, y)] = 1
		while y != goal.y:
			y += 1 if goal.y > y else -1
			interior.floor_cells[interior.index(x, y)] = 1
	else:
		while y != goal.y:
			y += 1 if goal.y > y else -1
			interior.floor_cells[interior.index(x, y)] = 1
		while x != goal.x:
			x += 1 if goal.x > x else -1
			interior.floor_cells[interior.index(x, y)] = 1


static func _rooms_overlap(a: Rect2i, b: Rect2i) -> bool:
	return not (a.position.x + a.size.x + 1 <= b.position.x
			or b.position.x + b.size.x + 1 <= a.position.x
			or a.position.y + a.size.y + 1 <= b.position.y
			or b.position.y + b.size.y + 1 <= a.position.y)


## Garantía BFS: talla pasillos en L deterministas hasta que todo el
## suelo (cofres y guardián incluidos) sea alcanzable desde la
## entrada.
static func _repair_reachability(interior: DungeonInterior) -> void:
	for round_index: int in range(interior.width * interior.height):
		var reachable: Dictionary = interior.reachable_from_entrance()
		var first_unreachable: int = -1
		for idx: int in range(interior.width * interior.height):
			if interior.floor_cells[idx] == 1 \
					and not reachable.has(idx):
				first_unreachable = idx
				break
		if first_unreachable < 0:
			return
		_carve_corridor(interior, interior.entrance_cell,
				first_unreachable, true)
		interior.repairs += 1
