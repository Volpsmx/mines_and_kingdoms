class_name BoardView
extends Node2D
## Dibujo del mundo con sprites (módulo world, presentación).
## Fase 5: entradas de mazmorra descubiertas en el exterior e
## interior jugable (suelo/muro, visible/explorado/no visto,
## trampas reveladas y números exactos, cofres, salida, enemigos
## visibles, guardián con barra/fase/telegrafía, insignia de
## nivel de unidad y puerta de muralla orientada). La escena
## principal pasa snapshots ya filtrados por niebla/visibilidad:
## esta vista nunca recibe enemigos ni trampas no visibles.
##
## SPRITES INTEGRADOS (Fase 3, docs/10-sprites.md y
## docs/11-integracion-sprites.md): el arte principal es el set
## dark/grimdark de assets/sprites/ (edificios, tiles de terreno,
## decoración, recursos, personajes por rol y criaturas por tipo),
## precargado una vez en _ready() y dibujado con Y-sort por base
## (edificios altos tapan lo que tienen detrás; trabajadores,
## criaturas, árboles y montañas se ordenan contra ellos). Donde
## un sprite falta en disco o no alcanza legibilidad, el dibujo
## por código de esta misma vista queda como respaldo pieza por
## pieza, sin errores. Estándar visual del usuario ("que no se
## vean genéricos" + estilo oscuro): identidad FANTASÍA OSCURA /
## GRIMDARK, no solo iluminación baja. Legibilidad dura: números
## en placa clara sobre el terreno dark, bandera roja y
## fantasma/selección inconfundibles. Los overlays por código que
## se conservan (niebla con borde orgánico, mezcla entre biomas,
## agua animada, andamios de obra, daño, barras) complementan a
## los sprites, no los sustituyen.
##
## No decide reglas: lee GridData + WorldData + DiscoveryRegistry y
## snapshots de presentación de la sim (diccionarios normalizados por
## la escena principal; ver set_buildings/set_workers). El desgaste
## de caminos es solo presentación (registro local de paso por
## casilla); no toca la lógica ni su determinismo.
##
## Fauna cazable (addendum Fase 3): cada tipo de la sim se mapea a
## una criatura del set (brumol→ciervo sombrío,
## barrocolmillos→jabalí acorazado, sombraulla→lobo de niebla,
## cristaluna→luminiscente); sin sprite, respaldo por código con
## un dibujante por tipo. La lógica pura no sabe de píxeles y no
## se toca: la huella lógica sigue siendo 1×1 por edificio y el
## sprite, más grande, solo sobresale visualmente con Y-sort.
##
## Rendimiento: un solo Node2D, texturas precargadas en _ready()
## (nunca carga por frame), recorte a lo visible (terreno y
## entidades con margen por sprites altos) y nivel de detalle por
## zoom. Los tiles de terreno se voltean en 4 variantes
## precargadas para romper la repetición. La escena principal
## redibuja:
## - cada frame solo mientras hay trabajadores en movimiento
##   (interpolación visual entre ticks);
## - a ~8 fps si hay animación visible (agua/río/humo) sin
##   trabajadores en movimiento;
## - en reposo, solo tras cambios reales.
## Coste honesto: cada redibujo repinta las casillas visibles
## (máximo el tablero entero, 64×48, con detalle reducido por LOD).

const CELL_SIZE: float = 32.0

## Registro de sprites del set dark (docs/10-sprites.md). Rutas
## literales: el validador comprueba que cada res:// existe.
## Clave -> PNG; lo que falte en disco cae al respaldo por código.
const SPRITE_PATHS: Dictionary = {
	&"building_command_center": "res://assets/sprites/edificio_centro_mando.png",
	&"building_house": "res://assets/sprites/edificio_casa.png",
	&"building_warehouse": "res://assets/sprites/edificio_almacen.png",
	&"building_farm": "res://assets/sprites/edificio_granja.png",
	&"building_mine": "res://assets/sprites/edificio_mina.png",
	&"building_barracks": "res://assets/sprites/edificio_cuartel.png",
	&"building_defensive_tower": "res://assets/sprites/edificio_torre_defensa.png",
	&"building_wall": "res://assets/sprites/edificio_muralla_recta.png",
	&"building_wall_corner": "res://assets/sprites/edificio_muralla_esquina.png",
	&"building_wall_gate": "res://assets/sprites/edificio_muralla_puerta.png",
	&"building_workshop": "res://assets/sprites/edificio_taller.png",
	&"building_smithy": "res://assets/sprites/edificio_herreria.png",
	&"building_watchtower": "res://assets/sprites/edificio_torre_vigilancia.png",
	&"building_camp": "res://assets/sprites/edificio_campamento.png",
	&"terrain_plains": "res://assets/sprites/terreno_pradera.png",
	&"terrain_path": "res://assets/sprites/terreno_camino_piedra.png",
	&"terrain_water": "res://assets/sprites/terreno_agua.png",
	&"terrain_coast": "res://assets/sprites/terreno_costa_arena.png",
	&"terrain_desert": "res://assets/sprites/terreno_desierto.png",
	&"terrain_snow": "res://assets/sprites/terreno_nieve.png",
	&"terrain_swamp": "res://assets/sprites/terreno_pantano.png",
	&"decor_tree_1": "res://assets/sprites/decoracion_arbol_frondoso_1.png",
	&"decor_tree_2": "res://assets/sprites/decoracion_arbol_frondoso_2.png",
	&"decor_tree_3": "res://assets/sprites/decoracion_arbol_frondoso_3.png",
	&"decor_pine_1": "res://assets/sprites/decoracion_pino_1.png",
	&"decor_pine_2": "res://assets/sprites/decoracion_pino_2.png",
	&"decor_rock": "res://assets/sprites/decoracion_roca_grande.png",
	&"decor_mountain": "res://assets/sprites/decoracion_montana_nevada.png",
	&"decor_bush": "res://assets/sprites/decoracion_arbustos.png",
	&"resource_wood": "res://assets/sprites/recurso_madera.png",
	&"resource_stone": "res://assets/sprites/recurso_piedra.png",
	&"resource_iron": "res://assets/sprites/recurso_hierro.png",
	&"resource_gold": "res://assets/sprites/recurso_oro.png",
	&"resource_food": "res://assets/sprites/recurso_alimentos.png",
	&"resource_crystal": "res://assets/sprites/recurso_cristal_magico.png",
	&"unit_worker": "res://assets/sprites/unidad_trabajador.png",
	&"unit_worker_logs": "res://assets/sprites/unidad_trabajador_troncos.png",
	&"unit_worker_pick": "res://assets/sprites/unidad_trabajador_pico.png",
	&"unit_lumberjack": "res://assets/sprites/unidad_lenador.png",
	&"unit_miner": "res://assets/sprites/unidad_minero.png",
	&"unit_farmer": "res://assets/sprites/unidad_granjero.png",
	&"unit_smith": "res://assets/sprites/unidad_herrero.png",
	&"unit_builder": "res://assets/sprites/unidad_constructor.png",
	&"unit_foreman": "res://assets/sprites/unidad_capataz.png",
	# Cazador aldeano de Fase 3 (capucha verde, arco a la espalda):
	# pieza propia desde la integración de Fase 4, distinta del
	# explorador militar (military_explorador, ballesta y bufanda roja).
	&"unit_hunter": "res://assets/sprites/personaje_cazador.png",
	&"unit_guard": "res://assets/sprites/unidad_guardia.png",
	&"unit_elder": "res://assets/sprites/unidad_anciano.png",
	&"unit_merchant": "res://assets/sprites/unidad_mercader.png",
	&"unit_villager": "res://assets/sprites/unidad_aldeana.png",
	&"unit_child": "res://assets/sprites/unidad_nino.png",
	&"creature_brumol": "res://assets/sprites/criatura_ciervo_sombrio.png",
	&"creature_barrocolmillos": "res://assets/sprites/criatura_jabali_acorazado.png",
	&"creature_sombraulla": "res://assets/sprites/criatura_lobo_niebla.png",
	&"creature_cristaluna": "res://assets/sprites/criatura_luminiscente.png",
	# Fase 4: sprites de ejército/enemigos/jefe (docs/13-sprites-
	# fase4.md); si un PNG faltara se usa el respaldo por código
	# (y el guardia de Fase 3 para el guerrero).
	&"military_guerrero": "res://assets/sprites/unidad_guerrero.png",
	&"military_arquero": "res://assets/sprites/unidad_arquero.png",
	&"military_explorador": "res://assets/sprites/unidad_explorador.png",
	&"military_lancero": "res://assets/sprites/unidad_lancero.png",
	&"military_caballeria": "res://assets/sprites/unidad_caballeria.png",
	&"military_mago": "res://assets/sprites/unidad_mago.png",
	&"enemy_trasgo": "res://assets/sprites/enemigo_trasgo.png",
	&"enemy_orco": "res://assets/sprites/enemigo_orco.png",
	&"enemy_esqueleto": "res://assets/sprites/enemigo_esqueleto.png",
	&"enemy_troll": "res://assets/sprites/enemigo_troll.png",
	&"enemy_arana": "res://assets/sprites/enemigo_arana.png",
	&"enemy_bestia": "res://assets/sprites/enemigo_bestia.png",
	&"boss_vorath": "res://assets/sprites/jefe_vorath.png",
	&"boss_dragon_ceniza": "res://assets/sprites/jefe_dragon_ceniza.png",
	# Fase 5: puerta (sprite existente reutilizado), entradas,
	# interior y guardianes (docs/15-sprites-fase5.md).
	&"building_gate": "res://assets/sprites/edificio_muralla_puerta.png",
	&"dungeon_cripta_bosque": "res://assets/sprites/mazmorra_cripta_bosque.png",
	&"dungeon_mina_abandonada": "res://assets/sprites/mazmorra_mina_abandonada.png",
	&"dungeon_templo_pantano": "res://assets/sprites/mazmorra_templo_pantano.png",
	&"dungeon_tumba_desierto": "res://assets/sprites/mazmorra_tumba_desierto.png",
	&"dungeon_floor": "res://assets/sprites/mazmorra_suelo.png",
	&"dungeon_wall": "res://assets/sprites/mazmorra_muro.png",
	&"dungeon_chest": "res://assets/sprites/mazmorra_cofre.png",
	&"dungeon_trap": "res://assets/sprites/mazmorra_trampa.png",
	&"dungeon_exit": "res://assets/sprites/mazmorra_salida.png",
	&"guardian_cripta": "res://assets/sprites/guardian_cripta.png",
	&"guardian_mina": "res://assets/sprites/guardian_mina.png",
	&"guardian_pantano": "res://assets/sprites/guardian_pantano.png",
	&"guardian_tumba": "res://assets/sprites/guardian_tumba.png",
}
## Tamaño de dibujo (px, lienzo cuadrado) por edificio. La huella
## lógica sigue 1×1; el sprite sobresale y se ordena por Y-sort.
const BUILDING_SPRITE_SIZE: Dictionary = {
	&"command_center": 92.0, &"house": 62.0, &"warehouse": 64.0,
	&"farm": 68.0, &"mine": 66.0, &"barracks": 68.0,
	&"defensive_tower": 54.0, &"wall": 42.0, &"gate": 56.0,
	&"workshop": 62.0,
	&"smithy": 62.0, &"watchtower": 48.0,
}
const CREATURE_SPRITE_SIZE: Dictionary = {
	&"brumol": 46.0, &"barrocolmillos": 52.0,
	&"sombraulla": 48.0, &"cristaluna": 42.0,
}
## Tamaño de dibujo Fase 4 (docs/13-sprites-fase4.md): la escala
## relativa la da este tamaño, no el lienzo (el trasgo llena su
## lienzo igual que el troll). Humanos 36-38, caballería 54,
## trasgo 27, orco 46, araña 54, troll/bestia 58, Vorath 108
## (rango sugerido 100-115; con margen de recorte de 3 casillas
## sigue entrando en la pasada de entidades).
const UNIT_SPRITE_SIZE: Dictionary = {
	&"guerrero": 36.0, &"arquero": 36.0, &"explorador": 36.0,
	&"lancero": 38.0, &"caballeria": 54.0, &"mago": 38.0,
}
const ENEMY_SPRITE_SIZE: Dictionary = {
	&"trasgo": 27.0, &"orco": 46.0, &"esqueleto": 36.0,
	&"troll": 58.0, &"arana": 54.0, &"bestia": 58.0,
	&"vorath": 108.0, &"dragon_ceniza": 152.0,
}
## Tamaños de dibujo Fase 5 (docs/15): entrada 2x2 casillas,
## guardián 100-115 px como Vorath, cofre 40-56, salida 56-72.
const DUNGEON_ENTRANCE_SIZE: float = 64.0
const GUARDIAN_SPRITE_SIZE: float = 108.0
const DUNGEON_CHEST_SIZE: float = 44.0
const DUNGEON_EXIT_SIZE: float = 60.0
## Guardián por tipo de mazmorra (mapa semántico documentado en
## docs/14-validacion-fase5.md; el id lógico del guardián es otro).
const GUARDIAN_SPRITE_KEYS: Dictionary = {
	&"cripta_bosque": &"guardian_cripta",
	&"mina_abandonada": &"guardian_mina",
	&"templo_pantano": &"guardian_pantano",
	&"tumba_desierto": &"guardian_tumba",
}
## Pivote de base del manifiesto (Y-sort): la base del sprite
## queda al 97 % del alto del lienzo.
const SPRITE_BASE_PIVOT: float = 0.97

const BIOME_COLORS: Array[Color] = [
	Color(0.30, 0.40, 0.20),  # pradera
	Color(0.16, 0.30, 0.16),  # bosque
	Color(0.36, 0.35, 0.34),  # montaña
	Color(0.62, 0.65, 0.70),  # nieve
	Color(0.58, 0.47, 0.32),  # desierto
	Color(0.22, 0.30, 0.22),  # pantano
	Color(0.06, 0.20, 0.28),  # agua
	Color(0.56, 0.49, 0.36),  # costa
	Color(0.09, 0.30, 0.38),  # río
]
const COLOR_FOG_A: Color = Color(0.05, 0.06, 0.09)
const COLOR_FOG_B: Color = Color(0.07, 0.08, 0.12)
const COLOR_GRID_LINE: Color = Color(0.04, 0.05, 0.04, 0.22)
const COLOR_FLAG: Color = Color(0.72, 0.12, 0.11)
const COLOR_POLE: Color = Color(0.15, 0.12, 0.09)
const COLOR_DANGER: Color = Color(0.10, 0.08, 0.09)
const COLOR_EXPLODED: Color = Color(0.62, 0.14, 0.10)
const COLOR_HOVER: Color = Color(0.85, 0.87, 0.90, 0.25)
const COLOR_PLATE: Color = Color(0.88, 0.83, 0.70, 0.88)
const COLOR_OUTLINE: Color = Color(0.08, 0.07, 0.06)
const COLOR_SHADOW: Color = Color(0.03, 0.04, 0.05, 0.30)
const COLOR_WOOD_LIGHT: Color = Color(0.48, 0.35, 0.22)
const COLOR_WOOD: Color = Color(0.38, 0.26, 0.16)
const COLOR_WOOD_DARK: Color = Color(0.26, 0.18, 0.11)
const COLOR_STONE: Color = Color(0.42, 0.41, 0.40)
const COLOR_STONE_DARK: Color = Color(0.28, 0.27, 0.27)
const COLOR_STONE_LIGHT: Color = Color(0.56, 0.54, 0.50)
const COLOR_ROOF_RED: Color = Color(0.45, 0.20, 0.14)
const COLOR_ROOF_ORANGE: Color = Color(0.52, 0.28, 0.15)
const COLOR_SELECT: Color = Color(0.85, 0.66, 0.25)
const COLOR_WINDOW_LIT: Color = Color(0.98, 0.72, 0.32)
# Tonos joya oscuros sobre placa clara: legibles y distinguibles.
const NUMBER_COLORS: Array[Color] = [
	Color(0.10, 0.22, 0.62), Color(0.10, 0.42, 0.18),
	Color(0.66, 0.14, 0.10), Color(0.24, 0.12, 0.52),
	Color(0.52, 0.24, 0.06), Color(0.06, 0.44, 0.48),
	Color(0.08, 0.08, 0.09), Color(0.32, 0.32, 0.34),
]
const RESOURCE_PIP_COLORS: Array[Color] = [
	Color.TRANSPARENT,
	Color(0.62, 0.44, 0.26), Color(0.58, 0.58, 0.60),
	Color(0.80, 0.42, 0.20), Color(0.85, 0.64, 0.20),
	Color(0.55, 0.66, 0.34), Color(0.25, 0.66, 0.72),
]

var game: MinesweeperGame
var world: WorldData
var registry: DiscoveryRegistry
## Al perder se muestran todos los peligros (solo presentación).
var show_dangers: bool = false
## Al ganar se marcan visualmente los peligros restantes.
var show_won_flags: bool = false
var hover_cell: Vector2i = Vector2i(-1, -1)

## Snapshots de la sim (Fase 3), normalizados por game.gd:
## edificio: {instance_id, building_id, cell, state ("site"/"built"),
## level, hp, hp_max, progress, work_total, upgrading}.
## trabajador: {id, pos (Vector2 en casillas), state, carry,
## carry_resource, carry_capacity, hp, hp_max, task_type, dir}.
var buildings: Array[Dictionary] = []
var workers: Array[Dictionary] = []
## Criaturas: {id, type_id, pos (Vector2 en casillas), dir, moving,
## hp, hp_max}. Normalizadas por game.gd desde la sim.
var creatures: Array[Dictionary] = []
## Fase 4: unidades {id, type_id, pos, dir, moving, hp, hp_max,
## order, state}; enemigos igual + ai_state/boss_phase;
## proyectiles {pos, dir, source_type, faction}; impactos
## {pos, kind, age 0..1}; campamentos {id, cell}; marcadores de
## orden {cell, kind}. Posiciones en casillas (Vector2).
var units: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var impacts: Array[Dictionary] = []
var enemy_camps: Array[Dictionary] = []
var order_markers: Array[Dictionary] = []
var selected_unit_ids: Array[int] = []
var selected_enemy_id: int = -1
## Rectángulo de arrastre de selección (px de tablero).
var drag_select_rect: Rect2 = Rect2()
var drag_select_active: bool = false
## Golpe telegrafiado de Vorath: casilla y ticks restantes.
var boss_slam_cell: int = -1
var boss_slam_ticks: int = 0
## Fase 8: aliento telegrafiado del dragón y marcador de tutorial.
var dragon_breath_cell: int = -1
var dragon_breath_ticks: int = 0
var tutorial_cell: int = -1
## Fase 5: entradas descubiertas {dungeon_id, cell, dungeon_type,
## name, danger_level, cleared}; interior activo (snapshot ya
## filtrado por game.gd) y objetivo de carta sobre el exterior.
var dungeon_entrances: Array[Dictionary] = []
var selected_dungeon_id: int = -1
var dungeon_mode: bool = false
var dungeon_snapshot: Dictionary = {}
var selected_dungeon_enemy_id: int = -1
var card_target_cell: int = -1
var card_target_radius: int = 0
var _dungeon_entrance_cells: Dictionary = {}
var selected_building_id: int = -1
var selected_worker_id: int = -1
var selected_creature_id: int = -1
## Fantasma de construcción: casilla bajo el cursor en modo
## construcción, edificio elegido y validez según el validador.
var ghost_cell: Vector2i = Vector2i(-1, -1)
var ghost_building_id: StringName = &""
var ghost_valid: bool = false
## Reloj de animación de presentación (segundos). Lo avanza la
## escena principal solo cuando la sim no está en pausa; alimenta
## agua, humo, banderas y el ciclo de caminar/trabajar.
var anim_time: float = 0.0

var _building_cells: Dictionary = {}  # cell idx -> snapshot
## Desgaste de caminos (solo presentación): cell idx -> 0..1.
var _wear: Dictionary = {}
var _detail: bool = true
var _visible_has_water: bool = false
var _visible_has_smoke: bool = false
## Sprites precargados: clave -> Texture2D (solo los que existen).
var _sprites: Dictionary = {}
## Variantes volteadas de tiles: clave -> [orig, flip_x, flip_y, xy].
var _terrain_variants: Dictionary = {}

var _font: Font
## Fase 6: presupuesto de efectos por calidad (0 baja, 1 media,
## 2 alta). Solo presentación; nunca altera snapshots ni reglas.
var quality_level: int = 2
## Fase 7, accesibilidad: placa casi blanca, número casi negro y
## fuente mayor. Solo presentación.
var high_contrast_numbers: bool = false
var floating_damage_enabled: bool = true
var ambient_particles_enabled: bool = true
var presentation_paused: bool = false
var _particles: Array[Dictionary] = []
var _floating_texts: Array[Dictionary] = []
var _death_ghosts: Array[Dictionary] = []
var _hp_memory: Dictionary = {}
var _ambient_accumulator: float = 0.0
var _dust_accumulator: float = 0.0
var _ambient_redraw_accumulator: float = 0.0


func _ready() -> void:
	_font = DarkTheme.font()
	# Acabado pictórico del set: filtrado lineal, no nearest.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_load_sprites()


## Precarga única de todo el set (nunca por frame). Lo que no
## exista en disco simplemente no entra y su pieza usa el respaldo
## por código. Los tiles generan 4 variantes volteadas para que
## la repetición por casilla no se lea como patrón.
func _load_sprites() -> void:
	_sprites.clear()
	_terrain_variants.clear()
	for key: StringName in SPRITE_PATHS:
		var path: String = SPRITE_PATHS[key]
		if not ResourceLoader.exists(path):
			continue
		var resource: Resource = load(path)
		if resource is Texture2D:
			_sprites[key] = resource as Texture2D
	for key: StringName in _sprites:
		if not String(key).begins_with("terrain_"):
			continue
		var base: Texture2D = _sprites[key]
		var variants: Array[Texture2D] = [base, base, base, base]
		var image: Image = base.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			var flip_x: Image = image.duplicate() as Image
			flip_x.flip_x()
			var flip_y: Image = image.duplicate() as Image
			flip_y.flip_y()
			var flip_xy: Image = image.duplicate() as Image
			flip_xy.flip_x()
			flip_xy.flip_y()
			variants[1] = ImageTexture.create_from_image(flip_x)
			variants[2] = ImageTexture.create_from_image(flip_y)
			variants[3] = ImageTexture.create_from_image(flip_xy)
		_terrain_variants[key] = variants


func _sprite(key: StringName) -> Texture2D:
	return _sprites.get(key, null)


## Rectángulo de dibujo de un sprite cuadrado anclado por su base
## (pivote 0.97 del manifiesto) sobre base_center.
func _sprite_rect(base_center: Vector2, size: float) -> Rect2:
	return Rect2(base_center + Vector2(-size * 0.5,
			-size * SPRITE_BASE_PIVOT), Vector2(size, size))


## Dibuja un sprite anclado por base, con volteo horizontal
## opcional (dirección de marcha) y tinte.
func _draw_sprite(key: StringName, base_center: Vector2,
		size: float, modulate: Color = Color.WHITE,
		flip: bool = false) -> bool:
	var texture: Texture2D = _sprite(key)
	if texture == null:
		return false
	if flip:
		draw_set_transform(base_center, 0.0, Vector2(-1.0, 1.0))
		draw_texture_rect(texture,
				_sprite_rect(Vector2.ZERO, size), false, modulate)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect(texture,
				_sprite_rect(base_center, size), false, modulate)
	return true


## Tamaño en px de la vista activa (exterior o interior).
func board_pixel_size() -> Vector2:
	if dungeon_mode and not dungeon_snapshot.is_empty():
		return Vector2(int(dungeon_snapshot.get("width", 0)),
				int(dungeon_snapshot.get("height", 0))) * CELL_SIZE
	if game == null:
		return Vector2.ZERO
	return Vector2(game.grid.width, game.grid.height) * CELL_SIZE


## Casilla bajo un punto en coordenadas del mundo, o (-1,-1) fuera.
func cell_at_world(world_pos: Vector2) -> Vector2i:
	if game == null and not dungeon_mode:
		return Vector2i(-1, -1)
	var local: Vector2 = to_local(world_pos)
	var cell: Vector2i = Vector2i(
			floori(local.x / CELL_SIZE), floori(local.y / CELL_SIZE))
	if dungeon_mode and not dungeon_snapshot.is_empty():
		if cell.x >= 0 and cell.y >= 0 \
				and cell.x < int(dungeon_snapshot.get("width", 0)) \
				and cell.y < int(dungeon_snapshot.get("height", 0)):
			return cell
		return Vector2i(-1, -1)
	if game != null and game.grid.in_bounds(cell.x, cell.y):
		return cell
	return Vector2i(-1, -1)


## Marca el tablero como sucio; _process junta las peticiones para
## redibujar como máximo a ~30 fps (el redibujo completo es caro).
func refresh() -> void:
	if presentation_paused:
		queue_redraw()
	else:
		_redraw_requested = true


func set_presentation_options(quality: int,
		floating_damage: bool, ambient_particles: bool,
		high_contrast: bool = false) -> void:
	quality_level = clampi(quality, 0, 2)
	floating_damage_enabled = floating_damage
	ambient_particles_enabled = ambient_particles
	high_contrast_numbers = high_contrast
	if quality_level == 0:
		_particles.clear()
		_death_ghosts.clear()
	queue_redraw()


