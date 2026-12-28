class_name DungeonCatalog
extends RefCounted
## Catálogo de mazmorras y guardianes de Fase 5 (módulo dungeons,
## datos puros). Espejo exacto de
## tests/reference/progression_reference.py. La generación del
## interior vive en DungeonGenerator y la expedición por tick en
## SettlementSim. Claves de botín = WorldData.ResourceType como entero
## literal (1 madera, 2 piedra, 3 hierro, 4 oro, 5 alimentos,
## 6 cristales).
##
## Nivel 1..5: min(5, 1 + distancia_Chebyshev/8 + bono_bioma), bono 1
## en montaña/nieve/desierto/pantano. Entradas por área: 3/5/8 según
## área <=500/<=1500/resto. Trampas: el número de una casilla de suelo
## es exactamente las trampas activas en sus 8 adyacentes.

const DUNGEON_RNG_SEED_XOR: int = 0xD06E07
const EXPEDITION_MAX_UNITS: int = 6
const EXPEDITION_ENTER_RADIUS: int = 2
const DUNGEON_SIGHT_CELLS: int = 4
const TRAP_DISARM_TICKS: int = 30
const GUARDIAN_PHASE2_PERCENT: int = 60
const GUARDIAN_PHASE3_PERCENT: int = 30
const GUARDIAN_CALL_COUNT: int = 2
const GUARDIAN_SLAM_PERIOD_TICKS: int = 100
const GUARDIAN_SLAM_TELEGRAPH_TICKS: int = 15
const GUARDIAN_SLAM_RADIUS_MILLI: int = 1500
const GUARDIAN_SLAM_DAMAGE_BASE: int = 25
const GUARDIAN_SLAM_DAMAGE_PER_LEVEL: int = 5
const DUNGEON_CLEAR_RENOWN_PER_LEVEL: int = 25

const ORDER: Array[StringName] = [
	&"cripta_bosque", &"mina_abandonada", &"templo_pantano", &"tumba_desierto",
]


const CATALOG: Dictionary = {
	&"cripta_bosque": {
		"id": &"cripta_bosque",
		"name": "Cripta del Bosque",
		"description": "Tumbas bajo las raíces: trasgos y arañas guardan al Guardián de Raíces.",
		"guardian_id": &"guardian_raices",
		"enemy_pool": [&"trasgo", &"arana", &"esqueleto"],
		"chest_bonus": {5: 15},
	},
	&"mina_abandonada": {
		"id": &"mina_abandonada",
		"name": "Mina Abandonada",
		"description": "Galerías derrumbadas con orcos y trolls; el Capataz de la Mina Muerta no suelta el pico.",
		"guardian_id": &"capataz_mina_muerta",
		"enemy_pool": [&"orco", &"trasgo", &"troll"],
		"chest_bonus": {3: 10},
	},
	&"templo_pantano": {
		"id": &"templo_pantano",
		"name": "Templo del Pantano",
		"description": "Piedra ahogada y velas verdes: la Sacerdotisa Ahogada oficia entre arañas y esqueletos.",
		"guardian_id": &"sacerdotisa_ahogada",
		"enemy_pool": [&"arana", &"esqueleto", &"bestia"],
		"chest_bonus": {6: 2},
	},
	&"tumba_desierto": {
		"id": &"tumba_desierto",
		"name": "Tumba del Desierto",
		"description": "Cámaras de arena y oro viejo custodiadas por el Rey de Arena y sus esqueletos.",
		"guardian_id": &"rey_de_arena",
		"enemy_pool": [&"esqueleto", &"bestia", &"orco"],
		"chest_bonus": {4: 20},
	},
}

const GUARDIAN_ORDER: Array[StringName] = [
	&"guardian_raices", &"capataz_mina_muerta", &"sacerdotisa_ahogada", &"rey_de_arena",
]


const GUARDIANS: Dictionary = {
	&"guardian_raices": {
		"id": &"guardian_raices",
		"name": "Guardián de Raíces",
		"role": "Coloso vegetal: llama trasgos y golpea el suelo con raíces",
		"hp": 260,
		"damage": 18,
		"armor": 3,
		"range_milli": 1300,
		"cooldown_ticks": 12,
		"speed_milli": 200,
		"sight_cells": 6,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"call_type": &"trasgo",
		"tags": [&"guardian", &"beast"],
	},
	&"capataz_mina_muerta": {
		"id": &"capataz_mina_muerta",
		"name": "Capataz de la Mina Muerta",
		"role": "Troll acorazado con pico de asedio: llama trasgos y derrumba la galería",
		"hp": 320,
		"damage": 20,
		"armor": 5,
		"range_milli": 1500,
		"cooldown_ticks": 14,
		"speed_milli": 170,
		"sight_cells": 5,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"call_type": &"trasgo",
		"tags": [&"guardian", &"siege"],
	},
	&"sacerdotisa_ahogada": {
		"id": &"sacerdotisa_ahogada",
		"name": "Sacerdotisa Ahogada",
		"role": "Hechicera del pantano: daño mágico a distancia, llama arañas y ahoga el suelo en fase 3",
		"hp": 240,
		"damage": 16,
		"armor": 2,
		"range_milli": 3800,
		"cooldown_ticks": 16,
		"speed_milli": 210,
		"sight_cells": 7,
		"projectile_speed_milli": 500,
		"damage_type": &"magic",
		"call_type": &"arana",
		"tags": [&"guardian", &"magic", &"ranged"],
	},
	&"rey_de_arena": {
		"id": &"rey_de_arena",
		"name": "Rey de Arena",
		"role": "Monarca momificado rápido: llama esqueletos y levanta una tormenta de arena telegrafiada",
		"hp": 300,
		"damage": 22,
		"armor": 4,
		"range_milli": 1400,
		"cooldown_ticks": 13,
		"speed_milli": 230,
		"sight_cells": 6,
		"projectile_speed_milli": 0,
		"damage_type": &"physical",
		"call_type": &"esqueleto",
		"tags": [&"guardian", &"undead"],
	},
}

