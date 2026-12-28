class_name CampaignState
extends RefCounted
## Estado persistente de la campaña (Fase 8): desbloqueos, niveles
## completados, reliquias y cartas que viajan entre regiones,
## recompensa pendiente, tutorial y ayudas ya vistas. Viaja dentro
## del guardado versionado (en la sim de la ranura y en el perfil de
## campaña), así que es lógica pura serializable: solo tipos básicos.
##
## Reglas de viaje entre niveles (documentadas en el diseño):
## - Las reliquias viajan siempre (son únicas y permanentes).
## - Viajan hasta 3 cartas de la mano al completar el nivel.
## - Los recursos no viajan, salvo la recompensa del nivel, que se
##   suma como bonus inicial del siguiente.

const MAX_CARRIED_CARDS: int = 3

var unlocked_level_index: int = 0
var completed_levels: Array = []  # Array[StringName]
var current_level_id: StringName = &""
var campaign_completed: bool = false
var carried_relics: Array = []  # Array[StringName]
var carried_cards: Array = []  # Array[StringName], máx 3
var pending_bonus: Dictionary = {}  # recurso -> cantidad
var tutorial_step: int = 0
var tutorial_skipped: bool = false
var hints_seen: Array = []  # Array[StringName]


func duplicate_state() -> CampaignState:
	var copy := CampaignState.new()
	copy.unlocked_level_index = unlocked_level_index
	copy.completed_levels = completed_levels.duplicate()
	copy.current_level_id = current_level_id
	copy.campaign_completed = campaign_completed
	copy.carried_relics = carried_relics.duplicate()
	copy.carried_cards = carried_cards.duplicate()
	copy.pending_bonus = pending_bonus.duplicate()
	copy.tutorial_step = tutorial_step
	copy.tutorial_skipped = tutorial_skipped
	copy.hints_seen = hints_seen.duplicate()
	return copy


func is_unlocked(index: int) -> bool:
	return index >= 0 and index <= unlocked_level_index \
		and index < CampaignCatalog.LEVEL_ORDER.size()


func is_completed(level_id: StringName) -> bool:
	return completed_levels.has(level_id)


## Marca el nivel completado, desbloquea el siguiente y guarda lo
## que viaja. Devuelve true si es la primera vez que se completa.
func complete_level(level_id: StringName, relics: Array,
		hand: Array, reward: Dictionary) -> bool:
	var first_time: bool = not completed_levels.has(level_id)
	if first_time:
		completed_levels.append(level_id)
	var index: int = CampaignCatalog.level_index(level_id)
	if index >= 0:
		unlocked_level_index = maxi(unlocked_level_index,
			mini(index + 1, CampaignCatalog.LEVEL_ORDER.size() - 1))
		if index == CampaignCatalog.LEVEL_ORDER.size() - 1:
			campaign_completed = true
	carried_relics = relics.duplicate()
	carried_cards = hand.slice(0, MAX_CARRIED_CARDS)
	pending_bonus = reward.duplicate()
	return first_time


func tutorial_active() -> bool:
	return not tutorial_skipped \
		and tutorial_step < CampaignCatalog.tutorial_step_count()


## Avanza solo si el evento es el del paso actual. Devuelve true si
## avanzó (la presentación refresca el panel).
func note_tutorial_event(event: StringName) -> bool:
	if not tutorial_active():
		return false
	var step: Dictionary = CampaignCatalog.tutorial_step(tutorial_step)
	if step.get("event", &"") != event:
		return false
	tutorial_step += 1
	return true


func skip_tutorial() -> void:
	tutorial_skipped = true


## true solo la primera vez que se pide la ayuda.
func note_hint(hint_id: StringName) -> bool:
	if hints_seen.has(hint_id):
		return false
	hints_seen.append(hint_id)
	return true
