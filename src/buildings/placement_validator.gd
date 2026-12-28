class_name PlacementValidator
extends RefCounted
## Validación de colocación de edificios (módulo buildings, lógica
## pura). No cobra ni coloca: devuelve el motivo de rechazo o &"" si la
## colocación es válida. SettlementSim.place_building cobra y crea.
##
## Orden exacto de validación y motivos (spec Fase 3):
##   unknown_building, not_buildable, out_of_bounds, not_discovered,
##   not_revealed, blocked_terrain, deposit_present, occupied,
##   invalid_terrain, missing_prereq, cannot_afford, blocks_path.
## Solo se construye sobre casilla REVEALED (segura por definición),
## descubierta, sin depósito y sin edificio.
##
## Fase 5: las puertas construidas dejan pasar al jugador en ese BFS
## y una puerta candidata también (una vez construida no encierra).
## No se construye sobre una entrada de mazmorra: ese motivo
## (dungeon_entrance) lo antepone SettlementSim.placement_reason.
##
## blocks_path: BFS sobre casillas transitables para trabajadores
## tratando la candidata como bloqueada, desde el conjunto de
## adyacentes (4) transitables al centro de mando (los trabajadores
## pueden salir por cualquiera). Deben seguir alcanzables alguna
## adyacente de cada edificio existente, cada depósito descubierto con
## cantidad > 0 y alguna adyacente de la propia obra; sin centro de
## mando o sin salidas transitables, bloquea. Es la semántica estricta
## del espejo Python, aunque un objetivo ya fuera inalcanzable antes.


static func validate(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		buildings: Array[BuildingInstance], bank: ResourceBank,
		building_id: StringName, cell_idx: int) -> StringName:
	if not BuildingCatalog.has_building(building_id):
		return &"unknown_building"
	if not BuildingCatalog.is_buildable(building_id):
		return &"not_buildable"
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return &"out_of_bounds"
	if not registry.is_discovered(cell_idx):
		return &"not_discovered"
	# not_revealed es oculta o marcada; una casilla OCCUPIED o BLOCKED
	# cae en su motivo propio (occupied / blocked_terrain) más abajo.
	if grid.states[cell_idx] == GridData.TileState.HIDDEN \
			or grid.states[cell_idx] == GridData.TileState.FLAGGED:
		return &"not_revealed"
	if world.blocked[cell_idx] == 1 \
			or grid.states[cell_idx] == GridData.TileState.BLOCKED:
		return &"blocked_terrain"
	if world.resources[cell_idx] != WorldData.ResourceType.NONE:
		return &"deposit_present"
	if building_cells.has(cell_idx):
		return &"occupied"
	if not terrain_valid(world, building_id, cell_idx):
		return &"invalid_terrain"
	var prereq: StringName = BuildingCatalog.prereq_of(building_id)
	if prereq != &"" and not _has_built(buildings, prereq):
		return &"missing_prereq"
	if not bank.can_afford(BuildingCatalog.cost_of(building_id)):
		return &"cannot_afford"
	if _blocks_path(world, grid, registry, building_cells, buildings,
			cell_idx, BuildingCatalog.is_gate(building_id)):
		return &"blocks_path"
	return &""


## Regla de bioma del edificio. General: cualquier bioma excepto agua y
## río. Granja: pradera o costa. Mina: montaña, desierto o nieve, o
## adyacente (8) a un depósito de piedra o hierro con cantidad > 0.
static func terrain_valid(world: WorldData, building_id: StringName,
		cell_idx: int) -> bool:
	var biome: int = world.biomes[cell_idx]
	var rule: StringName = BuildingCatalog.terrain_rule_of(building_id)
	if rule == &"farm":
		return biome == WorldData.Biome.PLAINS \
				or biome == WorldData.Biome.COAST
	if rule == &"mine":
		if biome == WorldData.Biome.MOUNTAIN \
				or biome == WorldData.Biome.DESERT \
				or biome == WorldData.Biome.SNOW:
			return true
		for neighbor: int in Pathfinder.adjacent_cells8(world, cell_idx):
			var resource: int = world.resources[neighbor]
			if (resource == WorldData.ResourceType.STONE \
					or resource == WorldData.ResourceType.IRON) \
					and world.resource_amounts[neighbor] > 0:
				return true
		return false
	return biome != WorldData.Biome.WATER \
			and biome != WorldData.Biome.RIVER


static func _has_built(buildings: Array[BuildingInstance],
		building_id: StringName) -> bool:
	for building: BuildingInstance in buildings:
		if building.building_id == building_id and building.is_built():
			return true
	return false


static func _blocks_path(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		buildings: Array[BuildingInstance], cell_idx: int,
		candidate_is_gate: bool = false) -> bool:
	var command_center: BuildingInstance = null
	for building: BuildingInstance in buildings:
		if building.building_id == &"command_center":
			command_center = building
			break
	if command_center == null:
		return true
	var cells_after: Dictionary = building_cells.duplicate()
	cells_after[cell_idx] = -1
	var gate_cells: Dictionary = {}
	for building: BuildingInstance in buildings:
		if building.building_id == &"gate" and building.is_built():
			gate_cells[building.cell_idx] = true
	if candidate_is_gate:
		gate_cells[cell_idx] = true
	var starts: PackedInt32Array = _adjacent_transitable(world, grid,
			registry, cells_after, command_center.cell_idx, gate_cells)
	if starts.is_empty():
		return true
	var reachable: PackedByteArray = Pathfinder.reachable_from(world,
			grid, registry, cells_after, starts, -1, gate_cells)
	for building: BuildingInstance in buildings:
		var any_reachable: bool = false
		for adjacent: int in Pathfinder.adjacent_cells(world,
				building.cell_idx):
			if reachable[adjacent] == 1:
				any_reachable = true
				break
		if not any_reachable:
			return true
	for idx: int in range(world.cell_count()):
		if world.resources[idx] != WorldData.ResourceType.NONE \
				and world.resource_amounts[idx] > 0 \
				and registry.is_discovered(idx) \
				and reachable[idx] != 1:
			return true
	for adjacent: int in Pathfinder.adjacent_cells(world, cell_idx):
		if reachable[adjacent] == 1:
			return false
	return true


static func _adjacent_transitable(world: WorldData, grid: GridData,
		registry: DiscoveryRegistry, building_cells: Dictionary,
		cell_idx: int, gate_cells: Dictionary = {}) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for neighbor: int in Pathfinder.adjacent_cells(world, cell_idx):
		if Pathfinder.is_transitable(world, grid, registry,
				building_cells, neighbor, gate_cells):
			result.append(neighbor)
	return result
