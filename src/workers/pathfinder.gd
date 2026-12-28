class_name Pathfinder
extends RefCounted
## Pathfinding A* puro y determinista (módulo workers).
##
## Movimiento en 4 direcciones. Coste de entrar por bioma: pradera 10,
## bosque 12, montaña 18, nieve 14, desierto 14, pantano 16, costa 10,
## río 20. Agua y casillas bloqueadas son intransitables.
##
## Transitable para un trabajador: descubierta Y revelada (REVEALED) Y
## no bloqueada Y sin edificio encima. Una casilla con depósito
## revelada sí es transitable; marcada u oculta, no. La casilla
## inicial del trabajador siempre se considera transitable aunque
## contenga un edificio (para poder salir de dentro).
##
## Fase 5, pathfinding por facción: gate_cells es el conjunto de
## casillas con puerta de muralla construida; para el jugador son
## transitables aunque estén OCCUPIED. Para enemigos/fauna se pasa
## gate_cells vacío y la puerta bloquea como la muralla. En obra la
## puerta no está en el conjunto y bloquea a todos.
##
## A* determinista: heurística Manhattan*10 hasta el destino más
## cercano, desempate en la cola por (f, h, índice), vecinos explorados
## en orden fijo norte, este, sur, oeste. El coste de una ruta es la
## suma de costes de entrar a cada casilla del camino (la de partida no
## cuenta). "Adyacente" sin calificar son las 4 ortogonales; solo la
## mina usa las 8 (adjacent_cells8).

## Coste de entrar indexado por WorldData.Biome:
## PLAINS, FOREST, MOUNTAIN, SNOW, DESERT, SWAMP, WATER, COAST, RIVER.
const BIOME_ENTER_COSTS: Array[int] = [10, 12, 18, 14, 14, 16, -1, 10, 20]


## building_cells: Dictionary usado como conjunto de casillas con
## edificio (las claves son los índices; el valor no importa).
static func is_transitable(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		idx: int, gate_cells: Dictionary = {}) -> bool:
	if idx < 0 or idx >= world.cell_count():
		return false
	if building_cells.has(idx) and not gate_cells.has(idx):
		return false
	if world.blocked[idx] == 1:
		return false
	if world.biomes[idx] == WorldData.Biome.WATER:
		return false
	if not registry.is_discovered(idx):
		return false
	if gate_cells.has(idx):
		return true
	return grid.states[idx] == GridData.TileState.REVEALED


static func enter_cost(world: WorldData, idx: int) -> int:
	return BIOME_ENTER_COSTS[world.biomes[idx]]


