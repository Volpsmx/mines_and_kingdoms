class_name BuildingCatalog
extends RefCounted
## Catálogo de edificios de Fase 3 (módulo buildings, datos puros).
## Balance provisional documentado como tal en la spec de Fase 3.
## Todos los edificios ocupan 1x1 en esta fase (provisional).
##
## Claves de coste/insumos = WorldData.ResourceType como entero literal
## (1 madera, 2 piedra, 3 hierro, 4 oro, 5 alimentos, 6 cristales) para
## que las constantes sean expresiones constantes sin referencias
## cruzadas. build_work = puntos de obra; cada constructor aporta 1/tick.
##
## Campos de cada entrada:
##   name: nombre visible. cost: Dictionary recurso -> cantidad.
##   build_work, hp (base, nivel 1), max_level, buildable.
##   pop_per_level / capacity_per_level: bono por nivel en pie
##     (centro de mando: pop 5 y capacidad 200; casa: pop 4;
##     almacén: capacidad 200).
##   dropoff: acepta entrega de recursos recolectados.
##   terrain: &"general" (todo bioma salvo agua y río), &"farm"
##     (pradera o costa) o &"mine" (montaña/desierto/nieve o adyacente
##     a depósito de piedra o hierro).
##   prereq: id de edificio que debe estar en pie (built) o &"".
##   production_period: ticks por ciclo con 1 trabajador dentro
##     (0 = no produce). output_resource/output_amount: salida por
##     ciclo. input_cost: insumos consumidos al completar el ciclo.
##   producer, blocks_movement, reveal_radius, trains_workers y
##     production_alt_period/production_alt_resource (salida alternativa
##     de la mina) completan la entrada, en paridad con el espejo Python.
## Fase 5: puerta de muralla (gate) tras la muralla; construida es
## transitable solo para el jugador (pathfinding por facción en
## Pathfinder/SettlementSim), en obra bloquea a todos y los enemigos
## la atacan como estructura. Campo gate en todas las entradas.
## La mina es especial: su periodo/salida base es piedra 1 cada 30,
## pero si alguna casilla adyacente (8) tiene depósito de hierro con
## cantidad > 0 en el momento de producir, produce hierro 1 cada 40
## (lo resuelve SettlementSim con MINE_IRON_PERIOD).
## El centro de mando tiene max_level 1: es precolocado, no construible
## y la spec no da su build_work, así que no es mejorable en Fase 3.

const MAX_BUILDING_LEVEL: int = 3
const MINE_IRON_PERIOD: int = 40

const ORDER: Array[StringName] = [
	&"command_center", &"house", &"warehouse", &"farm", &"mine",
	&"barracks", &"defensive_tower", &"wall", &"gate", &"workshop",
	&"smithy",
	&"watchtower",
]

