extends Node2D
## Coordinador de la escena principal de Fases 3-5: genera la partida
## (MatchGenerator), crea la SettlementSim tras revelar el
## campamento y conecta lógica pura con presentación (BoardView +
## GameHud + Minimap), cámara y controles PC/Android. No contiene
## reglas: revelar/marcar/victoria los decide minesweeper; economía,
## construcción y trabajadores los decide SettlementSim. Aquí solo
## se traducen clics a órdenes y estado a snapshots de dibujo.
## Fase 5: entradas de mazmorra descubiertas, vista interior
## jugable con cámara propia y restauración de la exterior, cartas
## con objetivo sobre el mapa exterior (también desde dentro:
## la vista sale a apuntar y vuelve), draft, reliquias, renombre/
## objetivos, XP y puerta. El exterior sigue tickeando dentro y
## sus avisos (oleada/ataque) se muestran igual. Ningún snapshot
## filtra entradas sin descubrir ni enemigos/trampas no visibles:
## el guardián solo se expone si su casilla es visible.
##
## Tiempo: la sim avanza con acumulador fijo de 0.1 s
## (SettlementSim.TICKS_PER_SECOND), máximo 5 pasos por frame; el
## exceso se descarta para no entrar en espiral tras un tirón. La
## pausa detiene la sim (y la animación), la cámara sigue libre y
## la selección se puede inspeccionar; las órdenes en pausa se
## rechazan con mensaje. Al ganar o perder la partida de
## buscaminas la sim se detiene: la partida terminó y seguir la
## economía sin tablero sería incoherente; nueva partida resetea
## sim, selección, modo, pausa, paneles y temporizadores.
##
## Redibujo: cada frame solo si hay trabajadores en movimiento
## (interpolación visual entre ticks); a ~8 fps si hay animación
## visible (agua/humo/trabajo); en reposo solo tras cambios.

## Densidad de peligros sobre casillas jugables (no bloqueadas).
## Fase 2: 12/14/15 %; con terreno bloqueado, densidades mayores
## hacen el tablero irresoluble por deducción con demasiada
## frecuencia (medido en docs/08-validacion-fase2.md).
const DIFFICULTIES: Array[Dictionary] = [
	{"width": 24, "height": 18, "density": 0.12, "wave_percent": 80},
	{"width": 40, "height": 30, "density": 0.14, "wave_percent": 100},
	{"width": 64, "height": 48, "density": 0.15, "wave_percent": 130},
]
const CAMERA_SPEED: float = 700.0
const ZOOM_MIN: float = 0.30
const ZOOM_MAX: float = 2.50
const DRAG_THRESHOLD: float = 8.0
const LONG_PRESS_SECONDS: float = 0.45
const SIM_STEP_SECONDS: float = 0.1
const SIM_MAX_STEPS_PER_FRAME: int = 5
const ANIM_REDRAW_SECONDS: float = 0.125

## Fauna cazable (addendum Fase 3): tabla de presentación
## transcrita de la spec; la autoridad de botín/peligro es la
## lógica (FaunaCatalog/SettlementSim). La API de fauna de la sim
## (creatures, order_hunt, order_hunt_zone, señales creature_*)
## se consume de forma defensiva (has_method/has_signal/get) para
## no acoplar el parseo mientras la lógica se alinea.
const FAUNA_INFO: Dictionary = {
	&"brumol": {"name": "Brumol", "danger": "Pacífica",
		"loot": "8 alimentos"},
	&"barrocolmillos": {"name": "Barrocolmillos",
		"danger": "Pacífica, pero dura (mucha vida)",
		"loot": "14 alimentos, 3 oro"},
	&"sombraulla": {"name": "Sombraúlla",
		"danger": "¡Depredador! Daña a trabajadores adyacentes",
		"loot": "10 alimentos, 6 oro, 1 cristal"},
	&"cristaluna": {"name": "Cristaluna",
		"danger": "Pacífica y muy escurridiza",
		"loot": "3 cristales, 4 alimentos"},
}

var _game: MinesweeperGame
var _world: WorldData
var _registry: DiscoveryRegistry
var _sim: SettlementSim
var _flag_mode: bool = false
var _paused: bool = false
var _build_mode_id: StringName = &""
var _selected_building_id: int = -1
var _selected_worker_id: int = -1
var _selected_creature_id: int = -1
## Fase 4: selección militar (individual o grupo), enemigo
## seleccionado, orden pendiente de destino (M/F/P) y marcadores.
var _selected_unit_ids: Array[int] = []
var _selected_enemy_id: int = -1
var _pending_order: StringName = &""
var _order_markers: Array[Dictionary] = []
var _marker_timer: float = 0.0
## Fase 5: entrada seleccionada, enemigo interior seleccionado,
## carta en modo objetivo, vista interior y cámaras guardadas.
var _selected_dungeon_id: int = -1
var _selected_dungeon_enemy_id: int = -1
var _card_target_id: StringName = &""
var _dungeon_view: bool = false
var _exterior_camera_pos: Vector2 = Vector2.ZERO
var _exterior_camera_zoom: float = 1.0
var _dungeon_camera_pos: Vector2 = Vector2.ZERO
var _dungeon_camera_zoom: float = 1.0
var _dungeon_order_markers: Array[Dictionary] = []
var _guardian_hud: Dictionary = {}
var _drag_selecting: bool = false
var _drag_start_screen: Vector2 = Vector2.ZERO
var _ghost_reason: StringName = &""
var _sim_accumulator: float = 0.0
var _anim_timer: float = 0.0
var _in_sim_tick: bool = false
var _event_status: String = ""
var _building_id_cache: Dictionary = {}  # instance_id -> building_id
var _minimap_signature: String = ""
var _last_discovered_count: int = -1
var _last_tile_info: String = ""
var _last_tile_info_cell: Vector2i = Vector2i(-2, -2)
var _last_camera_position: Vector2 = Vector2.INF
var _last_camera_zoom: float = -1.0
var _last_viewport_size: Vector2 = Vector2.ZERO

## Interpolación visual de trabajadores entre ticks (solo dibujo).
var _worker_prev_pos: Dictionary = {}  # id -> Vector2 en casillas
var _worker_curr_pos: Dictionary = {}
var _worker_dir: Dictionary = {}
var _worker_last_cell: Dictionary = {}
var _creature_prev_pos: Dictionary = {}
var _creature_curr_pos: Dictionary = {}
var _creature_dir: Dictionary = {}
var _creature_moving: Dictionary = {}
var _unit_prev_pos: Dictionary = {}
var _unit_curr_pos: Dictionary = {}
var _unit_dir: Dictionary = {}
var _unit_moving: Dictionary = {}
var _enemy_prev_pos: Dictionary = {}
var _enemy_curr_pos: Dictionary = {}
var _enemy_dir: Dictionary = {}
var _enemy_moving: Dictionary = {}
## Interpolación interior (ids de unidad/enemigo de mazmorra).
var _dungeon_unit_prev_pos: Dictionary = {}
var _dungeon_unit_curr_pos: Dictionary = {}
var _dungeon_unit_dir: Dictionary = {}
var _dungeon_unit_moving: Dictionary = {}
var _dungeon_enemy_prev_pos: Dictionary = {}
var _dungeon_enemy_curr_pos: Dictionary = {}
var _dungeon_enemy_dir: Dictionary = {}
var _dungeon_enemy_moving: Dictionary = {}

var _mouse_press_pos: Vector2 = Vector2.ZERO
var _mouse_pressed: bool = false
var _mouse_dragging: bool = false
var _middle_dragging: bool = false

var _touches: Dictionary = {}  # índice -> posición en pantalla
var _touch_start_pos: Vector2 = Vector2.ZERO
var _touch_start_msec: int = 0
var _touch_dragging: bool = false
var _touch_consumed: bool = false
var _pinch_distance: float = 0.0

@onready var _board_view: BoardView = $BoardView
@onready var _camera: Camera2D = $Camera2D
@onready var _hud: GameHud = $Hud
@onready var _minimap: Minimap = $Hud/Minimap
## Fase 6: pantallas, estado de presentación y estadísticas de
## partida para victoria/derrota. No son reglas: se alimentan de
## señales de la sim y se resetean en cada nueva partida.
var _screens: GameScreens
var _screen_state: StringName = &"menu"
var _has_active_game: bool = false
var _end_shown: bool = false
var _stats: Dictionary = {}
var _audio_state_timer: float = 0.0
var _shake_time: float = 0.0
var _shake_strength: float = 0.0
var _last_impact_signature: String = ""
var _last_resource_amounts: Array[int] = []
var _last_gather_sound_msec: int = -10000
## Fase 7: guardado completo. El autosave se escribe fuera del
## tick (tras el lote de _advance_simulation) para no serializar
## un estado a mitad de paso; los eventos clave solo lo piden.
var _save_manager: SaveManager = SaveManager.new()
var _last_autosave_tick: int = 0
var _pending_autosave_events: Array[StringName] = []
## Fase 8: progreso de campaña persistente (perfil versionado) y
## región en curso; la sim lleva su copia dentro del guardado.
var _campaign_progress: CampaignState = CampaignState.new()


func _ready() -> void:
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.difficulty_selected.connect(_on_difficulty_selected)
	_hud.flag_mode_changed.connect(
			func(enabled: bool) -> void: _flag_mode = enabled)
	_hud.build_requested.connect(_on_build_requested)
	_hud.train_worker_requested.connect(_on_train_worker_requested)
	_hud.auto_assign_changed.connect(_on_auto_assign_changed)
	_hud.upgrade_requested.connect(_on_upgrade_requested)
	_hud.demolish_requested.connect(_on_demolish_requested)
	_hud.repair_requested.connect(_on_repair_requested)
	_hud.work_at_requested.connect(_on_work_at_requested)
	_hud.stop_worker_requested.connect(_on_stop_worker_requested)
	_hud.hunt_requested.connect(_on_hunt_requested)
	_hud.selection_close_requested.connect(_on_selection_close_requested)
	_hud.recruit_requested.connect(_on_recruit_requested)
	_hud.cancel_recruit_requested.connect(
			_on_cancel_recruit_requested)
	_hud.unit_order_requested.connect(_on_unit_order_requested)
	_hud.attack_enemy_requested.connect(_on_attack_enemy_requested)
	_hud.enter_dungeon_requested.connect(_on_enter_dungeon_requested)
	_hud.attack_dungeon_enemy_requested.connect(
			_on_attack_dungeon_enemy_requested)
	_hud.card_play_requested.connect(_on_card_play_requested)
	_hud.card_discard_requested.connect(_on_card_discard_requested)
	_hud.card_draw_requested.connect(_on_card_draw_requested)
	_hud.draft_choose_requested.connect(_on_draft_choose_requested)
	_hud.card_target_cancelled.connect(_cancel_card_target)
	_hud.pause_requested.connect(_toggle_pause)
	_hud.options_requested.connect(_on_options_requested)
	_hud.main_menu_requested.connect(_show_main_menu)
	_hud.speed_cycle_requested.connect(_on_speed_cycle_requested)
	_hud.tutorial_skip_requested.connect(_on_tutorial_skip_requested)
	_screens = GameScreens.new()
	add_child(_screens)
	_screens.new_game_requested.connect(_on_screen_new_game)
	_screens.continue_requested.connect(_on_screen_continue)
	_screens.resume_requested.connect(_on_screen_resume)
	_screens.main_menu_requested.connect(_show_main_menu)
	_screens.quit_requested.connect(func() -> void: get_tree().quit())
	_screens.save_panel_requested.connect(_on_save_panel_requested)
	_screens.save_slot_requested.connect(_on_save_slot_requested)
	_screens.load_slot_requested.connect(_on_load_slot_requested)
	_screens.delete_slot_requested.connect(
			_on_delete_slot_requested)
	_screens.campaign_map_requested.connect(_show_campaign_map)
	_screens.campaign_level_requested.connect(
			_on_campaign_level_requested)
	_screens.campaign_next_requested.connect(
			_on_campaign_next_requested)
	_screens.campaign_retry_requested.connect(
			_on_campaign_retry_requested)
	var saved_campaign: CampaignState = \
			_save_manager.load_campaign_profile()
	if saved_campaign != null:
		_campaign_progress = saved_campaign
	get_tree().auto_accept_quit = false
	GameState.settings_changed.connect(_apply_presentation_settings)
	_hud.set_difficulty(GameState.difficulty_index)
	get_tree().root.size_changed.connect(_on_viewport_size_changed)
	_apply_presentation_settings()
	_new_game(GameState.seed_value, true)
	# Arranque en menú principal: el mundo generado queda detrás
	# como fondo vivo, pero la sim no avanza hasta fundar/continuar.
	_screen_state = &"menu"
	_paused = true
	_board_view.presentation_paused = true
	_hud.visible = false
	_screens.show_menu(_save_manager.has_autosave())
	AudioManager.set_music_state(&"menu")
	AudioManager.set_ambience(&"dark_wind")
	AudioManager.register_ui_tree(self)



# --- Fase 6: pantallas, ajustes, audio y fin de partida ----------
# Presentación solamente. Fase 7 añade guardado completo:
# Continuar carga el autoguardado real de SaveManager.

func _apply_presentation_settings() -> void:
	get_tree().root.content_scale_factor = GameState.ui_scale()
	_board_view.set_presentation_options(GameState.quality,
			GameState.floating_damage, GameState.ambient_particles,
			GameState.high_contrast_numbers)
	_hud.set_speed_label(GameState.game_speed())
	AudioManager.apply_volumes()


func _on_screen_new_game(difficulty_index: int,
		seed_value: int) -> void:
	GameState.difficulty_index = clampi(difficulty_index, 0, 2)
	GameState.seed_value = seed_value
	GameState.save_settings()
	_hud.set_difficulty(GameState.difficulty_index)
	_screens.fade_transition(func() -> void:
			_new_game(seed_value, true)
			_enter_playing()
			_autosave_now()
			_screens.show_banner("EL REINO SE FUNDA",
					"Revela con cabeza: los números no mienten.",
					DarkTheme.GOLD_BRIGHT, 3.0))


func _enter_playing() -> void:
	_screen_state = &"playing"
	_paused = false
	_board_view.presentation_paused = false
	_hud.visible = true
	_hud.set_paused(false)
	_screens.hide_all()
	_update_audio_state(true)
	_refresh_settlement_presentation()


func _on_screen_continue() -> void:
	if _save_manager.has_autosave():
		_on_load_slot_requested(SaveManager.AUTOSAVE_SLOT)
		return
	if not _has_active_game or _end_shown:
		AudioManager.play_sfx(&"error", -8.0)
		return
	_enter_playing()
	_update_hud(_status_after_action())


func _on_screen_resume() -> void:
	if _screen_state != &"paused":
		return
	_enter_playing()
	_update_hud(_status_after_action())


func _show_main_menu() -> void:
	_screen_state = &"menu"
	_paused = true
	_board_view.presentation_paused = true
	_hud.visible = false
	_screens.show_menu(_save_manager.has_autosave()
			or (_has_active_game and not _end_shown))
	AudioManager.set_music_state(&"menu")
	AudioManager.set_ambience(&"dark_wind")


func _on_options_requested() -> void:
	if _screen_state == &"playing":
		_screen_state = &"paused"
		_paused = true
		_board_view.presentation_paused = true
		_hud.set_paused(true)
		_screens.show_pause()
	_screens.show_options_from_pause()


func _on_speed_cycle_requested() -> void:
	GameState.game_speed_index = (GameState.game_speed_index + 1) \
			% GameState.SPEED_OPTIONS.size()
	GameState.save_settings()
	_update_hud("Velocidad de juego: %s×" % str(
			GameState.game_speed()).replace(".0", ""))


func _shake(strength: float = 5.0, seconds: float = 0.28) -> void:
	if not GameState.screen_shake or GameState.quality == 0:
		return
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, seconds)


func _update_shake(delta: float) -> void:
	if _shake_time <= 0.0:
		_camera.offset = Vector2.ZERO
		_shake_strength = 0.0
		return
	_shake_time -= delta
	var amount: float = _shake_strength * clampf(
			_shake_time / 0.28, 0.0, 1.0)
	_camera.offset = Vector2(randf_range(-amount, amount),
			randf_range(-amount, amount)) / maxf(0.2, _camera.zoom.x)


func _boss_alive() -> bool:
	if _sim == null:
		return false
	for enemy: EnemyUnit in _sim.enemies:
		if enemy.alive and enemy.is_boss():
			return true
	return false


func _update_audio_state(force: bool = false) -> void:
	if _screen_state == &"menu":
		AudioManager.set_music_state(&"menu", force)
		AudioManager.set_ambience(&"dark_wind")
		return
	if _screen_state == &"end":
		return
	if _dungeon_view:
		AudioManager.set_music_state(&"dungeon", force)
		AudioManager.set_ambience(&"dungeon")
		return
	if _boss_alive():
		AudioManager.set_music_state(&"boss", force)
	elif _sim != null and _sim.active_wave_index > 0:
		AudioManager.set_music_state(&"combat", force)
	else:
		AudioManager.set_music_state(&"exploration", force)
	# Ambiente por bioma bajo la cámara, solo si está descubierto.
	var ambience: StringName = &"dark_wind"
	if _world != null and _registry != null:
		var cell: Vector2i = _board_view.cell_at_world(_camera.position)
		if _game != null and _game.grid.in_bounds(cell.x, cell.y):
			var idx: int = _world.index(cell.x, cell.y)
			if _registry.is_discovered(idx):
				match _world.biomes[idx]:
					WorldData.Biome.WATER, WorldData.Biome.RIVER, \
							WorldData.Biome.COAST:
						ambience = &"water"
					WorldData.Biome.FOREST, WorldData.Biome.PLAINS, \
							WorldData.Biome.SWAMP:
						ambience = &"forest"
	AudioManager.set_ambience(ambience)


func _check_end_state() -> void:
	if _end_shown or _game == null or _sim == null:
		return
	var campaign_victory: bool = _sim.is_campaign() \
			and _sim.campaign_outcome == &"victory"
	var campaign_defeat: bool = _sim.is_campaign() \
			and _sim.campaign_outcome == &"defeat"
	var won: bool = _game.status == MinesweeperGame.Status.WON \
			or campaign_victory
	var lost: bool = _game.status == MinesweeperGame.Status.LOST \
			or _sim.settlement_defeated or campaign_defeat
	if not won and not lost:
		return
	_end_shown = true
	_screen_state = &"end"
	_paused = true
	_board_view.presentation_paused = true
	_hud.visible = false
	var victory: bool = won and not _sim.settlement_defeated \
			and not campaign_defeat
	AudioManager.set_music_state(&"victory" if victory else &"defeat")
	AudioManager.play_sfx(&"victory_sting" if victory else &"defeat_sting", -3.0, 0.0)
	AudioManager.set_ambience(&"forest" if victory else &"dark_wind")
	if not victory:
		_shake(8.0, 0.5)
	if _sim.is_campaign():
		_sync_campaign_progress()
		var level: Dictionary = CampaignCatalog.get_level(
				_sim.campaign_level_id)
		var index: int = CampaignCatalog.level_index(
				_sim.campaign_level_id)
		var stats: Dictionary = _end_stats(victory)
		stats["subtitle"] = String(level.get(
				"outro" if victory else "intro", ""))
		stats["difficulty_text"] = String(level.get("name", ""))
		_screens.show_campaign_end(victory, stats,
				index >= 0 and index + 1
				< CampaignCatalog.LEVEL_ORDER.size(),
				_campaign_progress.campaign_completed)
	else:
		_screens.show_end(victory, _end_stats(victory))


func _end_stats(victory: bool) -> Dictionary:
	var seconds: int = _sim.tick_count / 10 if _sim != null else 0
	var resources_total: int = 0
	if _sim != null:
		for resource: int in range(1, 7):
			resources_total += _sim.bank.amount(resource)
	var buildings_standing: int = 0
	if _sim != null:
		for building: BuildingInstance in _sim.buildings:
			if building.is_built():
				buildings_standing += 1
	var difficulty_names: Array[String] = [
		"Pequeña 24×18", "Estándar 40×30", "Grande 64×48"]
	return {
		"subtitle": "Región asegurada: la niebla retrocede y el "
				+ "estandarte sigue en pie." if victory else
				"El centro ha caído o un peligro cobró su precio. "
				+ "La semilla queda para la revancha.",
		"time_text": "%d:%02d" % [seconds / 60, seconds % 60],
		"difficulty_text": difficulty_names[
				clampi(GameState.difficulty_index, 0, 2)],
		"seed": str(GameState.seed_value),
		"waves_cleared": str(_sim.waves_cleared_count
				if _sim != null else 0),
		"camps_cleared": str(_sim.camps_cleared_count
				if _sim != null else 0),
		"dungeons_cleared": str(_sim.dungeons_cleared_count
				if _sim != null else 0),
		"relics": "%d/8" % (_sim.relics_owned.size()
				if _sim != null else 0),
		"renown": str(_sim.renown if _sim != null else 0),
		"kingdom_level": str(_sim.kingdom_level()
				if _sim != null else 1),
		"enemies_killed": str(int(_stats.get("enemies_killed", 0))),
		"units_lost": str(int(_stats.get("units_lost", 0))),
		"workers_lost": str(int(_stats.get("workers_lost", 0))),
		"creatures_hunted": str(int(
				_stats.get("creatures_hunted", 0))),
		"buildings_standing": str(buildings_standing),
		"resources_total": str(resources_total),
	}


