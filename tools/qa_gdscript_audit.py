#!/usr/bin/env python3
"""Auditoría estática QA Fase 9 de MINES & KINGDOMS (GDScript).

Sin Godot en la máquina: análisis estático repetible sobre los .gd del
proyecto. Comprueba, sin ejecutar el motor:

 1. Referencias res:// en .gd/.tscn/project.godot/export_presets.cfg
    (literales exactos y prefijos dinámicos con %/concatenación).
 2. class_name únicos, extends resoluble, autoloads existentes,
    preload/load con literal existente.
 3. Señales: .connect( sobre señal declarada (propia, heredada o nativa
    conocida), destino Callable/método existente cuando es resoluble,
    aridad mínima del receptor; emisiones .emit(/emit_signal( de
    señales declaradas con aridad correcta.
 4. Llamadas entre módulos: receptor tipado (declaración, parámetro,
    inferencia Type.new()/as Type/retorno tipado, cadena de miembros
    tipados, Array[T][i]), autoload o clase del proyecto -> el método
    (o miembro/constante/enum) existe en la clase o su herencia del
    proyecto. Lo dinámico se cuenta como «no resoluble estáticamente»,
    nunca se finge verificado.
 5. Botones (Button/CheckBox/OptionButton/...) creados en código o en
    escena con conexión pressed/toggled/item_selected o equivalente
    (helpers make_button/_make_button con Callable cuentan).
 6. TODO/FIXME/XXX, print( de depuración, funciones muertas evidentes,
    textos de jugador que prometen sistemas inexistentes (heurística),
    acciones de Input no declaradas en project.godot, rutas $Nodo
    contra la escena .tscn, has_method/has_signal/call("...") sobre
    receptores tipados (la API latente que la Fase 8 encontró rota).

La paridad de constantes GDScript<->espejo Python NO se duplica aquí:
la comprueban tools/validate_fase1.py .. validate_fase8.py.

Uso:  python3 tools/qa_gdscript_audit.py [--full]
Salida: resumen con números, ERRORES (exit 1 si hay alguno) y avisos
agrupados por categoría (--full los lista uno a uno).
Limitación: estático != ejecución en motor (ver docs/qa-fase9-gdscript.md).
"""
from __future__ import annotations

import bisect
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FULL = "--full" in sys.argv

errors: list[str] = []
warnings: list[tuple[str, str]] = []  # (categoría, mensaje)
stats = Counter()


def err(msg: str) -> None:
    errors.append(msg)


def warn(cat: str, msg: str) -> None:
    warnings.append((cat, msg))


# ---------------------------------------------------------------- nativos
# Clases nativas de Godot 4 usadas o plausibles en el proyecto. Un
# receptor de tipo nativo se cuenta «resuelto nativo» sin verificar el
# método contra la API completa del motor (no hay Godot aquí).
NATIVE_CLASSES = set("""
Object RefCounted Resource Node Node2D Node3D CanvasLayer CanvasItem
Control Button CheckBox CheckButton OptionButton LinkButton TextureButton
BaseButton Label RichTextLabel LineEdit TextEdit HSlider VSlider Slider
Range ProgressBar SpinBox Panel PanelContainer MarginContainer
HScrollBar VScrollBar ScrollBar
VBoxContainer HBoxContainer GridContainer CenterContainer ScrollContainer
HFlowContainer VFlowContainer HSeparator VSeparator ColorRect TextureRect
Texture2D ImageTexture GradientTexture2D Gradient Camera2D AudioStreamPlayer
AudioStream AudioStreamOggVorbis ConfigFile FileAccess DirAccess
InputEvent InputEventKey InputEventMouseButton InputEventMouseMotion
InputEventScreenTouch InputEventScreenDrag InputEventAction InputEventJoypadButton
StyleBox StyleBoxFlat StyleBoxTexture StyleBoxEmpty Theme Font FontFile
SystemFont LabelSettings Tween SceneTreeTimer Timer Signal Callable
Vector2 Vector2i Vector3 Vector3i Rect2 Rect2i Color Transform2D Basis
String StringName NodePath Array Dictionary PackedByteArray PackedInt32Array
PackedInt64Array PackedFloat32Array PackedFloat64Array PackedStringArray
PackedVector2Array PackedColorArray Variant bool int float void
RandomNumberGenerator HashingContext JSON Time OS DisplayServer Input
InputMap Engine ProjectSettings RenderingServer PhysicsServer2D
NavigationServer2D TileMapLayer Sprite2D AnimatedSprite2D CollisionShape2D
Area2D CharacterBody2D RigidBody2D StaticBody2D GPUParticles2D
CPUParticles2D Line2D Polygon2D Marker2D Path2D AnimationPlayer
AnimationTree AudioServer ResourceLoader ResourceSaver Marshalls
Geometry2D IP HTTPRequest Thread Mutex Semaphore RegEx RegExMatch
XMLParser StreamPeerTCP PacketPeerUDP WebSocketPeer ENetMultiplayerPeer
MultiplayerAPI SceneTree Window Viewport SubViewport PopupMenu MenuButton
ItemList Tree TabContainer TabBar Dialog AcceptDialog ConfirmationDialog
FileDialog ColorPickerButton HSplitContainer VSplitContainer AspectRatioContainer
BoxContainer FlowContainer SplitContainer SubViewportContainer
NinePatchRect ReferenceRect VideoStreamPlayer AudioListener2D
WorldEnvironment DirectionalLight2D PointLight2D LightOccluder2D
NavigationAgent2D NavigationRegion2D RayCast2D ShapeCast2D Script Image
TextServer RenderingDevice RenderingServer CanvasItemMaterial Shader
ShaderMaterial Curve Curve2D PathFollow2D MultiMesh MultiMeshInstance2D
AudioBusLayout AudioEffect AudioStreamWAV AudioStreamMP3 FontVariation
""".split())

# Señales nativas conocidas (BaseButton/Control/Node/Range/...).
NATIVE_SIGNALS = set("""
pressed toggled button_down button_up mouse_entered mouse_exited
focus_entered focus_exited gui_input resized item_selected item_focused
value_changed text_changed text_submitted editing_toggled timeout
tree_entered tree_exited tree_exiting ready child_entered_tree
child_exiting_tree renamed replacing_by body_entered body_exited
area_entered area_exited screen_entered screen_exited animation_finished
animation_started finished frame_changed visibility_changed
item_rect_changed minimum_size_changed size_flags_changed draw
mouse_exited scroll_started scroll_ended drag_started drag_ended
index_pressed id_pressed popup_hide about_to_popup changed
selection_changed caret_changed line_edited gutter_clicked
meta_clicked meta_hover_started meta_hover_ended link_clicked
""".split())