## Las 4 casillas vecinas ortogonales en orden de índice ascendente
## (norte, oeste, este, sur). Es la adyacencia por defecto: trabajar,
## entregar, spawn, salir de un edificio, blocks_path.
static func adjacent_cells(world: WorldData, idx: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var cell: Vector2i = world.coords(idx)
	if cell.y > 0:
		result.append(idx - world.width)
	if cell.x > 0:
		result.append(idx - 1)
	if cell.x < world.width - 1:
		result.append(idx + 1)
	if cell.y < world.height - 1:
		result.append(idx + world.width)
	return result


## Las 8 casillas vecinas en orden de índice ascendente. Solo para la
## mina (terreno y hierro adyacente), como dice la spec.
static func adjacent_cells8(world: WorldData, idx: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var cell: Vector2i = world.coords(idx)
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var nx: int = cell.x + dx
			var ny: int = cell.y + dy
			if world.in_bounds(nx, ny):
				result.append(world.index(nx, ny))
	return result


## Busca ruta de start a goal. Devuelve
## {"path": PackedInt32Array sin start y con destino, "cost": int};
## sin ruta, path vacío y cost -1. Si goal no es transitable y
## goal_adjacent_ok, el destino es la casilla adyacente (4) transitable
## de menor coste total (desempate: menor índice); si goal es
## transitable se va a goal aunque goal_adjacent_ok sea true.
static func find_path(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		start: int, goal: int, goal_adjacent_ok: bool,
		gate_cells: Dictionary = {}) -> Dictionary:
	var no_path: Dictionary = {"path": PackedInt32Array(), "cost": -1}
	var count: int = world.cell_count()
	if start < 0 or start >= count or goal < 0 or goal >= count:
		return no_path
	var goals: PackedInt32Array = PackedInt32Array()
	if is_transitable(world, grid, registry, building_cells, goal,
			gate_cells):
		goals.append(goal)
	elif goal_adjacent_ok:
		for neighbor: int in adjacent_cells(world, goal):
			if is_transitable(world, grid, registry, building_cells,
					neighbor, gate_cells):
				goals.append(neighbor)
		if goals.has(start) or start == goal:
			return {"path": PackedInt32Array(), "cost": 0}
		if goals.is_empty():
			return no_path
	elif start == goal:
		return {"path": PackedInt32Array(), "cost": 0}
	else:
		return no_path
	if goals.has(start):
		return {"path": PackedInt32Array(), "cost": 0}
	var search: Dictionary = _run_search(world, grid, registry,
			building_cells, start, goals, true, gate_cells)
	var dest: int = int(search["dest"])
	if dest < 0:
		return no_path
	var dist: PackedInt32Array = search["dist"]
	var came_from: PackedInt32Array = search["came_from"]
	var reversed_path: PackedInt32Array = PackedInt32Array()
	var current: int = dest
	while current != start and current >= 0:
		reversed_path.append(current)
		current = came_from[current]
	var path: PackedInt32Array = PackedInt32Array()
	for i: int in range(reversed_path.size() - 1, -1, -1):
		path.append(reversed_path[i])
	return {"path": path, "cost": dist[dest]}


## Coste óptimo desde start a cada casilla (Dijkstra completo), -1 si
## inalcanzable. Para elegir el depósito alcanzable más barato sin
## lanzar un A* por depósito.
static func compute_costs(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		start: int, gate_cells: Dictionary = {}) -> PackedInt32Array:
	var search: Dictionary = _run_search(world, grid, registry,
			building_cells, start, PackedInt32Array(), false, gate_cells)
	var dist: PackedInt32Array = search["dist"]
	return dist


## BFS multifuente sobre casillas transitables (4 direcciones).
## extra_blocked se trata como bloqueada además de building_cells
## (la casilla candidata del validador). Devuelve PackedByteArray con
## 1 en las casillas alcanzables.
static func reachable_from(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		starts: PackedInt32Array, extra_blocked: int = -1,
		gate_cells: Dictionary = {}) -> PackedByteArray:
	var reachable: PackedByteArray = PackedByteArray()
	reachable.resize(world.cell_count())
	var queue: PackedInt32Array = PackedInt32Array()
	for start: int in starts:
		if start == extra_blocked:
			continue
		if not is_transitable(world, grid, registry, building_cells, start,
				gate_cells):
			continue
		if reachable[start] == 1:
			continue
		reachable[start] = 1
		queue.append(start)
	var head: int = 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		for neighbor: int in _neighbors4(world, current):
			if neighbor == extra_blocked or reachable[neighbor] == 1:
				continue
			if not is_transitable(world, grid, registry, building_cells,
					neighbor, gate_cells):
				continue
			reachable[neighbor] = 1
			queue.append(neighbor)
	return reachable


## Vecinos ortogonales en orden fijo: norte, este, sur, oeste.
static func _neighbors4(world: WorldData, idx: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var cell: Vector2i = world.coords(idx)
	if cell.y > 0:
		result.append(idx - world.width)
	if cell.x < world.width - 1:
		result.append(idx + 1)
	if cell.y < world.height - 1:
		result.append(idx + world.width)
	if cell.x > 0:
		result.append(idx - 1)
	return result


## Núcleo de búsqueda compartido. Con use_heuristic es el A* de la spec
## (h = Manhattan*10 hasta el destino más cercano; se para al extraer
## el primer destino de la cola, como el espejo). Sin heurística es
## Dijkstra completo para compute_costs (goals vacío).
## Devuelve {"dist", "came_from", "dest"}; dest es el destino alcanzado
## o -1.
static func _run_search(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		start: int, goals: PackedInt32Array,
		use_heuristic: bool, gate_cells: Dictionary = {}) -> Dictionary:
	# Fase 7: bucle interno con referencias locales, vecinos y
	# transitable en línea y coordenadas de destino precalculadas.
	# Misma semántica exacta que el espejo Python optimizado:
	# vecinos N/E/S/O, desempate (f, h, índice), solo mejora
	# estricta reescribe el padre.
	var count: int = world.cell_count()
	var dist: PackedInt32Array = PackedInt32Array()
	dist.resize(count)
	dist.fill(-1)
	var came_from: PackedInt32Array = PackedInt32Array()
	came_from.resize(count)
	came_from.fill(-1)
	var result: Dictionary = {"dist": dist, "came_from": came_from,
			"dest": -1}
	if start < 0 or start >= count:
		return result
	var goal_set: Dictionary = {}
	var goal_xs: PackedInt32Array = PackedInt32Array()
	var goal_ys: PackedInt32Array = PackedInt32Array()
	for goal: int in goals:
		goal_set[goal] = true
		goal_xs.append(goal % world.width)
		goal_ys.append(goal / world.width)
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(count)
	var heap_f: PackedInt32Array = PackedInt32Array()
	var heap_h: PackedInt32Array = PackedInt32Array()
	var heap_idx: PackedInt32Array = PackedInt32Array()
	var width: int = world.width
	var height: int = world.height
	var biomes: PackedByteArray = world.biomes
	var blocked: PackedByteArray = world.blocked
	var states: PackedByteArray = grid.states
	var discovered: PackedByteArray = registry.discovered
	var revealed: int = GridData.TileState.REVEALED
	var water: int = WorldData.Biome.WATER
	dist[start] = 0
	var start_h: int = _heuristic(world, start, goals, use_heuristic)
	_heap_push(heap_f, heap_h, heap_idx, start_h, start_h, start)
	var dest: int = -1
	while heap_idx.size() > 0:
		var popped: PackedInt32Array = _heap_pop(heap_f, heap_h, heap_idx)
		var current: int = popped[2]
		if closed[current] == 1:
			continue
		closed[current] = 1
		if goal_set.has(current):
			dest = current
			break
		var cx: int = current % width
		var cy: int = current / width
		var current_dist: int = dist[current]
		for direction: int in range(4):
			var neighbor: int = -1
			if direction == 0 and cy > 0:
				neighbor = current - width
			elif direction == 1 and cx < width - 1:
				neighbor = current + 1
			elif direction == 2 and cy < height - 1:
				neighbor = current + width
			elif direction == 3 and cx > 0:
				neighbor = current - 1
			if neighbor < 0 or closed[neighbor] == 1:
				continue
			# La casilla inicial siempre es transitable (salir de un
			# edificio); el resto debe serlo de verdad, con la misma
			# lógica de is_transitable en línea.
			if neighbor != start:
				if building_cells.has(neighbor) \
						and not gate_cells.has(neighbor):
					continue
				if blocked[neighbor] == 1:
					continue
				if biomes[neighbor] == water:
					continue
				if discovered[neighbor] == 0:
					continue
				if not gate_cells.has(neighbor) \
						and states[neighbor] != revealed:
					continue
			var step_cost: int = BIOME_ENTER_COSTS[biomes[neighbor]]
			if step_cost < 0:
				continue
			var new_cost: int = current_dist + step_cost
			# Solo mejora estricta: el primer camino óptimo encontrado
			# en el orden determinista de exploración se conserva.
			if dist[neighbor] >= 0 and new_cost >= dist[neighbor]:
				continue
			dist[neighbor] = new_cost
			came_from[neighbor] = current
			var h: int = 0
			if use_heuristic and not goals.is_empty():
				var nx: int = neighbor % width
				var ny: int = neighbor / width
				var best: int = -1
				for gi: int in range(goal_xs.size()):
					var manhattan: int = absi(nx - goal_xs[gi]) \
							+ absi(ny - goal_ys[gi])
					if best < 0 or manhattan < best:
						best = manhattan
				h = best * 10
			_heap_push(heap_f, heap_h, heap_idx, new_cost + h, h, neighbor)
	result["dist"] = dist
	result["came_from"] = came_from
	result["dest"] = dest
	return result


static func _heuristic(world: WorldData, idx: int,
		goals: PackedInt32Array, use_heuristic: bool) -> int:
	if not use_heuristic or goals.is_empty():
		return 0
	var cell: Vector2i = world.coords(idx)
	var best: int = -1
	for goal: int in goals:
		var goal_cell: Vector2i = world.coords(goal)
		var manhattan: int = absi(cell.x - goal_cell.x) \
				+ absi(cell.y - goal_cell.y)
		if best < 0 or manhattan < best:
			best = manhattan
	return best * 10


## Orden total de la cola: (f, h, índice), todo ascendente.
static func _heap_less(heap_f: PackedInt32Array, heap_h: PackedInt32Array,
		heap_idx: PackedInt32Array, a: int, b: int) -> bool:
	if heap_f[a] != heap_f[b]:
		return heap_f[a] < heap_f[b]
	if heap_h[a] != heap_h[b]:
		return heap_h[a] < heap_h[b]
	return heap_idx[a] < heap_idx[b]


static func _heap_swap(heap_f: PackedInt32Array, heap_h: PackedInt32Array,
		heap_idx: PackedInt32Array, a: int, b: int) -> void:
	var tmp_f: int = heap_f[a]
	heap_f[a] = heap_f[b]
	heap_f[b] = tmp_f
	var tmp_h: int = heap_h[a]
	heap_h[a] = heap_h[b]
	heap_h[b] = tmp_h
	var tmp_idx: int = heap_idx[a]
	heap_idx[a] = heap_idx[b]
	heap_idx[b] = tmp_idx


static func _heap_push(heap_f: PackedInt32Array, heap_h: PackedInt32Array,
		heap_idx: PackedInt32Array, f: int, h: int, idx: int) -> void:
	heap_f.append(f)
	heap_h.append(h)
	heap_idx.append(idx)
	var child: int = heap_idx.size() - 1
	while child > 0:
		var parent: int = (child - 1) / 2
		if not _heap_less(heap_f, heap_h, heap_idx, child, parent):
			break
		_heap_swap(heap_f, heap_h, heap_idx, child, parent)
		child = parent


## Extrae la entrada menor; devuelve [f, h, índice].
static func _heap_pop(heap_f: PackedInt32Array, heap_h: PackedInt32Array,
		heap_idx: PackedInt32Array) -> PackedInt32Array:
	var top: PackedInt32Array = PackedInt32Array(
			[heap_f[0], heap_h[0], heap_idx[0]])
	var last: int = heap_idx.size() - 1
	heap_f[0] = heap_f[last]
	heap_h[0] = heap_h[last]
	heap_idx[0] = heap_idx[last]
	heap_f.resize(last)
	heap_h.resize(last)
	heap_idx.resize(last)
	var parent: int = 0
	while true:
		var left: int = parent * 2 + 1
		var right: int = left + 1
		var smallest: int = parent
		if left < heap_idx.size() and _heap_less(heap_f, heap_h, heap_idx,
				left, smallest):
			smallest = left
		if right < heap_idx.size() and _heap_less(heap_f, heap_h, heap_idx,
				right, smallest):
			smallest = right
		if smallest == parent:
			break
		_heap_swap(heap_f, heap_h, heap_idx, parent, smallest)
		parent = smallest
	return top
