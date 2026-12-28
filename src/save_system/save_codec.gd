class_name SaveCodec
extends RefCounted
## Códec de guardado de Fase 7 (módulo save_system, lógica pura).
## Espejo de tests/reference/save_reference.py: mismo formato JSON
## versionado, mismo checksum SHA-256 sobre el payload canónico y
## mismas reglas de rechazo/migración.
##
## El grafo de estado (SettlementSim y todo lo que cuelga de él) se
## codifica con lista blanca de clases y preserva la identidad
## compartida con $id/$ref (sim.grid es game.grid, registry.world es
## sim.world). Diccionarios con claves enteras viajan como pares
## ($dict), PackedByteArray como base64 ($bytes), StringName como
## $name, PackedInt32Array como $ints y Rect2i como $rect.
##
## Exclusiones documentadas: GridData._neighbors (caché derivada, se
## reconstruye), la caché de puertas de la sim (se invalida) y
## WorldData.elevation/moisture cuantizadas a micro-unidades ($micro,
## solo presentación tras la generación; ninguna regla las lee).

const SAVE_FORMAT: String = "mines-and-kingdoms-save"
const SAVE_VERSION: int = 3
const SLOT_COUNT: int = 3
const AUTOSAVE_PERIOD_TICKS: int = 600
const MICRO: int = 1000000

const CLASS_IDS: Array[String] = [
	"SettlementSim", "WorldData", "GridData", "MinesweeperGame",
	"DiscoveryRegistry", "ResourceBank", "BuildingInstance",
	"Worker", "WorkerTask", "TaskQueue", "Creature", "MilitaryUnit",
	"EnemyUnit", "Projectile", "EnemyCamp", "DungeonInstance",
	"DungeonInterior", "DungeonChest", "DungeonTrap",
	"DungeonEnemy", "DungeonUnitState", "Expedition", "SeededRng",
	"CampaignState",
]

const TRANSIENT_FIELDS: Dictionary = {
	"SettlementSim": ["_gate_cells_cache", "_gate_cells_dirty"],
	"GridData": ["_neighbors"],
}

## Campos que la v1 no tenía: valor por defecto al migrar.
const V1_SIM_DEFAULTS: Dictionary = {
	"active_modifiers": [],
	"draft_queue": [],
	"active_draft": {},
	"completed_objectives": [],
	"impacts": [],
	"military_starving": false,
	"wave_warning_announced": false,
}

## Campos de campaña/dragón que la v2 no tenía (Fase 8): modo libre,
## sin dragón programado y contadores a cero. Los campos de dragón de
## EnemyUnit toman su defecto del dummy al decodificar.
const V2_SIM_DEFAULTS: Dictionary = {
	"campaign": null,
	"campaign_level_id": {"$name": ""},
	"campaign_outcome": {"$name": ""},
	"allowed_buildings": [],
	"allowed_units": [],
	"dungeon_count_override": -1,
	"fauna_cap_bonus": 0,
	"wave_interval_ticks": 3600,
	"camp_interval_ticks": 5400,
	"dragon_tick": 0,
	"dragon_reveal_percent": 0,
	"dragon_spawned": false,
	"dragon_defeated": false,
	"buildings_completed_count": 0,
	"units_recruited_count": 0,
	"cards_played_count": 0,
	"creatures_hunted_count": 0,
	"flags_placed_count": 0,
	"gather_orders_count": 0,
	"dungeons_entered_count": 0,
}

var _encode_ids: Dictionary = {}
var _decode_objects: Dictionary = {}
var error_reason: StringName = &""


# --- Documento ----------------------------------------------------------

static func build_metadata(sim: SettlementSim,
		difficulty_index: int, seed_value: int,
		saved_at_unix: int) -> Dictionary:
	return {
		"saved_at_unix": saved_at_unix,
		"difficulty_index": difficulty_index,
		"seed_value": seed_value,
		"width": sim.world.width,
		"height": sim.world.height,
		"tick": sim.tick_count,
		"play_seconds": sim.tick_count / 10,
		"next_wave_index": sim.next_wave_index,
		"active_wave_index": sim.active_wave_index,
		"kingdom_level": sim.kingdom_level(),
		"renown": sim.renown,
		"in_dungeon": sim.active_expedition != null,
		"campaign_level_id": String(sim.campaign_level_id),
		"campaign_outcome": String(sim.campaign_outcome),
		"campaign_unlocked": sim.campaign.unlocked_level_index
				if sim.campaign != null else -1,
		"campaign_completed": sim.campaign.campaign_completed
				if sim.campaign != null else false,
	}