# Métodos/propiedades nativos aceptables en llamadas sin receptor o
# sobre self (herencia nativa): virtuales y API común de Node/Control/
# CanvasItem/Object. Solo se usan para no marcar falsos positivos.
NATIVE_MEMBERS = set("""
_ready _process _physics_process _draw _input _unhandled_input
_unhandled_key_input _gui_input _notification _init _enter_tree
_exit_tree _to_string _get _set _get_property_list _validate_property
add_child remove_child get_child get_children get_child_count get_parent
get_tree get_node get_node_or_null has_node find_child find_children
queue_free is_inside_tree is_node_ready set_process set_physics_process
set_process_input set_process_unhandled_input get_viewport
get_viewport_rect get_global_mouse_position get_local_mouse_position
queue_redraw draw_rect draw_line draw_circle draw_arc draw_colored_polygon
draw_polyline draw_texture draw_texture_rect draw_string draw_set_transform
draw_style_box get_theme_default_font get_theme_font get_theme_color
get_theme_constant add_theme_color_override add_theme_font_override
add_theme_font_size_override add_theme_stylebox_override
add_theme_constant_override remove_theme_color_override set_anchors_preset
set_anchor_and_offset reset_size get_combined_minimum_size grab_focus
release_focus has_focus accept_event warp_mouse get_global_rect get_rect
is_visible_in_tree show hide set_visible move_to_front set_as_top_level
get_canvas_transform get_global_transform get_transform make_current
is_current get_screen_center_position set_meta get_meta has_meta
remove_meta set name position global_position rotation scale modulate
self_modulate visible z_index process_mode mouse_filter focus_mode
custom_minimum_size size anchors_preset anchor_left anchor_right
anchor_top anchor_bottom offset_left offset_right offset_top offset_bottom
grow_horizontal grow_vertical size_flags_horizontal size_flags_vertical
theme tooltip_text clip_contents pivot_offset rotation_degrees
emit_signal connect disconnect is_connected has_signal has_method
call call_deferred callv set get get_property_list get_class is_class
get_script set_script duplicate free is_queued_for_deletion
get_instance_id get_rid notification propagate_notification move_child
reparent get_index get_path get_path_to print_tree print_tree_pretty
find_parent is_ancestor_of get_owner set_owner
set_process_mode owner scene_file_path unique_name_in_owner
process_priority process_physics_priority editor_description
auto_translate_mode translation_domain physics_interpolation_mode
top_level show_behind_parent light_mask visibility_layer y_sort_enabled
texture_filter texture_repeat material use_parent_material
global_rotation global_scale transform global_transform skew
enabled position_smoothing_enabled position_smoothing_speed limit_left
limit_right limit_top limit_bottom zoom offset drag_horizontal_enabled
drag_vertical_enabled editor_draw_limits ignore_rotation anchor_mode
offset_drag_horizontal offset_drag_vertical scroll_position create_tween
to_local to_global get_global_transform_with_canvas make_input_local
get_world_2d get_canvas get_canvas_layer_node
horizontal_scroll_mode vertical_scroll_mode follow_viewport_enabled
""".split())

GLOBAL_FUNCS = set("""
print prints printt printraw printerr print_debug push_error push_warning
abs absi absf sign signi signf min mini minf max maxi maxf clamp clampi
clampf snapped snappedf floor floori floorf ceil ceili ceilf round roundi
roundf sqrt pow exp log sin cos tan asin acos atan atan2 sinh cosh tanh
deg_to_rad rad_to_deg lerp lerpf lerp_angle inverse_lerp remap smoothstep
move_toward fmod fposmod wrap wrapi wrapf randf randi randf_range
randi_range randfn seed randomize len range str int float bool type_of
typeof is_instance_valid weakref instance_from_id char ord hash var_to_str
str_to_var var_to_bytes bytes_to_var JSON print_stack get_stack
load preload ResourceLoader Color Vector2 Vector2i Vector3 Rect2 Rect2i
String StringName NodePath Array Dictionary PackedByteArray
PackedInt32Array PackedStringArray Transform2D Basis Quaternion Plane AABB
RID Callable Signal Tween absf is_nan is_inf is_equal_approx
is_zero_approx maxf minf snappedf pingpong cubic_interpolate
bezier_interpolate angle_difference linear_to_db db_to_linear assert
snappedf fposmod posmod inverse_lerp
""".split())

VIRTUALS = {m for m in NATIVE_MEMBERS if m.startswith("_")}

BUILTIN_METHODS = set("""
append append_array insert remove_at remove erase clear duplicate sort
sort_custom reverse shuffle pick_random resize fill slice has has_all
find find_custom rfind count is_empty size keys values get get_or_add
merge hash join split rsplit strip_edges strip_escapes begins_with
ends_with contains containsn replace replacen to_lower to_upper
capitalize pad_decimals pad_zeros format is_valid_int is_valid_float
to_int to_float hex_to_int bin_to_int num_decimals similarity
is_absolute_path is_relative_path get_file get_basename get_extension
path_join simplify_path validate_node_name xml_escape c_escape
c_unescape uri_encode uri_decode json_escape percent_encode
percent_decode validate_filename left right substr repeat reverse
indent dedent get_slice get_slice_count is_subsequence_of
is_subsequence_ofn match matchn findn rfindn countn is_valid_identifier
is_valid_html_color html_is_valid to_ascii_buffer to_utf8_buffer
to_wchar_buffer unicode_at length distance_to distance_squared_to
length_squared normalized is_normalized angle angle_to angle_to_point
direction_to lerp slerp cubic_interpolate bezier_interpolate
move_toward slide bounce reflect project limit_length clamp snapped
rotated orthogonal aspect floor ceil round sign abs min max minf maxf
cross dot outer inverse transposed determinant basis scale translate
rotated_local scaled_local translated_local looking_at
get_euler get_quaternion get_scale orthonormalized is_equal_approx
is_zero_approx is_finite inverse_affine get_origin get_center
get_area get_end grow grow_individual expand merge intersection
intersects encloses has_point get_support absf
""".split())