func spawn_burst_at_cell(cell_idx: int, color: Color,
		count: int = 14, dungeon: bool = false) -> void:
	if quality_level == 0 or cell_idx < 0:
		return
	var width: int = int(dungeon_snapshot.get("width", 0)) \
			if dungeon else (game.grid.width if game != null else 0)
	if width <= 0:
		return
	var cell: Vector2i = Vector2i(cell_idx % width, cell_idx / width)
	spawn_burst((Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE,
			color, count)


func spawn_burst(pos: Vector2, color: Color,
		count: int = 14) -> void:
	if quality_level == 0:
		return
	var budget: int = 90 if quality_level == 1 else 220
	var amount: int = mini(count if quality_level == 2
			else maxi(4, count / 2), maxi(0, budget - _particles.size()))
	for i: int in range(amount):
		var angle: float = randf() * TAU
		var speed: float = randf_range(18.0, 72.0)
		_particles.append({
			"pos": pos, "vel": Vector2(cos(angle), sin(angle)) * speed
					+ Vector2(0, -18),
			"age": 0.0, "life": randf_range(0.35, 0.85),
			"color": color, "size": randf_range(1.2, 3.2),
			"gravity": 72.0, "ambient": false,
		})
	queue_redraw()


func spawn_floating_text(pos: Vector2, text: String,
		color: Color = Color(0.98, 0.82, 0.42)) -> void:
	if not floating_damage_enabled or quality_level == 0:
		return
	if _floating_texts.size() > 36:
		_floating_texts.pop_front()
	_floating_texts.append({"pos": pos, "text": text,
			"color": color, "age": 0.0, "life": 0.95})
	queue_redraw()


func spawn_death_ghost(sprite_key: StringName, pos: Vector2,
		size: float, flip: bool = false) -> void:
	if quality_level == 0 or _sprite(sprite_key) == null:
		return
	_death_ghosts.append({"key": sprite_key, "pos": pos,
			"size": size, "flip": flip, "age": 0.0, "life": 0.72})
	spawn_burst(pos + Vector2(0, -size * 0.35),
			Color(0.72, 0.20, 0.16), 16)
	queue_redraw()


var _redraw_requested: bool = false


func _process(delta: float) -> void:
	if presentation_paused:
		return
	var needs_redraw: bool = false
	for collection: Array in [_particles, _floating_texts,
			_death_ghosts]:
		for i: int in range(collection.size() - 1, -1, -1):
			var item: Dictionary = collection[i]
			item["age"] = float(item["age"]) + delta
			if float(item["age"]) >= float(item["life"]):
				collection.remove_at(i)
			else:
				collection[i] = item
			# El ambiente no fuerza redibujo: tiene su propio ritmo.
			if not bool(item.get("ambient", false)):
				needs_redraw = true
	for particle: Dictionary in _particles:
		var velocity: Vector2 = particle["vel"]
		velocity.y += float(particle.get("gravity", 0.0)) * delta
		if bool(particle.get("ambient", false)):
			velocity.x += sin(anim_time * 1.7
					+ float(particle.get("phase", 0.0))) * 5.0 * delta
		particle["vel"] = velocity
		particle["pos"] = (particle["pos"] as Vector2) + velocity * delta
	_spawn_ambient(delta)
	_spawn_movement_dust(delta)
	_ambient_redraw_accumulator += delta
	# Efectos y movimiento: ~30 fps. Solo ambiente: ~10 fps.
	var effects_due: bool = (needs_redraw or _redraw_requested) \
			and _ambient_redraw_accumulator >= 0.033
	var ambient_due: bool = ambient_particles_enabled \
			and quality_level > 0 \
			and _ambient_redraw_accumulator >= 0.1
	if effects_due or ambient_due:
		_ambient_redraw_accumulator = 0.0
		_redraw_requested = false
		queue_redraw()


func _spawn_ambient(delta: float) -> void:
	if not ambient_particles_enabled or quality_level == 0:
		return
	var cap: int = 20 if quality_level == 1 else 48
	var ambient_count: int = 0
	for particle: Dictionary in _particles:
		if bool(particle.get("ambient", false)):
			ambient_count += 1
	if ambient_count >= cap:
		return
	_ambient_accumulator += delta
	if _ambient_accumulator < (0.22 if quality_level == 1 else 0.11):
		return
	_ambient_accumulator = 0.0
	var inverse: Transform2D = get_canvas_transform().affine_inverse()
	var top_left: Vector2 = to_local(inverse * Vector2.ZERO)
	var bottom_right: Vector2 = to_local(
			inverse * get_viewport_rect().size)
	var pos: Vector2 = Vector2(randf_range(
			minf(top_left.x, bottom_right.x),
			maxf(top_left.x, bottom_right.x)),
			randf_range(minf(top_left.y, bottom_right.y),
			maxf(top_left.y, bottom_right.y)))
	var color: Color = Color(0.92, 0.72, 0.42, 0.55)
	var velocity: Vector2 = Vector2(randf_range(-9, 4),
			randf_range(5, 15))
	if dungeon_mode:
		color = Color(0.68, 0.52, 0.96, 0.50)
		velocity = Vector2(randf_range(-5, 5), randf_range(-8, -2))
	elif world != null and game != null:
		var cell: Vector2i = cell_at_world(to_global(pos))
		if game.grid.in_bounds(cell.x, cell.y):
			var biome: int = world.biomes[game.grid.index(cell.x, cell.y)]
			if biome == WorldData.Biome.SNOW:
				color = Color(0.92, 0.96, 1.0, 0.72)
				velocity = Vector2(randf_range(-7, 7), randf_range(10, 22))
			elif biome in [WorldData.Biome.DESERT, WorldData.Biome.COAST]:
				color = Color(0.94, 0.78, 0.48, 0.48)
				velocity = Vector2(randf_range(14, 30), randf_range(-2, 7))
			elif biome in [WorldData.Biome.SWAMP, WorldData.Biome.WATER,
					WorldData.Biome.RIVER]:
				color = Color(0.62, 0.86, 0.72, 0.42)
				velocity = Vector2(randf_range(-6, 6), randf_range(-5, 3))
			elif biome == WorldData.Biome.FOREST:
				color = Color(0.62, 0.78, 0.38, 0.50)
	_particles.append({"pos": pos, "vel": velocity, "age": 0.0,
			"life": randf_range(2.4, 4.6), "color": color,
			"size": randf_range(1.0, 2.4), "gravity": 0.0,
			"ambient": true, "phase": randf() * TAU})


func _spawn_movement_dust(delta: float) -> void:
	if quality_level == 0:
		return
	_dust_accumulator += delta
	if _dust_accumulator < 0.16:
		return
	_dust_accumulator = 0.0
	var movers: Array[Vector2] = []
	for entry: Dictionary in workers + units + enemies + creatures:
		if bool(entry.get("moving", false)) or String(
				entry.get("state", "")) in ["MOVING", "RETURNING"]:
			movers.append(entry.get("pos", Vector2.ZERO) * CELL_SIZE)
	if movers.is_empty():
		return
	var pos: Vector2 = movers[randi() % movers.size()]
	_particles.append({"pos": pos + Vector2(randf_range(-5, 5), 11),
			"vel": Vector2(randf_range(-7, 7), randf_range(-9, -3)),
			"age": 0.0, "life": randf_range(0.35, 0.65),
			"color": Color(0.62, 0.54, 0.42, 0.42),
			"size": randf_range(1.6, 3.0), "gravity": -8.0,
			"ambient": false})


func _observe_hp(key: String, entry: Dictionary,
		center: Vector2) -> void:
	var hp: int = int(entry.get("hp", 0))
	if _hp_memory.has(key):
		var previous: int = int(_hp_memory[key])
		if hp < previous:
			spawn_floating_text(center + Vector2(0, -30),
					"-%d" % (previous - hp),
					Color(0.98, 0.42, 0.30))
			spawn_burst(center + Vector2(0, -12),
					Color(0.78, 0.18, 0.13), 7)
		elif hp > previous and previous > 0:
			spawn_floating_text(center + Vector2(0, -30),
					"+%d" % (hp - previous),
					Color(0.58, 0.92, 0.48))
	_hp_memory[key] = hp


func _draw_effects() -> void:
	for ghost: Dictionary in _death_ghosts:
		var age: float = clampf(float(ghost["age"])
				/ float(ghost["life"]), 0.0, 1.0)
		var pos: Vector2 = ghost["pos"]
		pos.y += age * 7.0
		var size: float = float(ghost["size"]) * (1.0 - age * 0.16)
		_draw_sprite(ghost["key"], pos, size,
				Color(0.72, 0.70, 0.78, 1.0 - age),
				bool(ghost.get("flip", false)))
	for particle: Dictionary in _particles:
		var age: float = clampf(float(particle["age"])
				/ float(particle["life"]), 0.0, 1.0)
		var color: Color = particle["color"]
		color.a *= 1.0 - age
		draw_circle(particle["pos"],
				float(particle["size"]) * (1.0 - age * 0.45), color)
	for item: Dictionary in _floating_texts:
		var age: float = clampf(float(item["age"])
				/ float(item["life"]), 0.0, 1.0)
		var pos: Vector2 = item["pos"] + Vector2(0, -24.0 * age)
		var text: String = String(item["text"])
		var font_size: int = 15
		var text_size: Vector2 = _font.get_string_size(text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var color: Color = item["color"]
		color.a = 1.0 - age * age
		draw_string(_font, pos + Vector2(-text_size.x * 0.5 + 1, 1),
				text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
				Color(0, 0, 0, color.a * 0.85))
		draw_string(_font, pos + Vector2(-text_size.x * 0.5, 0),
				text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	# Ciclo de luz sutil: velo cálido/frío muy lento, sin tapar
	# números ni convertir el dark en iluminación plana.
	if quality_level > 0 and not dungeon_mode:
		var cycle: float = 0.5 + 0.5 * sin(anim_time * 0.035)
		var inverse: Transform2D = get_canvas_transform().affine_inverse()
		var top_left: Vector2 = to_local(inverse * Vector2.ZERO)
		var bottom_right: Vector2 = to_local(
				inverse * get_viewport_rect().size)
		var rect: Rect2 = Rect2(top_left, bottom_right - top_left)
		draw_rect(rect, Color(0.10, 0.12, 0.22,
				0.035 + cycle * 0.035))


func set_buildings(list: Array[Dictionary]) -> void:
	buildings = list
	_building_cells.clear()
	for entry: Dictionary in buildings:
		_building_cells[int(entry.get("cell", -1))] = entry


func set_workers(list: Array[Dictionary]) -> void:
	workers = list


func set_creatures(list: Array[Dictionary]) -> void:
	creatures = list


func set_units(list: Array[Dictionary]) -> void:
	units = list


func set_enemies(list: Array[Dictionary]) -> void:
	enemies = list


func set_projectiles(list: Array[Dictionary]) -> void:
	projectiles = list


func set_impacts(list: Array[Dictionary]) -> void:
	impacts = list


func set_enemy_camps(list: Array[Dictionary]) -> void:
	enemy_camps = list


func set_dungeon_entrances(list: Array[Dictionary]) -> void:
	dungeon_entrances = list
	_dungeon_entrance_cells.clear()
	for entry: Dictionary in dungeon_entrances:
		_dungeon_entrance_cells[int(entry.get("cell", -1))] = entry


## Snapshot interior ya filtrado (sin enemigos/trampas ocultos) o
## {} para volver al exterior.
func set_dungeon_snapshot(snapshot: Dictionary) -> void:
	dungeon_snapshot = snapshot
	dungeon_mode = not snapshot.is_empty()


func building_at(cell_idx: int) -> Dictionary:
	if _building_cells.has(cell_idx):
		return _building_cells[cell_idx]
	return {}


## Registra paso de un trabajador por una casilla: el camino de
## tierra se marca con el uso. Solo presentación.
func register_passage(cell_idx: int) -> void:
	if cell_idx < 0:
		return
	var current: float = float(_wear.get(cell_idx, 0.0))
	_wear[cell_idx] = minf(1.0, current + 0.16)


## ¿Hay algo animado en la última vista dibujada (agua, río, humo,
## trabajadores trabajando)? La escena principal lo usa para
## redibujar a ~8 fps en vez de cada frame.
func has_visible_animation() -> bool:
	if dungeon_mode:
		# Antorchas/telegrafía del interior a ~8 fps.
		return true
	if _visible_has_water or _visible_has_smoke:
		return true
	for entry: Dictionary in workers:
		if String(entry.get("state", "")) == "WORKING":
			return true
	if not projectiles.is_empty() or not impacts.is_empty() \
			or boss_slam_cell >= 0 or dragon_breath_cell >= 0 \
			or tutorial_cell >= 0:
		return true
	for entry: Dictionary in enemies:
		if bool(entry.get("moving", false)):
			return true
	return false


## Nueva partida / sin sim: fuera edificios, trabajadores, fantasma,
## selección y caminos desgastados.
func clear_settlement() -> void:
	buildings = []
	workers = []
	creatures = []
	units = []
	enemies = []
	projectiles = []
	impacts = []
	enemy_camps = []
	order_markers = []
	selected_unit_ids = []
	selected_enemy_id = -1
	drag_select_active = false
	boss_slam_cell = -1
	boss_slam_ticks = 0
	dragon_breath_cell = -1
	dragon_breath_ticks = 0
	tutorial_cell = -1
	_building_cells.clear()
	_wear.clear()
	selected_building_id = -1
	selected_worker_id = -1
	selected_creature_id = -1
	dungeon_entrances = []
	_dungeon_entrance_cells.clear()
	selected_dungeon_id = -1
	dungeon_mode = false
	dungeon_snapshot = {}
	selected_dungeon_enemy_id = -1
	card_target_cell = -1
	card_target_radius = 0
	ghost_cell = Vector2i(-1, -1)
	ghost_building_id = &""
	ghost_valid = false
	anim_time = 0.0
	_particles.clear()
	_floating_texts.clear()
	_death_ghosts.clear()
	_hp_memory.clear()


# --- Utilidades de dibujo ---

func _alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * alpha)


func _cell_hash(x: int, y: int, salt: int = 0) -> int:
	var seed_value: int = world.seed_value if world != null else 0
	return ValueNoise.hash32(x, y, seed_value ^ 0xB10C ^ salt)


func _ellipse(center: Vector2, radius_x: float, radius_y: float,
		color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(14):
		var angle: float = TAU * float(i) / 14.0
		points.append(center + Vector2(
				cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)


## Sombra proyectada consistente: luz desde el noroeste, la sombra
## cae hacia el sureste de la base.
func _ground_shadow(rect: Rect2, alpha: float = 1.0) -> void:
	_ellipse(rect.get_center() + Vector2(4.0, rect.size.y * 0.34),
			rect.size.x * 0.52, rect.size.y * 0.20,
			_alpha(COLOR_SHADOW, alpha))


func _visible_cell_range(board_w: int = -1,
		board_h: int = -1) -> Rect2i:
	var grid_w: int = board_w if board_w > 0 else game.grid.width
	var grid_h: int = board_h if board_h > 0 else game.grid.height
	var inverse: Transform2D = get_canvas_transform().affine_inverse()
	var top_left: Vector2 = to_local(inverse * Vector2.ZERO)
	var bottom_right: Vector2 = to_local(
			inverse * get_viewport_rect().size)
	var min_cell: Vector2i = Vector2i(
			floori(minf(top_left.x, bottom_right.x) / CELL_SIZE) - 1,
			floori(minf(top_left.y, bottom_right.y) / CELL_SIZE) - 1)
	var max_cell: Vector2i = Vector2i(
			floori(maxf(top_left.x, bottom_right.x) / CELL_SIZE) + 1,
			floori(maxf(top_left.y, bottom_right.y) / CELL_SIZE) + 1)
	min_cell.x = clampi(min_cell.x, 0, grid_w - 1)
	min_cell.y = clampi(min_cell.y, 0, grid_h - 1)
	max_cell.x = clampi(max_cell.x, 0, grid_w - 1)
	max_cell.y = clampi(max_cell.y, 0, grid_h - 1)
	return Rect2i(min_cell, max_cell - min_cell + Vector2i.ONE)


func _draw() -> void:
	if _is_baker:
		_bake_terrain()
		return
	if dungeon_mode and not dungeon_snapshot.is_empty():
		_detail = get_canvas_transform().get_scale().x >= 0.55
		_draw_dungeon()
		return
	if game == null or world == null or registry == null:
		return
	# LOD: con zoom alejado la textura fina no se lee; se simplifica.
	_detail = get_canvas_transform().get_scale().x >= 0.55
	_visible_has_water = false
	_visible_has_smoke = false
	var visible: Rect2i = _visible_cell_range()
	# El terreno vive en una textura: solo se repinta si cambia.
	_update_terrain_cache()
	draw_texture(_terrain_viewport.get_texture(), Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, board_pixel_size()),
			Color(0.03, 0.04, 0.03), false, 3.0)
	# Entidades con Y-sort unificado: edificios, decoración alta,
	# recursos, campamento, criaturas y trabajadores ordenados por
	# su base; quien está más al sur tapa a quien está al norte.
	_draw_entities(visible)
	_draw_projectiles()
	_draw_impacts()
	_draw_effects()
	_draw_slam_telegraph()
	_draw_dragon_breath_telegraph()
	_draw_tutorial_marker()
	_draw_order_markers()
	_draw_ghost()
	_draw_card_target()
	_draw_selection()
	if game.grid.in_bounds(hover_cell.x, hover_cell.y):
		draw_rect(Rect2(Vector2(hover_cell) * CELL_SIZE,
				Vector2(CELL_SIZE, CELL_SIZE)), COLOR_HOVER)


# --- Terreno ---

func _terrain_color(idx: int, x: int, y: int) -> Color:
	var base: Color = BIOME_COLORS[world.biomes[idx]]
	var variation: float = float(_cell_hash(x, y) % 1000) / 1000.0
	var factor: float = 0.90 + variation * 0.20
	return Color(base.r * factor, base.g * factor, base.b * factor)


## Tile del set por bioma. Bosque y montaña usan pradera oscura de
## base (sus árboles/picos van como entidades con Y-sort) y el río
## usa el tile de agua aclarado: el set trae un tile por bioma
## principal, sin autotile (docs/10-sprites.md).
func _terrain_tile_key(biome: int) -> StringName:
	match biome:
		WorldData.Biome.PLAINS, WorldData.Biome.FOREST, WorldData.Biome.MOUNTAIN:
			return &"terrain_plains"
		WorldData.Biome.SNOW:
			return &"terrain_snow"
		WorldData.Biome.DESERT:
			return &"terrain_desert"
		WorldData.Biome.SWAMP:
			return &"terrain_swamp"
		WorldData.Biome.WATER, WorldData.Biome.RIVER:
			return &"terrain_water"
		WorldData.Biome.COAST:
			return &"terrain_coast"
	return &""


## Dibuja el tile de terreno con variante volteada por hash y
## tinte por estado/bioma. False si el tile no existe (respaldo
## por código en la casilla).
func _draw_terrain_tile(idx: int, x: int, y: int, rect: Rect2,
		state: int) -> bool:
	var key: StringName = _terrain_tile_key(world.biomes[idx])
	var variants: Array = _terrain_variants.get(key, [])
	if variants.is_empty():
		return false
	var hash_value: int = _cell_hash(x, y, 19)
	var texture: Texture2D = variants[hash_value % 4]
	if texture == null:
		return false
	# Variación de tono determinista para romper el patrón.
	var factor: float = 0.92 + float(hash_value % 100) / 100.0 * 0.16
	var tint: Color = Color(factor, factor, factor)
	match world.biomes[idx]:
		WorldData.Biome.FOREST:
			tint = tint * Color(0.72, 0.86, 0.72)
		WorldData.Biome.MOUNTAIN:
			tint = tint * Color(0.78, 0.80, 0.82)
		WorldData.Biome.RIVER:
			tint = tint * Color(1.10, 1.12, 1.10)
	if state == GridData.TileState.REVEALED \
			and not game.grid.is_danger(idx):
		# Lo excavado se aclara: se lee "seguro" sin placa.
		tint = tint.lerp(Color(1.18, 1.12, 0.98), 0.35)
	elif world.blocked[idx] == 1:
		tint = tint.darkened(0.10)
	# 1 px de solape: sin costuras entre casillas al escalar.
	draw_texture_rect(texture, rect.grow(0.6), false, tint)
	return true


func _draw_cell(x: int, y: int) -> void:
	var grid: GridData = game.grid
	var idx: int = grid.index(x, y)
	var rect: Rect2 = Rect2(Vector2(x, y) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var state: int = grid.states[idx]
	var discovered: bool = registry.is_discovered(idx)
	var danger_visible: bool = show_dangers and grid.is_danger(idx) \
			and state != GridData.TileState.FLAGGED

	if not discovered and not danger_visible:
		_draw_fog_cell(x, y, rect)
		if state == GridData.TileState.FLAGGED \
				or (show_won_flags and grid.is_danger(idx)):
			_draw_flag(rect)
		return

	var biome: int = world.biomes[idx]
	if biome == WorldData.Biome.WATER or biome == WorldData.Biome.RIVER:
		_visible_has_water = true
	var terrain: Color = _terrain_color(idx, x, y)
	if state == GridData.TileState.REVEALED and not grid.is_danger(idx):
		# Luz cálida sobre lo excavado: se lee "seguro" sin placa.
		terrain = terrain.lerp(Color(0.62, 0.56, 0.44), 0.16)
	elif world.blocked[idx] == 1:
		terrain = terrain.darkened(0.08)
	if not _draw_terrain_tile(idx, x, y, rect, state):
		draw_rect(rect, terrain)
		_draw_terrain_texture(idx, x, y, rect, terrain)
	_draw_biome_blend(x, y, rect)
	_draw_wear(idx, x, y, rect)
	_draw_biome_detail(idx, x, y, rect)

	if danger_visible or (state == GridData.TileState.REVEALED
			and grid.is_danger(idx)):
		if idx == game.exploded_cell:
			draw_rect(rect, _alpha(COLOR_EXPLODED, 0.85))
			draw_arc(rect.get_center(), 14.0, 0.0, TAU, 24,
					Color(0.94, 0.50, 0.18, 0.8), 2.5)
		_draw_danger(rect)
	elif state == GridData.TileState.REVEALED:
		if not _building_cells.has(idx):
			var number: int = int(grid.numbers[idx])
			if number > 0:
				# Con depósito, la placa se corre al noroeste y el
				# sprite del recurso ocupa la esquina sureste.
				var number_rect: Rect2 = rect
				if world.resources[idx] \
						!= WorldData.ResourceType.NONE:
					number_rect.position += Vector2(-4, -4)
				_draw_number(number_rect, number)
	if state == GridData.TileState.FLAGGED:
		_draw_flag(rect)
	draw_rect(rect, COLOR_GRID_LINE, false, 1.0)


## Niebla con identidad propia: losas sin excavar con grietas y
## niebla baja, no un bloque plano.
func _draw_fog_cell(x: int, y: int, rect: Rect2) -> void:
	var checker: bool = (x + y) % 2 == 0
	draw_rect(rect, COLOR_FOG_A if checker else COLOR_FOG_B)
	var hash_value: int = _cell_hash(x, y, 77)
	# Losa: borde superior iluminado y grietas deterministas.
	draw_line(rect.position + Vector2(1, 1),
			rect.position + Vector2(CELL_SIZE - 1, 1),
			Color(0.85, 0.87, 0.90, 0.07), 1.6)
	if _detail:
		var crack_x: float = 6.0 + float(hash_value % 18)
		draw_line(rect.position + Vector2(crack_x, 4),
				rect.position + Vector2(crack_x + 4, 14),
				Color(0.00, 0.00, 0.00, 0.35), 1.4)
		draw_line(rect.position + Vector2(crack_x + 4, 14),
				rect.position + Vector2(crack_x + 1, 24),
				Color(0.00, 0.00, 0.00, 0.30), 1.2)
		if hash_value % 5 == 0:
			# Silueta de árbol muerto entre la niebla (sin filtrar
			# el bioma real: es decoración de la niebla misma).
			var base: Vector2 = rect.position + Vector2(
					8.0 + float((hash_value >> 4) % 16), 27)
			draw_line(base, base + Vector2(1, -13),
					Color(0.04, 0.04, 0.05, 0.8), 2.4)
			draw_line(base + Vector2(1, -9), base + Vector2(-5, -15),
					Color(0.04, 0.04, 0.05, 0.8), 1.8)
			draw_line(base + Vector2(1, -11), base + Vector2(7, -16),
					Color(0.04, 0.04, 0.05, 0.8), 1.8)
	# Niebla baja: manchas suaves que derivan muy despacio.
	var drift: float = sin(anim_time * 0.25
			+ float(hash_value % 628) / 100.0) * 2.0
	_ellipse(rect.get_center() + Vector2(drift, 6.0), 13.0, 5.0,
			Color(0.53, 0.58, 0.67, 0.08))
	if hash_value % 7 == 0:
		draw_circle(rect.position + Vector2(
				6.0 + float(_cell_hash(y, x, 3) % 20),
				6.0 + float(_cell_hash(x + 9, y, 3) % 20)),
				1.6, Color(0.85, 0.87, 0.90, 0.10))


## Borde orgánico de la niebla: festones que invaden lo descubierto
## y sombra suave del lado descubierto. Segunda pasada para que el
## festón quede por encima del terreno vecino.
func _draw_fog_edges(visible: Rect2i) -> void:
	for y: int in range(visible.position.y,
			visible.position.y + visible.size.y):
		for x: int in range(visible.position.x,
				visible.position.x + visible.size.x):
			var idx: int = game.grid.index(x, y)
			if registry.is_discovered(idx):
				continue
			var rect: Rect2 = Rect2(Vector2(x, y) * CELL_SIZE,
					Vector2(CELL_SIZE, CELL_SIZE))
			var dirs: Array[Vector2i] = [
				Vector2i(1, 0), Vector2i(-1, 0),
				Vector2i(0, 1), Vector2i(0, -1)]
			for dir: Vector2i in dirs:
				var nx: int = x + dir.x
				var ny: int = y + dir.y
				if not game.grid.in_bounds(nx, ny):
					continue
				if not registry.is_discovered(game.grid.index(nx, ny)):
					continue
				_draw_fog_scallop(x, y, rect, dir)


func _draw_fog_scallop(x: int, y: int, rect: Rect2,
		dir: Vector2i) -> void:
	var fog: Color = COLOR_FOG_B
	var hash_value: int = _cell_hash(x, y, 31 + dir.x * 7 + dir.y * 13)
	for i: int in range(3):
		var along: float = 6.0 + float(i * 10) \
				+ float((hash_value >> (i * 4)) % 5)
		var reach: float = 3.0 + float((hash_value >> (i * 6)) % 5)
		var center: Vector2
		if dir.x != 0:
			center = rect.position + Vector2(
					(CELL_SIZE if dir.x > 0 else 0.0)
					+ float(dir.x) * reach * 0.4, along)
		else:
			center = rect.position + Vector2(along,
					(CELL_SIZE if dir.y > 0 else 0.0)
					+ float(dir.y) * reach * 0.4)
		draw_circle(center, reach + 2.5, _alpha(fog, 0.92))
		draw_circle(center, reach + 4.5, Color(0.49, 0.55, 0.65, 0.10))


## Manchas de tono dentro de la casilla: rompe el color plano.
func _draw_terrain_texture(idx: int, x: int, y: int, rect: Rect2,
		terrain: Color) -> void:
	if not _detail:
		return
	var hash_value: int = _cell_hash(x, y, 11)
	var light: Color = terrain.lightened(0.10)
	var dark: Color = terrain.darkened(0.10)
	_ellipse(rect.position + Vector2(
			8.0 + float(hash_value % 14),
			8.0 + float((hash_value >> 5) % 14)),
			9.0, 6.0, _alpha(light, 0.35))
	_ellipse(rect.position + Vector2(
			10.0 + float((hash_value >> 9) % 14),
			12.0 + float((hash_value >> 13) % 12)),
			8.0, 5.0, _alpha(dark, 0.30))
	# Motas de pixel: textura fina determinista.
	for i: int in range(5):
		var px: float = 3.0 + float((hash_value >> (i * 5)) % 26)
		var py: float = 3.0 + float((hash_value >> (i * 5 + 2)) % 26)
		var tone: Color = light if i % 2 == 0 else dark
		draw_rect(Rect2(rect.position + Vector2(px, py),
				Vector2(2, 2)), _alpha(tone, 0.5))


## Mezcla suave entre biomas: franja del color vecino descubierto
## entrando por el borde compartido, con moteado. Nunca mezcla
## desde una casilla sin descubrir (no filtra su bioma).
func _draw_biome_blend(x: int, y: int, rect: Rect2) -> void:
	var idx: int = game.grid.index(x, y)
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for dir: Vector2i in dirs:
		var nx: int = x + dir.x
		var ny: int = y + dir.y
		if not game.grid.in_bounds(nx, ny):
			continue
		var neighbor: int = game.grid.index(nx, ny)
		if world.biomes[neighbor] == world.biomes[idx]:
			continue
		if not registry.is_discovered(neighbor):
			continue
		var neighbor_color: Color = BIOME_COLORS[world.biomes[neighbor]]
		var strip: Rect2
		if dir.x > 0:
			strip = Rect2(rect.position + Vector2(CELL_SIZE - 6, 0),
					Vector2(6, CELL_SIZE))
		elif dir.x < 0:
			strip = Rect2(rect.position, Vector2(6, CELL_SIZE))
		elif dir.y > 0:
			strip = Rect2(rect.position + Vector2(0, CELL_SIZE - 6),
					Vector2(CELL_SIZE, 6))
		else:
			strip = Rect2(rect.position, Vector2(CELL_SIZE, 6))
		draw_rect(strip, _alpha(neighbor_color, 0.30))
		if _detail:
			var hash_value: int = _cell_hash(x, y, 41 + dir.x + dir.y * 3)
			for i: int in range(4):
				var along: float = 4.0 + float((hash_value >> (i * 6)) % 24)
				var depth: float = 7.0 + float((hash_value >> (i * 4)) % 5)
				var dot: Vector2
				if dir.x != 0:
					dot = rect.position + Vector2(
							(CELL_SIZE - depth) if dir.x > 0 else depth,
							along)
				else:
					dot = rect.position + Vector2(along,
							(CELL_SIZE - depth) if dir.y > 0 else depth)
				draw_circle(dot, 2.2, _alpha(neighbor_color, 0.35))


## Camino desgastado por el paso de trabajadores: con desgaste
## alto se lee el tile de camino de piedra del set; el desgaste
## leve queda como mancha de tierra por código.
func _draw_wear(idx: int, x: int, y: int, rect: Rect2) -> void:
	var wear: float = float(_wear.get(idx, 0.0))
	if wear <= 0.0 or _building_cells.has(idx):
		return
	if game.grid.states[idx] != GridData.TileState.REVEALED:
		return
	var path_variants: Array = _terrain_variants.get(
			&"terrain_path", [])
	if wear >= 0.55 and not path_variants.is_empty():
		var texture: Texture2D = path_variants[
				_cell_hash(x, y, 19) % 4]
		if texture != null:
			draw_texture_rect(texture, rect.grow(0.6), false,
					Color(1, 1, 1, minf(0.92, wear)))
			return
	var dirt: Color = Color(0.39, 0.35, 0.30)
	var alpha: float = minf(0.55, wear * 0.6)
	_ellipse(rect.get_center(), 13.0, 10.0, _alpha(dirt, alpha))
	_ellipse(rect.get_center(), 8.0, 6.0, _alpha(dirt.darkened(0.12),
			alpha * 0.8))
	# Brazos hacia vecinos también desgastados: el camino conecta.
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for dir: Vector2i in dirs:
		var nx: int = x + dir.x
		var ny: int = y + dir.y
		if not game.grid.in_bounds(nx, ny):
			continue
		var neighbor_wear: float = float(
				_wear.get(game.grid.index(nx, ny), 0.0))
		if neighbor_wear <= 0.0:
			continue
		var arm_alpha: float = minf(alpha, neighbor_wear * 0.6)
		draw_line(rect.get_center(),
				rect.get_center() + Vector2(dir) * CELL_SIZE * 0.55,
				_alpha(dirt, arm_alpha), 9.0)
	if _detail:
		var hash_value: int = _cell_hash(x, y, 53)
		for i: int in range(4):
			draw_circle(rect.position + Vector2(
					8.0 + float((hash_value >> (i * 5)) % 16),
					9.0 + float((hash_value >> (i * 5 + 3)) % 14)),
					1.3, _alpha(dirt.darkened(0.25), alpha))


func _draw_biome_detail(idx: int, x: int, y: int, rect: Rect2) -> void:
	var hash_value: int = _cell_hash(x, y, 7)
	var o: Vector2 = rect.position
	match world.biomes[idx]:
		WorldData.Biome.FOREST:
			# Suelo oscuro de sotobosque; los árboles del set van
			# como entidades con Y-sort (ver _draw_entities).
			_ellipse(rect.get_center() + Vector2(2, 4), 15.0, 11.0,
					Color(0.09, 0.17, 0.12, 0.45))
		WorldData.Biome.PLAINS:
			if not _detail:
				return
			# Matas de hierba, flores y alguna piedra.
			for i: int in range(4):
				var gx: float = 5.0 + float((hash_value >> (i * 5)) % 22)
				var gy: float = 9.0 + float((hash_value >> (i * 7 + 2)) % 17)
				_draw_grass_tuft(o + Vector2(gx, gy),
						Color(0.23, 0.34, 0.21))
			if hash_value % 4 == 0:
				var flower_colors: Array[Color] = [
					Color(0.65, 0.66, 0.60), Color(0.58, 0.46, 0.52),
					Color(0.92, 0.72, 0.28)]
				for i: int in range(3):
					draw_circle(o + Vector2(
							7.0 + float((hash_value >> (i * 6)) % 19),
							8.0 + float((hash_value >> (i * 6 + 3)) % 18)),
							1.5, flower_colors[i % 3])
			if hash_value % 9 == 0:
				_draw_rock(o + Vector2(24, 26), 0.7)
		WorldData.Biome.MOUNTAIN:
			# El pico/roca del set va como entidad con Y-sort.
			pass
		WorldData.Biome.SNOW:
			# Ventisqueros y brillo; el pino va como entidad.
			draw_arc(o + Vector2(13, 24), 10.0, PI * 1.05, PI * 1.95,
					14, Color(0.55, 0.60, 0.69), 3.0)
			draw_arc(o + Vector2(22, 15), 7.0, PI * 1.1, PI * 1.9,
					12, Color(0.57, 0.63, 0.71), 2.4)
			if _detail:
				for i: int in range(3):
					draw_circle(o + Vector2(
							6.0 + float((hash_value >> (i * 6)) % 20),
							6.0 + float((hash_value >> (i * 6 + 3)) % 20)),
							1.3, Color(0.85, 0.87, 0.90, 0.95))
		WorldData.Biome.DESERT:
			# Con tile del set, las dunas ya vienen pintadas; sin
			# tile, dunas por código como respaldo.
			if _sprite(&"terrain_desert") == null:
				draw_arc(o + Vector2(15, 25), 12.0, PI * 1.05,
						PI * 1.95, 14, Color(0.47, 0.42, 0.34), 3.2)
				draw_arc(o + Vector2(15, 23), 12.0, PI * 1.15,
						PI * 1.85, 14, Color(0.62, 0.59, 0.51), 1.8)
				draw_arc(o + Vector2(24, 13), 8.0, PI * 1.1,
						PI * 1.9, 12, Color(0.48, 0.44, 0.36), 2.4)
			if hash_value % 9 == 0:
				_draw_cactus(o + Vector2(24, 27))
		WorldData.Biome.SWAMP:
			_ellipse(o + Vector2(16, 20), 11.0, 7.5,
					Color(0.13, 0.21, 0.22))
			_ellipse(o + Vector2(13, 18), 6.0, 3.5,
					Color(0.25, 0.35, 0.36, 0.55))
			if _detail:
				# Nenúfar y juncos.
				draw_circle(o + Vector2(20, 21), 3.2,
						Color(0.22, 0.36, 0.26))
				draw_circle(o + Vector2(20, 20), 1.2,
						Color(0.60, 0.53, 0.59))
				for i: int in range(3):
					var rx: float = 6.0 + float(i * 9)
					draw_line(o + Vector2(rx, 28),
							o + Vector2(rx + 1, 16),
							Color(0.25, 0.35, 0.25), 1.8)
					draw_circle(o + Vector2(rx + 1, 15), 1.6,
							Color(0.28, 0.24, 0.19))
		WorldData.Biome.WATER:
			_draw_water(idx, x, y, rect, hash_value, false)
		WorldData.Biome.COAST:
			if _detail:
				for i: int in range(5):
					draw_circle(o + Vector2(
							5.0 + float((hash_value >> (i * 4)) % 22),
							5.0 + float((hash_value >> (i * 6 + 1)) % 22)),
							1.3, Color(0.47, 0.44, 0.38))
				if hash_value % 6 == 0:
					# Concha / estrella de mar mínima.
					draw_circle(o + Vector2(22, 22), 2.2,
							Color(0.63, 0.60, 0.58))
					draw_arc(o + Vector2(22, 22), 2.2, PI, TAU, 8,
							Color(0.50, 0.44, 0.41), 1.2)
			_draw_shore_foam(x, y, rect)
		WorldData.Biome.RIVER:
			_draw_water(idx, x, y, rect, hash_value, true)


## Agua con profundidad, brillo animado y espuma en la orilla.
func _draw_water(idx: int, x: int, y: int, rect: Rect2,
		hash_value: int, is_river: bool) -> void:
	var o: Vector2 = rect.position
	# Bandas de profundidad: oscuro al sureste, luz al noroeste.
	_ellipse(rect.get_center() + Vector2(4, 5), 15.0, 11.0,
			Color(0.07, 0.15, 0.25, 0.45))
	_ellipse(rect.get_center() + Vector2(-5, -6), 11.0, 7.0,
			Color(0.30, 0.45, 0.57, 0.30))
	# Brillos que se desplazan con el reloj de animación (~8 fps
	# basta: el desplazamiento es de 1 px por paso).
	var phase: int = int(anim_time * 8.0)
	for i: int in range(3 if _detail else 1):
		var base_x: float = 4.0 + float((hash_value >> (i * 6)) % 14)
		var wy: float = 8.0 + float(i * 9) \
				+ float((hash_value >> (i * 4)) % 4)
		var shift: float = float((phase + i * 3) % 7) - 3.0
		var sparkle: Color = Color(0.75, 0.92, 1.0,
				0.55 if (phase + i) % 2 == 0 else 0.30)
		draw_line(o + Vector2(base_x + shift, wy),
				o + Vector2(base_x + shift + 8.0, wy), sparkle, 1.8)
	if is_river:
		# Corriente: trazos que bajan en diagonal.
		for i: int in range(2):
			var t: float = fmod(anim_time * 0.55
					+ float(i) * 0.5
					+ float(hash_value % 10) / 20.0, 1.0)
			var start: Vector2 = o + Vector2(4.0 + t * 18.0,
					26.0 - t * 18.0)
			draw_line(start, start + Vector2(6, -4),
					Color(0.58, 0.67, 0.74, 0.65), 2.2)
	_draw_shore_foam(x, y, rect)


## Espuma donde el agua toca tierra descubierta (y viceversa).
func _draw_shore_foam(x: int, y: int, rect: Rect2) -> void:
	var idx: int = game.grid.index(x, y)
	var biome: int = world.biomes[idx]
	var is_water: bool = biome == WorldData.Biome.WATER \
			or biome == WorldData.Biome.RIVER
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for dir: Vector2i in dirs:
		var nx: int = x + dir.x
		var ny: int = y + dir.y
		if not game.grid.in_bounds(nx, ny):
			continue
		var neighbor: int = game.grid.index(nx, ny)
		if not registry.is_discovered(neighbor):
			continue
		var neighbor_biome: int = world.biomes[neighbor]
		var neighbor_water: bool = neighbor_biome == WorldData.Biome.WATER \
				or neighbor_biome == WorldData.Biome.RIVER
		if is_water == neighbor_water:
			continue
		# Solo dibuja el lado del agua para no duplicar.
		if not is_water:
			continue
		var foam: Color = Color(0.64, 0.70, 0.76, 0.75)
		var wobble: float = sin(anim_time * 2.2
				+ float(x * 3 + y * 5)) * 1.2
		if dir.x > 0:
			draw_line(rect.position + Vector2(29 + wobble, 3),
					rect.position + Vector2(29 + wobble, 29), foam, 2.4)
		elif dir.x < 0:
			draw_line(rect.position + Vector2(3 - wobble, 3),
					rect.position + Vector2(3 - wobble, 29), foam, 2.4)
		elif dir.y > 0:
			draw_line(rect.position + Vector2(3, 29 + wobble),
					rect.position + Vector2(29, 29 + wobble), foam, 2.4)
		else:
			draw_line(rect.position + Vector2(3, 3 - wobble),
					rect.position + Vector2(29, 3 - wobble), foam, 2.4)


func _draw_mountain(idx: int, rect: Rect2, hash_value: int) -> void:
	var o: Vector2 = rect.position
	_ground_shadow(Rect2(o + Vector2(2, 8), Vector2(28, 22)), 0.8)
	# Pico principal con caras: luz NO, sombra SE.
	var left_face: PackedVector2Array = PackedVector2Array([
		o + Vector2(3, 29), o + Vector2(16, 4), o + Vector2(16, 29)])
	draw_colored_polygon(left_face, Color(0.39, 0.40, 0.41))
	var right_face: PackedVector2Array = PackedVector2Array([
		o + Vector2(16, 4), o + Vector2(29, 29), o + Vector2(16, 29)])
	draw_colored_polygon(right_face, Color(0.27, 0.27, 0.29))
	# Aristas y estrías de roca.
	draw_line(o + Vector2(16, 4), o + Vector2(10, 20),
			Color(0.49, 0.50, 0.51), 1.6)
	draw_line(o + Vector2(16, 4), o + Vector2(22, 21),
			Color(0.20, 0.21, 0.22), 1.6)
	if _detail:
		draw_line(o + Vector2(9, 24), o + Vector2(14, 17),
				Color(0.32, 0.33, 0.33), 1.4)
		draw_line(o + Vector2(19, 25), o + Vector2(23, 18),
				Color(0.23, 0.23, 0.24), 1.4)
	if world.elevation[idx] > 0.72:
		var cap: PackedVector2Array = PackedVector2Array([
			o + Vector2(11.5, 13), o + Vector2(16, 4),
			o + Vector2(20.5, 13), o + Vector2(17.5, 11),
			o + Vector2(15, 14), o + Vector2(13, 11)])
		draw_colored_polygon(cap, Color(0.85, 0.87, 0.90))
	if hash_value % 5 == 0:
		_draw_pine(o + Vector2(6, 29), 0.7, false)


func _draw_tree(base: Vector2, scale_factor: float,
		seed_value: int) -> void:
	# Sombra al sureste, tronco y copa en capas con luz noroeste.
	_ellipse(base + Vector2(4, 1) * scale_factor,
			8.0 * scale_factor, 3.4 * scale_factor,
			Color(0.04, 0.07, 0.05, 0.35))
	draw_line(base, base + Vector2(0, -6) * scale_factor,
			Color(0.19, 0.15, 0.12), 3.0 * scale_factor)
	var sway: float = sin(anim_time * 1.4
			+ float(seed_value % 628) / 100.0) * 0.6
	var crown: Vector2 = base + Vector2(sway, -13) * scale_factor
	var greens: Array[Color] = [
		Color(0.12, 0.22, 0.15), Color(0.17, 0.29, 0.19),
		Color(0.24, 0.38, 0.25), Color(0.35, 0.48, 0.32)]
	draw_circle(crown + Vector2(2, 3) * scale_factor,
			8.5 * scale_factor, greens[0])
	draw_circle(crown + Vector2(-3, 2) * scale_factor,
			7.5 * scale_factor, greens[1])
	draw_circle(crown + Vector2(1, -2) * scale_factor,
			7.0 * scale_factor, greens[1])
	draw_circle(crown + Vector2(-2, -4) * scale_factor,
			5.0 * scale_factor, greens[2])
	if _detail:
		draw_circle(crown + Vector2(-4, -6) * scale_factor,
				2.8 * scale_factor, greens[3])
		# Frutos/puntos de luz entre la copa.
		if seed_value % 4 == 0:
			draw_circle(crown + Vector2(3, 0) * scale_factor, 1.4,
					Color(0.47, 0.26, 0.24))
			draw_circle(crown + Vector2(-5, 2) * scale_factor, 1.3,
					Color(0.47, 0.26, 0.24))


func _draw_pine(base: Vector2, scale_factor: float,
		snowy: bool) -> void:
	_ellipse(base + Vector2(3, 1), 6.0 * scale_factor,
			2.6 * scale_factor, Color(0.04, 0.05, 0.07, 0.30))
	draw_line(base, base + Vector2(0, -5) * scale_factor,
			Color(0.18, 0.14, 0.11), 2.6 * scale_factor)
	var layers: Array[Color] = [
		Color(0.12, 0.21, 0.16), Color(0.15, 0.27, 0.20),
		Color(0.20, 0.34, 0.25)]
	for i: int in range(3):
		var width: float = (9.0 - float(i) * 2.4) * scale_factor
		var top_y: float = base.y - (10.0 + float(i) * 6.0) * scale_factor
		var bottom_y: float = base.y - (3.0 + float(i) * 6.0) * scale_factor
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(base.x - width, bottom_y),
			Vector2(base.x, top_y),
			Vector2(base.x + width, bottom_y)])
		draw_colored_polygon(tri, layers[i])
		if snowy:
			draw_line(Vector2(base.x - width * 0.55,
					(bottom_y + top_y) * 0.5),
					Vector2(base.x, top_y + 1.5),
					Color(0.65, 0.70, 0.76, 0.85), 1.8)


func _draw_bush(center: Vector2, scale_factor: float,
		seed_value: int) -> void:
	draw_circle(center + Vector2(2, 1), 5.5 * scale_factor,
			Color(0.13, 0.23, 0.16))
	draw_circle(center + Vector2(-2, -1), 4.5 * scale_factor,
			Color(0.20, 0.33, 0.22))
	if _detail:
		draw_circle(center + Vector2(-3, -3), 2.4 * scale_factor,
				Color(0.31, 0.45, 0.30))
		if seed_value % 3 == 0:
			draw_circle(center + Vector2(2, -2), 1.2,
					Color(0.44, 0.23, 0.29))


func _draw_grass_tuft(base: Vector2, color: Color) -> void:
	draw_line(base, base + Vector2(-2, -5), color, 1.5)
	draw_line(base, base + Vector2(0, -6), color.lightened(0.12), 1.5)
	draw_line(base, base + Vector2(2, -5), color, 1.5)


func _draw_rock(center: Vector2, scale_factor: float) -> void:
	_ellipse(center + Vector2(2, 2), 6.0 * scale_factor,
			2.4 * scale_factor, COLOR_SHADOW)
	var rock: PackedVector2Array = PackedVector2Array([
		center + Vector2(-6, 3) * scale_factor,
		center + Vector2(-3, -4) * scale_factor,
		center + Vector2(3, -5) * scale_factor,
		center + Vector2(6, 1) * scale_factor,
		center + Vector2(5, 3) * scale_factor])
	draw_colored_polygon(rock, Color(0.38, 0.39, 0.40))
	draw_line(center + Vector2(-3, -4) * scale_factor,
			center + Vector2(1, 2) * scale_factor,
			Color(0.49, 0.50, 0.52), 1.4)


func _draw_cactus(base: Vector2) -> void:
	_ellipse(base + Vector2(3, 1), 5.0, 2.0, COLOR_SHADOW)
	draw_line(base, base + Vector2(0, -13), Color(0.18, 0.31, 0.22), 4.4)
	draw_line(base + Vector2(0, -8), base + Vector2(-5, -8),
			Color(0.18, 0.31, 0.22), 3.2)
	draw_line(base + Vector2(-5, -8), base + Vector2(-5, -12),
			Color(0.21, 0.35, 0.25), 3.2)
	draw_line(base + Vector2(0, -10), base + Vector2(5, -10),
			Color(0.18, 0.31, 0.22), 3.2)
	draw_line(base + Vector2(5, -10), base + Vector2(5, -14),
			Color(0.21, 0.35, 0.25), 3.2)
	draw_circle(base + Vector2(0, -14), 1.6, Color(0.57, 0.43, 0.49))


## Placa de piedra tallada con el número: legibilidad dura.
func _draw_number(rect: Rect2, number: int) -> void:
	var center: Vector2 = rect.get_center()
	var plate: Color = Color(0.97, 0.96, 0.92) \
			if high_contrast_numbers else COLOR_PLATE
	draw_circle(center + Vector2(1.5, 2.0), 10.5, COLOR_SHADOW)
	draw_circle(center, 10.5, plate)
	draw_arc(center, 10.5, 0.0, TAU, 24,
			Color(0.05, 0.05, 0.05, 1.0)
			if high_contrast_numbers
			else Color(0.29, 0.28, 0.25, 0.9),
			2.6 if high_contrast_numbers else 1.8)
	draw_arc(center, 8.6, PI * 1.05, PI * 1.75, 12,
			Color(0.85, 0.87, 0.90, 0.65), 1.6)
	var text: String = str(number)
	var font_size: int = 22 if high_contrast_numbers else 19
	var text_size: Vector2 = _font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var origin: Vector2 = center + Vector2(
			-text_size.x * 0.5, text_size.y * 0.36)
	draw_string(_font, origin, text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size,
			Color(0.02, 0.02, 0.02) if high_contrast_numbers
			else NUMBER_COLORS[number - 1])


## Depósito en la esquina inferior derecha, con sombra y brillo:
## forma y color propios por tipo, distinguibles sin leer texto.
func _draw_resource(rect: Rect2, resource_type: int) -> void:
	var box: Rect2 = Rect2(rect.position + Vector2(16, 16),
			Vector2(15, 15))
	var center: Vector2 = box.get_center()
	_ellipse(center + Vector2(1, 6), 7.0, 2.6, COLOR_SHADOW)
	match resource_type:
		WorldData.ResourceType.WOOD:
			# Troncos apilados con anillos.
			for offset: Vector2 in [Vector2(-3, 3), Vector2(3, 3),
					Vector2(0, -2)]:
				draw_circle(center + offset, 4.0,
						Color(0.29, 0.24, 0.19))
				draw_circle(center + offset, 3.0,
						Color(0.50, 0.45, 0.38))
				draw_arc(center + offset, 1.7, 0.0, TAU, 12,
						Color(0.36, 0.31, 0.25), 1.1)
		WorldData.ResourceType.STONE:
			_draw_rock(center + Vector2(-2, 2), 0.85)
			_draw_rock(center + Vector2(4, -1), 0.6)
		WorldData.ResourceType.IRON:
			_draw_rock(center, 0.95)
			for offset: Vector2 in [Vector2(-3, -1), Vector2(2, 2),
					Vector2(4, -3)]:
				draw_circle(center + offset, 1.9,
						Color(0.51, 0.36, 0.25))
				draw_circle(center + offset + Vector2(-0.6, -0.6),
						0.8, Color(0.94, 0.65, 0.37))
		WorldData.ResourceType.GOLD:
			# Pepitas con destello animado.
			for offset: Vector2 in [Vector2(-3, 3), Vector2(3, 1),
					Vector2(0, -3)]:
				draw_circle(center + offset, 3.6,
						Color(0.86, 0.63, 0.13))
				draw_circle(center + offset + Vector2(-1, -1), 1.6,
						Color(0.94, 0.79, 0.35))
			var twinkle: float = 0.5 + 0.5 * sin(anim_time * 3.0)
			draw_line(center + Vector2(5, -6 - twinkle * 2.0),
					center + Vector2(5, -1), Color(0.68, 0.72, 0.70, 0.8),
					1.4)
			draw_line(center + Vector2(2.5, -4),
					center + Vector2(7.5, -4),
					Color(0.68, 0.72, 0.70, 0.8), 1.4)
		WorldData.ResourceType.FOOD:
			# Gavilla de trigo atada.
			for i: int in range(4):
				var stalk_x: float = box.position.x + 4.0 + float(i * 2.6)
				draw_line(Vector2(stalk_x, box.position.y + 14),
						Vector2(stalk_x + (float(i) - 1.5) * 1.2,
						box.position.y + 4),
						Color(0.50, 0.45, 0.29), 1.8)
				draw_circle(Vector2(stalk_x + (float(i) - 1.5) * 1.2,
						box.position.y + 3), 2.1,
						Color(0.88, 0.69, 0.29))
			draw_rect(Rect2(center + Vector2(-4, 3), Vector2(8, 2.6)),
					Color(0.33, 0.27, 0.21))
		WorldData.ResourceType.CRYSTAL:
			# Racimo de cristales cian con brillo.
			var shards: Array[Vector2] = [
				Vector2(0, -8), Vector2(-5, -3), Vector2(5, -4)]
			for tip: Vector2 in shards:
				var gem: PackedVector2Array = PackedVector2Array([
					center + tip,
					center + Vector2(tip.x + 3.4, 4),
					center + Vector2(tip.x - 3.4, 4)])
				draw_colored_polygon(gem, Color(0.26, 0.52, 0.59))
				draw_line(center + tip,
						center + Vector2(tip.x, 4),
						Color(0.58, 0.69, 0.75), 1.3)
			var glow: float = 0.35 + 0.2 * sin(anim_time * 2.4)
			draw_circle(center + Vector2(0, -2), 8.0,
					Color(0.37, 0.61, 0.67, glow * 0.35))


func _draw_camp(rect: Rect2) -> void:
	var o: Vector2 = rect.position
	_ground_shadow(rect.grow(-4.0))
	var tent: PackedVector2Array = PackedVector2Array([
		o + Vector2(5, 27), o + Vector2(16, 10), o + Vector2(27, 27)])
	draw_colored_polygon(tent, Color(0.41, 0.34, 0.28))
	var tent_shade: PackedVector2Array = PackedVector2Array([
		o + Vector2(16, 10), o + Vector2(27, 27), o + Vector2(16, 27)])
	draw_colored_polygon(tent_shade, Color(0.32, 0.26, 0.21))
	var door: PackedVector2Array = PackedVector2Array([
		o + Vector2(13, 27), o + Vector2(16, 18), o + Vector2(19, 27)])
	draw_colored_polygon(door, Color(0.15, 0.12, 0.10))
	_draw_banner(o + Vector2(16, 10), Color(0.16, 0.28, 0.52), 1.0)


## Estandarte ondeante sobre mástil (la onda usa el reloj de
## animación; a 8 fps ya se lee el movimiento).
func _draw_banner(top: Vector2, color: Color, alpha: float) -> void:
	draw_line(top, top + Vector2(0, -8), _alpha(COLOR_POLE, alpha), 2.0)
	var wave: float = sin(anim_time * 5.0 + top.x * 0.05) * 1.4
	var flag: PackedVector2Array = PackedVector2Array([
		top + Vector2(0, -8),
		top + Vector2(8, -6.4 + wave),
		top + Vector2(6.5, -4.2 + wave * 0.6),
		top + Vector2(0, -3.6),
	])
	draw_colored_polygon(flag, _alpha(color, alpha))
	draw_line(top + Vector2(0, -8), top + Vector2(8, -6.4 + wave),
			_alpha(color.lightened(0.25), alpha), 1.2)


func _draw_flag(rect: Rect2) -> void:
	var base: Vector2 = rect.position + Vector2(CELL_SIZE * 0.38,
			CELL_SIZE * 0.80)
	var top: Vector2 = rect.position + Vector2(CELL_SIZE * 0.38,
			CELL_SIZE * 0.20)
	_ellipse(base + Vector2(3, 1), 6.0, 2.2, COLOR_SHADOW)
	draw_line(base, top, COLOR_POLE, 3.0)
	var wave: float = sin(anim_time * 6.0
			+ rect.position.x * 0.04) * 1.6
	var flag_points: PackedVector2Array = PackedVector2Array([
		top,
		top + Vector2(CELL_SIZE * 0.36, CELL_SIZE * 0.12 + wave),
		top + Vector2(CELL_SIZE * 0.30, CELL_SIZE * 0.24 + wave * 0.7),
		top + Vector2(0, CELL_SIZE * 0.27),
	])
	draw_colored_polygon(flag_points, COLOR_FLAG)
	draw_line(top, top + Vector2(CELL_SIZE * 0.36,
			CELL_SIZE * 0.12 + wave),
			COLOR_FLAG.lightened(0.30), 1.6)
	# Calavera mínima: peligro legible también en gris (forma).
	draw_circle(top + Vector2(4.5, 4.2), 2.0, Color.WHITE)
	draw_circle(top + Vector2(3.8, 4.0), 0.7, COLOR_DANGER)
	draw_circle(top + Vector2(5.4, 4.0), 0.7, COLOR_DANGER)


func _draw_danger(rect: Rect2) -> void:
	var center: Vector2 = rect.get_center()
	var radius: float = CELL_SIZE * 0.26
	_ellipse(center + Vector2(2, 7), 9.0, 3.2, COLOR_SHADOW)
	for i: int in range(8):
		var angle: float = TAU * float(i) / 8.0
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		draw_line(center + dir * radius * 0.6,
				center + dir * radius * 1.4, COLOR_DANGER, 3.4)
		draw_circle(center + dir * radius * 1.4, 1.8,
				Color(0.30, 0.31, 0.34))
	draw_circle(center, radius, Color(0.16, 0.15, 0.18))
	draw_arc(center, radius, PI * 1.05, PI * 1.8, 14,
			Color(0.42, 0.42, 0.47), 2.2)
	draw_circle(center + Vector2(-radius * 0.32, -radius * 0.36),
			radius * 0.30, Color(0.85, 0.87, 0.90, 0.80))
	draw_circle(center, 2.2, COLOR_EXPLODED)


# --- Entidades con Y-sort (sprites integrados) ---
# Una sola pasada ordenada por la Y de la base de cada entidad:
# decoración alta, recursos, campamento, edificios, criaturas y
# trabajadores. Así un edificio tapa a quien camina detrás y un
# trabajador al sur tapa la base del edificio. Recorte a lo
# visible con margen de 3 casillas por los sprites altos.

func _draw_entities(visible: Rect2i) -> void:
	var grown: Rect2i = visible.grow(3)
	var items: Array[Dictionary] = []
	# Decoración, recursos y campamento desde casillas visibles.
	for y: int in range(grown.position.y,
			grown.position.y + grown.size.y):
		for x: int in range(grown.position.x,
				grown.position.x + grown.size.x):
			if not game.grid.in_bounds(x, y):
				continue
			var idx: int = game.grid.index(x, y)
			if not registry.is_discovered(idx):
				continue
			var base_y: float = float(y + 1) * CELL_SIZE
			if _is_decor_cell(idx):
				items.append({"sort_y": base_y, "kind": "decor",
						"cell": Vector2i(x, y)})
			if game.grid.states[idx] \
					== GridData.TileState.REVEALED \
					and world.resources[idx] \
					!= WorldData.ResourceType.NONE \
					and not _building_cells.has(idx):
				items.append({"sort_y": base_y - 2.0,
						"kind": "resource", "cell": Vector2i(x, y)})
			if idx == world.start_cell \
					and not _building_cells.has(idx):
				items.append({"sort_y": base_y, "kind": "camp",
						"cell": Vector2i(x, y)})
	for entry: Dictionary in dungeon_entrances:
		var entrance_cell: Vector2i = game.grid.coords(
				int(entry.get("cell", -1)))
		if grown.has_point(entrance_cell):
			items.append({"sort_y": float(entrance_cell.y + 1)
					* CELL_SIZE - 6.0, "kind": "dungeon_entrance",
					"entry": entry})
	for entry: Dictionary in buildings:
		var cell: Vector2i = game.grid.coords(
				int(entry.get("cell", -1)))
		if grown.has_point(cell):
			items.append({"sort_y": float(cell.y + 1) * CELL_SIZE,
					"kind": "building", "entry": entry})
	for entry: Dictionary in creatures:
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 12.0,
					"kind": "creature", "entry": entry})
	for entry: Dictionary in workers:
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 11.0,
					"kind": "worker", "entry": entry})
	for entry: Dictionary in enemy_camps:
		var camp_cell: Vector2i = game.grid.coords(
				int(entry.get("cell", -1)))
		if grown.has_point(camp_cell):
			items.append({"sort_y": float(camp_cell.y + 1)
					* CELL_SIZE - 4.0, "kind": "enemy_camp",
					"entry": entry})
	for entry: Dictionary in units:
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 13.0,
					"kind": "unit", "entry": entry})
	for entry: Dictionary in enemies:
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 13.5,
					"kind": "enemy", "entry": entry})
	items.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["sort_y"]) < float(b["sort_y"]))
	for item: Dictionary in items:
		match String(item["kind"]):
			"decor":
				_draw_decor(item["cell"])
			"resource":
				_draw_resource_entity(item["cell"])
			"camp":
				_draw_camp_entity(item["cell"])
			"dungeon_entrance":
				_draw_dungeon_entrance(item["entry"])
			"building":
				_draw_building_entry(item["entry"])
			"creature":
				var creature_entry: Dictionary = item["entry"]
				_draw_creature(creature_entry,
						creature_entry.get("pos", Vector2.ZERO)
						* CELL_SIZE)
			"worker":
				var worker_entry: Dictionary = item["entry"]
				_draw_worker(worker_entry,
						worker_entry.get("pos", Vector2.ZERO)
						* CELL_SIZE)
			"enemy_camp":
				_draw_enemy_camp(item["entry"])
			"unit":
				var unit_entry: Dictionary = item["entry"]
				_draw_unit(unit_entry,
						unit_entry.get("pos", Vector2.ZERO)
						* CELL_SIZE)
			"enemy":
				var enemy_entry: Dictionary = item["entry"]
				_draw_enemy(enemy_entry,
						enemy_entry.get("pos", Vector2.ZERO)
						* CELL_SIZE)