func _new_game(seed_value: int, fit_camera: bool,
		campaign_level_id: StringName = &"") -> void:
	# Reinicio limpio: pausa, modo, selección, temporizadores,
	# entrada a medias y paneles vuelven a su estado inicial.
	_paused = false
	_flag_mode = false
	_build_mode_id = &""
	_selected_building_id = -1
	_selected_worker_id = -1
	_selected_creature_id = -1
	_selected_unit_ids = []
	_selected_enemy_id = -1
	_pending_order = &""
	_order_markers = []
	_marker_timer = 0.0
	_selected_dungeon_id = -1
	_selected_dungeon_enemy_id = -1
	_card_target_id = &""
	_dungeon_view = false
	_dungeon_order_markers = []
	_guardian_hud = {}
	_drag_selecting = false
	_ghost_reason = &""
	_sim_accumulator = 0.0
	_anim_timer = 0.0
	_event_status = ""
	_building_id_cache.clear()
	_minimap_signature = ""
	_last_discovered_count = -1
	_worker_prev_pos.clear()
	_worker_curr_pos.clear()
	_worker_dir.clear()
	_worker_last_cell.clear()
	_creature_prev_pos.clear()
	_creature_curr_pos.clear()
	_creature_dir.clear()
	_creature_moving.clear()
	_unit_prev_pos.clear()
	_unit_curr_pos.clear()
	_unit_dir.clear()
	_unit_moving.clear()
	_enemy_prev_pos.clear()
	_enemy_curr_pos.clear()
	_enemy_dir.clear()
	_enemy_moving.clear()
	_dungeon_unit_prev_pos.clear()
	_dungeon_unit_curr_pos.clear()
	_dungeon_unit_dir.clear()
	_dungeon_unit_moving.clear()
	_dungeon_enemy_prev_pos.clear()
	_dungeon_enemy_curr_pos.clear()
	_dungeon_enemy_dir.clear()
	_dungeon_enemy_moving.clear()
	_last_tile_info_cell = Vector2i(-2, -2)
	_mouse_pressed = false
	_mouse_dragging = false
	_middle_dragging = false
	_touches.clear()
	_touch_dragging = false
	_touch_consumed = false
	_pinch_distance = 0.0
	_disconnect_sim()
	_sim = null
	_board_view.clear_settlement()
	_hud.reset_panels()
	_end_shown = false
	_has_active_game = false
	_stats = {
		"enemies_killed": 0, "units_lost": 0, "workers_lost": 0,
		"creatures_hunted": 0, "buildings_completed": 0,
		"buildings_destroyed": 0,
	}
	_shake_time = 0.0
	_shake_strength = 0.0
	_pending_autosave_events.clear()
	_last_autosave_tick = 0
	_tutorial_cache_step = -2
	_tutorial_cache_tick = -999
	_tutorial_cache_cell = -1
	_last_impact_signature = ""
	_audio_state_timer = 0.0
	_camera.offset = Vector2.ZERO
	_hud.set_paused(false)
	_hud.set_speed_label(GameState.game_speed())

	var config: Dictionary = DIFFICULTIES[GameState.difficulty_index]
	var board_width: int = int(config["width"])
	var board_height: int = int(config["height"])
	var density: float = float(config["density"])
	var wave_percent: int = int(config.get("wave_percent", 100))
	var bias: Dictionary = {}
	var campaign_config: Dictionary = {}
	if campaign_level_id != &"" \
			and CampaignCatalog.has_level(campaign_level_id):
		var level: Dictionary = CampaignCatalog.get_level(
				campaign_level_id)
		board_width = int(level["width"])
		board_height = int(level["height"])
		density = float(int(level["density_percent"])) / 100.0
		wave_percent = int(level["wave_percent"])
		seed_value = int(level["seed"])
		bias = level["bias"]
		var start_bonus: Dictionary = {}
		for source: Dictionary in [level["start_bonus"],
				_campaign_progress.pending_bonus]:
			for resource in source.keys():
				start_bonus[int(resource)] = int(
						start_bonus.get(int(resource), 0)) \
						+ int(source[resource])
		var state_copy: CampaignState = \
				_campaign_progress.duplicate_state()
		state_copy.pending_bonus = {}
		campaign_config = {
			"level_id": campaign_level_id,
			"campaign_state": state_copy,
			"allowed_buildings": level["allowed_buildings"],
			"allowed_units": level["allowed_units"],
			"dungeon_count": int(level["dungeon_count"]),
			"fauna_cap_bonus": int(level["fauna_cap_bonus"]),
			"first_wave_tick": int(level["first_wave_tick"]),
			"wave_interval_ticks": int(
					level["wave_interval_ticks"]),
			"camp_first_tick": int(level["camp_first_tick"]),
			"camp_interval_ticks": int(level["camp_interval_ticks"]),
			"dragon_tick": int(level["dragon_tick"]),
			"dragon_reveal_percent": int(
					level["dragon_reveal_percent"]),
			"start_bonus": start_bonus,
		}
	GameState.seed_value = seed_value
	var match_data: MatchGenerator.MatchData = \
			MatchGenerator.generate_match(
				board_width, board_height, seed_value, density, bias)
	if match_data == null:
		# No observado en las pruebas; salida honesta sin inventar
		# un tablero: se pide otra semilla con Nueva partida.
		_game = null
		_world = null
		_registry = null
		_board_view.game = null
		_board_view.world = null
		_board_view.registry = null
		_board_view.refresh()
		_minimap.setup(null, null)
		_minimap.set_dungeon_entrances([])
		_hud.set_dangers_remaining(0)
		_hud.set_tile_info("Casilla: —")
		_hud.set_seed(seed_value)
		_hud.set_status(
				"Sin mundo resoluble con esa semilla; nueva partida")
		return
	_world = match_data.world
	_game = MinesweeperGame.from_prebuilt(
			match_data.grid, match_data.danger_count, seed_value)
	_registry = DiscoveryRegistry.new(_world)
	_registry.biome_discovered.connect(
			func(biome: int) -> void:
				EventBus.biome_discovered.emit(biome))
	_registry.resource_discovered.connect(
			func(resource_type: int, cell: Vector2i) -> void:
				EventBus.resource_discovered.emit(resource_type, cell))
	_game.tile_revealed.connect(_on_tile_revealed)
	_game.tile_flagged.connect(_on_tile_flagged)
	_game.board_won.connect(func() -> void: EventBus.board_won.emit())
	_game.board_lost.connect(func() -> void: EventBus.board_lost.emit())
	_board_view.game = _game
	_board_view.world = _world
	_board_view.registry = _registry
	_board_view.show_dangers = false
	_board_view.show_won_flags = false
	_board_view.hover_cell = Vector2i(-1, -1)
	_minimap.setup(_world, _registry)
	EventBus.world_generated.emit(seed_value)
	if fit_camera:
		_fit_camera()
	# El campamento arranca descubierto: su casilla tiene número 0 y
	# abre la zona inicial en cascada. La sim se crea después, con
	# la zona inicial ya revelada y registrada (su constructor lo
	# espera así para colocar centro de mando y trabajadores).
	_game.reveal(_world.start_cell)
	_sim = SettlementSim.new(_world, _game.grid, _game, _registry,
			wave_percent, campaign_config)
	if _sim.is_campaign():
		_campaign_progress.pending_bonus = {}
		_save_manager.save_campaign_profile(_campaign_progress)
		var locked: Array = []
		for building_id: StringName in BuildingCatalog.buildable_ids():
			if _sim.building_locked_by_campaign(building_id):
				locked.append(building_id)
		_hud.set_campaign_locked_buildings(locked)
		_update_campaign_hud()
	_connect_sim()
	_capture_worker_positions(true)
	_capture_creature_positions(true)
	_capture_combat_positions(true)
	_capture_dungeon_positions(true)
	for worker: Worker in _sim.workers:
		_board_view.register_passage(worker.cell_idx)
	_last_tile_info = ""
	_last_resource_amounts.clear()
	for resource: int in range(7):
		_last_resource_amounts.append(_sim.bank.amount(resource))
	_refresh_settlement_presentation()
	_board_view.refresh()
	_minimap.refresh()
	_update_minimap_viewport()
	_has_active_game = true
	if _sim.is_campaign():
		var level: Dictionary = CampaignCatalog.get_level(
				_sim.campaign_level_id)
		_update_hud(String(level.get("intro", "")))
	else:
		_update_hud("Centro de mando en pie: construye, recolecta, "
				+ "recluta en el cuartel y explora; la primera "
				+ "oleada llega a los 6 minutos")


func _connect_sim() -> void:
	_sim.resources_changed.connect(_on_sim_resources_changed)
	_sim.building_placed.connect(_on_sim_building_placed)
	_sim.building_completed.connect(_on_sim_building_completed)
	_sim.building_destroyed.connect(_on_sim_building_destroyed)
	_sim.worker_trained.connect(_on_sim_worker_trained)
	_sim.task_completed.connect(_on_sim_task_completed)
	_sim.task_failed.connect(_on_sim_task_failed)
	if _sim.has_signal("creature_spawned"):
		_sim.connect("creature_spawned", _on_sim_creature_spawned)
	if _sim.has_signal("creature_hunted"):
		_sim.connect("creature_hunted", _on_sim_creature_hunted)
	if _sim.has_signal("worker_died"):
		_sim.connect("worker_died", _on_sim_worker_died)
	_sim.unit_recruited.connect(_on_sim_unit_recruited)
	_sim.unit_died.connect(_on_sim_unit_died)
	_sim.enemy_died.connect(_on_sim_enemy_died)
	_sim.enemy_escaped.connect(_on_sim_enemy_escaped)
	_sim.structure_under_attack.connect(
			_on_sim_structure_under_attack)
	_sim.wave_warning.connect(_on_sim_wave_warning)
	_sim.wave_started.connect(_on_sim_wave_started)
	_sim.wave_cleared.connect(_on_sim_wave_cleared)
	_sim.wave_delayed.connect(_on_sim_wave_delayed)
	_sim.camp_spawned.connect(_on_sim_camp_spawned)
	_sim.camp_cleared.connect(_on_sim_camp_cleared)
	_sim.boss_phase_changed.connect(_on_sim_boss_phase_changed)
	_sim.boss_defeated.connect(_on_sim_boss_defeated)
	_sim.boss_slam_telegraphed.connect(
			_on_sim_boss_slam_telegraphed)
	_sim.ambush.connect(_on_sim_ambush)
	for pair: Array in _phase5_signal_pairs():
		_sim.connect(pair[0], pair[1])


func _disconnect_sim() -> void:
	if _sim == null:
		return
	if _sim.resources_changed.is_connected(_on_sim_resources_changed):
		_sim.resources_changed.disconnect(_on_sim_resources_changed)
	if _sim.building_placed.is_connected(_on_sim_building_placed):
		_sim.building_placed.disconnect(_on_sim_building_placed)
	if _sim.building_completed.is_connected(_on_sim_building_completed):
		_sim.building_completed.disconnect(_on_sim_building_completed)
	if _sim.building_destroyed.is_connected(_on_sim_building_destroyed):
		_sim.building_destroyed.disconnect(_on_sim_building_destroyed)
	if _sim.worker_trained.is_connected(_on_sim_worker_trained):
		_sim.worker_trained.disconnect(_on_sim_worker_trained)
	if _sim.task_completed.is_connected(_on_sim_task_completed):
		_sim.task_completed.disconnect(_on_sim_task_completed)
	if _sim.task_failed.is_connected(_on_sim_task_failed):
		_sim.task_failed.disconnect(_on_sim_task_failed)
	if _sim.has_signal("creature_spawned") and _sim.is_connected(
			"creature_spawned", _on_sim_creature_spawned):
		_sim.disconnect("creature_spawned", _on_sim_creature_spawned)
	if _sim.has_signal("creature_hunted") and _sim.is_connected(
			"creature_hunted", _on_sim_creature_hunted):
		_sim.disconnect("creature_hunted", _on_sim_creature_hunted)
	if _sim.has_signal("worker_died") and _sim.is_connected(
			"worker_died", _on_sim_worker_died):
		_sim.disconnect("worker_died", _on_sim_worker_died)
	if _sim.unit_recruited.is_connected(_on_sim_unit_recruited):
		_sim.unit_recruited.disconnect(_on_sim_unit_recruited)
	if _sim.unit_died.is_connected(_on_sim_unit_died):
		_sim.unit_died.disconnect(_on_sim_unit_died)
	if _sim.enemy_died.is_connected(_on_sim_enemy_died):
		_sim.enemy_died.disconnect(_on_sim_enemy_died)
	if _sim.enemy_escaped.is_connected(_on_sim_enemy_escaped):
		_sim.enemy_escaped.disconnect(_on_sim_enemy_escaped)
	if _sim.structure_under_attack.is_connected(
			_on_sim_structure_under_attack):
		_sim.structure_under_attack.disconnect(
				_on_sim_structure_under_attack)
	if _sim.wave_warning.is_connected(_on_sim_wave_warning):
		_sim.wave_warning.disconnect(_on_sim_wave_warning)
	if _sim.wave_started.is_connected(_on_sim_wave_started):
		_sim.wave_started.disconnect(_on_sim_wave_started)
	if _sim.wave_cleared.is_connected(_on_sim_wave_cleared):
		_sim.wave_cleared.disconnect(_on_sim_wave_cleared)
	if _sim.wave_delayed.is_connected(_on_sim_wave_delayed):
		_sim.wave_delayed.disconnect(_on_sim_wave_delayed)
	if _sim.camp_spawned.is_connected(_on_sim_camp_spawned):
		_sim.camp_spawned.disconnect(_on_sim_camp_spawned)
	if _sim.camp_cleared.is_connected(_on_sim_camp_cleared):
		_sim.camp_cleared.disconnect(_on_sim_camp_cleared)
	if _sim.boss_phase_changed.is_connected(
			_on_sim_boss_phase_changed):
		_sim.boss_phase_changed.disconnect(
				_on_sim_boss_phase_changed)
	if _sim.boss_defeated.is_connected(_on_sim_boss_defeated):
		_sim.boss_defeated.disconnect(_on_sim_boss_defeated)
	if _sim.boss_slam_telegraphed.is_connected(
			_on_sim_boss_slam_telegraphed):
		_sim.boss_slam_telegraphed.disconnect(
				_on_sim_boss_slam_telegraphed)
	if _sim.ambush.is_connected(_on_sim_ambush):
		_sim.ambush.disconnect(_on_sim_ambush)
	for pair: Array in _phase5_signal_pairs():
		if _sim.is_connected(pair[0], pair[1]):
			_sim.disconnect(pair[0], pair[1])


## Señales Fase 5 de la sim -> handlers (conexión y desconexión
## simétricas para que una nueva partida no duplique avisos).
func _phase5_signal_pairs() -> Array:
	return [
		[&"dungeon_entered", _on_sim_dungeon_entered],
		[&"dungeon_unit_exited", _on_sim_dungeon_unit_exited],
		[&"dungeon_exited", _on_sim_dungeon_exited],
		[&"dungeon_wipe", _on_sim_dungeon_wipe],
		[&"dungeon_cleared", _on_sim_dungeon_cleared],
		[&"dungeon_enemy_died", _on_sim_dungeon_enemy_died],
		[&"dungeon_chest_looted", _on_sim_dungeon_chest_looted],
		[&"dungeon_trap_triggered", _on_sim_dungeon_trap_triggered],
		[&"dungeon_trap_disabled", _on_sim_dungeon_trap_disabled],
		[&"dungeon_guardian_phase", _on_sim_dungeon_guardian_phase],
		[&"dungeon_guardian_called", _on_sim_dungeon_guardian_called],
		[&"dungeon_guardian_slam_telegraphed",
				_on_sim_dungeon_guardian_slam_telegraphed],
		[&"dungeon_guardian_slam", _on_sim_dungeon_guardian_slam],
		[&"draft_started", _on_sim_draft_started],
		[&"card_chosen", _on_sim_card_chosen],
		[&"card_discarded", _on_sim_card_discarded],
		[&"card_drawn", _on_sim_card_drawn],
		[&"card_played", _on_sim_card_played],
		[&"relic_acquired", _on_sim_relic_acquired],
		[&"relic_exhausted_reward", _on_sim_relic_exhausted_reward],
		[&"objective_completed", _on_sim_objective_completed],
		[&"kingdom_level_up", _on_sim_kingdom_level_up],
		[&"unit_level_up", _on_sim_unit_level_up],
		[&"campaign_level_completed",
				_on_sim_campaign_level_completed],
		[&"campaign_level_failed", _on_sim_campaign_level_failed],
		[&"tutorial_advanced", _on_sim_tutorial_advanced],
		[&"tutorial_skipped", _on_sim_tutorial_skipped],
		[&"context_hint", _on_sim_context_hint],
		[&"dragon_arrived", _on_sim_dragon_arrived],
		[&"dragon_flight_changed", _on_sim_dragon_flight_changed],
		[&"dragon_breath_telegraphed",
				_on_sim_dragon_breath_telegraphed],
		[&"dragon_breath", _on_sim_dragon_breath],
	]


func _on_tile_revealed(cell: Vector2i) -> void:
	if _registry != null and _world != null:
		_registry.register_revealed(
				PackedInt32Array([_world.index(cell.x, cell.y)]))
	EventBus.tile_revealed.emit(cell)
	if _screen_state == &"playing" and _sim != null:
		AudioManager.play_sfx(&"reveal", -14.0, 0.08)
		_board_view.spawn_burst_at_cell(
				_world.index(cell.x, cell.y),
				Color(0.72, 0.66, 0.48), 5)


func _on_tile_flagged(cell: Vector2i, flagged: bool) -> void:
	EventBus.tile_flagged.emit(cell, flagged)
	if flagged and _sim != null:
		_sim.note_flag_placed()
	if _screen_state == &"playing":
		AudioManager.play_sfx(&"flag", -8.0, 0.04)
		if flagged and _world != null:
			_board_view.spawn_burst_at_cell(
					_world.index(cell.x, cell.y),
					Color(0.85, 0.25, 0.18), 6)


# --- Señales de la sim -> EventBus + presentación ---
# EventBus habla de building_id (StringName) y casilla Vector2i; la
# sim emite instance_id y cell_idx. Al destruir, el edificio ya no
# está en la sim: el id se resuelve desde la caché de snapshots.

func _event_building_id(instance_id: int) -> StringName:
	if _sim != null:
		var building: BuildingInstance = _sim.get_building(instance_id)
		if building != null:
			return building.building_id
	return _building_id_cache.get(instance_id, &"unknown")


func _on_sim_resources_changed() -> void:
	EventBus.resources_changed.emit()
	# Sonido discreto de recolección/producción: solo presentación,
	# con freno temporal para no convertir la economía en metralla.
	if _sim != null and _screen_state == &"playing":
		var increased: bool = false
		if _last_resource_amounts.size() == 7:
			for resource: int in range(1, 7):
				if _sim.bank.amount(resource) > \
						_last_resource_amounts[resource]:
					increased = true
					break
		_last_resource_amounts.clear()
		for resource: int in range(7):
			_last_resource_amounts.append(_sim.bank.amount(resource))
		var now: int = Time.get_ticks_msec()
		if increased and now - _last_gather_sound_msec >= 1400:
			_last_gather_sound_msec = now
			AudioManager.play_sfx(&"gather", -16.0, 0.08)
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _on_sim_building_placed(instance_id: int, cell_idx: int) -> void:
	_building_id_cache[instance_id] = _event_building_id(instance_id)
	EventBus.building_placed.emit(
			_event_building_id(instance_id), _world.coords(cell_idx))
	AudioManager.play_sfx(&"build", -7.0)
	_board_view.spawn_burst_at_cell(cell_idx,
			Color(0.72, 0.58, 0.36), 12)
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _on_sim_building_completed(instance_id: int, cell_idx: int) -> void:
	var building_id: StringName = _event_building_id(instance_id)
	EventBus.building_completed.emit(
			building_id, _world.coords(cell_idx))
	_event_status = "%s completado" % GameHud.building_name(building_id)
	_stats["buildings_completed"] = int(
			_stats.get("buildings_completed", 0)) + 1
	AudioManager.play_sfx(&"building_complete", -5.0)
	_board_view.spawn_burst_at_cell(cell_idx,
			Color(0.98, 0.78, 0.36), 20)
	_board_view.spawn_floating_text(
			(Vector2(_world.coords(cell_idx)) + Vector2(0.5, 0.2))
			* BoardView.CELL_SIZE, GameHud.building_name(building_id))
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_building_destroyed(instance_id: int, cell_idx: int) -> void:
	var building_id: StringName = _event_building_id(instance_id)
	EventBus.building_destroyed.emit(
			building_id, _world.coords(cell_idx))
	_event_status = "%s destruido" % GameHud.building_name(building_id)
	_stats["buildings_destroyed"] = int(
			_stats.get("buildings_destroyed", 0)) + 1
	AudioManager.play_sfx(&"impact", -3.0)
	_board_view.spawn_burst_at_cell(cell_idx,
			Color(0.85, 0.36, 0.20), 26)
	_shake(6.0, 0.36)
	if _selected_building_id == instance_id:
		_selected_building_id = -1
		_hud.clear_selection()
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_worker_trained(worker_id: int) -> void:
	# EventBus no tiene señal de trabajador entrenado en Fase 3.
	_event_status = "Trabajador #%d listo" % worker_id
	AudioManager.play_sfx(&"order", -10.0)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_task_completed(worker_id: int, task_id: int) -> void:
	EventBus.task_completed.emit(worker_id, StringName(str(task_id)))


func _on_sim_task_failed(worker_id: int, task_id: int,
		reason: StringName) -> void:
	EventBus.task_failed.emit(
			worker_id, StringName(str(task_id)), reason)


func _fauna_name(type_id: StringName) -> String:
	var info: Dictionary = FAUNA_INFO.get(type_id, {})
	return String(info.get("name", String(type_id)))


func _on_sim_creature_spawned(creature_id: int, type_id: StringName,
		cell_idx: int) -> void:
	_event_status = "Se avista un %s en la zona descubierta" \
			% _fauna_name(type_id).to_lower()
	AudioManager.play_sfx(&"creature", -13.0, 0.10)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_creature_hunted(creature_id: int,
		type_id: StringName) -> void:
	var info: Dictionary = FAUNA_INFO.get(type_id, {})
	_event_status = "%s cazado: botín al almacén (%s)" % [
		_fauna_name(type_id), String(info.get("loot", ""))]
	_stats["creatures_hunted"] = int(
			_stats.get("creatures_hunted", 0)) + 1
	AudioManager.play_sfx(&"creature", -6.0, 0.08)
	AudioManager.play_sfx(&"gather", -9.0)
	if _selected_creature_id == creature_id:
		_selected_creature_id = -1
		_hud.clear_selection()
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_worker_died(worker_id: int) -> void:
	_event_status = "¡El trabajador #%d ha muerto!" % worker_id
	_stats["workers_lost"] = int(_stats.get("workers_lost", 0)) + 1
	AudioManager.play_sfx(&"unit_death", -5.0)
	var dead_worker: Worker = _sim.get_worker(worker_id) if _sim != null else null
	if dead_worker != null:
		_board_view.spawn_death_ghost(&"unit_worker",
				Vector2(float(dead_worker.pos_milli_x) / 1000.0,
				float(dead_worker.pos_milli_y) / 1000.0)
				* BoardView.CELL_SIZE + Vector2(0, 11), 34.0)
	if _selected_worker_id == worker_id:
		_selected_worker_id = -1
		_hud.clear_selection()
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _apply_event_status() -> void:
	if _event_status != "":
		_update_hud(_event_status)
		_event_status = ""


# --- Snapshots de presentación ---

func _capture_worker_positions(reset_previous: bool) -> void:
	if _sim == null:
		return
	for worker: Worker in _sim.workers:
		var pos: Vector2 = Vector2(
				float(worker.pos_milli_x) / 1000.0,
				float(worker.pos_milli_y) / 1000.0)
		if reset_previous or not _worker_prev_pos.has(worker.worker_id):
			_worker_prev_pos[worker.worker_id] = pos
		var previous: Vector2 = _worker_curr_pos.get(
				worker.worker_id, pos)
		if pos != previous:
			_worker_dir[worker.worker_id] = (pos - previous).normalized()
		_worker_curr_pos[worker.worker_id] = pos
		var last_cell: int = int(
				_worker_last_cell.get(worker.worker_id, -1))
		if worker.cell_idx != last_cell:
			_worker_last_cell[worker.worker_id] = worker.cell_idx
			_board_view.register_passage(worker.cell_idx)


func _building_snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _sim == null:
		return result
	for building: BuildingInstance in _sim.buildings:
		_building_id_cache[building.instance_id] = building.building_id
		result.append({
			"instance_id": building.instance_id,
			"building_id": building.building_id,
			"cell": building.cell_idx,
			"state": String(building.state),
			"level": building.level,
			"hp": building.hp,
			"hp_max": building.hp_max,
			"progress": building.active_work_progress(),
			"work_total": building.build_work_required,
			"upgrading": building.upgrading,
		})
	return result


func _worker_state_name(state: Worker.State) -> String:
	match state:
		Worker.State.IDLE:
			return "IDLE"
		Worker.State.MOVING:
			return "MOVING"
		Worker.State.WORKING:
			return "WORKING"
		Worker.State.RETURNING:
			return "RETURNING"
		Worker.State.WAITING:
			return "WAITING"
	return "IDLE"


func _push_worker_snapshots(interpolate: bool) -> void:
	var result: Array[Dictionary] = []
	if _sim == null:
		_board_view.set_workers(result)
		return
	var alpha: float = clampf(
			_sim_accumulator / SIM_STEP_SECONDS, 0.0, 1.0)
	for worker: Worker in _sim.workers:
		if not _worker_alive(worker):
			continue
		var curr: Vector2 = _worker_curr_pos.get(
				worker.worker_id, Vector2.ZERO)
		var pos: Vector2 = curr
		if interpolate and _worker_prev_pos.has(worker.worker_id):
			pos = (_worker_prev_pos[worker.worker_id] as Vector2) \
					.lerp(curr, alpha)
		var task_type: String = ""
		if worker.task_id >= 0:
			var task: WorkerTask = _sim.task_queue.get_task(worker.task_id)
			if task != null:
				task_type = String(task.type_name())
		result.append({
			"id": worker.worker_id,
			"pos": pos,
			"state": _worker_state_name(worker.state),
			"carry": worker.carry_amount,
			"carry_resource": worker.carry_resource,
			"carry_capacity": Worker.CARRY_CAPACITY,
			"hp": worker.hp,
			"hp_max": Worker.MAX_HP,
			"task_type": task_type,
			"dir": _worker_dir.get(worker.worker_id, Vector2.ZERO),
		})
	_board_view.set_workers(result)


## Lista de criaturas de la sim (vacía si la lógica de fauna aún
## no está alineada). Elementos: objetos o diccionarios con
## creature_id, type_id, pos_milli_x/y, hp, hp_max.
func _sim_creatures() -> Array:
	if _sim == null:
		return []
	var list: Variant = _sim.get("creatures")
	if list is Array:
		return list
	return []


func _creature_field(creature: Variant, field: StringName,
		fallback: Variant) -> Variant:
	if creature is Dictionary:
		return (creature as Dictionary).get(field, fallback)
	if creature is Object:
		var value: Variant = (creature as Object).get(field)
		return fallback if value == null else value
	return fallback


func _creature_alive(creature: Variant) -> bool:
	if not bool(_creature_field(creature, &"alive", true)):
		return false
	return int(_creature_field(creature, &"hp", 1)) > 0


func _creature_pos_cells(creature: Variant) -> Vector2:
	var milli_x: Variant = _creature_field(creature, &"pos_milli_x", null)
	var milli_y: Variant = _creature_field(creature, &"pos_milli_y", null)
	if milli_x != null and milli_y != null:
		return Vector2(float(milli_x) / 1000.0, float(milli_y) / 1000.0)
	var cell_idx: int = int(_creature_field(creature, &"cell_idx", -1))
	if cell_idx >= 0 and _world != null:
		var coords: Vector2i = _world.coords(cell_idx)
		return Vector2(coords) + Vector2(0.5, 0.5)
	return Vector2.ZERO


func _find_creature(creature_id: int) -> Variant:
	for creature: Variant in _sim_creatures():
		if int(_creature_field(creature, &"creature_id", -1)) \
				== creature_id and _creature_alive(creature):
			return creature
	return null


