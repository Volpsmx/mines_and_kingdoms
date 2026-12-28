class_name GameScreens
extends CanvasLayer
## Pantallas completas de Fase 6 + guardado de Fase 7: menú
## principal, nueva partida, cargar/guardar en ranuras con
## confirmación, opciones (con accesibilidad), créditos, pausa,
## victoria/derrota, banners y transiciones. Solo emite
## intenciones; game.gd decide estado y habla con SaveManager.
## Continuar carga el autoguardado real si existe.

signal new_game_requested(difficulty_index: int, seed_value: int)
signal continue_requested
signal resume_requested
signal main_menu_requested
signal quit_requested
signal save_panel_requested(return_to: StringName)
signal save_slot_requested(slot: int)
signal load_slot_requested(slot: int)
signal delete_slot_requested(slot: int)
## Fase 8: campaña.
signal campaign_map_requested
signal campaign_level_requested(level_id: StringName)
signal campaign_next_requested
signal campaign_retry_requested

const MENU_BACKGROUNDS: Array[String] = [
	"res://assets/ui/fondo_menu_principal.webp",
]
const VICTORY_BACKGROUNDS: Array[String] = [
	"res://assets/ui/fondo_victoria.webp",
]
const DEFEAT_BACKGROUNDS: Array[String] = [
	"res://assets/ui/fondo_derrota.webp",
]
const CAMPAIGN_BACKGROUNDS: Array[String] = [
	"res://assets/ui/fondo_mapa_campana.webp",
]
const EMBLEMS: Array[String] = [
	"res://assets/ui/emblema_mines_and_kingdoms.webp",
]
const DIFFICULTY_TEXT: Array[String] = [
	"Pequeña 24×18 · oleadas al 80 %",
	"Estándar 40×30 · oleadas al 100 %",
	"Grande 64×48 · oleadas al 130 %",
]
const ACTION_LABELS: Dictionary = {
	&"camera_left": "Cámara izquierda",
	&"camera_right": "Cámara derecha",
	&"camera_up": "Cámara arriba",
	&"camera_down": "Cámara abajo",
	&"pause_game": "Pausa",
}

var _menu: Control
var _new_game_panel: Control
var _options_panel: Control
var _credits_panel: Control
var _pause_panel: Control
var _end_panel: Control
var _save_panel: Control
var _save_rows: Array[Dictionary] = []
var _save_return_to: StringName = &"menu"
var _save_can_save: bool = false
var _pending_confirm: String = ""
var _ui_scale_option: OptionButton
var _contrast_check: CheckBox
var _continue_button: Button
var _difficulty_option: OptionButton
var _difficulty_label: Label
var _seed_edit: LineEdit
var _options_return_to: StringName = &"menu"
var _sliders: Dictionary = {}
var _slider_values: Dictionary = {}
var _mute_check: CheckBox
var _speed_option: OptionButton
var _quality_option: OptionButton
var _shake_check: CheckBox
var _floating_check: CheckBox
var _ambient_check: CheckBox
var _binding_buttons: Dictionary = {}
var _rebind_action: StringName = &""
var _end_background: TextureRect
var _end_title: Label
var _end_subtitle: Label
var _end_stats: Label
var _banner: PanelContainer
var _banner_title: Label
var _banner_subtitle: Label
var _banner_tween: Tween
var _fade: ColorRect
var _fade_tween: Tween
var _responsive_panels: Array[Control] = []
var _campaign_panel: Control
var _campaign_detail: Label
var _campaign_start_button: Button
var _campaign_buttons: Dictionary = {}
var _campaign_selected: StringName = &""
var _campaign_info: Array = []
var _end_new_game_button: Button
var _end_next_button: Button
var _end_retry_button: Button
var _end_campaign_button: Button


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	_build_new_game()
	_build_options()
	_build_credits()
	_build_pause()
	_build_save_panel()
	_build_campaign()
	_build_end()
	_build_banner_and_fade()
	get_viewport().size_changed.connect(_apply_responsive)
	_apply_responsive()
	# Tras el primer layout los anchos ya están asignados y las
	# alturas de texto envuelto son reales: recalcular una vez.
	call_deferred("_apply_responsive")
	hide_all()


func _input(event: InputEvent) -> void:
	if _rebind_action == &"":
		return
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var keycode: int = key_event.physical_keycode
			if keycode == 0:
				keycode = key_event.keycode
			if keycode != KEY_ESCAPE:
				GameState.rebind_action(_rebind_action, keycode)
			_rebind_action = &""
			_refresh_options()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			_rebind_action = &""
			_refresh_options()
			get_viewport().set_input_as_handled()


func hide_all() -> void:
	for panel: Control in [_menu, _new_game_panel, _options_panel,
			_credits_panel, _pause_panel, _end_panel, _save_panel,
			_campaign_panel]:
		if panel != null:
			panel.visible = false