## ¿La casilla lleva decoración alta (árbol, pico, pino)?
func _is_decor_cell(idx: int) -> bool:
	if _building_cells.has(idx) or _dungeon_entrance_cells.has(idx):
		return false
	# Con bandera, la decoración no debe taparla.
	if game.grid.states[idx] == GridData.TileState.FLAGGED:
		return false
	match world.biomes[idx]:
		WorldData.Biome.FOREST, WorldData.Biome.MOUNTAIN:
			return true
		WorldData.Biome.SNOW:
			var cell: Vector2i = game.grid.coords(idx)
			return _cell_hash(cell.x, cell.y, 7) % 3 == 0
	return false


## Decoración alta por bioma con sprite del set; sin sprite,
## respaldo por código (árbol/pino/pico dibujados).
func _draw_decor(cell: Vector2i) -> void:
	var idx: int = game.grid.index(cell.x, cell.y)
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var hash_value: int = _cell_hash(cell.x, cell.y, 7)
	var base: Vector2 = rect.position + Vector2(16, 31)
	# Con número visible, la decoración se corre a una esquina y
	# encoge: la placa manda sobre el adorno.
	var has_number: bool = game.grid.states[idx] \
			== GridData.TileState.REVEALED \
			and int(game.grid.numbers[idx]) > 0 \
			and not game.grid.is_danger(idx)
	match world.biomes[idx]:
		WorldData.Biome.FOREST:
			var tree_keys: Array[StringName] = [
				&"decor_tree_1", &"decor_tree_2", &"decor_tree_3"]
			var main_key: StringName = tree_keys[hash_value % 3]
			var side_key: StringName = tree_keys[
					(hash_value >> 4) % 3]
			if has_number:
				if not _draw_sprite(side_key,
						rect.position + Vector2(6, 14), 24.0,
						Color(0.82, 0.88, 0.82)):
					_draw_tree(rect.position + Vector2(7, 16),
							0.7, hash_value)
				return
			var drawn: bool = _draw_sprite(side_key,
					rect.position + Vector2(7, 30), 34.0,
					Color(0.82, 0.88, 0.82))
			drawn = _draw_sprite(main_key, base, 44.0) or drawn
			if hash_value % 3 == 0:
				_draw_sprite(&"decor_bush",
						rect.position + Vector2(25, 31), 22.0)
			if not drawn:
				_draw_bush(rect.position + Vector2(7, 25), 0.9,
						hash_value)
				_draw_tree(rect.position + Vector2(16, 29), 1.15,
						hash_value)
		WorldData.Biome.MOUNTAIN:
			# Pico nevado en cumbres, roca grande en el resto.
			var key: StringName = &"decor_mountain" \
					if world.elevation[idx] > 0.72 \
					else &"decor_rock"
			var size: float = 52.0 if key == &"decor_mountain" \
					else 40.0
			if has_number:
				base = rect.position + Vector2(7, 15)
				size = 24.0
			if not _draw_sprite(key, base, size):
				_draw_mountain(idx, rect, hash_value)
		WorldData.Biome.SNOW:
			var pine_key: StringName = &"decor_pine_1" \
					if hash_value % 2 == 0 else &"decor_pine_2"
			if has_number:
				base = rect.position + Vector2(6, 15)
			if not _draw_sprite(pine_key, base,
					24.0 if has_number else 40.0):
				_draw_pine(rect.position + Vector2(16, 29), 1.0,
						true)