func _capture_creature_positions(reset_previous: bool) -> void:
	for creature: Variant in _sim_creatures():
		var creature_id: int = int(
				_creature_field(creature, &"creature_id", -1))
		if creature_id < 0:
			continue
		var pos: Vector2 = _creature_pos_cells(creature)
		if reset_previous or not _creature_prev_pos.has(creature_id):
			_creature_prev_pos[creature_id] = pos
		var previous: Vector2 = _creature_curr_pos.get(creature_id, pos)
		_creature_moving[creature_id] = pos != previous
		if pos != previous:
			_creature_dir[creature_id] = (pos - previous).normalized()
		_creature_curr_pos[creature_id] = pos


func _push_creature_snapshots(interpolate: bool) -> void:
	var result: Array[Dictionary] = []
	var alpha: float = clampf(
			_sim_accumulator / SIM_STEP_SECONDS, 0.0, 1.0)
	for creature: Variant in _sim_creatures():
		if not _creature_alive(creature):
			continue
		var creature_id: int = int(
				_creature_field(creature, &"creature_id", -1))
		var curr: Vector2 = _creature_curr_pos.get(
				creature_id, _creature_pos_cells(creature))
		var pos: Vector2 = curr
		if interpolate and _creature_prev_pos.has(creature_id):
			pos = (_creature_prev_pos[creature_id] as Vector2) \
					.lerp(curr, alpha)
		result.append({
			"id": creature_id,
			"type_id": StringName(_creature_field(
					creature, &"type_id", &"")),
			"pos": pos,
			"dir": _creature_dir.get(creature_id, Vector2.ZERO),
			"moving": bool(_creature_moving.get(creature_id, false)),
			"hp": int(_creature_field(creature, &"hp", 0)),
			"hp_max": int(_creature_field(creature, &"hp_max", 0)),
		})
	_board_view.set_creatures(result)


func _any_creature_moving() -> bool:
	for creature_id: Variant in _creature_moving.keys():
		if bool(_creature_moving[creature_id]) \
				and _find_creature(int(creature_id)) != null:
			return true
	return false


func _worker_alive(worker: Worker) -> bool:
	var alive: Variant = worker.get("alive")
	return alive == null or bool(alive)


func _any_worker_moving() -> bool:
	if _sim == null:
		return false
	for worker: Worker in _sim.workers:
		if worker.state == Worker.State.MOVING \
				or worker.state == Worker.State.RETURNING:
			return true
	return false


## Refresca tablero/minimapa/HUD desde la sim. Se llama tras ticks,
## órdenes y señales; nunca muta la sim.
func _refresh_settlement_presentation() -> void:
	if _sim == null:
		_board_view.clear_settlement()
		_minimap.set_buildings([])
		_minimap.set_units([])
		_minimap.set_enemies([])
		_minimap.set_enemy_camps([])
		_minimap.set_dungeon_entrances([])
		_hud.reset_panels()
		return
	var snapshots: Array[Dictionary] = _building_snapshots()
	_board_view.set_buildings(snapshots)
	_board_view.selected_building_id = _selected_building_id
	_board_view.selected_worker_id = _selected_worker_id
	_board_view.selected_creature_id = _selected_creature_id
	_push_worker_snapshots(false)
	_push_creature_snapshots(false)
	# Selección militar que ya no existe o que cambió de ámbito
	# (muertos, salidos de la mazmorra, entrados sin selección):
	# fuera. Con expedición activa solo vale quien sigue dentro.
	var alive_selected: Array[int] = []
	for unit_id: int in _selected_unit_ids:
		var unit: MilitaryUnit = _sim.get_unit(unit_id)
		if unit == null or not unit.alive:
			continue
		if _sim.active_expedition != null:
			if _sim.active_expedition.unit_states.has(unit_id):
				alive_selected.append(unit_id)
		elif not unit.in_dungeon:
			alive_selected.append(unit_id)
	_selected_unit_ids = alive_selected
	# Entrada seleccionada que dejó de ser válida: fuera.
	if _selected_dungeon_id >= 0:
		var info: Dictionary = _sim.dungeon_info(
				_selected_dungeon_id)
		if info.is_empty() or not bool(info.get("discovered", false)) \
				or _sim.active_expedition != null:
			_selected_dungeon_id = -1
	if _selected_enemy_id >= 0:
		var enemy: EnemyUnit = _sim.get_enemy(_selected_enemy_id)
		if enemy == null or not enemy.alive:
			_selected_enemy_id = -1
	_push_combat_snapshots(false)
	_push_dungeon_snapshots(false)
	var minimap_creatures: Array[Dictionary] = []
	for creature: Variant in _sim_creatures():
		if not _creature_alive(creature):
			continue
		var pos: Vector2 = _creature_pos_cells(creature)
		minimap_creatures.append({
			"cell": _world.index(floori(pos.x), floori(pos.y)),
			"type_id": StringName(_creature_field(
					creature, &"type_id", &"")),
		})
	_minimap.set_creatures(minimap_creatures)
	# Minimapa solo si cambió el conjunto de edificios.
	var signature: String = ""
	for entry: Dictionary in snapshots:
		signature += "%d:%s:%d;" % [int(entry["cell"]),
				String(entry["state"]), int(entry["level"])]
	if signature != _minimap_signature:
		_minimap_signature = signature
		_minimap.set_buildings(snapshots)
	if _registry != null \
			and _registry.discovered_count != _last_discovered_count:
		_last_discovered_count = _registry.discovered_count
		_minimap.refresh()
	# Selección que ya no existe (demolido/destruido): fuera.
	if _selected_building_id >= 0 \
			and _sim.get_building(_selected_building_id) == null:
		_selected_building_id = -1
		_board_view.selected_building_id = -1
		_hud.clear_selection()
	if _selected_worker_id >= 0 \
			and _sim.get_worker(_selected_worker_id) == null:
		_selected_worker_id = -1
		_board_view.selected_worker_id = -1
		_hud.clear_selection()
	if _selected_creature_id >= 0 \
			and _find_creature(_selected_creature_id) == null:
		_selected_creature_id = -1
		_board_view.selected_creature_id = -1
		_hud.clear_selection()
	_update_settlement_hud()
	_update_military_hud()
	if not _guardian_hud.is_empty():
		_hud.update_guardian(
				String(_guardian_hud.get("name", "Guardián")),
				int(_guardian_hud.get("hp", 0)),
				int(_guardian_hud.get("hp_max", 0)),
				int(_guardian_hud.get("phase", 1)))
	_hud.update_phase5(_phase5_hud_info())
	_refresh_selection_panel()
	_update_ghost(_board_view.hover_cell)
	_board_view.refresh()


func _update_settlement_hud() -> void:
	if _sim == null:
		return
	var amounts: Array = []
	amounts.resize(7)
	for resource: int in range(7):
		amounts[resource] = _sim.bank.amount(resource)
	var has_house: bool = false
	var has_wall: bool = false
	for building: BuildingInstance in _sim.buildings:
		if building.building_id == &"house" and building.is_built():
			has_house = true
		if building.building_id == &"wall" and building.is_built():
			has_wall = true
	var train_reason: String = ""
	if _sim.command_center() == null:
		train_reason = "sin centro de mando"
	elif _sim.population() >= _sim.pop_cap:
		train_reason = "población al máximo"
	elif not _sim.bank.can_afford(SettlementSim.TRAIN_COST):
		train_reason = "sin recursos"
	_hud.update_settlement(amounts, _sim.bank.capacity,
			_sim.population(), _sim.pop_cap, _sim.starving,
			has_house, _build_mode_id, _sim.auto_assign, train_reason,
			has_wall)


func _on_selection_close_requested() -> void:
	_clear_selection()
	_refresh_settlement_presentation()


func _refresh_selection_panel() -> void:
	if _sim == null:
		return
	if _selected_building_id >= 0:
		var building: BuildingInstance = _sim.get_building(
				_selected_building_id)
		if building != null:
			_hud.show_building_selection(
					_building_selection_info(building))
	elif _selected_worker_id >= 0:
		var worker: Worker = _sim.get_worker(_selected_worker_id)
		if worker != null:
			_hud.show_worker_selection(_worker_selection_info(worker))
	elif _selected_creature_id >= 0:
		var creature: Variant = _find_creature(_selected_creature_id)
		if creature != null:
			_hud.show_creature_selection(
					_creature_selection_info(creature))
	elif _selected_dungeon_id >= 0:
		_hud.show_dungeon_selection(_dungeon_selection_info())
	elif _selected_dungeon_enemy_id >= 0:
		var dungeon_info: Dictionary = \
				_dungeon_enemy_selection_info()
		if not dungeon_info.is_empty():
			_hud.show_dungeon_enemy_selection(dungeon_info)
		else:
			_selected_dungeon_enemy_id = -1
			_hud.clear_selection()
	elif not _selected_unit_ids.is_empty():
		_hud.show_unit_selection(_unit_selection_info())
	elif _selected_enemy_id >= 0:
		var enemy: EnemyUnit = _sim.get_enemy(_selected_enemy_id)
		if enemy != null and enemy.alive:
			_hud.show_enemy_selection(_enemy_selection_info(enemy))


func _building_selection_info(building: BuildingInstance) -> Dictionary:
	var entry: Dictionary = GameHud.building_info(building.building_id)
	var lines: Array[String] = []
	if building.is_site():
		var percent: int = 0
		if building.build_work_required > 0:
			percent = building.active_work_progress() * 100 \
					/ building.build_work_required
		lines.append("En obra: %d%% (%d/%d)" % [percent,
				building.active_work_progress(),
				building.build_work_required])
		var task: WorkerTask = _sim.task_queue.find_open_task(
				WorkerTask.Type.BUILD, -1, building.instance_id)
		var builders: int = task.assigned_worker_ids.size() \
				if task != null else 0
		lines.append("Constructores: %d/%d · clic en la obra "
				% [builders, SettlementSim.BUILD_MAX_WORKERS]
				+ "para priorizar")
	elif building.upgrading:
		var percent: int = 0
		if building.build_work_required > 0:
			percent = building.active_work_progress() * 100 \
					/ building.build_work_required
		lines.append("Mejorando a nivel %d: %d%%" % [
				building.level + 1, percent])
	else:
		lines.append("En pie")
	lines.append("Vida: %d/%d" % [building.hp, building.hp_max])
	if building.building_id == &"gate":
		if building.is_built():
			lines.append("Puerta construida: tus unidades y "
					+ "trabajadores pasan; enemigos y fauna quedan "
					+ "bloqueados y la atacan como estructura.")
		else:
			lines.append("Puerta en obra: bloquea a todos hasta "
					+ "completarse; al terminar dejará pasar solo "
					+ "a los tuyos.")
	elif building.building_id == &"wall":
		lines.append("Bloquea a todos; construye una Puerta de "
				+ "muralla para que pasen los tuyos.")
	if String(entry.get("hint", "")) != "":
		lines.append(String(entry["hint"]))
	var max_level: int = BuildingCatalog.max_level_of(
			building.building_id)
	var can_upgrade: bool = building.is_built() \
			and not building.upgrading and building.level < max_level
	var upgrade_label: String = "Mejorar"
	if can_upgrade:
		upgrade_label = "Mejorar (%s)" % GameHud.cost_text(
				BuildingCatalog.upgrade_cost(
						building.building_id, building.level))
	elif building.is_built() and building.level >= max_level \
			and max_level > 1:
		lines.append("Nivel máximo")
	var refund: Dictionary = {}
	var base_cost: Dictionary = BuildingCatalog.cost_of(
			building.building_id)
	for key: Variant in base_cost.keys():
		if int(base_cost[key]) / 2 > 0:
			refund[int(key)] = int(base_cost[key]) / 2
	var info: Dictionary = {
		"instance_id": building.instance_id,
		"title": "%s · Nivel %d" % [
			GameHud.building_name(building.building_id), building.level],
		"lines": "\n".join(lines),
		"can_upgrade": can_upgrade,
		"upgrade_label": upgrade_label,
		"can_repair": building.hp < building.hp_max,
		"repair_label": "Reparar (madera)",
		"can_work": building.is_built() \
				and BuildingCatalog.is_producer(building.building_id),
		"work_label": "Trabajar",
		"can_demolish": building.building_id != &"command_center",
		"demolish_label": "Demoler (+%s)" % GameHud.cost_text(refund),
	}
	if building.building_id == &"barracks" and building.is_built():
		info.merge(_recruit_info(building))
	return info


func _creature_selection_info(creature: Variant) -> Dictionary:
	var type_id: StringName = StringName(
			_creature_field(creature, &"type_id", &""))
	var info: Dictionary = FAUNA_INFO.get(type_id, {})
	var lines: Array[String] = []
	lines.append("Vida: %d/%d" % [
		int(_creature_field(creature, &"hp", 0)),
		int(_creature_field(creature, &"hp_max", 0))])
	lines.append("Peligro: %s" % String(info.get("danger", "—")))
	lines.append("Botín: %s" % String(info.get("loot", "—")))
	lines.append("Clic en la criatura o botón Cazar: "
			+ "hasta 2 cazadores")
	return {
		"creature_id": int(_creature_field(creature, &"creature_id", -1)),
		"title": _fauna_name(type_id),
		"lines": "\n".join(lines),
	}


func _worker_selection_info(worker: Worker) -> Dictionary:
	var state_names: Dictionary = {
		"IDLE": "En espera", "MOVING": "En camino",
		"WORKING": "Trabajando", "RETURNING": "Entregando carga",
		"WAITING": "Esperando hueco en almacén",
	}
	var lines: Array[String] = []
	lines.append("Estado: %s" % String(state_names.get(
			_worker_state_name(worker.state), "—")))
	if worker.task_id >= 0:
		var task: WorkerTask = _sim.task_queue.get_task(worker.task_id)
		if task != null:
			lines.append("Tarea: %s" % _task_description(task))
	else:
		lines.append("Sin tarea (clic en casilla revelada: mover)")
	if worker.carry_amount > 0:
		lines.append("Carga: %d/%d de %s" % [worker.carry_amount,
				Worker.CARRY_CAPACITY,
				WorldData.RESOURCE_NAMES[worker.carry_resource]
				.to_lower()])
	else:
		lines.append("Carga: 0/%d" % Worker.CARRY_CAPACITY)
	lines.append("Vida: %d/%d" % [worker.hp, Worker.MAX_HP])
	return {
		"worker_id": worker.worker_id,
		"title": "Trabajador #%d" % worker.worker_id,
		"lines": "\n".join(lines),
	}


func _task_description(task: WorkerTask) -> String:
	if String(task.type_name()) == "hunt":
		return "cazar una criatura"
	match task.type:
		WorkerTask.Type.GATHER:
			if task.target_cell >= 0:
				return "recolectar %s" % WorldData.RESOURCE_NAMES[
						_world.resources[task.target_cell]].to_lower()
			return "recolectar"
		WorkerTask.Type.BUILD:
			return "construir %s" % _task_building_name(task)
		WorkerTask.Type.REPAIR:
			return "reparar %s" % _task_building_name(task)
		WorkerTask.Type.WORK_AT:
			return "producir en %s" % _task_building_name(task)
		WorkerTask.Type.MOVE:
			return "moverse"
	return "—"


func _task_building_name(task: WorkerTask) -> String:
	var building: BuildingInstance = _sim.get_building(
			task.building_instance_id)
	if building == null:
		return "edificio"
	return GameHud.building_name(building.building_id).to_lower()


# --- Órdenes desde el HUD (intenciones; decide la sim) ---

func _order_feedback(result: Array, ok_text: String) -> bool:
	var ok: bool = result.size() > 0 and bool(result[0])
	if ok:
		AudioManager.play_sfx(&"order", -13.0, 0.04)
		_update_hud(ok_text)
	else:
		var reason: StringName = result[1] if result.size() > 1 else &""
		AudioManager.play_sfx(&"error", -10.0, 0.03)
		_update_hud("No se pudo: %s" % _reason_text(reason))
	_refresh_settlement_presentation()
	return ok


func _orders_blocked() -> bool:
	if _screen_state != &"playing":
		return true
	if _sim == null or _game == null:
		_update_hud("Sin partida; nueva partida")
		return true
	if _game.status != MinesweeperGame.Status.PLAYING:
		_update_hud(_status_after_action())
		return true
	if _paused:
		_update_hud("Pausa: reanuda (Espacio) para dar órdenes")
		return true
	return false


func _on_build_requested(building_id: StringName) -> void:
	if _sim == null:
		return
	if _dungeon_view:
		_update_hud("Estás dentro de la mazmorra: sal o retírate "
				+ "para construir en el exterior")
		_refresh_settlement_presentation()
		return
	if _card_target_id != &"":
		_cancel_card_target()
	if building_id == _build_mode_id:
		_cancel_build_mode()
		_update_hud("Construcción cancelada")
		return
	_build_mode_id = building_id
	_clear_selection()
	_update_ghost(_board_view.hover_cell)
	_refresh_settlement_presentation()
	_update_hud("Construyendo %s (%s): clic en casilla revelada; "
			% [GameHud.building_name(building_id),
				GameHud.cost_text(BuildingCatalog.cost_of(building_id))]
			+ "clic derecho o Esc cancela, Mayús coloca varias")


func _cancel_build_mode() -> void:
	_build_mode_id = &""
	_ghost_reason = &""
	_board_view.ghost_building_id = &""
	_board_view.ghost_cell = Vector2i(-1, -1)
	_board_view.ghost_valid = false
	_last_tile_info = ""
	_refresh_settlement_presentation()


func _clear_selection() -> void:
	_selected_building_id = -1
	_selected_worker_id = -1
	_selected_creature_id = -1
	_selected_unit_ids = []
	_selected_enemy_id = -1
	_selected_dungeon_id = -1
	_selected_dungeon_enemy_id = -1
	_pending_order = &""
	_board_view.selected_building_id = -1
	_board_view.selected_worker_id = -1
	_board_view.selected_creature_id = -1
	_board_view.selected_unit_ids = []
	_board_view.selected_enemy_id = -1
	_board_view.selected_dungeon_id = -1
	_board_view.selected_dungeon_enemy_id = -1
	_hud.clear_selection()


func _on_train_worker_requested() -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.order_train_worker(),
			"Entrenando trabajador en el centro de mando")


func _on_auto_assign_changed(enabled: bool) -> void:
	if _sim == null:
		return
	# Ajuste, no orden: se permite también en pausa.
	_sim.set_auto_assign(enabled)
	_update_hud("Auto-asignación %s"
			% ("activada" if enabled else "desactivada"))
	_refresh_settlement_presentation()


func _on_upgrade_requested(instance_id: int) -> void:
	if _orders_blocked():
		return
	var building: BuildingInstance = _sim.get_building(instance_id)
	var name_text: String = GameHud.building_name(
			building.building_id) if building != null else "Edificio"
	_order_feedback(_sim.order_upgrade(instance_id),
			"Mejorando %s" % name_text)


func _on_demolish_requested(instance_id: int) -> void:
	if _orders_blocked():
		return
	var building: BuildingInstance = _sim.get_building(instance_id)
	var name_text: String = GameHud.building_name(
			building.building_id) if building != null else "Edificio"
	if _order_feedback(_sim.demolish_building(instance_id),
			"%s demolido (reembolso aplicado)" % name_text):
		if _selected_building_id == instance_id:
			_clear_selection()
			_refresh_settlement_presentation()


func _on_repair_requested(instance_id: int) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.order_repair(instance_id),
			"Reparación ordenada (consume madera)")


func _on_work_at_requested(instance_id: int) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.order_work_at(instance_id),
			"Trabajador asignado a producir")


func _on_stop_worker_requested(worker_id: int) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.order_stop_worker(worker_id),
			"Trabajador #%d detenido" % worker_id)


func _reason_text(reason: StringName) -> String:
	match reason:
		&"unknown_building":
			return "edificio desconocido"
		&"not_buildable":
			return "ese edificio no se construye"
		&"locked_by_campaign":
			return "se desbloquea en otra región de la campaña"
		&"out_of_bounds":
			return "fuera del mapa"
		&"not_discovered":
			return "casilla sin descubrir"
		&"not_revealed":
			return "solo se construye sobre casilla revelada"
		&"blocked_terrain":
			return "terreno intransitable"
		&"deposit_present":
			return "hay un depósito en la casilla"
		&"occupied":
			return "casilla ocupada por un edificio"
		&"invalid_terrain":
			return "terreno no válido para ese edificio"
		&"missing_prereq":
			return "falta el edificio requisito (Casa para el cuartel, Muralla para la puerta)"
		&"cannot_afford":
			return "recursos insuficientes"
		&"blocks_path":
			return "bloquearía el paso de los trabajadores"
		&"unknown_instance":
			return "ese edificio ya no existe"
		&"cannot_demolish_command_center":
			return "el centro de mando no se puede demoler"
		&"not_built":
			return "aún está en obra"
		&"already_upgrading":
			return "ya se está mejorando"
		&"max_level":
			return "nivel máximo alcanzado"
		&"no_active_work":
			return "no hay obra activa ahí"
		&"no_deposit":
			return "no hay depósito que recolectar"
		&"not_damaged":
			return "no está dañado"
		&"not_producer":
			return "ese edificio no produce"
		&"unknown_worker":
			return "ese trabajador ya no existe"
		&"not_transitable":
			return "destino intransitable"
		&"no_path":
			return "sin ruta hasta ahí"
		&"no_command_center":
			return "sin centro de mando en pie"
		&"population_cap":
			return "población al máximo: construye Casas"
		&"invalid_amount":
			return "cantidad no válida"
		&"unknown_creature":
			return "esa criatura ya no existe"
		&"creature_dead":
			return "esa criatura ya está muerta"
		&"unknown_unit":
			return "esa unidad ya no existe"
		&"unknown_enemy":
			return "ese enemigo ya no existe"
		&"enemy_dead":
			return "ese enemigo ya está muerto"
		&"not_barracks":
			return "solo se recluta en el cuartel"
		&"queue_full":
			return "cola de reclutamiento llena (5)"
		&"queue_empty":
			return "la cola está vacía"
		&"no_units":
			return "ninguna unidad seleccionada"
		&"already_revealed":
			return "casilla ya revelada"
		&"flagged":
			return "casilla marcada con bandera"
		&"blocked":
			return "casilla bloqueada"
		&"game_over":
			return "la partida terminó"
		&"dungeon_entrance":
			return "hay una entrada de mazmorra en la casilla"
		&"unknown_dungeon":
			return "esa mazmorra ya no existe"
		&"expedition_active":
			return "ya hay una expedición dentro de una mazmorra"
		&"dungeon_not_discovered":
			return "la entrada aún no está descubierta"
		&"too_many_units":
			return "máximo 6 unidades por expedición"
		&"duplicate_unit":
			return "unidad repetida en la selección"
		&"unit_too_far":
			return "alguna unidad está lejos de la entrada (radio 2)"
		&"no_expedition":
			return "no hay expedición dentro"
		&"not_floor":
			return "eso no es suelo de la mazmorra"
		&"not_at_entrance":
			return "solo se sale desde la casilla de entrada; usa Retirarse"
		&"unknown_card":
			return "carta desconocida"
		&"not_in_hand":
			return "esa carta no está en tu mano"
		&"invalid_target":
			return "esa carta necesita una casilla objetivo"
		&"no_safe_cells":
			return "no hay casillas seguras ocultas en ese radio"
		&"no_valid_target":
			return "sin objetivo válido ahora mismo"
		&"no_draft":
			return "no hay draft activo"
		&"not_in_draft":
			return "esa carta no está en el draft"
		&"discard_not_in_hand":
			return "la carta a descartar no está en tu mano"
		&"hand_full":
			return "mano llena (5): juega o descarta una carta"
		&"deck_empty":
			return "mazo y descarte vacíos"
		&"unknown_relic":
			return "reliquia desconocida"
		&"duplicate_relic":
			return "reliquia ya poseída"
		&"":
			return "motivo desconocido"
		_:
			return String(reason)


# --- Fantasma de construcción ---

func _update_ghost(cell: Vector2i) -> void:
	if _dungeon_view and _card_target_id == &"":
		_board_view.ghost_building_id = &""
		_board_view.ghost_cell = Vector2i(-1, -1)
		_board_view.ghost_valid = false
		return
	_board_view.ghost_building_id = _build_mode_id
	_board_view.ghost_cell = cell
	if _build_mode_id == &"" or _sim == null \
			or not _game.grid.in_bounds(cell.x, cell.y):
		_board_view.ghost_valid = false
		_ghost_reason = &"out_of_bounds" \
				if _build_mode_id != &"" else &""
		return
	_ghost_reason = _sim.validate_placement(
			_build_mode_id, _game.grid.index(cell.x, cell.y))
	_board_view.ghost_valid = _ghost_reason == &""


# --- Cámara ---

func _fit_camera() -> void:
	var board_size: Vector2 = _board_view.board_pixel_size()
	var viewport_size: Vector2 = get_viewport_rect().size
	var fit_zoom: float = minf(
			viewport_size.x / (board_size.x + 64.0),
			viewport_size.y / (board_size.y + 190.0))
	# Interior pequeño: permite acercar más que en el exterior.
	var max_fit: float = 1.6 if _board_view.dungeon_mode else 1.25
	_camera.zoom = Vector2.ONE * clampf(fit_zoom, ZOOM_MIN, max_fit)
	_camera.position = board_size * 0.5
	_clamp_camera()


