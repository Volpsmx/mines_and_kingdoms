class_name WorldGenerator
extends RefCounted
## Generación procedural del mundo por semilla (módulo generation,
## lógica pura sin nodos). Espejo exacto de tests/reference
## (world_reference.generate_world y auxiliares).
##
## Pipeline determinista: elevación/humedad/temperatura por ruido de
## valor fractal con semilla -> clasificación de biomas -> ríos por
## descenso -> sellado de bolsas aisladas -> depósitos de recursos ->
## zona inicial con básicos garantizados. Garantías con regeneración
## por semilla derivada: fracción jugable y de agua en rango y zona
## inicial válida; todo lo jugable queda en una sola componente
## conexa, alcanzable desde el campamento.

const MASK32: int = 0xFFFFFFFF
const SEA_LEVEL: float = 0.335
const COAST_BAND: float = 0.03
const MOUNTAIN_ELEVATION: float = 0.68
const PEAK_ELEVATION: float = 0.845
const SNOW_TEMPERATURE: float = 0.20
const DESERT_TEMPERATURE: float = 0.55
const DESERT_MOISTURE: float = 0.40
const SWAMP_MOISTURE: float = 0.66
const FOREST_MOISTURE: float = 0.50
const MIN_PLAYABLE_FRACTION: float = 0.55
const MAX_WATER_FRACTION: float = 0.40
const MAX_WORLD_ATTEMPTS: int = 100
const START_DANGER_RADIUS: int = 2
const START_RESOURCE_RADIUS: int = 6


## Tabla de depósitos por bioma: [recurso, probabilidad/10000, base,
## rango]. Un solo dado 0..9999 por casilla elegible; gana el primer
## tramo acumulado que lo contiene: máximo un depósito por casilla.
static func _resource_table() -> Dictionary:
	return {
		WorldData.Biome.PLAINS: [
			[WorldData.ResourceType.FOOD, 600, 30, 60],
			[WorldData.ResourceType.WOOD, 150, 30, 60],
		],
		WorldData.Biome.FOREST: [
			[WorldData.ResourceType.WOOD, 1800, 40, 80],
			[WorldData.ResourceType.FOOD, 300, 20, 40],
		],
		WorldData.Biome.MOUNTAIN: [
			[WorldData.ResourceType.STONE, 1600, 50, 90],
			[WorldData.ResourceType.IRON, 700, 30, 60],
			[WorldData.ResourceType.GOLD, 120, 20, 40],
			[WorldData.ResourceType.CRYSTAL, 50, 5, 15],
		],
		WorldData.Biome.SNOW: [
			[WorldData.ResourceType.STONE, 600, 40, 80],
			[WorldData.ResourceType.IRON, 300, 25, 50],
			[WorldData.ResourceType.CRYSTAL, 80, 5, 15],
		],
		WorldData.Biome.DESERT: [
			[WorldData.ResourceType.STONE, 500, 40, 80],
			[WorldData.ResourceType.GOLD, 150, 20, 40],
			[WorldData.ResourceType.CRYSTAL, 40, 5, 15],
		],
		WorldData.Biome.SWAMP: [
			[WorldData.ResourceType.WOOD, 600, 30, 60],
			[WorldData.ResourceType.FOOD, 400, 20, 40],
			[WorldData.ResourceType.CRYSTAL, 60, 5, 15],
		],
		WorldData.Biome.WATER: [],
		WorldData.Biome.COAST: [
			[WorldData.ResourceType.FOOD, 1000, 30, 50],
		],
		WorldData.Biome.RIVER: [
			[WorldData.ResourceType.FOOD, 800, 25, 45],
		],
	}


## Recursos básicos garantizados cerca del inicio:
## [recurso, biomas válidos para forzar, cantidad forzada].
static func _basic_resources() -> Array:
	return [
		[WorldData.ResourceType.WOOD,
			[WorldData.Biome.FOREST, WorldData.Biome.PLAINS,
				WorldData.Biome.SWAMP], 40],
		[WorldData.ResourceType.FOOD,
			[WorldData.Biome.PLAINS, WorldData.Biome.COAST,
				WorldData.Biome.FOREST, WorldData.Biome.RIVER], 30],
		[WorldData.ResourceType.STONE,
			[WorldData.Biome.MOUNTAIN, WorldData.Biome.PLAINS,
				WorldData.Biome.FOREST, WorldData.Biome.DESERT], 50],
	]


