class_name DiscoveryRegistry
extends RefCounted
## Registro de lo descubierto (módulo exploration, lógica pura).
## Espejo de tests/reference (world_reference.DiscoveryRegistry);
## las señales son el contrato hacia presentación/EventBus.
##
## Una casilla está descubierta si fue revelada o si es bloqueada
## adyacente a una revelada (se ve la orilla o la cumbre sin poder
## entrar). Acumula biomas y tipos de recurso vistos para fases
## futuras (minimapa, objetivos, cartas).

signal biome_discovered(biome: int)
signal resource_discovered(resource_type: int, cell: Vector2i)

var world: WorldData
var discovered: PackedByteArray = PackedByteArray()
var discovered_count: int = 0
var biomes_seen: Dictionary = {}
var resources_seen: Dictionary = {}
var resource_cells_seen: int = 0


func _init(world_in: WorldData) -> void:
	world = world_in
	discovered.resize(world.cell_count())


## Registra casillas reveladas y devuelve las recién descubiertas,
## incluidas bloqueadas adyacentes vistas por primera vez.
func register_revealed(cells: PackedInt32Array) -> PackedInt32Array:
	var newly: PackedInt32Array = PackedInt32Array()
	for idx: int in cells:
		var targets: Array[int] = [idx]
		var cell: Vector2i = world.coords(idx)
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				var nx: int = cell.x + dx
				var ny: int = cell.y + dy
				if world.in_bounds(nx, ny):
					var ni: int = world.index(nx, ny)
					if world.blocked[ni] == 1:
						targets.append(ni)
		for target: int in targets:
			if discovered[target] == 1:
				continue
			discovered[target] = 1
			discovered_count += 1
			newly.append(target)
			if not biomes_seen.has(world.biomes[target]):
				biomes_seen[world.biomes[target]] = true
				biome_discovered.emit(world.biomes[target])
			if world.resources[target] != WorldData.ResourceType.NONE:
				if not resources_seen.has(world.resources[target]):
					resources_seen[world.resources[target]] = true
				resource_cells_seen += 1
				resource_discovered.emit(
						world.resources[target], world.coords(target))
	return newly


func is_discovered(idx: int) -> bool:
	return discovered[idx] == 1
