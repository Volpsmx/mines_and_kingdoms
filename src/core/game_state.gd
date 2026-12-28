extends Node
## GameState — sesión y ajustes de presentación (autoload).
## Persiste SOLO preferencias de interfaz/audio/controles/
## accesibilidad en user://settings.cfg. El guardado de partida es
## de SaveManager (src/save_system/), no de aquí.

signal settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"
const QUALITY_LOW: int = 0
const QUALITY_MEDIUM: int = 1
const QUALITY_HIGH: int = 2
const SPEED_OPTIONS: Array[float] = [0.5, 1.0, 2.0, 3.0]
const UI_SCALE_OPTIONS: Array[float] = [0.85, 1.0, 1.15, 1.3]
const REBINDABLE_ACTIONS: Array[StringName] = [
	&"camera_left", &"camera_right", &"camera_up", &"camera_down",
	&"pause_game",
]
const DEFAULT_BINDINGS: Dictionary = {
	&"camera_left": [KEY_A, KEY_LEFT],
	&"camera_right": [KEY_D, KEY_RIGHT],
	&"camera_up": [KEY_W, KEY_UP],
	&"camera_down": [KEY_S, KEY_DOWN],
	&"pause_game": [KEY_ESCAPE, KEY_SPACE],
}

var difficulty_index: int = 0
var seed_value: int = 20261223
var music_volume: float = 0.72
var sfx_volume: float = 0.82
var ambience_volume: float = 0.55
var ui_volume: float = 0.70
var muted: bool = false
var game_speed_index: int = 1
var quality: int = QUALITY_HIGH
var screen_shake: bool = true
var floating_damage: bool = true
var ambient_particles: bool = true
var ui_scale_index: int = 1
var high_contrast_numbers: bool = false
var bindings: Dictionary = {}


func _ready() -> void:
	load_settings()
	apply_bindings()


func ui_scale() -> float:
	return UI_SCALE_OPTIONS[clampi(ui_scale_index, 0,
			UI_SCALE_OPTIONS.size() - 1)]


func game_speed() -> float:
	return SPEED_OPTIONS[clampi(game_speed_index, 0,
			SPEED_OPTIONS.size() - 1)]


func load_settings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate(true)
	var config: ConfigFile = ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	difficulty_index = clampi(int(config.get_value(
			"game", "difficulty_index", difficulty_index)), 0, 2)
	seed_value = int(config.get_value("game", "seed_value", seed_value))
	music_volume = clampf(float(config.get_value(
			"audio", "music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(config.get_value(
			"audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	ambience_volume = clampf(float(config.get_value(
			"audio", "ambience_volume", ambience_volume)), 0.0, 1.0)
	ui_volume = clampf(float(config.get_value(
			"audio", "ui_volume", ui_volume)), 0.0, 1.0)
	muted = bool(config.get_value("audio", "muted", muted))
	game_speed_index = clampi(int(config.get_value(
			"game", "game_speed_index", game_speed_index)), 0,
			SPEED_OPTIONS.size() - 1)
	quality = clampi(int(config.get_value(
			"video", "quality", quality)), QUALITY_LOW, QUALITY_HIGH)
	screen_shake = bool(config.get_value(
			"video", "screen_shake", screen_shake))
	floating_damage = bool(config.get_value(
			"video", "floating_damage", floating_damage))
	ambient_particles = bool(config.get_value(
			"video", "ambient_particles", ambient_particles))
	ui_scale_index = clampi(int(config.get_value(
			"accessibility", "ui_scale_index", ui_scale_index)),
			0, UI_SCALE_OPTIONS.size() - 1)
	high_contrast_numbers = bool(config.get_value(
			"accessibility", "high_contrast_numbers",
			high_contrast_numbers))
	for action: StringName in REBINDABLE_ACTIONS:
		var stored: Variant = config.get_value(
				"controls", String(action), [])
		if stored is Array and not (stored as Array).is_empty():
			var keys: Array[int] = []
			for value: Variant in stored:
				var keycode: int = int(value)
				if keycode > 0 and not keys.has(keycode):
					keys.append(keycode)
			if not keys.is_empty():
				bindings[action] = keys


func save_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("game", "difficulty_index", difficulty_index)
	config.set_value("game", "seed_value", seed_value)
	config.set_value("game", "game_speed_index", game_speed_index)
	config.set_value("audio", "music_volume", music_volume)
	config.set_value("audio", "sfx_volume", sfx_volume)
	config.set_value("audio", "ambience_volume", ambience_volume)
	config.set_value("audio", "ui_volume", ui_volume)
	config.set_value("audio", "muted", muted)
	config.set_value("video", "quality", quality)
	config.set_value("video", "screen_shake", screen_shake)
	config.set_value("video", "floating_damage", floating_damage)
	config.set_value("video", "ambient_particles", ambient_particles)
	config.set_value("accessibility", "ui_scale_index",
			ui_scale_index)
	config.set_value("accessibility", "high_contrast_numbers",
			high_contrast_numbers)
	for action: StringName in REBINDABLE_ACTIONS:
		config.set_value("controls", String(action),
				bindings.get(action, []))
	config.save(SETTINGS_PATH)
	settings_changed.emit()


func apply_bindings() -> void:
	for action: StringName in REBINDABLE_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var keys: Array = bindings.get(action, [])
		for value: Variant in keys:
			var event: InputEventKey = InputEventKey.new()
			event.physical_keycode = int(value) as Key
			InputMap.action_add_event(action, event)


func rebind_action(action: StringName, keycode: int) -> void:
	if keycode <= 0 or not REBINDABLE_ACTIONS.has(action):
		return
	# Una tecla, una acción reasignable: se retira de las demás
	# para que cámara/pausa no se disparen a la vez.
	for other: StringName in REBINDABLE_ACTIONS:
		var keys: Array = (bindings.get(other, []) as Array).duplicate()
		keys.erase(keycode)
		bindings[other] = keys
	bindings[action] = [keycode]
	apply_bindings()
	save_settings()


func reset_bindings() -> void:
	bindings = DEFAULT_BINDINGS.duplicate(true)
	apply_bindings()
	save_settings()


func binding_text(action: StringName) -> String:
	var names: Array[String] = []
	for value: Variant in bindings.get(action, []):
		names.append(OS.get_keycode_string(int(value) as Key))
	return " / ".join(names) if not names.is_empty() else "Sin tecla"