## True si madera, alimentos y piedra están a radio
## START_RESOURCE_RADIUS del campamento. Es una garantía de
## aceptación: _force_basic_resources busca a radio 8 y podría no
## encontrar candidato, así que generate_world verifica y regenera.
static func _has_basic_resources(world: WorldData) -> bool:
	if world.start_cell < 0:
		return false
	var start: Vector2i = world.coords(world.start_cell)
	var radius: int = START_RESOURCE_RADIUS
	for basic: Array in _basic_resources():
		var basic_type: int = int(basic[0])
		var found: bool = false
		for ny: int in range(maxi(0, start.y - radius),
				mini(world.height, start.y + radius + 1)):
			for nx: int in range(maxi(0, start.x - radius),
					mini(world.width, start.x + radius + 1)):
				if world.resources[world.index(nx, ny)] == basic_type:
					found = true
		if not found:
			return false
	return true


## Mundo reproducible con garantías, o null si agota los intentos.
## Intento k usa SeededRng.derive_attempt_seed(seed, k); el intento 0
## es la semilla tal cual.
## bias: sesgo de bioma de campaña en miliunidades
## {elevation, moisture, temperature}; {} = mundo libre de siempre.
static func generate_world(
		board_width: int, board_height: int, seed_value: int,
		bias: Dictionary = {}) -> WorldData:
	var count: int = board_width * board_height
	for attempt: int in range(MAX_WORLD_ATTEMPTS):
		var effective: int = SeededRng.derive_attempt_seed(
				seed_value, attempt)
		var world: WorldData = _generate_world_once(
				board_width, board_height, effective, bias)
		var water: int = 0
		for biome_value: int in world.biomes:
			if biome_value == WorldData.Biome.WATER:
				water += 1
		if world.start_cell >= 0 \
				and _has_basic_resources(world) \
				and float(world.playable_count) / float(count) \
					>= MIN_PLAYABLE_FRACTION \
				and float(water) / float(count) <= MAX_WATER_FRACTION:
			world.generation_attempts = attempt + 1
			return world
	return null


static func _generate_world_once(
		board_width: int, board_height: int, seed_value: int,
		bias: Dictionary = {}) -> WorldData:
	var bias_elevation: float = float(bias.get("elevation", 0)) / 1000.0
	var bias_moisture: float = float(bias.get("moisture", 0)) / 1000.0
	var bias_temperature: float = float(
			bias.get("temperature", 0)) / 1000.0
	var world: WorldData = WorldData.new(
			board_width, board_height, seed_value)
	var scale: float = float(maxi(board_width, board_height)) / 3.2
	for y: int in range(board_height):
		for x: int in range(board_width):
			var idx: int = world.index(x, y)
			var elevation: float = ValueNoise.fbm(
					float(x) / scale, float(y) / scale, seed_value)
			var nx: float = float(x) / float(board_width - 1) \
					if board_width > 1 else 0.5
			var ny: float = float(y) / float(board_height - 1) \
					if board_height > 1 else 0.5
			var edge: float = maxf(absf(nx - 0.5), absf(ny - 0.5)) * 2.0
			var falloff: float = 0.0
			if edge > 0.62:
				var t: float = edge - 0.62
				falloff = t * t * 0.60
			elevation = 0.5 + (elevation - 0.5) * 1.38 - falloff \
					+ bias_elevation
			world.elevation[idx] = clampf(elevation, 0.0, 1.0)
			var moisture: float = ValueNoise.fbm(
					float(x) / scale, float(y) / scale,
					(seed_value ^ 0x51AB3C9D) & MASK32)
			world.moisture[idx] = clampf(
					0.5 + (moisture - 0.5) * 1.35 + bias_moisture,
					0.0, 1.0)
			var latitude: float = 1.0 - absf(ny - 0.5) * 1.25
			var lapse: float = maxf(
					0.0, world.elevation[idx] - SEA_LEVEL) * 0.70
			var temp_noise: float = (ValueNoise.fbm(
					float(x) / (scale * 1.6), float(y) / (scale * 1.6),
					(seed_value ^ 0x77C2E1F5) & MASK32) - 0.5) * 0.35
			var temperature: float = clampf(
					latitude - lapse + temp_noise + bias_temperature,
					0.0, 1.0)
			var classified: Vector2i = _classify(
					world.elevation[idx], world.moisture[idx], temperature)
			world.biomes[idx] = classified.x
			world.blocked[idx] = classified.y
	_carve_rivers(world, seed_value)
	_seal_isolated_pockets(world)
	_place_resources(world, seed_value)
	world.start_cell = _pick_start(world)
	if world.start_cell >= 0:
		_force_basic_resources(world)
	return world


