class_name ProgressionCatalog
extends RefCounted
## Progresión de Fase 5 (módulo progression, datos puros): renombre y
## nivel del reino, objetivos verificables, experiencia de unidad y
## topes de apilado de modificadores. Espejo exacto de
## tests/reference/progression_reference.py. Sin campaña por regiones
## ni dragón en esta fase.
##
## Renombre: oleada 10*número, campamento 15, mazmorra 25*nivel,
## Vorath 50, más el renombre de cada objetivo. Niveles del reino
## 1..6 con umbrales 0/50/120/220/350/520.
## Experiencia: niveles 1..5, umbrales acumulados 0/30/80/150/240;
## por nivel extra vida máxima +base/10 (cura esa cantidad al subir),
## daño +2 y armadura +(nivel-1)/2. Asistencia cercana (Chebyshev
## <=5) la mitad de la XP del asesino.

const RENOWN_THRESHOLDS: Array[int] = [0, 50, 120, 220, 350, 520]
const RENOWN_WAVE_PER_INDEX: int = 10
const RENOWN_CAMP: int = 15
const RENOWN_BOSS: int = 50

const XP_THRESHOLDS: Array[int] = [0, 30, 80, 150, 240]
const XP_MAX_LEVEL: int = 5
const XP_ASSIST_RADIUS: int = 5
const XP_BY_ENEMY: Dictionary = {
	&"trasgo": 10, &"orco": 20, &"esqueleto": 15, &"troll": 40,
	&"arana": 15, &"bestia": 25, &"vorath": 100, &"dragon_ceniza": 300,
}

## Topes de apilado de modificadores temporales de cartas.
const MODIFIER_CAPS: Dictionary = {
	&"unit_damage": 10, &"unit_armor": 6,
	&"unit_speed_percent": 60, &"worker_speed_percent": 60,
	&"gather_reduction": 4, &"building_armor": 6,
}

const OBJECTIVE_ORDER: Array[StringName] = [
	&"primera_oleada", &"tercera_oleada", &"primer_campamento", &"primera_mazmorra",
	&"primera_reliquia", &"tres_reliquias", &"vorath_derrotado", &"tres_mazmorras",
]


const OBJECTIVES: Dictionary = {
	&"primera_oleada": {
		"id": &"primera_oleada",
		"name": "Primera oleada",
		"description": "Despeja la primera oleada enemiga.",
		"metric": &"waves",
		"target": 1,
		"renown": 20,
		"reward": {4: 30},
		"draft": false,
	},
	&"tercera_oleada": {
		"id": &"tercera_oleada",
		"name": "La Marca resiste",
		"description": "Despeja la tercera oleada enemiga.",
		"metric": &"waves",
		"target": 3,
		"renown": 40,
		"reward": {4: 50, 6: 3},
		"draft": false,
	},
	&"primer_campamento": {
		"id": &"primer_campamento",
		"name": "Campamento arrasado",
		"description": "Despeja un campamento enemigo.",
		"metric": &"camps",
		"target": 1,
		"renown": 30,
		"reward": {5: 30},
		"draft": false,
	},
	&"primera_mazmorra": {
		"id": &"primera_mazmorra",
		"name": "Bajo la tierra",
		"description": "Limpia una mazmorra derrotando a su guardián.",
		"metric": &"dungeons",
		"target": 1,
		"renown": 50,
		"reward": {6: 5},
		"draft": false,
	},
	&"primera_reliquia": {
		"id": &"primera_reliquia",
		"name": "Reliquia recuperada",
		"description": "Consigue una reliquia.",
		"metric": &"relics",
		"target": 1,
		"renown": 40,
		"reward": {4: 40},
		"draft": false,
	},
	&"tres_reliquias": {
		"id": &"tres_reliquias",
		"name": "Relicario del reino",
		"description": "Consigue tres reliquias.",
		"metric": &"relics",
		"target": 3,
		"renown": 80,
		"reward": {6: 8},
		"draft": true,
	},
	&"vorath_derrotado": {
		"id": &"vorath_derrotado",
		"name": "Vorath ha caído",
		"description": "Derrota a Vorath, el Troll de Guerra.",
		"metric": &"boss",
		"target": 1,
		"renown": 100,
		"reward": {4: 80},
		"draft": false,
	},
	&"tres_mazmorras": {
		"id": &"tres_mazmorras",
		"name": "Señor de las profundidades",
		"description": "Limpia tres mazmorras.",
		"metric": &"dungeons",
		"target": 3,
		"renown": 90,
		"reward": {4: 100, 6: 10},
		"draft": true,
	},
}



static func objective_entry(objective_id: StringName) -> Dictionary:
	if not OBJECTIVES.has(objective_id):
		return {}
	var entry: Dictionary = OBJECTIVES[objective_id]
	return entry.duplicate(true)


static func kingdom_level_for_renown(renown: int) -> int:
	var level: int = 1
	for i: int in range(RENOWN_THRESHOLDS.size()):
		if renown >= RENOWN_THRESHOLDS[i]:
			level = i + 1
	return level


static func unit_level_for_xp(xp: int) -> int:
	var level: int = 1
	for i: int in range(XP_THRESHOLDS.size()):
		if xp >= XP_THRESHOLDS[i]:
			level = i + 1
	return mini(level, XP_MAX_LEVEL)


static func unit_hp_bonus(base_hp: int, level: int) -> int:
	return (level - 1) * (base_hp / 10)


static func unit_damage_bonus(level: int) -> int:
	return (level - 1) * 2


static func unit_armor_bonus(level: int) -> int:
	return (level - 1) / 2

