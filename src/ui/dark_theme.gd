class_name DarkTheme
extends RefCounted
## Lenguaje visual único de Fase 6: piedra casi negra, madera
## quemada, latón viejo, hueso y rojo sangre. Nada de plantilla
## clara ni botones genéricos: cada pantalla y el HUD comparten
## estos estilos, tipografía y estados.

const BONE: Color = Color(0.90, 0.85, 0.73)
const BONE_DIM: Color = Color(0.66, 0.61, 0.51)
const GOLD: Color = Color(0.84, 0.64, 0.28)
const GOLD_BRIGHT: Color = Color(0.98, 0.82, 0.42)
const BLOOD: Color = Color(0.72, 0.16, 0.12)
const BLOOD_BRIGHT: Color = Color(0.92, 0.28, 0.18)
const EMBER: Color = Color(0.98, 0.56, 0.20)
const MOSS: Color = Color(0.48, 0.62, 0.36)
const CRYSTAL: Color = Color(0.62, 0.42, 0.96)
const PANEL: Color = Color(0.045, 0.040, 0.036, 0.96)
const PANEL_SOFT: Color = Color(0.075, 0.065, 0.052, 0.94)
const BORDER: Color = Color(0.42, 0.33, 0.20)
const BORDER_DARK: Color = Color(0.20, 0.16, 0.11)

static var _font_cache: Font
static var _title_font_cache: Font


static func font() -> Font:
	if _font_cache != null:
		return _font_cache
	_font_cache = _load_font(false)
	return _font_cache


static func title_font() -> Font:
	if _title_font_cache != null:
		return _title_font_cache
	_title_font_cache = _load_font(true)
	return _title_font_cache


static func _load_font(title: bool) -> Font:
	# Fuentes libres incluidas con licencia OFL. Rutas explícitas:
	# nada de búsqueda difusa que pueda elegir otra familia.
	var preferred: Array[String] = []
	if title:
		preferred.append("res://assets/fonts/NotoSerifDisplay-ExtraBold.ttf")
		preferred.append("res://assets/fonts/NotoSerifDisplay-Bold.ttf")
	else:
		preferred.append("res://assets/fonts/NotoSans-Regular.ttf")
		preferred.append("res://assets/fonts/NotoSans-Bold.ttf")
	for path: String in preferred:
		if ResourceLoader.exists(path):
			var resource: Resource = load(path)
			if resource is Font:
				return resource as Font
	var system_font: SystemFont = SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Cinzel", "IM Fell English", "EB Garamond", "Georgia",
		"DejaVu Serif", "Liberation Serif", "Noto Serif", "Serif",
	] if title else [
		"EB Garamond", "Georgia", "DejaVu Serif",
		"Liberation Serif", "Noto Serif", "Serif",
	])
	return system_font

static func panel_style(alpha: float = 0.96,
		border: Color = BORDER) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(PANEL.r, PANEL.g, PANEL.b, alpha)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(14.0)
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	return style


static func inset_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.023, 0.020, 0.92)
	style.border_color = BORDER_DARK
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(10.0)
	return style


static func style_button(button: Button, primary: bool = false) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", font())
	var states: Dictionary = {
		"normal": [
			Color(0.16, 0.075, 0.055, 0.98) if primary
					else Color(0.105, 0.088, 0.066, 0.97),
			GOLD if primary else BORDER],
		"hover": [Color(0.23, 0.12, 0.075, 0.99), GOLD_BRIGHT],
		"pressed": [Color(0.34, 0.10, 0.085, 0.99), GOLD_BRIGHT],
		"disabled": [Color(0.055, 0.050, 0.045, 0.94),
				Color(0.20, 0.17, 0.13)],
		"focus": [Color(0, 0, 0, 0), Color(0, 0, 0, 0)],
	}
	for state_name: String in states:
		var colors: Array = states[state_name]
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = colors[0]
		style.border_color = colors[1]
		style.set_border_width_all(2 if primary else 1)
		style.set_corner_radius_all(2)
		style.set_content_margin_all(9.0)
		style.shadow_color = Color(0, 0, 0, 0.45)
		style.shadow_size = 4
		style.shadow_offset = Vector2(0, 2)
		button.add_theme_stylebox_override(state_name, style)
	button.add_theme_color_override("font_color", BONE)
	button.add_theme_color_override("font_hover_color",
			Color(0.99, 0.94, 0.82))
	button.add_theme_color_override("font_pressed_color",
			Color(0.99, 0.90, 0.74))
	button.add_theme_color_override("font_disabled_color",
			Color(0.43, 0.40, 0.35))
	button.add_theme_color_override("icon_disabled_color",
			Color(0.45, 0.43, 0.40, 0.65))


static func style_label(label: Label, size: int = 16,
		color: Color = BONE, title: bool = false) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",
			title_font() if title else font())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color",
			Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)


