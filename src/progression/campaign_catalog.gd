class_name CampaignCatalog
extends RefCounted
## Catálogo puro de la campaña de Fase 8: seis regiones en orden, de
## campamento pequeño a fortaleza, con el dragón como clímax. Cada
## nivel declara semilla, tamaño, sesgo de bioma (miliunidades que
## WorldGenerator aplica antes de clasificar), densidad de peligros,
## modificadores reales de simulación, desbloqueos de edificios y
## unidades, objetivos verificables en la sim y recompensa. Nada de
## lo que dice un texto promete un sistema que no exista: cada
## objetivo es una métrica que SettlementSim mide de verdad.
##
## Índices de recurso = WorldData.ResourceType (1 madera, 2 piedra,
## 3 hierro, 4 oro, 5 alimento, 6 cristal).

const LEVEL_ORDER: Array[StringName] = [
	&"vigilia_nace", &"bosque_ceniza", &"pantano_velo",
	&"marca_piedra", &"nieve_vigilia", &"corona_ceniza",
]

const LEVELS: Dictionary = {
	&"vigilia_nace": {
		"name": "I. Nace la Vigilia",
		"region": "Valle de la Vigilia",
		"biome_label": "Pradera y bosque claro",
		"seed": 8101, "width": 24, "height": 18,
		"density_percent": 10, "wave_percent": 60,
		"first_wave_tick": 7200, "wave_interval_ticks": 5400,
		"camp_first_tick": 14400, "camp_interval_ticks": 9000,
		"dungeon_count": 1, "fauna_cap_bonus": 0,
		"bias": {"elevation": 0, "moisture": -40, "temperature": 0},
		"start_bonus": {1: 40, 5: 30},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks"],
		"allowed_units": [&"guerrero", &"arquero"],
		"objectives": [
			{"kind": &"reveal_percent", "target": 75},
			{"kind": &"buildings_built", "target": 4},
		],
		"reward": {1: 40, 4: 20},
		"dragon_tick": 0, "dragon_reveal_percent": 0,
		"intro": "Tres trabajadores, un centro de mando y un valle "
			+ "que aún no sabe tu nombre. La Vigilia nace aquí: "
			+ "revela la tierra, lee sus números y levanta las "
			+ "primeras paredes antes de que la ceniza te encuentre.",
		"outro": "El valle ya tiene bandera. Al norte, el bosque "
			+ "respira humo: la Ceniza ha notado tu fuego.",
	},
	&"bosque_ceniza": {
		"name": "II. El Bosque de Ceniza",
		"region": "Bosque de Ceniza",
		"biome_label": "Bosque denso",
		"seed": 8202, "width": 32, "height": 24,
		"density_percent": 12, "wave_percent": 80,
		"first_wave_tick": 3600, "wave_interval_ticks": 4800,
		"camp_first_tick": 7200, "camp_interval_ticks": 7200,
		"dungeon_count": 2, "fauna_cap_bonus": 2,
		"bias": {"elevation": 0, "moisture": 140, "temperature": -20},
		"start_bonus": {1: 30, 4: 20},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks", &"mine", &"workshop", &"watchtower"],
		"allowed_units": [&"guerrero", &"arquero", &"explorador",
			&"lancero"],
		"objectives": [
			{"kind": &"reveal_percent", "target": 45},
			{"kind": &"waves_cleared", "target": 1},
		],
		"reward": {2: 40, 6: 4},
		"dragon_tick": 0, "dragon_reveal_percent": 0,
		"intro": "Los pinos negros guardan vetas y emboscadas. "
			+ "Exploradores de niebla y lanceros de la Marca se "
			+ "unen a la Vigilia; la primera oleada ya huele tu humo.",
		"outro": "El bosque calla, pero no duerme. El Velo cubre "
			+ "el pantano del sur y algo se mueve bajo el agua negra.",
	},
	&"pantano_velo": {
		"name": "III. El Pantano del Velo",
		"region": "Pantano del Velo",
		"biome_label": "Pantano y agua negra",
		"seed": 8303, "width": 40, "height": 30,
		"density_percent": 13, "wave_percent": 95,
		"first_wave_tick": 3600, "wave_interval_ticks": 4500,
		"camp_first_tick": 5400, "camp_interval_ticks": 6600,
		"dungeon_count": 4, "fauna_cap_bonus": 3,
		"bias": {"elevation": -20, "moisture": 180, "temperature": 20},
		"start_bonus": {5: 40, 6: 5},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks", &"mine", &"workshop", &"watchtower",
			&"defensive_tower", &"wall", &"gate"],
		"allowed_units": [&"guerrero", &"arquero", &"explorador",
			&"lancero", &"caballeria"],
		"objectives": [
			{"kind": &"dungeons_cleared", "target": 1},
			{"kind": &"reveal_percent", "target": 40},
		],
		"reward": {3: 40, 4: 40},
		"dragon_tick": 0, "dragon_reveal_percent": 0,
		"intro": "Templos hundidos guardan reliquias del Velo. "
			+ "Levanta murallas y torres, entra en una mazmorra y "
			+ "vuelve con algo que valga la pena enterrar contigo.",
		"outro": "La reliquia pesa como una promesa. En la Marca "
			+ "de Piedra, los campamentos enemigos ya afilan el asedio.",
	},
	&"marca_piedra": {
		"name": "IV. La Marca de Piedra",
		"region": "Marca de Piedra",
		"biome_label": "Montaña y cantera",
		"seed": 8404, "width": 40, "height": 30,
		"density_percent": 14, "wave_percent": 110,
		"first_wave_tick": 3000, "wave_interval_ticks": 4200,
		"camp_first_tick": 4500, "camp_interval_ticks": 6000,
		"dungeon_count": 4, "fauna_cap_bonus": 2,
		"bias": {"elevation": 70, "moisture": -40, "temperature": -40},
		"start_bonus": {2: 60, 3: 30},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks", &"mine", &"workshop", &"watchtower",
			&"defensive_tower", &"wall", &"gate", &"smithy"],
		"allowed_units": [&"guerrero", &"arquero", &"explorador",
			&"lancero", &"caballeria", &"mago"],
		"objectives": [
			{"kind": &"camps_cleared", "target": 1},
			{"kind": &"waves_cleared", "target": 2},
		],
		"reward": {3: 50, 6: 8},
		"dragon_tick": 0, "dragon_reveal_percent": 0,
		"intro": "La herrería enciende su fragua y los magos del "
			+ "Velo bajan de la torre. Rompe un campamento enemigo "
			+ "y aguanta dos oleadas: la Marca no se regala.",
		"outro": "La piedra recuerda tu nombre. Al norte, la nieve "
			+ "de la Vigilia cubre tumbas que aún no son tuyas.",
	},
	&"nieve_vigilia": {
		"name": "V. La Nieve de la Vigilia",
		"region": "Nieve de la Vigilia",
		"biome_label": "Nieve y bosque helado",
		"seed": 8505, "width": 48, "height": 36,
		"density_percent": 15, "wave_percent": 125,
		"first_wave_tick": 3000, "wave_interval_ticks": 3900,
		"camp_first_tick": 4500, "camp_interval_ticks": 5400,
		"dungeon_count": 6, "fauna_cap_bonus": 3,
		"bias": {"elevation": 30, "moisture": 40, "temperature": -180},
		"start_bonus": {4: 60, 6: 8},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks", &"mine", &"workshop", &"watchtower",
			&"defensive_tower", &"wall", &"gate", &"smithy"],
		"allowed_units": [&"guerrero", &"arquero", &"explorador",
			&"lancero", &"caballeria", &"mago"],
		"objectives": [
			{"kind": &"waves_cleared", "target": 3},
			{"kind": &"relics_owned", "target": 1},
		],
		"reward": {1: 80, 2: 80, 3: 40, 4: 80, 5: 80, 6: 12},
		"dragon_tick": 0, "dragon_reveal_percent": 0,
		"intro": "Tu campamento ya es fortaleza y la Ceniza lo sabe. "
			+ "Tres oleadas y una reliquia en mano: si la nieve no "
			+ "te entierra, la Corona te espera despierta.",
		"outro": "La fortaleza aguanta. Sobre el volcán, una sombra "
			+ "con alas tapa el sol: Vharok ha olido tu reino.",
	},
	&"corona_ceniza": {
		"name": "VI. La Corona de Ceniza",
		"region": "Corona de Ceniza",
		"biome_label": "Volcán, desierto y ceniza",
		"seed": 8606, "width": 48, "height": 36,
		"density_percent": 15, "wave_percent": 130,
		"first_wave_tick": 3600, "wave_interval_ticks": 4200,
		"camp_first_tick": 5400, "camp_interval_ticks": 6000,
		"dungeon_count": 5, "fauna_cap_bonus": 4,
		"bias": {"elevation": 50, "moisture": -120, "temperature": 120},
		"start_bonus": {1: 80, 2: 80, 3: 40, 4: 80, 5: 80, 6: 12},
		"allowed_buildings": [&"house", &"warehouse", &"farm",
			&"barracks", &"mine", &"workshop", &"watchtower",
			&"defensive_tower", &"wall", &"gate", &"smithy"],
		"allowed_units": [&"guerrero", &"arquero", &"explorador",
			&"lancero", &"caballeria", &"mago"],
		"objectives": [
			{"kind": &"dragon_defeated", "target": 1},
		],
		"reward": {4: 300, 6: 30},
		"dragon_tick": 5400, "dragon_reveal_percent": 50,
		"intro": "Vharok, la Corona de Ceniza, desciende a cobrar el "
			+ "reino que levantaste. Llega a los 9 minutos o cuando "
			+ "reveles el 50 % de la tierra, lo que pase primero. "
			+ "Arqueros y magos lo alcanzan en vuelo; en tierra, "
			+ "las lanzas encuentran su vientre.",
		"outro": "La Corona cae y la ceniza se vuelve tierra. "
			+ "La Vigilia, que nació con tres trabajadores, "
			+ "amanece como reino.",
	},
}

