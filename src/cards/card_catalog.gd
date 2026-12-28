class_name CardCatalog
extends RefCounted
## Catálogo de cartas de Fase 5 (módulo cards, datos puros): 12
## cartas originales dark, 6 comunes/4 raras/2 épicas. Espejo exacto
## de tests/reference/progression_reference.py. El efecto estructurado
## (gain/heal_units/repair_buildings/reveal_radius/damage_*/modifiers)
## lo interpreta SettlementSim.play_card; ninguna carta es decorativa.
## Claves de coste/gain = WorldData.ResourceType como entero literal.
## Mazo de 28 (común x3, rara x2, épica x1), mano inicial 2, límite 5,
## draft 1 de 3 tras oleada/campamento/mazmorra/jefe (cola si ya hay
## draft activo).

const CARD_RNG_SEED_XOR: int = 0xCA2D5
const HAND_LIMIT: int = 5
const INITIAL_HAND: int = 2
const DRAFT_OPTIONS: int = 3
const COPIES_COMMON: int = 3
const COPIES_RARE: int = 2
const COPIES_EPIC: int = 1

const ORDER: Array[StringName] = [
	&"cosecha_negra", &"veta_menor", &"vendaje_de_campo", &"paso_de_niebla", &"manos_incansables", &"reparacion_urgente",
	&"filo_consagrado", &"muro_de_sombras", &"lluvia_de_flechas", &"marcha_de_ceniza", &"corazon_del_reino", &"juicio_del_velo",
]