func _clamp_camera() -> void:
	var board_size: Vector2 = _board_view.board_pixel_size()
	var half_view: Vector2 = get_viewport_rect().size * 0.5 / _camera.zoom.x
	var margin: float = 160.0
	var min_pos: Vector2 = Vector2(-margin, -margin) + half_view
	var max_pos: Vector2 = board_size + Vector2(margin, margin) - half_view
	if min_pos.x > max_pos.x:
		_camera.position.x = board_size.x * 0.5
	else:
		_camera.position.x = clampf(_camera.position.x, min_pos.x, max_pos.x)
	if min_pos.y > max_pos.y:
		_camera.position.y = board_size.y * 0.5
	else:
		_camera.position.y = clampf(_camera.position.y, min_pos.y, max_pos.y)
	_update_minimap_viewport()
	# BoardView recorta a lo visible: si la cámara o el viewport
	# cambiaron, hay que redibujar o quedan franjas sin casillas.
	var viewport_size: Vector2 = get_viewport_rect().size
	if _camera.position != _last_camera_position \
			or _camera.zoom.x != _last_camera_zoom \
			or viewport_size != _last_viewport_size:
		_last_camera_position = _camera.position
		_last_camera_zoom = _camera.zoom.x
		_last_viewport_size = viewport_size
		_board_view.refresh()


func _on_viewport_size_changed() -> void:
	_clamp_camera()
	_board_view.refresh()
	_minimap.refresh()


func _update_hud(status_text: String) -> void:
	if _game != null:
		_hud.set_dangers_remaining(_game.dangers_remaining())
	_hud.set_seed(GameState.seed_value)
	_hud.set_status(status_text)


func _status_after_action() -> String:
	if _game == null:
		return "Sin partida; nueva partida"
	if _sim != null and _sim.settlement_defeated:
		return "El centro de mando ha caído"
	match _game.status:
		MinesweeperGame.Status.WON:
			return "¡Victoria! Región asegurada"
		MinesweeperGame.Status.LOST:
			return "Derrota: revelaste un peligro"
		_:
			if _dungeon_view and _sim != null \
					and _sim.active_expedition != null:
				return "Expedición dentro de la mazmorra (el " \
						+ "exterior sigue en marcha)"
			if _sim != null and _sim.military_starving:
				return "¡El ejército pasa hambre! Pega y se mueve " \
						+ "a mitad de ritmo"
			if _sim != null and _sim.starving:
				return "¡Sin alimentos! El trabajo va a mitad de ritmo"
			return "Jugando"


