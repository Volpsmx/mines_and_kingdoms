class_name SaveManager
extends RefCounted
## Ranuras de guardado de Fase 7 (módulo save_system).
## Espejo de tests/reference/save_reference.py (SaveSlots):
## slot_1..3 + autosave en user://saves/, escritura atómica
## (temporal + renombrado) con copia .bak de la versión anterior.
## Si el archivo principal está corrupto y la copia es válida, se
## carga la copia y se dice (recovered); nunca se inventan datos.
##
## Contrato (docs/02): save_slot / load_slot / list_slots con
## save_version en el documento; emite a EventBus game_saved,
## game_loaded y save_corrupted (slot 0 = autosave).

const SAVE_DIR: String = "user://saves"
const AUTOSAVE_SLOT: int = 0

var _codec: SaveCodec = SaveCodec.new()
var last_error: StringName = &""


func _slot_path(slot: int) -> String:
	if slot == AUTOSAVE_SLOT:
		return SAVE_DIR + "/autosave.json"
	if slot >= 1 and slot <= SaveCodec.SLOT_COUNT:
		return SAVE_DIR + "/slot_%d.json" % slot
	return ""


## Guarda la sim en la ranura. Devuelve los metadatos o {} con
## last_error si algo falló (la partida anterior queda intacta).
func save_slot(slot: int, sim: SettlementSim,
		difficulty_index: int, seed_value: int,
		stats: Dictionary) -> Dictionary:
	last_error = &""
	var path: String = _slot_path(slot)
	if path == "" or sim == null:
		last_error = &"invalid_slot"
		return {}
	var document: Dictionary = _codec.sim_to_document(sim,
			difficulty_index, seed_value,
			int(Time.get_unix_time_from_system()), stats)
	if document.is_empty():
		last_error = _codec.error_reason
		return {}
	if DirAccess.make_dir_recursive_absolute(SAVE_DIR) != OK \
			and not DirAccess.dir_exists_absolute(SAVE_DIR):
		last_error = &"unwritable"
		return {}
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path,
			FileAccess.WRITE)
	if file == null:
		last_error = &"unwritable"
		return {}
	file.store_string(SaveCodec.document_to_text(document))
	file.flush()
	file.close()
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	if DirAccess.rename_absolute(tmp_path, path) != OK:
		last_error = &"unwritable"
		return {}
	EventBus.game_saved.emit(slot)
	return document["metadata"]


## Carga la ranura: {"sim", "presentation", "recovered"} o {} con
## last_error (slot_empty, corrupt_json, checksum_mismatch,
## version_future, unknown_class, invalid_structure...).
func load_slot(slot: int) -> Dictionary:
	last_error = &""
	var path: String = _slot_path(slot)
	if path == "":
		last_error = &"invalid_slot"
		return {}
	if not FileAccess.file_exists(path):
		last_error = &"slot_empty"
		return {}
	var result: Dictionary = _load_path(path)
	if not result.is_empty():
		result["recovered"] = false
		EventBus.game_loaded.emit(slot)
		return result
	var main_error: StringName = last_error
	EventBus.save_corrupted.emit(slot)
	if FileAccess.file_exists(path + ".bak"):
		result = _load_path(path + ".bak")
		if not result.is_empty():
			result["recovered"] = true
			EventBus.game_loaded.emit(slot)
			return result
	last_error = main_error
	return {}


func _load_path(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = &"unreadable"
		return {}
	var text: String = file.get_as_text()
	file.close()
	var document: Dictionary = _codec.parse_document(text)
	if document.is_empty():
		last_error = _codec.error_reason
		return {}
	var result: Dictionary = _codec.sim_from_document(document)
	if result.is_empty():
		last_error = _codec.error_reason
		return {}
	return result


func delete_slot(slot: int) -> bool:
	var path: String = _slot_path(slot)
	if path == "":
		last_error = &"invalid_slot"
		return false
	var removed: bool = false
	for candidate: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
			removed = true
	return removed


## Metadatos visibles sin cargar la partida; {} si vacía y
## {"corrupt": motivo} si el archivo no valida.
func slot_info(slot: int) -> Dictionary:
	var path: String = _slot_path(slot)
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"corrupt": "unreadable"}
	var text: String = file.get_as_text()
	file.close()
	var document: Dictionary = _codec.parse_document(text)
	if document.is_empty():
		return {"corrupt": String(_codec.error_reason)}
	var info: Dictionary = (document.get("metadata", {}) as Dictionary) \
			.duplicate()
	info["save_version"] = int(document["save_version"])
	return info


## [slot_1, slot_2, slot_3, autosave] como diccionarios de metadatos.
func list_slots() -> Array:
	var result: Array = []
	for slot: int in range(1, SaveCodec.SLOT_COUNT + 1):
		result.append(slot_info(slot))
	result.append(slot_info(AUTOSAVE_SLOT))
	return result


func has_autosave() -> bool:
	return FileAccess.file_exists(_slot_path(AUTOSAVE_SLOT))


const CAMPAIGN_PATH: String = SAVE_DIR + "/campaign.json"


## Perfil de campaña (progreso entre niveles) con la misma
## escritura atómica y copia .bak que las ranuras.
func save_campaign_profile(state: CampaignState) -> bool:
	last_error = &""
	if state == null:
		last_error = &"invalid_slot"
		return false
	var document: Dictionary = _codec.campaign_to_document(state,
			int(Time.get_unix_time_from_system()))
	if document.is_empty():
		last_error = _codec.error_reason
		return false
	if DirAccess.make_dir_recursive_absolute(SAVE_DIR) != OK \
			and not DirAccess.dir_exists_absolute(SAVE_DIR):
		last_error = &"unwritable"
		return false
	var tmp_path: String = CAMPAIGN_PATH + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		last_error = &"unwritable"
		return false
	file.store_string(SaveCodec.document_to_text(document))
	file.flush()
	file.close()
	if FileAccess.file_exists(CAMPAIGN_PATH):
		DirAccess.rename_absolute(CAMPAIGN_PATH, CAMPAIGN_PATH + ".bak")
	if DirAccess.rename_absolute(tmp_path, CAMPAIGN_PATH) != OK:
		last_error = &"unwritable"
		return false
	return true


## Estado de campaña guardado o null si no hay perfil válido
## (recupera la copia .bak si el principal está corrupto).
func load_campaign_profile() -> CampaignState:
	last_error = &""
	for path: String in [CAMPAIGN_PATH, CAMPAIGN_PATH + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var file: FileAccess = FileAccess.open(path, FileAccess.READ)
		if file == null:
			continue
		var text: String = file.get_as_text()
		file.close()
		var document: Dictionary = _codec.parse_document(text)
		if document.is_empty():
			last_error = _codec.error_reason
			continue
		var state: CampaignState = \
				_codec.campaign_from_document(document)
		if state != null:
			last_error = &""
			return state
		last_error = _codec.error_reason
	return null