# ---------------------------------------------------------------- parsing
class GDFile:
    def __init__(self, path: Path):
        self.path = path
        self.rel = str(path.relative_to(ROOT))
        self.raw = path.read_text(encoding="utf-8")
        self.lines = self.raw.splitlines()
        self.strings: list[tuple[int, str]] = []  # (línea, valor)
        self.code = self._mask()  # strings -> __STRn__, sin comentarios
        self.code_lines = self.code.splitlines()
        self.class_name: str | None = None
        self.extends: str | None = None
        self.signals: dict[str, int] = {}  # nombre -> nº parámetros
        self.funcs: dict[str, dict] = {}  # nombre -> {params, required, ret, static, line}
        self.members: dict[str, str | None] = {}  # var/const -> tipo declarado
        self.enums: dict[str, set[str]] = {}
        self.inner_classes: set[str] = set()
        self.inner_members: dict[str, dict[str, str | None]] = {}
        self.var_types: dict[str, str | None] = {}  # None = ambiguo
        self.var_type_sets: dict[str, set[str]] = {}
        self.declared_names: set[str] = set()
        self._parse_decls()

    def _mask(self) -> str:
        out: list[str] = []
        i, n, line = 0, len(self.raw), 1
        while i < n:
            c = self.raw[i]
            if c == "\n":
                out.append(c); line += 1; i += 1
            elif c == "#":
                while i < n and self.raw[i] != "\n":
                    i += 1
            elif c in "\"'" or (c in "&$" and i + 1 < n and self.raw[i + 1] in "\"'"):
                prefix = ""
                if c in "&$":
                    prefix = c; i += 1; c = self.raw[i]
                triple = self.raw.startswith(c * 3, i)
                q = c * 3 if triple else c
                j = i + len(q)
                buf: list[str] = []
                start_line = line
                while j < n:
                    if self.raw[j] == "\\" and not triple:
                        esc = self.raw[j + 1:j + 2]
                        buf.append({"n": "\n", "t": "\t"}.get(esc, esc))
                        j += 2
                    elif self.raw.startswith(q, j):
                        break
                    else:
                        if self.raw[j] == "\n":
                            line += 1
                        buf.append(self.raw[j]); j += 1
                value = "".join(buf)
                self.strings.append((start_line, value))
                out.append(f"{prefix}__STR{len(self.strings) - 1}__")
                # conservar saltos de línea reales del literal (no los
                # escapes \n, que no ocupan línea en el fuente)
                out.append("\n" * self.raw[i:j].count("\n"))
                i = j + len(q)
            else:
                out.append(c); i += 1
        return "".join(out)

    def line_of(self, pos: int) -> int:
        if not hasattr(self, "_line_starts"):
            self._line_starts = [0] + [m.end() for m in
                                       re.finditer("\n", self.code)]
        return bisect.bisect_right(self._line_starts, pos)

    def _parse_decls(self) -> None:
        code = self.code
        m = re.search(r"(?m)^class_name\s+(\w+)", code)
        if m:
            self.class_name = m.group(1)
        m = re.search(r"(?m)^extends\s+([\w\.]+)", code)
        if m:
            self.extends = m.group(1)
        for m in re.finditer(r"(?m)^\s*class\s+(\w+)\s*:", code):
            self.inner_classes.add(m.group(1))
            block = code[m.end():]
            members: dict[str, str | None] = {}
            for vm in re.finditer(
                    r"(?m)^\t(?:static[ \t]+)?(?:var|const)[ \t]+(\w+)"
                    r"[ \t]*(?::[ \t]*([\w\.\[\]]+))?", block):
                members[vm.group(1)] = vm.group(2)
            self.inner_members[m.group(1)] = members
        # señales (pueden partir parámetros en varias líneas)
        for m in re.finditer(r"(?m)^signal\s+(\w+)\s*(\(([^)]*)\))?", code):
            params = (m.group(3) or "").strip()
            self.signals[m.group(1)] = 0 if not params else params.count(",") + 1
            self.declared_names.add(m.group(1))
        # enums
        for m in re.finditer(r"(?m)^\s*enum\s+(\w+)?\s*\{([^}]*)\}", code, re.S):
            members = set()
            for part in m.group(2).split(","):
                part = part.strip()
                if part:
                    members.add(part.split("=")[0].strip())
            if m.group(1):
                self.enums[m.group(1)] = members
            else:
                self.enums.setdefault("", set()).update(members)
        # funciones (firma puede ocupar varias líneas)
        for m in re.finditer(
                r"(?m)^(\s*)(static\s+)?func\s+(\w+)\s*\(", code):
            name = m.group(3)
            open_pos = m.end() - 1
            close_pos = match_paren(code, open_pos)
            params_txt = code[open_pos + 1:close_pos]
            tail = code[close_pos:close_pos + 80]
            ret_m = re.match(r"\)\s*->\s*([\w\.\[\]]+)", tail)
            params, required = parse_params(params_txt)
            # primera definición manda (clases internas se mezclan: limitación)
            self.funcs.setdefault(name, {
                "params": params, "required": required,
                "ret": ret_m.group(1) if ret_m else None,
                "static": bool(m.group(2)),
                "line": self.line_of(m.start()),
            })
            self.declared_names.add(name)
            for pname, ptype in params:
                self._note_var_type(pname, ptype)
        # miembros y variables tipadas/inferidas en todo el archivo
        for m in re.finditer(
                r"(?m)^([ \t]*)(?:@\w+(?:\([^)]*\))?[ \t]+)*(?:static[ \t]+)?"
                r"(var|const)[ \t]+(\w+)[ \t]*(?::[ \t]*([\w\.\[\]]+))?[ \t]*(?::=|=)?[ \t]*([^\n]*)",
                code):
            kind, name, typ, rhs = m.group(2), m.group(3), m.group(4), m.group(5)
            if typ is None:
                typ = infer_rhs_type(rhs)
            indent = len(m.group(1))
            if indent == 0:
                self.members[name] = typ
            self._note_var_type(name, typ)
        # for x: Tipo in ... / for x in ...
        for m in re.finditer(r"(?m)^\s*for\s+(\w+)\s*(?::\s*([\w\.\[\]]+))?\s+in\b", code):
            self._note_var_type(m.group(1), m.group(2))
        for m in re.finditer(r"\bfunc\s*\(([^)]*)\)", code):
            for pname, ptype in parse_params(m.group(1))[0]:
                self._note_var_type(pname, ptype)
        # reasignaciones x = Tipo.new() / x = y as Tipo
        for m in re.finditer(r"(?m)^\s*(\w+)\s*=\s*([^\n]+)$", code):
            typ = infer_rhs_type(m.group(2))
            if typ:
                self._note_var_type(m.group(1), typ)

    def _note_var_type(self, name: str, typ: str | None) -> None:
        self.declared_names.add(name)
        if not typ:
            return
        typ = typ.strip()
        self.var_type_sets.setdefault(name, set()).add(typ)
        if name in self.var_types and self.var_types[name] not in (None, typ):
            self.var_types[name] = None  # ambiguo entre ámbitos
        else:
            self.var_types.setdefault(name, typ)


def infer_rhs_type(rhs: str) -> str | None:
    rhs = rhs.strip()
    m = re.match(r"(\w+)\.new\s*\(", rhs)
    if m:
        return m.group(1)
    m = re.search(r"\bas\s+([\w\.\[\]]+)\s*$", rhs)
    if m:
        return m.group(1)
    return None


def match_paren(code: str, open_pos: int) -> int:
    depth = 0
    for i in range(open_pos, len(code)):
        if code[i] in "([{":
            depth += 1
        elif code[i] in ")]}":
            depth -= 1
            if depth == 0:
                return i
    return len(code) - 1


def parse_params(txt: str) -> tuple[list[tuple[str, str | None]], int]:
    params: list[tuple[str, str | None]] = []
    required = 0
    depth = 0
    parts, cur = [], ""
    for ch in txt:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        if ch == "," and depth == 0:
            parts.append(cur); cur = ""
        else:
            cur += ch
    if cur.strip():
        parts.append(cur)
    for part in parts:
        part = part.strip()
        if not part:
            continue
        m = re.match(r"(\w+)\s*(?::\s*([\w\.\[\]]+))?\s*(=.*)?$", part, re.S)
        if m:
            params.append((m.group(1), m.group(2)))
            if not m.group(3):
                required += 1
    return params, required


def count_args(txt: str) -> int:
    txt = txt.strip()
    if not txt:
        return 0
    depth, count = 0, 1
    for ch in txt:
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "," and depth == 0:
            count += 1
    return count


# ---------------------------------------------------------------- proyecto
gd_files = [GDFile(p) for p in sorted(ROOT.glob("src/**/*.gd"))]
by_class: dict[str, GDFile] = {}
for f in gd_files:
    if f.class_name:
        if f.class_name in by_class:
            err(f"class_name duplicado {f.class_name}: {f.rel} y "
                f"{by_class[f.class_name].rel}")
        by_class[f.class_name] = f
stats["archivos_gd"] = len(gd_files)
stats["class_name"] = len(by_class)
stats["lineas_gd"] = sum(len(f.lines) for f in gd_files)

project_godot = (ROOT / "project.godot").read_text(encoding="utf-8")
autoloads: dict[str, GDFile] = {}
in_autoload = False
for line in project_godot.splitlines():
    if line.startswith("["):
        in_autoload = line.strip() == "[autoload]"
    elif in_autoload and "=" in line:
        name, _, val = line.partition("=")
        res = val.strip().strip('"').lstrip("*")
        stats["autoloads"] += 1
        target = ROOT / res.removeprefix("res://")
        match = [f for f in gd_files if f.path == target]
        if not target.exists() or not match:
            err(f"autoload {name.strip()} apunta a {res} inexistente")
        else:
            autoloads[name.strip()] = match[0]

input_actions = set()
in_input = False
for line in project_godot.splitlines():
    if line.startswith("["):
        in_input = line.strip() == "[input]"
    elif in_input:
        m = re.match(r"(\w+)=", line)
        if m:
            input_actions.add(m.group(1))


def class_chain(f: GDFile) -> list[GDFile]:
    """La clase y sus ancestros del proyecto."""
    chain, seen, cur = [], set(), f
    while cur is not None and cur.rel not in seen:
        chain.append(cur); seen.add(cur.rel)
        cur = by_class.get(cur.extends or "")
    return chain


def lookup(f: GDFile, name: str) -> str | None:
    """'func'|'member'|'signal'|'enum'|'inner'|None buscando en herencia."""
    for c in class_chain(f):
        if name in c.funcs:
            return "func"
        if name in c.members:
            return "member"
        if name in c.signals:
            return "signal"
        if name in c.enums:
            return "enum"
        if name in c.inner_classes:
            return "inner"
        if name in c.enums.get("", set()):
            return "enum"
    return None


def member_type(f: GDFile, name: str) -> str | None:
    for c in class_chain(f):
        if name in c.members:
            return c.members[name]
    return None


def func_info(f: GDFile, name: str) -> dict | None:
    for c in class_chain(f):
        if name in c.funcs:
            return c.funcs[name]
    return None