func _update_minimap_viewport() -> void:
	# Dentro de la mazmorra el minimapa sigue mostrando el exterior
	# con la cámara exterior guardada, no la interior.
	var cam_pos: Vector2 = _camera.position
	var cam_zoom: float = _camera.zoom.x
	if _dungeon_view and _card_target_id == &"":
		cam_pos = _exterior_camera_pos
		cam_zoom = maxf(0.05, _exterior_camera_zoom)
	var half_view: Vector2 = get_viewport_rect().size * 0.5 / cam_zoom
	_minimap.set_viewport_world_rect(Rect2(
			cam_pos - half_view, half_view * 2.0))


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before: Vector2 = _screen_to_world(screen_pos)
	var new_zoom: float = clampf(
			_camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	_camera.zoom = Vector2.ONE * new_zoom
	var after: Vector2 = _screen_to_world(screen_pos)
	_camera.position += before - after
	_clamp_camera()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


# --- Bucle principal ---

func _process(delta: float) -> void:
	_update_shake(delta)
	_check_end_state()
	if _screen_state != &"playing":
		return
	_audio_state_timer -= delta
	if _audio_state_timer <= 0.0:
		_audio_state_timer = 0.6
		_update_audio_state()
	if _mouse_pressed and not Input.is_mouse_button_pressed(
			MOUSE_BUTTON_LEFT):
		_mouse_pressed = false
		_mouse_dragging = false
		_drag_selecting = false
		_board_view.drag_select_active = false
	if _middle_dragging and not Input.is_mouse_button_pressed(
			MOUSE_BUTTON_MIDDLE):
		_middle_dragging = false
	var direction: Vector2 = Input.get_vector(
			"camera_left", "camera_right", "camera_up", "camera_down")
	if direction != Vector2.ZERO:
		_camera.position += direction * CAMERA_SPEED * delta / _camera.zoom.x
		_clamp_camera()
	_advance_simulation(delta)
	if _touches.is_empty():
		var hover: Vector2i = _board_view.cell_at_world(
				get_global_mouse_position())
		if hover != _board_view.hover_cell:
			_board_view.hover_cell = hover
			_update_ghost(hover)
			if _card_target_id != &"":
				_board_view.card_target_cell = \
						_game.grid.index(hover.x, hover.y) \
						if _game != null and _game.grid.in_bounds(
								hover.x, hover.y) else -1
			_board_view.refresh()
		if hover != _last_tile_info_cell or _last_tile_info.is_empty():
			_last_tile_info_cell = hover
			_last_tile_info = _dungeon_tile_info_text(hover) \
					if _board_view.dungeon_mode \
					else _tile_info_text(hover)
			_hud.set_tile_info(_last_tile_info)
	elif _touches.size() == 1 and not _touch_dragging \
			and not _touch_consumed:
		var held: float = float(Time.get_ticks_msec()
				- _touch_start_msec) / 1000.0
		if held >= LONG_PRESS_SECONDS:
			_touch_consumed = true
			if _card_target_id != &"":
				_cancel_card_target()
			elif _build_mode_id != &"":
				_cancel_build_mode()
				_update_hud("Construcción cancelada")
			elif _board_view.dungeon_mode:
				_update_hud("Dentro no hay banderas: toca suelo "
						+ "para mover o un enemigo para atacar")
			else:
				var world_pos: Vector2 = _screen_to_world(
						_touch_start_pos)
				_apply_flag(_board_view.cell_at_world(world_pos))


func _advance_simulation(delta: float) -> void:
	if _sim == null or _game == null:
		return
	delta *= GameState.game_speed()
	if _paused:
		# Sin acumular: al reanudar no hay salto de tiempo.
		_sim_accumulator = 0.0
		return
	_board_view.anim_time += delta
	var playing: bool = _game.status == MinesweeperGame.Status.PLAYING \
			and not _sim.settlement_defeated \
			and _sim.campaign_outcome == &"" 
	var steps: int = 0
	if playing:
		_sim_accumulator += delta
		if _sim_accumulator >= SIM_STEP_SECONDS:
			# Posiciones previas al lote: origen de la interpolación.
			_worker_prev_pos = _worker_curr_pos.duplicate()
			_creature_prev_pos = _creature_curr_pos.duplicate()
			_unit_prev_pos = _unit_curr_pos.duplicate()
			_enemy_prev_pos = _enemy_curr_pos.duplicate()
			_dungeon_unit_prev_pos = \
					_dungeon_unit_curr_pos.duplicate()
			_dungeon_enemy_prev_pos = \
					_dungeon_enemy_curr_pos.duplicate()
		_in_sim_tick = true
		var max_steps: int = int(ceil(float(SIM_MAX_STEPS_PER_FRAME)
				* GameState.game_speed()))
		while _sim_accumulator >= SIM_STEP_SECONDS \
				and steps < max_steps:
			_sim.tick()
			_sim_accumulator -= SIM_STEP_SECONDS
			steps += 1
		_in_sim_tick = false
		if steps == max_steps \
				and _sim_accumulator >= SIM_STEP_SECONDS:
			_sim_accumulator = 0.0  # exceso descartado, sin espiral
		if steps > 0:
			_capture_worker_positions(false)
			_capture_creature_positions(false)
			_capture_combat_positions(false)
			_capture_dungeon_positions(false)
			_last_tile_info = ""  # cantidades/estado pueden cambiar
			_sync_dungeon_view()
			_refresh_settlement_presentation()
			_apply_event_status()
			_maybe_autosave()
			if _sim.settlement_defeated:
				_update_hud(_status_after_action())
			_check_end_state()
	else:
		_sim_accumulator = 0.0
	# Redibujo: cada frame con trabajadores en movimiento
	# (interpolación); si no, animación visible a ~8 fps.
	if not _order_markers.is_empty() \
			or not _dungeon_order_markers.is_empty():
		_marker_timer += delta
		if _marker_timer >= 1.2:
			_order_markers = []
			_dungeon_order_markers = []
			_board_view.order_markers = []
			_refresh_settlement_presentation()
	if _any_worker_moving() or _any_creature_moving() \
			or _any_combat_moving() or _any_dungeon_moving():
		_push_worker_snapshots(true)
		_push_creature_snapshots(true)
		_push_combat_snapshots(true)
		_push_dungeon_snapshots(true)
		_board_view.refresh()
	else:
		_anim_timer += delta
		if _anim_timer >= ANIM_REDRAW_SECONDS:
			_anim_timer = 0.0
			if _board_view.has_visible_animation():
				_push_worker_snapshots(false)
				_push_creature_snapshots(false)
				_push_combat_snapshots(false)
				_push_dungeon_snapshots(false)
				_board_view.refresh()


# --- Acciones sobre el tablero ---

## Clic izquierdo / toque. Prioridad: modo construcción (Mayús =
## colocar varias), orden militar pendiente de destino, enemigo
## cercano (con ejército seleccionado: atacar; si no, seleccionar),
## unidad propia cercana (seleccionar; Mayús añade al grupo),
## criatura cercana (selecciona y caza), Mayús+clic en zona
## descubierta (caza en zona), modo bandera, edificio (obra:
## prioriza), trabajador cercano, con ejército seleccionado clic
## en casilla revelada transitable = mover, recolectar depósito,
## mover al trabajador seleccionado, revelar (con emboscada si hay
## ejército en radio).
func _apply_primary(cell: Vector2i, world_pos: Vector2,
		shift_pressed: bool) -> void:
	if _game == null or _sim == null:
		return
	# Modo objetivo de carta: el clic fija la casilla exterior.
	if _card_target_id != &"":
		if not _game.grid.in_bounds(cell.x, cell.y):
			_update_hud("Objetivo fuera del mapa (Esc cancela)")
			return
		_play_card_at(_card_target_id,
				_game.grid.index(cell.x, cell.y))
		return
	if _board_view.dungeon_mode:
		_apply_primary_dungeon(cell, world_pos, shift_pressed)
		return
	if not _game.grid.in_bounds(cell.x, cell.y):
		return
	var idx: int = _game.grid.index(cell.x, cell.y)
	if _build_mode_id != &"":
		_apply_build_placement(cell, idx, shift_pressed)
		return
	if _pending_order != &"" and not _selected_unit_ids.is_empty():
		var order: StringName = _pending_order
		_pending_order = &""
		var pending_enemy: EnemyUnit = _enemy_near(world_pos)
		if pending_enemy != null and order == &"attack_move":
			_on_attack_enemy_requested(pending_enemy.enemy_id)
			_add_order_marker(pending_enemy.cell_idx, &"attack")
		else:
			_issue_cell_order(order, idx)
		return
	var enemy: EnemyUnit = _enemy_near(world_pos)
	if enemy != null:
		if not _selected_unit_ids.is_empty():
			_on_attack_enemy_requested(enemy.enemy_id)
			_add_order_marker(enemy.cell_idx, &"attack")
			_board_view.refresh()
		else:
			_selected_enemy_id = enemy.enemy_id
			_selected_building_id = -1
			_selected_worker_id = -1
			_selected_creature_id = -1
			_selected_dungeon_id = -1
			_refresh_settlement_presentation()
			_update_hud("%s avistado" % _enemy_name(enemy.type_id))
		return
	var unit: MilitaryUnit = _unit_near(world_pos)
	if unit != null:
		if shift_pressed and not _selected_unit_ids.is_empty():
			var group: Array[int] = _selected_unit_ids.duplicate()
			if group.has(unit.unit_id):
				group.erase(unit.unit_id)
			else:
				group.append(unit.unit_id)
			_select_units(group)
		else:
			_select_units([unit.unit_id])
		return
	var dungeon_entry: Dictionary = _dungeon_entrance_at(idx)
	if not dungeon_entry.is_empty():
		# Inspeccionar la entrada conserva el ejército seleccionado
		# (es quien entraría); el panel dice si puede o por qué no.
		_selected_dungeon_id = int(dungeon_entry["dungeon_id"])
		_selected_building_id = -1
		_selected_worker_id = -1
		_selected_creature_id = -1
		_selected_enemy_id = -1
		_refresh_settlement_presentation()
		_update_hud("%s · peligro %d%s" % [
				String(dungeon_entry.get("name", "Mazmorra")),
				int(dungeon_entry.get("danger_level", 1)),
				" · limpiada" if bool(dungeon_entry.get(
						"cleared", false)) else ""])
		return
	var creature: Variant = _creature_near(world_pos)
	if creature != null:
		_select_creature(creature)
		if _paused:
			_update_hud("Pausa: reanuda (Espacio) para cazar")
		elif _game.status != MinesweeperGame.Status.PLAYING:
			_update_hud(_status_after_action())
		else:
			_order_hunt(int(_creature_field(
					creature, &"creature_id", -1)))
		return
	if shift_pressed and _registry.is_discovered(idx):
		if _orders_blocked():
			return
		_order_hunt_zone(idx)
		return
	if _flag_mode:
		_apply_flag(cell)
		return
	var building: BuildingInstance = _sim.building_at_cell(idx)
	if building != null:
		_selected_building_id = building.instance_id
		_selected_worker_id = -1
		_selected_creature_id = -1
		_selected_unit_ids = []
		_selected_enemy_id = -1
		_selected_dungeon_id = -1
		_refresh_settlement_presentation()
		if building.has_active_work() and not _paused \
				and _game.status == MinesweeperGame.Status.PLAYING:
			# Clic en obra: su tarea build sube a prioridad jugador.
			_order_feedback(_sim.order_build(building.instance_id),
					"Obra de %s priorizada"
					% GameHud.building_name(building.building_id)
					.to_lower())
		else:
			_update_hud("%s seleccionado"
					% GameHud.building_name(building.building_id))
		return
	var worker: Worker = _worker_near(world_pos)
	var has_deposit: bool = _registry.is_discovered(idx) \
			and _game.grid.states[idx] == GridData.TileState.REVEALED \
			and _world.resources[idx] != WorldData.ResourceType.NONE \
			and _world.resource_amounts[idx] > 0
	if worker != null and (not has_deposit
			or _worker_distance_cells(worker, world_pos) <= 0.38):
		_selected_worker_id = worker.worker_id
		_selected_building_id = -1
		_selected_creature_id = -1
		_selected_unit_ids = []
		_selected_enemy_id = -1
		_selected_dungeon_id = -1
		_refresh_settlement_presentation()
		_update_hud("Trabajador #%d seleccionado" % worker.worker_id)
		return
	if _paused:
		_update_hud("Pausa: reanuda (Espacio) para dar órdenes")
		return
	if _game.status != MinesweeperGame.Status.PLAYING:
		_update_hud(_status_after_action())
		return
	if not _selected_unit_ids.is_empty() \
			and _game.grid.states[idx] == GridData.TileState.REVEALED \
			and _sim.is_transitable_cell(idx):
		_issue_cell_order(&"move", idx)
		return
	if has_deposit:
		_order_feedback(_sim.order_gather(idx),
				"Recolectando %s" % WorldData.RESOURCE_NAMES[
						_world.resources[idx]].to_lower())
		return
	if _selected_worker_id >= 0 \
			and _game.grid.states[idx] == GridData.TileState.REVEALED:
		_order_feedback(
				_sim.order_move(_selected_worker_id, idx),
				"Trabajador #%d en camino" % _selected_worker_id)
		return
	_apply_reveal(cell)


func _apply_build_placement(cell: Vector2i, idx: int,
		keep_building: bool) -> void:
	if _paused:
		_update_hud("Pausa: reanuda (Espacio) para construir")
		return
	if _game.status != MinesweeperGame.Status.PLAYING:
		_update_hud(_status_after_action())
		return
	_update_ghost(cell)
	if not _board_view.ghost_valid:
		# Inválido: motivo en el estado y sigue en modo.
		_update_hud("No se puede construir %s ahí: %s" % [
			GameHud.building_name(_build_mode_id).to_lower(),
			_reason_text(_ghost_reason)])
		_board_view.refresh()
		return
	var building_id: StringName = _build_mode_id
	var result: Array = _sim.place_building(building_id, idx)
	var ok: bool = result.size() > 0 and bool(result[0])
	if not ok:
		var reason: StringName = result[1] if result.size() > 1 else &""
		_update_hud("No se pudo construir: %s" % _reason_text(reason))
		_refresh_settlement_presentation()
		return
	# La obra nueva queda seleccionada para seguir su progreso.
	var placed: BuildingInstance = _sim.building_at_cell(idx)
	if placed != null:
		_selected_building_id = placed.instance_id
		_selected_worker_id = -1
		_selected_creature_id = -1
		_selected_unit_ids = []
		_selected_enemy_id = -1
	if keep_building:
		_update_hud("%s en obra: sigue colocando (Esc cancela)"
				% GameHud.building_name(building_id))
		_refresh_settlement_presentation()
	else:
		_build_mode_id = &""
		_board_view.ghost_building_id = &""
		_board_view.ghost_cell = Vector2i(-1, -1)
		_update_hud("%s en obra" % GameHud.building_name(building_id))
		_refresh_settlement_presentation()


func _worker_near(world_pos: Vector2) -> Worker:
	if _sim == null:
		return null
	var best: Worker = null
	var best_distance: float = 0.60
	for worker: Worker in _sim.workers:
		if not _worker_alive(worker):
			continue
		var distance: float = _worker_distance_cells(worker, world_pos)
		if distance < best_distance:
			best_distance = distance
			best = worker
	return best


func _worker_distance_cells(worker: Worker, world_pos: Vector2) -> float:
	var worker_pos: Vector2 = Vector2(
			float(worker.pos_milli_x) / 1000.0,
			float(worker.pos_milli_y) / 1000.0)
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	return worker_pos.distance_to(click_cells)


func _creature_near(world_pos: Vector2) -> Variant:
	var best: Variant = null
	var best_distance: float = 0.62
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	for creature: Variant in _sim_creatures():
		if not _creature_alive(creature):
			continue
		var distance: float = _creature_pos_cells(creature) \
				.distance_to(click_cells)
		if distance < best_distance:
			best_distance = distance
			best = creature
	return best


func _select_creature(creature: Variant) -> void:
	_selected_creature_id = int(
			_creature_field(creature, &"creature_id", -1))
	_selected_building_id = -1
	_selected_worker_id = -1
	_selected_unit_ids = []
	_selected_enemy_id = -1
	_refresh_settlement_presentation()


## Orden de caza defensiva: si la lógica de fauna aún no expone
## order_hunt, se dice en el estado en vez de romper.
func _order_hunt(creature_id: int) -> void:
	if not _sim.has_method("order_hunt"):
		_update_hud("La caza aún no está disponible en esta partida")
		return
	var creature: Variant = _find_creature(creature_id)
	var type_id: StringName = StringName(_creature_field(
			creature, &"type_id", &"")) if creature != null else &""
	var result: Variant = _sim.call("order_hunt", creature_id)
	_order_feedback(result if result is Array else [false, &""],
			"Cazando %s" % _fauna_name(type_id).to_lower())


func _order_hunt_zone(cell_idx: int) -> void:
	if not _sim.has_method("order_hunt_zone"):
		_update_hud("La caza en zona aún no está disponible")
		return
	var result: Variant = _sim.call("order_hunt_zone", cell_idx)
	_order_feedback(result if result is Array else [false, &""],
			"Caza en zona ordenada (radio 6)")


func _on_hunt_requested(creature_id: int) -> void:
	if _orders_blocked():
		return
	_order_hunt(creature_id)


func _apply_reveal(cell: Vector2i) -> void:
	if _paused or _game == null or _sim == null \
			or not _game.grid.in_bounds(cell.x, cell.y):
		return
	var idx: int = _game.grid.index(cell.x, cell.y)
	# Fase 4: la sim decide (emboscada si hay ejército en radio).
	var result: Array = _sim.reveal_cell(idx)
	var outcome: StringName = StringName(result[2]) \
			if result.size() > 2 else &"none"
	_board_view.show_dangers = _game.status == MinesweeperGame.Status.LOST
	_board_view.show_won_flags = _game.status == MinesweeperGame.Status.WON
	_capture_combat_positions(true)
	_refresh_settlement_presentation()
	_minimap.refresh()
	_last_discovered_count = _registry.discovered_count
	_last_tile_info = ""
	if outcome == &"ambush":
		_update_hud("¡Emboscada! El peligro era una guarida: "
				+ "2 trasgos y 1 orco atacan a tu ejército")
	elif outcome == &"lost":
		_update_hud("Derrota: revelaste un peligro sin ejército "
				+ "cerca que te protegiera")
	else:
		_update_hud(_status_after_action())


func _apply_flag(cell: Vector2i) -> void:
	if _board_view.dungeon_mode:
		_update_hud("Dentro no hay banderas: toca suelo para mover "
				+ "o un enemigo para atacar")
		return
	if _card_target_id != &"":
		_cancel_card_target()
		return
	if _game == null or not _game.grid.in_bounds(cell.x, cell.y):
		return
	if _paused:
		_update_hud("Pausa: reanuda (Espacio) para marcar")
		return
	_game.toggle_flag(_game.grid.index(cell.x, cell.y))
	_board_view.refresh()
	_last_tile_info = ""
	_update_hud(_status_after_action())


## Texto de la casilla bajo el cursor para el HUD. Lo no descubierto
## no filtra terreno ni contenido: solo dice que está sin descubrir.
func _tile_info_text(cell: Vector2i) -> String:
	if _game == null or _world == null or _registry == null \
			or not _game.grid.in_bounds(cell.x, cell.y):
		return "Casilla: —"
	var idx: int = _game.grid.index(cell.x, cell.y)
	var prefix: String = ""
	if _card_target_id != &"":
		prefix = "Objetivo de %s · " % _card_name(_card_target_id)
	elif _build_mode_id != &"":
		prefix = "Construir %s: %s · " % [
			GameHud.building_name(_build_mode_id).to_lower(),
			"válido" if _board_view.ghost_valid
			else "no válido (%s)" % _reason_text(_ghost_reason)]
	if not _registry.is_discovered(idx):
		if _game.grid.states[idx] == GridData.TileState.FLAGGED:
			return prefix + "Casilla: sin descubrir (marcada)"
		return prefix + "Casilla: sin descubrir"
	var text: String = "Casilla: " \
			+ WorldData.BIOME_NAMES[_world.biomes[idx]]
	if _world.blocked[idx] == 1:
		text += " (intransitable)"
	if _sim != null:
		for creature: Variant in _sim_creatures():
			if not _creature_alive(creature):
				continue
			var creature_pos: Vector2 = _creature_pos_cells(creature)
			if floori(creature_pos.x) == cell.x \
					and floori(creature_pos.y) == cell.y:
				text += " · %s (clic: cazar)" % _fauna_name(
						StringName(_creature_field(
								creature, &"type_id", &""))).to_lower()
				break
		for enemy: EnemyUnit in _sim.alive_enemies():
			if enemy.cell_idx == idx:
				text += " · %s (%d/%d)" % [
						_enemy_name(enemy.type_id).to_lower(),
						enemy.hp, enemy.hp_max]
				break
		for unit: MilitaryUnit in _sim.alive_units():
			if unit.cell_idx == idx and not unit.in_dungeon:
				text += " · %s Nv%d (clic: seleccionar)" % [
						_unit_name(unit.type_id).to_lower(), unit.level]
				break
		for camp: EnemyCamp in _sim.camps:
			if not camp.cleared and camp.cell_idx == idx:
				text += " · campamento enemigo"
				break
		var building: BuildingInstance = _sim.building_at_cell(idx)
		if building != null:
			text += " · %s nivel %d%s" % [
				GameHud.building_name(building.building_id).to_lower(),
				building.level,
				" (en obra)" if building.is_site() else ""]
			if building.building_id == &"gate":
				text += " (pasan los tuyos; bloquea enemigos)" \
						if building.is_built() \
						else " (en obra bloquea a todos)"
		var dungeon_entry: Dictionary = _dungeon_entrance_at(idx)
		if not dungeon_entry.is_empty():
			text += " · %s, peligro %d%s (clic: inspeccionar)" % [
					String(dungeon_entry.get("name", "mazmorra"))
							.to_lower(),
					int(dungeon_entry.get("danger_level", 1)),
					", limpiada" if bool(dungeon_entry.get(
							"cleared", false)) else ""]
	if _world.resources[idx] != WorldData.ResourceType.NONE \
			and _world.resource_amounts[idx] > 0:
		text += " · %s ×%d (clic: recolectar)" % [
			WorldData.RESOURCE_NAMES[_world.resources[idx]],
			_world.resource_amounts[idx],
		]
	if _game.grid.states[idx] == GridData.TileState.REVEALED \
			and not _game.grid.is_danger(idx):
		text += " · peligros cerca: %d" % int(_game.grid.numbers[idx])
	if idx == _world.start_cell:
		text += " · campamento"
	return prefix + text


# --- Entrada ---

func _unhandled_input(event: InputEvent) -> void:
	if _screen_state == &"menu" or _screen_state == &"end":
		return
	if _screen_state == &"paused":
		if event.is_action_pressed("pause_game"):
			_on_screen_resume()
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var keycode: int = key_event.physical_keycode
			if keycode == 0:
				keycode = key_event.keycode
			if keycode == KEY_ESCAPE:
				# Esc cancela objetivo/orden/modo/selección antes
				# que pausar.
				if _card_target_id != &"":
					_cancel_card_target()
				elif _pending_order != &"":
					_pending_order = &""
					_refresh_settlement_presentation()
					_update_hud("Orden cancelada")
				elif _build_mode_id != &"":
					_cancel_build_mode()
					_update_hud("Construcción cancelada")
				elif _selected_building_id >= 0 \
						or _selected_worker_id >= 0 \
						or _selected_creature_id >= 0 \
						or not _selected_unit_ids.is_empty() \
						or _selected_enemy_id >= 0 \
						or _selected_dungeon_id >= 0 \
						or _selected_dungeon_enemy_id >= 0:
					_clear_selection()
					_refresh_settlement_presentation()
					_update_hud(_status_after_action())
				else:
					_toggle_pause()
				return
			if event.is_action_pressed("pause_game"):
				_toggle_pause()
				return
			# Órdenes militares (sin chocar con WASD de cámara).
			if _board_view.dungeon_mode \
					and not _selected_unit_ids.is_empty():
				match keycode:
					KEY_H:
						_on_unit_order_requested(&"hold")
						return
					KEY_R:
						_on_unit_order_requested(&"dungeon_retreat")
						return
					KEY_T:
						_on_unit_order_requested(&"dungeon_exit")
						return
			elif not _selected_unit_ids.is_empty() \
					and _card_target_id == &"":
				match keycode:
					KEY_M:
						_on_unit_order_requested(&"move")
						return
					KEY_F:
						_on_unit_order_requested(&"attack_move")
						return
					KEY_P:
						_on_unit_order_requested(&"patrol")
						return
					KEY_H:
						_on_unit_order_requested(&"hold")
						return
					KEY_X:
						_on_unit_order_requested(&"stop")
						return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventScreenTouch:
		_handle_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_touch_drag(event as InputEventScreenDrag)


func _toggle_pause() -> void:
	if _screen_state == &"playing":
		_screen_state = &"paused"
		_paused = true
		_sim_accumulator = 0.0
		_board_view.presentation_paused = true
		_hud.set_paused(true)
		_screens.show_pause()
		AudioManager.duck_music(-5.0, 1.2)
		_update_hud("Pausa")
	elif _screen_state == &"paused":
		_on_screen_resume()


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		_zoom_at(event.position, 1.12)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		_zoom_at(event.position, 1.0 / 1.12)
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_mouse_pressed = true
			_mouse_dragging = false
			_mouse_press_pos = event.position
			# Ctrl+arrastre: selección en grupo (no mueve cámara).
			_drag_selecting = event.ctrl_pressed
			_drag_start_screen = event.position
		else:
			if _drag_selecting:
				_finish_drag_select(event.position)
			elif _mouse_pressed and not _mouse_dragging:
				var world_pos: Vector2 = _screen_to_world(event.position)
				_apply_primary(_board_view.cell_at_world(world_pos),
						world_pos, event.shift_pressed)
			_mouse_pressed = false
			_mouse_dragging = false
			_drag_selecting = false
			_board_view.drag_select_active = false
			_board_view.refresh()
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		if _card_target_id != &"":
			_cancel_card_target()
		elif _board_view.dungeon_mode:
			var dungeon_world_pos: Vector2 = _screen_to_world(
					event.position)
			var dungeon_cell: Vector2i = _board_view.cell_at_world(
					dungeon_world_pos)
			var dungeon_enemy: Dictionary = _dungeon_enemy_near(
					dungeon_world_pos)
			if not dungeon_enemy.is_empty() \
					and not _selected_unit_ids.is_empty():
				_on_attack_dungeon_enemy_requested(
						int(dungeon_enemy["enemy_id"]))
			elif dungeon_cell.x >= 0 \
					and not _selected_unit_ids.is_empty():
				_issue_dungeon_move(dungeon_cell)
			else:
				_update_hud("Selecciona unidades de la expedición "
						+ "para dar órdenes dentro")
		elif _build_mode_id != &"":
			_cancel_build_mode()
			_update_hud("Construcción cancelada")
		elif _pending_order != &"":
			_pending_order = &""
			_refresh_settlement_presentation()
			_update_hud("Orden cancelada")
		elif not _selected_unit_ids.is_empty():
			# Clic derecho con ejército: atacar o mover.
			var world_pos: Vector2 = _screen_to_world(event.position)
			var cell: Vector2i = _board_view.cell_at_world(world_pos)
			var enemy: EnemyUnit = _enemy_near(world_pos)
			if enemy != null:
				_on_attack_enemy_requested(enemy.enemy_id)
				_add_order_marker(enemy.cell_idx, &"attack")
				_board_view.refresh()
			elif _game != null and _game.grid.in_bounds(
					cell.x, cell.y):
				_issue_cell_order(&"move",
						_game.grid.index(cell.x, cell.y))
		else:
			var world_pos: Vector2 = _screen_to_world(event.position)
			_apply_flag(_board_view.cell_at_world(world_pos))
	elif event.button_index == MOUSE_BUTTON_MIDDLE:
		_middle_dragging = event.pressed


func _finish_drag_select(screen_pos: Vector2) -> void:
	var start_world: Vector2 = _screen_to_world(_drag_start_screen)
	var end_world: Vector2 = _screen_to_world(screen_pos)
	var rect: Rect2 = Rect2(start_world, end_world - start_world) \
			.abs()
	if rect.size.x < BoardView.CELL_SIZE * 0.5 \
			and rect.size.y < BoardView.CELL_SIZE * 0.5:
		# Ctrl+clic sin arrastre: selección normal en ese punto.
		_apply_primary(_board_view.cell_at_world(end_world),
				end_world, false)
		return
	var selected: Array[int] = []
	if _sim != null and _board_view.dungeon_mode:
		for unit_id: int in _sim.active_expedition.unit_ids:
			var pos: Vector2 = _dungeon_unit_curr_pos.get(unit_id,
					Vector2(-10, -10))
			if rect.has_point(pos * BoardView.CELL_SIZE):
				selected.append(unit_id)
	elif _sim != null:
		for unit: MilitaryUnit in _sim.alive_units():
			if unit.in_dungeon:
				continue
			var pos_px: Vector2 = Vector2(
					float(unit.pos_milli_x) / 1000.0,
					float(unit.pos_milli_y) / 1000.0) \
					* BoardView.CELL_SIZE
			if rect.has_point(pos_px):
				selected.append(unit.unit_id)
	if selected.is_empty():
		_update_hud("Ninguna unidad en el rectángulo")
		_refresh_settlement_presentation()
	else:
		_select_units(selected)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _drag_selecting and _mouse_pressed:
		var start_world: Vector2 = _screen_to_world(
				_drag_start_screen)
		var current_world: Vector2 = _screen_to_world(event.position)
		_board_view.drag_select_rect = Rect2(start_world,
				current_world - start_world).abs()
		_board_view.drag_select_active = true
		_board_view.refresh()
		return
	if _middle_dragging or (_mouse_pressed
			and event.position.distance_to(_mouse_press_pos)
			> DRAG_THRESHOLD):
		_mouse_dragging = true
		_camera.position -= event.relative / _camera.zoom.x
		_clamp_camera()


func _handle_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touches[event.index] = event.position
		if _touches.size() == 1:
			_touch_start_pos = event.position
			_touch_start_msec = Time.get_ticks_msec()
			_touch_dragging = false
			_touch_consumed = false
		elif _touches.size() == 2:
			_touch_consumed = true
			var points: Array = _touches.values()
			_pinch_distance = (points[0] as Vector2).distance_to(
					points[1] as Vector2)
	else:
		var was_single_tap: bool = _touches.size() == 1 \
				and not _touch_dragging and not _touch_consumed
		_touches.erase(event.index)
		if was_single_tap:
			var world_pos: Vector2 = _screen_to_world(event.position)
			_apply_primary(_board_view.cell_at_world(world_pos),
					world_pos, false)
		if _touches.is_empty():
			_touch_dragging = false
			_touch_consumed = false
			_pinch_distance = 0.0


func _handle_touch_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		return
	_touches[event.index] = event.position
	if _touches.size() == 1:
		if event.position.distance_to(_touch_start_pos) > DRAG_THRESHOLD:
			_touch_dragging = true
		if _touch_dragging:
			_camera.position -= event.relative / _camera.zoom.x
			_clamp_camera()
	elif _touches.size() == 2:
		var points: Array = _touches.values()
		var distance: float = (points[0] as Vector2).distance_to(
				points[1] as Vector2)
		if _pinch_distance > 0.0 and distance > 0.0:
			var midpoint: Vector2 = ((points[0] as Vector2)
					+ (points[1] as Vector2)) * 0.5
			_zoom_at(midpoint, distance / _pinch_distance)
		_pinch_distance = distance



# --- Fase 4: señales de combate, snapshots y órdenes ------------------------

func _unit_name(type_id: StringName) -> String:
	var entry: Dictionary = UnitCatalog.get_entry(type_id)
	return String(entry.get("name", String(type_id)))


func _enemy_name(type_id: StringName) -> String:
	if BossCatalog.has_boss(type_id):
		return String(BossCatalog.get_entry(type_id).get(
				"name", String(type_id)))
	return String(EnemyCatalog.get_entry(type_id).get(
			"name", String(type_id)))


func _on_sim_unit_recruited(unit_id: int, type_id: StringName,
		barracks_id: int) -> void:
	EventBus.unit_recruited.emit(StringName(str(unit_id)))
	_event_status = "%s listo en el cuartel" % _unit_name(type_id)
	AudioManager.play_sfx(&"order", -8.0)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_unit_died(unit_id: int, type_id: StringName,
		cell_idx: int) -> void:
	EventBus.unit_died.emit(StringName(str(unit_id)),
			_world.coords(cell_idx))
	_event_status = "¡%s ha caído!" % _unit_name(type_id)
	_stats["units_lost"] = int(_stats.get("units_lost", 0)) + 1
	AudioManager.play_sfx(&"unit_death", -4.0)
	_board_view.spawn_death_ghost(
			StringName("military_" + String(type_id)),
			(Vector2(_world.coords(cell_idx)) + Vector2(0.5, 0.85))
			* BoardView.CELL_SIZE, 38.0)
	_selected_unit_ids.erase(unit_id)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_enemy_died(enemy_id: int, type_id: StringName,
		cell_idx: int) -> void:
	EventBus.enemy_died.emit(StringName(str(enemy_id)),
			_world.coords(cell_idx))
	_stats["enemies_killed"] = int(_stats.get("enemies_killed", 0)) + 1
	AudioManager.play_sfx(&"enemy_death", -6.0, 0.09)
	_board_view.spawn_death_ghost(
			&"boss_vorath" if type_id == &"vorath"
			else StringName("enemy_" + String(type_id)),
			(Vector2(_world.coords(cell_idx)) + Vector2(0.5, 0.85))
			* BoardView.CELL_SIZE, 108.0 if type_id == &"vorath" else 40.0)
	if type_id == &"vorath":
		_event_status = "¡Vorath ha caído! Botín al almacén"
	if _selected_enemy_id == enemy_id:
		_selected_enemy_id = -1
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_enemy_escaped(enemy_id: int, type_id: StringName) -> void:
	if _selected_enemy_id == enemy_id:
		_selected_enemy_id = -1
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _on_sim_structure_under_attack(instance_id: int,
		cell_idx: int) -> void:
	EventBus.structure_under_attack.emit(
			_event_building_id(instance_id), _world.coords(cell_idx))
	# Sin spam: un aviso por lote de ticks basta.
	AudioManager.play_sfx(&"impact", -9.0, 0.08)
	_board_view.spawn_burst_at_cell(cell_idx,
			Color(0.95, 0.48, 0.20), 8)
	if _event_status == "":
		_event_status = "¡%s bajo ataque!" % GameHud.building_name(
				_event_building_id(instance_id))


func _on_sim_wave_warning(wave_index: int, ticks_left: int) -> void:
	EventBus.wave_warning.emit(wave_index, ticks_left)
	_event_status = "Se acerca la oleada %d (60 s): prepara el ejército" \
			% wave_index
	AudioManager.play_sfx(&"wave_warning", -2.0)
	AudioManager.duck_music(-8.0, 3.0)
	_screens.show_banner("SE ACERCA LA OLEADA %d" % wave_index,
			"60 segundos. Murallas, torres y ejército a sus puestos.",
			DarkTheme.BLOOD_BRIGHT, 3.4)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_wave_started(wave_index: int, enemy_count: int) -> void:
	_pending_autosave_events.append(&"wave_started")
	EventBus.wave_started.emit(wave_index)
	_event_status = "¡Oleada %d en marcha! (%d enemigos)" % [
		wave_index, enemy_count]
	AudioManager.play_sfx(&"boss" if wave_index == CombatSystem.BOSS_WAVE else &"wave_warning", -2.0)
	_screens.show_banner("OLEADA %d" % wave_index,
			"Vorath, el Troll de Guerra, la lidera."
			if wave_index == CombatSystem.BOSS_WAVE
			else "%d enemigos buscan tu centro." % enemy_count,
			DarkTheme.BLOOD_BRIGHT, 3.2)
	if wave_index == CombatSystem.BOSS_WAVE:
		_event_status += " · Vorath, el Troll de Guerra, la lidera"
		_shake(7.0, 0.45)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_wave_cleared(wave_index: int) -> void:
	_pending_autosave_events.append(&"wave_cleared")
	EventBus.wave_cleared.emit(wave_index)
	_event_status = "Oleada %d despejada: recompensa en oro" % wave_index
	AudioManager.play_sfx(&"relic", -8.0)
	_screens.show_banner("OLEADA %d DESPEJADA" % wave_index,
			"El reino respira. Recoge el draft y repara.",
			DarkTheme.GOLD_BRIGHT, 2.8)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_wave_delayed(wave_index: int) -> void:
	_event_status = "La oleada %d no encuentra zona descubierta " \
			% wave_index + "donde aparecer: explora más"
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_camp_spawned(camp_id: int, cell_idx: int,
		guard_count: int) -> void:
	EventBus.camp_spawned.emit(camp_id, _world.coords(cell_idx))
	_event_status = "Campamento enemigo avistado (%d guardias)" \
			% guard_count
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_camp_cleared(camp_id: int) -> void:
	EventBus.camp_cleared.emit(camp_id)
	_event_status = "Campamento despejado: 30 oro y 15 alimentos"
	AudioManager.play_sfx(&"chest", -6.0)
	_screens.show_banner("CAMPAMENTO DESPEJADO",
			"30 oro y 15 alimentos para el reino.",
			DarkTheme.GOLD_BRIGHT, 2.6)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_boss_phase_changed(boss_id: StringName,
		phase: int) -> void:
	_pending_autosave_events.append(&"boss_phase_changed")
	EventBus.boss_phase_changed.emit(boss_id, phase)
	var boss_name: String = _enemy_name(boss_id)
	if phase == 2:
		_event_status = "¡%s llama refuerzos!" % boss_name
	elif phase == 3:
		_event_status = "¡%s entra en furia: cuidado con el área!" \
				% boss_name
	AudioManager.play_sfx(&"boss", -3.0)
	_screens.show_banner("%s · FASE %d" % [
			boss_name.to_upper(), phase],
			"Refuerzos en camino." if phase == 2
			else "Furia: sal del círculo rojo.",
			DarkTheme.BLOOD_BRIGHT, 2.8)
	_shake(5.0, 0.32)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_boss_defeated(boss_id: StringName) -> void:
	_pending_autosave_events.append(&"boss_defeated")
	EventBus.boss_defeated.emit(boss_id)
	AudioManager.play_sfx(&"relic", -3.0)
	_screens.show_banner("%s HA CAÍDO" % _enemy_name(boss_id).to_upper(),
			"Botín, reliquia y draft para el reino.",
			DarkTheme.GOLD_BRIGHT, 3.6)
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _on_sim_boss_slam_telegraphed(cell_idx: int) -> void:
	_event_status = "¡Vorath prepara su golpe: sal del círculo rojo!"
	AudioManager.play_sfx(&"boss", -7.0, 0.05)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_ambush(cell_idx: int, unit_id: int) -> void:
	EventBus.ambush.emit(_world.coords(cell_idx))
	_add_order_marker(cell_idx, &"attack")
	AudioManager.play_sfx(&"ambush", -2.0)
	AudioManager.duck_music(-8.0, 2.2)
	_board_view.spawn_burst_at_cell(cell_idx,
			Color(0.92, 0.30, 0.18), 28)
	_shake(6.0, 0.38)
	_screens.show_banner("¡EMBOSCADA!",
			"El peligro era una guarida. A defender la casilla.",
			DarkTheme.BLOOD_BRIGHT, 2.8)
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _add_order_marker(cell_idx: int, kind: StringName) -> void:
	_order_markers.append({"cell": cell_idx, "kind": kind})
	_marker_timer = 0.0
	_board_view.order_markers = _order_markers


func _capture_combat_positions(reset_previous: bool) -> void:
	if _sim == null:
		return
	for unit: MilitaryUnit in _sim.units:
		var pos: Vector2 = Vector2(float(unit.pos_milli_x) / 1000.0,
				float(unit.pos_milli_y) / 1000.0)
		if reset_previous or not _unit_prev_pos.has(unit.unit_id):
			_unit_prev_pos[unit.unit_id] = pos
		var previous: Vector2 = _unit_curr_pos.get(unit.unit_id, pos)
		_unit_moving[unit.unit_id] = pos != previous
		if pos != previous:
			_unit_dir[unit.unit_id] = (pos - previous).normalized()
		_unit_curr_pos[unit.unit_id] = pos
	for enemy: EnemyUnit in _sim.enemies:
		var pos: Vector2 = Vector2(float(enemy.pos_milli_x) / 1000.0,
				float(enemy.pos_milli_y) / 1000.0)
		if reset_previous or not _enemy_prev_pos.has(enemy.enemy_id):
			_enemy_prev_pos[enemy.enemy_id] = pos
		var previous: Vector2 = _enemy_curr_pos.get(
				enemy.enemy_id, pos)
		_enemy_moving[enemy.enemy_id] = pos != previous
		if pos != previous:
			_enemy_dir[enemy.enemy_id] = (pos - previous).normalized()
		_enemy_curr_pos[enemy.enemy_id] = pos


func _any_combat_moving() -> bool:
	if _sim == null:
		return false
	for unit: MilitaryUnit in _sim.exterior_units():
		if bool(_unit_moving.get(unit.unit_id, false)):
			return true
	for enemy: EnemyUnit in _sim.alive_enemies():
		if bool(_enemy_moving.get(enemy.enemy_id, false)):
			return true
	for projectile: Projectile in _sim.projectiles:
		if projectile.alive:
			return true
	return false


func _push_combat_snapshots(interpolate: bool) -> void:
	var units: Array[Dictionary] = []
	var enemies: Array[Dictionary] = []
	var projectiles: Array[Dictionary] = []
	var impacts: Array[Dictionary] = []
	var camps: Array[Dictionary] = []
	if _sim != null:
		var alpha: float = clampf(
				_sim_accumulator / SIM_STEP_SECONDS, 0.0, 1.0)
		for unit: MilitaryUnit in _sim.exterior_units():
			var curr: Vector2 = _unit_curr_pos.get(unit.unit_id,
					Vector2(float(unit.pos_milli_x) / 1000.0,
							float(unit.pos_milli_y) / 1000.0))
			var pos: Vector2 = curr
			if interpolate and _unit_prev_pos.has(unit.unit_id):
				pos = (_unit_prev_pos[unit.unit_id] as Vector2) \
						.lerp(curr, alpha)
			units.append({
				"id": unit.unit_id, "type_id": unit.type_id,
				"pos": pos,
				"dir": _unit_dir.get(unit.unit_id, Vector2.ZERO),
				"moving": bool(_unit_moving.get(unit.unit_id, false)),
				"hp": unit.hp, "hp_max": unit.hp_max,
				"order": String(unit.order),
				"state": String(unit.state),
				"level": unit.level, "xp": unit.xp,
			})
		for enemy: EnemyUnit in _sim.alive_enemies():
			# Sin filtraciones: enemigo solo si su casilla está
			# descubierta (oleadas/campamentos nacen en descubierta).
			if not _registry.is_discovered(enemy.cell_idx):
				continue
			var curr: Vector2 = _enemy_curr_pos.get(enemy.enemy_id,
					Vector2(float(enemy.pos_milli_x) / 1000.0,
							float(enemy.pos_milli_y) / 1000.0))
			var pos: Vector2 = curr
			if interpolate and _enemy_prev_pos.has(enemy.enemy_id):
				pos = (_enemy_prev_pos[enemy.enemy_id] as Vector2) \
						.lerp(curr, alpha)
			enemies.append({
				"id": enemy.enemy_id, "type_id": enemy.type_id,
				"pos": pos,
				"dir": _enemy_dir.get(enemy.enemy_id, Vector2.ZERO),
				"moving": bool(_enemy_moving.get(
						enemy.enemy_id, false)),
				"hp": enemy.hp, "hp_max": enemy.hp_max,
				"ai_state": String(enemy.ai_state),
				"boss_phase": enemy.boss_phase,
				"flying": enemy.dragon_flying,
			})
		for projectile: Projectile in _sim.projectiles:
			if not projectile.alive:
				continue
			var dir: Vector2 = Vector2(
					float(projectile.target_x - projectile.pos_milli_x),
					float(projectile.target_y
							- projectile.pos_milli_y))
			projectiles.append({
				"pos": Vector2(
						float(projectile.pos_milli_x) / 1000.0,
						float(projectile.pos_milli_y) / 1000.0),
				"dir": dir.normalized() if dir != Vector2.ZERO
						else Vector2.RIGHT,
				"source_type": projectile.source_type,
				"faction": projectile.faction,
			})
		for impact in _sim.impacts:
			var item: Array = impact
			var age_ticks: int = _sim.tick_count - int(item[0])
			if age_ticks < 0 or age_ticks > 6:
				continue
			impacts.append({
				"pos": Vector2(float(item[1]) / 1000.0,
						float(item[2]) / 1000.0),
				"kind": StringName(item[3]),
				"age": float(age_ticks) / 6.0,
			})
		for camp: EnemyCamp in _sim.camps:
			if camp.cleared:
				continue
			if not _registry.is_discovered(camp.cell_idx):
				continue
			camps.append({"id": camp.camp_id, "cell": camp.cell_idx})
	# Sonido de ataques por impactos nuevos de la sim (cooldown
	# en AudioManager evita ametralladora en batallas grandes).
	if _sim != null and _screen_state == &"playing":
		var signature: String = "%d:%d" % [_sim.tick_count,
				_sim.impacts.size()]
		if signature != _last_impact_signature:
			_last_impact_signature = signature
			for impact in _sim.impacts:
				var item: Array = impact
				if int(item[0]) != _sim.tick_count:
					continue
				var kind: StringName = StringName(item[3])
				match kind:
					&"mago":
						AudioManager.play_sfx(&"attack_magic", -9.0, 0.08)
					&"arquero", &"esqueleto", &"defensive_tower":
						AudioManager.play_sfx(&"attack_bow", -11.0, 0.08)
					&"boss_slam", &"dragon_breath", &"dragon_land":
						AudioManager.play_sfx(&"impact", -2.0, 0.04)
						_shake(7.0, 0.4)
					_:
						AudioManager.play_sfx(&"attack_melee", -12.0, 0.09)
				break
	_board_view.set_units(units)
	_board_view.set_enemies(enemies)
	_board_view.set_projectiles(projectiles)
	_board_view.set_impacts(impacts)
	_board_view.set_enemy_camps(camps)
	_board_view.selected_unit_ids = _selected_unit_ids
	_board_view.selected_enemy_id = _selected_enemy_id
	_board_view.selected_dungeon_id = _selected_dungeon_id
	_board_view.selected_dungeon_enemy_id = \
			_selected_dungeon_enemy_id
	_board_view.order_markers = _order_markers
	var boss: EnemyUnit = _sim.boss() if _sim != null else null
	if boss != null and boss.slam_cell >= 0:
		_board_view.boss_slam_cell = boss.slam_cell
		_board_view.boss_slam_ticks = boss.slam_telegraph_ticks
	else:
		_board_view.boss_slam_cell = -1
		_board_view.boss_slam_ticks = 0
	if boss != null and boss.breath_cell >= 0:
		_board_view.dragon_breath_cell = boss.breath_cell
		_board_view.dragon_breath_ticks = boss.breath_telegraph_ticks
	else:
		_board_view.dragon_breath_cell = -1
		_board_view.dragon_breath_ticks = 0
	_board_view.tutorial_cell = _tutorial_target_cell()
	# Minimapa militar (él mismo filtra por descubrimiento).
	var minimap_units: Array[Dictionary] = []
	var minimap_enemies: Array[Dictionary] = []
	if _sim != null:
		for unit: MilitaryUnit in _sim.exterior_units():
			minimap_units.append({"cell": unit.cell_idx})
		for enemy: EnemyUnit in _sim.alive_enemies():
			minimap_enemies.append({
				"cell": enemy.cell_idx, "type_id": enemy.type_id})
	_minimap.set_units(minimap_units)
	_minimap.set_enemies(minimap_enemies)
	_minimap.set_enemy_camps(camps)


## Nombre de jefe para HUD; el dragón muestra si vuela (cuerpo a
## cuerpo inútil) o está en tierra (ventana de lanceros).
func _boss_display_name(boss: EnemyUnit) -> String:
	if boss == null:
		return ""
	var name: String = _enemy_name(boss.type_id)
	if boss.type_id == &"dragon_ceniza":
		name += " · en vuelo" if boss.dragon_flying \
				else " · en tierra"
	return name


func _update_military_hud() -> void:
	if _sim == null:
		return
	var wave_text: String = ""
	if _sim.active_wave_index > 0:
		var remaining: int = 0
		for enemy_id: int in _sim.wave_enemy_ids:
			var enemy: EnemyUnit = _sim.get_enemy(enemy_id)
			if enemy != null and enemy.alive:
				remaining += 1
		wave_text = "⚔ Oleada %d en curso: %d enemigos en pie" % [
			_sim.active_wave_index, remaining]
	elif _sim.wave_warning_announced:
		var seconds: int = maxi(0, (_sim.next_wave_tick
				- _sim.tick_count) / SettlementSim.TICKS_PER_SECOND)
		wave_text = "⚠ Oleada %d en %d s" % [
			_sim.next_wave_index, seconds]
	var boss: EnemyUnit = _sim.boss()
	_hud.update_military(_sim.military_population(),
			_sim.military_upkeep(), _sim.recruit_queue_count(),
			_sim.military_starving, wave_text,
			_boss_display_name(boss),
			boss.hp if boss != null else 0,
			boss.hp_max if boss != null else 0,
			boss.boss_phase if boss != null else 0)
	_update_campaign_hud()


func _unit_selection_info() -> Dictionary:
	var lines: Array[String] = []
	var title: String = "Ejército (%d)" % _selected_unit_ids.size()
	for unit_id: int in _selected_unit_ids:
		var unit: MilitaryUnit = _sim.get_unit(unit_id)
		if unit == null or not unit.alive:
			continue
		var entry: Dictionary = unit.definition()
		if _selected_unit_ids.size() == 1:
			title = String(entry["name"])
			lines.append(String(entry["role"]))
			lines.append("Daño %d · armadura %d · alcance %.1f" % [
				int(entry["damage"]), int(entry["armor"]),
				float(entry["range_milli"]) / 1000.0])
		var order_text: String = _order_name(unit.order)
		if _sim.active_expedition != null and \
				_sim.active_expedition.unit_states.has(unit.unit_id):
			var state: DungeonUnitState = \
					_sim.active_expedition.unit_states[unit.unit_id]
			order_text = _order_name(state.order)
		lines.append("%s #%d · vida %d/%d · Nv%d (%d XP) · %s" % [
				_unit_name(unit.type_id), unit.unit_id, unit.hp,
				unit.hp_max, unit.level, unit.xp, order_text])
	var interior: bool = _board_view.dungeon_mode
	if _pending_order != "":
		lines.append("Elige destino en el tablero (Esc cancela)")
	elif interior:
		lines.append("Clic suelo: mover · clic enemigo: atacar · "
				+ "H mantener · R retirarse · T salir")
	else:
		lines.append("Clic derecho: mover/atacar · F/P/H/X órdenes")
		if _selected_dungeon_id >= 0:
			lines.append("Entrada inspeccionada: usa Entrar en "
					+ "el panel si estás a radio 2")
	return {"title": title, "lines": "\n".join(lines),
			"interior": interior}


func _order_name(order: StringName) -> String:
	match order:
		&"idle":
			return "en guardia"
		&"move":
			return "moviéndose"
		&"attack_move":
			return "avanzando al combate"
		&"attack":
			return "atacando"
		&"hold":
			return "manteniendo posición"
		&"patrol":
			return "patrullando"
		&"retreat":
			return "retirándose a la entrada"
	return String(order)


func _enemy_selection_info(enemy: EnemyUnit) -> Dictionary:
	var entry: Dictionary = enemy.definition()
	var lines: Array[String] = []
	lines.append(String(entry["role"]))
	lines.append("Vida: %d/%d · daño %d · armadura %d" % [
		enemy.hp, enemy.hp_max, int(entry["damage"]),
		int(entry["armor"])])
	lines.append("Botín: %s" % GameHud.cost_text(
			entry.get("loot", {})))
	lines.append("Estado: %s" % _ai_state_name(enemy.ai_state))
	if enemy.is_boss():
		lines.append("Fase %d de 3" % enemy.boss_phase)
	if _selected_unit_ids.is_empty():
		lines.append("Selecciona unidades y haz clic en él "
				+ "para atacarlo")
	return {
		"enemy_id": enemy.enemy_id,
		"title": _enemy_name(enemy.type_id),
		"lines": "\n".join(lines),
		"can_attack": not _selected_unit_ids.is_empty(),
	}


func _ai_state_name(ai_state: StringName) -> String:
	match ai_state:
		&"patrol":
			return "patrullando"
		&"chase":
			return "persiguiendo"
		&"attack":
			return "atacando"
		&"flee":
			return "huyendo"
		&"siege":
			return "asediando"
		&"return":
			return "volviendo a su campamento"
	return String(ai_state)


func _recruit_info(building: BuildingInstance) -> Dictionary:
	var recruit: Array = []
	var queue: Array = _sim.recruit_queues.get(
			building.instance_id, [])
	for type_id: StringName in UnitCatalog.ORDER:
		var entry: Dictionary = UnitCatalog.get_entry(type_id)
		var reason: String = ""
		if _sim.unit_locked_by_campaign(type_id):
			reason = "se desbloquea en otra región"
		elif queue.size() >= CombatSystem.RECRUIT_QUEUE_MAX:
			reason = "cola llena"
		elif _sim.population() + int(entry["pop_cost"]) > _sim.pop_cap:
			reason = "población al máximo"
		elif not _sim.bank.can_afford(UnitCatalog.cost_of(type_id)):
			reason = "sin recursos"
		var label: String = "%s\n%s" % [String(entry["name"]),
				GameHud.cost_text(UnitCatalog.cost_of(type_id))]
		if reason != "":
			label += "\n(%s)" % reason
		recruit.append({
			"type_id": type_id,
			"label": label,
			"tooltip": "%s — %s\nVida %d · daño %d · armadura %d · "
					% [String(entry["name"]), String(entry["role"]),
					int(entry["hp"]), int(entry["damage"]),
					int(entry["armor"])]
					+ "entrena en %d s · población %d · "
					% [int(entry["train_ticks"])
							/ SettlementSim.TICKS_PER_SECOND,
							int(entry["pop_cost"])]
					+ "manutención %d alimentos/min" % [
							int(entry["upkeep_food"])]
					+ ("\nNo disponible: %s." % reason
							if reason != "" else ""),
			"disabled": reason != "",
		})
	var queue_text: String = "Cola: vacía"
	if not queue.is_empty():
		var names: Array[String] = []
		for item in queue:
			var queued: Array = item
			names.append("%s (%d s)" % [
				_unit_name(StringName(queued[0])),
				int(queued[1]) / SettlementSim.TICKS_PER_SECOND])
		queue_text = "Cola: " + " → ".join(names)
	return {
		"recruit": recruit,
		"queue_text": queue_text,
		"can_cancel_recruit": not queue.is_empty(),
	}


func _on_recruit_requested(barracks_id: int,
		type_id: StringName) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.order_recruit(barracks_id, type_id),
			"Reclutando %s" % _unit_name(type_id).to_lower())


