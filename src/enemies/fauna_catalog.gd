class_name FaunaCatalog
extends RefCounted
## Catálogo de fauna cazable (módulo enemies, datos puros; addendum de
## Fase 3). Criaturas extrañas cazables conectadas a la economía y a
## las tareas; no es el combate militar de Fase 4. Balance provisional
## según la spec de fauna. Espejo exacto de
## tests/reference/fauna_reference.py (FAUNA_CATALOG y constantes).
##
## El orden de ORDER es fijo y importa: la tirada de aparición recorre
## el catálogo acumulando spawn_weight. Claves de bioma =
## WorldData.Biome como entero literal (0 pradera, 1 bosque,
## 2 montaña, 3 nieve, 4 desierto, 5 pantano, 6 agua, 7 costa,
## 8 río) y claves de botín = WorldData.ResourceType como entero
## literal (1 madera, 2 piedra, 3 hierro, 4 oro, 5 alimentos,
## 6 cristales), para que las constantes sean expresiones constantes
## sin referencias cruzadas, igual que BuildingCatalog.
##
## Campos de cada entrada: id, name, biomes (biomas donde aparece y
## deambula), hp, speed_milli (deambulación), flee_speed_milli
## (huida; 0 = no huye, depredador), loot (botín al banco al cazarla;
## solo los 6 recursos existentes), damage (daño por golpe a
## trabajadores adyacentes; 0 = pacífica), spawn_weight.

const FAUNA_SPAWN_PERIOD_TICKS: int = 300
const FAUNA_MAX_CREATURES: int = 12
const FAUNA_MIN_CAMP_DISTANCE: int = 6
## La spec simplifica a una sola tirada que elige la casilla entre las
## candidatas ya válidas; la constante se conserva por paridad.
const FAUNA_SPAWN_TRIES: int = 20
const HUNT_MAX_WORKERS: int = 2
const HUNT_DAMAGE: int = 5
const HUNT_ATTACK_TICKS: int = 15
const CREATURE_ATTACK_TICKS: int = 20
const WORKER_FLEE_HP: int = 8
const WORKER_REGEN_TICKS: int = 50
const WANDER_RETARGET_TICKS: int = 200
const WANDER_RADIUS: int = 4
const HUNT_ZONE_RADIUS: int = 6
## Semilla del RNG de fauna: world.seed_value ^ FAUNA_RNG_SEED_XOR.
const FAUNA_RNG_SEED_XOR: int = 0xFA07A

const ORDER: Array[StringName] = [
	&"brumol",
	&"barrocolmillos",
	&"sombraulla",
	&"cristaluna",
]

const CATALOG: Dictionary = {
	&"brumol": {
		"id": &"brumol",
		"name": "Brumol",
		"biomes": [0, 1],
		"hp": 10,
		"speed_milli": 140,
		"flee_speed_milli": 210,
		"loot": {5: 8},
		"damage": 0,
		"spawn_weight": 50,
	},
	&"barrocolmillos": {
		"id": &"barrocolmillos",
		"name": "Barrocolmillos",
		"biomes": [5, 1],
		"hp": 30,
		"speed_milli": 110,
		"flee_speed_milli": 150,
		"loot": {5: 14, 4: 3},
		"damage": 0,
		"spawn_weight": 25,
	},
	&"sombraulla": {
		"id": &"sombraulla",
		"name": "Sombraúlla",
		"biomes": [1, 3, 2],
		"hp": 40,
		"speed_milli": 170,
		"flee_speed_milli": 0,
		"loot": {5: 10, 4: 6, 6: 1},
		"damage": 4,
		"spawn_weight": 15,
	},
	&"cristaluna": {
		"id": &"cristaluna",
		"name": "Cristaluna",
		"biomes": [4, 3],
		"hp": 16,
		"speed_milli": 190,
		"flee_speed_milli": 260,
		"loot": {6: 3, 5: 4},
		"damage": 0,
		"spawn_weight": 10,
	},
}


static func has_creature(type_id: StringName) -> bool:
	return CATALOG.has(type_id)


## Copia profunda de la entrada, o {} si el id no existe. Copia para
## que nadie mute las constantes del catálogo.
static func get_entry(type_id: StringName) -> Dictionary:
	if not CATALOG.has(type_id):
		return {}
	var entry: Dictionary = CATALOG[type_id]
	return entry.duplicate(true)


static func all_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for type_id: StringName in ORDER:
		result.append(type_id)
	return result


static func display_name_of(type_id: StringName) -> String:
	var entry: Dictionary = get_entry(type_id)
	return String(entry.get("name", ""))


static func hp_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("hp", 0))


static func speed_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("speed_milli", 0))


static func flee_speed_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("flee_speed_milli", 0))


static func damage_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("damage", 0))


static func spawn_weight_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("spawn_weight", 0))


## Biomas válidos (WorldData.Biome como enteros), en orden de spec.
static func biomes_of(type_id: StringName) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var biomes: Array = get_entry(type_id).get("biomes", [])
	for biome in biomes:
		result.append(int(biome))
	return result


static func is_valid_biome(type_id: StringName, biome: int) -> bool:
	return biomes_of(type_id).has(biome)


## Botín: Dictionary recurso (WorldData.ResourceType) -> cantidad.
static func loot_of(type_id: StringName) -> Dictionary:
	var loot: Dictionary = get_entry(type_id).get("loot", {})
	return loot


## Distancia Chebyshev entre dos casillas (espejo de
## fauna_reference.chebyshev).
static func chebyshev(a: int, b: int, width: int) -> int:
	return maxi(absi(a % width - b % width),
			absi(a / width - b / width))