## Depósito de recurso: sprite en la esquina sureste de la
## casilla (la placa del número va al noroeste); sin sprite,
## respaldo por código.
func _draw_resource_entity(cell: Vector2i) -> void:
	var idx: int = game.grid.index(cell.x, cell.y)
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var resource_type: int = world.resources[idx]
	var keys: Dictionary = {
		WorldData.ResourceType.WOOD: &"resource_wood",
		WorldData.ResourceType.STONE: &"resource_stone",
		WorldData.ResourceType.IRON: &"resource_iron",
		WorldData.ResourceType.GOLD: &"resource_gold",
		WorldData.ResourceType.FOOD: &"resource_food",
		WorldData.ResourceType.CRYSTAL: &"resource_crystal",
	}
	var base: Vector2 = rect.position + Vector2(22, 31)
	_ellipse(base + Vector2(1, -1), 9.0, 3.0, COLOR_SHADOW)
	if resource_type == WorldData.ResourceType.CRYSTAL:
		# Resplandor pulsante: el cristal se lee de lejos.
		_visible_has_smoke = true
		var glow: float = 0.16 + 0.08 * sin(anim_time * 2.4)
		draw_circle(base + Vector2(0, -10), 13.0,
				Color(0.55, 0.30, 0.85, glow))
	if not _draw_sprite(keys.get(resource_type, &""), base, 28.0):
		_draw_resource(rect, resource_type)


## Campamento inicial con sprite; sin sprite, tienda por código.
func _draw_camp_entity(cell: Vector2i) -> void:
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	_ground_shadow(rect.grow(-4.0))
	if not _draw_sprite(&"building_camp",
			rect.position + Vector2(16, 32), 58.0):
		_draw_camp(rect)


# --- Fase 3: edificios ---
# Sprite del set como arte principal (ancla: base centrada en la
# casilla, Y-sort en _draw_entities); un dibujante por código
# (_draw_building_<tipo>) queda como respaldo si el PNG falta.