func _on_cancel_recruit_requested(barracks_id: int) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.cancel_recruit(barracks_id),
			"Reclutamiento cancelado (reembolso completo)")


func _on_unit_order_requested(order: StringName) -> void:
	if _card_target_id != &"":
		_cancel_card_target()
	if _selected_unit_ids.is_empty():
		_update_hud("Selecciona unidades primero")
		return
	if order in [&"dungeon_retreat", &"dungeon_exit"] \
			or (order == &"hold" and _board_view.dungeon_mode):
		if _orders_blocked():
			return
		var dungeon_result: Array
		var dungeon_text: String = ""
		match order:
			&"hold":
				dungeon_result = _sim.order_dungeon_hold(
						_selected_unit_ids)
				dungeon_text = "Manteniendo posición en la mazmorra"
			&"dungeon_retreat":
				dungeon_result = _sim.order_dungeon_retreat(
						_selected_unit_ids)
				dungeon_text = "Retirándose a la entrada: saldrán " \
						+ "al llegar, con el botín"
			_:
				dungeon_result = _sim.order_dungeon_exit(
						_selected_unit_ids)
				dungeon_text = "Expedición fuera de la mazmorra"
		if _order_feedback(dungeon_result, dungeon_text):
			_sync_dungeon_view()
			_refresh_settlement_presentation()
		return
	if _board_view.dungeon_mode:
		_update_hud("Dentro: clic suelo mover, clic enemigo "
				+ "atacar, H mantener, R retirarse, T salir")
		return
	if order == &"hold" or order == &"stop":
		if _orders_blocked():
			return
		var result: Array = _sim.order_units_hold(
				_selected_unit_ids) if order == &"hold" \
				else _sim.order_units_stop(_selected_unit_ids)
		_order_feedback(result, "Manteniendo posición"
				if order == &"hold" else "Unidades detenidas")
		return
	_pending_order = order
	_update_hud("Elige destino: %s (Esc cancela)" % {
		&"move": "mover", &"attack_move": "atacar-mover",
		&"patrol": "patrullar"}.get(order, String(order)))
	_refresh_settlement_presentation()


func _on_attack_enemy_requested(enemy_id: int) -> void:
	if _board_view.dungeon_mode:
		_update_hud("Ese enemigo está fuera; dentro ataca con "
				+ "clic en el enemigo interior")
		return
	if _orders_blocked():
		return
	if _selected_unit_ids.is_empty():
		_update_hud("Selecciona unidades primero")
		return
	var enemy: EnemyUnit = _sim.get_enemy(enemy_id)
	_order_feedback(_sim.order_units_attack(
			_selected_unit_ids, enemy_id),
			"Atacando a %s" % _enemy_name(
					enemy.type_id).to_lower()
					if enemy != null else "Atacando")


func _issue_cell_order(order: StringName, idx: int) -> void:
	if _orders_blocked():
		return
	var result: Array
	var ok_text: String = ""
	match order:
		&"move":
			result = _sim.order_units_move(_selected_unit_ids, idx)
			ok_text = "Ejército en marcha"
		&"attack_move":
			result = _sim.order_units_attack_move(
					_selected_unit_ids, idx)
			ok_text = "Avanzando al combate"
		&"patrol":
			result = _sim.order_units_patrol(_selected_unit_ids, idx)
			ok_text = "Patrulla ordenada"
		_:
			return
	if _order_feedback(result, ok_text):
		_add_order_marker(idx, order)
		_board_view.refresh()


func _unit_near(world_pos: Vector2) -> MilitaryUnit:
	if _sim == null:
		return null
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	var best: MilitaryUnit = null
	var best_distance: float = 0.62
	for unit: MilitaryUnit in _sim.exterior_units():
		var pos: Vector2 = Vector2(float(unit.pos_milli_x) / 1000.0,
				float(unit.pos_milli_y) / 1000.0)
		var distance: float = pos.distance_to(click_cells)
		if distance < best_distance:
			best_distance = distance
			best = unit
	return best


func _enemy_near(world_pos: Vector2) -> EnemyUnit:
	if _sim == null:
		return null
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	var best: EnemyUnit = null
	var best_distance: float = 0.68
	for enemy: EnemyUnit in _sim.alive_enemies():
		if not _registry.is_discovered(enemy.cell_idx):
			continue
		var pos: Vector2 = Vector2(float(enemy.pos_milli_x) / 1000.0,
				float(enemy.pos_milli_y) / 1000.0)
		var distance: float = pos.distance_to(click_cells)
		if distance < best_distance:
			best_distance = distance
			best = enemy
	return best


func _select_units(unit_ids: Array[int]) -> void:
	_selected_unit_ids = unit_ids.duplicate()
	_selected_building_id = -1
	_selected_worker_id = -1
	_selected_creature_id = -1
	_selected_enemy_id = -1
	_selected_dungeon_enemy_id = -1
	if _board_view.dungeon_mode:
		_selected_dungeon_id = -1
	_refresh_settlement_presentation()
	if unit_ids.size() == 1:
		var unit: MilitaryUnit = _sim.get_unit(unit_ids[0])
		_update_hud("%s seleccionado" % _unit_name(
				unit.type_id) if unit != null else "Unidad")
	elif unit_ids.size() > 1:
		_update_hud("%d unidades seleccionadas" % unit_ids.size())


func _on_restart_requested() -> void:
	if _sim != null and _sim.is_campaign():
		# En campaña reiniciar = reintentar la región, no salir a
		# una partida libre silenciosa.
		_on_campaign_retry_requested()
		return
	var new_seed: int = int(Time.get_ticks_msec() & 0x7FFFFFFF) ^ randi()
	_new_game(new_seed, false)
	_enter_playing()


func _on_difficulty_selected(index: int) -> void:
	if _sim != null and _sim.is_campaign():
		_update_hud("La dificultad de la región la fija la campaña; "
				+ "el selector aplica a la partida libre")
		return
	GameState.difficulty_index = index
	GameState.save_settings()
	_new_game(GameState.seed_value, true)
	_enter_playing()


# --- Fase 5: mazmorras, cartas, reliquias y progresión ------------------
# Presentación solamente: las reglas y motivos son de SettlementSim.
# Snapshots filtrados por descubrimiento/visibilidad antes de llegar
# a BoardView/Minimap/HUD.

func _dungeon_entrance_snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _sim == null:
		return result
	for info: Dictionary in _sim.dungeons_info():
		if not bool(info.get("discovered", false)):
			continue
		result.append({
			"dungeon_id": int(info["dungeon_id"]),
			"cell": int(info["cell"]),
			"dungeon_type": info["dungeon_type"],
			"name": String(info["name"]),
			"danger_level": int(info["danger_level"]),
			"cleared": bool(info["cleared"]),
		})
	return result


func _dungeon_entrance_at(cell_idx: int) -> Dictionary:
	for entry: Dictionary in _dungeon_entrance_snapshots():
		if int(entry["cell"]) == cell_idx:
			return entry
	return {}


## Unidades seleccionadas que pueden entrar ahora (vivas, fuera,
## a radio Chebyshev <=2 de la entrada), máximo 6.
func _valid_enter_units(dungeon_id: int) -> Array[int]:
	var result: Array[int] = []
	if _sim == null or _sim.active_expedition != null:
		return result
	var dungeon: DungeonInstance = _sim.get_dungeon(dungeon_id)
	if dungeon == null:
		return result
	for unit_id: int in _selected_unit_ids:
		var unit: MilitaryUnit = _sim.get_unit(unit_id)
		if unit == null or not unit.alive or unit.in_dungeon:
			continue
		if CombatSystem.chebyshev_cells(unit.cell_idx, dungeon.cell,
				_world.width) \
				> DungeonCatalog.EXPEDITION_ENTER_RADIUS:
			continue
		result.append(unit_id)
		if result.size() >= DungeonCatalog.EXPEDITION_MAX_UNITS:
			break
	return result


func _enter_block_message(dungeon_id: int) -> String:
	if _sim.active_expedition != null:
		return "Ya hay una expedición dentro de una mazmorra; " \
				+ "sal o retírate antes de entrar en otra."
	if _selected_unit_ids.is_empty():
		return "Selecciona unidades militares y acércalas a la " \
				+ "entrada (radio 2) para poder entrar."
	if _valid_enter_units(dungeon_id).is_empty():
		return "Tus unidades seleccionadas están lejos: acércalas " \
				+ "a radio 2 de la entrada para poder entrar."
	return ""


func _dungeon_selection_info() -> Dictionary:
	var info: Dictionary = _sim.dungeon_info(_selected_dungeon_id)
	var entry: Dictionary = DungeonCatalog.get_entry(
			info.get("dungeon_type", &""))
	var lines: Array[String] = []
	lines.append(String(entry.get("description", "")))
	lines.append("Peligro/nivel: %d de 5" \
			% int(info.get("danger_level", 1)))
	lines.append("Estado: %s" % ("limpiada (reentrada sin "
			+ "recompensa repetida)" if bool(info.get("cleared",
					false)) else "sin limpiar"))
	lines.append("Expedición: hasta %d unidades a radio %d; el "
			% [DungeonCatalog.EXPEDITION_MAX_UNITS,
					DungeonCatalog.EXPEDITION_ENTER_RADIUS]
			+ "exterior sigue en marcha mientras estás dentro.")
	var valid: Array[int] = _valid_enter_units(_selected_dungeon_id)
	var block: String = _enter_block_message(_selected_dungeon_id)
	if block != "":
		lines.append(block)
	else:
		lines.append("Listas para entrar: %d unidad(es) "
				% valid.size() + "seleccionada(s) a radio 2.")
	return {
		"dungeon_id": _selected_dungeon_id,
		"title": "%s · peligro %d" % [String(info.get("name",
				"Mazmorra")), int(info.get("danger_level", 1))],
		"lines": "\n".join(lines),
		"can_enter": block == "",
		"enter_label": "Entrar con %d unidad(es)" % valid.size(),
	}


func _on_enter_dungeon_requested(dungeon_id: int) -> void:
	if _orders_blocked():
		return
	var valid: Array[int] = _valid_enter_units(dungeon_id)
	if valid.is_empty():
		_update_hud(_enter_block_message(dungeon_id))
		_refresh_settlement_presentation()
		return
	var info: Dictionary = _sim.dungeon_info(dungeon_id)
	var result: Array = _sim.order_enter_dungeon(dungeon_id, valid)
	if _order_feedback(result, "Expedición dentro de %s: clic suelo "
			% String(info.get("name", "la mazmorra"))
			+ "mover, clic enemigo atacar, H/R/T órdenes"):
		_selected_unit_ids = valid.duplicate()
		_selected_dungeon_id = -1
		_selected_dungeon_enemy_id = -1
		_sync_dungeon_view()
		_refresh_settlement_presentation()
		_fit_camera()
		_dungeon_camera_pos = _camera.position
		_dungeon_camera_zoom = _camera.zoom.x
		_last_tile_info = ""


## Sincroniza vista/cámara con la expedición activa. Entrar guarda
## la cámara exterior; salir/wipe la restaura tal cual estaba.
func _sync_dungeon_view() -> void:
	if _sim == null:
		return
	if _sim.active_expedition != null and not _dungeon_view:
		_exterior_camera_pos = _camera.position
		_exterior_camera_zoom = _camera.zoom.x
		_dungeon_view = true
		_build_mode_id = &""
		_pending_order = &""
		_selected_building_id = -1
		_selected_worker_id = -1
		_selected_creature_id = -1
		_selected_enemy_id = -1
		_selected_dungeon_id = -1
		_last_tile_info = ""
		_last_tile_info_cell = Vector2i(-2, -2)
	elif _sim.active_expedition == null and _dungeon_view:
		_dungeon_view = false
		_card_target_id = &""
		_board_view.card_target_cell = -1
		_selected_dungeon_enemy_id = -1
		_dungeon_order_markers = []
		_guardian_hud = {}
		_camera.position = _exterior_camera_pos
		_camera.zoom = Vector2.ONE * clampf(
				_exterior_camera_zoom, ZOOM_MIN, ZOOM_MAX)
		_last_tile_info = ""
		_last_tile_info_cell = Vector2i(-2, -2)
		_clamp_camera()


func _capture_dungeon_positions(reset_previous: bool) -> void:
	if _sim == null or _sim.active_expedition == null:
		return
	var info: Dictionary = _sim.active_dungeon_info()
	for entry: Dictionary in info.get("units", []):
		var unit_id: int = int(entry["unit_id"])
		var pos: Vector2 = Vector2(
				float(entry["pos_milli_x"]) / 1000.0,
				float(entry["pos_milli_y"]) / 1000.0)
		if reset_previous or not _dungeon_unit_prev_pos.has(unit_id):
			_dungeon_unit_prev_pos[unit_id] = pos
		var previous: Vector2 = _dungeon_unit_curr_pos.get(unit_id, pos)
		_dungeon_unit_moving[unit_id] = pos != previous
		if pos != previous:
			_dungeon_unit_dir[unit_id] = (pos - previous).normalized()
		_dungeon_unit_curr_pos[unit_id] = pos
	for entry: Dictionary in info.get("enemies", []):
		var enemy_id: int = int(entry["enemy_id"])
		var pos: Vector2 = Vector2(
				float(entry["pos_milli_x"]) / 1000.0,
				float(entry["pos_milli_y"]) / 1000.0)
		if reset_previous or not _dungeon_enemy_prev_pos.has(enemy_id):
			_dungeon_enemy_prev_pos[enemy_id] = pos
		var previous: Vector2 = _dungeon_enemy_curr_pos.get(
				enemy_id, pos)
		_dungeon_enemy_moving[enemy_id] = pos != previous
		if pos != previous:
			_dungeon_enemy_dir[enemy_id] = \
					(pos - previous).normalized()
		_dungeon_enemy_curr_pos[enemy_id] = pos


func _any_dungeon_moving() -> bool:
	if _sim == null or _sim.active_expedition == null:
		return false
	for unit_id: int in _sim.active_expedition.unit_ids:
		if bool(_dungeon_unit_moving.get(unit_id, false)):
			return true
	for enemy_id: Variant in _dungeon_enemy_moving.keys():
		if bool(_dungeon_enemy_moving[enemy_id]):
			return true
	return not _sim.active_expedition.projectiles.is_empty()