func is_blocking() -> bool:
	return (_menu != null and _menu.visible) \
			or (_new_game_panel != null and _new_game_panel.visible) \
			or (_credits_panel != null and _credits_panel.visible) \
			or (_pause_panel != null and _pause_panel.visible) \
			or (_end_panel != null and _end_panel.visible) \
			or (_options_panel != null and _options_panel.visible) \
			or (_save_panel != null and _save_panel.visible) \
			or (_campaign_panel != null and _campaign_panel.visible)


func show_menu(continue_available: bool) -> void:
	hide_all()
	_continue_button.disabled = not continue_available
	_continue_button.tooltip_text = \
			"Reanuda el autoguardado o la partida en memoria." \
			if continue_available else \
			"Sin autoguardado ni partida en curso."
	_menu.visible = true


func show_pause() -> void:
	hide_all()
	_pause_panel.visible = true
	call_deferred("_apply_responsive")


func show_end(victory: bool, stats: Dictionary) -> void:
	hide_all()
	_end_background.texture = _first_texture(
			VICTORY_BACKGROUNDS if victory else DEFEAT_BACKGROUNDS)
	_end_title.text = "EL REINO RESISTE" if victory \
			else "LA NIEBLA SE LO TRAGA"
	_end_title.add_theme_color_override("font_color",
			DarkTheme.GOLD_BRIGHT if victory
			else DarkTheme.BLOOD_BRIGHT)
	_end_subtitle.text = String(stats.get("subtitle",
			"Región asegurada." if victory
			else "El asentamiento ha caído."))
	_end_stats.text = _stats_text(stats)
	_end_new_game_button.visible = true
	_end_next_button.visible = false
	_end_retry_button.visible = false
	_end_campaign_button.visible = false
	_end_panel.visible = true


## Fin de nivel de campaña: mismo panel, botones de progresión.
func show_campaign_end(victory: bool, stats: Dictionary,
		has_next: bool, campaign_completed: bool) -> void:
	hide_all()
	_end_background.texture = _first_texture(
			VICTORY_BACKGROUNDS if victory else DEFEAT_BACKGROUNDS)
	if campaign_completed and victory:
		_end_title.text = "LA CORONA HA CAÍDO"
	elif victory:
		_end_title.text = "REGIÓN ASEGURADA"
	else:
		_end_title.text = "LA REGIÓN SE PIERDE"
	_end_title.add_theme_color_override("font_color",
			DarkTheme.GOLD_BRIGHT if victory
			else DarkTheme.BLOOD_BRIGHT)
	_end_subtitle.text = String(stats.get("subtitle", ""))
	_end_stats.text = _stats_text(stats)
	_end_new_game_button.visible = false
	_end_next_button.visible = victory and has_next
	_end_retry_button.visible = not victory
	_end_campaign_button.visible = true
	_end_panel.visible = true


## Mapa de campaña: levels_info lo construye game.gd desde el
## catálogo y el progreso guardado (objetivos/modificadores reales).
func show_campaign(levels_info: Array) -> void:
	hide_all()
	_campaign_info = levels_info
	var selected_found: bool = false
	for info: Dictionary in levels_info:
		var level_id: StringName = StringName(info["id"])
		var button: Button = _campaign_buttons.get(level_id)
		if button == null:
			continue
		var mark: String = "✓ " if bool(info["completed"]) \
				else ("◆ " if bool(info["unlocked"]) else "🔒 ")
		button.text = "%s%s — %s" % [mark, String(info["name"]),
				String(info["biome_label"])]
		button.disabled = not bool(info["unlocked"])
		button.tooltip_text = String(info["detail"])
		if bool(info["unlocked"]) and not bool(info["completed"]) \
				and not selected_found:
			_campaign_selected = level_id
			selected_found = true
	if not selected_found and not levels_info.is_empty():
		_campaign_selected = StringName(levels_info[0]["id"])
	_refresh_campaign_detail()
	_campaign_panel.visible = true


func _refresh_campaign_detail() -> void:
	for info: Dictionary in _campaign_info:
		if StringName(info["id"]) == _campaign_selected:
			_campaign_detail.text = String(info["detail"])
			_campaign_start_button.disabled = \
					not bool(info["unlocked"])
			_campaign_start_button.text = \
					"Repetir región" if bool(info["completed"]) \
					else "Fundar en esta región"
			return
	_campaign_detail.text = ""
	_campaign_start_button.disabled = true


func show_banner(title: String, subtitle: String = "",
		color: Color = DarkTheme.GOLD_BRIGHT,
		seconds: float = 2.8) -> void:
	_banner_title.text = title
	_banner_title.add_theme_color_override("font_color", color)
	_banner_subtitle.text = subtitle
	_banner_subtitle.visible = subtitle != ""
	_banner.visible = true
	_banner.modulate = Color(1, 1, 1, 0)
	_banner.scale = Vector2(0.96, 0.96)
	_banner.pivot_offset = _banner.size * 0.5
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.28)
	_banner_tween.tween_property(_banner, "scale",
			Vector2.ONE, 0.38).set_trans(Tween.TRANS_BACK) \
			.set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_interval(maxf(0.4, seconds - 0.7))
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.42)
	_banner_tween.tween_callback(func() -> void:
			_banner.visible = false)