## Sprite de edificio con orientación: muralla y puerta rotan
## 90° si la fila corre norte-sur (vecinas muralla/puerta).
func _draw_building_sprite(building_id: StringName, cell: Vector2i,
		base: Vector2, size: float, tint: Color) -> bool:
	var key: StringName = _building_sprite_key(building_id)
	var texture: Texture2D = _sprite(key)
	if texture == null:
		return false
	if building_id in [&"wall", &"gate"] and _wall_is_vertical(cell):
		draw_set_transform(base, PI * 0.5, Vector2.ONE)
		draw_texture_rect(texture, _sprite_rect(Vector2.ZERO, size),
				false, tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return true
	return _draw_sprite(key, base, size, tint)


## Entrada de mazmorra descubierta (snapshot filtrado por
## game.gd: nada de entradas sin descubrir). Sprite por tipo a
## 2x2 casillas, pips de peligro/nivel y marca si está limpiada.
func _draw_dungeon_entrance(entry: Dictionary) -> void:
	var cell: Vector2i = game.grid.coords(int(entry.get("cell", -1)))
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var base: Vector2 = rect.position + Vector2(16, 32)
	var cleared: bool = bool(entry.get("cleared", false))
	_ellipse(base + Vector2(2, -1), 24.0, 6.0, COLOR_SHADOW)
	var glow: float = 0.10 + 0.05 * sin(anim_time * 2.2)
	draw_circle(base + Vector2(0, -22), 26.0,
			Color(0.55, 0.30, 0.85, glow))
	_visible_has_smoke = true
	var key: StringName = StringName("dungeon_"
			+ String(entry.get("dungeon_type", "")))
	var tint: Color = Color(0.72, 0.72, 0.72) if cleared else Color.WHITE
	if not _draw_sprite(key, base, DUNGEON_ENTRANCE_SIZE, tint):
		# Respaldo por código: arco de piedra con luz cálida.
		var o: Vector2 = rect.position
		_stone_wall(Rect2(o + Vector2(2, 8), Vector2(7, 23)), 1.0)
		_stone_wall(Rect2(o + Vector2(23, 8), Vector2(7, 23)), 1.0)
		draw_arc(o + Vector2(16, 12), 11.0, PI, TAU, 18,
				COLOR_STONE, 5.0)
		draw_rect(Rect2(o + Vector2(9, 12), Vector2(14, 19)),
				Color(0.05, 0.04, 0.06))
		draw_circle(o + Vector2(16, 24), 4.5,
				Color(0.98, 0.62, 0.25, 0.85))
		_draw_banner(o + Vector2(5, 6), Color(0.62, 0.14, 0.11), 1.0)
		_draw_banner(o + Vector2(27, 6), Color(0.62, 0.14, 0.11), 1.0)
	# Pips de peligro (nivel 1-5) sobre la entrada.
	var level: int = clampi(int(entry.get("danger_level", 1)), 1, 5)
	for i: int in range(level):
		var pip: Vector2 = rect.position + Vector2(
				16.0 + (float(i) - float(level - 1) * 0.5) * 7.0, -34.0)
		draw_circle(pip, 3.0, COLOR_OUTLINE)
		draw_circle(pip, 2.2, Color(0.85, 0.30, 0.20))
	if cleared:
		var mark: Vector2 = rect.position + Vector2(27, -26)
		draw_circle(mark, 6.0, Color(0.05, 0.08, 0.05, 0.9))
		draw_line(mark + Vector2(-3.4, 0.4), mark + Vector2(-1, 3),
				Color(0.55, 0.90, 0.50), 2.4)
		draw_line(mark + Vector2(-1, 3), mark + Vector2(3.8, -3.2),
				Color(0.55, 0.90, 0.50), 2.4)
	if int(entry.get("dungeon_id", -1)) == selected_dungeon_id:
		var pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
		_draw_selection_ring(base + Vector2(0, -1), 27.0,
				_alpha(COLOR_SELECT, pulse), 2.6)
		draw_rect(Rect2(rect.position + Vector2(-13, -38),
				Vector2(58, 70)), _alpha(COLOR_SELECT, pulse * 0.8),
				false, 2.0)


## Objetivo de carta con radio (paso de niebla/juicio del velo):
## cuadrado de radio exacto sobre la casilla bajo el cursor.
func _draw_card_target() -> void:
	if card_target_cell < 0 or game == null:
		return
	var cell: Vector2i = game.grid.coords(card_target_cell)
	var radius: int = maxi(0, card_target_radius)
	var rect: Rect2 = Rect2(
			Vector2(cell - Vector2i(radius, radius)) * CELL_SIZE,
			Vector2(radius * 2 + 1, radius * 2 + 1) * CELL_SIZE)
	var pulse: float = 0.65 + 0.35 * sin(anim_time * 5.0)
	draw_rect(rect, Color(0.55, 0.36, 0.98, 0.16 * pulse))
	draw_rect(rect, _alpha(Color(0.72, 0.52, 1.0), pulse), false, 2.4)
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_SIZE
	draw_arc(center, 10.0, 0.0, TAU, 24,
			_alpha(Color(0.88, 0.76, 1.0), pulse), 2.2)
	_visible_has_smoke = true


func _draw_ghost() -> void:
	if ghost_building_id == &"" \
			or not game.grid.in_bounds(ghost_cell.x, ghost_cell.y):
		return
	var rect: Rect2 = Rect2(Vector2(ghost_cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var tint: Color = Color(0.35, 0.85, 0.38) if ghost_valid \
			else Color(0.85, 0.22, 0.18)
	draw_rect(rect, _alpha(tint, 0.30))
	# Fantasma con el sprite real teñido verde/rojo y translúcido.
	var size: float = float(BUILDING_SPRITE_SIZE.get(
			ghost_building_id, 62.0))
	var ghost_tint: Color = Color(0.65, 1.0, 0.68, 0.62) \
			if ghost_valid else Color(1.0, 0.55, 0.50, 0.62)
	if not _draw_building_sprite(ghost_building_id, ghost_cell,
			rect.position + Vector2(16, 32), size, ghost_tint):
		_draw_building_shape(ghost_building_id, rect, 0.62)
	draw_rect(rect, _alpha(tint, 0.95), false, 2.5)
	# Marca de forma además de color: ✓ válido, ✗ inválido.
	var mark: Vector2 = rect.position + Vector2(25, 6)
	draw_circle(mark, 5.0, Color(0.04, 0.06, 0.05, 0.85))
	if ghost_valid:
		draw_line(mark + Vector2(-3, 0), mark + Vector2(-1, 2.4),
				Color(0.45, 0.95, 0.50), 2.2)
		draw_line(mark + Vector2(-1, 2.4), mark + Vector2(3.2, -2.6),
				Color(0.45, 0.95, 0.50), 2.2)
	else:
		draw_line(mark + Vector2(-2.6, -2.6), mark + Vector2(2.6, 2.6),
				Color(0.58, 0.37, 0.37), 2.2)
		draw_line(mark + Vector2(2.6, -2.6), mark + Vector2(-2.6, 2.6),
				Color(0.58, 0.37, 0.37), 2.2)


func _building_sprite_key(building_id: StringName) -> StringName:
	return StringName("building_" + String(building_id))


## ¿La muralla de esta casilla corre en vertical? Solo
## presentación: mira murallas vecinas para rotar el segmento.
func _wall_is_vertical(cell: Vector2i) -> bool:
	var vertical: bool = false
	var horizontal: bool = false
	for dir: Vector2i in [Vector2i(0, -1), Vector2i(0, 1),
			Vector2i(-1, 0), Vector2i(1, 0)]:
		var neighbor: Vector2i = cell + dir
		if not game.grid.in_bounds(neighbor.x, neighbor.y):
			continue
		var entry: Dictionary = building_at(
				game.grid.index(neighbor.x, neighbor.y))
		if entry.get("building_id", &"") not in [&"wall", &"gate"]:
			continue
		if dir.x == 0:
			vertical = true
		else:
			horizontal = true
	return vertical and not horizontal


## Edificio con sprite del set (Y-sort en _draw_entities). Obra:
## sprite translúcido que se opaca con el progreso, con
## cimientos, esqueleto, andamio y materiales por código encima
## (el set no trae estado de obra). Sin sprite, respaldo por
## código con el dibujante del tipo.
func _draw_building_entry(entry: Dictionary) -> void:
	var cell: Vector2i = game.grid.coords(int(entry.get("cell", -1)))
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var building_id: StringName = entry.get("building_id", &"")
	var is_site: bool = String(entry.get("state", "built")) == "site"
	var upgrading: bool = bool(entry.get("upgrading", false))
	var work_total: int = int(entry.get("work_total", 0))
	var progress: int = int(entry.get("progress", 0))
	var fraction: float = 0.0
	if work_total > 0:
		fraction = clampf(
				float(progress) / float(work_total), 0.0, 1.0)
	var size: float = float(BUILDING_SPRITE_SIZE.get(building_id, 62.0))
	var base: Vector2 = rect.position + Vector2(16, 32)
	var sprite_rect: Rect2 = _sprite_rect(base, size)
	_ground_shadow(rect)
	if is_site:
		_draw_foundation(rect)
	var alpha: float = 0.35 + 0.55 * fraction if is_site else 1.0
	var drawn: bool = _draw_building_sprite(building_id, cell, base,
			size, Color(1, 1, 1, alpha))
	if not drawn:
		_draw_building_shape(building_id, rect,
				0.34 if is_site else 1.0)
	if is_site:
		_draw_frame_skeleton(rect)
		_draw_scaffold(rect)
		_draw_material_piles(rect)
	elif upgrading:
		_draw_scaffold(rect)
		_draw_material_piles(rect)
	# Daño visible: grietas y, si es grave, humo oscuro.
	var hp: int = int(entry.get("hp", 0))
	var hp_max: int = int(entry.get("hp_max", 0))
	if hp_max > 0 and hp < hp_max:
		var hp_fraction: float = clampf(
				float(hp) / float(hp_max), 0.0, 1.0)
		if hp_fraction < 0.65:
			_draw_damage_cracks(rect, hp_fraction)
		if hp_fraction < 0.35 and not is_site:
			_draw_smoke(Vector2(base.x, sprite_rect.position.y + 10),
					Color(0.11, 0.11, 0.12), 1.2)
		var hp_color: Color = Color(0.49, 0.23, 0.23).lerp(
				Color(0.32, 0.55, 0.38), hp_fraction)
		_draw_bar(Rect2(Vector2(rect.position.x + 3,
				sprite_rect.position.y - 6), Vector2(26, 4)),
				hp_fraction, hp_color)
	if is_site or upgrading:
		_draw_bar(Rect2(rect.position + Vector2(3, 28),
				Vector2(26, 4)), fraction, Color(0.32, 0.55, 0.38))
	# Pips de nivel abajo a la izquierda (1-3).
	var level: int = clampi(int(entry.get("level", 1)), 1, 3)
	for i: int in range(level):
		var pip: Vector2 = rect.position + Vector2(5 + i * 6, 24)
		draw_circle(pip, 2.4, COLOR_OUTLINE)
		draw_circle(pip, 1.8,
				Color(0.94, 0.74, 0.28) if level >= 3
				else COLOR_SELECT)


func _draw_bar(bar_rect: Rect2, fraction: float, fill: Color) -> void:
	draw_rect(bar_rect, Color(0.03, 0.04, 0.04, 0.82))
	if fraction > 0.0:
		draw_rect(Rect2(bar_rect.position,
				Vector2(bar_rect.size.x * fraction, bar_rect.size.y)),
				fill)
		draw_line(bar_rect.position + Vector2(0, 1),
				bar_rect.position + Vector2(
						bar_rect.size.x * fraction, 1),
				fill.lightened(0.35), 1.2)
	draw_rect(bar_rect, Color(0.00, 0.00, 0.00, 0.55), false, 1.0)


func _draw_foundation(rect: Rect2) -> void:
	var o: Vector2 = rect.position
	draw_rect(Rect2(o + Vector2(3, 24), Vector2(26, 6)),
			Color(0.36, 0.36, 0.36))
	for i: int in range(5):
		draw_rect(Rect2(o + Vector2(4 + i * 5.2, 25), Vector2(4, 4)),
				Color(0.44, 0.44, 0.44))
	draw_rect(Rect2(o + Vector2(3, 24), Vector2(26, 6)),
			_alpha(COLOR_OUTLINE, 0.7), false, 1.2)


func _draw_frame_skeleton(rect: Rect2) -> void:
	var o: Vector2 = rect.position
	var beam: Color = Color(0.38, 0.33, 0.26)
	draw_line(o + Vector2(6, 28), o + Vector2(6, 14), beam, 2.8)
	draw_line(o + Vector2(26, 28), o + Vector2(26, 14), beam, 2.8)
	draw_line(o + Vector2(5, 15), o + Vector2(27, 15), beam, 2.6)
	# Cabios del tejado aún sin tejas.
	draw_line(o + Vector2(5, 15), o + Vector2(16, 6), beam, 2.4)
	draw_line(o + Vector2(27, 15), o + Vector2(16, 6), beam, 2.4)
	draw_line(o + Vector2(10, 11), o + Vector2(22, 11),
			_alpha(beam, 0.8), 1.8)


func _draw_scaffold(rect: Rect2) -> void:
	var o: Vector2 = rect.position
	var post: Color = Color(0.36, 0.31, 0.24)
	var plank: Color = Color(0.48, 0.43, 0.35)
	draw_line(o + Vector2(2, 30), o + Vector2(2, 3), post, 2.4)
	draw_line(o + Vector2(30, 30), o + Vector2(30, 3), post, 2.4)
	# Dos niveles de tablones con baranda.
	for level_y: float in [18.0, 7.0]:
		draw_rect(Rect2(o + Vector2(1, level_y), Vector2(30, 2.6)),
				plank)
		draw_line(o + Vector2(2, level_y - 4),
				o + Vector2(30, level_y - 4), _alpha(post, 0.85), 1.6)
	# Diagonal y escalera.
	draw_line(o + Vector2(2, 30), o + Vector2(30, 7),
			_alpha(post, 0.55), 1.6)
	draw_line(o + Vector2(24, 30), o + Vector2(27, 18), post, 1.8)
	draw_line(o + Vector2(27, 30), o + Vector2(30, 18), post, 1.8)
	for i: int in range(3):
		var rung_y: float = 27.0 - float(i * 3.4)
		draw_line(o + Vector2(24.8 + float(i) * 0.8, rung_y),
				o + Vector2(27.8 + float(i) * 0.8, rung_y), plank, 1.6)


func _draw_material_piles(rect: Rect2) -> void:
	var o: Vector2 = rect.position
	# Troncos a la izquierda, piedras a la derecha, caja al frente.
	for offset: Vector2 in [Vector2(5, 30), Vector2(9, 30),
			Vector2(7, 26.5)]:
		draw_circle(o + offset, 2.6, Color(0.29, 0.24, 0.19))
		draw_circle(o + offset, 1.8, Color(0.50, 0.45, 0.38))
	_draw_rock(o + Vector2(26, 29), 0.6)
	draw_rect(Rect2(o + Vector2(13, 27), Vector2(6, 5)),
			Color(0.45, 0.40, 0.33))
	draw_line(o + Vector2(13, 27), o + Vector2(19, 32),
			COLOR_WOOD_DARK, 1.4)
	draw_line(o + Vector2(19, 27), o + Vector2(13, 32),
			COLOR_WOOD_DARK, 1.4)


func _draw_damage_cracks(rect: Rect2, hp_fraction: float) -> void:
	var o: Vector2 = rect.position
	var crack: Color = Color(0.05, 0.05, 0.05, 0.75)
	draw_line(o + Vector2(10, 12), o + Vector2(13, 19), crack, 1.6)
	draw_line(o + Vector2(13, 19), o + Vector2(11, 26), crack, 1.4)
	draw_line(o + Vector2(13, 19), o + Vector2(17, 22), crack, 1.2)
	if hp_fraction < 0.4:
		draw_line(o + Vector2(23, 10), o + Vector2(21, 18), crack, 1.6)
		draw_line(o + Vector2(21, 18), o + Vector2(24, 25), crack, 1.4)


## Humo en volutas que suben, crecen y se desvanecen. Marca la
## vista como animada para el redibujo a ~8 fps.
func _draw_smoke(origin: Vector2, color: Color,
		scale_factor: float = 1.0) -> void:
	_visible_has_smoke = true
	for i: int in range(3):
		var t: float = fmod(anim_time * 0.42 + float(i) / 3.0
				+ origin.x * 0.01, 1.0)
		var pos: Vector2 = origin + Vector2(
				sin(t * 5.0 + float(i)) * 2.0 + t * 4.0,
				-t * 15.0 * scale_factor)
		var radius: float = (2.0 + t * 4.2) * scale_factor
		draw_circle(pos, radius,
				_alpha(color, (1.0 - t) * 0.42))


func _draw_chimney(o: Vector2, x: float, y: float, alpha: float,
		smoke_color: Color) -> void:
	draw_rect(Rect2(o + Vector2(x, y), Vector2(5, 9)),
			_alpha(Color(0.34, 0.29, 0.28), alpha))
	draw_line(o + Vector2(x, y + 3), o + Vector2(x + 5, y + 3),
			_alpha(Color(0.25, 0.20, 0.20), alpha), 1.2)
	draw_line(o + Vector2(x, y + 6), o + Vector2(x + 5, y + 6),
			_alpha(Color(0.25, 0.20, 0.20), alpha), 1.2)
	draw_rect(Rect2(o + Vector2(x - 0.8, y - 1.6), Vector2(6.6, 2.2)),
			_alpha(COLOR_STONE_DARK, alpha))
	if alpha >= 0.99:
		_draw_smoke(o + Vector2(x + 2.5, y - 3), smoke_color)


## Muro de piedra con hiladas, juntas alternas y sombra al este.
func _stone_wall(wall: Rect2, alpha: float,
		base: Color = COLOR_STONE) -> void:
	draw_rect(wall, _alpha(base, alpha))
	var rows: int = maxi(1, int(wall.size.y / 5.0))
	for row: int in range(rows + 1):
		var y: float = wall.position.y + float(row) * 5.0
		if y > wall.position.y + wall.size.y:
			break
		draw_line(Vector2(wall.position.x, y),
				Vector2(wall.position.x + wall.size.x, y),
				_alpha(base.darkened(0.28), alpha), 1.1)
		var offset: float = 4.0 if row % 2 == 0 else 0.0
		var joint_x: float = wall.position.x + offset + 4.0
		while joint_x < wall.position.x + wall.size.x - 1.0:
			draw_line(Vector2(joint_x, y),
					Vector2(joint_x, minf(y + 5.0,
							wall.position.y + wall.size.y)),
					_alpha(base.darkened(0.24), alpha), 1.0)
			joint_x += 8.0
	# Luz noroeste: borde superior claro, franja de sombra al este.
	draw_line(wall.position,
			wall.position + Vector2(wall.size.x, 0),
			_alpha(base.lightened(0.22), alpha), 1.8)
	draw_rect(Rect2(wall.position + Vector2(wall.size.x - 3.5, 0),
			Vector2(3.5, wall.size.y)),
			_alpha(base.darkened(0.20), alpha * 0.8))
	draw_rect(wall, _alpha(COLOR_OUTLINE, alpha * 0.85), false, 1.4)


## Muro de madera con tablones verticales y vigas.
func _wood_wall(wall: Rect2, alpha: float,
		base: Color = COLOR_WOOD_LIGHT) -> void:
	draw_rect(wall, _alpha(base, alpha))
	var plank_x: float = wall.position.x + 4.0
	while plank_x < wall.position.x + wall.size.x - 1.0:
		draw_line(Vector2(plank_x, wall.position.y),
				Vector2(plank_x, wall.position.y + wall.size.y),
				_alpha(base.darkened(0.26), alpha), 1.1)
		plank_x += 4.5
	draw_rect(Rect2(wall.position, Vector2(wall.size.x, 2.6)),
			_alpha(COLOR_WOOD_DARK, alpha))
	draw_rect(Rect2(wall.position + Vector2(0, wall.size.y - 2.6),
			Vector2(wall.size.x, 2.6)),
			_alpha(COLOR_WOOD_DARK, alpha))
	draw_rect(Rect2(wall.position + Vector2(wall.size.x - 3.0, 0),
			Vector2(3.0, wall.size.y)),
			_alpha(base.darkened(0.18), alpha * 0.8))
	draw_rect(wall, _alpha(COLOR_OUTLINE, alpha * 0.85), false, 1.4)


## Tejado a dos aguas con tejas: filas, cumbrera iluminada, cara
## este en sombra y alero con sombra sobre el muro.
func _tile_roof(o: Vector2, left_x: float, right_x: float,
		eave_y: float, ridge_y: float, color: Color,
		alpha: float) -> void:
	var ridge_x: float = (left_x + right_x) * 0.5
	var roof: PackedVector2Array = PackedVector2Array([
		o + Vector2(left_x, eave_y), o + Vector2(ridge_x, ridge_y),
		o + Vector2(right_x, eave_y)])
	draw_colored_polygon(roof, _alpha(color, alpha))
	var shade: PackedVector2Array = PackedVector2Array([
		o + Vector2(ridge_x, ridge_y), o + Vector2(right_x, eave_y),
		o + Vector2(ridge_x, eave_y)])
	draw_colored_polygon(shade, _alpha(color.darkened(0.24), alpha))
	if _detail or alpha < 0.99:
		# Filas de tejas siguiendo la pendiente.
		var rows: int = 3
		for row: int in range(1, rows + 1):
			var t: float = float(row) / float(rows + 1)
			var y: float = lerpf(ridge_y, eave_y, t)
			var half: float = lerpf(0.0, (right_x - left_x) * 0.5, t)
			draw_line(o + Vector2(ridge_x - half, y),
					o + Vector2(ridge_x + half, y),
					_alpha(color.darkened(0.30), alpha), 1.3)
			# Juntas verticales alternas entre filas.
			var joints: int = 2 + row * 2
			for joint: int in range(joints):
				var jx: float = ridge_x - half \
						+ (2.0 * half) * float(joint + 1) \
						/ float(joints + 1)
				draw_line(o + Vector2(jx, y - 2.2),
						o + Vector2(jx, y),
						_alpha(color.darkened(0.22), alpha), 1.0)
	# Cumbrera y alero.
	draw_line(o + Vector2(ridge_x - 3.5, ridge_y + 0.6),
			o + Vector2(ridge_x + 3.5, ridge_y + 0.6),
			_alpha(color.lightened(0.30), alpha), 2.4)
	draw_line(o + Vector2(left_x, eave_y),
			o + Vector2(right_x, eave_y),
			_alpha(color.darkened(0.38), alpha), 2.2)


func _window_lit(o: Vector2, x: float, y: float, alpha: float) -> void:
	draw_rect(Rect2(o + Vector2(x - 0.8, y - 0.8), Vector2(5.6, 6.6)),
			_alpha(COLOR_WOOD_DARK, alpha))
	var flicker: float = 0.9 + 0.1 * sin(anim_time * 7.0 + x)
	draw_rect(Rect2(o + Vector2(x, y), Vector2(4, 5)),
			_alpha(COLOR_WINDOW_LIT, alpha * flicker))
	draw_line(o + Vector2(x + 2, y), o + Vector2(x + 2, y + 5),
			_alpha(COLOR_WOOD_DARK, alpha), 1.1)
	draw_line(o + Vector2(x, y + 2.5), o + Vector2(x + 4, y + 2.5),
			_alpha(COLOR_WOOD_DARK, alpha), 1.1)
	if alpha >= 0.99:
		draw_circle(o + Vector2(x + 2, y + 2.5), 5.5,
				Color(0.94, 0.65, 0.28, 0.13))


func _door(o: Vector2, x: float, y: float, width: float,
		height: float, alpha: float) -> void:
	draw_rect(Rect2(o + Vector2(x - 1, y - 1),
			Vector2(width + 2, height + 1)),
			_alpha(COLOR_STONE_DARK, alpha))
	draw_rect(Rect2(o + Vector2(x, y), Vector2(width, height)),
			_alpha(Color(0.24, 0.20, 0.16), alpha))
	draw_line(o + Vector2(x + width * 0.5, y),
			o + Vector2(x + width * 0.5, y + height),
			_alpha(Color(0.17, 0.14, 0.11), alpha), 1.2)
	draw_circle(o + Vector2(x + width - 1.6, y + height * 0.55), 1.0,
			_alpha(Color(0.68, 0.54, 0.24), alpha))
	# Peldaño de piedra.
	draw_rect(Rect2(o + Vector2(x - 1.5, y + height),
			Vector2(width + 3, 2.0)),
			_alpha(COLOR_STONE, alpha))


func _torch(o: Vector2, x: float, y: float, alpha: float) -> void:
	draw_line(o + Vector2(x, y + 5), o + Vector2(x, y),
			_alpha(COLOR_POLE, alpha), 2.0)
	var flicker: float = sin(anim_time * 11.0 + x * 2.0) * 0.8
	var flame: PackedVector2Array = PackedVector2Array([
		o + Vector2(x - 2.0, y), o + Vector2(x + flicker, y - 5.0),
		o + Vector2(x + 2.0, y)])
	draw_colored_polygon(flame, _alpha(Color(0.92, 0.50, 0.14), alpha))
	draw_circle(o + Vector2(x, y - 1.6), 1.4,
			_alpha(Color(0.94, 0.77, 0.37), alpha))
	if alpha >= 0.99:
		_visible_has_smoke = true
		draw_circle(o + Vector2(x, y - 2), 6.0,
				Color(0.94, 0.56, 0.20, 0.14))


## Despachador: un dibujante por tipo (sustituible por sprite).
func _draw_building_shape(building_id: StringName, rect: Rect2,
		alpha: float) -> void:
	match building_id:
		&"command_center":
			_draw_building_command_center(rect, alpha)
		&"house":
			_draw_building_house(rect, alpha)
		&"warehouse":
			_draw_building_warehouse(rect, alpha)
		&"farm":
			_draw_building_farm(rect, alpha)
		&"mine":
			_draw_building_mine(rect, alpha)
		&"barracks":
			_draw_building_barracks(rect, alpha)
		&"defensive_tower":
			_draw_building_defensive_tower(rect, alpha)
		&"wall":
			_draw_building_wall(rect, alpha)
		&"gate":
			_draw_building_gate(rect, alpha)
		&"workshop":
			_draw_building_workshop(rect, alpha)
		&"smithy":
			_draw_building_smithy(rect, alpha)
		&"watchtower":
			_draw_building_watchtower(rect, alpha)
		_:
			_draw_building_unknown(rect, alpha)


## Puerta de muralla por código (respaldo): dos torres y portón.
func _draw_building_gate(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_stone_wall(Rect2(o + Vector2(1, 9), Vector2(8, 21)), alpha)
	_stone_wall(Rect2(o + Vector2(23, 9), Vector2(8, 21)), alpha)
	draw_rect(Rect2(o + Vector2(9, 14), Vector2(14, 16)),
			_alpha(COLOR_WOOD_DARK, alpha))
	for i: int in range(3):
		draw_line(o + Vector2(12 + i * 4, 15),
				o + Vector2(12 + i * 4, 29),
				_alpha(COLOR_WOOD, alpha), 1.6)
	draw_arc(o + Vector2(16, 15), 8.0, PI, TAU, 16,
			_alpha(COLOR_STONE, alpha), 4.0)
	_draw_banner(o + Vector2(5, 7), Color(0.62, 0.14, 0.11), alpha)
	_draw_banner(o + Vector2(27, 7), Color(0.62, 0.14, 0.11), alpha)


func _draw_building_command_center(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Torreones de esquina con chapitel azul acero.
	for tx: float in [2.0, 24.0]:
		_stone_wall(Rect2(o + Vector2(tx, 12), Vector2(6, 17)), alpha)
		var spire: PackedVector2Array = PackedVector2Array([
			o + Vector2(tx - 1, 13), o + Vector2(tx + 3, 4),
			o + Vector2(tx + 7, 13)])
		draw_colored_polygon(spire,
				_alpha(Color(0.19, 0.26, 0.38), alpha))
	# Torreón central de piedra gris con almenas.
	_stone_wall(Rect2(o + Vector2(8, 8), Vector2(16, 21)), alpha)
	for i: int in range(4):
		draw_rect(Rect2(o + Vector2(8 + i * 4.4, 4.5), Vector2(3, 4)),
				_alpha(COLOR_STONE_DARK, alpha))
	draw_rect(Rect2(o + Vector2(8, 8), Vector2(16, 2.2)),
			_alpha(Color(0.68, 0.54, 0.24), alpha))
	# Portón en arco, ventanas encendidas y antorchas.
	var gate: PackedVector2Array = PackedVector2Array([
		o + Vector2(13, 29), o + Vector2(13, 21),
		o + Vector2(16, 18.5), o + Vector2(19, 21),
		o + Vector2(19, 29)])
	draw_colored_polygon(gate, _alpha(Color(0.21, 0.17, 0.14), alpha))
	draw_line(o + Vector2(16, 19), o + Vector2(16, 29),
			_alpha(Color(0.13, 0.11, 0.09), alpha), 1.4)
	_window_lit(o, 10.5, 12, alpha)
	_window_lit(o, 18.5, 12, alpha)
	_torch(o, 11.5, 21, alpha)
	_torch(o, 20.5, 21, alpha)
	_draw_banner(o + Vector2(16, 4.5), Color(0.16, 0.28, 0.52), alpha)


func _draw_building_house(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Muros de cal con entramado de madera.
	draw_rect(Rect2(o + Vector2(6, 16), Vector2(20, 13)),
			_alpha(Color(0.60, 0.59, 0.57), alpha))
	draw_rect(Rect2(o + Vector2(6, 16), Vector2(20, 13)),
			_alpha(COLOR_OUTLINE, alpha * 0.8), false, 1.4)
	for beam_x: float in [6.0, 15.0, 24.5]:
		draw_rect(Rect2(o + Vector2(beam_x, 16), Vector2(1.8, 13)),
				_alpha(COLOR_WOOD_DARK, alpha))
	draw_rect(Rect2(o + Vector2(6, 16), Vector2(20, 1.8)),
			_alpha(COLOR_WOOD_DARK, alpha))
	_draw_chimney(o, 21, 6, alpha, Color(0.60, 0.63, 0.69))
	_tile_roof(o, 3.5, 28.5, 17, 6.5, COLOR_ROOF_RED, alpha)
	_door(o, 13.5, 21, 5, 8, alpha)
	_window_lit(o, 8.5, 20, alpha)
	_window_lit(o, 20.5, 20, alpha)
	# Jardinera con flores bajo la ventana.
	draw_rect(Rect2(o + Vector2(7.5, 26), Vector2(7, 2.4)),
			_alpha(COLOR_WOOD, alpha))
	for i: int in range(3):
		draw_circle(o + Vector2(9 + i * 2.4, 25.4), 1.2,
				_alpha(Color(0.54, 0.37, 0.41), alpha))


func _draw_building_warehouse(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_wood_wall(Rect2(o + Vector2(3, 14), Vector2(26, 15)), alpha)
	_tile_roof(o, 1.5, 30.5, 15, 6, COLOR_ROOF_ORANGE, alpha)
	# Portón doble con aspas.
	draw_rect(Rect2(o + Vector2(11, 18), Vector2(10, 11)),
			_alpha(Color(0.28, 0.23, 0.19), alpha))
	draw_line(o + Vector2(16, 18), o + Vector2(16, 29),
			_alpha(COLOR_WOOD_DARK, alpha), 1.6)
	draw_line(o + Vector2(11, 18), o + Vector2(16, 29),
			_alpha(COLOR_WOOD_DARK, alpha), 1.6)
	draw_line(o + Vector2(21, 18), o + Vector2(16, 29),
			_alpha(COLOR_WOOD_DARK, alpha), 1.6)
	# Pluma de carga con caja colgando.
	draw_line(o + Vector2(16, 8), o + Vector2(16, 4),
			_alpha(COLOR_WOOD_DARK, alpha), 2.2)
	draw_line(o + Vector2(16, 4), o + Vector2(24, 6),
			_alpha(COLOR_WOOD_DARK, alpha), 2.0)
	draw_line(o + Vector2(24, 6), o + Vector2(24, 11),
			_alpha(Color(0.19, 0.18, 0.15), alpha), 1.2)
	draw_rect(Rect2(o + Vector2(21.5, 11), Vector2(5, 4.5)),
			_alpha(Color(0.47, 0.41, 0.34), alpha))
	# Cajas y barril a los lados.
	draw_rect(Rect2(o + Vector2(4, 24), Vector2(6, 5)),
			_alpha(Color(0.47, 0.41, 0.34), alpha))
	draw_line(o + Vector2(4, 24), o + Vector2(10, 29),
			_alpha(COLOR_WOOD_DARK, alpha), 1.3)
	_draw_barrel(o + Vector2(26, 29), alpha)


func _draw_barrel(base: Vector2, alpha: float) -> void:
	draw_rect(Rect2(base + Vector2(-2.6, -6), Vector2(5.2, 6)),
			_alpha(Color(0.38, 0.26, 0.16), alpha))
	draw_line(base + Vector2(-2.6, -4.4), base + Vector2(2.6, -4.4),
			_alpha(Color(0.22, 0.22, 0.24), alpha), 1.3)
	draw_line(base + Vector2(-2.6, -1.6), base + Vector2(2.6, -1.6),
			_alpha(Color(0.22, 0.22, 0.24), alpha), 1.3)
	draw_arc(base + Vector2(0, -6), 2.6, PI, TAU, 10,
			_alpha(Color(0.45, 0.39, 0.32), alpha), 1.6)


func _draw_building_farm(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Campo labrado con surcos y cultivo en filas.
	draw_rect(Rect2(o + Vector2(2, 7), Vector2(28, 23)),
			_alpha(Color(0.29, 0.24, 0.20), alpha))
	for row: int in range(4):
		var y: float = 11.0 + float(row * 5)
		draw_line(o + Vector2(3, y), o + Vector2(29, y),
				_alpha(Color(0.21, 0.17, 0.14), alpha), 2.6)
		for col: int in range(5):
			var cx: float = 6.0 + float(col * 5.4)
			# Trigo dorado con espiga.
			draw_line(o + Vector2(cx, y + 1), o + Vector2(cx, y - 3.4),
					_alpha(Color(0.51, 0.46, 0.30), alpha), 1.5)
			draw_circle(o + Vector2(cx, y - 4), 1.7,
					_alpha(Color(0.89, 0.70, 0.29), alpha))
	# Valla perimetral con puerta.
	for fx: float in [3.0, 10.0, 22.0, 28.0]:
		draw_line(o + Vector2(fx, 30), o + Vector2(fx, 24),
				_alpha(COLOR_WOOD_DARK, alpha), 2.2)
	draw_line(o + Vector2(2, 26), o + Vector2(13, 26),
			_alpha(COLOR_WOOD, alpha), 1.8)
	draw_line(o + Vector2(20, 26), o + Vector2(30, 26),
			_alpha(COLOR_WOOD, alpha), 1.8)
	# Espantapájaros.
	draw_line(o + Vector2(16, 16), o + Vector2(16, 5),
			_alpha(COLOR_POLE, alpha), 2.0)
	draw_line(o + Vector2(11, 9), o + Vector2(21, 9),
			_alpha(COLOR_POLE, alpha), 1.8)
	draw_circle(o + Vector2(16, 4), 2.6,
			_alpha(Color(0.57, 0.55, 0.48), alpha))
	draw_line(o + Vector2(12.5, 2.4), o + Vector2(19.5, 2.4),
			_alpha(Color(0.50, 0.45, 0.30), alpha), 2.2)
	var shirt: PackedVector2Array = PackedVector2Array([
		o + Vector2(13, 7), o + Vector2(19, 7),
		o + Vector2(18, 13), o + Vector2(14, 13)])
	draw_colored_polygon(shirt, _alpha(Color(0.33, 0.24, 0.28), alpha))
	# Bala de heno.
	draw_circle(o + Vector2(26, 10), 3.6,
			_alpha(Color(0.56, 0.51, 0.37), alpha))
	draw_arc(o + Vector2(26, 10), 2.4, 0.0, TAU, 14,
			_alpha(Color(0.43, 0.38, 0.26), alpha), 1.3)


func _draw_building_mine(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Frente rocoso con caras y vetas.
	var rock: PackedVector2Array = PackedVector2Array([
		o + Vector2(2, 30), o + Vector2(5, 11), o + Vector2(14, 4),
		o + Vector2(24, 8), o + Vector2(30, 30)])
	draw_colored_polygon(rock, _alpha(Color(0.34, 0.34, 0.35), alpha))
	var rock_shade: PackedVector2Array = PackedVector2Array([
		o + Vector2(14, 4), o + Vector2(24, 8), o + Vector2(30, 30),
		o + Vector2(16, 30)])
	draw_colored_polygon(rock_shade,
			_alpha(Color(0.26, 0.26, 0.27), alpha))
	draw_line(o + Vector2(6, 16), o + Vector2(11, 10),
			_alpha(Color(0.46, 0.47, 0.48), alpha), 1.6)
	for offset: Vector2 in [Vector2(8, 22), Vector2(25, 18),
			Vector2(22, 25)]:
		draw_circle(o + offset, 1.7,
				_alpha(Color(0.51, 0.36, 0.25), alpha))
	# Boca apuntalada con oscuridad y farol.
	var mouth: PackedVector2Array = PackedVector2Array([
		o + Vector2(11, 30), o + Vector2(11, 18),
		o + Vector2(16, 14), o + Vector2(21, 18),
		o + Vector2(21, 30)])
	draw_colored_polygon(mouth, _alpha(Color(0.03, 0.02, 0.03), alpha))
	draw_line(o + Vector2(10, 30), o + Vector2(10, 16),
			_alpha(COLOR_WOOD_DARK, alpha), 3.0)
	draw_line(o + Vector2(22, 30), o + Vector2(22, 16),
			_alpha(COLOR_WOOD_DARK, alpha), 3.0)
	draw_line(o + Vector2(8.5, 15), o + Vector2(23.5, 15),
			_alpha(COLOR_WOOD_DARK, alpha), 3.2)
	_torch(o, 25.5, 20, alpha)
	# Raíles y vagoneta con mineral.
	draw_line(o + Vector2(13.5, 30), o + Vector2(12, 32),
			_alpha(Color(0.38, 0.40, 0.44), alpha), 1.6)
	draw_line(o + Vector2(18.5, 30), o + Vector2(20, 32),
			_alpha(Color(0.38, 0.40, 0.44), alpha), 1.6)
	var cart: PackedVector2Array = PackedVector2Array([
		o + Vector2(23, 26), o + Vector2(30, 26),
		o + Vector2(28.6, 30), o + Vector2(24.2, 30)])
	draw_colored_polygon(cart, _alpha(Color(0.23, 0.22, 0.23), alpha))
	draw_circle(o + Vector2(25.5, 25.4), 2.0,
			_alpha(Color(0.30, 0.31, 0.34), alpha))
	draw_circle(o + Vector2(28, 25), 1.7,
			_alpha(Color(0.51, 0.36, 0.25), alpha))


func _draw_building_barracks(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_stone_wall(Rect2(o + Vector2(4, 20), Vector2(24, 9)), alpha)
	_wood_wall(Rect2(o + Vector2(4, 13), Vector2(24, 8)), alpha,
			Color(0.52, 0.51, 0.47))
	_tile_roof(o, 2, 30, 14, 5.5, Color(0.26, 0.25, 0.33), alpha)
	_door(o, 13.5, 21, 5, 8, alpha)
	_window_lit(o, 7, 15.5, alpha)
	_window_lit(o, 21, 15.5, alpha)
	# Escudo con cruz y lanzas cruzadas sobre la puerta.
	draw_circle(o + Vector2(16, 17.5), 4.6,
			_alpha(Color(0.55, 0.13, 0.12), alpha))
	draw_arc(o + Vector2(16, 17.5), 4.6, 0.0, TAU, 18,
			_alpha(Color(0.68, 0.54, 0.24), alpha), 1.6)
	draw_line(o + Vector2(16, 14), o + Vector2(16, 21),
			_alpha(Color.WHITE, alpha), 2.0)
	draw_line(o + Vector2(12.6, 17.5), o + Vector2(19.4, 17.5),
			_alpha(Color.WHITE, alpha), 2.0)
	for side: float in [-1.0, 1.0]:
		var base: Vector2 = o + Vector2(16 + side * 7, 29)
		var tip: Vector2 = o + Vector2(16 + side * 3.4, 16)
		draw_line(base, tip, _alpha(COLOR_POLE, alpha), 1.8)
		draw_circle(tip, 1.5, _alpha(Color(0.53, 0.56, 0.62), alpha))
	_draw_banner(o + Vector2(16, 5.5), Color(0.55, 0.13, 0.12), alpha)


func _draw_building_defensive_tower(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Torre de piedra ligeramente troncocónica con almenas.
	var body: PackedVector2Array = PackedVector2Array([
		o + Vector2(9, 30), o + Vector2(11, 9),
		o + Vector2(21, 9), o + Vector2(23, 30)])
	draw_colored_polygon(body, _alpha(COLOR_STONE, alpha))
	var shade: PackedVector2Array = PackedVector2Array([
		o + Vector2(17, 9), o + Vector2(21, 9),
		o + Vector2(23, 30), o + Vector2(18, 30)])
	draw_colored_polygon(shade, _alpha(COLOR_STONE_DARK, alpha * 0.75))
	for row_y: float in [14.0, 19.0, 24.0]:
		draw_line(o + Vector2(10, row_y), o + Vector2(22, row_y),
				_alpha(COLOR_STONE_DARK, alpha), 1.2)
	draw_rect(Rect2(o + Vector2(8, 7), Vector2(16, 3)),
			_alpha(COLOR_STONE_DARK, alpha))
	for i: int in range(4):
		draw_rect(Rect2(o + Vector2(8 + i * 4.4, 3.5), Vector2(3, 4)),
				_alpha(COLOR_STONE, alpha))
	# Aspillera, ventana encendida, puerta y antorcha.
	draw_rect(Rect2(o + Vector2(14.6, 12), Vector2(2.8, 6)),
			_alpha(Color(0.05, 0.05, 0.06), alpha))
	_window_lit(o, 14, 20, alpha)
	_door(o, 13.5, 24.5, 5, 5.5, alpha)
	_torch(o, 21.5, 22, alpha)
	_draw_banner(o + Vector2(16, 3.5), Color(0.16, 0.28, 0.52), alpha)


func _draw_building_wall(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Tramo de muralla de borde a borde: conecta con las vecinas.
	_stone_wall(Rect2(o + Vector2(0, 13), Vector2(32, 17)), alpha)
	for i: int in range(4):
		draw_rect(Rect2(o + Vector2(1.5 + i * 8, 7.5), Vector2(5, 6)),
				_alpha(COLOR_STONE, alpha))
		draw_rect(Rect2(o + Vector2(1.5 + i * 8, 7.5), Vector2(5, 6)),
				_alpha(COLOR_OUTLINE, alpha * 0.8), false, 1.2)
	draw_rect(Rect2(o + Vector2(0, 12), Vector2(32, 2.4)),
			_alpha(COLOR_STONE_LIGHT, alpha))
	# Musgo y grieta: piedra vieja de frontera.
	for offset: Vector2 in [Vector2(6, 26), Vector2(24, 22),
			Vector2(15, 28)]:
		draw_circle(o + offset, 2.4,
				_alpha(Color(0.25, 0.35, 0.26, 0.75), alpha))
	_torch(o, 16, 12, alpha)


func _draw_building_workshop(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_wood_wall(Rect2(o + Vector2(5, 16), Vector2(22, 13)), alpha,
			Color(0.53, 0.51, 0.46))
	_draw_chimney(o, 22, 5, alpha, Color(0.58, 0.61, 0.67))
	_tile_roof(o, 3, 29, 17, 7, Color(0.32, 0.27, 0.21), alpha)
	_door(o, 7.5, 21, 5, 8, alpha)
	_window_lit(o, 20, 19.5, alpha)
	# Toldo a rayas sobre el banco de trabajo.
	for i: int in range(4):
		var stripe_color: Color = Color(0.45, 0.28, 0.25) \
				if i % 2 == 0 else Color(0.61, 0.62, 0.60)
		var stripe: PackedVector2Array = PackedVector2Array([
			o + Vector2(14 + i * 3.4, 18),
			o + Vector2(17.4 + i * 3.4, 18),
			o + Vector2(18.4 + i * 3.4, 21.5),
			o + Vector2(15 + i * 3.4, 21.5)])
		draw_colored_polygon(stripe, _alpha(stripe_color, alpha))
	# Banco con herramientas y engranaje colgante.
	draw_rect(Rect2(o + Vector2(15, 25), Vector2(12, 2.4)),
			_alpha(COLOR_WOOD_DARK, alpha))
	draw_line(o + Vector2(16, 27.4), o + Vector2(16, 30),
			_alpha(COLOR_WOOD_DARK, alpha), 1.8)
	draw_line(o + Vector2(26, 27.4), o + Vector2(26, 30),
			_alpha(COLOR_WOOD_DARK, alpha), 1.8)
	var gear: Vector2 = o + Vector2(21, 23.4)
	for i: int in range(6):
		var angle: float = TAU * float(i) / 6.0 + anim_time * 0.6
		var dir: Vector2 = Vector2(cos(angle), sin(angle))
		draw_line(gear + dir * 2.2, gear + dir * 3.8,
				_alpha(Color(0.23, 0.25, 0.28), alpha), 1.8)
	draw_circle(gear, 2.6, _alpha(Color(0.34, 0.36, 0.41), alpha))
	draw_circle(gear, 1.1, _alpha(Color(0.11, 0.11, 0.12), alpha))


func _draw_building_smithy(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_stone_wall(Rect2(o + Vector2(4, 16), Vector2(24, 13)), alpha,
			Color(0.32, 0.32, 0.33))
	_draw_chimney(o, 22, 3, alpha, Color(0.20, 0.21, 0.23))
	_tile_roof(o, 2, 30, 17, 7.5, Color(0.20, 0.20, 0.24), alpha)
	# Fragua abierta con resplandor pulsante y chispas.
	draw_rect(Rect2(o + Vector2(7, 19), Vector2(9, 10)),
			_alpha(Color(0.06, 0.05, 0.05), alpha))
	var glow: float = 0.85 + 0.15 * sin(anim_time * 9.0)
	draw_rect(Rect2(o + Vector2(8.5, 22), Vector2(6, 7)),
			_alpha(Color(0.92, 0.45, 0.11), alpha * glow))
	draw_rect(Rect2(o + Vector2(10, 24.5), Vector2(3, 4.5)),
			_alpha(Color(0.94, 0.74, 0.28), alpha * glow))
	if alpha >= 0.99:
		_visible_has_smoke = true
		draw_circle(o + Vector2(11.5, 24), 8.0,
				Color(0.94, 0.50, 0.17, 0.16 * glow))
		for i: int in range(3):
			var t: float = fmod(anim_time * 1.6 + float(i) / 3.0, 1.0)
			draw_circle(o + Vector2(9.5 + float(i * 2),
					22.0 - t * 6.0), 0.9,
					Color(0.94, 0.68, 0.32, (1.0 - t) * 0.9))
	# Yunque, barril de temple y pila de carbón.
	draw_rect(Rect2(o + Vector2(19, 24), Vector2(8, 2.6)),
			_alpha(Color(0.15, 0.16, 0.19), alpha))
	draw_rect(Rect2(o + Vector2(21.5, 26.6), Vector2(3, 2.4)),
			_alpha(Color(0.15, 0.16, 0.19), alpha))
	draw_line(o + Vector2(19, 24), o + Vector2(17.6, 25.4),
			_alpha(Color(0.28, 0.29, 0.34), alpha), 1.8)
	_draw_barrel(o + Vector2(26.5, 30), alpha)
	draw_circle(o + Vector2(6, 29), 2.8,
			_alpha(Color(0.08, 0.08, 0.09), alpha))
	draw_circle(o + Vector2(5, 28), 1.0,
			_alpha(Color(0.31, 0.33, 0.37), alpha))


func _draw_building_watchtower(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	# Patas con crucetas y escalera.
	draw_line(o + Vector2(8, 30), o + Vector2(12.5, 14),
			_alpha(COLOR_WOOD_DARK, alpha), 3.2)
	draw_line(o + Vector2(24, 30), o + Vector2(19.5, 14),
			_alpha(COLOR_WOOD_DARK, alpha), 3.2)
	draw_line(o + Vector2(9.5, 24), o + Vector2(22.5, 19),
			_alpha(COLOR_WOOD, alpha), 1.8)
	draw_line(o + Vector2(22.5, 24), o + Vector2(9.5, 19),
			_alpha(COLOR_WOOD, alpha), 1.8)
	for i: int in range(4):
		var rung_y: float = 27.0 - float(i * 3.6)
		draw_line(o + Vector2(14.6, rung_y), o + Vector2(17.4, rung_y),
				_alpha(COLOR_WOOD_LIGHT, alpha), 1.6)
	# Plataforma con baranda y farol.
	_wood_wall(Rect2(o + Vector2(7, 11), Vector2(18, 5)), alpha)
	for rail_x: float in [8.0, 13.0, 18.0, 23.0]:
		draw_line(o + Vector2(rail_x, 11), o + Vector2(rail_x, 8),
				_alpha(COLOR_WOOD_DARK, alpha), 1.6)
	draw_line(o + Vector2(7, 8.4), o + Vector2(25, 8.4),
			_alpha(COLOR_WOOD_DARK, alpha), 1.8)
	# Chapitel cónico verde con ojo de cristal.
	var cone: PackedVector2Array = PackedVector2Array([
		o + Vector2(5, 9), o + Vector2(16, -2), o + Vector2(27, 9)])
	draw_colored_polygon(cone, _alpha(Color(0.20, 0.31, 0.27), alpha))
	var cone_shade: PackedVector2Array = PackedVector2Array([
		o + Vector2(16, -2), o + Vector2(27, 9), o + Vector2(16, 9)])
	draw_colored_polygon(cone_shade,
			_alpha(Color(0.15, 0.23, 0.21), alpha))
	draw_line(o + Vector2(9.5, 5.5), o + Vector2(22.5, 5.5),
			_alpha(Color(0.14, 0.22, 0.19), alpha), 1.4)
	var eye_glow: float = 0.7 + 0.3 * sin(anim_time * 2.6)
	draw_circle(o + Vector2(16, 6.4), 2.5,
			_alpha(Color(0.40, 0.62, 0.69), alpha * eye_glow))
	draw_circle(o + Vector2(16, 6.4), 1.1,
			_alpha(Color(0.10, 0.20, 0.24), alpha))
	_torch(o, 24.5, 15, alpha)
	_draw_banner(o + Vector2(16, -2), Color(0.22, 0.36, 0.32), alpha)


func _draw_building_unknown(rect: Rect2, alpha: float) -> void:
	var o: Vector2 = rect.position
	_wood_wall(Rect2(o + Vector2(6, 14), Vector2(20, 15)), alpha)
	_tile_roof(o, 4, 28, 15, 7, COLOR_ROOF_ORANGE, alpha)
	draw_circle(o + Vector2(16, 22), 4.0, _alpha(Color.WHITE, alpha))
	draw_circle(o + Vector2(16, 22), 2.0,
			_alpha(Color(0.25, 0.22, 0.19), alpha))


# --- Fase 3: trabajadores ---
# Personitas de ~16×22 px: piernas y brazos con balanceo al caminar,
# herramienta según tarea al trabajar, carga visible según recurso,
# sombra elíptica suave. Sustituible por sprite animado con la misma
# ancla (pies en la posición, ver encabezado).

## Sprite de personaje según rol/tarea/carga. En reposo hay
## variedad de aldeanos (aldeana, anciano, mercader, niño) para
## que el asentamiento se vea vivo; cazar usa el cazador aldeano
## (personaje_cazador, no el explorador militar de Fase 4), el
## guardia queda como respaldo del guerrero y el leñador se usa
## al recolectar madera. Sin frames de animación en el set: el movimiento se
## lee con balanceo, volteo por dirección y la carga visible.
func _worker_sprite_key(entry: Dictionary) -> StringName:
	var state: String = String(entry.get("state", "IDLE"))
	var task_type: String = String(entry.get("task_type", ""))
	var carry: int = int(entry.get("carry", 0))
	var carry_resource: int = int(entry.get("carry_resource", 0))
	if task_type == "hunt":
		return &"unit_hunter"
	if task_type == "build" or task_type == "repair":
		return &"unit_builder"
	if carry > 0:
		match carry_resource:
			WorldData.ResourceType.WOOD:
				return &"unit_worker_logs"
			WorldData.ResourceType.FOOD:
				return &"unit_farmer"
			WorldData.ResourceType.STONE, WorldData.ResourceType.IRON, WorldData.ResourceType.GOLD, WorldData.ResourceType.CRYSTAL:
				return &"unit_miner"
	if state == "WORKING":
		if task_type == "work_at":
			return &"unit_smith"
		if carry_resource == WorldData.ResourceType.WOOD:
			return &"unit_lumberjack"
		return &"unit_worker_pick"
	if state == "WAITING":
		return &"unit_foreman"
	var worker_id: int = int(entry.get("id", 0))
	var idle_keys: Array[StringName] = [
		&"unit_worker", &"unit_villager", &"unit_worker",
		&"unit_elder", &"unit_worker", &"unit_merchant",
		&"unit_villager", &"unit_worker", &"unit_worker",
		&"unit_villager", &"unit_child",
	]
	return idle_keys[worker_id % idle_keys.size()]


## Trabajador con sprite de personaje (Y-sort en
## _draw_entities); sin sprite, respaldo por código.
func _draw_worker(entry: Dictionary, center: Vector2) -> void:
	_observe_hp("worker:%d" % int(entry.get("id", 0)), entry, center)
	var key: StringName = _worker_sprite_key(entry)
	if _sprite(key) == null:
		_draw_worker_code(entry, center)
		return
	var worker_id: int = int(entry.get("id", 0))
	var state: String = String(entry.get("state", "IDLE"))
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var moving: bool = state == "MOVING" or state == "RETURNING"
	var working: bool = state == "WORKING"
	var phase: float = anim_time * (9.0 if moving else 7.0) \
			+ float(worker_id) * 1.7
	var bob: float = absf(sin(phase)) * 1.8 if moving \
			else sin(anim_time * 2.0 + float(worker_id)) * 0.4
	if working:
		bob = maxf(0.0, sin(phase)) * 1.6
	var feet: Vector2 = center + Vector2(0, 11 - bob)
	_ellipse(center + Vector2(2.5, 12.5), 7.0, 2.8, COLOR_SHADOW)
	var size: float = 27.0 if key == &"unit_child" else 34.0
	_draw_sprite(key, feet, size, Color.WHITE, dir.x < -0.1)
	# Carga visible si el sprite no ya la trae (troncos).
	var carry: int = int(entry.get("carry", 0))
	var carry_resource: int = int(entry.get("carry_resource", 0))
	if carry > 0 and key != &"unit_worker_logs" \
			and carry_resource >= 1 and carry_resource <= 6:
		_draw_carry(center + Vector2(9, -2 - bob), carry_resource,
				carry, int(entry.get("carry_capacity", 10)))
	if state == "WAITING":
		draw_line(center + Vector2(9, -20), center + Vector2(9, -15),
				Color(0.85, 0.66, 0.25), 2.6)
		draw_circle(center + Vector2(9, -12.5), 1.4,
				Color(0.85, 0.66, 0.25))
	var hp: int = int(entry.get("hp", 0))
	var hp_max: int = int(entry.get("hp_max", 0))
	if hp_max > 0 and hp < hp_max:
		_draw_bar(Rect2(center + Vector2(-8, -22), Vector2(16, 3)),
				clampf(float(hp) / float(hp_max), 0.0, 1.0),
				Color(0.35, 0.56, 0.39))


## Respaldo por código del trabajador (personita animada).
func _draw_worker_code(entry: Dictionary, center: Vector2) -> void:
	var worker_id: int = int(entry.get("id", 0))
	var state: String = String(entry.get("state", "IDLE"))
	var task_type: String = String(entry.get("task_type", ""))
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var facing: float = 1.0
	if dir.x < -0.1:
		facing = -1.0
	var moving: bool = state == "MOVING" or state == "RETURNING"
	var working: bool = state == "WORKING"
	# Fase de animación desfasada por trabajador para que no
	# caminen/golpeen todos a la vez.
	var phase: float = anim_time * (9.0 if moving else 7.0) \
			+ float(worker_id) * 1.7
	var swing: float = sin(phase) if moving else 0.0
	var bob: float = absf(sin(phase)) * 1.6 if moving \
			else sin(anim_time * 2.0 + float(worker_id)) * 0.4
	var feet: Vector2 = center + Vector2(0, 9)
	var hip: Vector2 = center + Vector2(0, 2 - bob)
	var shoulder: Vector2 = center + Vector2(0, -5 - bob)
	var head: Vector2 = center + Vector2(0, -10 - bob)

	# Sombra elíptica suave al sureste.
	_ellipse(feet + Vector2(2.5, 1.5), 7.0, 2.8, COLOR_SHADOW)

	# Ropa por estado/rol; piel y pelo varían por id.
	var tunic: Color = Color(0.28, 0.34, 0.46)  # IDLE azul acero
	match state:
		"MOVING":
			tunic = Color(0.12, 0.38, 0.40)
		"WORKING":
			tunic = Color(0.62, 0.36, 0.16)
		"RETURNING":
			tunic = Color(0.24, 0.44, 0.26)
		"WAITING":
			tunic = Color(0.66, 0.52, 0.18)
	var skin_tones: Array[Color] = [
		Color(0.62, 0.58, 0.54), Color(0.55, 0.49, 0.44),
		Color(0.45, 0.37, 0.34), Color(0.35, 0.29, 0.25)]
	var hair_colors: Array[Color] = [
		Color(0.14, 0.11, 0.10), Color(0.26, 0.21, 0.16),
		Color(0.40, 0.35, 0.27), Color(0.24, 0.25, 0.28)]
	var skin: Color = skin_tones[worker_id % skin_tones.size()]
	var hair: Color = hair_colors[(worker_id / 2) % hair_colors.size()]

	var carry: int = int(entry.get("carry", 0))
	var carry_resource: int = int(entry.get("carry_resource", 0))

	# Carga a la espalda (detrás del cuerpo) según recurso.
	if carry > 0 and carry_resource >= 1 and carry_resource <= 6:
		_draw_carry(shoulder + Vector2(-facing * 5.5, 1.0),
				carry_resource, carry,
				int(entry.get("carry_capacity", 10)))

	# Piernas con balanceo y botas.
	var leg_color: Color = Color(0.23, 0.22, 0.22)
	var step_a: float = swing * 4.2
	var step_b: float = -swing * 4.2
	if working:
		step_a = 2.6
		step_b = -2.6
	draw_line(hip, feet + Vector2(step_a, -2.6), leg_color, 3.0)
	draw_line(hip, feet + Vector2(step_b, -2.6),
			leg_color.darkened(0.18), 3.0)
	draw_line(feet + Vector2(step_a, -2.6),
			feet + Vector2(step_a + facing * 2.6, -0.6),
			Color(0.16, 0.13, 0.12), 2.8)
	draw_line(feet + Vector2(step_b, -2.6),
			feet + Vector2(step_b + facing * 2.6, -0.6),
			Color(0.14, 0.11, 0.10), 2.8)

	# Torso: túnica trapezoidal con cinturón y sombra al este.
	var torso: PackedVector2Array = PackedVector2Array([
		shoulder + Vector2(-4.6, 0), shoulder + Vector2(4.6, 0),
		hip + Vector2(5.2, 1.5), hip + Vector2(-5.2, 1.5)])
	draw_colored_polygon(torso, tunic)
	var torso_shade: PackedVector2Array = PackedVector2Array([
		shoulder + Vector2(1.5, 0), shoulder + Vector2(4.6, 0),
		hip + Vector2(5.2, 1.5), hip + Vector2(2.0, 1.5)])
	draw_colored_polygon(torso_shade, tunic.darkened(0.22))
	draw_line(hip + Vector2(-5.0, -0.6), hip + Vector2(5.0, -0.6),
			Color(0.21, 0.17, 0.14), 2.2)
	draw_rect(Rect2(hip + Vector2(-1.2, -1.8), Vector2(2.4, 2.4)),
			Color(0.68, 0.54, 0.24))

	# Brazos: balanceo contrario a las piernas; al trabajar, el
	# brazo de la herramienta golpea; con carga, sostiene el bulto.
	var arm_swing: float = -swing * 3.6
	var hand_back: Vector2 = shoulder + Vector2(
			-facing * 5.4, 6.5 + arm_swing * 0.4)
	draw_line(shoulder + Vector2(-facing * 4.2, 0.6), hand_back,
			tunic.darkened(0.15), 2.8)
	draw_circle(hand_back, 1.7, skin)
	var hand_front: Vector2
	if working:
		var strike: float = sin(phase)
		hand_front = shoulder + Vector2(facing * (6.0 + strike * 2.4),
				2.5 - maxf(0.0, strike) * 4.5)
	elif carry > 0:
		hand_front = shoulder + Vector2(facing * 5.6, 5.0)
	else:
		hand_front = shoulder + Vector2(facing * 5.4,
				6.5 - arm_swing * 0.4)
	draw_line(shoulder + Vector2(facing * 4.2, 0.6), hand_front,
			tunic, 2.8)
	draw_circle(hand_front, 1.7, skin)
	if working:
		_draw_tool(hand_front, facing, task_type, phase)
	elif state == "WAITING":
		draw_line(center + Vector2(8, -17), center + Vector2(8, -12),
				Color(0.85, 0.66, 0.25), 2.6)
		draw_circle(center + Vector2(8, -9.5), 1.4,
				Color(0.85, 0.66, 0.25))

	# Cabeza con pelo/gorra y contorno suave.
	draw_circle(head, 4.7, COLOR_OUTLINE)
	draw_circle(head, 4.0, skin)
	draw_arc(head + Vector2(0, -0.6), 3.9, PI * 1.02, PI * 1.98, 12,
			hair, 3.2)
	if state == "WORKING" or task_type == "build":
		# Casco de obra amarillo al construir/trabajar.
		draw_arc(head + Vector2(0, -0.8), 4.3, PI, TAU, 12,
				Color(0.89, 0.70, 0.17), 3.4)
		draw_line(head + Vector2(-4.8, -0.8), head + Vector2(4.8, -0.8),
				Color(0.53, 0.47, 0.26), 1.8)
	# Ojo hacia donde mira.
	draw_circle(head + Vector2(facing * 2.2, 0.6), 0.8,
			Color(0.06, 0.06, 0.06))

	# Vida si está herido (Fase 4 traerá daño; la barra ya existe).
	var hp: int = int(entry.get("hp", 0))
	var hp_max: int = int(entry.get("hp_max", 0))
	if hp_max > 0 and hp < hp_max:
		_draw_bar(Rect2(center + Vector2(-8, -19), Vector2(16, 3)),
				clampf(float(hp) / float(hp_max), 0.0, 1.0),
				Color(0.35, 0.56, 0.39))


## Herramienta según tarea: pico al recolectar, martillo al
## construir/reparar, manos/hacha en producción.
func _draw_tool(hand: Vector2, facing: float, task_type: String,
		phase: float) -> void:
	var angle: float = -0.9 + sin(phase) * 0.55
	var grip_dir: Vector2 = Vector2(cos(angle) * facing, sin(angle))
	var tip: Vector2 = hand + grip_dir * 8.0
	draw_line(hand, tip, COLOR_WOOD_DARK, 2.2)
	match task_type:
		"gather":
			# Pico: arco de acero en la punta.
			draw_arc(tip, 4.2, PI * 0.9, PI * 1.9, 10,
					Color(0.50, 0.53, 0.59), 2.4)
		"hunt":
			# Lanza larga con punta de acero.
			draw_line(hand, hand + grip_dir * 13.0, COLOR_WOOD_DARK, 2.2)
			var spear_tip: Vector2 = hand + grip_dir * 16.0
			var spear: PackedVector2Array = PackedVector2Array([
				spear_tip,
				hand + grip_dir * 12.0 + Vector2(-grip_dir.y, grip_dir.x) * 2.2,
				hand + grip_dir * 12.0 - Vector2(-grip_dir.y, grip_dir.x) * 2.2])
			draw_colored_polygon(spear, Color(0.72, 0.74, 0.78))
		"build", "repair":
			# Martillo: cabeza rectangular.
			var head_rect: Rect2 = Rect2(tip + Vector2(-3.4, -2.2),
					Vector2(6.8, 4.4))
			draw_rect(head_rect, Color(0.29, 0.30, 0.35))
			draw_rect(head_rect, COLOR_OUTLINE, false, 1.1)
		_:
			draw_circle(tip, 2.2, Color(0.41, 0.43, 0.48))


## Bulto transportado con la forma del recurso.
func _draw_carry(pos: Vector2, resource: int, amount: int,
		capacity: int) -> void:
	var full: bool = amount >= capacity
	var scale_factor: float = 1.25 if full else 1.0
	match resource:
		WorldData.ResourceType.WOOD:
			for offset: Vector2 in [Vector2(0, -2), Vector2(0, 2.4)]:
				draw_circle(pos + offset * scale_factor,
						3.4 * scale_factor, Color(0.29, 0.24, 0.19))
				draw_circle(pos + offset * scale_factor,
						2.4 * scale_factor, Color(0.50, 0.45, 0.38))
		WorldData.ResourceType.STONE:
			_draw_rock(pos, 0.8 * scale_factor)
		WorldData.ResourceType.IRON:
			_draw_rock(pos, 0.8 * scale_factor)
			draw_circle(pos + Vector2(-1, -1), 1.8,
					Color(0.51, 0.36, 0.25))
			draw_circle(pos + Vector2(2, 1.6), 1.5,
					Color(0.51, 0.36, 0.25))
		WorldData.ResourceType.GOLD:
			# Saco de oro atado.
			draw_circle(pos + Vector2(0, 1.6), 4.2 * scale_factor,
					Color(0.45, 0.41, 0.34))
			var knot: PackedVector2Array = PackedVector2Array([
				pos + Vector2(-2, -2), pos + Vector2(2, -2),
				pos + Vector2(0, -5.4)])
			draw_colored_polygon(knot, Color(0.39, 0.35, 0.28))
			draw_circle(pos + Vector2(-1.4, 0.6), 1.3,
					Color(0.94, 0.76, 0.26))
		WorldData.ResourceType.FOOD:
			for i: int in range(3):
				var stalk: Vector2 = pos + Vector2(
						(float(i) - 1.0) * 2.6, 3)
				draw_line(stalk, stalk + Vector2(0, -7),
						Color(0.50, 0.45, 0.29), 1.7)
				draw_circle(stalk + Vector2(0, -8), 2.0,
						Color(0.88, 0.69, 0.29))
		WorldData.ResourceType.CRYSTAL:
			var gem: PackedVector2Array = PackedVector2Array([
				pos + Vector2(0, -7), pos + Vector2(3.6, 2),
				pos + Vector2(0, 5), pos + Vector2(-3.6, 2)])
			draw_colored_polygon(gem, Color(0.20, 0.62, 0.68))
			draw_line(pos + Vector2(0, -7), pos + Vector2(0, 5),
					Color(0.58, 0.69, 0.75), 1.3)


## Anillo de selección elíptico sobre el suelo en la base del
## sprite (radio acorde a su tamaño de dibujo): marca sin tapar
## el cuerpo, también en caballería, troll/bestia y Vorath.
func _draw_selection_ring(base_center: Vector2, radius_x: float,
		color: Color, width: float) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in range(33):
		var angle: float = TAU * float(i) / 32.0
		points.append(base_center + Vector2(
				cos(angle) * radius_x,
				sin(angle) * radius_x * 0.36))
	draw_polyline(points, color, width)


func _draw_selection() -> void:
	if selected_building_id >= 0:
		for entry: Dictionary in buildings:
			if int(entry.get("instance_id", -1)) != selected_building_id:
				continue
			var cell: Vector2i = game.grid.coords(
					int(entry.get("cell", -1)))
			var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
					Vector2(CELL_SIZE, CELL_SIZE))
			# Marco sobre el sprite (más grande que la casilla),
			# recortado a la zona útil para no tapar el mapa.
			var size: float = float(BUILDING_SPRITE_SIZE.get(
					entry.get("building_id", &""), 62.0))
			var frame: Rect2 = _sprite_rect(
					rect.position + Vector2(16, 32), size)
			frame = Rect2(frame.position + Vector2(6, 4),
					frame.size - Vector2(12, 6))
			var pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
			draw_rect(frame.grow(1.5), _alpha(COLOR_SELECT, pulse),
					false, 2.6)
			var corners: Array[Vector2] = [
				frame.position,
				frame.position + Vector2(frame.size.x, 0),
				frame.position + Vector2(0, frame.size.y),
				frame.position + frame.size,
			]
			for corner: Vector2 in corners:
				draw_circle(corner, 2.6, COLOR_SELECT)
			break
	if selected_creature_id >= 0:
		for entry: Dictionary in creatures:
			if int(entry.get("id", -1)) != selected_creature_id:
				continue
			var creature_pos: Vector2 = entry.get("pos", Vector2.ZERO)
			var creature_pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
			draw_arc(creature_pos * CELL_SIZE + Vector2(0, 4), 15.0,
					0.0, TAU, 32, _alpha(COLOR_SELECT, creature_pulse),
					2.6)
			break
	if selected_worker_id >= 0:
		for entry: Dictionary in workers:
			if int(entry.get("id", -1)) != selected_worker_id:
				continue
			var pos_cells: Vector2 = entry.get("pos", Vector2.ZERO)
			var pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
			draw_arc(pos_cells * CELL_SIZE + Vector2(0, 1), 12.0,
					0.0, TAU, 28, _alpha(COLOR_SELECT, pulse), 2.4)
			break
	var unit_pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
	for entry: Dictionary in units:
		if not selected_unit_ids.has(int(entry.get("id", -1))):
			continue
		var pos_cells: Vector2 = entry.get("pos", Vector2.ZERO)
		var unit_size: float = float(UNIT_SPRITE_SIZE.get(
				entry.get("type_id", &""), 36.0))
		_draw_selection_ring(pos_cells * CELL_SIZE + Vector2(0, 11),
				clampf(unit_size * 0.46, 14.0, 30.0),
				_alpha(COLOR_SELECT, unit_pulse), 2.4)
	if selected_enemy_id >= 0:
		for entry: Dictionary in enemies:
			if int(entry.get("id", -1)) != selected_enemy_id:
				continue
			var enemy_pos: Vector2 = entry.get("pos", Vector2.ZERO)
			var enemy_size: float = float(ENEMY_SPRITE_SIZE.get(
					entry.get("type_id", &""), 38.0))
			_draw_selection_ring(
					enemy_pos * CELL_SIZE + Vector2(0, 11),
					clampf(enemy_size * 0.46, 13.0, 44.0),
					_alpha(Color(0.85, 0.22, 0.16), unit_pulse), 2.6)
			break
	if drag_select_active:
		draw_rect(drag_select_rect,
				Color(0.85, 0.66, 0.25, 0.16))
		draw_rect(drag_select_rect, COLOR_SELECT, false, 1.8)


# --- Fauna cazable: criaturas extrañas en clave dark ---
# Sprite del set por tipo (ver SPRITE_PATHS: creature_<type_id>);
# sin sprite, respaldo por código con un dibujante por tipo.


func _draw_creature(entry: Dictionary, center: Vector2) -> void:
	_observe_hp("creature:%d" % int(entry.get("id", 0)), entry, center)
	var type_id: StringName = entry.get("type_id", &"")
	var creature_id: int = int(entry.get("id", 0))
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var facing: float = -1.0 if dir.x < -0.1 else 1.0
	var moving: bool = bool(entry.get("moving", false))
	var phase: float = anim_time * 10.0 + float(creature_id) * 2.3
	# Sombra suave al sureste, como el resto de entidades.
	_ellipse(center + Vector2(3, 11), 12.0, 4.0, COLOR_SHADOW)
	if type_id == &"cristaluna" or type_id == &"sombraulla":
		_visible_has_smoke = true  # brillo/pulso a ~8 fps
		if type_id == &"cristaluna":
			var glow: float = 0.14 + 0.07 * sin(anim_time * 2.6)
			draw_circle(center + Vector2(0, -6), 17.0,
					Color(0.55, 0.30, 0.85, glow))
	var size: float = float(CREATURE_SPRITE_SIZE.get(type_id, 44.0))
	var bob: float = absf(sin(phase)) * 1.6 if moving else 0.0
	if _draw_sprite(StringName("creature_" + String(type_id)),
			center + Vector2(0, 12 - bob), size, Color.WHITE,
			facing < 0.0):
		pass
	else:
		match type_id:
			&"brumol":
				_draw_creature_brumol(center, facing, moving, phase)
			&"barrocolmillos":
				_draw_creature_barrocolmillos(
						center, facing, moving, phase)
			&"sombraulla":
				_draw_creature_sombraulla(center, facing, moving, phase)
			&"cristaluna":
				_draw_creature_cristaluna(center, facing, moving, phase)
			_:
				_draw_creature_unknown(center, facing, moving, phase)
	if type_id == &"sombraulla":
		_draw_danger_indicator(center)
	var hp: int = int(entry.get("hp", 0))
	var hp_max: int = int(entry.get("hp_max", 0))
	if hp_max > 0 and hp < hp_max:
		_draw_bar(Rect2(center + Vector2(-11, -size * 0.72),
				Vector2(22, 3.6)),
				clampf(float(hp) / float(hp_max), 0.0, 1.0),
				Color(0.62, 0.16, 0.12))


## Indicador de peligro del depredador: triángulo rojo sangre
## pulsante, legible también en gris por la forma.
func _draw_danger_indicator(center: Vector2) -> void:
	var pulse: float = 0.7 + 0.3 * sin(anim_time * 5.0)
	var top: Vector2 = center + Vector2(0, -44)
	var tri: PackedVector2Array = PackedVector2Array([
		top, top + Vector2(-6, 10), top + Vector2(6, 10)])
	draw_colored_polygon(tri, Color(0.10, 0.05, 0.05, 0.85))
	draw_polyline(PackedVector2Array([
			top, top + Vector2(-6, 10), top + Vector2(6, 10), top]),
			Color(0.85, 0.22, 0.16, pulse), 2.0)
	draw_line(top + Vector2(0, 3.4), top + Vector2(0, 7.2),
			Color(0.92, 0.30, 0.22, pulse), 2.2)
	draw_circle(top + Vector2(0, 8.8), 1.1,
			Color(0.92, 0.30, 0.22, pulse))
	_visible_has_smoke = true  # pulso: redibujo de animación


## Patas con balanceo al moverse (dos pares en contrafase).
func _creature_legs(center: Vector2, hip_y: float, spread: float,
		length: float, color: Color, moving: bool, phase: float,
		thickness: float = 3.0) -> void:
	for i: int in range(4):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var front: float = 1.0 if i < 2 else -1.0
		var hip: Vector2 = center + Vector2(front * spread, hip_y)
		var swing: float = sin(phase + float(i) * PI) * 3.4 \
				if moving else side * 1.2
		var foot: Vector2 = hip + Vector2(swing, length)
		draw_line(hip, foot, color.darkened(0.12 * float(i % 2)),
				thickness)
		draw_line(foot, foot + Vector2(2.4, 0.6),
				color.darkened(0.35), thickness * 0.85)


func _glowing_eye(pos: Vector2, color: Color, radius: float = 1.7) -> void:
	draw_circle(pos, radius + 2.2, _alpha(color, 0.22))
	draw_circle(pos, radius, color)
	draw_circle(pos + Vector2(-0.5, -0.5), radius * 0.4,
			Color(0.96, 0.94, 0.88))


## Brumol: presa pacífica, cuadrúpedo redondo cubierto de musgo,
## orejas largas caídas y cuernos cortos curvados.
func _draw_creature_brumol(center: Vector2, facing: float,
		moving: bool, phase: float) -> void:
	var bob: float = absf(sin(phase)) * 1.4 if moving else 0.0
	var body: Vector2 = center + Vector2(0, -2 - bob)
	_creature_legs(center, 4.0 - bob, 7.0, 8.0,
			Color(0.30, 0.26, 0.20), moving, phase)
	# Cola corta con mechón.
	draw_line(body + Vector2(-facing * 11, -2),
			body + Vector2(-facing * 15, 2 + sin(phase * 0.7) * 1.6),
			Color(0.34, 0.38, 0.24), 3.0)
	# Cuerpo mullido musgoso con sombra al este.
	_ellipse(body, 12.5, 8.5, Color(0.30, 0.38, 0.22))
	_ellipse(body + Vector2(4, 1), 8.0, 7.0, Color(0.24, 0.31, 0.18))
	_ellipse(body + Vector2(-3, -4), 7.5, 4.5, Color(0.40, 0.50, 0.27))
	for offset: Vector2 in [Vector2(-6, -6), Vector2(1, -8),
			Vector2(6, -5)]:
		draw_circle(body + offset, 2.6, Color(0.46, 0.58, 0.30))
	# Cabeza con hocico, orejas largas y cuernos curvos.
	var head: Vector2 = body + Vector2(facing * 11, -4)
	draw_line(head + Vector2(-facing * 2, -4),
			head + Vector2(-facing * 6, 3), Color(0.36, 0.42, 0.26), 4.4)
	draw_circle(head, 6.0, Color(0.38, 0.44, 0.28))
	_ellipse(head + Vector2(facing * 5, 1.6), 4.0, 3.0,
			Color(0.48, 0.44, 0.34))
	draw_circle(head + Vector2(facing * 8, 1.2), 1.3,
			Color(0.16, 0.12, 0.10))
	draw_arc(head + Vector2(-facing * 1, -6), 4.4,
			PI * 0.9, PI * 1.9, 10, Color(0.72, 0.66, 0.52), 2.4)
	_glowing_eye(head + Vector2(facing * 2.6, -1.6),
			Color(0.95, 0.72, 0.28))


## Barrocolmillos: presa dura, mole de barro con placas, cerdas y
## colmillos enormes curvados hacia arriba.
func _draw_creature_barrocolmillos(center: Vector2, facing: float,
		moving: bool, phase: float) -> void:
	var bob: float = absf(sin(phase)) * 1.0 if moving else 0.0
	var body: Vector2 = center + Vector2(0, -3 - bob)
	_creature_legs(center, 4.0 - bob, 8.0, 8.0,
			Color(0.26, 0.20, 0.15), moving, phase, 3.8)
	# Cuerpo macizo de barro con placas agrietadas.
	_ellipse(body, 14.0, 9.5, Color(0.36, 0.28, 0.20))
	_ellipse(body + Vector2(5, 2), 9.0, 8.0, Color(0.29, 0.22, 0.16))
	for offset: Vector2 in [Vector2(-7, -5), Vector2(0, -8),
			Vector2(6, -6)]:
		var plate: PackedVector2Array = PackedVector2Array([
			body + offset + Vector2(-4, 2), body + offset + Vector2(-1, -3),
			body + offset + Vector2(4, -2), body + offset + Vector2(3, 3)])
		draw_colored_polygon(plate, Color(0.44, 0.35, 0.25))
		draw_line(body + offset + Vector2(-2, 0),
				body + offset + Vector2(2, 1),
				Color(0.20, 0.15, 0.11), 1.2)
	# Cerdas del lomo.
	for i: int in range(6):
		var bx: float = -10.0 + float(i * 4)
		draw_line(body + Vector2(bx, -8),
				body + Vector2(bx - facing * 1.6, -13),
				Color(0.18, 0.14, 0.10), 2.0)
	# Cabeza baja con morro y colmillos.
	var head: Vector2 = body + Vector2(facing * 12, 0)
	draw_circle(head, 6.6, Color(0.40, 0.31, 0.22))
	_ellipse(head + Vector2(facing * 5.4, 2), 4.4, 3.4,
			Color(0.50, 0.40, 0.30))
	draw_circle(head + Vector2(facing * 8, 1.4), 1.2,
			Color(0.14, 0.10, 0.08))
	draw_circle(head + Vector2(facing * 6.4, 3.2), 1.0,
			Color(0.14, 0.10, 0.08))
	for tusk_side: float in [0.0, 1.0]:
		var base: Vector2 = head + Vector2(
				facing * (3.0 + tusk_side * 2.4), 4.6)
		draw_arc(base + Vector2(facing * 2.0, -3.4), 4.6,
				PI * 0.15 if facing > 0.0 else PI * 0.45,
				PI * 0.85 if facing > 0.0 else PI * 1.15,
				10, Color(0.82, 0.78, 0.66), 2.8)
	_glowing_eye(head + Vector2(facing * 2.4, -2.4),
			Color(0.92, 0.55, 0.20), 1.5)


## Sombraúlla: depredador alto y oscuro, patas largas, cornamenta
## retorcida y ojos rojo sangre. No huye: impone.
func _draw_creature_sombraulla(center: Vector2, facing: float,
		moving: bool, phase: float) -> void:
	var bob: float = absf(sin(phase)) * 1.8 if moving else \
			sin(anim_time * 1.8) * 0.7
	var body: Vector2 = center + Vector2(0, -8 - bob)
	_creature_legs(center, -4.0 - bob, 7.0, 15.0,
			Color(0.10, 0.10, 0.14), moving, phase, 2.8)
	# Cola larga que se arrastra con mechón.
	var tail_wave: float = sin(anim_time * 2.6) * 2.4
	draw_line(body + Vector2(-facing * 10, -2),
			body + Vector2(-facing * 17, 5 + tail_wave),
			Color(0.12, 0.12, 0.17), 3.2)
	draw_circle(body + Vector2(-facing * 17, 5 + tail_wave), 3.0,
			Color(0.16, 0.14, 0.20))
	# Cuerpo alargado casi negro azulado con lomo erizado.
	_ellipse(body, 12.5, 7.0, Color(0.13, 0.13, 0.19))
	_ellipse(body + Vector2(-2, -3.4), 9.0, 4.2,
			Color(0.19, 0.19, 0.27))
	for i: int in range(5):
		var sx: float = -8.0 + float(i * 4)
		var spike: PackedVector2Array = PackedVector2Array([
			body + Vector2(sx, -6), body + Vector2(sx + 2, -11),
			body + Vector2(sx + 4, -6)])
		draw_colored_polygon(spike, Color(0.09, 0.09, 0.13))
	# Cabeza estrecha con mandíbula y cornamenta retorcida.
	var head: Vector2 = body + Vector2(facing * 12, -3)
	draw_circle(head, 5.4, Color(0.15, 0.15, 0.21))
	var snout: PackedVector2Array = PackedVector2Array([
		head + Vector2(facing * 2, -2), head + Vector2(facing * 9, 0.6),
		head + Vector2(facing * 2, 3.4)])
	draw_colored_polygon(snout, Color(0.12, 0.12, 0.17))
	for fang_x: float in [5.4, 7.4]:
		var fang: PackedVector2Array = PackedVector2Array([
			head + Vector2(facing * fang_x, 2.2),
			head + Vector2(facing * (fang_x + 1.0), 2.2),
			head + Vector2(facing * (fang_x + 0.4), 5.0)])
		draw_colored_polygon(fang, Color(0.84, 0.82, 0.74))
	for antler_side: float in [0.0, 1.0]:
		var base: Vector2 = head + Vector2(
				-facing * (1.0 + antler_side * 2.6), -4.6)
		draw_line(base, base + Vector2(-facing * 3.4, -8),
				Color(0.55, 0.50, 0.42), 2.2)
		draw_line(base + Vector2(-facing * 2.0, -5),
				base + Vector2(facing * 1.4, -9.4),
				Color(0.55, 0.50, 0.42), 1.8)
		draw_line(base + Vector2(-facing * 3.4, -8),
				base + Vector2(-facing * 6.4, -10.4),
				Color(0.48, 0.44, 0.37), 1.8)
	_glowing_eye(head + Vector2(facing * 3.0, -1.6),
			Color(0.95, 0.20, 0.14), 1.9)


## Cristaluna: rara y escurridiza, cérvida pálida con astas y
## cresta de cristal cian que brilla en la penumbra.
func _draw_creature_cristaluna(center: Vector2, facing: float,
		moving: bool, phase: float) -> void:
	var bob: float = absf(sin(phase)) * 2.0 if moving else 0.0
	var body: Vector2 = center + Vector2(0, -6 - bob)
	_creature_legs(center, -2.0 - bob, 7.0, 13.0,
			Color(0.42, 0.44, 0.48), moving, phase, 2.6)
	# Cola con punta de cristal.
	draw_line(body + Vector2(-facing * 10, -2),
			body + Vector2(-facing * 14, -6),
			Color(0.52, 0.54, 0.58), 2.8)
	var tail_gem: PackedVector2Array = PackedVector2Array([
		body + Vector2(-facing * 14, -11),
		body + Vector2(-facing * 11.6, -5),
		body + Vector2(-facing * 16.4, -5)])
	draw_colored_polygon(tail_gem, Color(0.25, 0.68, 0.74))
	# Cuerpo esbelto gris pálido con cresta de cristales.
	_ellipse(body, 11.5, 6.6, Color(0.55, 0.57, 0.61))
	_ellipse(body + Vector2(4, 1.4), 7.5, 5.6,
			Color(0.44, 0.46, 0.51))
	_ellipse(body + Vector2(-3, -3.4), 7.0, 3.6,
			Color(0.66, 0.68, 0.71))
	var glow: float = 0.75 + 0.25 * sin(anim_time * 3.0)
	for i: int in range(4):
		var sx: float = -7.0 + float(i * 4.4)
		var shard_h: float = 6.0 + float(i % 2) * 3.0
		var shard: PackedVector2Array = PackedVector2Array([
			body + Vector2(sx, -5),
			body + Vector2(sx + 2.2, -5 - shard_h),
			body + Vector2(sx + 4.4, -5)])
		draw_colored_polygon(shard,
				_alpha(Color(0.28, 0.72, 0.78), glow))
		draw_line(body + Vector2(sx + 2.2, -5 - shard_h),
				body + Vector2(sx + 2.2, -5),
				Color(0.78, 0.96, 0.98, 0.8), 1.2)
	# Cuello largo, cabeza fina y astas de cristal ramificadas.
	var head: Vector2 = body + Vector2(facing * 12, -7)
	draw_line(body + Vector2(facing * 8, -2), head,
			Color(0.58, 0.60, 0.64), 5.0)
	draw_circle(head, 4.8, Color(0.62, 0.64, 0.68))
	_ellipse(head + Vector2(facing * 4.4, 1.2), 3.4, 2.4,
			Color(0.52, 0.50, 0.52))
	draw_circle(head + Vector2(facing * 7.2, 0.8), 1.0,
			Color(0.14, 0.12, 0.13))
	for antler_side: float in [0.0, 1.0]:
		var base: Vector2 = head + Vector2(
				-facing * (0.6 + antler_side * 2.2), -4.2)
		var crystal: Color = _alpha(Color(0.30, 0.76, 0.82), glow)
		draw_line(base, base + Vector2(-facing * 2.6, -9), crystal, 2.4)
		draw_line(base + Vector2(-facing * 1.6, -5.4),
				base + Vector2(facing * 1.8, -10), crystal, 1.9)
		draw_line(base + Vector2(-facing * 2.6, -9),
				base + Vector2(-facing * 5.4, -12), crystal, 1.9)
	_glowing_eye(head + Vector2(facing * 2.4, -1.4),
			Color(0.40, 0.90, 0.95), 1.7)


func _draw_creature_unknown(center: Vector2, facing: float,
		moving: bool, phase: float) -> void:
	var bob: float = absf(sin(phase)) * 1.4 if moving else 0.0
	var body: Vector2 = center + Vector2(0, -3 - bob)
	_creature_legs(center, 3.0 - bob, 7.0, 8.0,
			Color(0.24, 0.22, 0.26), moving, phase)
	_ellipse(body, 12.0, 8.0, Color(0.30, 0.28, 0.34))
	var head: Vector2 = body + Vector2(facing * 11, -3)
	draw_circle(head, 5.6, Color(0.34, 0.32, 0.38))
	draw_arc(head + Vector2(0, -5), 4.6, PI, TAU, 10,
			Color(0.62, 0.58, 0.48), 2.4)
	_glowing_eye(head + Vector2(facing * 2.6, -1.2),
			Color(0.90, 0.80, 0.40))


# --- Fase 4: ejército, enemigos, jefe, proyectiles --------------------------
# Sprite contratado si existe (SPRITE_PATHS: military_*/enemy_*/
# boss_vorath); si falta, respaldo por código dark con silueta y
# equipo propios por tipo. Barras de vida al estar dañado (jefe:
# siempre, más ancha; la grande va en el HUD).

func _combatant_hp_bar(entry: Dictionary, center: Vector2,
		size: float, fill: Color, always: bool = false) -> void:
	var hp: int = int(entry.get("hp", 0))
	var hp_max: int = int(entry.get("hp_max", 0))
	if hp_max <= 0 or (hp >= hp_max and not always):
		return
	# Ancho acorde al sprite (Vorath 108 px no lleva barra de
	# humano) y justo sobre el contenido: la base se dibuja en
	# centro+13 y el contenido llega a ~0.91*size sobre ella.
	var width: float = clampf(size * 0.62, 22.0, 64.0)
	var height: float = 5.0 if always else 3.4
	var top: float = 13.0 - size * 0.94 - height - 2.0
	_draw_bar(Rect2(center + Vector2(-width * 0.5, top),
			Vector2(width, height)),
			clampf(float(hp) / float(hp_max), 0.0, 1.0), fill)


func _draw_unit(entry: Dictionary, center: Vector2) -> void:
	_observe_hp("unit:%d" % int(entry.get("id", 0)), entry, center)
	var type_id: StringName = entry.get("type_id", &"")
	var unit_id: int = int(entry.get("id", 0))
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var moving: bool = bool(entry.get("moving", false))
	var size: float = float(UNIT_SPRITE_SIZE.get(type_id, 36.0))
	var phase: float = anim_time * 10.0 + float(unit_id) * 1.9
	var bob: float = absf(sin(phase)) * 1.7 if moving else 0.0
	_ellipse(center + Vector2(3, 12), size * 0.34, 4.2, COLOR_SHADOW)
	var lunge: Vector2 = Vector2.ZERO
	if String(entry.get("state", "")) == "attacking":
		var facing: float = -1.0 if dir.x < -0.1 else 1.0
		lunge = Vector2(facing * maxf(0.0,
				sin(anim_time * 16.0 + float(unit_id))) * 4.0,
				-maxf(0.0, sin(anim_time * 16.0
				+ float(unit_id))) * 1.5)
	var key: StringName = StringName("military_" + String(type_id))
	var drawn: bool = _draw_sprite(key,
			center + lunge + Vector2(0, 13 - bob),
			size, Color.WHITE, dir.x < -0.1)
	if not drawn and type_id == &"guerrero":
		# Reutilización documentada: guardia del set de Fase 3.
		drawn = _draw_sprite(&"unit_guard",
				center + lunge + Vector2(0, 13 - bob), size, Color.WHITE,
				dir.x < -0.1)
	if not drawn:
		_draw_unit_code(entry, center, bob)
	if String(entry.get("state", "")) == "attacking":
		_visible_has_smoke = true
	_combatant_hp_bar(entry, center, size, Color(0.35, 0.62, 0.38))
	_draw_level_badge(entry, center, size)


## Insignia breve de nivel/XP junto a la unidad (Nv2..Nv5), sin
## taparla: placa pequeña a la derecha de la base.
func _draw_level_badge(entry: Dictionary, center: Vector2,
		size: float) -> void:
	var level: int = int(entry.get("level", 1))
	if level <= 1:
		return
	var text: String = "Nv%d" % level
	var font_size: int = 11
	var text_size: Vector2 = _font.get_string_size(text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var plate: Rect2 = Rect2(center + Vector2(size * 0.30, 2.0),
			Vector2(text_size.x + 6.0, 14.0))
	draw_rect(plate, Color(0.05, 0.04, 0.03, 0.88))
	draw_rect(plate, Color(0.85, 0.66, 0.25, 0.9), false, 1.2)
	draw_string(_font, plate.position + Vector2(3.0, 11.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(0.96, 0.84, 0.45))


func _draw_enemy(entry: Dictionary, center: Vector2) -> void:
	_observe_hp("enemy:%d" % int(entry.get("id", 0)), entry, center)
	var type_id: StringName = entry.get("type_id", &"")
	var enemy_id: int = int(entry.get("id", 0))
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var moving: bool = bool(entry.get("moving", false))
	var is_boss: bool = type_id in [&"vorath", &"dragon_ceniza"]
	var flying: bool = bool(entry.get("flying", false))
	var size: float = float(ENEMY_SPRITE_SIZE.get(type_id, 38.0))
	var phase: float = anim_time * 9.0 + float(enemy_id) * 2.1
	var bob: float = absf(sin(phase)) * 1.6 if moving else 0.0
	_ellipse(center + Vector2(3, 12), size * 0.36, 4.6, COLOR_SHADOW)
	if is_boss:
		_visible_has_smoke = true
		var glow: float = 0.13 + 0.06 * sin(anim_time * 3.0)
		draw_circle(center + Vector2(0, -size * 0.34),
				size * 0.42, Color(0.62, 0.14, 0.10, glow))
	var key: StringName = StringName("boss_" + String(type_id)) \
			if is_boss else StringName("enemy_" + String(type_id))
	var lunge: Vector2 = Vector2.ZERO
	if String(entry.get("ai_state", "")) == "attack":
		var facing: float = -1.0 if dir.x < -0.1 else 1.0
		lunge = Vector2(facing * maxf(0.0,
				sin(anim_time * 14.0 + float(enemy_id))) * 4.5, 0)
	var lift: float = -30.0 - absf(sin(anim_time * 5.0)) * 8.0 \
			if flying else 0.0
	if not _draw_sprite(key,
			center + lunge + Vector2(0, 13 - bob + lift), size,
			Color.WHITE, dir.x < -0.1):
		_draw_enemy_code(entry, center, bob)
	if String(entry.get("ai_state", "")) == "flee":
		var mark_x: float = size * 0.36
		draw_line(center + Vector2(mark_x, -size * 0.78),
				center + Vector2(mark_x, -size * 0.78 + 6.0),
				Color(0.92, 0.78, 0.30), 2.6)
		draw_circle(center + Vector2(mark_x, -size * 0.78 + 8.5),
				1.4, Color(0.92, 0.78, 0.30))
	_combatant_hp_bar(entry, center, size,
			Color(0.72, 0.18, 0.13), is_boss)


## Campamento enemigo: tiendas oscuras, estandarte rojo y hoguera;
## solo se dibuja si la casilla está descubierta (snapshot filtrado
## por game.gd, Y-sort en _draw_entities).
func _draw_enemy_camp(entry: Dictionary) -> void:
	var cell: Vector2i = game.grid.coords(int(entry.get("cell", -1)))
	var rect: Rect2 = Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))
	var base: Vector2 = rect.position + Vector2(16, 30)
	_ellipse(base + Vector2(2, 0), 17.0, 5.0, COLOR_SHADOW)
	for offset: Vector2 in [Vector2(-11, 0), Vector2(9, 2)]:
		var tent: PackedVector2Array = PackedVector2Array([
			base + offset + Vector2(-9, 0),
			base + offset + Vector2(0, -13),
			base + offset + Vector2(9, 0)])
		draw_colored_polygon(tent, Color(0.20, 0.16, 0.14))
		draw_polyline(PackedVector2Array([tent[0], tent[1], tent[2]]),
				Color(0.08, 0.06, 0.06), 1.6)
	draw_line(base + Vector2(0, 0), base + Vector2(0, -26),
			COLOR_POLE, 2.4)
	_draw_banner(base + Vector2(0, -26), Color(0.62, 0.14, 0.11), 1.0)
	var flame: float = 0.75 + 0.25 * sin(anim_time * 7.0)
	draw_circle(base + Vector2(1, -3), 3.4 * flame,
			Color(0.95, 0.48, 0.16, 0.85))
	draw_circle(base + Vector2(1, -4), 1.8 * flame,
			Color(0.99, 0.80, 0.35, 0.9))
	_visible_has_smoke = true


# Respaldo por código: humanoides con equipo por tipo.
func _humanoid(center: Vector2, bob: float, facing: float,
		cloth: Color, skin: Color, scale_factor: float = 1.0) -> Vector2:
	var s: float = scale_factor
	var hip: Vector2 = center + Vector2(0, 2 - bob)
	draw_line(hip + Vector2(-2.4 * s, 0),
			center + Vector2(-3.4 * s, 12), cloth.darkened(0.35),
			3.4 * s)
	draw_line(hip + Vector2(2.4 * s, 0),
			center + Vector2(3.4 * s, 12), cloth.darkened(0.45),
			3.4 * s)
	var torso: PackedVector2Array = PackedVector2Array([
		hip + Vector2(-5 * s, 1), hip + Vector2(-4 * s, -11 * s),
		hip + Vector2(4 * s, -11 * s), hip + Vector2(5 * s, 1)])
	draw_colored_polygon(torso, cloth)
	draw_polyline(PackedVector2Array([torso[0], torso[1], torso[2],
			torso[3]]), COLOR_OUTLINE, 1.4)
	var head: Vector2 = hip + Vector2(0, -15.5 * s)
	draw_circle(head, 4.6 * s, skin)
	draw_arc(head, 4.6 * s, PI * 0.95, PI * 2.05, 14,
			cloth.darkened(0.25), 2.6 * s)
	_glowing_eye(head + Vector2(facing * 1.8 * s, -0.4),
			Color(0.95, 0.85, 0.55), 1.0)
	return hip + Vector2(facing * 5.5 * s, -7 * s)


func _draw_unit_code(entry: Dictionary, center: Vector2,
		bob: float) -> void:
	var type_id: StringName = entry.get("type_id", &"")
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var facing: float = -1.0 if dir.x < -0.1 else 1.0
	var moving: bool = bool(entry.get("moving", false))
	match type_id:
		&"caballeria":
			_draw_horse_rider(center, facing, moving, bob)
			return
		&"mago":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.24, 0.16, 0.38), Color(0.72, 0.60, 0.48))
			draw_line(hand, hand + Vector2(facing * 3, -15),
					COLOR_WOOD_DARK, 2.4)
			var glow: float = 0.7 + 0.3 * sin(anim_time * 4.0)
			draw_circle(hand + Vector2(facing * 3, -17), 5.5,
					Color(0.60, 0.34, 0.95, 0.30 * glow))
			draw_circle(hand + Vector2(facing * 3, -17), 2.8,
					Color(0.78, 0.55, 1.0))
			_visible_has_smoke = true
		&"arquero":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.20, 0.30, 0.20), Color(0.74, 0.62, 0.50))
			var bow_top: Vector2 = hand + Vector2(facing * 5, -9)
			var bow_bottom: Vector2 = hand + Vector2(facing * 5, 7)
			draw_arc(hand + Vector2(facing * 1, -1), 8.4,
					-PI * 0.45 if facing > 0 else PI * 0.55,
					PI * 0.45 if facing > 0 else PI * 1.45, 14,
					COLOR_WOOD, 2.2)
			draw_line(bow_top, bow_bottom,
					Color(0.85, 0.82, 0.72), 1.0)
			draw_line(hand + Vector2(-facing * 3, -1),
					hand + Vector2(facing * 7, -1),
					Color(0.80, 0.76, 0.66), 1.4)
		&"lancero":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.30, 0.28, 0.34), Color(0.74, 0.62, 0.50))
			draw_line(hand + Vector2(-facing * 6, 5),
					hand + Vector2(facing * 13, -12),
					COLOR_WOOD, 2.2)
			var tip: Vector2 = hand + Vector2(facing * 13, -12)
			draw_colored_polygon(PackedVector2Array([tip,
					tip + Vector2(-facing * 5, 1),
					tip + Vector2(-facing * 1, 4)]),
					Color(0.78, 0.80, 0.84))
		&"explorador":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.34, 0.30, 0.20), Color(0.74, 0.62, 0.50))
			draw_line(hand, hand + Vector2(facing * 6, 3),
					Color(0.78, 0.80, 0.84), 2.0)
			draw_circle(center + Vector2(-facing * 6, -8 - bob), 3.2,
					Color(0.95, 0.70, 0.30, 0.85))
		_:
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.32, 0.34, 0.42), Color(0.74, 0.62, 0.50))
			var shield: Rect2 = Rect2(
					center + Vector2(facing * 4 - 4, -12 - bob),
					Vector2(8, 13))
			draw_rect(shield, Color(0.42, 0.20, 0.16))
			draw_rect(shield, COLOR_OUTLINE, false, 1.6)
			draw_line(shield.position + Vector2(4, 1),
					shield.position + Vector2(4, 12),
					Color(0.85, 0.66, 0.25), 1.8)
			draw_line(hand, hand + Vector2(facing * 8, -6),
					Color(0.82, 0.84, 0.88), 2.4)


func _draw_horse_rider(center: Vector2, facing: float, moving: bool,
		bob: float) -> void:
	var body: Color = Color(0.23, 0.20, 0.22)
	var phase: float = anim_time * 11.0
	_creature_legs(center + Vector2(0, -2), 2.0, 9.0, 11.0,
			body, moving, phase, 3.2)
	_ellipse(center + Vector2(0, -6 - bob * 0.5), 14.0, 6.5, body)
	var head: Vector2 = center + Vector2(facing * 15, -13 - bob * 0.5)
	draw_line(center + Vector2(facing * 9, -9), head, body, 5.0)
	_ellipse(head, 5.5, 3.6, body.lightened(0.08))
	_glowing_eye(head + Vector2(facing * 2.5, -1),
			Color(0.90, 0.30, 0.20), 1.1)
	draw_line(center + Vector2(-facing * 13, -8),
			center + Vector2(-facing * 17, 2), body.darkened(0.3), 2.6)
	var rider: Vector2 = center + Vector2(-1, -12 - bob * 0.5)
	draw_line(rider, rider + Vector2(0, -9),
			Color(0.36, 0.20, 0.18), 5.0)
	draw_circle(rider + Vector2(0, -13), 4.0,
			Color(0.74, 0.62, 0.50))
	draw_arc(rider + Vector2(0, -13), 4.0, PI, TAU, 12,
			Color(0.55, 0.57, 0.62), 2.4)
	draw_line(rider + Vector2(facing * 3, -7),
			rider + Vector2(facing * 15, -13),
			Color(0.82, 0.84, 0.88), 2.2)


func _draw_enemy_code(entry: Dictionary, center: Vector2,
		bob: float) -> void:
	var type_id: StringName = entry.get("type_id", &"")
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var facing: float = -1.0 if dir.x < -0.1 else 1.0
	var moving: bool = bool(entry.get("moving", false))
	match type_id:
		&"trasgo":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.36, 0.30, 0.16), Color(0.45, 0.55, 0.30),
					0.78)
			for side: float in [-1.0, 1.0]:
				var ear: Vector2 = center + Vector2(side * 3.6,
						-13 - bob)
				draw_line(ear, ear + Vector2(side * 6, -3),
						Color(0.45, 0.55, 0.30), 2.2)
			draw_line(hand, hand + Vector2(facing * 6, 2),
					Color(0.70, 0.68, 0.60), 2.0)
		&"orco":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.28, 0.24, 0.20), Color(0.36, 0.48, 0.28),
					1.12)
			draw_line(hand, hand + Vector2(facing * 8, -8),
					COLOR_WOOD_DARK, 2.6)
			var axe: Vector2 = hand + Vector2(facing * 8, -8)
			draw_colored_polygon(PackedVector2Array([axe,
					axe + Vector2(facing * 6, -3),
					axe + Vector2(facing * 6, 4)]),
					Color(0.62, 0.64, 0.68))
		&"esqueleto":
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.30, 0.30, 0.34), Color(0.84, 0.82, 0.74))
			for i: int in range(3):
				var rib_y: float = -10.0 + float(i) * 3.4 - bob
				draw_line(center + Vector2(-4, rib_y),
						center + Vector2(4, rib_y),
						Color(0.84, 0.82, 0.74), 1.4)
			draw_arc(hand + Vector2(facing * 1, -1), 8.4,
					-PI * 0.45 if facing > 0 else PI * 0.55,
					PI * 0.45 if facing > 0 else PI * 1.45, 14,
					Color(0.55, 0.52, 0.46), 2.0)
			_glowing_eye(center + Vector2(facing * 1.8, -14 - bob),
					Color(0.55, 0.85, 0.95), 1.1)
		&"troll", &"vorath":
			var big: float = 1.65 if type_id == &"vorath" else 1.38
			var hand: Vector2 = _humanoid(center, bob, facing,
					Color(0.30, 0.26, 0.22), Color(0.42, 0.50, 0.42),
					big)
			draw_line(hand, hand + Vector2(facing * 10, 6),
					COLOR_WOOD_DARK, 4.2)
			draw_circle(hand + Vector2(facing * 11, 7), 4.6,
					Color(0.38, 0.36, 0.34))
			for side: float in [-1.0, 1.0]:
				var horn: Vector2 = center + Vector2(side * 5,
						-15.5 * big - bob)
				draw_line(horn, horn + Vector2(side * 5, -6),
						Color(0.82, 0.78, 0.66), 2.6)
			if type_id == &"vorath":
				draw_arc(center + Vector2(0, -15.5 * big - bob),
						7.6, PI * 1.05, PI * 1.95, 16,
						Color(0.62, 0.16, 0.12), 3.2)
		&"arana":
			var body: Color = Color(0.18, 0.14, 0.24)
			for i: int in range(4):
				for side: float in [-1.0, 1.0]:
					var hip: Vector2 = center + Vector2(
							(float(i) - 1.5) * 4.5, -2)
					var knee: Vector2 = hip + Vector2(side * 9,
							-7 + float(i) * 1.5)
					var foot: Vector2 = knee + Vector2(side * 4,
							11 - float(i))
					draw_line(hip, knee, body, 2.4)
					draw_line(knee, foot, body.darkened(0.2), 2.0)
			_ellipse(center + Vector2(-facing * 4, -5), 9.0, 6.0,
					body)
			draw_circle(center + Vector2(facing * 6, -6), 5.0,
					body.lightened(0.12))
			for i: int in range(3):
				_glowing_eye(center + Vector2(facing * (7.5
						+ float(i)), -8 + float(i) * 2.2),
						Color(0.80, 0.25, 0.20), 1.0)
		&"bestia":
			var body: Color = Color(0.30, 0.22, 0.18)
			var phase: float = anim_time * 11.0
			_creature_legs(center + Vector2(0, -1), 2.0, 10.0, 11.0,
					body, moving, phase, 3.6)
			_ellipse(center + Vector2(0, -6), 15.0, 7.5, body)
			var head: Vector2 = center + Vector2(facing * 15, -8)
			_ellipse(head, 6.5, 5.0, body.lightened(0.06))
			for side: float in [-1.0, 1.0]:
				draw_line(head + Vector2(0, -4),
						head + Vector2(facing * 7, -9 + side * 2),
						Color(0.84, 0.80, 0.68), 2.4)
			_glowing_eye(head + Vector2(facing * 3, -2),
					Color(0.92, 0.32, 0.18), 1.2)
			draw_line(center + Vector2(-facing * 6, -12),
					center + Vector2(facing * 6, -13),
					body.darkened(0.3), 3.0)
		_:
			_humanoid(center, bob, facing, Color(0.30, 0.24, 0.24),
					Color(0.60, 0.55, 0.45))