## Pasos del tutorial progresivo. Avanza solo con la acción real
## (evento que SettlementSim registra); es saltable y persiste en el
## estado de campaña entre niveles.
const TUTORIAL_STEPS: Array = [
	{"event": &"tile_revealed",
		"title": "Revela la tierra",
		"text": "Haz clic en una casilla oculta junto a tu campamento. "
			+ "El número dice cuántos peligros la tocan: es exacto, "
			+ "siempre."},
	{"event": &"flag_placed",
		"title": "Marca un peligro",
		"text": "Clic derecho (o modo bandera) sobre una casilla que "
			+ "sospeches peligrosa. La bandera te protege de "
			+ "revelarla por error."},
	{"event": &"gather_ordered",
		"title": "Recolecta",
		"text": "Clic en un depósito descubierto (madera, piedra, "
			+ "alimento…) y un trabajador irá por él. También "
			+ "recolectan solos si la auto-asignación está activa."},
	{"event": &"house_built",
		"title": "Construye una casa",
		"text": "En el panel Construir elige Casa y colócala en una "
			+ "casilla revelada. Más casas, más población."},
	{"event": &"barracks_built",
		"title": "Levanta el cuartel",
		"text": "Construye un Cuartel para reclutar soldados. Sin "
			+ "ejército cerca, revelar un peligro es derrota."},
	{"event": &"unit_recruited",
		"title": "Recluta un soldado",
		"text": "Selecciona el cuartel construido y recluta un "
			+ "Guerrero o un Arquero. Con ejército a 3 casillas, un "
			+ "peligro revelado se vuelve emboscada, no derrota."},
	{"event": &"creature_hunted",
		"title": "Caza una criatura",
		"text": "Clic en una criatura y pulsa Cazar: su botín entra "
			+ "a tu almacén. Algunas se defienden."},
	{"event": &"card_played",
		"title": "Juega una carta",
		"text": "En el panel de cartas, juega una de tu mano. Cada "
			+ "carta cuesta recursos y hace exactamente lo que dice."},
	{"event": &"dungeon_entered",
		"title": "Entra en una mazmorra",
		"text": "Descubre una entrada de mazmorra, selecciónala y "
			+ "entra con hasta 6 soldados cercanos. Dentro, los "
			+ "números cuentan trampas activas."},
	{"event": &"wave_cleared",
		"title": "Rechaza una oleada",
		"text": "Las oleadas se anuncian antes de llegar. Manda tu "
			+ "ejército con clic derecho y defiende el centro de "
			+ "mando: si cae, cae el reino."},
]