def signal_arity(f: GDFile, name: str) -> int | None:
    for c in class_chain(f):
        if name in c.signals:
            return c.signals[name]
    return None


# ------------------------------------------------- 1. referencias res://
def check_res_ref(owner: str, line: int, value: str) -> None:
    stats["refs_res"] += 1
    if "%" in value or value.endswith("/"):
        prefix = value.split("%")[0]
        rel = prefix.removeprefix("res://")
        base = ROOT / rel
        # prefijo dinámico: debe existir el directorio o algún archivo
        # cuyo nombre empiece por el prefijo (p. ej. ".../icono_%s.png")
        ok = base.is_dir() or (
            base.parent.is_dir() and any(
                p.name.startswith(base.name) for p in base.parent.iterdir()))
        stats["refs_res_dinamicas"] += 1
        if not ok:
            err(f"{owner}:{line} prefijo res:// dinámico sin destino: {value}")
        return
    if not (ROOT / value.removeprefix("res://")).exists():
        err(f"{owner}:{line} res:// inexistente: {value}")


for f in gd_files:
    for line, value in f.strings:
        for m in re.finditer(r"res://[^\s\"']*", value):
            check_res_ref(f.rel, line, m.group(0))
for cfg_name in ("project.godot", "export_presets.cfg"):
    for i, line in enumerate(
            (ROOT / cfg_name).read_text(encoding="utf-8").splitlines(), 1):
        if line.strip().startswith(";"):
            continue
        for m in re.finditer(r"res://[^\s\"',]+", line):
            check_res_ref(cfg_name, i, m.group(0))
tscn_files = sorted(ROOT.glob("src/**/*.tscn"))
for tscn in tscn_files:
    for i, line in enumerate(tscn.read_text(encoding="utf-8").splitlines(), 1):
        for m in re.finditer(r"res://[^\s\"']+", line):
            check_res_ref(str(tscn.relative_to(ROOT)), i, m.group(0))
stats["archivos_tscn"] = len(tscn_files)

# extends resoluble + tipos declarados desconocidos
for f in gd_files:
    if f.extends and f.extends not in by_class and f.extends not in NATIVE_CLASSES:
        err(f"{f.rel}: extends {f.extends} no es clase del proyecto ni nativa conocida")
    for name, typ in f.var_types.items():
        if typ is None:
            continue
        base = typ.split("[")[0].split(".")[0]
        if base not in by_class and base not in NATIVE_CLASSES \
                and base not in f.inner_classes and base != f.class_name \
                and base not in f.enums:
            warn("tipo-desconocido",
                 f"{f.rel}: variable {name} tipada {typ} no resoluble")

# ------------------------------------------------- resolución de receptores
def resolve_receiver(f: GDFile, chain: list[str]) -> tuple[str, GDFile | None]:
    """chain = ['_sim','bank'] para _sim.bank.metodo(.
    Devuelve (estado, clase): proyecto|nativo|clase|autoload|dinamico."""
    head = chain[0]
    if head == "self":
        cur: GDFile | None = f
        state = "proyecto"
    elif head in autoloads:
        cur, state = autoloads[head], "autoload"
    elif head in by_class:
        cur, state = by_class[head], "clase"
    elif head in NATIVE_CLASSES:
        return "nativo", None
    else:
        typ = f.var_types.get(head)
        if typ is None:
            types = f.var_type_sets.get(head, set())
            if types and all(t.split("[")[0].split(".")[0]
                             in NATIVE_CLASSES for t in types):
                return "nativo", None
            return "dinamico", None
        base = typ.split("[")[0]
        if "." in base and base.split(".")[0] in by_class:
            outer = by_class[base.split(".")[0]]
            inner = base.split(".", 1)[1]
            if inner in outer.inner_classes:
                return "inner:" + inner, outer
            return "dinamico", None
        if base in by_class:
            cur, state = by_class[base], "proyecto"
        elif base in NATIVE_CLASSES:
            return "nativo", None
        else:
            return "dinamico", None
    for member in chain[1:]:
        if cur is None:
            return "dinamico", None
        typ = member_type(cur, member)
        if typ is None:
            # miembro sin tipo declarado o inexistente: lo juzga el
            # chequeo de acceso; la cadena ya no es resoluble
            return "dinamico", None
        base = typ.split("[")[0]
        if base in by_class:
            cur = by_class[base]
        elif base in NATIVE_CLASSES:
            return "nativo", None
        else:
            return "dinamico", None
    return state, cur


CHAIN_CALL = re.compile(r"(?<![\w\.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)+)[ \t]*\(")
BARE_CALL = re.compile(r"(?<![\w\.])(\w+)[ \t]*\(")
ACCESS = re.compile(r"(?<![\w\.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)+)(?![\w])(?![ \t]*\()")
KEYWORDS = set("if elif else for while return and or not in is as match "
               "func var const signal enum class extends static await "
               "yield pass break continue true false null self super".split())

all_signal_names = set(NATIVE_SIGNALS)
for f in gd_files:
    all_signal_names.update(f.signals)