func sim_to_document(sim: SettlementSim, difficulty_index: int,
		seed_value: int, saved_at_unix: int,
		stats: Dictionary) -> Dictionary:
	error_reason = &""
	_encode_ids = {}
	var payload: Dictionary = {
		"sim": _encode(sim),
		"presentation": {
			"difficulty_index": difficulty_index,
			"seed_value": seed_value,
			"stats": stats.duplicate(),
		},
	}
	if error_reason != &"":
		return {}
	return {
		"format": SAVE_FORMAT,
		"save_version": SAVE_VERSION,
		"metadata": build_metadata(sim, difficulty_index,
				seed_value, saved_at_unix),
		"checksum": payload_checksum(payload),
		"payload": payload,
	}


static func document_to_text(document: Dictionary) -> String:
	return JSON.stringify(document)


## Valida y devuelve el documento v3 (migrado si era v1/v2). En
## error devuelve {} y deja el motivo en error_reason.
func parse_document(text: String) -> Dictionary:
	error_reason = &""
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		error_reason = &"corrupt_json"
		return {}
	var document: Dictionary = parsed
	if String(document.get("format", SAVE_FORMAT)) != SAVE_FORMAT:
		error_reason = &"unknown_format"
		return {}
	if not (document.get("save_version") is int) \
			and not (document.get("save_version") is float):
		error_reason = &"invalid_structure"
		return {}
	var version: int = int(document["save_version"])
	if version > SAVE_VERSION:
		error_reason = &"version_future"
		return {}
	if version == 1:
		document = migrate_v1_to_v2(document)
		if document.is_empty():
			return {}
		version = 2
	if version == 2:
		document = migrate_v2_to_v3(document)
		if document.is_empty():
			return {}
	elif version != SAVE_VERSION:
		error_reason = &"version_unsupported"
		return {}
	var payload: Variant = document.get("payload")
	if not (payload is Dictionary) \
			or (not (payload as Dictionary).has("sim")
			and not (payload as Dictionary).has("campaign")):
		error_reason = &"invalid_structure"
		return {}
	if String(document.get("checksum", "")) \
			!= payload_checksum(payload):
		error_reason = &"checksum_mismatch"
		return {}
	return document


func migrate_v1_to_v2(document: Dictionary) -> Dictionary:
	var payload: Variant = document.get("payload")
	if not (payload is Dictionary) \
			or not (payload as Dictionary).has("sim"):
		error_reason = &"invalid_structure"
		return {}
	var sim_node: Variant = (payload as Dictionary)["sim"]
	if not (sim_node is Dictionary) \
			or String((sim_node as Dictionary).get("$obj", "")) \
			!= "SettlementSim":
		error_reason = &"invalid_structure"
		return {}
	var props: Dictionary = (sim_node as Dictionary).get("props", {})
	for name: String in V1_SIM_DEFAULTS.keys():
		if not props.has(name):
			var fallback: Variant = V1_SIM_DEFAULTS[name]
			if fallback is Array:
				fallback = (fallback as Array).duplicate()
			elif fallback is Dictionary:
				fallback = (fallback as Dictionary).duplicate()
			props[name] = fallback
	(sim_node as Dictionary)["props"] = props
	if not (payload as Dictionary).has("presentation"):
		(payload as Dictionary)["presentation"] = {
			"difficulty_index": 0, "seed_value": 0, "stats": {}}
	return {
		"format": SAVE_FORMAT,
		"save_version": 2,
		"metadata": {"migrated_from": 1},
		"checksum": payload_checksum(payload),
		"payload": payload,
	}


func migrate_v2_to_v3(document: Dictionary) -> Dictionary:
	var payload: Variant = document.get("payload")
	if not (payload is Dictionary) \
			or not (payload as Dictionary).has("sim"):
		error_reason = &"invalid_structure"
		return {}
	var sim_node: Variant = (payload as Dictionary)["sim"]
	if not (sim_node is Dictionary) \
			or String((sim_node as Dictionary).get("$obj", "")) \
			!= "SettlementSim":
		error_reason = &"invalid_structure"
		return {}
	var props: Dictionary = (sim_node as Dictionary).get("props", {})
	for name: String in V2_SIM_DEFAULTS.keys():
		if not props.has(name):
			var fallback: Variant = V2_SIM_DEFAULTS[name]
			if fallback is Array:
				fallback = (fallback as Array).duplicate()
			elif fallback is Dictionary:
				fallback = (fallback as Dictionary).duplicate()
			props[name] = fallback
	(sim_node as Dictionary)["props"] = props
	var metadata: Dictionary = document.get("metadata", {})
	if not metadata.has("migrated_from"):
		metadata["migrated_from"] = 2
	return {
		"format": SAVE_FORMAT,
		"save_version": 3,
		"metadata": metadata,
		"checksum": payload_checksum(payload),
		"payload": payload,
	}


