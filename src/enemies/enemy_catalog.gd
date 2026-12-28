class_name EnemyCatalog
extends RefCounted
## Catálogo de enemigos, oleadas y campamentos de Fase 4 (módulo
## enemies, datos puros). Balance provisional documentado en
## docs/12-validacion-fase4.md. Espejo exacto de
## tests/reference/combat_reference.py (ENEMY_CATALOG,
## wave_composition, camp_composition). Claves de botín =
## WorldData.ResourceType como entero literal.

const ORDER: Array[StringName] = [
	&"trasgo", &"orco", &"esqueleto", &"troll", &"arana", &"bestia",
]

const CATALOG: Dictionary = {
	&"trasgo": {
		"id": &"trasgo",
		"name": "Trasgo de Ceniza",
		"role": "Enjambre rápido y débil; huye con poca vida",
		"hp": 35,
		"damage": 6,
		"armor": 0,
		"range_milli": 1100,
		"cooldown_ticks": 8,
		"speed_milli": 300,
		"sight_cells": 5,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 0,
		"flee_low_hp": true,
		"min_range_milli": 0,
		"loot": {4: 4, 5: 2},
		"tags": [&"swarm"],
	},
	&"orco": {
		"id": &"orco",
		"name": "Orco Desollador",
		"role": "Infantería dura de línea",
		"hp": 95,
		"damage": 12,
		"armor": 3,
		"range_milli": 1200,
		"cooldown_ticks": 11,
		"speed_milli": 220,
		"sight_cells": 5,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 2,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {3: 4, 4: 10},
		"tags": [&"infantry"],
	},
	&"esqueleto": {
		"id": &"esqueleto",
		"name": "Esqueleto Arquero",
		"role": "A distancia; retrocede si te acercas demasiado",
		"hp": 50,
		"damage": 9,
		"armor": 1,
		"range_milli": 4200,
		"cooldown_ticks": 15,
		"speed_milli": 210,
		"sight_cells": 6,
		"projectile_speed_milli": 550,
		"damage_type": &"physical",
		"siege_bonus": 0,
		"flee_low_hp": false,
		"min_range_milli": 1800,
		"loot": {4: 8},
		"tags": [&"ranged", &"undead"],
	},
	&"troll": {
		"id": &"troll",
		"name": "Troll de Asedio",
		"role": "Tanque lento que demuele edificios y murallas",
		"hp": 260,
		"damage": 22,
		"armor": 4,
		"range_milli": 1500,
		"cooldown_ticks": 18,
		"speed_milli": 170,
		"sight_cells": 5,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 18,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {2: 10, 4: 25, 5: 10},
		"tags": [&"siege"],
	},
	&"arana": {
		"id": &"arana",
		"name": "Araña de Velo",
		"role": "Rápida; su mordida ralentiza y envenena",
		"hp": 60,
		"damage": 8,
		"armor": 1,
		"range_milli": 1200,
		"cooldown_ticks": 9,
		"speed_milli": 340,
		"sight_cells": 6,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 0,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {4: 8, 6: 1},
		"tags": [&"beast", &"poison"],
	},
	&"bestia": {
		"id": &"bestia",
		"name": "Bestia de Guerra",
		"role": "Carga brutal: +10 de daño tras 1,2 s corriendo",
		"hp": 140,
		"damage": 16,
		"armor": 2,
		"range_milli": 1300,
		"cooldown_ticks": 13,
		"speed_milli": 330,
		"sight_cells": 6,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 4,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {4: 12, 5: 16},
		"tags": [&"beast", &"mounted"],
	},
}

static func has_enemy(type_id: StringName) -> bool:
	return CATALOG.has(type_id)


## Copia profunda de la entrada, o {} si el id no existe. Para el
## jefe ver BossCatalog; SettlementSim resuelve ambos.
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


## Composición exacta de la oleada n (1-based), espejo de
## combat_reference.wave_composition. La oleada del jefe añade a
## Vorath al final; cada cuenta escala ceil(base*percent/100).
static func wave_composition(wave_index: int,
		difficulty_percent: int = 100) -> Array[StringName]:
	var n: int = wave_index
	var base: Dictionary = {
		&"trasgo": 3 + 2 * n,
		&"orco": maxi(0, n - 1),
		&"esqueleto": maxi(0, n - 2),
		&"troll": maxi(0, (n - 2) / 2),
		&"arana": maxi(0, n - 2),
		&"bestia": maxi(0, n - 2) if n >= 3 else 0,
	}
	var result: Array[StringName] = []
	for type_id: StringName in ORDER:
		var count: int = int(base[type_id])
		if count > 0:
			count = (count * difficulty_percent + 99) / 100
		for i: int in range(count):
			result.append(type_id)
	if n == CombatSystem.BOSS_WAVE:
		result.append(&"vorath")
	return result


## Guardias del campamento n (1-based), espejo de
## combat_reference.camp_composition.
static func camp_composition(camp_index: int) -> Array[StringName]:
	var result: Array[StringName] = []
	for i: int in range(2 + camp_index):
		result.append(&"trasgo")
	result.append(&"orco")
	if camp_index >= 2:
		result.append(&"esqueleto")
	if camp_index >= 3:
		result.append(&"arana")
	return result