for f in gd_files:
    code = f.code
    # ---- llamadas con receptor en cadena a.b.c(
    for m in CHAIN_CALL.finditer(code):
        chain = m.group(1).split(".")
        method, receiver = chain[-1], chain[:-1]
        line = f.line_of(m.start())
        if method in ("connect", "emit", "disconnect", "is_connected"):
            continue  # se juzgan en la sección de señales
        # Constructor de clase nativa/proyecto: Tipo.new(
        if method == "new" and len(receiver) == 1:
            stats["llamadas_new"] += 1
            if receiver[0] not in by_class and receiver[0] not in NATIVE_CLASSES \
                    and receiver[0] not in f.inner_classes:
                err(f"{f.rel}:{line} {receiver[0]}.new() de clase desconocida")
            continue
        # Array[T][i].metodo( y dict[...].metodo(: dinámico salvo Array[T]
        state, cls = resolve_receiver(f, receiver)
        stats["llamadas_con_receptor"] += 1
        if len(receiver) == 1 and (receiver[0].startswith("__STR")
                                   or receiver[0] in f.enums
                                   or (method == "bind"
                                       and func_info(f, receiver[0]))):
            # literal String, enum propio o Callable de función propia
            stats["llamadas_nativas"] += 1
        elif state == "nativo":
            stats["llamadas_nativas"] += 1
        elif state == "dinamico":
            stats["llamadas_dinamicas"] += 1
            if method not in BUILTIN_METHODS and method not in NATIVE_MEMBERS \
                    and not any(method in x.funcs for x in gd_files):
                err(f"{f.rel}:{line} {m.group(1)}() receptor dinámico y "
                    f"método {method} inexistente en todo el proyecto")
            warn("llamada-dinamica",
                 f"{f.rel}:{line} {m.group(1)}() receptor no resoluble estáticamente")
        else:
            stats["llamadas_resueltas"] += 1
            if state.startswith("inner:"):
                if method not in cls.inner_members.get(state[6:], {}) \
                        and lookup(cls, method) != "func" \
                        and method not in NATIVE_MEMBERS:
                    err(f"{f.rel}:{line} {'.'.join(receiver)}.{method}() "
                        f"no existe en clase interna {state[6:]}")
            elif lookup(cls, method) != "func" and method not in NATIVE_MEMBERS:
                err(f"{f.rel}:{line} {'.'.join(receiver)}.{method}() no existe "
                    f"en {cls.class_name or cls.rel}")
            elif method in ("has_method", "has_signal", "call", "call_deferred"):
                open_pos = code.index("(", m.start())
                arg = code[open_pos + 1:match_paren(code, open_pos)].strip()
                sm = re.match(r"(?:&)?__STR(\d+)__", arg)
                if sm:
                    target = f.strings[int(sm.group(1))][1]
                    stats["api_por_string"] += 1
                    kind = "signal" if method == "has_signal" else "func"
                    if lookup(cls, target) != kind:
                        err(f"{f.rel}:{line} {method}(\"{target}\") sobre "
                            f"{cls.class_name or cls.rel}: no existe "
                            f"(rama muerta silenciosa)")
    # ---- accesos a.b.c sin llamada (constantes, miembros, enums)
    for m in ACCESS.finditer(code):
        chain = m.group(1).split(".")
        if chain[-1] in ("connect", "emit"):
            continue
        line = f.line_of(m.start())
        # Enum: Clase.Enum.VALOR o Enum.VALOR propio
        if len(chain) == 3 and chain[0] in by_class:
            cls = by_class[chain[0]]
            if chain[1] in cls.enums:
                stats["accesos_enum"] += 1
                if chain[2] not in cls.enums[chain[1]]:
                    err(f"{f.rel}:{line} {m.group(1)} no es valor del enum")
                continue
        state, cls = resolve_receiver(f, chain[:-1])
        if state.startswith("inner:") and cls is not None:
            stats["accesos_resueltos"] += 1
            if chain[-1] not in cls.inner_members.get(state[6:], {}) \
                    and lookup(cls, chain[-1]) is None \
                    and chain[-1] not in NATIVE_MEMBERS:
                err(f"{f.rel}:{line} acceso {m.group(1)}: {chain[-1]} no "
                    f"existe en clase interna {state[6:]}")
        elif state in ("proyecto", "autoload", "clase") and cls is not None:
            stats["accesos_resueltos"] += 1
            if lookup(cls, chain[-1]) is None \
                    and chain[-1] not in NATIVE_MEMBERS:
                err(f"{f.rel}:{line} acceso {m.group(1)}: {chain[-1]} no "
                    f"existe en {cls.class_name or cls.rel}")
        elif state == "nativo":
            stats["accesos_nativos"] += 1
        else:
            stats["accesos_dinamicos"] += 1
    # ---- llamadas sin receptor: propias, heredadas, nativas, globales
    for m in BARE_CALL.finditer(code):
        name = m.group(1)
        if name in KEYWORDS or name.startswith("__STR"):
            continue
        # declaración func nombre( / signal nombre(
        before = code[max(0, m.start() - 12):m.start()]
        if re.search(r"(func|signal)\s+$", before):
            continue
        line = f.line_of(m.start())
        stats["llamadas_sin_receptor"] += 1
        if lookup(f, name) == "func" or name in GLOBAL_FUNCS \
                or name in NATIVE_MEMBERS or name in by_class \
                or name in NATIVE_CLASSES or name in f.inner_classes:
            stats["llamadas_sin_receptor_ok"] += 1
        else:
            err(f"{f.rel}:{line} llamada {name}() sin receptor: no es "
                f"función propia/heredada, global ni nativa conocida")
    # ---- super.metodo(
    for m in re.finditer(r"\bsuper\.(\w+)\s*\(", code):
        parent = by_class.get(f.extends or "")
        if parent and lookup(parent, m.group(1)) != "func":
            err(f"{f.rel}:{f.line_of(m.start())} super.{m.group(1)}() "
                f"no existe en {parent.class_name}")

# ------------------------------------------------- 3. señales
CONNECT_RE = re.compile(
    r"(?<![\w\.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\.connect[ \t]*\(")
EMIT_RE = re.compile(r"(?<![\w\.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\.emit[ \t]*\(")


def check_handler(f: GDFile, line: int, args_txt: str,
                  sig_arity: int | None, sig_name: str) -> None:
    """Destino de connect(): método propio, obj.metodo, lambda, bind()."""
    stats["connect_destinos"] += 1
    args_txt = args_txt.strip()
    bind_count = 0
    bm = re.search(r"\.bind\s*\(", args_txt)
    if bm:
        bind_count = count_args(
            args_txt[bm.end():match_paren(args_txt, bm.end() - 1)])
        args_txt = args_txt[:bm.start()].strip()
    handler_required: int | None = None
    handler_desc = args_txt[:60]
    if args_txt.startswith("func"):
        stats["connect_lambda"] += 1
        return
    m = re.fullmatch(r"([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)", args_txt)
    if not m:
        stats["connect_destino_dinamico"] += 1
        warn("connect-dinamico",
             f"{f.rel}:{line} destino de connect no resoluble: {handler_desc}")
        return
    chain = m.group(1).split(".")
    if len(chain) == 1:
        if f.var_types.get(chain[0]) == "Callable":
            stats["connect_destino_callable"] += 1
            return
        info = func_info(f, chain[0])
        if info is None:
            if chain[0] in NATIVE_MEMBERS:
                stats["connect_destino_nativo"] += 1
                return
            err(f"{f.rel}:{line} connect a método propio inexistente: "
                f"{chain[0]} (señal {sig_name})")
            return
        handler_required = info["required"]
    else:
        state, cls = resolve_receiver(f, chain[:-1])
        if state == "nativo":
            stats["connect_destino_nativo"] += 1
            return
        if state == "dinamico" or cls is None:
            stats["connect_destino_dinamico"] += 1
            warn("connect-dinamico",
                 f"{f.rel}:{line} destino {m.group(1)} no resoluble")
            return
        info = func_info(cls, chain[-1])
        if info is None:
            err(f"{f.rel}:{line} connect a {m.group(1)}: no existe en "
                f"{cls.class_name or cls.rel} (señal {sig_name})")
            return
        handler_required = info["required"]
    stats["connect_destino_resuelto"] += 1
    if sig_arity is not None and handler_required is not None:
        if handler_required > sig_arity + bind_count:
            err(f"{f.rel}:{line} receptor de {sig_name} exige "
                f"{handler_required} args, la señal emite {sig_arity}"
                f" (+{bind_count} bind)")