func _draw_projectiles() -> void:
	for entry: Dictionary in projectiles:
		if quality_level == 2:
			var glow_pos: Vector2 = entry.get("pos", Vector2.ZERO) * CELL_SIZE
			var glow_dir: Vector2 = entry.get("dir", Vector2.RIGHT)
			for trail_i: int in range(1, 4):
				draw_circle(glow_pos - glow_dir * float(trail_i) * 6.0,
						4.5 - float(trail_i), Color(0.98, 0.72, 0.32,
						0.16 - float(trail_i) * 0.035))
		var pos: Vector2 = entry.get("pos", Vector2.ZERO) * CELL_SIZE
		var dir: Vector2 = entry.get("dir", Vector2.RIGHT)
		var source: StringName = entry.get("source_type", &"")
		if source == &"mago":
			draw_circle(pos, 6.5, Color(0.62, 0.36, 0.98, 0.35))
			draw_circle(pos, 3.2, Color(0.82, 0.60, 1.0))
			draw_line(pos - dir * 12.0, pos,
					Color(0.62, 0.36, 0.98, 0.55), 2.6)
		elif source == &"defensive_tower":
			draw_circle(pos, 3.4, Color(0.98, 0.72, 0.32))
			draw_line(pos - dir * 10.0, pos,
					Color(0.98, 0.72, 0.32, 0.6), 2.2)
		else:
			draw_line(pos - dir * 9.0, pos + dir * 3.0,
					Color(0.86, 0.82, 0.70), 1.8)
			draw_circle(pos + dir * 3.0, 1.5,
					Color(0.78, 0.80, 0.84))