## Perfil de campaña suelto (progreso entre niveles sin partida en
## curso): mismo documento versionado con checksum, payload
## {"campaign": estado codificado}.
func campaign_to_document(state: CampaignState,
		saved_at_unix: int) -> Dictionary:
	error_reason = &""
	_encode_ids = {}
	var payload: Dictionary = {"campaign": _encode(state)}
	if error_reason != &"":
		return {}
	return {
		"format": SAVE_FORMAT,
		"save_version": SAVE_VERSION,
		"metadata": {
			"saved_at_unix": saved_at_unix,
			"campaign_unlocked": state.unlocked_level_index,
			"campaign_completed": state.campaign_completed,
		},
		"checksum": payload_checksum(payload),
		"payload": payload,
	}


func campaign_from_document(document: Dictionary) -> CampaignState:
	error_reason = &""
	_decode_objects = {}
	var payload: Dictionary = document.get("payload", {})
	if not payload.has("campaign"):
		error_reason = &"invalid_structure"
		return null
	var state: Variant = _decode(payload["campaign"])
	if error_reason != &"" or not (state is CampaignState):
		if error_reason == &"":
			error_reason = &"invalid_structure"
		return null
	return state


## Devuelve {"sim": SettlementSim, "presentation": Dictionary} o {}
## con error_reason. Reconstruye lo derivado/transitorio.
func sim_from_document(document: Dictionary) -> Dictionary:
	error_reason = &""
	_decode_objects = {}
	var payload: Dictionary = document["payload"]
	var sim: Variant = _decode(payload["sim"])
	if error_reason != &"" or not (sim is SettlementSim):
		if error_reason == &"":
			error_reason = &"invalid_structure"
		return {}
	_fixup_loaded(sim)
	var presentation: Dictionary = {}
	var raw_presentation: Variant = payload.get("presentation", {})
	if raw_presentation is Dictionary:
		presentation = raw_presentation
	return {"sim": sim, "presentation": presentation}


func _fixup_loaded(sim: SettlementSim) -> void:
	sim._gate_cells_cache = {}
	sim._gate_cells_dirty = true
	var grid: GridData = sim.grid
	grid._neighbors.resize(grid.width * grid.height)
	for idx: int in range(grid.width * grid.height):
		grid._neighbors[idx] = grid._compute_neighbors(idx)
	if not sim.bank.resources_changed.is_connected(
			sim._on_bank_resources_changed):
		sim.bank.resources_changed.connect(
				sim._on_bank_resources_changed)


# --- Checksum canónico ----------------------------------------------------

static func canonical_json(value: Variant) -> String:
	if value == null:
		return "null"
	if value is bool:
		return "true" if value else "false"
	if value is int:
		return str(value)
	if value is float:
		# El payload no debería traer floats sueltos (van como
		# $float/$micro); se serializa de forma estable igualmente.
		return str(value)
	if value is String or value is StringName:
		return JSON.stringify(String(value))
	if value is Array:
		var parts: Array[String] = []
		for item: Variant in value:
			parts.append(canonical_json(item))
		return "[" + ",".join(parts) + "]"
	if value is Dictionary:
		var keys: Array = (value as Dictionary).keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool:
			return String(a) < String(b))
		var pairs: Array[String] = []
		for key: Variant in keys:
			pairs.append(JSON.stringify(String(key)) + ":"
					+ canonical_json((value as Dictionary)[key]))
		return "{" + ",".join(pairs) + "}"
	return JSON.stringify(String(value))


static func payload_checksum(payload: Dictionary) -> String:
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(canonical_json(payload).to_utf8_buffer())
	return context.finish().hex_encode()