## Snapshot interior filtrado para BoardView + entradas para
## tablero/minimapa. El guardián (barra/fase/telegrafía) solo se
## expone si su casilla es visible; las trampas reveladas solo en
## zona explorada; cofres/enemigos ya vienen solo visibles de la sim.
func _push_dungeon_snapshots(interpolate: bool) -> void:
	var entrances: Array[Dictionary] = _dungeon_entrance_snapshots()
	_board_view.set_dungeon_entrances(entrances)
	_minimap.set_dungeon_entrances(entrances)
	_board_view.selected_dungeon_id = _selected_dungeon_id
	_board_view.selected_dungeon_enemy_id = \
			_selected_dungeon_enemy_id
	_guardian_hud = {}
	if _sim == null or _sim.active_expedition == null \
			or _card_target_id != &"":
		_board_view.set_dungeon_snapshot({})
		return
	var info: Dictionary = _sim.active_dungeon_info()
	if info.is_empty():
		_board_view.set_dungeon_snapshot({})
		return
	var width: int = int(info["width"])
	var explored: PackedByteArray = info["explored"]
	var visible: PackedByteArray = info["visible"]
	var alpha: float = clampf(
			_sim_accumulator / SIM_STEP_SECONDS, 0.0, 1.0)
	var units: Array[Dictionary] = []
	for entry: Dictionary in info.get("units", []):
		var unit_id: int = int(entry["unit_id"])
		var unit: MilitaryUnit = _sim.get_unit(unit_id)
		if unit == null or not unit.alive:
			continue
		var curr: Vector2 = _dungeon_unit_curr_pos.get(unit_id,
				Vector2(float(entry["pos_milli_x"]) / 1000.0,
						float(entry["pos_milli_y"]) / 1000.0))
		var pos: Vector2 = curr
		if interpolate and _dungeon_unit_prev_pos.has(unit_id):
			pos = (_dungeon_unit_prev_pos[unit_id] as Vector2) \
					.lerp(curr, alpha)
		units.append({
			"id": unit_id, "type_id": unit.type_id, "pos": pos,
			"dir": _dungeon_unit_dir.get(unit_id, Vector2.ZERO),
			"moving": bool(_dungeon_unit_moving.get(unit_id, false)),
			"hp": unit.hp, "hp_max": unit.hp_max,
			"order": String(entry.get("order", "idle")),
			"state": String(entry.get("state", "idle")),
			"level": unit.level, "xp": unit.xp,
			"cell": int(entry["cell"]),
		})
	var interior: DungeonInterior = \
			_sim.active_dungeon().ensure_interior()
	var enemies: Array[Dictionary] = []
	var guardian_visible: bool = false
	for entry: Dictionary in info.get("enemies", []):
		var enemy_id: int = int(entry["enemy_id"])
		var enemy: DungeonEnemy = interior.enemies.get(enemy_id, null)
		if enemy == null or not enemy.alive:
			continue
		var curr: Vector2 = _dungeon_enemy_curr_pos.get(enemy_id,
				Vector2(float(entry["pos_milli_x"]) / 1000.0,
						float(entry["pos_milli_y"]) / 1000.0))
		var pos: Vector2 = curr
		if interpolate and _dungeon_enemy_prev_pos.has(enemy_id):
			pos = (_dungeon_enemy_prev_pos[enemy_id] as Vector2) \
					.lerp(curr, alpha)
		var is_guardian: bool = bool(entry.get("is_guardian", false))
		if is_guardian:
			guardian_visible = true
			_guardian_hud = {
				"name": String(enemy.definition().get("name",
						"Guardián")),
				"hp": enemy.hp, "hp_max": enemy.hp_max,
				"phase": enemy.phase,
			}
		enemies.append({
			"id": enemy_id, "type_id": enemy.type_id, "pos": pos,
			"dir": _dungeon_enemy_dir.get(enemy_id, Vector2.ZERO),
			"moving": bool(_dungeon_enemy_moving.get(enemy_id,
					false)),
			"hp": enemy.hp, "hp_max": enemy.hp_max,
			"ai_state": String(enemy.ai_state),
			"is_guardian": is_guardian,
			"phase": enemy.phase,
			"cell": int(entry["cell"]),
			"name": String(enemy.definition().get("name",
					_enemy_name(enemy.type_id))),
		})
	if _selected_dungeon_enemy_id >= 0:
		var still_visible: bool = false
		for entry: Dictionary in enemies:
			if int(entry["id"]) == _selected_dungeon_enemy_id:
				still_visible = true
				break
		if not still_visible:
			_selected_dungeon_enemy_id = -1
			_board_view.selected_dungeon_enemy_id = -1
	var traps: Array[Dictionary] = []
	for entry: Dictionary in info.get("traps", []):
		var trap_cell: int = int(entry["cell"])
		if trap_cell >= 0 and trap_cell < explored.size() \
				and explored[trap_cell] == 1:
			traps.append(entry)
	var projectiles: Array[Dictionary] = []
	for projectile_id: Variant in \
			_sim.active_expedition.projectiles.keys():
		var projectile: Projectile = \
				_sim.active_expedition.projectiles[projectile_id]
		if not projectile.alive:
			continue
		var cell_idx: int = (projectile.pos_milli_y / 1000) * width \
				+ projectile.pos_milli_x / 1000
		if cell_idx < 0 or cell_idx >= explored.size() \
				or explored[cell_idx] != 1:
			continue
		var dir: Vector2 = Vector2(
				float(projectile.target_x - projectile.pos_milli_x),
				float(projectile.target_y - projectile.pos_milli_y))
		projectiles.append({
			"pos": Vector2(float(projectile.pos_milli_x) / 1000.0,
					float(projectile.pos_milli_y) / 1000.0),
			"dir": dir.normalized() if dir != Vector2.ZERO
					else Vector2.RIGHT,
			"source_type": projectile.source_type,
			"faction": projectile.faction,
		})
	var slam_cell: int = -1
	var slam_ticks: int = 0
	if guardian_visible:
		var guardian_info: Dictionary = info.get("guardian", {})
		var candidate: int = int(guardian_info.get("slam_cell", -1))
		if candidate >= 0 and candidate < visible.size() \
				and visible[candidate] == 1:
			slam_cell = candidate
			slam_ticks = int(guardian_info.get(
					"slam_telegraph_ticks", 0))
	_board_view.set_dungeon_snapshot({
		"dungeon_id": int(info["dungeon_id"]),
		"dungeon_type": info["dungeon_type"],
		"level": int(info["level"]),
		"cleared": bool(info["cleared"]),
		"width": width, "height": int(info["height"]),
		"floor": info["floor"], "visible": visible,
		"explored": explored,
		"trap_numbers": info["trap_numbers"],
		"chests": info["chests"], "traps": traps,
		"enemies": enemies, "units": units,
		"projectiles": projectiles,
		"entrance_cell": int(info["entrance_cell"]),
		"slam_cell": slam_cell, "slam_ticks": slam_ticks,
		"order_markers": _dungeon_order_markers,
	})


func _dungeon_enemy_near(world_pos: Vector2) -> Dictionary:
	var snap: Dictionary = _board_view.dungeon_snapshot
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	var best: Dictionary = {}
	var best_distance: float = 0.72
	for entry: Dictionary in snap.get("enemies", []):
		var limit: float = 1.15 if bool(entry.get("is_guardian",
				false)) else 0.72
		var distance: float = (entry.get("pos", Vector2.ZERO) \
				as Vector2).distance_to(click_cells)
		if distance < limit and (best.is_empty() \
				or distance < best_distance):
			best_distance = distance
			best = entry
	return best


func _dungeon_unit_near(world_pos: Vector2) -> int:
	var snap: Dictionary = _board_view.dungeon_snapshot
	var click_cells: Vector2 = world_pos / BoardView.CELL_SIZE
	var best_id: int = -1
	var best_distance: float = 0.62
	for entry: Dictionary in snap.get("units", []):
		var distance: float = (entry.get("pos", Vector2.ZERO) \
				as Vector2).distance_to(click_cells)
		if distance < best_distance:
			best_distance = distance
			best_id = int(entry["id"])
	return best_id


## Clic/toque dentro: enemigo (atacar o inspeccionar), unidad
## propia (seleccionar, Mayús grupo), suelo explorado (mover).
func _apply_primary_dungeon(cell: Vector2i, world_pos: Vector2,
		shift_pressed: bool) -> void:
	var snap: Dictionary = _board_view.dungeon_snapshot
	if snap.is_empty() or cell.x < 0 or cell.y < 0:
		return
	var enemy: Dictionary = _dungeon_enemy_near(world_pos)
	if not enemy.is_empty():
		if not _selected_unit_ids.is_empty():
			_on_attack_dungeon_enemy_requested(int(enemy["id"]))
		else:
			_selected_dungeon_enemy_id = int(enemy["id"])
			_refresh_settlement_presentation()
			_update_hud("%s avistado" % String(enemy.get("name",
					"Enemigo")))
		return
	var unit_id: int = _dungeon_unit_near(world_pos)
	if unit_id >= 0:
		if shift_pressed and not _selected_unit_ids.is_empty():
			var group: Array[int] = _selected_unit_ids.duplicate()
			if group.has(unit_id):
				group.erase(unit_id)
			else:
				group.append(unit_id)
			_select_units(group)
		else:
			_select_units([unit_id])
		return
	if _paused:
		_update_hud("Pausa: reanuda (Espacio) para dar órdenes")
		return
	if _game.status != MinesweeperGame.Status.PLAYING:
		_update_hud(_status_after_action())
		return
	if _selected_unit_ids.is_empty():
		_update_hud("Selecciona unidades de la expedición primero")
		return
	var width: int = int(snap["width"])
	var idx: int = cell.y * width + cell.x
	var explored: PackedByteArray = snap["explored"]
	var floor_cells: PackedByteArray = snap["floor"]
	if idx >= explored.size() or explored[idx] != 1:
		_update_hud("Zona sin explorar: avanza para descubrirla")
		return
	if floor_cells[idx] != 1:
		_update_hud("Eso es muro: elige una casilla de suelo")
		return
	_issue_dungeon_move(cell)


func _issue_dungeon_move(cell: Vector2i) -> void:
	if _orders_blocked():
		return
	var snap: Dictionary = _board_view.dungeon_snapshot
	if snap.is_empty():
		return
	var idx: int = cell.y * int(snap["width"]) + cell.x
	var result: Array = _sim.order_dungeon_move(
			_selected_unit_ids, idx)
	if _order_feedback(result, "Expedición en marcha"):
		_dungeon_order_markers = [{"cell": idx, "kind": &"move"}]
		_marker_timer = 0.0
		_refresh_settlement_presentation()


func _on_attack_dungeon_enemy_requested(enemy_id: int) -> void:
	if _orders_blocked():
		return
	if _selected_unit_ids.is_empty():
		_update_hud("Selecciona unidades de la expedición primero")
		return
	var result: Array = _sim.order_dungeon_attack(
			_selected_unit_ids, enemy_id)
	if _order_feedback(result, "Atacando al enemigo de la mazmorra"):
		for entry: Dictionary in \
				_board_view.dungeon_snapshot.get("enemies", []):
			if int(entry["id"]) == enemy_id:
				_dungeon_order_markers = [{
					"cell": int(entry["cell"]), "kind": &"attack"}]
				_marker_timer = 0.0
				break
		_refresh_settlement_presentation()


func _dungeon_enemy_selection_info() -> Dictionary:
	for entry: Dictionary in \
			_board_view.dungeon_snapshot.get("enemies", []):
		if int(entry["id"]) != _selected_dungeon_enemy_id:
			continue
		var interior: DungeonInterior = \
				_sim.active_dungeon().ensure_interior()
		var enemy: DungeonEnemy = interior.enemies.get(
				_selected_dungeon_enemy_id, null)
		if enemy == null:
			return {}
		var definition: Dictionary = enemy.definition()
		var lines: Array[String] = []
		lines.append(String(definition.get("role", "")))
		lines.append("Vida: %d/%d · daño %d · armadura %d" % [
				enemy.hp, enemy.hp_max,
				int(definition.get("damage", 0)),
				int(definition.get("armor", 0))])
		if enemy.is_guardian:
			lines.append("Guardián · fase %d de 3" % enemy.phase)
		lines.append("Estado: %s" % _ai_state_name(enemy.ai_state))
		if _selected_unit_ids.is_empty():
			lines.append("Selecciona unidades y haz clic en él "
					+ "para atacarlo")
		return {
			"enemy_id": enemy.enemy_id,
			"title": String(entry.get("name", "Enemigo")),
			"lines": "\n".join(lines),
			"can_attack": not _selected_unit_ids.is_empty(),
		}
	return {}


func _dungeon_tile_info_text(cell: Vector2i) -> String:
	var snap: Dictionary = _board_view.dungeon_snapshot
	if snap.is_empty() or cell.x < 0 or cell.y < 0:
		return "Interior: —"
	var width: int = int(snap["width"])
	var idx: int = cell.y * width + cell.x
	var explored: PackedByteArray = snap["explored"]
	if idx >= explored.size() or explored[idx] != 1:
		return "Interior: sin explorar"
	var visible: PackedByteArray = snap["visible"]
	var floor_cells: PackedByteArray = snap["floor"]
	var text: String = "Interior: suelo" if floor_cells[idx] == 1 \
			else "Interior: muro"
	if idx == int(snap["entrance_cell"]):
		text += " · salida (T para salir, R para retirarse)"
	if visible[idx] == 1:
		var numbers: Dictionary = snap["trap_numbers"]
		if numbers.has(idx) and int(numbers[idx]) > 0:
			text += " · trampas activas cerca: %d" \
					% int(numbers[idx])
		for entry: Dictionary in snap.get("chests", []):
			if int(entry["cell"]) == idx:
				text += " · cofre%s (písalo para abrirlo)" % (
						" ya saqueado" if bool(entry.get("looted",
								false)) else "")
				break
		for entry: Dictionary in snap.get("enemies", []):
			if int(entry["cell"]) == idx:
				text += " · %s (%d/%d)" % [
						String(entry.get("name", "enemigo"))
								.to_lower(),
						int(entry["hp"]), int(entry["hp_max"])]
				break
		for entry: Dictionary in snap.get("units", []):
			if int(entry["cell"]) == idx:
				var unit: MilitaryUnit = _sim.get_unit(
						int(entry["id"]))
				if unit != null:
					text += " · %s Nv%d (%d XP)" % [
							_unit_name(unit.type_id).to_lower(),
							unit.level, unit.xp]
				break
	for entry: Dictionary in snap.get("traps", []):
		if int(entry["cell"]) == idx:
			text += " · %s%s" % [
					String(DungeonCatalog.TRAP_NAMES.get(
							entry.get("trap_type", &""), "trampa"))
							.to_lower(),
					" activa" if bool(entry.get("active", false))
							else " desactivada"]
			break
	return text


# --- Fase 5: cartas y panel de progresión --------------------------------

func _card_name(card_id: StringName) -> String:
	return String(CardCatalog.get_entry(card_id).get("name",
			String(card_id)))


func _card_hud_entry(card_id: StringName) -> Dictionary:
	var entry: Dictionary = CardCatalog.get_entry(card_id)
	return {
		"card_id": card_id,
		"name": String(entry.get("name", String(card_id))),
		"rarity": entry.get("rarity", &"comun"),
		"cost_text": GameHud.cost_text(entry.get("cost", {})),
		"description": String(entry.get("description", "")),
		"needs_target": StringName(entry.get("target", &"none")) \
				== &"cell",
	}


func _draft_source_text(source: StringName) -> String:
	var text: String = String(source)
	if text == "wave":
		return "oleada despejada"
	if text == "camp":
		return "campamento despejado"
	if text == "dungeon":
		return "mazmorra limpiada"
	if text == "boss":
		return "Vorath derrotado"
	if text.begins_with("objective:"):
		var objective_id: StringName = StringName(
				text.trim_prefix("objective:"))
		return "objetivo: %s" % String(
				ProgressionCatalog.objective_entry(objective_id)
						.get("name", String(objective_id)))
	return text


func _modifier_text() -> String:
	if _sim == null or _sim.active_modifiers.is_empty():
		return ""
	var names: Dictionary = {
		&"unit_damage": "daño de unidades",
		&"unit_armor": "armadura de unidades",
		&"building_armor": "armadura de edificios",
		&"unit_speed_percent": "velocidad de unidades (%)",
		&"worker_speed_percent": "velocidad de trabajadores (%)",
		&"gather_reduction": "recolección más rápida (décimas de s)",
	}
	var parts: Array[String] = []
	for modifier: Dictionary in _sim.active_modifiers:
		var remaining: int = int(modifier["expires_tick"]) \
				- _sim.tick_count
		if remaining <= 0:
			continue
		var seconds: int = (remaining + SettlementSim.TICKS_PER_SECOND
				- 1) / SettlementSim.TICKS_PER_SECOND
		parts.append("%s +%d (%d s)" % [
				String(names.get(modifier["kind"],
						String(modifier["kind"]))),
				int(modifier["magnitude"]), seconds])
	if parts.is_empty():
		return ""
	return "Modificadores activos: " + " · ".join(parts)


func _phase5_hud_info() -> Dictionary:
	if _sim == null:
		return {}
	var hand: Array = []
	for card_id: StringName in _sim.hand:
		hand.append(_card_hud_entry(card_id))
	var draft: Dictionary = {}
	if not _sim.active_draft.is_empty():
		var options: Array = []
		for card_id: Variant in _sim.active_draft.get("options", []):
			options.append(_card_hud_entry(StringName(card_id)))
		draft = {
			"source_text": _draft_source_text(StringName(
					_sim.active_draft.get("source", &""))),
			"options": options,
		}
	var relics: Array = []
	for relic_id: StringName in _sim.relics_owned:
		var entry: Dictionary = RelicCatalog.get_entry(relic_id)
		relics.append({
			"relic_id": relic_id,
			"name": String(entry.get("name", String(relic_id))),
			"description": String(entry.get("description", "")),
		})
	var objectives: Array = []
	for entry: Dictionary in _sim.objectives_state():
		var reward_text: String = GameHud.cost_text(
				entry.get("reward", {}))
		reward_text += " · +%d renombre" % int(entry["renown"])
		if bool(entry.get("draft", false)):
			reward_text += " · draft de carta"
		objectives.append({
			"name": String(entry["name"]),
			"description": String(entry["description"]),
			"progress": int(entry["progress"]),
			"target": int(entry["target"]),
			"completed": bool(entry["completed"]),
			"reward_text": reward_text,
		})
	var level: int = _sim.kingdom_level()
	var thresholds: Array = ProgressionCatalog.RENOWN_THRESHOLDS
	var kingdom_text: String
	if level < thresholds.size():
		kingdom_text = "Reino nivel %d · renombre %d/%d" % [
				level, _sim.renown, int(thresholds[level])]
	else:
		kingdom_text = "Reino nivel %d (máximo) · renombre %d" % [
				level, _sim.renown]
	var draw_reason: String = ""
	if _sim.hand.size() >= CardCatalog.HAND_LIMIT:
		draw_reason = "mano llena"
	elif _sim.deck.is_empty() and _sim.discard_pile.is_empty():
		draw_reason = "mazo vacío"
	var signature: String = "hand:"
	for card_id: StringName in _sim.hand:
		signature += String(card_id) + ","
	signature += "|draft:"
	if not draft.is_empty():
		signature += String(draft["source_text"]) + ":"
		for entry: Dictionary in draft["options"]:
			signature += String(entry["card_id"]) + ","
	signature += "|relics:"
	for relic_id: StringName in _sim.relics_owned:
		signature += String(relic_id) + ","
	signature += "|renown:%d|objectives:" % _sim.renown
	for entry: Dictionary in objectives:
		signature += "%d/%d%s," % [int(entry["progress"]),
				int(entry["target"]),
				"*" if bool(entry["completed"]) else ""]
	return {
		"kingdom_short": "Reino Nv%d · %d renombre" % [
				level, _sim.renown],
		"kingdom_text": kingdom_text,
		"hand": hand,
		"deck_count": _sim.deck.size(),
		"discard_count": _sim.discard_pile.size(),
		"modifiers_text": _modifier_text(),
		"target_card_name": _card_name(_card_target_id) \
				if _card_target_id != &"" else "",
		"draw_reason": draw_reason,
		"draft": draft,
		"relics": relics,
		"objectives": objectives,
		"signature": signature,
	}


func _on_card_play_requested(card_id: StringName) -> void:
	if _orders_blocked():
		return
	var entry: Dictionary = CardCatalog.get_entry(card_id)
	if entry.is_empty():
		_update_hud("No se pudo: carta desconocida")
		return
	if StringName(entry.get("target", &"none")) == &"cell":
		# Modo objetivo sobre el exterior; desde dentro la vista
		# sale a apuntar y vuelve al jugar o cancelar.
		_card_target_id = card_id
		_build_mode_id = &""
		_pending_order = &""
		if _dungeon_view:
			_dungeon_camera_pos = _camera.position
			_dungeon_camera_zoom = _camera.zoom.x
			_camera.position = _exterior_camera_pos
			_camera.zoom = Vector2.ONE * clampf(
					_exterior_camera_zoom, ZOOM_MIN, ZOOM_MAX)
			_clamp_camera()
		_board_view.card_target_radius = int(
				entry.get("reveal_radius", 0))
		_board_view.card_target_cell = -1
		_last_tile_info = ""
		_refresh_settlement_presentation()
		_update_hud("Objetivo de %s: clic en una casilla del mapa "
				% _card_name(card_id)
				+ "exterior (Esc o clic derecho cancela)")
		return
	_order_feedback(_sim.play_card(card_id),
			"Carta jugada: %s" % _card_name(card_id))


func _play_card_at(card_id: StringName, cell_idx: int) -> void:
	if _orders_blocked():
		return
	var result: Array = _sim.play_card(card_id, cell_idx)
	var ok: bool = result.size() > 0 and bool(result[0])
	if ok:
		_finish_card_target()
		_order_feedback(result,
				"Carta jugada: %s" % _card_name(card_id))
		return
	var reason: StringName = result[1] if result.size() > 1 else &""
	if reason in [&"no_safe_cells", &"no_valid_target",
			&"out_of_bounds"]:
		# Objetivo inútil: se puede reintentar en otra casilla.
		_update_hud("No se pudo: %s; elige otra casilla "
				% _reason_text(reason) + "(Esc cancela)")
		_refresh_settlement_presentation()
		return
	_finish_card_target()
	_order_feedback(result, "")


## Sale del modo objetivo y, si la expedición sigue dentro,
## devuelve la vista y la cámara al interior.
func _finish_card_target() -> void:
	_card_target_id = &""
	_board_view.card_target_cell = -1
	_board_view.card_target_radius = 0
	if _dungeon_view and _sim != null \
			and _sim.active_expedition != null:
		_camera.position = _dungeon_camera_pos
		_camera.zoom = Vector2.ONE * clampf(
				_dungeon_camera_zoom, ZOOM_MIN, ZOOM_MAX)
	_last_tile_info = ""
	_last_tile_info_cell = Vector2i(-2, -2)


func _cancel_card_target() -> void:
	if _card_target_id == &"":
		return
	var card_name: String = _card_name(_card_target_id)
	_finish_card_target()
	_refresh_settlement_presentation()
	_clamp_camera()
	_update_hud("Objetivo de %s cancelado" % card_name)


func _on_card_discard_requested(card_id: StringName) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.discard_card(card_id),
			"%s descartada; robas una de reemplazo"
					% _card_name(card_id))


func _on_card_draw_requested() -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.draw_card(), "Carta robada")


func _on_draft_choose_requested(card_id: StringName,
		discard_card_id: StringName) -> void:
	if _orders_blocked():
		return
	_order_feedback(_sim.choose_card(card_id, discard_card_id),
			"Carta elegida del draft: %s" % _card_name(card_id))


# --- Fase 5: señales de la sim -> EventBus + avisos -----------------------
# Varios hechos pueden caer en el mismo lote de ticks (limpieza +
# reliquia + draft + objetivo): los avisos se concatenan en vez de
# pisarse, con tope de longitud.

func _phase5_event(text: String) -> void:
	if _event_status == "":
		_event_status = text
	elif _event_status.length() < 190:
		_event_status += " · " + text
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_dungeon_entered(dungeon_id: int, unit_ids: Array) -> void:
	_pending_autosave_events.append(&"dungeon_entered")
	EventBus.dungeon_entered.emit(StringName(str(dungeon_id)))
	if not _dungeon_view:
		_exterior_camera_pos = _camera.position
		_exterior_camera_zoom = _camera.zoom.x
		_dungeon_view = true
	var info: Dictionary = _sim.dungeon_info(dungeon_id)
	_phase5_event("Expedición de %d dentro de %s" % [
			unit_ids.size(), String(info.get("name", "la mazmorra"))])
	AudioManager.play_sfx(&"ambush", -12.0, 0.05)
	_screens.fade_transition(func() -> void: _sync_dungeon_view())
	_screens.show_banner(String(info.get("name", "MAZMORRA")).to_upper(),
			"El exterior sigue en marcha. Que vuelvan todos.",
			DarkTheme.CRYSTAL, 3.0)


func _on_sim_dungeon_unit_exited(unit_id: int) -> void:
	EventBus.dungeon_unit_exited.emit(unit_id)
	_selected_unit_ids.erase(unit_id)
	var unit: MilitaryUnit = _sim.get_unit(unit_id)
	_phase5_event("%s ha salido de la mazmorra" % (
			_unit_name(unit.type_id) if unit != null else "Unidad"))


func _on_sim_dungeon_exited(dungeon_id: int,
		reason: StringName) -> void:
	EventBus.dungeon_exited.emit(dungeon_id, reason)
	if reason == &"wipe":
		_phase5_event("¡La expedición ha caído dentro de la "
				+ "mazmorra!")
	else:
		_phase5_event("Expedición fuera de la mazmorra")
	AudioManager.play_sfx(&"reveal", -8.0)
	_screens.fade_transition(func() -> void: _sync_dungeon_view())


func _on_sim_dungeon_wipe(dungeon_id: int) -> void:
	EventBus.dungeon_wipe.emit(dungeon_id)
	# El aviso ya lo dio dungeon_exited (wipe); no se duplica.


func _on_sim_dungeon_cleared(dungeon_id: int) -> void:
	_pending_autosave_events.append(&"dungeon_cleared")
	EventBus.dungeon_cleared.emit(StringName(str(dungeon_id)))
	var info: Dictionary = _sim.dungeon_info(dungeon_id)
	_phase5_event("¡%s limpiada! Recompensa, reliquia y draft"
			% String(info.get("name", "Mazmorra")))
	AudioManager.play_sfx(&"relic", -3.0)
	_screens.show_banner("MAZMORRA LIMPIADA",
			"Recompensa, reliquia única y draft de carta.",
			DarkTheme.GOLD_BRIGHT, 3.4)


func _on_sim_dungeon_enemy_died(enemy_id: int,
		type_id: StringName) -> void:
	EventBus.dungeon_enemy_died.emit(enemy_id, type_id)
	_stats["enemies_killed"] = int(_stats.get("enemies_killed", 0)) + 1
	AudioManager.play_sfx(&"enemy_death", -8.0, 0.09)
	if _selected_dungeon_enemy_id == enemy_id:
		_selected_dungeon_enemy_id = -1
	if DungeonCatalog.GUARDIANS.has(type_id):
		_phase5_event("¡Guardián derrotado: %s!" % String(
				DungeonCatalog.guardian_entry(type_id).get(
						"name", String(type_id))))


func _on_sim_dungeon_chest_looted(chest_id: int,
		loot: Dictionary) -> void:
	EventBus.dungeon_chest_looted.emit(chest_id)
	_phase5_event("Cofre abierto: %s" % GameHud.cost_text(loot))
	AudioManager.play_sfx(&"chest", -4.0)