func _draw_impacts() -> void:
	for entry: Dictionary in impacts:
		var pos: Vector2 = entry.get("pos", Vector2.ZERO) * CELL_SIZE
		var age: float = clampf(float(entry.get("age", 0.0)), 0.0, 1.0)
		var kind: StringName = entry.get("kind", &"")
		var color: Color = Color(0.98, 0.80, 0.40)
		if kind == &"mago":
			color = Color(0.72, 0.45, 1.0)
		elif kind in [&"boss_slam", &"dragon_breath", &"dragon_land"]:
			color = Color(0.92, 0.40, 0.24)
		var radius: float = (44.0 if kind == &"dragon_breath"
				else 26.0 if kind in [&"boss_slam", &"dragon_land"]
				else 12.0) \
				* (0.4 + age)
		draw_arc(pos, radius, 0.0, TAU, 28,
				_alpha(color, 0.85 * (1.0 - age)), 2.6)
		for i: int in range(6):
			var angle: float = TAU * float(i) / 6.0 + age * 1.5
			var spark: Vector2 = pos + Vector2(cos(angle),
					sin(angle)) * radius * 0.8
			draw_circle(spark, 1.7 * (1.0 - age),
					_alpha(color, 1.0 - age))


func _draw_slam_telegraph() -> void:
	if boss_slam_cell < 0 or game == null:
		return
	var cell: Vector2i = game.grid.coords(boss_slam_cell)
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
			* CELL_SIZE
	var pulse: float = 0.55 + 0.45 * sin(anim_time * 10.0)
	draw_circle(center, 64.0, Color(0.85, 0.20, 0.14, 0.14 * pulse))
	draw_arc(center, 64.0, 0.0, TAU, 48,
			Color(0.92, 0.28, 0.18, pulse), 3.0)
	draw_arc(center, 64.0 * clampf(
			float(boss_slam_ticks) / 20.0, 0.0, 1.0),
			0.0, TAU, 48, Color(0.99, 0.75, 0.35, pulse), 2.2)
	_visible_has_smoke = true