func fade_transition(midpoint: Callable) -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade.visible = true
	_fade.color = Color(0.01, 0.01, 0.015, 0)
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 0.92, 0.28)
	_fade_tween.tween_callback(midpoint)
	_fade_tween.tween_interval(0.08)
	_fade_tween.tween_property(_fade, "color:a", 0.0, 0.42)
	_fade_tween.tween_callback(func() -> void:
			_fade.visible = false)


func _stats_text(stats: Dictionary) -> String:
	var lines: Array[String] = []
	var rows: Array = [
		["Tiempo de reinado", "time_text"],
		["Dificultad", "difficulty_text"],
		["Semilla", "seed"],
		["Oleadas superadas", "waves_cleared"],
		["Campamentos limpiados", "camps_cleared"],
		["Mazmorras limpiadas", "dungeons_cleared"],
		["Reliquias", "relics"],
		["Renombre", "renown"],
		["Nivel del reino", "kingdom_level"],
		["Enemigos caídos", "enemies_killed"],
		["Unidades perdidas", "units_lost"],
		["Trabajadores perdidos", "workers_lost"],
		["Criaturas cazadas", "creatures_hunted"],
		["Edificios en pie", "buildings_standing"],
		["Recursos en almacén", "resources_total"],
	]
	for row: Array in rows:
		if stats.has(row[1]):
			lines.append("%s:  %s" % [String(row[0]),
					String(stats[row[1]])])
	return "\n".join(lines)


func _first_texture(paths: Array[String]) -> Texture2D:
	for path: String in paths:
		if ResourceLoader.exists(path):
			var resource: Resource = load(path)
			if resource is Texture2D:
				return resource as Texture2D
	return null


func _overlay(with_background: Array[String] = []) -> Control:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	add_child(root)
	var background: TextureRect = TextureRect.new()
	background.texture = _first_texture(with_background)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.008, 0.010, 0.012,
			0.42 if background.texture != null else 0.88)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	return root


func _center_panel(root: Control, width: float = 560.0) -> VBoxContainer:
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel",
			DarkTheme.panel_style_textured(0.97))
	center.add_child(panel)
	panel.set_meta("desired_width", width)
	_responsive_panels.append(panel)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.focus_mode = Control.FOCUS_NONE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(width - 64.0, 0)
	DarkTheme.style_scroll(scroll)
	panel.add_child(scroll)
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	return column


func _title(parent: Control, text: String, size: int = 34,
		color: Color = DarkTheme.BONE) -> Label:
	var label: Label = DarkTheme.make_label(parent, text, size,
			color, true)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.wrap_label(label)
	return label


