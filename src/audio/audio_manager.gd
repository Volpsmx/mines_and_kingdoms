extends Node
## AudioManager — música por estado, ambiente y efectos (autoload).
## Fase 6. Solo presentación: escucha intenciones/hechos de la
## escena y mezcla buses independientes. Nunca decide reglas.
## Archivos originales sintetizados en assets/audio/ (manifiesto
## docs/17-arte-audio-fase6.md); si falta una pieza, silencio en
## esa ranura y el juego sigue, sin errores en cascada.

const MUSIC_PATHS: Dictionary = {
	&"menu": "res://assets/audio/musica_menu.ogg",
	&"exploration": "res://assets/audio/musica_exploracion_construccion.ogg",
	&"combat": "res://assets/audio/musica_combate_oleada.ogg",
	&"dungeon": "res://assets/audio/musica_mazmorra.ogg",
	&"boss": "res://assets/audio/musica_jefe.ogg",
	&"victory": "res://assets/audio/musica_victoria.ogg",
	&"defeat": "res://assets/audio/musica_derrota.ogg",
}
const AMBIENCE_PATHS: Dictionary = {
	&"forest": "res://assets/audio/ambiente_bosque.ogg",
	&"water": "res://assets/audio/ambiente_agua.ogg",
	&"dark_wind": "res://assets/audio/ambiente_viento_oscuro.ogg",
	&"dungeon": "res://assets/audio/ambiente_pantano.ogg",
}
const SFX_PATHS: Dictionary = {
	&"ui_hover": "res://assets/audio/sfx_ui_hover.ogg",
	&"ui_click": "res://assets/audio/sfx_ui_click.ogg",
	&"ui_back": "res://assets/audio/sfx_ui_back.ogg",
	&"build": "res://assets/audio/sfx_construir.ogg",
	&"building_complete": "res://assets/audio/sfx_completar_edificio.ogg",
	&"gather": "res://assets/audio/sfx_recolectar.ogg",
	&"reveal": "res://assets/audio/sfx_revelar.ogg",
	&"flag": "res://assets/audio/sfx_bandera.ogg",
	&"ambush": "res://assets/audio/sfx_emboscada.ogg",
	&"attack_melee": "res://assets/audio/sfx_ataque_cuerpo.ogg",
	&"attack_bow": "res://assets/audio/sfx_ataque_arco.ogg",
	&"attack_magic": "res://assets/audio/sfx_ataque_magia.ogg",
	&"impact": "res://assets/audio/sfx_impacto.ogg",
	&"unit_death": "res://assets/audio/sfx_muerte_unidad.ogg",
	&"enemy_death": "res://assets/audio/sfx_muerte_enemigo.ogg",
	&"card": "res://assets/audio/sfx_carta.ogg",
	&"relic": "res://assets/audio/sfx_reliquia.ogg",
	&"level_up": "res://assets/audio/sfx_nivel.ogg",
	&"wave_warning": "res://assets/audio/sfx_aviso_oleada.ogg",
	&"boss": "res://assets/audio/sfx_jefe.ogg",
	&"creature": "res://assets/audio/sfx_criatura.ogg",
	&"trap": "res://assets/audio/sfx_trampa.ogg",
	&"chest": "res://assets/audio/sfx_cofre.ogg",
	&"order": "res://assets/audio/sfx_ui_click.ogg",
	&"ui_confirm": "res://assets/audio/sfx_ui_click.ogg",
	&"error": "res://assets/audio/sfx_ui_back.ogg",
	&"victory_sting": "res://assets/audio/sfx_victoria_sting.ogg",
	&"defeat_sting": "res://assets/audio/sfx_derrota_sting.ogg",
}
const SFX_POOL_SIZE: int = 24
const MUSIC_FADE_SECONDS: float = 1.6