func _draw_dragon_breath_telegraph() -> void:
	if dragon_breath_cell < 0 or game == null:
		return
	var cell: Vector2i = game.grid.coords(dragon_breath_cell)
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
			* CELL_SIZE
	var pulse: float = 0.55 + 0.45 * sin(anim_time * 12.0)
	# Radio real del aliento: 2,6 casillas.
	var radius: float = 2.6 * CELL_SIZE
	draw_circle(center, radius, Color(0.85, 0.20, 0.14, 0.16 * pulse))
	draw_arc(center, radius, 0.0, TAU, 56,
			Color(0.95, 0.30, 0.18, pulse), 3.4)
	draw_arc(center, radius * clampf(
			float(dragon_breath_ticks) / 25.0, 0.0, 1.0),
			0.0, TAU, 56, Color(0.99, 0.75, 0.35, pulse), 2.4)
	_visible_has_smoke = true


## Anillo dorado pulsante sobre el objetivo del paso de tutorial.
func _draw_tutorial_marker() -> void:
	if tutorial_cell < 0 or game == null:
		return
	var cell: Vector2i = game.grid.coords(tutorial_cell)
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
			* CELL_SIZE
	var pulse: float = 0.65 + 0.35 * sin(anim_time * 6.0)
	draw_arc(center, CELL_SIZE * 0.62, 0.0, TAU, 36,
			Color(0.95, 0.78, 0.30, pulse), 3.0)
	var bob: float = sin(anim_time * 6.0) * 3.0
	var tip: Vector2 = center + Vector2(0, -CELL_SIZE * 0.72 + bob)
	draw_colored_polygon(PackedVector2Array([
			tip, tip + Vector2(-7, -11), tip + Vector2(7, -11)]),
			Color(0.95, 0.78, 0.30, pulse))
	_visible_has_smoke = true


func _draw_order_markers() -> void:
	for marker: Dictionary in order_markers:
		var cell: Vector2i = game.grid.coords(
				int(marker.get("cell", -1)))
		var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
				* CELL_SIZE
		var kind: StringName = marker.get("kind", &"move")
		var color: Color = Color(0.45, 0.85, 0.45)
		if kind == &"attack":
			color = Color(0.92, 0.30, 0.22)
		elif kind == &"patrol":
			color = Color(0.45, 0.65, 0.95)
		elif kind == &"hold":
			color = Color(0.92, 0.78, 0.35)
		var pulse: float = 0.7 + 0.3 * sin(anim_time * 6.0)
		draw_arc(center, 11.0, 0.0, TAU, 28,
				_alpha(color, pulse), 2.4)
		draw_line(center + Vector2(0, -8), center + Vector2(0, 8),
				_alpha(color, pulse), 2.0)
		draw_line(center + Vector2(-8, 0), center + Vector2(8, 0),
				_alpha(color, pulse), 2.0)
		_visible_has_smoke = true


# --- Fase 5: interior de mazmorra ---------------------------------------
# Snapshot de game.gd ya filtrado: floor/visible/explored como
# PackedByteArray, trap_numbers solo en suelo visible, cofres y
# enemigos solo visibles, trampas solo reveladas en zona explorada,
# guardián solo si su casilla es visible. Aquí no se decide nada.

func _dungeon_cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * CELL_SIZE,
			Vector2(CELL_SIZE, CELL_SIZE))


func _draw_dungeon() -> void:
	var snap: Dictionary = dungeon_snapshot
	var width: int = int(snap.get("width", 0))
	var height: int = int(snap.get("height", 0))
	if width <= 0 or height <= 0:
		return
	var floor_cells: PackedByteArray = snap.get("floor",
			PackedByteArray())
	var visible: PackedByteArray = snap.get("visible",
			PackedByteArray())
	var explored: PackedByteArray = snap.get("explored",
			PackedByteArray())
	var trap_numbers: Dictionary = snap.get("trap_numbers", {})
	# Fondo de roca viva fuera del interior.
	draw_rect(Rect2(Vector2(-96, -96),
			Vector2(width, height) * CELL_SIZE + Vector2(192, 192)),
			Color(0.03, 0.03, 0.045))
	var view: Rect2i = _visible_cell_range(width, height)
	for y: int in range(view.position.y,
			view.position.y + view.size.y):
		for x: int in range(view.position.x,
				view.position.x + view.size.x):
			var idx: int = y * width + x
			var rect: Rect2 = _dungeon_cell_rect(Vector2i(x, y))
			var is_explored: bool = idx < explored.size() \
					and explored[idx] == 1
			if not is_explored:
				# No visto: niebla de roca, sin filtrar suelo/muro.
				var fog: Color = COLOR_FOG_A \
						if (x + y) % 2 == 0 else COLOR_FOG_B
				draw_rect(rect, fog)
				continue
			var is_visible: bool = idx < visible.size() \
					and visible[idx] == 1
			var is_floor: bool = idx < floor_cells.size() \
					and floor_cells[idx] == 1
			if is_floor:
				_draw_dungeon_floor(rect, x, y)
			else:
				_draw_dungeon_wall(rect, x, y)
			if not is_visible:
				# Explorado pero no visible: atenuado, sin números
				# ni entidades (el snapshot ya las filtra).
				draw_rect(rect, Color(0.02, 0.02, 0.05, 0.58))
			elif is_floor and trap_numbers.has(idx):
				var number: int = int(trap_numbers[idx])
				if number > 0:
					_draw_trap_number(rect, number)
	draw_rect(Rect2(Vector2.ZERO,
			Vector2(width, height) * CELL_SIZE),
			Color(0.20, 0.16, 0.12), false, 3.0)
	_draw_dungeon_props(snap, width, view)
	_draw_dungeon_entities(snap, view)
	_draw_dungeon_projectiles(snap)
	_draw_effects()
	_draw_dungeon_slam(snap, width)
	_draw_dungeon_markers(snap, width)
	_draw_dungeon_selection(snap)
	if hover_cell.x >= 0 and hover_cell.y >= 0 \
			and hover_cell.x < width and hover_cell.y < height:
		draw_rect(_dungeon_cell_rect(hover_cell), COLOR_HOVER)


func _draw_dungeon_floor(rect: Rect2, x: int, y: int) -> void:
	var texture: Texture2D = _sprite(&"dungeon_floor")
	if texture != null:
		draw_texture_rect(texture, rect, false)
	else:
		# Respaldo por código: losas de pizarra agrietadas.
		var base: Color = Color(0.16, 0.15, 0.18) \
				if (x + y) % 2 == 0 else Color(0.19, 0.17, 0.20)
		draw_rect(rect, base)
		draw_rect(rect, Color(0.05, 0.05, 0.07), false, 1.4)
		var hash_value: int = _cell_hash(x, y, 31)
		if hash_value % 3 == 0:
			draw_line(rect.position + Vector2(6, 24),
					rect.position + Vector2(15, 14),
					Color(0.08, 0.08, 0.10), 1.4)
			draw_line(rect.position + Vector2(15, 14),
					rect.position + Vector2(24, 18),
					Color(0.08, 0.08, 0.10), 1.2)


func _draw_dungeon_wall(rect: Rect2, x: int, y: int) -> void:
	var texture: Texture2D = _sprite(&"dungeon_wall")
	if texture != null:
		draw_texture_rect(texture, rect, false)
	else:
		# Respaldo por código: sillería oscura con coronación.
		draw_rect(rect, Color(0.23, 0.21, 0.22))
		draw_rect(Rect2(rect.position, Vector2(CELL_SIZE, 7)),
				Color(0.34, 0.31, 0.30))
		for row: int in range(3):
			var row_y: float = rect.position.y + 11.0 + row * 7.0
			draw_line(Vector2(rect.position.x, row_y),
					Vector2(rect.position.x + CELL_SIZE, row_y),
					Color(0.10, 0.09, 0.10), 1.4)
			var offset: float = 8.0 if row % 2 == 0 else 20.0
			draw_line(Vector2(rect.position.x + offset, row_y),
					Vector2(rect.position.x + offset, row_y + 7.0),
					Color(0.10, 0.09, 0.10), 1.4)
		if _cell_hash(x, y, 47) % 4 == 0:
			draw_circle(rect.position + Vector2(24, 10), 2.2,
					Color(0.98, 0.62, 0.25, 0.8))


## Número exacto de trampas activas adyacentes, en placa pequeña
## en la esquina noroeste para no tapar entidades.
func _draw_trap_number(rect: Rect2, number: int) -> void:
	var center: Vector2 = rect.position + Vector2(9, 9)
	draw_circle(center + Vector2(1, 1.4), 8.0, COLOR_SHADOW)
	draw_circle(center, 8.0, Color(0.16, 0.10, 0.10, 0.94))
	draw_arc(center, 8.0, 0.0, TAU, 20,
			Color(0.85, 0.36, 0.24), 1.6)
	var text: String = str(number)
	var font_size: int = 14
	var text_size: Vector2 = _font.get_string_size(text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(_font, center + Vector2(-text_size.x * 0.5,
			text_size.y * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, Color(0.98, 0.72, 0.45))


func _draw_dungeon_props(snap: Dictionary, width: int,
		view: Rect2i) -> void:
	# Salida/entrada interior (conocida: por ahí se entró).
	var entrance: int = int(snap.get("entrance_cell", -1))
	var explored: PackedByteArray = snap.get("explored",
			PackedByteArray())
	if entrance >= 0 and entrance < explored.size() \
			and explored[entrance] == 1:
		var cell: Vector2i = Vector2i(entrance % width,
				entrance / width)
		if view.grow(2).has_point(cell):
			var rect: Rect2 = _dungeon_cell_rect(cell)
			var base: Vector2 = rect.position + Vector2(16, 32)
			var glow: float = 0.16 + 0.07 * sin(anim_time * 2.6)
			draw_circle(base + Vector2(0, -18), 24.0,
					Color(0.98, 0.72, 0.32, glow))
			if not _draw_sprite(&"dungeon_exit", base,
					DUNGEON_EXIT_SIZE):
				draw_arc(base + Vector2(0, -16), 13.0, PI, TAU,
						20, COLOR_STONE, 5.0)
				draw_line(base + Vector2(-13, 0),
						base + Vector2(-13, -16), COLOR_STONE, 5.0)
				draw_line(base + Vector2(13, 0),
						base + Vector2(13, -16), COLOR_STONE, 5.0)
				draw_circle(base + Vector2(0, -10), 5.0,
						Color(0.98, 0.72, 0.32, 0.9))
	# Trampas reveladas (snapshot filtrado a zona explorada).
	for entry: Dictionary in snap.get("traps", []):
		var trap_cell: int = int(entry.get("cell", -1))
		if trap_cell < 0:
			continue
		var cell: Vector2i = Vector2i(trap_cell % width,
				trap_cell / width)
		if not view.grow(1).has_point(cell):
			continue
		var rect: Rect2 = _dungeon_cell_rect(cell)
		var active: bool = bool(entry.get("active", false))
		var tint: Color = Color.WHITE if active \
				else Color(0.55, 0.55, 0.55, 0.75)
		if not _draw_sprite(&"dungeon_trap",
				rect.position + Vector2(16, 31), 30.0, tint):
			for i: int in range(4):
				var spike: Vector2 = rect.position \
						+ Vector2(7 + i * 6, 24)
				draw_colored_polygon(PackedVector2Array([
						spike + Vector2(-2.4, 0),
						spike + Vector2(0, -9),
						spike + Vector2(2.4, 0)]),
						_alpha(Color(0.62, 0.58, 0.52),
								1.0 if active else 0.5))
		if not active:
			draw_line(rect.position + Vector2(7, 7),
					rect.position + Vector2(25, 25),
					Color(0.55, 0.90, 0.50, 0.85), 2.2)
	# Cofres visibles.
	for entry: Dictionary in snap.get("chests", []):
		var chest_cell: int = int(entry.get("cell", -1))
		if chest_cell < 0:
			continue
		var cell: Vector2i = Vector2i(chest_cell % width,
				chest_cell / width)
		if not view.grow(1).has_point(cell):
			continue
		var rect: Rect2 = _dungeon_cell_rect(cell)
		var base: Vector2 = rect.position + Vector2(16, 31)
		var looted: bool = bool(entry.get("looted", false))
		if not looted:
			var glow: float = 0.14 + 0.06 * sin(anim_time * 3.0)
			draw_circle(base + Vector2(0, -12), 18.0,
					Color(0.98, 0.78, 0.32, glow))
		var tint: Color = Color(0.60, 0.60, 0.60, 0.8) if looted \
				else Color.WHITE
		if not _draw_sprite(&"dungeon_chest", base,
				DUNGEON_CHEST_SIZE, tint):
			draw_rect(Rect2(base + Vector2(-11, -13),
					Vector2(22, 13)),
					_alpha(COLOR_WOOD, 0.6 if looted else 1.0))
			draw_arc(base + Vector2(0, -13), 11.0, PI, TAU, 16,
					_alpha(COLOR_WOOD_DARK, 0.6 if looted else 1.0),
					5.0)
			draw_circle(base + Vector2(0, -8), 2.6,
					Color(0.88, 0.68, 0.26))


func _draw_dungeon_entities(snap: Dictionary, view: Rect2i) -> void:
	var grown: Rect2i = view.grow(3)
	var items: Array[Dictionary] = []
	for entry: Dictionary in snap.get("units", []):
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 13.0,
					"kind": "unit", "entry": entry})
	for entry: Dictionary in snap.get("enemies", []):
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		if grown.has_point(Vector2i(floori(pos.x), floori(pos.y))):
			items.append({"sort_y": pos.y * CELL_SIZE + 13.5,
					"kind": "enemy", "entry": entry})
	items.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["sort_y"]) < float(b["sort_y"]))
	for item: Dictionary in items:
		var entry: Dictionary = item["entry"]
		var center: Vector2 = entry.get("pos", Vector2.ZERO) \
				* CELL_SIZE
		if String(item["kind"]) == "unit":
			_draw_unit(entry, center)
		elif bool(entry.get("is_guardian", false)):
			_draw_guardian(entry, center,
					StringName(snap.get("dungeon_type", "")))
		else:
			_draw_enemy(entry, center)


## Guardián visible: sprite por tipo de mazmorra a 108 px, barra
## siempre, fase y resplandor; respaldo por código si falta el PNG.
func _draw_guardian(entry: Dictionary, center: Vector2,
		dungeon_type: StringName) -> void:
	var dir: Vector2 = entry.get("dir", Vector2.ZERO)
	var moving: bool = bool(entry.get("moving", false))
	var phase: float = anim_time * 8.0
	var bob: float = absf(sin(phase)) * 1.4 if moving else 0.0
	_ellipse(center + Vector2(3, 12), 38.0, 6.0, COLOR_SHADOW)
	var glow: float = 0.14 + 0.06 * sin(anim_time * 2.8)
	draw_circle(center + Vector2(0, -34), 46.0,
			Color(0.55, 0.30, 0.85, glow))
	_visible_has_smoke = true
	var key: StringName = GUARDIAN_SPRITE_KEYS.get(dungeon_type, &"")
	if not _draw_sprite(key, center + Vector2(0, 13 - bob),
			GUARDIAN_SPRITE_SIZE, Color.WHITE, dir.x < -0.1):
		var fallback: Dictionary = entry.duplicate()
		fallback["type_id"] = &"vorath"
		_draw_enemy_code(fallback, center, bob)
	_combatant_hp_bar(entry, center, GUARDIAN_SPRITE_SIZE,
			Color(0.72, 0.18, 0.13), true)
	var phase_text: String = "Fase %d" % int(entry.get("phase", 1))
	var font_size: int = 12
	var text_size: Vector2 = _font.get_string_size(phase_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var plate: Rect2 = Rect2(center + Vector2(
			-text_size.x * 0.5 - 4.0,
			13.0 - GUARDIAN_SPRITE_SIZE * 0.94 - 24.0),
			Vector2(text_size.x + 8.0, 15.0))
	draw_rect(plate, Color(0.05, 0.03, 0.05, 0.9))
	draw_rect(plate, Color(0.72, 0.30, 0.55, 0.9), false, 1.2)
	draw_string(_font, plate.position + Vector2(4.0, 12.0),
			phase_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(0.96, 0.80, 0.90))


func _draw_dungeon_projectiles(snap: Dictionary) -> void:
	var saved: Array[Dictionary] = projectiles
	var interior: Array[Dictionary] = []
	for entry: Dictionary in snap.get("projectiles", []):
		interior.append(entry)
	projectiles = interior
	_draw_projectiles()
	projectiles = saved


## Telegrafía del golpe del guardián (solo si la casilla marcada
## es visible; el filtrado lo hace game.gd).
func _draw_dungeon_slam(snap: Dictionary, width: int) -> void:
	var slam_cell: int = int(snap.get("slam_cell", -1))
	if slam_cell < 0 or width <= 0:
		return
	var cell: Vector2i = Vector2i(slam_cell % width,
			slam_cell / width)
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
			* CELL_SIZE
	var pulse: float = 0.55 + 0.45 * sin(anim_time * 10.0)
	draw_circle(center, 48.0, Color(0.85, 0.20, 0.14, 0.14 * pulse))
	draw_arc(center, 48.0, 0.0, TAU, 44,
			Color(0.92, 0.28, 0.18, pulse), 3.0)
	draw_arc(center, 48.0 * clampf(
			float(snap.get("slam_ticks", 0)) / 15.0, 0.0, 1.0),
			0.0, TAU, 44, Color(0.99, 0.75, 0.35, pulse), 2.2)


func _draw_dungeon_markers(snap: Dictionary, width: int) -> void:
	for marker: Dictionary in snap.get("order_markers", []):
		var cell_idx: int = int(marker.get("cell", -1))
		if cell_idx < 0 or width <= 0:
			continue
		var cell: Vector2i = Vector2i(cell_idx % width,
				cell_idx / width)
		var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) \
				* CELL_SIZE
		var kind: StringName = marker.get("kind", &"move")
		var color: Color = Color(0.45, 0.85, 0.45)
		if kind == &"attack":
			color = Color(0.92, 0.30, 0.22)
		elif kind == &"retreat":
			color = Color(0.95, 0.78, 0.35)
		var pulse: float = 0.7 + 0.3 * sin(anim_time * 6.0)
		draw_arc(center, 11.0, 0.0, TAU, 28,
				_alpha(color, pulse), 2.4)
		draw_line(center + Vector2(0, -8), center + Vector2(0, 8),
				_alpha(color, pulse), 2.0)
		draw_line(center + Vector2(-8, 0), center + Vector2(8, 0),
				_alpha(color, pulse), 2.0)


func _draw_dungeon_selection(snap: Dictionary) -> void:
	var pulse: float = 0.75 + 0.25 * sin(anim_time * 4.0)
	for entry: Dictionary in snap.get("units", []):
		if not selected_unit_ids.has(int(entry.get("id", -1))):
			continue
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		var size: float = float(UNIT_SPRITE_SIZE.get(
				entry.get("type_id", &""), 36.0))
		_draw_selection_ring(pos * CELL_SIZE + Vector2(0, 11),
				clampf(size * 0.46, 14.0, 30.0),
				_alpha(COLOR_SELECT, pulse), 2.4)
	for entry: Dictionary in snap.get("enemies", []):
		if int(entry.get("id", -1)) != selected_dungeon_enemy_id:
			continue
		var pos: Vector2 = entry.get("pos", Vector2.ZERO)
		var size: float = GUARDIAN_SPRITE_SIZE \
				if bool(entry.get("is_guardian", false)) \
				else float(ENEMY_SPRITE_SIZE.get(
						entry.get("type_id", &""), 38.0))
		_draw_selection_ring(pos * CELL_SIZE + Vector2(0, 11),
				clampf(size * 0.46, 13.0, 50.0),
				_alpha(Color(0.85, 0.22, 0.16), pulse), 2.6)
	if drag_select_active:
		draw_rect(drag_select_rect,
				Color(0.85, 0.66, 0.25, 0.16))
		draw_rect(drag_select_rect, COLOR_SELECT, false, 1.8)


# --- Caché del terreno ---
# Otro BoardView, dentro de un SubViewport, pinta casillas y bordes
# de niebla una sola vez; el tablero visible solo copia la textura.

var _is_baker: bool = false
var _baker: BoardView
var _terrain_viewport: SubViewport
var _terrain_signature: int = 0


func _update_terrain_cache() -> void:
	if _terrain_viewport == null:
		_terrain_viewport = SubViewport.new()
		_terrain_viewport.disable_3d = true
		_terrain_viewport.render_target_update_mode = \
				SubViewport.UPDATE_DISABLED
		add_child(_terrain_viewport)
		_baker = BoardView.new()
		_baker._is_baker = true
		_terrain_viewport.add_child(_baker)
		_baker.set_process(false)
	var signature: int = hash([game.get_instance_id(),
			world.get_instance_id(), game.grid.states,
			registry.discovered_count, game.exploded_cell,
			_building_cells.keys(), _wear.hash(), show_dangers,
			show_won_flags, high_contrast_numbers])
	if signature == _terrain_signature:
		return
	_terrain_signature = signature
	for property: Dictionary in get_property_list():
		if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var name_: String = property["name"]
		if name_ in ["_is_baker", "_baker", "_terrain_viewport",
				"_terrain_signature"]:
			continue
		_baker.set(name_, get(name_))
	_terrain_viewport.size = Vector2i(board_pixel_size())
	_baker.queue_redraw()
	_terrain_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _bake_terrain() -> void:
	# Sin grietas ni motas: repintar tras cada jugada sale barato.
	_detail = false
	for y: int in range(game.grid.height):
		for x: int in range(game.grid.width):
			_draw_cell(x, y)
	_draw_fog_edges(Rect2i(0, 0, game.grid.width, game.grid.height))