for f in gd_files:
    code = f.code
    for m in CONNECT_RE.finditer(code):
        chain = m.group(1).split(".")
        sig_name, receiver = chain[-1], chain[:-1]
        line = f.line_of(m.start())
        open_pos = code.index("(", m.start())
        args_txt = code[open_pos + 1:match_paren(code, open_pos)]
        # obj.connect("señal", callable): forma por string, también válida
        old = re.match(r"\s*&?__STR(\d+)__\s*,\s*(.*)$", args_txt, re.S)
        if old and sig_name not in all_signal_names:
            receiver = chain
            sig_name = f.strings[int(old.group(1))][1]
            args_txt = old.group(2)
            stats["connect_por_string"] += 1
        stats["connect_total"] += 1
        if not receiver and (sig_name in f.var_types
                             or sig_name in autoloads) \
                and not re.fullmatch(r"[A-Za-z_]\w*(\.bind\(.*\))?",
                                     args_txt.strip(), re.S):
            # obj.connect(señal_dinámica, handler_dinámico): los pares
            # literales [&"señal", handler] se verifican aparte
            stats["connect_dinamico_pares"] += 1
            warn("connect-dinamico",
                 f"{f.rel}:{line} {sig_name}.connect(...) con señal y "
                 f"handler dinámicos (pares literales verificados aparte)")
            continue
        arity: int | None = None
        if not receiver:  # señal propia: nombre.connect(
            arity = signal_arity(f, sig_name)
            if arity is None and sig_name not in NATIVE_SIGNALS:
                err(f"{f.rel}:{line} {sig_name}.connect(): señal no "
                    f"declarada en {f.class_name or f.rel} ni nativa")
            else:
                stats["connect_senal_resuelta"] += 1
        else:
            state, cls = resolve_receiver(f, receiver)
            if state == "nativo":
                stats["connect_senal_nativa"] += 1
                if sig_name not in NATIVE_SIGNALS:
                    warn("connect-nativo-desconocido",
                         f"{f.rel}:{line} {m.group(1)}.connect(): señal "
                         f"no nativa conocida sobre receptor nativo")
            elif state == "dinamico" or cls is None:
                stats["connect_senal_dinamica"] += 1
                if sig_name not in all_signal_names:
                    err(f"{f.rel}:{line} {m.group(1)}.connect(): señal "
                        f"{sig_name} no declarada en ninguna clase ni nativa")
                else:
                    warn("connect-dinamico",
                         f"{f.rel}:{line} {m.group(1)}.connect(): emisor "
                         f"no resoluble estáticamente")
            else:
                arity = signal_arity(cls, sig_name)
                if arity is None and sig_name not in NATIVE_SIGNALS:
                    err(f"{f.rel}:{line} {m.group(1)}.connect(): "
                        f"{cls.class_name or cls.rel} no declara {sig_name}")
                else:
                    stats["connect_senal_resuelta"] += 1
        check_handler(f, line, args_txt, arity, sig_name)
    for m in EMIT_RE.finditer(code):
        chain = m.group(1).split(".")
        sig_name, receiver = chain[-1], chain[:-1]
        line = f.line_of(m.start())
        open_pos = code.index("(", m.start())
        n_args = count_args(code[open_pos + 1:match_paren(code, open_pos)])
        stats["emit_total"] += 1
        arity: int | None = None
        if not receiver:
            arity = signal_arity(f, sig_name)
            if arity is None:
                err(f"{f.rel}:{line} {sig_name}.emit(): señal no declarada "
                    f"en {f.class_name or f.rel}")
        else:
            state, cls = resolve_receiver(f, receiver)
            if state in ("proyecto", "autoload", "clase") and cls is not None:
                arity = signal_arity(cls, sig_name)
                if arity is None and sig_name not in NATIVE_SIGNALS:
                    err(f"{f.rel}:{line} {m.group(1)}.emit(): "
                        f"{cls.class_name or cls.rel} no declara {sig_name}")
            elif state == "nativo":
                stats["emit_nativo"] += 1
            else:
                stats["emit_dinamico"] += 1
                if sig_name not in all_signal_names:
                    err(f"{f.rel}:{line} {m.group(1)}.emit(): señal "
                        f"{sig_name} no declarada en ninguna clase ni nativa")
                else:
                    warn("emit-dinamico",
                         f"{f.rel}:{line} {m.group(1)}.emit(): emisor no "
                         f"resoluble estáticamente")
        if arity is not None:
            stats["emit_resuelto"] += 1
            if n_args != arity:
                err(f"{f.rel}:{line} {sig_name}.emit() con {n_args} args, "
                    f"declarada con {arity}")
    # emit_signal("x", ...) / is_connected("x", ...) / disconnect("x", ...)
    for m in re.finditer(
            r"(?:(\w+)\.)?(emit_signal|is_connected|disconnect)\s*\(\s*&?__STR(\d+)__",
            code):
        sig_name = f.strings[int(m.group(3))][1]
        line = f.line_of(m.start())
        stats["senal_por_string"] += 1
        receiver = m.group(1)
        cls = None
        if receiver is None or receiver == "self":
            cls = f
        elif receiver in autoloads:
            cls = autoloads[receiver]
        elif f.var_types.get(receiver, "").split("[")[0] in by_class:
            cls = by_class[f.var_types[receiver].split("[")[0]]
        if cls is not None:
            if signal_arity(cls, sig_name) is None \
                    and sig_name not in NATIVE_SIGNALS:
                err(f"{f.rel}:{line} {m.group(2)}(\"{sig_name}\"): "
                    f"{cls.class_name or cls.rel} no la declara")
        elif sig_name not in all_signal_names:
            err(f"{f.rel}:{line} {m.group(2)}(\"{sig_name}\"): señal no "
                f"declarada en ninguna clase ni nativa")

for f in gd_files:
    for m in re.finditer(r"\[&__STR(\d+)__,\s*(_on_\w+)\]", f.code):
        sig_name = f.strings[int(m.group(1))][1]
        handler = m.group(2)
        stats["pares_senal_handler"] += 1
        if sig_name not in all_signal_names:
            err(f"{f.rel}:{f.line_of(m.start())} par señal/handler: "
                f"señal {sig_name} no declarada en ninguna clase")
        if func_info(f, handler) is None:
            err(f"{f.rel}:{f.line_of(m.start())} par señal/handler: "
                f"handler {handler} no existe")


# ------------------------------------------------- refuerzos Fase 9
# funciones duplicadas al mismo nivel de indentación (error en Godot)
for f in gd_files:
    seen: dict[tuple[int, str], int] = {}
    for m in re.finditer(r"(?m)^([ \t]*)(?:static[ \t]+)?func[ \t]+(\w+)[ \t]*\(",
                         f.code):
        key = (len(m.group(1)), m.group(2))
        if key in seen:
            err(f"{f.rel}:{f.line_of(m.start())} función duplicada "
                f"{m.group(2)}() (primera en línea {seen[key]})")
        seen.setdefault(key, f.line_of(m.start()))
    stats["funciones_definidas"] += len(seen)

# identificadores _privados usados sin declarar en el archivo
for f in gd_files:
    declared = set(f.declared_names) | set(f.members) | set(f.funcs) \
        | set(f.signals) | set(f.enums.get("", set()))
    for members in f.inner_members.values():
        declared.update(members)
    for m in re.finditer(r"(?<![\w\.])(_[A-Za-z]\w*)", f.code):
        name = m.group(1)
        if name in declared or name in VIRTUALS or name in NATIVE_MEMBERS:
            stats["ident_privados_ok"] += 1
        else:
            stats["ident_privados_sin_declarar"] += 1
            err(f"{f.rel}:{f.line_of(m.start())} identificador {name} "
                f"usado sin declarar en el archivo")

# obj.señal.is_connected(handler) / .disconnect(handler) / await obj.señal
for f in gd_files:
    for m in re.finditer(
            r"(?<![\w\.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)+)"
            r"\.(is_connected|disconnect)[ \t]*\(", f.code):
        chain = m.group(1).split(".")
        sig_name, receiver = chain[-1], chain[:-1]
        line = f.line_of(m.start())
        stats["is_connected_disconnect"] += 1
        state, cls = resolve_receiver(f, receiver)
        if state in ("proyecto", "autoload", "clase") and cls is not None:
            if signal_arity(cls, sig_name) is None \
                    and sig_name not in NATIVE_SIGNALS:
                err(f"{f.rel}:{line} {m.group(1)}.{m.group(2)}(): "
                    f"{cls.class_name or cls.rel} no declara {sig_name}")
        elif state == "dinamico" and sig_name not in all_signal_names:
            err(f"{f.rel}:{line} {m.group(1)}.{m.group(2)}(): señal "
                f"{sig_name} no declarada en ninguna clase ni nativa")
        open_pos = f.code.index("(", m.start())
        check_handler(f, line,
                      f.code[open_pos + 1:match_paren(f.code, open_pos)],
                      signal_arity(cls, sig_name) if cls else None, sig_name)
    for m in re.finditer(
            r"\bawait[ \t]+([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)(?![\w(])",
            f.code):
        chain = m.group(1).split(".")
        if len(chain) == 1 and chain[0] in f.var_types:
            continue  # await sobre variable (señal guardada/tween)
        sig_name, receiver = chain[-1], chain[:-1]
        line = f.line_of(m.start())
        stats["await_senales"] += 1
        if not receiver:
            if signal_arity(f, sig_name) is None \
                    and sig_name not in NATIVE_SIGNALS:
                err(f"{f.rel}:{line} await {sig_name}: señal no declarada")
        else:
            state, cls = resolve_receiver(f, receiver)
            if state in ("proyecto", "autoload", "clase") and cls is not None:
                if signal_arity(cls, sig_name) is None \
                        and sig_name not in NATIVE_SIGNALS:
                    err(f"{f.rel}:{line} await {m.group(1)}: "
                        f"{cls.class_name or cls.rel} no declara {sig_name}")

# (expr as Tipo).metodo( / .miembro sobre clase del proyecto
for f in gd_files:
    for m in re.finditer(
            r"\bas[ \t]+([A-Za-z_]\w*)\)\.(\w+)([ \t]*\()?", f.code):
        typ, member = m.group(1), m.group(2)
        if typ not in by_class:
            stats["casts_nativos"] += 1
            continue
        stats["casts_proyecto"] += 1
        if lookup(by_class[typ], member) is None \
                and member not in NATIVE_MEMBERS:
            err(f"{f.rel}:{f.line_of(m.start())} (… as {typ}).{member} "
                f"no existe en {typ}")


