class_name RelicCatalog
extends RefCounted
## Catálogo de reliquias de Fase 5 (módulo relics, datos puros): 8
## únicas permanentes sin duplicados, de guardianes de mazmorra y de
## Vorath. Espejo exacto de tests/reference/progression_reference.py.
## Los efectos pasivos se aplican en SettlementSim en los puntos
## documentados en cada descripción; ninguna reliquia altera los
## números del buscaminas. Si se agotan las 8, la recompensa sustituta
## exacta es 60 de oro y 5 cristales.

const RELIC_RNG_SEED_XOR: int = 0xBE11C
const EXHAUSTED_REWARD: Dictionary = {4: 60, 6: 5}

const ORDER: Array[StringName] = [
	&"corazon_de_piedra", &"filo_de_ceniza", &"escudo_del_umbral", &"moneda_del_cuervo",
	&"ojo_del_explorador", &"campana_de_vigia", &"manto_de_niebla", &"frasco_antiveneno",
]


const CATALOG: Dictionary = {
	&"corazon_de_piedra": {
		"id": &"corazon_de_piedra",
		"name": "Corazón de Piedra",
		"description": "Capacidad de almacenamiento +100 permanente.",
		"effect_kind": &"capacity",
		"magnitude": 100,
		"secondary_magnitude": 0,
	},
	&"filo_de_ceniza": {
		"id": &"filo_de_ceniza",
		"name": "Filo de Ceniza",
		"description": "Tus unidades hacen +3 de daño bruto (tope de apilado con cartas: +10).",
		"effect_kind": &"unit_damage",
		"magnitude": 3,
		"secondary_magnitude": 0,
	},
	&"escudo_del_umbral": {
		"id": &"escudo_del_umbral",
		"name": "Escudo del Umbral",
		"description": "Tus unidades tienen +2 de armadura (tope de apilado con cartas: +6).",
		"effect_kind": &"unit_armor",
		"magnitude": 2,
		"secondary_magnitude": 0,
	},
	&"moneda_del_cuervo": {
		"id": &"moneda_del_cuervo",
		"name": "Moneda del Cuervo",
		"description": "El oro de botín (enemigos, cofres, guardián, oleadas y campamentos) aumenta en la mitad, redondeada hacia arriba.",
		"effect_kind": &"gold_loot_percent",
		"magnitude": 50,
		"secondary_magnitude": 0,
	},
	&"ojo_del_explorador": {
		"id": &"ojo_del_explorador",
		"name": "Ojo del Explorador",
		"description": "El botín de cofres y guardián de mazmorra aumenta en la mitad (redondeada hacia arriba) y el daño y la duración de las trampas se reducen a la mitad.",
		"effect_kind": &"dungeon_loot_percent",
		"magnitude": 50,
		"secondary_magnitude": 0,
	},
	&"campana_de_vigia": {
		"id": &"campana_de_vigia",
		"name": "Campana de Vigía",
		"description": "Aviso de oleada 30 s antes, alcance de la torre defensiva +1 casilla y radio de revelado de la torre de vigilancia +2.",
		"effect_kind": &"tower_watch",
		"magnitude": 300,
		"secondary_magnitude": 1000,
	},
	&"manto_de_niebla": {
		"id": &"manto_de_niebla",
		"name": "Manto de Niebla",
		"description": "El explorador revela seguras en radio 2 y el radio de protección contra emboscadas aumenta en +2.",
		"effect_kind": &"scout",
		"magnitude": 2,
		"secondary_magnitude": 2,
	},
	&"frasco_antiveneno": {
		"id": &"frasco_antiveneno",
		"name": "Frasco Antiveneno",
		"description": "El veneno no daña a tus unidades ni trabajadores y la ralentización de la araña dura la mitad.",
		"effect_kind": &"antivenom",
		"magnitude": 0,
		"secondary_magnitude": 0,
	},
}



static func has_relic(relic_id: StringName) -> bool:
	return CATALOG.has(relic_id)


static func get_entry(relic_id: StringName) -> Dictionary:
	if not CATALOG.has(relic_id):
		return {}
	var entry: Dictionary = CATALOG[relic_id]
	return entry.duplicate(true)