static func autosave_due(last_autosave_tick: int, tick: int,
		pending_event_kinds: Array) -> bool:
	if tick - last_autosave_tick >= AUTOSAVE_PERIOD_TICKS:
		return true
	for kind: Variant in pending_event_kinds:
		if StringName(kind) in [&"wave_started", &"wave_cleared",
				&"dungeon_entered", &"dungeon_cleared",
				&"boss_phase_changed", &"boss_defeated",
				&"objective_completed", &"kingdom_level_up"]:
			return true
	return false


# --- Codificación ---------------------------------------------------------

func _encode(value: Variant) -> Variant:
	if error_reason != &"":
		return null
	if value == null or value is bool or value is int \
			or value is String:
		return value
	if value is StringName:
		return {"$name": String(value)}
	if value is float:
		return {"$float": str(value)}
	if value is PackedByteArray:
		return {"$bytes": Marshalls.raw_to_base64(value)}
	if value is PackedInt32Array:
		var ints: Array = []
		for item: int in value:
			ints.append(item)
		return {"$ints": ints}
	if value is PackedFloat64Array:
		var micro: Array = []
		for item: float in value:
			micro.append(int(round(item * float(MICRO))))
		return {"$micro": micro}
	if value is Rect2i:
		var rect: Rect2i = value
		return {"$rect": [rect.position.x, rect.position.y,
				rect.size.x, rect.size.y]}
	if value is Vector2i:
		var vec: Vector2i = value
		return {"$vec2i": [vec.x, vec.y]}
	if value is Array:
		var items: Array = []
		for item: Variant in value:
			items.append(_encode(item))
		return items
	if value is Dictionary:
		var pairs: Array = []
		for key: Variant in (value as Dictionary).keys():
			pairs.append([_encode(key),
					_encode((value as Dictionary)[key])])
		return {"$dict": pairs}
	if value is Object:
		return _encode_object(value)
	error_reason = &"unserializable_type"
	return null


func _encode_object(obj: Object) -> Variant:
	var instance_id: int = obj.get_instance_id()
	if _encode_ids.has(instance_id):
		return {"$ref": int(_encode_ids[instance_id])}
	var script: Script = obj.get_script()
	var class_id: String = script.get_global_name() \
			if script != null else ""
	if not CLASS_IDS.has(class_id):
		error_reason = &"unserializable_type"
		return null
	var ref_id: int = _encode_ids.size() + 1
	_encode_ids[instance_id] = ref_id
	var transient: Array = TRANSIENT_FIELDS.get(class_id, [])
	var props: Dictionary = {}
	for entry: Dictionary in obj.get_property_list():
		if int(entry.get("usage", 0)) \
				& PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var name: String = String(entry["name"])
		if transient.has(name):
			continue
		props[name] = _encode(obj.get(name))
	return {"$obj": class_id, "$id": ref_id, "props": props}


# --- Decodificación -------------------------------------------------------

func _decode(value: Variant) -> Variant:
	if error_reason != &"":
		return null
	if value == null or value is bool or value is String:
		return value
	if value is int:
		return value
	if value is float:
		# JSON de Godot parsea números como float si traen decimal;
		# los enteros del payload vuelven como int o float entero.
		var as_int: int = int(value)
		return as_int if float(as_int) == value else value
	if value is Array:
		var items: Array = []
		for item: Variant in value:
			items.append(_decode(item))
		return items
	if value is Dictionary:
		return _decode_tagged(value)
	error_reason = &"invalid_structure"
	return null


func _decode_tagged(value: Dictionary) -> Variant:
	if value.has("$ref"):
		var ref_id: int = int(value["$ref"])
		if not _decode_objects.has(ref_id):
			error_reason = &"invalid_reference"
			return null
		return _decode_objects[ref_id]
	if value.has("$obj"):
		return _decode_object(value)
	if value.has("$dict"):
		var result: Dictionary = {}
		for pair: Variant in value["$dict"]:
			var items: Array = pair
			result[_decode(items[0])] = _decode(items[1])
		return result
	if value.has("$tuple") or value.has("$set"):
		var key: String = "$tuple" if value.has("$tuple") else "$set"
		var items: Array = []
		for item: Variant in value[key]:
			items.append(_decode(item))
		return items
	if value.has("$bytes"):
		return Marshalls.base64_to_raw(String(value["$bytes"]))
	if value.has("$ints"):
		var ints: PackedInt32Array = PackedInt32Array()
		for item: Variant in value["$ints"]:
			ints.append(int(item))
		return ints
	if value.has("$micro"):
		var floats: PackedFloat64Array = PackedFloat64Array()
		for item: Variant in value["$micro"]:
			floats.append(float(int(item)) / float(MICRO))
		return floats
	if value.has("$name"):
		return StringName(String(value["$name"]))
	if value.has("$float"):
		return float(String(value["$float"]))
	if value.has("$rect"):
		var r: Array = value["$rect"]
		return Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
	if value.has("$vec2i"):
		var v: Array = value["$vec2i"]
		return Vector2i(int(v[0]), int(v[1]))
	error_reason = &"invalid_structure"
	return null