## Bioma y bloqueo (Vector2i: bioma, 1 si bloqueada) según
## elevación/humedad/temperatura. Prioridad: agua y cumbre primero
## (bloqueadas), luego costa, nieve por frío, montaña por altura,
## desierto cálido y seco, pantano húmedo y bajo, bosque húmedo y
## pradera por defecto. Nieve y desierto no quedan pegados sin banda
## intermedia de temperatura.
static func _classify(elevation: float, moisture: float,
		temperature: float) -> Vector2i:
	if elevation < SEA_LEVEL:
		return Vector2i(WorldData.Biome.WATER, 1)
	if elevation > PEAK_ELEVATION:
		var peak_biome: int = WorldData.Biome.SNOW \
				if temperature < 0.35 else WorldData.Biome.MOUNTAIN
		return Vector2i(peak_biome, 1)
	if elevation < SEA_LEVEL + COAST_BAND:
		return Vector2i(WorldData.Biome.COAST, 0)
	if temperature < SNOW_TEMPERATURE:
		return Vector2i(WorldData.Biome.SNOW, 0)
	if elevation > MOUNTAIN_ELEVATION:
		return Vector2i(WorldData.Biome.MOUNTAIN, 0)
	if temperature > DESERT_TEMPERATURE and moisture < DESERT_MOISTURE:
		return Vector2i(WorldData.Biome.DESERT, 0)
	if moisture > SWAMP_MOISTURE and elevation < SEA_LEVEL + 0.13:
		return Vector2i(WorldData.Biome.SWAMP, 0)
	if moisture > FOREST_MOISTURE:
		return Vector2i(WorldData.Biome.FOREST, 0)
	return Vector2i(WorldData.Biome.PLAINS, 0)


## Ríos por descenso más pronunciado desde fuentes altas. Cada río
## baja en 4 direcciones (tolerancia de meseta de 0.0001) hasta agua
## o borde; en una depresión sin salida la casilla se vuelve lago
## (agua bloqueada) y el río termina ahí. El cauce es bioma RIVER
## jugable y nunca contiene peligro.
static func _carve_rivers(world: WorldData, seed_value: int) -> void:
	var count: int = world.cell_count()
	var rng: SeededRng = SeededRng.new(
			SeededRng.derive_attempt_seed(seed_value, 777))
	var sources: PackedInt32Array = PackedInt32Array()
	for i: int in range(count):
		if world.elevation[i] > 0.66 \
				and world.biomes[i] != WorldData.Biome.WATER:
			sources.append(i)
	rng.shuffle_ints(sources)
	var max_rivers: int = maxi(1, count / 650)
	var chosen: Array[int] = []
	for source: int in sources:
		var source_cell: Vector2i = world.coords(source)
		var spaced: bool = true
		for other: int in chosen:
			var other_cell: Vector2i = world.coords(other)
			if absi(source_cell.x - other_cell.x) \
					+ absi(source_cell.y - other_cell.y) < 7:
				spaced = false
				break
		if spaced:
			chosen.append(source)
		if chosen.size() >= max_rivers:
			break
	var directions: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	for source: int in chosen:
		var path: Array[int] = []
		var visited: Dictionary = {}
		var current: int = source
		for step: int in range(count):
			if world.biomes[current] == WorldData.Biome.WATER:
				break
			path.append(current)
			visited[current] = true
			var cell: Vector2i = world.coords(current)
			if cell.x == 0 or cell.y == 0 \
					or cell.x == world.width - 1 \
					or cell.y == world.height - 1:
				break
			var best: int = -1
			var best_elevation: float = world.elevation[current] + 0.0001
			for direction: Vector2i in directions:
				var nx: int = cell.x + direction.x
				var ny: int = cell.y + direction.y
				if world.in_bounds(nx, ny):
					var ni: int = world.index(nx, ny)
					if not visited.has(ni) \
							and world.elevation[ni] < best_elevation:
						best_elevation = world.elevation[ni]
						best = ni
			if best < 0:
				world.biomes[current] = WorldData.Biome.WATER
				world.blocked[current] = 1
				path.pop_back()
				break
			current = best
		for idx: int in path:
			if world.biomes[idx] != WorldData.Biome.WATER:
				world.biomes[idx] = WorldData.Biome.RIVER
				world.blocked[idx] = 0
				world.river_count += 1