# claves StringName de audio contra las tablas del AudioManager
# (patrón ui_confirm: clave inexistente = silencio sin error)
def table_keys(rel: str, const_name: str) -> set[str]:
    f = next(x for x in gd_files if x.rel == rel)
    m = re.search(rf"const {const_name}[^=]*=\s*\{{", f.code)
    if not m:
        err(f"{rel}: no se encontró la tabla {const_name}")
        return set()
    block = f.code[m.end():match_paren(f.code, m.end() - 1)]
    return {f.strings[int(i)][1]
            for i in re.findall(r"&__STR(\d+)__\s*:", block)}


AUDIO_TABLES = {
    "play_sfx": table_keys("src/audio/audio_manager.gd", "SFX_PATHS"),
    "play_ui": table_keys("src/audio/audio_manager.gd", "SFX_PATHS"),
    "set_music_state": table_keys("src/audio/audio_manager.gd",
                                  "MUSIC_PATHS"),
    "set_ambience": table_keys("src/audio/audio_manager.gd",
                               "AMBIENCE_PATHS"),
}
for f in gd_files:
    for m in re.finditer(
            r"\b(play_sfx|play_ui|set_music_state|set_ambience)[ \t]*\(",
            f.code):
        open_pos = f.code.index("(", m.start())
        args = f.code[open_pos + 1:match_paren(f.code, open_pos)]
        keys = [f.strings[int(i)][1]
                for i in re.findall(r"&__STR(\d+)__", args)]
        if not keys:
            stats["claves_audio_dinamicas"] += 1
            continue
        for key in keys:
            stats["claves_audio"] += 1
            if key not in AUDIO_TABLES[m.group(1)]:
                err(f"{f.rel}:{f.line_of(m.start())} {m.group(1)}"
                    f"(&\"{key}\") no existe en la tabla del "
                    f"AudioManager (silencio)")

# tablas de iconos/hints del HUD contra ids de los catálogos
def catalog_ids(rel: str) -> set[str]:
    f = next(x for x in gd_files if x.rel == rel)
    m = re.search(r"const ORDER[^=]*=\s*\[", f.code)
    if m:
        block = f.code[m.end():match_paren(f.code, m.end() - 1)]
        return {f.strings[int(i)][1]
                for i in re.findall(r"&__STR(\d+)__", block)}
    return {f.strings[int(i)][1] for i in
            re.findall(r"__STR\d+__\s*:\s*&__STR(\d+)__", f.code)}



HUD_TABLES = [
    ("HINTS", "src/buildings/building_catalog.gd"),
    ("BUILDING_ICON_PATHS", "src/buildings/building_catalog.gd"),
    ("UNIT_ICON_PATHS", "src/military/unit_catalog.gd"),
    ("CARD_ICON_PATHS", "src/cards/card_catalog.gd"),
    ("RELIC_ICON_PATHS", "src/relics/relic_catalog.gd"),
]
for const_name, catalog_rel in HUD_TABLES:
    keys = table_keys("src/ui/hud.gd", const_name)
    ids = catalog_ids(catalog_rel)
    stats["tablas_hud_claves"] += len(keys)
    for key in sorted(keys - ids):
        err(f"src/ui/hud.gd {const_name}: clave {key} no es id de "
            f"{catalog_rel}")
    for missing in sorted(ids - keys):
        warn("tabla-hud-incompleta",
             f"src/ui/hud.gd {const_name}: falta el id {missing} de "
             f"{catalog_rel} (quedará sin icono/pista)")


# claves de sprite construidas por prefijo + id de catálogo
SPRITE_KEYS = table_keys("src/world/board_view.gd", "SPRITE_PATHS")
for prefix, catalog_rel in [
        ("building_", "src/buildings/building_catalog.gd"),
        ("military_", "src/military/unit_catalog.gd"),
        ("enemy_", "src/enemies/enemy_catalog.gd"),
        ("boss_", "src/bosses/boss_catalog.gd"),
        ("creature_", "src/enemies/fauna_catalog.gd"),
        ("dungeon_", "src/dungeons/dungeon_catalog.gd")]:
    for type_id in sorted(catalog_ids(catalog_rel)):
        stats["claves_sprite_prefijo"] += 1
        if prefix + type_id not in SPRITE_KEYS:
            err(f"src/world/board_view.gd SPRITE_PATHS: falta "
                f"{prefix}{type_id} (id de {catalog_rel})")
# tamaños de sprite por id
for const_name, catalog_rel in [
        ("BUILDING_SPRITE_SIZE", "src/buildings/building_catalog.gd"),
        ("UNIT_SPRITE_SIZE", "src/military/unit_catalog.gd"),
        ("CREATURE_SPRITE_SIZE", "src/enemies/fauna_catalog.gd")]:
    keys = table_keys("src/world/board_view.gd", const_name)
    for missing in sorted(catalog_ids(catalog_rel) - keys):
        warn("tabla-sprite-incompleta",
             f"src/world/board_view.gd {const_name}: falta {missing}")


# señales declaradas: ¿se emiten? ¿alguien escucha? (EventBus es un bus
# de salida: no exige oyentes, pero sí emisión)
_corpus_code = "\n".join(f.code for f in gd_files)
_emit_counts = Counter(re.findall(r"\b(\w+)\.emit[ \t]*\(", _corpus_code))
_connect_counts = Counter(
    re.findall(r"\b(\w+)\.connect[ \t]*\(", _corpus_code))
_pair_signal_counts = Counter(
    x.strings[int(mm.group(1))][1]
    for x in gd_files
    for mm in re.finditer(r"\[&__STR(\d+)__,\s*_on_\w+\]", x.code))
_string_connect_counts = Counter(
    x.strings[int(mm.group(1))][1]
    for x in gd_files
    for mm in re.finditer(
        r"\.connect[ \t]*\([ \t]*&?__STR(\d+)__", x.code))
for f in gd_files:
    for sig_name in f.signals:
        stats["senales_declaradas"] += 1
        emits = _emit_counts[sig_name]
        conns = _connect_counts[sig_name] + _string_connect_counts[sig_name]
        pair_conns = _pair_signal_counts[sig_name]
        if emits == 0:
            warn("senal-nunca-emitida",
                 f"{f.rel}: señal {sig_name} declarada y nunca emitida")
        if conns + pair_conns == 0 and f.rel != "src/core/event_bus.gd":
            warn("senal-sin-oyente",
                 f"{f.rel}: señal {sig_name} emitida sin oyente "
                 f"(informativa o cableado pendiente)")

# ------------------------------------------------- 5. botones
BUTTON_TYPES = ("Button", "CheckBox", "CheckButton", "OptionButton",
                "LinkButton", "TextureButton", "MenuButton")
BUTTON_SIGNALS = ("pressed", "toggled", "item_selected", "button_down",
                  "button_up", "id_pressed", "index_pressed")