var _streams: Dictionary = {}
var _music_players: Array[AudioStreamPlayer] = []
var _active_music: int = 0
var _music_state: StringName = &""
var _music_fade: float = 1.0
var _ambience_player: AudioStreamPlayer
var _ambience_state: StringName = &""
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _last_played_msec: Dictionary = {}
var _duck_db: float = 0.0
var _duck_until_msec: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_load_streams()
	for i: int in range(2):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = &"Music"
		player.volume_db = -60.0
		add_child(player)
		_music_players.append(player)
	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.bus = &"Ambience"
	_ambience_player.volume_db = -60.0
	add_child(_ambience_player)
	for i: int in range(SFX_POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_sfx_players.append(player)
	apply_volumes()
	if not GameState.settings_changed.is_connected(apply_volumes):
		GameState.settings_changed.connect(apply_volumes)


func _process(delta: float) -> void:
	if _music_fade < 1.0:
		_music_fade = minf(1.0, _music_fade
				+ delta / MUSIC_FADE_SECONDS)
		_apply_music_fade()
	if _duck_db < 0.0 and Time.get_ticks_msec() >= _duck_until_msec:
		_duck_db = move_toward(_duck_db, 0.0, delta * 7.0)
		_apply_music_fade()
	if _ambience_player != null and _ambience_player.playing:
		var target: float = -13.0
		_ambience_player.volume_db = move_toward(
				_ambience_player.volume_db, target, delta * 18.0)


func _ensure_buses() -> void:
	for bus_name: StringName in [&"Music", &"SFX", &"Ambience", &"UI"]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		var index: int = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")


func _load_streams() -> void:
	_streams.clear()
	for table: Dictionary in [MUSIC_PATHS, AMBIENCE_PATHS, SFX_PATHS]:
		for key: StringName in table:
			var path: String = String(table[key])
			if not ResourceLoader.exists(path):
				continue
			var resource: Resource = load(path)
			if resource is AudioStream:
				_streams[path] = resource


func _stream_for(table: Dictionary, key: StringName) -> AudioStream:
	var path: String = String(table.get(key, ""))
	return _streams.get(path, null) as AudioStream


func apply_volumes() -> void:
	_set_bus_volume(&"Music", GameState.music_volume)
	_set_bus_volume(&"SFX", GameState.sfx_volume)
	_set_bus_volume(&"Ambience", GameState.ambience_volume)
	_set_bus_volume(&"UI", GameState.ui_volume)
	var master: int = AudioServer.get_bus_index(&"Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, GameState.muted)


func _set_bus_volume(bus_name: StringName, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index,
			-60.0 if linear <= 0.001 else linear_to_db(linear))
	AudioServer.set_bus_mute(index, linear <= 0.001)


func set_music_state(state: StringName, force: bool = false) -> void:
	if state == _music_state and not force:
		return
	var stream: AudioStream = _stream_for(MUSIC_PATHS, state)
	_music_state = state
	if stream == null:
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	var next_index: int = 1 - _active_music
	var next_player: AudioStreamPlayer = _music_players[next_index]
	next_player.stream = stream
	next_player.volume_db = -60.0
	next_player.play()
	_active_music = next_index
	_music_fade = 0.0
	_apply_music_fade()


func _apply_music_fade() -> void:
	if _music_players.size() < 2:
		return
	var active: AudioStreamPlayer = _music_players[_active_music]
	var previous: AudioStreamPlayer = _music_players[1 - _active_music]
	var fade_in: float = sin(_music_fade * PI * 0.5)
	var fade_out: float = cos(_music_fade * PI * 0.5)
	active.volume_db = _linear_db(fade_in) + _duck_db
	previous.volume_db = _linear_db(fade_out) + _duck_db
	if _music_fade >= 1.0 and previous.playing:
		previous.stop()


func _linear_db(linear: float) -> float:
	return -60.0 if linear <= 0.001 else linear_to_db(linear)


func set_ambience(state: StringName) -> void:
	if state == _ambience_state:
		return
	_ambience_state = state
	var stream: AudioStream = _stream_for(AMBIENCE_PATHS, state)
	if stream == null:
		_ambience_player.stop()
		return
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_ambience_player.stream = stream
	_ambience_player.volume_db = -34.0
	_ambience_player.play()


func duck_music(amount_db: float = -7.0,
		seconds: float = 2.4) -> void:
	_duck_db = minf(_duck_db, amount_db)
	_duck_until_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	_apply_music_fade()


func play_sfx(key: StringName, volume_db: float = 0.0,
		pitch_variation: float = 0.05) -> void:
	_play(key, &"SFX", volume_db, pitch_variation)


func play_ui(key: StringName = &"ui_click") -> void:
	_play(key, &"UI", -2.0, 0.025)


func _play(key: StringName, bus_name: StringName,
		volume_db: float, pitch_variation: float) -> void:
	var stream: AudioStream = _stream_for(SFX_PATHS, key)
	if stream == null or _sfx_players.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var cooldown: int = 90 if key == &"ui_hover" else 45
	if now - int(_last_played_msec.get(key, -10000)) < cooldown:
		return
	_last_played_msec[key] = now
	var player: AudioStreamPlayer = _next_sfx_player()
	player.stream = stream
	player.bus = bus_name
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(
			-pitch_variation, pitch_variation)
	player.play()


func _next_sfx_player() -> AudioStreamPlayer:
	for offset: int in range(_sfx_players.size()):
		var index: int = (_sfx_cursor + offset) % _sfx_players.size()
		if not _sfx_players[index].playing:
			_sfx_cursor = (index + 1) % _sfx_players.size()
			return _sfx_players[index]
	var player: AudioStreamPlayer = _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	return player


## Conecta hover/click a botones presentes y futuros de un árbol
## de UI sin duplicar conexiones. Los botones deshabilitados no
## suenan al pulsar; el hover es muy discreto y con cooldown.
func register_ui_tree(root: Node) -> void:
	_register_ui_node(root)
	if not root.child_entered_tree.is_connected(_register_ui_node):
		root.child_entered_tree.connect(_register_ui_node)


func _register_ui_node(node: Node) -> void:
	if node is Button:
		var button: Button = node as Button
		if not button.has_meta("fase6_audio_hooked"):
			button.set_meta("fase6_audio_hooked", true)
			button.mouse_entered.connect(func() -> void:
				if not button.disabled:
					play_ui(&"ui_hover"))
			button.pressed.connect(func() -> void:
				if not button.disabled:
					play_ui(&"ui_click"))
	for child: Node in node.get_children():
		_register_ui_node(child)