func _decode_object(value: Dictionary) -> Variant:
	var class_id: String = String(value.get("$obj", ""))
	if not CLASS_IDS.has(class_id):
		error_reason = &"unknown_class"
		return null
	var props: Variant = value.get("props")
	if not (props is Dictionary):
		error_reason = &"invalid_structure"
		return null
	var ref_id: int = int(value.get("$id", -1))
	if ref_id < 0 or _decode_objects.has(ref_id):
		error_reason = &"invalid_reference"
		return null
	var obj: Object = _make_dummy(class_id)
	if obj == null:
		error_reason = &"unknown_class"
		return null
	_decode_objects[ref_id] = obj
	for name: String in (props as Dictionary).keys():
		_set_property(obj, name, _decode((props as Dictionary)[name]))
		if error_reason != &"":
			return null
	return obj


func _set_property(obj: Object, name: String, value: Variant) -> void:
	var current: Variant = obj.get(name)
	# Arreglos tipados: assign convierte el Array decodificado.
	if current is Array and (current as Array).is_typed() \
			and value is Array:
		(current as Array).assign(value)
		obj.set(name, current)
		return
	obj.set(name, value)


## Instancia dummy con argumentos seguros; todas sus propiedades se
## sobrescriben con las del guardado inmediatamente después.
func _make_dummy(class_id: String) -> Object:
	match class_id:
		"SeededRng":
			return SeededRng.new(1)
		"WorldData":
			return WorldData.new(1, 1, 0)
		"GridData":
			return GridData.new(1, 1)
		"MinesweeperGame":
			return MinesweeperGame.new(1, 1, 0, 0)
		"DiscoveryRegistry":
			return DiscoveryRegistry.new(WorldData.new(1, 1, 0))
		"ResourceBank":
			return ResourceBank.new()
		"BuildingInstance":
			return BuildingInstance.new(1, &"house", 0, 1, 1, 1,
					&"site")
		"Worker":
			return Worker.new(1, 0, 24)
		"WorkerTask":
			return WorkerTask.new(1, WorkerTask.Type.GATHER, 0, 1,
					-1, -1)
		"TaskQueue":
			return TaskQueue.new()
		"Creature":
			return Creature.new(1, &"brumol", 0, 24)
		"MilitaryUnit":
			return MilitaryUnit.new(1, &"guerrero", 0, 24)
		"EnemyUnit":
			return EnemyUnit.new(1, &"trasgo", 0, 24)
		"Projectile":
			return Projectile.new(1, &"player", 0, 0, &"enemy", 1,
					0, 0, 100, 1, &"physical", 0, &"arquero")
		"EnemyCamp":
			var guard_ids: Array[int] = []
			return EnemyCamp.new(1, 0, guard_ids)
		"DungeonInstance":
			return DungeonInstance.new(1, 0, &"cripta_bosque", 1, 0)
		"DungeonInterior":
			return DungeonInterior.new(1, 1, &"cripta_bosque", 1, 0)
		"DungeonChest":
			return DungeonChest.new(1, 0)
		"DungeonTrap":
			return DungeonTrap.new(1, 0, &"pinchos")
		"DungeonEnemy":
			return DungeonEnemy.new(1, &"trasgo", 0, 24,
					{"hp": 1})
		"DungeonUnitState":
			return DungeonUnitState.new(1, 0, 24)
		"Expedition":
			var unit_ids: Array[int] = []
			return Expedition.new(1, unit_ids)
		"CampaignState":
			return CampaignState.new()
		"SettlementSim":
			var world: WorldData = WorldData.new(24, 18, 0)
			world.start_cell = 0
			var grid: GridData = GridData.new(24, 18)
			var game: MinesweeperGame = MinesweeperGame.new(
					24, 18, 0, 0)
			game.grid = grid
			var registry: DiscoveryRegistry = \
					DiscoveryRegistry.new(world)
			return SettlementSim.new(world, grid, game, registry, 100)
	return null