const CATALOG: Dictionary = {
	&"cosecha_negra": {
		"id": &"cosecha_negra",
		"name": "Cosecha Negra",
		"rarity": &"comun",
		"category": &"economia",
		"cost": {4: 5},
		"description": "Gana 40 de alimentos y 20 de madera.",
		"target": &"none",
		"duration_ticks": 0,
		"gain": {1: 20, 5: 40},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"veta_menor": {
		"id": &"veta_menor",
		"name": "Veta Menor",
		"rarity": &"comun",
		"category": &"economia",
		"cost": {1: 10},
		"description": "Gana 25 de piedra y 10 de hierro.",
		"target": &"none",
		"duration_ticks": 0,
		"gain": {2: 25, 3: 10},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"vendaje_de_campo": {
		"id": &"vendaje_de_campo",
		"name": "Vendaje de Campo",
		"rarity": &"comun",
		"category": &"militar",
		"cost": {5: 10},
		"description": "Cura 25 de vida a todas tus unidades vivas.",
		"target": &"none",
		"duration_ticks": 0,
		"gain": {},
		"heal_units": 25,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"paso_de_niebla": {
		"id": &"paso_de_niebla",
		"name": "Paso de Niebla",
		"rarity": &"comun",
		"category": &"exploracion",
		"cost": {4: 5},
		"description": "Revela las casillas seguras ocultas en radio 2 de la casilla objetivo. Nunca revela peligros.",
		"target": &"cell",
		"duration_ticks": 0,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 2,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"manos_incansables": {
		"id": &"manos_incansables",
		"name": "Manos Incansables",
		"rarity": &"comun",
		"category": &"trabajadores",
		"cost": {5: 15},
		"description": "Durante 60 s tus trabajadores se mueven un 50 % más rápido y recolectan 0,3 s antes por unidad.",
		"target": &"none",
		"duration_ticks": 600,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [[&"worker_speed_percent", 50], [&"gather_reduction", 3]],
	},
	&"reparacion_urgente": {
		"id": &"reparacion_urgente",
		"name": "Reparación Urgente",
		"rarity": &"comun",
		"category": &"defensa",
		"cost": {2: 15},
		"description": "Repara 60 de vida a todos tus edificios en pie.",
		"target": &"none",
		"duration_ticks": 0,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 60,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"filo_consagrado": {
		"id": &"filo_consagrado",
		"name": "Filo Consagrado",
		"rarity": &"rara",
		"category": &"militar",
		"cost": {3: 10, 4: 10},
		"description": "Durante 90 s tus unidades hacen +4 de daño bruto.",
		"target": &"none",
		"duration_ticks": 900,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [[&"unit_damage", 4]],
	},
	&"muro_de_sombras": {
		"id": &"muro_de_sombras",
		"name": "Muro de Sombras",
		"rarity": &"rara",
		"category": &"defensa",
		"cost": {2: 20, 6: 5},
		"description": "Durante 90 s tus edificios tienen +3 de armadura y tus unidades +2 de armadura.",
		"target": &"none",
		"duration_ticks": 900,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [[&"building_armor", 3], [&"unit_armor", 2]],
	},
	&"lluvia_de_flechas": {
		"id": &"lluvia_de_flechas",
		"name": "Lluvia de Flechas",
		"rarity": &"rara",
		"category": &"habilidad",
		"cost": {1: 15, 4: 10},
		"description": "Hace 25 de daño físico a todos los enemigos descubiertos del mapa principal.",
		"target": &"none",
		"duration_ticks": 0,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 25,
		"damage_type": &"physical",
		"damage_scope": &"discovered",
		"damage_radius": 0,
		"modifiers": [],
	},
	&"marcha_de_ceniza": {
		"id": &"marcha_de_ceniza",
		"name": "Marcha de Ceniza",
		"rarity": &"rara",
		"category": &"trabajadores",
		"cost": {5: 20},
		"description": "Durante 60 s tus unidades se mueven un 40 % más rápido y tus trabajadores un 25 % más rápido.",
		"target": &"none",
		"duration_ticks": 600,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [[&"unit_speed_percent", 40], [&"worker_speed_percent", 25]],
	},
	&"corazon_del_reino": {
		"id": &"corazon_del_reino",
		"name": "Corazón del Reino",
		"rarity": &"epica",
		"category": &"defensa",
		"cost": {4: 30, 6: 10},
		"description": "Cura 80 de vida a todas tus unidades, repara 150 a tus edificios y da +3 de armadura a tus unidades durante 120 s.",
		"target": &"none",
		"duration_ticks": 1200,
		"gain": {},
		"heal_units": 80,
		"repair_buildings": 150,
		"reveal_radius": 0,
		"damage_amount": 0,
		"damage_type": &"physical",
		"damage_scope": &"none",
		"damage_radius": 0,
		"modifiers": [[&"unit_armor", 3]],
	},
	&"juicio_del_velo": {
		"id": &"juicio_del_velo",
		"name": "Juicio del Velo",
		"rarity": &"epica",
		"category": &"habilidad",
		"cost": {6: 12},
		"description": "Hace 60 de daño mágico a los enemigos descubiertos en radio 3 de la casilla objetivo y revela las casillas seguras ocultas en ese radio. Nunca revela peligros.",
		"target": &"cell",
		"duration_ticks": 0,
		"gain": {},
		"heal_units": 0,
		"repair_buildings": 0,
		"reveal_radius": 3,
		"damage_amount": 60,
		"damage_type": &"magic",
		"damage_scope": &"target_radius",
		"damage_radius": 3,
		"modifiers": [],
	},
}



static func has_card(card_id: StringName) -> bool:
	return CATALOG.has(card_id)


static func get_entry(card_id: StringName) -> Dictionary:
	if not CATALOG.has(card_id):
		return {}
	var entry: Dictionary = CATALOG[card_id]
	return entry.duplicate(true)


static func copies_of(card_id: StringName) -> int:
	var rarity: StringName = StringName(
			get_entry(card_id).get("rarity", &"comun"))
	if rarity == &"rara":
		return COPIES_RARE
	if rarity == &"epica":
		return COPIES_EPIC
	return COPIES_COMMON


## Mazo determinista barajado (28 cartas). El orden resultante es el
## mismo que el del espejo Python con la misma semilla: la lista se
## construye en ORDER y SeededRng.shuffle_ints no aplica a StringName,
## así que se barajan índices con Fisher-Yates idéntico.
static func build_deck(rng: SeededRng) -> Array[StringName]:
	var deck: Array[StringName] = []
	for card_id: StringName in ORDER:
		for i: int in range(copies_of(card_id)):
			deck.append(card_id)
	for i: int in range(deck.size() - 1, 0, -1):
		var j: int = rng.randbelow(i + 1)
		var tmp: StringName = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	return deck