func _build_menu() -> void:
	_menu = _overlay(MENU_BACKGROUNDS)
	# Sombra izquierda en degradado, no rectángulo: en v1.0.0 el
	# ColorRect al 58 % dejaba un corte vertical duro a mitad de
	# pantalla y tapaba media escena. El degradado oscurece tras
	# el panel y se desvanece hacia el castillo; el panel es casi
	# opaco, así que la legibilidad no depende de esta sombra.
	var left_shade: TextureRect = TextureRect.new()
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, Color(0.01, 0.01, 0.012, 0.62))
	gradient.set_color(1, Color(0.01, 0.01, 0.012, 0.0))
	var gradient_texture: GradientTexture2D = GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.fill_from = Vector2(0.0, 0.5)
	gradient_texture.fill_to = Vector2(1.0, 0.5)
	left_shade.texture = gradient_texture
	left_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	left_shade.stretch_mode = TextureRect.STRETCH_SCALE
	left_shade.anchor_right = 0.58
	left_shade.anchor_bottom = 1.0
	left_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(left_shade)
	var panel: PanelContainer = PanelContainer.new()
	panel.anchor_left = 0.045
	panel.anchor_top = 0.5
	panel.anchor_right = 0.045
	panel.anchor_bottom = 0.5
	panel.offset_right = 430
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel",
			DarkTheme.panel_style_textured(0.94))
	_menu.add_child(panel)
	panel.set_meta("desired_width", 430.0)
	_responsive_panels.append(panel)
	# Presupuesto vertical para 720 px (v1.0.0 desbordaba: título y
	# subtítulo colapsados a 1 px ocultaban ~170 px reales):
	# márgenes 76 + emblema 48 + título 2 líneas + subtítulo +
	# separador + 7 botones de 44 + nota + separaciones de 6.
	# Total medido en captura real: ver CHANGELOG 1.0.1.
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var emblem: TextureRect = TextureRect.new()
	emblem.texture = _first_texture(EMBLEMS)
	emblem.custom_minimum_size = Vector2(0, 48)
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.visible = emblem.texture != null
	column.add_child(emblem)
	var title: Label = _title(column, "MINES &\nKINGDOMS", 42,
			DarkTheme.GOLD_BRIGHT)
	title.add_theme_constant_override("line_spacing", -10)
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color",
			Color(0.05, 0.03, 0.01, 0.9))
	var subtitle: Label = DarkTheme.make_label(column,
			"Buscaminas, reino y niebla. Cada número dice la verdad; "
			+ "cada peligro cobra su precio.", 15, DarkTheme.BONE_DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.wrap_label(subtitle)
	DarkTheme.separator(column)
	_continue_button = DarkTheme.make_button(column, "Continuar",
			func() -> void: continue_requested.emit(), true, 44)
	DarkTheme.make_button(column, "Campaña",
			func() -> void: campaign_map_requested.emit(), true, 44)
	DarkTheme.make_button(column, "Partida libre",
			_show_new_game, false, 44)
	DarkTheme.make_button(column, "Cargar partida",
			func() -> void: save_panel_requested.emit(&"menu"),
			false, 44)
	DarkTheme.make_button(column, "Opciones",
			func() -> void: _show_options(&"menu"), false, 44)
	DarkTheme.make_button(column, "Créditos",
			_show_credits, false, 44)
	DarkTheme.make_button(column, "Salir",
			func() -> void: quit_requested.emit(), false, 44)
	var note: Label = DarkTheme.make_label(column,
			"Campaña, tutorial y la Corona de Ceniza", 13,
			DarkTheme.BONE_DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _show_credits() -> void:
	_credits_panel.visible = true
	# Recalcular tras mostrar: oculto, el ancho aún no está
	# asignado y la altura mínima del texto envuelto sale absurda.
	call_deferred("_apply_responsive")


func _show_new_game() -> void:
	call_deferred("_apply_responsive")
	_difficulty_option.selected = GameState.difficulty_index
	_seed_edit.text = str(GameState.seed_value)
	_update_difficulty_label(GameState.difficulty_index)
	_new_game_panel.visible = true


func _build_new_game() -> void:
	_new_game_panel = _overlay()
	var column: VBoxContainer = _center_panel(_new_game_panel, 560)
	_title(column, "NUEVO REINO", 36, DarkTheme.GOLD_BRIGHT)
	var intro: Label = DarkTheme.make_label(column,
			"Elige el tamaño de la región y la semilla del mundo. "
			+ "La misma semilla reproduce el mismo reino.", 16,
			DarkTheme.BONE_DIM)
	DarkTheme.wrap_label(intro)
	DarkTheme.make_label(column, "Dificultad", 16, DarkTheme.GOLD)
	_difficulty_option = OptionButton.new()
	for text: String in DIFFICULTY_TEXT:
		_difficulty_option.add_item(text)
	DarkTheme.style_option(_difficulty_option)
	_difficulty_option.item_selected.connect(
			_update_difficulty_label)
	column.add_child(_difficulty_option)
	_difficulty_label = DarkTheme.make_label(column, "", 15,
			DarkTheme.BONE_DIM)
	DarkTheme.wrap_label(_difficulty_label)
	DarkTheme.make_label(column, "Semilla", 16, DarkTheme.GOLD)
	var seed_row: HBoxContainer = HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	column.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "Ej. 20261223"
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DarkTheme.style_line_edit(_seed_edit)
	seed_row.add_child(_seed_edit)
	var random_button: Button = DarkTheme.make_button(seed_row,
			"Al azar", func() -> void:
				_seed_edit.text = str(
						int(Time.get_ticks_msec() & 0x7FFFFFFF)
						^ randi()), false, 42)
	random_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	random_button.custom_minimum_size.x = 112
	DarkTheme.separator(column)
	DarkTheme.make_button(column, "Fundar el reino",
			_start_new_game, true, 54)
	DarkTheme.make_button(column, "Volver",
			func() -> void: _new_game_panel.visible = false,
			false, 48)


func _update_difficulty_label(index: int) -> void:
	var descriptions: Array[String] = [
		"Región corta para aprender el ritmo: revelar, construir, "
				+ "cazar y defender sin que la niebla te coma.",
		"La partida completa: espacio para mazmorras, oleadas, "
				+ "cartas y un reino con murallas de verdad.",
		"Región enorme y oleadas duras. Para reinos pacientes "
				+ "y exploradores con ejército.",
	]
	_difficulty_label.text = descriptions[clampi(index, 0, 2)]


func _start_new_game() -> void:
	var seed_text: String = _seed_edit.text.strip_edges()
	var seed_value: int = GameState.seed_value
	if seed_text.is_valid_int():
		seed_value = int(seed_text)
	elif seed_text != "":
		seed_value = int(seed_text.hash() & 0x7FFFFFFF)
	_new_game_panel.visible = false
	new_game_requested.emit(_difficulty_option.selected, seed_value)


func _build_options() -> void:
	_options_panel = _overlay()
	var column: VBoxContainer = _center_panel(_options_panel, 640)
	_title(column, "OPCIONES", 36, DarkTheme.GOLD_BRIGHT)
	_title(column, "Audio", 20, DarkTheme.GOLD)
	_add_volume_row(column, &"music", "Música")
	_add_volume_row(column, &"sfx", "Efectos")
	_add_volume_row(column, &"ambience", "Ambiente")
	_add_volume_row(column, &"ui", "Interfaz")
	_mute_check = CheckBox.new()
	_mute_check.text = "Silenciar todo"
	DarkTheme.style_check(_mute_check)
	_mute_check.toggled.connect(func(enabled: bool) -> void:
			GameState.muted = enabled
			GameState.save_settings())
	column.add_child(_mute_check)
	DarkTheme.separator(column)
	_title(column, "Partida y presentación", 20, DarkTheme.GOLD)
	_speed_option = _add_option_row(column, "Velocidad de juego",
			["0,5× · contemplativa", "1× · normal",
			"2× · rápida", "3× · frenética"],
			func(index: int) -> void:
				GameState.game_speed_index = index
				GameState.save_settings())
	_quality_option = _add_option_row(column, "Calidad de efectos",
			["Baja · mínimo coste", "Media · equilibrada",
			"Alta · todo el humo"],
			func(index: int) -> void:
				GameState.quality = index
				GameState.save_settings())
	_shake_check = _add_check(column, "Sacudida de pantalla",
			func(enabled: bool) -> void:
				GameState.screen_shake = enabled
				GameState.save_settings())
	_floating_check = _add_check(column, "Daño flotante",
			func(enabled: bool) -> void:
				GameState.floating_damage = enabled
				GameState.save_settings())
	_ambient_check = _add_check(column, "Partículas ambientales",
			func(enabled: bool) -> void:
				GameState.ambient_particles = enabled
				GameState.save_settings())
	DarkTheme.separator(column)
	_title(column, "Accesibilidad", 20, DarkTheme.GOLD)
	_ui_scale_option = _add_option_row(column, "Escala de interfaz",
			["85 % · compacta", "100 % · normal",
			"115 % · grande", "130 % · muy grande"],
			func(index: int) -> void:
				GameState.ui_scale_index = index
				GameState.save_settings())
	_contrast_check = _add_check(column,
			"Números con contraste alto",
			func(enabled: bool) -> void:
				GameState.high_contrast_numbers = enabled
				GameState.save_settings())
	DarkTheme.separator(column)
	_title(column, "Controles reasignables", 20, DarkTheme.GOLD)
	var hint: Label = DarkTheme.make_label(column,
			"Pulsa una acción y luego la tecla nueva. Clic derecho "
			+ "o Esc cancela la captura.", 14, DarkTheme.BONE_DIM)
	DarkTheme.wrap_label(hint)
	for action: StringName in GameState.REBINDABLE_ACTIONS:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		var label: Label = DarkTheme.make_label(row,
				String(ACTION_LABELS[action]), 16)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var button: Button = DarkTheme.make_button(row, "—",
				_begin_rebind.bind(action), false, 42)
		button.custom_minimum_size.x = 190
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		_binding_buttons[action] = button
	DarkTheme.make_button(column, "Restaurar controles",
			func() -> void:
				GameState.reset_bindings()
				_refresh_options(), false, 46)
	DarkTheme.make_button(column, "Volver", _close_options,
			true, 50)


func _add_volume_row(parent: Control, key: StringName,
		label_text: String) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label: Label = DarkTheme.make_label(row, label_text, 16)
	label.custom_minimum_size.x = 120
	var slider: HSlider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DarkTheme.style_slider(slider)
	row.add_child(slider)
	var value: Label = DarkTheme.make_label(row, "0 %", 15,
			DarkTheme.GOLD)
	value.custom_minimum_size.x = 52
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sliders[key] = slider
	_slider_values[key] = value
	slider.value_changed.connect(_on_volume_changed.bind(key))


func _on_volume_changed(value: float, key: StringName) -> void:
	match key:
		&"music":
			GameState.music_volume = value
		&"sfx":
			GameState.sfx_volume = value
		&"ambience":
			GameState.ambience_volume = value
		&"ui":
			GameState.ui_volume = value
	(_slider_values[key] as Label).text = "%d %%" % int(round(
			value * 100.0))
	GameState.save_settings()


func _add_option_row(parent: Control, label_text: String,
		items: Array[String], on_selected: Callable) -> OptionButton:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label: Label = DarkTheme.make_label(row, label_text, 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var option: OptionButton = OptionButton.new()
	for item: String in items:
		option.add_item(item)
	option.custom_minimum_size.x = 250
	DarkTheme.style_option(option)
	option.item_selected.connect(on_selected)
	row.add_child(option)
	return option


func _add_check(parent: Control, text: String,
		on_toggled: Callable) -> CheckBox:
	var check: CheckBox = CheckBox.new()
	check.text = text
	DarkTheme.style_check(check)
	check.toggled.connect(on_toggled)
	parent.add_child(check)
	return check


func _begin_rebind(action: StringName) -> void:
	_rebind_action = action
	_refresh_options()


func _show_options(return_to: StringName) -> void:
	call_deferred("_apply_responsive")
	_options_return_to = return_to
	_refresh_options()
	_options_panel.visible = true


func show_options_from_pause() -> void:
	_show_options(&"pause")


func _close_options() -> void:
	_rebind_action = &""
	_options_panel.visible = false
	if _options_return_to == &"pause":
		_pause_panel.visible = true
	elif _options_return_to == &"menu":
		_menu.visible = true


func _refresh_options() -> void:
	var volumes: Dictionary = {
		&"music": GameState.music_volume,
		&"sfx": GameState.sfx_volume,
		&"ambience": GameState.ambience_volume,
		&"ui": GameState.ui_volume,
	}
	for key: StringName in volumes:
		var slider: HSlider = _sliders[key]
		slider.set_value_no_signal(float(volumes[key]))
		(_slider_values[key] as Label).text = "%d %%" % int(round(
				float(volumes[key]) * 100.0))
	_mute_check.set_pressed_no_signal(GameState.muted)
	_speed_option.selected = GameState.game_speed_index
	_quality_option.selected = GameState.quality
	_shake_check.set_pressed_no_signal(GameState.screen_shake)
	_floating_check.set_pressed_no_signal(GameState.floating_damage)
	_ambient_check.set_pressed_no_signal(GameState.ambient_particles)
	_ui_scale_option.selected = GameState.ui_scale_index
	_contrast_check.set_pressed_no_signal(
			GameState.high_contrast_numbers)
	for action: StringName in GameState.REBINDABLE_ACTIONS:
		var button: Button = _binding_buttons[action]
		button.text = "Pulsa una tecla…" if action == _rebind_action \
				else GameState.binding_text(action)


func _build_credits() -> void:
	_credits_panel = _overlay()
	var column: VBoxContainer = _center_panel(_credits_panel, 620)
	_title(column, "CRÉDITOS", 36, DarkTheme.GOLD_BRIGHT)
	var text: Label = DarkTheme.make_label(column,
			"MINES & KINGDOMS\n\n"
			+ "Dirección y mundo: Moontauk.\n"
			+ "Diseño, sistemas, arte dark, audio sintetizado e "
			+ "implementación: Muse, por fases aprobadas.\n\n"
			+ "Juego original: buscaminas estratégico, construcción, "
			+ "trabajadores, fauna cazable, ejército, mazmorras, "
			+ "cartas y reliquias. Sin recursos, nombres ni código "
			+ "de ninguna referencia.\n\n"
			+ "Motor: Godot 4.x · GDScript tipado.\n"
			+ "Música y efectos: síntesis original del proyecto.\n"
			+ "Tipografía: fuente libre incluida en assets/fonts "
			+ "cuando está presente; si no, serif del sistema.", 16)
	DarkTheme.wrap_label(text)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.make_button(column, "Volver",
			func() -> void: _credits_panel.visible = false,
			true, 50)


func _build_pause() -> void:
	_pause_panel = _overlay()
	var column: VBoxContainer = _center_panel(_pause_panel, 500)
	_title(column, "PAUSA", 42, DarkTheme.GOLD_BRIGHT)
	var subtitle: Label = DarkTheme.make_label(column,
			"La niebla espera. El reino, no tanto.", 15,
			DarkTheme.BONE_DIM)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.make_button(column, "Continuar",
			func() -> void: resume_requested.emit(), true, 54)
	DarkTheme.make_button(column, "Guardar / cargar",
			func() -> void: save_panel_requested.emit(&"pause"),
			false, 50)
	DarkTheme.make_button(column, "Nueva partida",
			_show_new_game, false, 50)
	DarkTheme.make_button(column, "Opciones",
			func() -> void:
				_pause_panel.visible = false
				_show_options(&"pause"), false, 50)
	DarkTheme.make_button(column, "Menú principal",
			func() -> void: main_menu_requested.emit(), false, 50)
	DarkTheme.make_button(column, "Salir",
			func() -> void: quit_requested.emit(), false, 50)


func _build_end() -> void:
	_end_panel = _overlay()
	# La textura se sustituye en show_end según victoria/derrota.
	_end_background = _end_panel.get_child(0) as TextureRect
	var column: VBoxContainer = _center_panel(_end_panel, 620)
	_end_title = _title(column, "", 42, DarkTheme.GOLD_BRIGHT)
	_end_subtitle = DarkTheme.make_label(column, "", 17,
			DarkTheme.BONE_DIM)
	_end_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.wrap_label(_end_subtitle)
	DarkTheme.separator(column)
	_end_stats = DarkTheme.make_label(column, "", 17)
	DarkTheme.wrap_label(_end_stats)
	DarkTheme.separator(column)
	_end_next_button = DarkTheme.make_button(column,
			"Siguiente región",
			func() -> void: campaign_next_requested.emit(), true, 54)
	_end_retry_button = DarkTheme.make_button(column,
			"Reintentar región",
			func() -> void: campaign_retry_requested.emit(), true, 54)
	_end_campaign_button = DarkTheme.make_button(column,
			"Mapa de campaña",
			func() -> void: campaign_map_requested.emit(), false, 50)
	_end_new_game_button = DarkTheme.make_button(column,
			"Nueva partida", _show_new_game, true, 54)
	DarkTheme.make_button(column, "Menú principal",
			func() -> void: main_menu_requested.emit(), false, 50)


func _build_campaign() -> void:
	_campaign_panel = _overlay(CAMPAIGN_BACKGROUNDS)
	var column: VBoxContainer = _center_panel(_campaign_panel, 760)
	_title(column, "CAMPAÑA", 40, DarkTheme.GOLD_BRIGHT)
	var intro: Label = DarkTheme.make_label(column,
			"De campamento pequeño a fortaleza: seis regiones en "
			+ "orden, reliquias y cartas que viajan contigo, y al "
			+ "final Vharok, la Corona de Ceniza.", 15,
			DarkTheme.BONE_DIM)
	DarkTheme.wrap_label(intro)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var icon: TextureRect = TextureRect.new()
	icon.texture = _first_texture(
			["res://assets/sprites/icono_region_campana.png"])
	icon.custom_minimum_size = Vector2(0, 72)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.visible = icon.texture != null
	column.add_child(icon)
	for level_id: StringName in CampaignCatalog.LEVEL_ORDER:
		var captured: StringName = level_id
		var button: Button = DarkTheme.make_button(column,
				String(CampaignCatalog.get_level(level_id)["name"]),
				func() -> void:
					_campaign_selected = captured
					_refresh_campaign_detail(), false, 46)
		_campaign_buttons[level_id] = button
	DarkTheme.separator(column)
	_campaign_detail = DarkTheme.make_label(column, "", 15)
	DarkTheme.wrap_label(_campaign_detail)
	_campaign_start_button = DarkTheme.make_button(column,
			"Fundar en esta región", func() -> void:
				if _campaign_selected != &"":
					campaign_level_requested.emit(
							_campaign_selected), true, 54)
	DarkTheme.make_button(column, "Volver al menú",
			func() -> void: main_menu_requested.emit(), false, 48)


func _build_banner_and_fade() -> void:
	_banner = PanelContainer.new()
	_banner.anchor_left = 0.5
	_banner.anchor_top = 0.12
	_banner.anchor_right = 0.5
	_banner.anchor_bottom = 0.12
	_banner.offset_left = -330
	_banner.offset_right = 330
	_banner.grow_vertical = Control.GROW_DIRECTION_END
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel",
			DarkTheme.panel_style_textured(0.94))
	_banner.visible = false
	add_child(_banner)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 2)
	_banner.add_child(column)
	_banner_title = _title(column, "", 34, DarkTheme.GOLD_BRIGHT)
	_banner_subtitle = DarkTheme.make_label(column, "", 16,
			DarkTheme.BONE_DIM)
	_banner_subtitle.horizontal_alignment = \
			HORIZONTAL_ALIGNMENT_CENTER
	DarkTheme.wrap_label(_banner_subtitle)
	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.01, 0.015, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	add_child(_fade)


func _apply_responsive() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	for panel: Control in _responsive_panels:
		if panel == null:
			continue
		var desired: float = float(panel.get_meta(
				"desired_width", 430.0))
		panel.custom_minimum_size.x = minf(desired,
				maxf(280.0, viewport_size.x - 24.0))
		# Los ScrollContainer internos no deben expulsar el panel
		# en ventanas bajas/móvil. En v1.0.0 el scroll pedía
		# min(680, alto-48) y con los márgenes del panel la
		# pantalla medía 716 px en una ventana de 720. Ahora el
		# panel completo (scroll + 76 de márgenes) deja al menos
		# 24 px arriba y abajo, y el scroll se ajusta al contenido
		# cuando este es más bajo que el tope (pausa, créditos).
		var max_scroll: float = minf(596.0,
				maxf(260.0, viewport_size.y - 124.0))
		for child: Node in panel.get_children():
			if child is ScrollContainer:
				var scroll: ScrollContainer = child as ScrollContainer
				var content_height: float = 0.0
				if scroll.get_child_count() > 0:
					var content: Control = scroll.get_child(0) \
							as Control
					if content != null:
						content_height = content \
								.get_combined_minimum_size().y
				scroll.custom_minimum_size.y = \
						minf(max_scroll, content_height) \
						if content_height > 1.0 else max_scroll
	if _banner != null:
		var half: float = minf(330.0,
				maxf(150.0, viewport_size.x * 0.5 - 12.0))
		_banner.offset_left = -half
		_banner.offset_right = half


# --- Fase 7: panel de guardar/cargar -------------------------------------
# game.gd aporta los metadatos de SaveManager.list_slots() y decide;
# aquí solo se muestran y se emiten intenciones. Sobrescribir y
# borrar piden confirmación con segundo clic en el mismo botón.

func show_save_panel(slots_info: Array, can_save: bool,
		return_to: StringName) -> void:
	_save_return_to = return_to
	_pending_confirm = ""
	refresh_save_panel(slots_info, can_save)
	_save_panel.visible = true


func refresh_save_panel(slots_info: Array, can_save: bool) -> void:
	_save_can_save = can_save
	_pending_confirm = ""
	for i: int in range(_save_rows.size()):
		var row: Dictionary = _save_rows[i]
		var info: Dictionary = slots_info[i] \
				if i < slots_info.size() else {}
		var slot: int = int(row["slot"])
		(row["label"] as Label).text = _slot_text(slot, info)
		var occupied: bool = not info.is_empty()
		var corrupt: bool = info.has("corrupt")
		(row["save"] as Button).disabled = not can_save \
				or slot == SaveManager.AUTOSAVE_SLOT
		(row["save"] as Button).text = "Sobrescribir" \
				if occupied else "Guardar"
		(row["load"] as Button).disabled = not occupied
		(row["load"] as Button).text = "Cargar copia" \
				if corrupt else "Cargar"
		(row["delete"] as Button).disabled = not occupied
		(row["delete"] as Button).text = "Borrar"


func _slot_text(slot: int, info: Dictionary) -> String:
	var title: String = "Autoguardado" \
			if slot == SaveManager.AUTOSAVE_SLOT \
			else "Ranura %d" % slot
	if info.is_empty():
		return title + "\nVacía"
	if info.has("corrupt"):
		return title + "\nArchivo dañado (%s). Cargar intentará " \
				% String(info["corrupt"]) + "la copia de seguridad."
	var difficulty_names: Array[String] = [
		"Pequeña", "Estándar", "Grande"]
	var seconds: int = int(info.get("play_seconds", 0))
	var date_text: String = Time.get_datetime_string_from_unix_time(
			int(info.get("saved_at_unix", 0)), true)
	var text: String = "%s · %s\n%s · semilla %s · %d:%02d · " % [
			title, date_text,
			difficulty_names[clampi(
					int(info.get("difficulty_index", 0)), 0, 2)],
			str(info.get("seed_value", "?")),
			seconds / 60, seconds % 60]
	text += "oleada %d · reino nivel %d" % [
			int(info.get("next_wave_index", 1)),
			int(info.get("kingdom_level", 1))]
	if bool(info.get("in_dungeon", false)):
		text += " · en mazmorra"
	if int(info.get("migrated_from", 0)) > 0:
		text += " · migrado de v%d" % int(info["migrated_from"])
	return text


func _build_save_panel() -> void:
	_save_panel = _overlay()
	var column: VBoxContainer = _center_panel(_save_panel, 680)
	_title(column, "GUARDAR / CARGAR", 36, DarkTheme.GOLD_BRIGHT)
	var hint: Label = DarkTheme.make_label(column,
			"El autoguardado se escribe cada minuto de juego y en "
			+ "eventos clave (oleada, mazmorra, jefe). Sobrescribir "
			+ "y borrar piden confirmación.", 15, DarkTheme.BONE_DIM)
	DarkTheme.wrap_label(hint)
	DarkTheme.separator(column)
	for slot: int in [1, 2, 3, SaveManager.AUTOSAVE_SLOT]:
		var row_box: VBoxContainer = VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 4)
		column.add_child(row_box)
		var label: Label = DarkTheme.make_label(row_box, "", 16)
		DarkTheme.wrap_label(label)
		var buttons: HBoxContainer = HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 8)
		row_box.add_child(buttons)
		var save_button: Button = DarkTheme.make_button(buttons,
				"Guardar", _on_save_button.bind(slot), false, 44)
		var load_button: Button = DarkTheme.make_button(buttons,
				"Cargar", func() -> void:
					load_slot_requested.emit(slot), true, 44)
		var delete_button: Button = DarkTheme.make_button(buttons,
				"Borrar", _on_delete_button.bind(slot), false, 44)
		for button: Button in [save_button, load_button,
				delete_button]:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_save_rows.append({"slot": slot, "label": label,
				"save": save_button, "load": load_button,
				"delete": delete_button})
		DarkTheme.separator(column)
	DarkTheme.make_button(column, "Volver", _close_save_panel,
			true, 50)


func _on_save_button(slot: int) -> void:
	var key: String = "save:%d" % slot
	var row: Dictionary = _save_rows[slot - 1] if slot >= 1 \
			else _save_rows[3]
	if (row["save"] as Button).text == "Sobrescribir" \
			and _pending_confirm != key:
		_pending_confirm = key
		(row["save"] as Button).text = "¿Seguro? Sobrescribir"
		return
	_pending_confirm = ""
	save_slot_requested.emit(slot)


func _on_delete_button(slot: int) -> void:
	var key: String = "delete:%d" % slot
	var row: Dictionary = _save_rows[slot - 1] if slot >= 1 \
			else _save_rows[3]
	if _pending_confirm != key:
		_pending_confirm = key
		(row["delete"] as Button).text = "¿Seguro? Borrar"
		return
	_pending_confirm = ""
	delete_slot_requested.emit(slot)


func _close_save_panel() -> void:
	_save_panel.visible = false
	_pending_confirm = ""
	if _save_return_to == &"pause":
		_pause_panel.visible = true
	elif _save_return_to == &"menu":
		_menu.visible = true
