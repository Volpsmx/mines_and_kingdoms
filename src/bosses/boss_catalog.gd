class_name BossCatalog
extends RefCounted
## Catálogo de jefes (módulo bosses, datos puros). Vorath, el Troll
## de Guerra, es el jefe menor de Fase 4; Vharok, la Corona de
## Ceniza, es el dragón clímax de campaña de Fase 8. Espejo exacto
## de tests/reference/combat_reference.py (BOSS_CATALOG). Fases,
## llamada, golpes telegrafiados y recompensas: constantes en
## CombatSystem y reglas en SettlementSim.

const ORDER: Array[StringName] = [
	&"vorath", &"dragon_ceniza",
]

const CATALOG: Dictionary = {
	&"vorath": {
		"id": &"vorath",
		"name": "Vorath, el Troll de Guerra",
		"role": "Jefe menor: llamada de trasgos al 60 % y furia con golpe en área telegrafiado al 30 %",
		"hp": 900,
		"damage": 30,
		"armor": 5,
		"range_milli": 1700,
		"cooldown_ticks": 16,
		"speed_milli": 185,
		"sight_cells": 7,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"siege_bonus": 25,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {3: 30, 4: 120, 5: 40, 6: 10},
		"tags": [&"boss", &"siege"],
	},
	&"dragon_ceniza": {
		"id": &"dragon_ceniza",
		"name": "Vharok, la Corona de Ceniza",
		"role": "Clímax de campaña: vuelo, aliento telegrafiado, llamada al 60 % y furia al 30 %",
		"hp": 2400,
		"damage": 38,
		"armor": 7,
		"range_milli": 5200,
		"cooldown_ticks": 24,
		"speed_milli": 240,
		"sight_cells": 10,
		"projectile_speed_milli": 650,
		"damage_type": &"magic",
		"siege_bonus": 45,
		"flee_low_hp": false,
		"min_range_milli": 0,
		"loot": {3: 60, 4: 300, 5: 80, 6: 30},
		"tags": [&"boss", &"dragon", &"flying", &"siege"],
	},
}

static func has_boss(type_id: StringName) -> bool:
	return CATALOG.has(type_id)


static func get_entry(type_id: StringName) -> Dictionary:
	if not CATALOG.has(type_id):
		return {}
	var entry: Dictionary = CATALOG[type_id]
	return entry.duplicate(true)


static func display_name_of(type_id: StringName) -> String:
	return String(get_entry(type_id).get("name", ""))