## Deja jugable solo la componente conexa (8 direcciones) mayor; las
## bolsas aisladas por agua/cumbres se sellan como bloqueadas. Así
## todo lo jugable es alcanzable desde el campamento.
static func _seal_isolated_pockets(world: WorldData) -> void:
	var count: int = world.cell_count()
	var component: PackedInt32Array = PackedInt32Array()
	component.resize(count)
	for i: int in range(count):
		component[i] = -1
	var components: Array[PackedInt32Array] = []
	for i: int in range(count):
		if world.blocked[i] == 1 or component[i] >= 0:
			continue
		var cid: int = components.size()
		var stack: Array[int] = [i]
		component[i] = cid
		var cells: PackedInt32Array = PackedInt32Array()
		while not stack.is_empty():
			var cell: int = stack.pop_back()
			cells.append(cell)
			var cell_coords: Vector2i = world.coords(cell)
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var nx: int = cell_coords.x + dx
					var ny: int = cell_coords.y + dy
					if world.in_bounds(nx, ny):
						var ni: int = world.index(nx, ny)
						if world.blocked[ni] == 0 and component[ni] < 0:
							component[ni] = cid
							stack.append(ni)
		components.append(cells)
	if not components.is_empty():
		var main: int = 0
		for k: int in range(1, components.size()):
			if components[k].size() > components[main].size():
				main = k
		for k: int in range(components.size()):
			if k != main:
				for idx: int in components[k]:
					world.blocked[idx] = 1
					world.sealed_count += 1
	var playable: int = 0
	for i: int in range(count):
		if world.blocked[i] == 0:
			playable += 1
	world.playable_count = playable


## Depósitos por bioma; máximo uno por casilla, nunca en bloqueadas.
static func _place_resources(world: WorldData, seed_value: int) -> void:
	var table: Dictionary = _resource_table()
	var rng: SeededRng = SeededRng.new(
			SeededRng.derive_attempt_seed(seed_value, 4242))
	for idx: int in range(world.cell_count()):
		if world.blocked[idx] == 1:
			continue
		var entries: Array = table[world.biomes[idx]]
		if entries.is_empty():
			continue
		var roll: int = rng.randbelow(10000)
		var accumulated: int = 0
		for entry: Array in entries:
			accumulated += int(entry[1])
			if roll < accumulated:
				world.resources[idx] = int(entry[0])
				world.resource_amounts[idx] = int(entry[2]) \
						+ rng.randbelow(int(entry[3]))
				break