const CATALOG: Dictionary = {
	&"command_center": {
		"name": "Centro de mando",
		"cost": {1: 100, 2: 50},
		"build_work": 0,
		"hp": 500,
		"max_level": 1,
		"buildable": false,
		"pop_per_level": 5,
		"capacity_per_level": 200,
		"dropoff": true,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": true,
		"gate": false,
	},
	&"house": {
		"name": "Casa",
		"cost": {1: 30},
		"build_work": 100,
		"hp": 120,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 4,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"warehouse": {
		"name": "Almacén",
		"cost": {1: 40, 2: 10},
		"build_work": 150,
		"hp": 200,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 200,
		"dropoff": true,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"farm": {
		"name": "Granja",
		"cost": {1: 25},
		"build_work": 120,
		"hp": 100,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"farm",
		"prereq": &"",
		"production_period": 20,
		"output_resource": 5,
		"output_amount": 1,
		"input_cost": {},
		"producer": true,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"mine": {
		"name": "Mina",
		"cost": {1: 30, 2: 20},
		"build_work": 180,
		"hp": 180,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"mine",
		"prereq": &"",
		"production_period": 30,
		"output_resource": 2,
		"output_amount": 1,
		"input_cost": {},
		"producer": true,
		"production_alt_period": 40,
		"production_alt_resource": 3,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"barracks": {
		"name": "Cuartel",
		"cost": {1: 60, 2: 30, 3: 10},
		"build_work": 300,
		"hp": 300,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"house",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"defensive_tower": {
		"name": "Torre defensiva",
		"cost": {2: 60, 1: 20, 3: 10},
		"build_work": 300,
		"hp": 400,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"wall": {
		"name": "Muralla",
		"cost": {2: 10},
		"build_work": 40,
		"hp": 250,
		"max_level": 1,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"gate": {
		"name": "Puerta de muralla",
		"cost": {2: 15, 3: 5},
		"build_work": 60,
		"hp": 180,
		"max_level": 1,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"wall",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": true,
	},
	&"workshop": {
		"name": "Taller",
		"cost": {1: 50, 2: 20},
		"build_work": 220,
		"hp": 180,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"smithy": {
		"name": "Herrería",
		"cost": {2: 40, 1: 20, 3: 5},
		"build_work": 260,
		"hp": 200,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 40,
		"output_resource": 4,
		"output_amount": 2,
		"input_cost": {3: 1, 1: 1},
		"producer": true,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 0,
		"trains_workers": false,
		"gate": false,
	},
	&"watchtower": {
		"name": "Torre de vigilancia",
		"cost": {1: 40, 2: 20, 6: 2},
		"build_work": 240,
		"hp": 150,
		"max_level": 3,
		"buildable": true,
		"pop_per_level": 0,
		"capacity_per_level": 0,
		"dropoff": false,
		"terrain": &"general",
		"prereq": &"",
		"production_period": 0,
		"output_resource": 0,
		"output_amount": 0,
		"input_cost": {},
		"producer": false,
		"production_alt_period": 0,
		"production_alt_resource": 0,
		"blocks_movement": true,
		"reveal_radius": 3,
		"trains_workers": false,
		"gate": false,
	},
}


static func has_building(building_id: StringName) -> bool:
	return CATALOG.has(building_id)


## Copia profunda de la entrada, o {} si el id no existe. Copia para que
## nadie mute las constantes del catálogo.
static func get_entry(building_id: StringName) -> Dictionary:
	if not CATALOG.has(building_id):
		return {}
	var entry: Dictionary = CATALOG[building_id]
	return entry.duplicate(true)


static func all_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for building_id: StringName in ORDER:
		result.append(building_id)
	return result


## Ids construibles en orden de catálogo (sin el centro de mando).
static func buildable_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for building_id: StringName in ORDER:
		if is_buildable(building_id):
			result.append(building_id)
	return result


static func display_name_of(building_id: StringName) -> String:
	var entry: Dictionary = get_entry(building_id)
	return String(entry.get("name", ""))


static func cost_of(building_id: StringName) -> Dictionary:
	var entry: Dictionary = get_entry(building_id)
	var cost: Dictionary = entry.get("cost", {})
	return cost


static func build_work_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("build_work", 0))


static func hp_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("hp", 0))


static func max_level_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("max_level", 1))


static func is_buildable(building_id: StringName) -> bool:
	return bool(get_entry(building_id).get("buildable", false))


static func pop_per_level_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("pop_per_level", 0))


static func capacity_per_level_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("capacity_per_level", 0))


static func is_dropoff(building_id: StringName) -> bool:
	return bool(get_entry(building_id).get("dropoff", false))


static func terrain_rule_of(building_id: StringName) -> StringName:
	return StringName(get_entry(building_id).get("terrain", &"general"))


static func prereq_of(building_id: StringName) -> StringName:
	return StringName(get_entry(building_id).get("prereq", &""))


static func production_period_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("production_period", 0))


static func is_producer(building_id: StringName) -> bool:
	return bool(get_entry(building_id).get("producer", false))


static func reveal_radius_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("reveal_radius", 0))


static func production_alt_period_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("production_alt_period", 0))


static func production_alt_resource_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("production_alt_resource", 0))


static func output_resource_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("output_resource", 0))


static func output_amount_of(building_id: StringName) -> int:
	return int(get_entry(building_id).get("output_amount", 0))


static func input_cost_of(building_id: StringName) -> Dictionary:
	var entry: Dictionary = get_entry(building_id)
	var input_cost: Dictionary = entry.get("input_cost", {})
	return input_cost


## hp_max = floor(hp_base * (100 + 50*(nivel-1)) / 100).
static func hp_max_for_level(building_id: StringName, level: int) -> int:
	var base_hp: int = hp_of(building_id)
	return base_hp * (100 + 50 * (level - 1)) / 100


## Periodo de producción ajustado por nivel:
## floor(periodo_base * 100 / (100 + 25*(nivel-1))).
static func adjusted_period(base_period: int, level: int) -> int:
	if base_period <= 0:
		return 0
	return base_period * 100 / (100 + 25 * (level - 1))


static func production_period_for_level(building_id: StringName,
		level: int) -> int:
	return adjusted_period(production_period_of(building_id), level)


## Coste de mejorar desde current_level a current_level+1:
## coste_base * current_level.
static func upgrade_cost(building_id: StringName,
		current_level: int) -> Dictionary:
	var base_cost: Dictionary = cost_of(building_id)
	var result: Dictionary = {}
	for key in base_cost.keys():
		result[int(key)] = int(base_cost[key]) * current_level
	return result


static func is_gate(building_id: StringName) -> bool:
	return bool(get_entry(building_id).get("gate", false))