func _on_sim_dungeon_trap_triggered(trap_id: int,
		trap_type: StringName, unit_id: int) -> void:
	EventBus.dungeon_trap_triggered.emit(trap_id, trap_type)
	var unit: MilitaryUnit = _sim.get_unit(unit_id)
	_phase5_event("¡%s! %s la ha pisado" % [
			String(DungeonCatalog.TRAP_NAMES.get(trap_type,
					"Trampa")),
			_unit_name(unit.type_id) if unit != null else "Unidad"])
	AudioManager.play_sfx(&"trap", -3.0)
	_shake(4.0, 0.26)


func _on_sim_dungeon_trap_disabled(trap_id: int) -> void:
	EventBus.dungeon_trap_disabled.emit(trap_id)
	_phase5_event("Trampa desactivada por el explorador")
	AudioManager.play_sfx(&"reveal", -7.0)


func _on_sim_dungeon_guardian_phase(phase: int) -> void:
	EventBus.dungeon_guardian_phase.emit(phase)
	_phase5_event("¡El guardián entra en fase %d!" % phase)
	AudioManager.play_sfx(&"boss", -4.0)
	_screens.show_banner("GUARDIÁN · FASE %d" % phase,
			"Refuerzos o furia: mantén la formación.",
			DarkTheme.CRYSTAL, 2.8)


func _on_sim_dungeon_guardian_called(count: int) -> void:
	EventBus.dungeon_guardian_called.emit(count)
	_phase5_event("¡El guardián llama a %d refuerzo(s)!" % count)


func _on_sim_dungeon_guardian_slam_telegraphed(
		cell_idx: int) -> void:
	EventBus.dungeon_guardian_slam_telegraphed.emit(cell_idx)
	_phase5_event("¡El guardián prepara su golpe: sal del círculo "
			+ "rojo!")
	AudioManager.play_sfx(&"boss", -8.0, 0.05)


func _on_sim_dungeon_guardian_slam(cell_idx: int) -> void:
	EventBus.dungeon_guardian_slam.emit(cell_idx)


func _on_sim_draft_started(source: StringName,
		options: Array) -> void:
	EventBus.draft_started.emit(source, options)
	_phase5_event("Draft de carta (%s): elige 1 de 3 en el panel"
			% _draft_source_text(source))
	AudioManager.play_sfx(&"card", -6.0)
	_screens.show_banner("DRAFT DE CARTA",
			"Elige 1 de 3 en el panel derecho.",
			DarkTheme.GOLD_BRIGHT, 2.6)


func _on_sim_card_chosen(card_id: StringName) -> void:
	EventBus.card_chosen.emit(card_id)


func _on_sim_card_discarded(card_id: StringName) -> void:
	EventBus.card_discarded.emit(card_id)


func _on_sim_card_drawn(card_id: StringName) -> void:
	EventBus.card_drawn.emit(card_id)


func _on_sim_card_played(card_id: StringName) -> void:
	EventBus.card_played.emit(card_id)
	AudioManager.play_sfx(&"card", -4.0)
	AudioManager.play_sfx(&"attack_magic", -12.0, 0.06)


func _on_sim_relic_acquired(relic_id: StringName) -> void:
	EventBus.relic_acquired.emit(relic_id)
	var entry: Dictionary = RelicCatalog.get_entry(relic_id)
	_phase5_event("Reliquia: %s — %s" % [
			String(entry.get("name", String(relic_id))),
			String(entry.get("description", ""))])
	AudioManager.play_sfx(&"relic", -3.0)
	_screens.show_banner("RELIQUIA OBTENIDA",
			"%s — %s" % [String(entry.get("name", String(relic_id))),
			String(entry.get("description", ""))],
			DarkTheme.CRYSTAL, 3.6)


func _on_sim_relic_exhausted_reward() -> void:
	EventBus.relic_exhausted_reward.emit()
	_phase5_event("Relicario completo: recompensa sustituta de "
			+ "60 oro y 5 cristales")


func _on_sim_objective_completed(objective_id: StringName) -> void:
	_pending_autosave_events.append(&"objective_completed")
	EventBus.objective_completed.emit(objective_id)
	var entry: Dictionary = ProgressionCatalog.objective_entry(
			objective_id)
	_phase5_event("Objetivo completado: %s (+%d renombre, %s)" % [
			String(entry.get("name", String(objective_id))),
			int(entry.get("renown", 0)),
			GameHud.cost_text(entry.get("reward", {}))])


func _on_sim_kingdom_level_up(level: int) -> void:
	_pending_autosave_events.append(&"kingdom_level_up")
	EventBus.kingdom_level_up.emit(level)
	_phase5_event("¡El reino sube a nivel %d!" % level)
	AudioManager.play_sfx(&"level_up", -3.0)
	_screens.show_banner("REINO NIVEL %d" % level,
			"Renombre y objetivos fortalecen la corona.",
			DarkTheme.GOLD_BRIGHT, 3.2)


func _on_sim_unit_level_up(unit_id: int, level: int) -> void:
	EventBus.unit_level_up.emit(unit_id, level)
	var unit: MilitaryUnit = _sim.get_unit(unit_id)
	_phase5_event("%s sube a nivel %d" % [
			_unit_name(unit.type_id) if unit != null else "Unidad",
			level])
	AudioManager.play_sfx(&"level_up", -7.0, 0.04)
	if unit != null and not unit.in_dungeon:
		var pos: Vector2 = Vector2(float(unit.pos_milli_x) / 1000.0,
				float(unit.pos_milli_y) / 1000.0) * BoardView.CELL_SIZE
		_board_view.spawn_floating_text(pos + Vector2(0, -34),
				"Nv%d" % level, DarkTheme.GOLD_BRIGHT)
		_board_view.spawn_burst(pos + Vector2(0, -14),
				DarkTheme.GOLD_BRIGHT, 18)



# --- Fase 8: campaña, tutorial y dragón (presentación) ------------------
# El catálogo y el estado viven en src/progression; la sim decide
# objetivos y tutorial. Aquí solo se traduce a pantallas/HUD.

func _sync_campaign_progress() -> void:
	if _sim != null and _sim.campaign != null:
		_campaign_progress = _sim.campaign.duplicate_state()
		_save_manager.save_campaign_profile(_campaign_progress)


func _campaign_levels_info() -> Array:
	var info: Array = []
	for level_id: StringName in CampaignCatalog.LEVEL_ORDER:
		var level: Dictionary = CampaignCatalog.get_level(level_id)
		var index: int = CampaignCatalog.level_index(level_id)
		var objectives: Array[String] = []
		for objective in level["objectives"]:
			objectives.append("• " + CampaignCatalog.objective_label(
					StringName(objective["kind"]),
					int(objective["target"])))
		var detail: String = "%s\n%s\n\nObjetivos:\n%s\n\n" % [
				String(level["name"]), String(level["intro"]),
				"\n".join(objectives)]
		detail += "Mapa %d×%d · %s · peligros %d %% · oleadas " % [
				int(level["width"]), int(level["height"]),
				String(level["biome_label"]),
				int(level["density_percent"])]
		detail += "%d %% · primera oleada a los %d min · " % [
				int(level["wave_percent"]),
				int(level["first_wave_tick"]) / 600]
		detail += "mazmorras %d\n" % int(level["dungeon_count"])
		detail += "Edificios: %s\nUnidades: %s" % [
				", ".join(_building_names(level["allowed_buildings"])),
				", ".join(_unit_names(level["allowed_units"]))]
		if not _campaign_progress.is_unlocked(index):
			detail += "\n\n🔒 Completa la región anterior para " \
					+ "desbloquearla."
		info.append({
			"id": level_id,
			"name": String(level["name"]),
			"biome_label": String(level["biome_label"]),
			"unlocked": _campaign_progress.is_unlocked(index),
			"completed": _campaign_progress.is_completed(level_id),
			"detail": detail,
		})
	return info


func _building_names(ids: Array) -> Array[String]:
	var names: Array[String] = []
	for building_id in ids:
		names.append(String(BuildingCatalog.get_entry(
				StringName(building_id)).get("name",
				String(building_id))))
	return names


func _unit_names(ids: Array) -> Array[String]:
	var names: Array[String] = []
	for type_id in ids:
		names.append(_unit_name(StringName(type_id)))
	return names


func _show_campaign_map() -> void:
	_screen_state = &"menu"
	_paused = true
	_board_view.presentation_paused = true
	_hud.visible = false
	_screens.show_campaign(_campaign_levels_info())
	AudioManager.set_music_state(&"menu")
	AudioManager.set_ambience(&"dark_wind")


func _on_campaign_level_requested(level_id: StringName) -> void:
	var index: int = CampaignCatalog.level_index(level_id)
	if index < 0 or not _campaign_progress.is_unlocked(index):
		AudioManager.play_sfx(&"error", -8.0)
		return
	var level: Dictionary = CampaignCatalog.get_level(level_id)
	_screens.fade_transition(func() -> void:
			_new_game(int(level["seed"]), true, level_id)
			_enter_playing()
			_autosave_now()
			_screens.show_banner(
					String(level["name"]).to_upper(),
					String(level["region"]),
					DarkTheme.GOLD_BRIGHT, 3.2))


func _on_campaign_next_requested() -> void:
	if _sim == null:
		return
	var index: int = CampaignCatalog.level_index(
			_sim.campaign_level_id)
	if index < 0 or index + 1 >= CampaignCatalog.LEVEL_ORDER.size():
		_show_campaign_map()
		return
	_on_campaign_level_requested(
			CampaignCatalog.LEVEL_ORDER[index + 1])


func _on_campaign_retry_requested() -> void:
	if _sim == null or _sim.campaign_level_id == &"":
		_show_campaign_map()
		return
	_on_campaign_level_requested(_sim.campaign_level_id)


func _on_tutorial_skip_requested() -> void:
	if _sim != null:
		_sim.skip_tutorial()
		_sync_campaign_progress()
		_update_campaign_hud()


func _update_campaign_hud() -> void:
	if _sim == null or not _sim.is_campaign():
		_hud.update_campaign("", "")
		_board_view.tutorial_cell = -1
		return
	var status: Dictionary = _sim.campaign_status()
	var level: Dictionary = CampaignCatalog.get_level(
			_sim.campaign_level_id)
	var lines: Array[String] = []
	for objective in status["objectives"]:
		lines.append("%s %s (%d/%d)" % [
				"✓" if bool(objective["done"]) else "◆",
				String(objective["label"]),
				int(objective["current"]), int(objective["target"])])
	var objectives_text: String = "%s — %s" % [
			String(level["name"]), " · ".join(lines)]
	var tutorial_text: String = ""
	if _sim.campaign.tutorial_active():
		var step: Dictionary = CampaignCatalog.tutorial_step(
				_sim.campaign.tutorial_step)
		tutorial_text = "Tutorial %d/%d · %s: %s" % [
				_sim.campaign.tutorial_step + 1,
				CampaignCatalog.tutorial_step_count(),
				String(step.get("title", "")),
				String(step.get("text", ""))]
	_hud.update_campaign(objectives_text, tutorial_text)
	_board_view.tutorial_cell = _tutorial_target_cell()


var _tutorial_cache_step: int = -2
var _tutorial_cache_tick: int = -999
var _tutorial_cache_cell: int = -1


## Casilla a resaltar según el paso de tutorial (o -1), con caché
## de 10 ticks: el escaneo de sitios de construcción no corre en
## cada frame de presentación.
func _tutorial_target_cell() -> int:
	if _sim == null or _sim.campaign == null:
		return -1
	var step: int = _sim.campaign.tutorial_step
	if step == _tutorial_cache_step and _sim.tick_count \
			- _tutorial_cache_tick < 10:
		return _tutorial_cache_cell
	_tutorial_cache_step = step
	_tutorial_cache_tick = _sim.tick_count
	_tutorial_cache_cell = _tutorial_target_cell_uncached()
	return _tutorial_cache_cell


func _tutorial_target_cell_uncached() -> int:
	if _sim == null or _sim.campaign == null \
			or not _sim.campaign.tutorial_active():
		return -1
	var step: Dictionary = CampaignCatalog.tutorial_step(
			_sim.campaign.tutorial_step)
	var event: StringName = StringName(step.get("event", &""))
	var center: BuildingInstance = _sim.command_center()
	var origin: int = center.cell_idx if center != null \
			else _world.start_cell
	match event:
		&"tile_revealed", &"flag_placed":
			return _nearest_cell(origin, &"hidden")
		&"gather_ordered":
			return _nearest_cell(origin, &"deposit")
		&"house_built":
			return _nearest_cell(origin, &"house_site")
		&"barracks_built":
			return _nearest_cell(origin, &"barracks_site")
		&"unit_recruited":
			for building: BuildingInstance in _sim.buildings:
				if building.building_id == &"barracks" \
						and building.is_built():
					return building.cell_idx
		&"creature_hunted":
			var best: int = -1
			var best_dist: int = -1
			for creature: Creature in _sim.alive_creatures():
				if not _registry.is_discovered(creature.cell_idx):
					continue
				var dist: int = CombatSystem.chebyshev_cells(
						origin, creature.cell_idx, _world.width)
				if best < 0 or dist < best_dist:
					best = creature.cell_idx
					best_dist = dist
			return best
		&"dungeon_entered":
			for dungeon_id in _sim.dungeons.keys():
				var dungeon: DungeonInstance = _sim.dungeons[dungeon_id]
				if _registry.is_discovered(dungeon.cell):
					return dungeon.cell
	return -1


func _nearest_cell(origin: int, kind: StringName) -> int:
	var best: int = -1
	var best_dist: int = -1
	for idx: int in range(_world.cell_count()):
		var matches: bool = false
		match kind:
			&"hidden":
				matches = _game.grid.states[idx] \
						== GridData.TileState.HIDDEN \
						and _world.blocked[idx] == 0
			&"deposit":
				matches = _registry.is_discovered(idx) \
						and _world.resources[idx] \
						!= WorldData.ResourceType.NONE \
						and _world.resource_amounts[idx] > 0
			&"house_site":
				matches = idx != origin and _sim.placement_reason(
						&"house", idx) == &""
			&"barracks_site":
				matches = idx != origin and _sim.placement_reason(
						&"barracks", idx) == &""
		if not matches:
			continue
		var dist: int = CombatSystem.chebyshev_cells(
				origin, idx, _world.width)
		if best < 0 or dist < best_dist:
			best = idx
			best_dist = dist
	return best


func _on_sim_campaign_level_completed(level_id: StringName) -> void:
	_pending_autosave_events.append(&"campaign_level_completed")
	_sync_campaign_progress()
	_update_campaign_hud()


func _on_sim_campaign_level_failed(_level_id: StringName) -> void:
	_sync_campaign_progress()
	_update_campaign_hud()


func _on_sim_tutorial_advanced(_step_index: int) -> void:
	_sync_campaign_progress()
	_update_campaign_hud()
	if not _in_sim_tick:
		_refresh_settlement_presentation()


func _on_sim_tutorial_skipped() -> void:
	_update_campaign_hud()


func _on_sim_context_hint(hint_id: StringName) -> void:
	var text: String = String(
			CampaignCatalog.CONTEXT_HINTS.get(hint_id, ""))
	if text != "":
		_event_status = text
		_screens.show_banner("LA VIGILIA AVISA", text,
				DarkTheme.GOLD_BRIGHT, 4.2)
	_sync_campaign_progress()
	if not _in_sim_tick:
		_apply_event_status()


func _on_sim_dragon_arrived(_cell_idx: int) -> void:
	_pending_autosave_events.append(&"dragon_arrived")
	AudioManager.set_music_state(&"boss", true)
	AudioManager.play_sfx(&"boss", -2.0)
	_shake(8.0, 0.5)
	_screens.show_banner("VHAROK, LA CORONA DE CENIZA",
			"En vuelo solo lo alcanzan arqueros, magos y torres. "
			+ "En tierra, las lanzas a su vientre.",
			DarkTheme.BLOOD_BRIGHT, 4.5)
	_event_status = "¡Vharok desciende sobre la fortaleza!"
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_dragon_flight_changed(flying: bool) -> void:
	_event_status = "Vharok alza el vuelo: arqueros, magos y torres." \
			if flying else \
			"¡Vharok aterriza! Lanceros, a su vientre."
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_dragon_breath_telegraphed(_cell_idx: int) -> void:
	_event_status = "¡Aliento de Vharok: sal del círculo rojo!"
	AudioManager.play_sfx(&"boss", -7.0, 0.05)
	if not _in_sim_tick:
		_refresh_settlement_presentation()
		_apply_event_status()


func _on_sim_dragon_breath(_cell_idx: int) -> void:
	_shake(6.0, 0.4)
	if not _in_sim_tick:
		_refresh_settlement_presentation()


# --- Fase 7: guardar/cargar, autosave, foco y cierre --------------------
# SaveManager/SaveCodec poseen formato y archivos; aquí solo se
# adopta la sim cargada y se resetea presentación. Ninguna regla
# cambia al guardar o cargar: la ida y vuelta exacta se prueba en
# el espejo Python (tests/reference/test_save_reference.py).

const SAVE_ERROR_TEXT: Dictionary = {
	&"corrupt_json": "el archivo está truncado o no es JSON",
	&"unknown_format": "no es un guardado de MINES & KINGDOMS",
	&"version_future": "es de una versión más nueva del juego",
	&"version_unsupported": "esa versión ya no se soporta",
	&"invalid_structure": "la estructura no es válida",
	&"checksum_mismatch": "la suma de verificación no coincide",
	&"unknown_class": "contiene datos desconocidos",
	&"invalid_reference": "contiene referencias rotas",
	&"unserializable_type": "contiene datos no serializables",
	&"invalid_slot": "ranura no válida",
	&"slot_empty": "la ranura está vacía",
	&"io_error": "error de lectura/escritura",
}


func _presentation_data() -> Dictionary:
	return {
		"difficulty_index": GameState.difficulty_index,
		"seed_value": GameState.seed_value,
		"stats": _stats.duplicate(true),
	}


func _fresh_stats() -> Dictionary:
	return {
		"enemies_killed": 0, "units_lost": 0, "workers_lost": 0,
		"creatures_hunted": 0, "buildings_completed": 0,
		"buildings_destroyed": 0,
	}


func _on_save_panel_requested(return_to: StringName) -> void:
	_screens.show_save_panel(_save_manager.list_slots(),
			_has_active_game and not _end_shown, return_to)
	AudioManager.play_sfx(&"ui_click", -10.0)


func _on_save_slot_requested(slot: int) -> void:
	if _sim == null or not _has_active_game:
		AudioManager.play_sfx(&"error", -8.0)
		return
	var metadata: Dictionary = _save_manager.save_slot(slot, _sim,
			GameState.difficulty_index, GameState.seed_value,
			_stats.duplicate(true))
	if not metadata.is_empty():
		_sync_campaign_progress()
		AudioManager.play_sfx(&"ui_confirm", -8.0)
		_event_status = "Partida guardada en la ranura %d." % slot
	else:
		AudioManager.play_sfx(&"error", -8.0)
		_event_status = "No se pudo guardar: %s." % String(
				SAVE_ERROR_TEXT.get(_save_manager.last_error,
				String(_save_manager.last_error)))
	_screens.refresh_save_panel(_save_manager.list_slots(),
			_has_active_game and not _end_shown)
	_apply_event_status()


func _on_delete_slot_requested(slot: int) -> void:
	if _save_manager.delete_slot(slot):
		AudioManager.play_sfx(&"ui_click", -8.0)
		_event_status = "Guardado borrado."
	else:
		AudioManager.play_sfx(&"error", -8.0)
		_event_status = "No se pudo borrar: %s." % String(
				SAVE_ERROR_TEXT.get(_save_manager.last_error,
				String(_save_manager.last_error)))
	_screens.refresh_save_panel(_save_manager.list_slots(),
			_has_active_game and not _end_shown)
	_apply_event_status()


func _on_load_slot_requested(slot: int) -> void:
	var result: Dictionary = _save_manager.load_slot(slot)
	if result.is_empty():
		AudioManager.play_sfx(&"error", -8.0)
		_event_status = "No se pudo cargar: %s." % String(
				SAVE_ERROR_TEXT.get(_save_manager.last_error,
						String(_save_manager.last_error)))
		_apply_event_status()
		return
	_adopt_loaded_sim(result)


## Adopta la sim deserializada: desconecta la anterior, resetea
## presentación igual que una partida nueva y reconecta señales.
## La sim cargada trae mundo/tablero/registro compartidos.
func _adopt_loaded_sim(result: Dictionary) -> void:
	var loaded: SettlementSim = result["sim"] as SettlementSim
	var presentation: Dictionary = result.get("presentation", {})
	if _sim != null:
		_disconnect_sim()
	_sim = loaded
	_world = _sim.world
	_game = _sim.game
	_registry = _sim.registry
	GameState.difficulty_index = int(presentation.get(
			"difficulty_index", GameState.difficulty_index))
	GameState.seed_value = int(presentation.get(
			"seed_value", _world.seed_value))
	_stats = (presentation.get("stats", {}) as Dictionary) \
			.duplicate(true)
	if _stats.is_empty():
		_stats = _fresh_stats()
	_end_shown = false
	_has_active_game = true
	_flag_mode = false
	_paused = false
	_build_mode_id = &""
	_selected_building_id = -1
	_selected_worker_id = -1
	_selected_creature_id = -1
	_selected_unit_ids.clear()
	_selected_enemy_id = -1
	_pending_order = &""
	_order_markers.clear()
	_selected_dungeon_id = -1
	_selected_dungeon_enemy_id = -1
	_card_target_id = &""
	_dungeon_view = false
	_dungeon_order_markers.clear()
	_guardian_hud.clear()
	_sim_accumulator = 0.0
	_event_status = ""
	_building_id_cache.clear()
	_minimap_signature = ""
	_last_discovered_count = -1
	_last_tile_info = ""
	_last_tile_info_cell = Vector2i(-2, -2)
	_worker_prev_pos.clear()
	_worker_curr_pos.clear()
	_creature_prev_pos.clear()
	_creature_curr_pos.clear()
	_unit_prev_pos.clear()
	_unit_curr_pos.clear()
	_enemy_prev_pos.clear()
	_enemy_curr_pos.clear()
	_dungeon_unit_prev_pos.clear()
	_dungeon_unit_curr_pos.clear()
	_dungeon_enemy_prev_pos.clear()
	_dungeon_enemy_curr_pos.clear()
	_last_autosave_tick = _sim.tick_count
	_pending_autosave_events.clear()
	_registry.biome_discovered.connect(
			func(biome: int) -> void:
				EventBus.biome_discovered.emit(biome))
	_registry.resource_discovered.connect(
			func(resource_type: int, cell: Vector2i) -> void:
				EventBus.resource_discovered.emit(resource_type, cell))
	_game.tile_revealed.connect(_on_tile_revealed)
	_game.tile_flagged.connect(_on_tile_flagged)
	_game.board_won.connect(func() -> void: EventBus.board_won.emit())
	_game.board_lost.connect(func() -> void: EventBus.board_lost.emit())
	_connect_sim()
	if _sim.campaign != null:
		_campaign_progress = _sim.campaign.duplicate_state()
		var locked: Array = []
		for building_id: StringName in BuildingCatalog.buildable_ids():
			if _sim.building_locked_by_campaign(building_id):
				locked.append(building_id)
		_hud.set_campaign_locked_buildings(locked)
	_board_view.game = _game
	_board_view.world = _world
	_board_view.registry = _registry
	_board_view.show_dangers = false
	_board_view.show_won_flags = false
	_board_view.hover_cell = Vector2i(-1, -1)
	_board_view.dungeon_mode = false
	_board_view.dungeon_snapshot = {}
	_minimap.setup(_world, _registry)
	_capture_worker_positions(true)
	_capture_creature_positions(true)
	_capture_combat_positions(true)
	_capture_dungeon_positions(true)
	_sync_dungeon_view()
	_fit_camera()
	_refresh_settlement_presentation()
	_enter_playing()
	var recovered: bool = bool(result.get("recovered", false))
	_event_status = ("Partida recuperada de la copia de "
			+ "seguridad (el archivo principal estaba dañado)."
			if recovered else "Partida cargada.")
	_apply_event_status()
	AudioManager.play_sfx(&"ui_confirm", -8.0)


func _maybe_autosave() -> void:
	if _sim == null or not _has_active_game or _end_shown:
		return
	if _screen_state != &"playing":
		return
	if not SaveCodec.autosave_due(_last_autosave_tick,
			_sim.tick_count, _pending_autosave_events):
		return
	_autosave_now()


func _autosave_now() -> void:
	if _sim == null or not _has_active_game:
		return
	var metadata: Dictionary = _save_manager.save_slot(
			SaveManager.AUTOSAVE_SLOT, _sim,
			GameState.difficulty_index, GameState.seed_value,
			_stats.duplicate(true))
	if not metadata.is_empty():
		_last_autosave_tick = _sim.tick_count
		_pending_autosave_events.clear()
		_sync_campaign_progress()


## Compatibilidad: al perder foco se pausa y autoguardado; al
## cerrar, autoguardado seguro antes de salir.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _screen_state == &"playing" and _has_active_game:
			_autosave_now()
			_toggle_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _has_active_game and not _end_shown:
			_autosave_now()
		get_tree().quit()