static func make_label(parent: Control, text: String,
		size: int = 16, color: Color = BONE,
		title: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	# Una sola línea: recorte con elipsis para que un texto largo
	# no expulse su panel. OJO: esta combinación es incompatible
	# con autowrap (ver wrap_label).
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	style_label(label, size, color, title)
	parent.add_child(label)
	return label


## Etiqueta multilínea que envuelve texto. Causa raíz del bug de
## v1.0.0 (título del menú invisible en captura real): en Godot 4,
## un Label con autowrap + clip_text o con overrun de elipsis
## reporta tamaño mínimo (1, 1); el contenedor le asigna 1 px de
## alto y el texto queda recortado por completo. Verificado en
## motor real: autowrap solo -> alto correcto según el ancho
## asignado; autowrap+clip o autowrap+elipsis -> mínimo (1, 1).
## Todo texto que envuelva debe pasar por aquí, nunca asignar
## autowrap_mode directamente sobre un make_label/_make_label.
static func wrap_label(label: Label) -> Label:
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func make_button(parent: Control, text: String,
		on_pressed: Callable, primary: bool = false,
		min_height: float = 46.0) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, min_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 17)
	style_button(button, primary)
	button.pressed.connect(on_pressed)
	parent.add_child(button)
	return button


static func style_slider(slider: HSlider) -> void:
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(180, 40)
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.13, 0.09)
	track.border_color = BORDER_DARK
	track.set_border_width_all(1)
	track.set_corner_radius_all(2)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = BLOOD
	fill.border_color = GOLD
	fill.set_border_width_all(1)
	fill.set_corner_radius_all(2)
	fill.content_margin_top = 5
	fill.content_margin_bottom = 5
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill)


static func style_check(check: CheckBox) -> void:
	check.focus_mode = Control.FOCUS_NONE
	check.custom_minimum_size.y = 40
	check.add_theme_font_override("font", font())
	check.add_theme_font_size_override("font_size", 16)
	check.add_theme_color_override("font_color", BONE)
	check.add_theme_color_override("font_hover_color", GOLD_BRIGHT)
	check.add_theme_color_override("font_pressed_color", BONE)
	check.add_theme_color_override("font_disabled_color", BONE_DIM)


static func style_option(option: OptionButton) -> void:
	option.focus_mode = Control.FOCUS_NONE
	option.custom_minimum_size.y = 42
	option.add_theme_font_override("font", font())
	option.add_theme_font_size_override("font_size", 16)
	style_button(option)


static func style_line_edit(edit: LineEdit) -> void:
	edit.focus_mode = Control.FOCUS_ALL
	edit.custom_minimum_size.y = 42
	edit.add_theme_font_override("font", font())
	edit.add_theme_font_size_override("font_size", 17)
	edit.add_theme_color_override("font_color", BONE)
	edit.add_theme_color_override("font_placeholder_color", BONE_DIM)
	edit.add_theme_color_override("caret_color", GOLD_BRIGHT)
	edit.add_theme_stylebox_override("normal", inset_style())
	var focus: StyleBoxFlat = inset_style()
	focus.border_color = GOLD
	edit.add_theme_stylebox_override("focus", focus)


static func separator(parent: Control) -> HSeparator:
	var line: HSeparator = HSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.42, 0.33, 0.20, 0.75)
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	line.add_theme_stylebox_override("separator", style)
	parent.add_child(line)
	return line


## Panel pintado nine-patch para pantallas grandes; el HUD usa
## el StyleBoxFlat para no deformar esquinas en paneles bajos.
static func panel_style_textured(alpha: float = 0.97) -> StyleBox:
	var path: String = "res://assets/ui/panel_ui_oscuro.png"
	if ResourceLoader.exists(path):
		var resource: Resource = load(path)
		if resource is Texture2D:
			var style: StyleBoxTexture = StyleBoxTexture.new()
			style.texture = resource as Texture2D
			style.texture_margin_left = 56
			style.texture_margin_right = 56
			style.texture_margin_top = 56
			style.texture_margin_bottom = 56
			# Márgenes que respetan el marco dorado pintado
			# (su línea interior cae a ~28 px del borde): con
			# 24/22 la nota inferior del menú caía sobre la
			# línea del marco (captura real v1.0.0).
			style.content_margin_left = 32
			style.content_margin_right = 32
			style.content_margin_top = 38
			style.content_margin_bottom = 38
			style.modulate_color = Color(1, 1, 1, alpha)
			return style
	return panel_style(alpha, GOLD)


## Barra de scroll de latón oscuro; la gris por defecto del motor
## rompía el lenguaje visual en Opciones (captura real v1.0.0).
static func style_scroll(scroll: ScrollContainer) -> void:
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.045, 0.04, 0.85)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	var grabber: StyleBoxFlat = StyleBoxFlat.new()
	grabber.bg_color = Color(0.42, 0.33, 0.20, 0.95)
	grabber.border_color = GOLD
	grabber.set_border_width_all(1)
	grabber.set_corner_radius_all(3)
	var grabber_hover: StyleBoxFlat = grabber.duplicate() as StyleBoxFlat
	grabber_hover.bg_color = Color(0.60, 0.46, 0.24, 0.98)
	bar.add_theme_stylebox_override("scroll", track)
	bar.add_theme_stylebox_override("grabber", grabber)
	bar.add_theme_stylebox_override("grabber_highlight", grabber_hover)
	bar.add_theme_stylebox_override("grabber_pressed", grabber_hover)