## Ayudas contextuales de una sola vez (primera vez que pasan).
const CONTEXT_HINTS: Dictionary = {
	&"first_ambush": "¡Emboscada! Tu ejército cercano convirtió el "
		+ "peligro en combate: el protector más cercano recibió el "
		+ "golpe y los números se recalcularon exactos. Sin ejército "
		+ "a 3 casillas (5 el explorador), habría sido derrota.",
	&"first_boss": "Un jefe encabeza la oleada. Su barra de vida "
		+ "está arriba; a mitad de vida llama esbirros y al final "
		+ "entra en furia con un golpe en área telegrafiado: sal "
		+ "del círculo marcado.",
	&"first_relic": "Reliquia conseguida: su efecto es permanente "
		+ "y viaja contigo entre regiones de la campaña. Mírala en "
		+ "el panel de reliquias.",
	&"dragon_arrived": "¡Vharok desciende! En vuelo solo lo alcanzan "
		+ "arqueros, magos y torres; el cuerpo a cuerpo no llega. "
		+ "Su aliento se telegrafía: sal del círculo. Cuando "
		+ "aterriza, los lanceros hacen daño extra a su vientre.",
	&"dragon_breath": "El círculo rojo es el aliento de Vharok: "
		+ "mueve tus unidades fuera antes de que sople.",
}


static func has_level(level_id: StringName) -> bool:
	return LEVELS.has(level_id)


static func get_level(level_id: StringName) -> Dictionary:
	return LEVELS.get(level_id, {})


static func level_index(level_id: StringName) -> int:
	return LEVEL_ORDER.find(level_id)


static func objective_label(kind: StringName, target: int) -> String:
	match kind:
		&"reveal_percent":
			return "Revela el %d %% de la tierra jugable" % target
		&"buildings_built":
			return "Completa %d edificios" % target
		&"waves_cleared":
			return "Rechaza %d oleada(s)" % target
		&"camps_cleared":
			return "Destruye %d campamento(s) enemigo(s)" % target
		&"dungeons_cleared":
			return "Limpia %d mazmorra(s)" % target
		&"relics_owned":
			return "Posee %d reliquia(s)" % target
		&"dragon_defeated":
			return "Derrota a Vharok, la Corona de Ceniza"
		&"units_alive":
			return "Mantén %d soldado(s) en pie" % target
	return "%s × %d" % [String(kind), target]


static func tutorial_step_count() -> int:
	return TUTORIAL_STEPS.size()


static func tutorial_step(index: int) -> Dictionary:
	if index < 0 or index >= TUTORIAL_STEPS.size():
		return {}
	return TUTORIAL_STEPS[index]
