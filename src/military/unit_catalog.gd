class_name UnitCatalog
extends RefCounted
## Catálogo de unidades de Fase 4 (módulo military, datos puros).
## Balance provisional documentado en docs/12-validacion-fase4.md.
## Espejo exacto de tests/reference/combat_reference.py
## (UNIT_CATALOG): constantes, costes y roles idénticos.
## Claves de coste = WorldData.ResourceType como entero literal
## (1 madera, 2 piedra, 3 hierro, 4 oro, 5 alimentos, 6 cristales).
## upkeep_food = alimentos por periodo de 600 ticks.

const ORDER: Array[StringName] = [
	&"guerrero", &"arquero", &"explorador", &"lancero", &"caballeria", &"mago",
]

const CATALOG: Dictionary = {
	&"guerrero": {
		"id": &"guerrero",
		"name": "Guerrero de la Vigilia",
		"role": "Línea de frente: aguanta y sostiene la posición",
		"hp": 90,
		"damage": 12,
		"armor": 4,
		"range_milli": 1200,
		"cooldown_ticks": 10,
		"speed_milli": 220,
		"sight_cells": 5,
		"cost": {3: 10, 4: 5, 5: 20},
		"train_ticks": 100,
		"pop_cost": 1,
		"upkeep_food": 1,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"tags": [&"infantry"],
	},
	&"arquero": {
		"id": &"arquero",
		"name": "Arquero de Tejo Negro",
		"role": "Daño a distancia frágil: mata antes del contacto",
		"hp": 55,
		"damage": 10,
		"armor": 1,
		"range_milli": 4500,
		"cooldown_ticks": 14,
		"speed_milli": 230,
		"sight_cells": 6,
		"cost": {1: 15, 4: 5, 5: 15},
		"train_ticks": 120,
		"pop_cost": 1,
		"upkeep_food": 1,
		"projectile_speed_milli": 600,
		"damage_type": &"physical",
		"tags": [&"ranged"],
	},
	&"explorador": {
		"id": &"explorador",
		"name": "Explorador de Niebla",
		"role": "Revela casillas seguras adyacentes sin riesgo y protege del peligro en radio mayor",
		"hp": 60,
		"damage": 7,
		"armor": 1,
		"range_milli": 1400,
		"cooldown_ticks": 8,
		"speed_milli": 320,
		"sight_cells": 7,
		"cost": {1: 10, 5: 15},
		"train_ticks": 80,
		"pop_cost": 1,
		"upkeep_food": 1,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"tags": [&"scout"],
	},
	&"lancero": {
		"id": &"lancero",
		"name": "Lancero de la Marca",
		"role": "Anti-caballería y anti-bestias: +10 de daño contra bestias y arañas, alcance de lanza",
		"hp": 80,
		"damage": 10,
		"armor": 3,
		"range_milli": 1600,
		"cooldown_ticks": 12,
		"speed_milli": 230,
		"sight_cells": 5,
		"cost": {1: 15, 3: 10, 5: 20},
		"train_ticks": 120,
		"pop_cost": 1,
		"upkeep_food": 1,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"tags": [&"infantry", &"anti_beast"],
	},
	&"caballeria": {
		"id": &"caballeria",
		"name": "Caballería de Ceniza",
		"role": "Carga rápida: +12 de daño tras 1,5 s en movimiento",
		"hp": 110,
		"damage": 16,
		"armor": 3,
		"range_milli": 1300,
		"cooldown_ticks": 12,
		"speed_milli": 380,
		"sight_cells": 6,
		"cost": {3: 15, 4: 15, 5: 30},
		"train_ticks": 180,
		"pop_cost": 2,
		"upkeep_food": 2,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"tags": [&"mounted"],
	},
	&"mago": {
		"id": &"mago",
		"name": "Mago del Velo",
		"role": "Daño mágico en área (radio 1.5) que mitiga la mitad de la armadura; cuesta cristales",
		"hp": 50,
		"damage": 14,
		"armor": 0,
		"range_milli": 4200,
		"cooldown_ticks": 20,
		"speed_milli": 210,
		"sight_cells": 6,
		"cost": {4: 20, 5: 20, 6: 8},
		"train_ticks": 200,
		"pop_cost": 2,
		"upkeep_food": 1,
		"projectile_speed_milli": 450,
		"damage_type": &"magic",
		"tags": [&"ranged", &"magic"],
	},
}

static func has_unit(type_id: StringName) -> bool:
	return CATALOG.has(type_id)


## Copia profunda de la entrada, o {} si el id no existe.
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
	return String(get_entry(type_id).get("name", ""))


static func cost_of(type_id: StringName) -> Dictionary:
	var cost: Dictionary = get_entry(type_id).get("cost", {})
	return cost


static func pop_cost_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("pop_cost", 0))


static func upkeep_of(type_id: StringName) -> int:
	return int(get_entry(type_id).get("upkeep_food", 0))