const TRAP_ORDER: Array[StringName] = [
	&"pinchos", &"ralentizacion", &"veneno",
]

const TRAP_NAMES: Dictionary = {
	&"pinchos": "Trampa de pinchos",
	&"ralentizacion": "Trampa de brea",
	&"veneno": "Trampa de veneno",
}


static func has_dungeon_type(dungeon_type: StringName) -> bool:
	return CATALOG.has(dungeon_type)


static func get_entry(dungeon_type: StringName) -> Dictionary:
	if not CATALOG.has(dungeon_type):
		return {}
	var entry: Dictionary = CATALOG[dungeon_type]
	return entry.duplicate(true)


static func guardian_entry(guardian_id: StringName) -> Dictionary:
	if not GUARDIANS.has(guardian_id):
		return {}
	var entry: Dictionary = GUARDIANS[guardian_id]
	return entry.duplicate(true)


static func count_for_area(area: int) -> int:
	if area <= 500:
		return 3
	if area <= 1500:
		return 5
	return 8


static func type_for_biome(biome: int) -> StringName:
	if biome == WorldData.Biome.MOUNTAIN \
			or biome == WorldData.Biome.SNOW:
		return &"mina_abandonada"
	if biome == WorldData.Biome.SWAMP or biome == WorldData.Biome.RIVER:
		return &"templo_pantano"
	if biome == WorldData.Biome.DESERT:
		return &"tumba_desierto"
	return &"cripta_bosque"


static func level_for(distance: int, biome: int) -> int:
	var bonus: int = 1 if biome in [WorldData.Biome.MOUNTAIN,
			WorldData.Biome.SNOW, WorldData.Biome.DESERT,
			WorldData.Biome.SWAMP] else 0
	return mini(5, 1 + distance / 8 + bonus)


## Daño/ralentización/veneno exactos al pisar la trampa.
static func trap_stats(trap_type: StringName, level: int) -> Dictionary:
	if trap_type == &"pinchos":
		return {"damage": 8 + 2 * level, "slow_ticks": 0,
				"poison_ticks": 0}
	if trap_type == &"ralentizacion":
		return {"damage": 3 + level, "slow_ticks": 60,
				"poison_ticks": 0}
	return {"damage": 2 + level, "slow_ticks": 0, "poison_ticks": 60}


## Botín exacto de un cofre (antes de reliquias).
static func chest_loot(dungeon_type: StringName, level: int) -> Dictionary:
	var loot: Dictionary = {4: 20 + 15 * level, 6: level,
			3: 5 * level, 5: 10 + 5 * level}
	var bonus: Dictionary = get_entry(dungeon_type).get("chest_bonus", {})
	for resource in bonus.keys():
		loot[int(resource)] = int(loot.get(int(resource), 0)) \
				+ int(bonus[resource])
	return loot


## Recompensa exacta de primera limpieza (antes de reliquias).
static func guardian_reward(level: int) -> Dictionary:
	return {4: 40 + 20 * level, 6: 3 + level, 5: 20}


## Estadísticas de un enemigo de Fase 4 dentro de la mazmorra.
static func scaled_enemy_stats(type_id: StringName,
		level: int) -> Dictionary:
	var stats: Dictionary = EnemyCatalog.get_entry(type_id)
	stats["hp"] = int(stats["hp"]) * (100 + 25 * (level - 1)) / 100
	stats["damage"] = int(stats["damage"]) + 2 * (level - 1)
	stats["armor"] = int(stats["armor"]) + (level - 1) / 2
	return stats


static func scaled_guardian_stats(guardian_id: StringName,
		level: int) -> Dictionary:
	var stats: Dictionary = guardian_entry(guardian_id)
	stats["hp"] = int(stats["hp"]) * (100 + 30 * (level - 1)) / 100
	stats["damage"] = int(stats["damage"]) + 3 * (level - 1)
	stats["armor"] = int(stats["armor"]) + (level - 1) / 2
	stats["siege_bonus"] = 0
	stats["flee_low_hp"] = false
	stats["min_range_milli"] = 0
	stats["loot"] = {}
	return stats


static func guardian_xp(level: int) -> int:
	return 30 + 10 * level