## Mejor casilla de campamento: pradera/bosque sin depósito, con
## recursos básicos y agua/bosque cercanos y lejos del borde.
static func _pick_start(world: WorldData) -> int:
	var radius: int = START_RESOURCE_RADIUS
	var best: int = -1
	var best_score: int = -1
	for y: int in range(world.height):
		for x: int in range(world.width):
			var idx: int = world.index(x, y)
			if world.blocked[idx] == 1 \
					or world.resources[idx] \
						!= WorldData.ResourceType.NONE:
				continue
			if world.biomes[idx] != WorldData.Biome.PLAINS \
					and world.biomes[idx] != WorldData.Biome.FOREST:
				continue
			var score: int = 0
			var kinds: Dictionary = {}
			for dy: int in range(-radius, radius + 1):
				for dx: int in range(-radius, radius + 1):
					var nx: int = x + dx
					var ny: int = y + dy
					if world.in_bounds(nx, ny):
						var ni: int = world.index(nx, ny)
						if world.resources[ni] \
								!= WorldData.ResourceType.NONE:
							kinds[world.resources[ni]] = true
							score += 2
						if world.biomes[ni] == WorldData.Biome.FOREST:
							score += 1
						if world.biomes[ni] == WorldData.Biome.COAST \
								or world.biomes[ni] \
									== WorldData.Biome.RIVER:
							score += 1
			for basic: Array in _basic_resources():
				if kinds.has(int(basic[0])):
					score += 25
			var edge_distance: int = mini(mini(x, y),
					mini(world.width - 1 - x, world.height - 1 - y))
			score += mini(edge_distance, 6)
			if score > best_score:
				best_score = score
				best = idx
	return best


## Garantiza madera, alimentos y piedra a radio 6 del inicio; si
## falta alguno se coloca en la casilla válida más cercana (radio de
## búsqueda 8, desempate por índice) con cantidad base.
static func _force_basic_resources(world: WorldData) -> void:
	var start: Vector2i = world.coords(world.start_cell)
	var radius: int = START_RESOURCE_RADIUS
	for basic: Array in _basic_resources():
		var basic_type: int = int(basic[0])
		var found: bool = false
		for ny: int in range(maxi(0, start.y - radius),
				mini(world.height, start.y + radius + 1)):
			for nx: int in range(maxi(0, start.x - radius),
					mini(world.width, start.x + radius + 1)):
				if world.resources[world.index(nx, ny)] == basic_type:
					found = true
		if found:
			continue
		var valid_biomes: Array = basic[1]
		var candidates: Array[Vector2i] = []
		var search: int = radius + 2
		for ny: int in range(maxi(0, start.y - search),
				mini(world.height, start.y + search + 1)):
			for nx: int in range(maxi(0, start.x - search),
					mini(world.width, start.x + search + 1)):
				var ni: int = world.index(nx, ny)
				if ni != world.start_cell and world.blocked[ni] == 0 \
						and world.resources[ni] \
							== WorldData.ResourceType.NONE \
						and valid_biomes.has(world.biomes[ni]):
					var distance: int = maxi(
							absi(nx - start.x), absi(ny - start.y))
					candidates.append(Vector2i(distance, ni))
		if not candidates.is_empty():
			candidates.sort_custom(
					func(a: Vector2i, b: Vector2i) -> bool:
						if a.x != b.x:
							return a.x < b.x
						return a.y < b.y)
			var target: int = candidates[0].y
			world.resources[target] = basic_type
			world.resource_amounts[target] = int(basic[2])
			world.forced_basics += 1


## Casillas donde nunca va un peligro: bloqueadas, depósitos,
## río/costa y radio inicial del campamento.
static func danger_forbidden_mask(world: WorldData) -> PackedByteArray:
	var forbidden: PackedByteArray = PackedByteArray()
	forbidden.resize(world.cell_count())
	for idx: int in range(world.cell_count()):
		if world.blocked[idx] == 1 \
				or world.resources[idx] != WorldData.ResourceType.NONE \
				or world.biomes[idx] == WorldData.Biome.RIVER \
				or world.biomes[idx] == WorldData.Biome.COAST:
			forbidden[idx] = 1
	var start: Vector2i = world.coords(world.start_cell)
	var radius: int = START_DANGER_RADIUS
	for ny: int in range(maxi(0, start.y - radius),
			mini(world.height, start.y + radius + 1)):
		for nx: int in range(maxi(0, start.x - radius),
				mini(world.width, start.x + radius + 1)):
			forbidden[world.index(nx, ny)] = 1
	return forbidden