for f in gd_files:
    code = f.code
    connected_receivers = set(re.findall(
        r"(\w+)\.(?:" + "|".join(BUTTON_SIGNALS) + r")\.connect\s*\(", code))
    # helpers que conectan el Callable recibido: make_button/_make_button
    # y _make_check/_make_option/_make_slider devuelven control conectado
    for m in re.finditer(
            r"(?m)^\s*(?:var\s+)?(\w+)(?:\s*:\s*\w+)?\s*=\s*"
            r"(?:\w+\.)?(_make_button|make_button|_make_check|_make_option|"
            r"_make_slider)\s*\(", code):
        stats["botones_helper"] += 1
    for m in re.finditer(
            r"(?m)^\s*(?:var\s+)?(\w+)(?:\s*:\s*\w+)?\s*=\s*(" +
            "|".join(BUTTON_TYPES) + r")\.new\s*\(", code):
        var, btype = m.group(1), m.group(2)
        line = f.line_of(m.start())
        stats["botones_creados"] += 1
        if var in connected_receivers:
            stats["botones_conectados"] += 1
            continue
        # ¿se pasa a un helper / se guarda en colección que luego conecta
        # en bucle (for b in [...]: b.pressed.connect)?
        uses = len(re.findall(rf"\b{re.escape(var)}\b", code))
        passed_on = re.search(
            rf"\b\w+\s*\([^)]*\b{re.escape(var)}\b", code) or re.search(
            rf"[\[{{][^\]}}]*\b{re.escape(var)}\b", code)
        loop_connects = re.search(
            r"for\s+(\w+)[^\n]*:\s*\n(?:[^\n]*\n){0,3}?\s*\1\.(?:"
            + "|".join(BUTTON_SIGNALS) + r")\.connect", code)
        if passed_on and loop_connects:
            stats["botones_conectados_bucle"] += 1
            warn("boton-bucle",
                 f"{f.rel}:{line} {btype} {var}: conexión por bucle sobre "
                 f"colección (verificado por patrón, no por identidad)")
        elif uses <= 2:
            err(f"{f.rel}:{line} {btype} {var} creado sin conexión "
                f"pressed/toggled/item_selected ni uso posterior")
        else:
            err(f"{f.rel}:{line} {btype} {var} creado sin conexión "
                f"pressed/toggled/item_selected detectable")
    # sliders y LineEdit: mismo criterio (value_changed/text_*)
    for m in re.finditer(
            r"(?m)^\s*(?:var\s+)?(\w+)(?:\s*:\s*\w+)?\s*=\s*"
            r"(HSlider|VSlider|LineEdit|SpinBox)\.new\s*\(", code):
        var, btype = m.group(1), m.group(2)
        stats["controles_creados"] += 1
        if re.search(rf"\b{re.escape(var)}\.(value_changed|text_changed|"
                     rf"text_submitted)\.connect\s*\(", code) \
                or (btype == "LineEdit" and re.search(
                    rf"\b{re.escape(var)}\.text\b", code)):
            stats["controles_conectados"] += 1
        else:
            err(f"{f.rel}:{f.line_of(m.start())} {btype} {var} sin "
                f"conexión value_changed/text_changed detectable")
for tscn in tscn_files:
    txt = tscn.read_text(encoding="utf-8")
    for m in re.finditer(r'\[node name="(\w+)" type="(\w+)"', txt):
        if m.group(2) in BUTTON_TYPES:
            stats["botones_escena"] += 1
            if f'from="{m.group(1)}"' not in txt and "pressed" not in txt:
                err(f"{tscn.relative_to(ROOT)}: botón de escena "
                    f"{m.group(1)} sin [connection]")

# ------------------------------------------------- 6. higiene y textos
PROMISE_RE = re.compile(
    r"próximamente|proximamente|en breve|no implementad|pendiente de|"
    r"fase \d|demo\b|placeholder|en desarrollo|muy pronto|coming soon",
    re.I)
for f in gd_files:
    for i, raw_line in enumerate(f.lines, 1):
        if re.search(r"\b(TODO|FIXME|XXX|HACK)\b", raw_line):
            stats["todo_fixme"] += 1
            warn("todo", f"{f.rel}:{i} {raw_line.strip()[:100]}")
    for m in re.finditer(r"(?<![\w\.])print\w*\s*\(", f.code):
        stats["print_debug"] += 1
        warn("print", f"{f.rel}:{f.line_of(m.start())} print de depuración")
    for line, value in f.strings:
        if PROMISE_RE.search(value) and len(value) > 3:
            stats["textos_promesa"] += 1
            warn("texto-promesa",
                 f"{f.rel}:{line} texto promete algo por verificar: "
                 f"«{value[:90]}»")
    # acciones de Input
    for m in re.finditer(
            r"(?:is_action_pressed|is_action_just_pressed|"
            r"is_action_just_released|get_action_strength|"
            r"action_press|action_release)\s*\(\s*&?__STR(\d+)__", f.code):
        action = f.strings[int(m.group(1))][1]
        stats["acciones_input"] += 1
        if action not in input_actions and not action.startswith("ui_"):
            err(f"{f.rel}:{f.line_of(m.start())} acción Input "
                f"«{action}» no declarada en project.godot")
    for m in re.finditer(r"Input\.get_vector\s*\(([^)]*)\)", f.code, re.S):
        for sm in re.finditer(r"__STR(\d+)__", m.group(1)):
            action = f.strings[int(sm.group(1))][1]
            stats["acciones_input"] += 1
            if action not in input_actions and not action.startswith("ui_"):
                err(f"{f.rel}:{f.line_of(m.start())} acción Input "
                    f"«{action}» (get_vector) no declarada")

# rutas $Nodo contra escenas que adjuntan el script
scene_nodes: dict[str, set[str]] = {}
script_scene: dict[str, str] = {}
for tscn in tscn_files:
    txt = tscn.read_text(encoding="utf-8")
    ext = dict(re.findall(
        r'\[ext_resource[^\]]*path="res://([^"]+)"[^\]]*id="([^"]+)"', txt))
    ext = {v: k for k, v in ext.items()}
    nodes = set()
    for m in re.finditer(r'\[node name="([^"]+)"(?:[^\]]*parent="([^"]*)")?', txt):
        parent = m.group(2)
        nodes.add(m.group(1) if not parent or parent == "."
                  else f"{parent}/{m.group(1)}")
    for m in re.finditer(
            r'\[node name="([^"]+)"[^\]]*\]\nscript = ExtResource\("([^"]+)"\)',
            txt):
        if m.group(2) in ext:
            script_scene[ext[m.group(2)]] = str(tscn.relative_to(ROOT))
            scene_nodes[ext[m.group(2)]] = nodes
for f in gd_files:
    if f.rel not in scene_nodes:
        continue
    for m in re.finditer(r"(?<![\w\$])\$([A-Za-z_]\w*(?:/[A-Za-z_]\w*)*)", f.code):
        stats["rutas_nodo"] += 1
        if m.group(1) not in scene_nodes[f.rel]:
            err(f"{f.rel}:{f.line_of(m.start())} ${m.group(1)} no existe "
                f"en {script_scene[f.rel]}")

# funciones muertas evidentes: nombre no citado en ningún otro sitio
corpus_words = Counter(re.findall(
    r"\b\w+\b", "\n".join(f.code for f in gd_files)))
corpus_strings = " ".join(v for f in gd_files for _, v in f.strings)
for f in gd_files:
    for name, info in f.funcs.items():
        if name in VIRTUALS or name == "_init":
            continue
        uses = corpus_words[name]
        uses += corpus_strings.count(name)
        if uses <= 1:
            stats["funciones_muertas"] += 1
            warn("funcion-muerta",
                 f"{f.rel}:{info['line']} {name}() nunca llamada ni "
                 f"conectada (¿API pública prevista o código muerto?)")
        else:
            stats["funciones_usadas"] += 1

# ------------------------------------------------- informe
print("=== AUDITORÍA GDSCRIPT QA FASE 9 ===")
for key in sorted(stats):
    print(f"  {key}: {stats[key]}")
print(f"\nERRORES: {len(errors)} ({len(set(errors))} únicos)")
for e, n in Counter(errors).most_common():
    print(f"  [ERROR] {e}" + (f"  (×{n})" if n > 1 else ""))
by_cat = Counter(cat for cat, _ in warnings)
print(f"\nAVISOS: {len(warnings)} en {len(by_cat)} categorías")
for cat, n in by_cat.most_common():
    print(f"  {cat}: {n}")
    shown = [msg for c, msg in warnings if c == cat]
    for msg in (shown if FULL else shown[:5]):
        print(f"    - {msg}")
    if not FULL and len(shown) > 5:
        print(f"    … y {len(shown) - 5} más (--full para verlos)")
sys.exit(1 if errors else 0)
