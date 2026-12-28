class_name WorldData
extends RefCounted
## Datos puros del mundo generado (módulo generation). Sin nodos ni
## presentación. Espejo de tests/reference (world_reference.WorldData).
##
## Reglas de convivencia terreno/buscaminas (Fase 2): agua profunda y
## cumbres son casillas bloqueadas sin peligro y no revelables; río y
## costa son revelables y nunca contienen peligro; los depósitos y el
## radio inicial tampoco. El resto de casillas jugables puede contener
## peligro y los números siguen siendo los peligros adyacentes reales.

enum Biome {
	PLAINS, FOREST, MOUNTAIN, SNOW, DESERT, SWAMP, WATER, COAST, RIVER
}
enum ResourceType {
	NONE, WOOD, STONE, IRON, GOLD, FOOD, CRYSTAL
}

const BIOME_NAMES: Array[String] = [
	"Pradera", "Bosque", "Montaña", "Nieve", "Desierto", "Pantano",
	"Agua", "Costa", "Río",
]
const RESOURCE_NAMES: Array[String] = [
	"Ninguno", "Madera", "Piedra", "Hierro", "Oro", "Alimentos",
	"Cristales mágicos",
]

var width: int
var height: int
## Semilla efectiva del mundo (tras derivaciones por garantías).
var seed_value: int
var biomes: PackedByteArray = PackedByteArray()
## 1 = casilla intransitable (agua profunda, cumbre, bolsa sellada).
var blocked: PackedByteArray = PackedByteArray()
var elevation: PackedFloat64Array = PackedFloat64Array()
var moisture: PackedFloat64Array = PackedFloat64Array()
var resources: PackedByteArray = PackedByteArray()
var resource_amounts: PackedInt32Array = PackedInt32Array()
var start_cell: int = -1
var playable_count: int = 0
var sealed_count: int = 0
var river_count: int = 0
var generation_attempts: int = 0
var forced_basics: int = 0


func _init(board_width: int, board_height: int, seed_input: int) -> void:
	assert(board_width > 0 and board_height > 0)
	width = board_width
	height = board_height
	seed_value = seed_input
	var count: int = width * height
	biomes.resize(count)
	blocked.resize(count)
	elevation.resize(count)
	moisture.resize(count)
	resources.resize(count)
	resource_amounts.resize(count)


func cell_count() -> int:
	return width * height


func index(x: int, y: int) -> int:
	return y * width + x


func coords(idx: int) -> Vector2i:
	return Vector2i(idx % width, idx / width)


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func biome(idx: int) -> Biome:
	return Biome.values()[biomes[idx]]


func resource(idx: int) -> ResourceType:
	return ResourceType.values()[resources[idx]]
