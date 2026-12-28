class_name Minimap
extends Control
## Minimapa funcional de Fases 2-5 (módulo ui, presentación).
## Fase 5: entradas de mazmorra descubiertas (rombo morado,
## dorado si limpiada); las no descubiertas no se pintan jamás.
## Dibuja solo lo descubierto según DiscoveryRegistry: bioma por
## color, niebla donde no se ha descubierto, marcador del campamento,
## puntos de edificios propios (Fase 3) y rectángulo de la vista de
## cámara. No muta estado; la escena principal le pasa datos y llama
## a refresh() tras cambios reales.
##
## Sin filtraciones: un edificio solo se pinta si su casilla está
## descubierta (en la práctica siempre, porque solo se construye
## sobre reveladas; la comprobación es explícita igualmente).

var world: WorldData
var registry: DiscoveryRegistry
## Rectángulo visible de la cámara en coordenadas del mundo (px).
var viewport_world_rect: Rect2 = Rect2()
## Snapshots de edificios: {cell, state, building_id} (game.gd).
var buildings: Array[Dictionary] = []
## Snapshots de criaturas: {cell, type_id}. Solo nacen y se mueven
## en zona descubierta; aun así se comprueba al pintar.
var creatures: Array[Dictionary] = []
## Fase 4: unidades {cell}, enemigos {cell, type_id} y
## campamentos {cell}. Enemigos/campamentos solo se pintan si su
## casilla está descubierta: nada se filtra desde la niebla.
var units: Array[Dictionary] = []
var enemies: Array[Dictionary] = []
var enemy_camps: Array[Dictionary] = []
## Fase 5: entradas {cell, cleared}; solo se pintan descubiertas.
var dungeon_entrances: Array[Dictionary] = []


func _ready() -> void:
	# STOP: un clic sobre el minimapa no debe revelar la casilla
	# que el minimapa tapa.
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func setup(world_in: WorldData, registry_in: DiscoveryRegistry) -> void:
	world = world_in
	registry = registry_in
	buildings = []
	creatures = []
	units = []
	enemies = []
	enemy_camps = []
	dungeon_entrances = []
	refresh()


func set_buildings(list: Array[Dictionary]) -> void:
	buildings = list
	refresh()


func set_creatures(list: Array[Dictionary]) -> void:
	creatures = list
	refresh()


func set_units(list: Array[Dictionary]) -> void:
	units = list
	refresh()


func set_enemies(list: Array[Dictionary]) -> void:
	enemies = list
	refresh()


func set_enemy_camps(list: Array[Dictionary]) -> void:
	enemy_camps = list
	refresh()


func set_dungeon_entrances(list: Array[Dictionary]) -> void:
	dungeon_entrances = list
	refresh()


func set_viewport_world_rect(rect: Rect2) -> void:
	if rect != viewport_world_rect:
		viewport_world_rect = rect
		refresh()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.05, 0.94))
	draw_rect(Rect2(Vector2.ZERO, size), DarkTheme.GOLD, false, 2.0)
	draw_rect(Rect2(Vector2(4, 4), size - Vector2(8, 8)),
			DarkTheme.BORDER_DARK, false, 1.0)
	for corner: Vector2 in [Vector2(7, 7), Vector2(size.x - 7, 7),
			Vector2(7, size.y - 7), Vector2(size.x - 7, size.y - 7)]:
		draw_circle(corner, 2.2, DarkTheme.GOLD)
		draw_circle(corner, 0.9, Color(0.05, 0.04, 0.03))
	if world == null or registry == null:
		return
	var cell_w: float = size.x / float(world.width)
	var cell_h: float = size.y / float(world.height)
	for y: int in range(world.height):
		for x: int in range(world.width):
			var idx: int = world.index(x, y)
			var color: Color = BoardView.COLOR_FOG_B
			if registry.is_discovered(idx):
				color = BoardView.BIOME_COLORS[world.biomes[idx]]
			draw_rect(Rect2(Vector2(x * cell_w, y * cell_h),
					Vector2(cell_w + 0.6, cell_h + 0.6)), color)
	var start: Vector2i = world.coords(world.start_cell)
	draw_circle(Vector2((float(start.x) + 0.5) * cell_w,
			(float(start.y) + 0.5) * cell_h), 3.2, Color(0.88, 0.84, 0.74))
	# Edificios propios: dorado en pie, amarillo pálido en obra,
	# centro de mando blanco y mayor. Solo sobre lo descubierto.
	for entry: Dictionary in buildings:
		var cell_idx: int = int(entry.get("cell", -1))
		if cell_idx < 0 or cell_idx >= world.cell_count():
			continue
		if not registry.is_discovered(cell_idx):
			continue
		var cell: Vector2i = world.coords(cell_idx)
		var center: Vector2 = Vector2((float(cell.x) + 0.5) * cell_w,
				(float(cell.y) + 0.5) * cell_h)
		var is_command: bool = entry.get("building_id", &"") \
				== &"command_center"
		var is_site: bool = String(entry.get("state", "built")) == "site"
		var dot_color: Color = Color(0.85, 0.66, 0.25)
		if is_site:
			dot_color = Color(0.82, 0.72, 0.45, 0.90)
		if is_command:
			dot_color = Color(0.88, 0.84, 0.74)
		var radius: float = 3.4 if is_command \
				else maxf(2.2, minf(cell_w, cell_h) * 0.42)
		draw_circle(center, radius + 0.9, Color(0.05, 0.04, 0.03, 0.85))
		draw_circle(center, radius, dot_color)
	# Criaturas: punto por tipo; la sombraúlla en rojo sangre y
	# mayor (peligro), la cristaluna en cian apagado.
	for entry: Dictionary in creatures:
		var creature_cell: int = int(entry.get("cell", -1))
		if creature_cell < 0 or creature_cell >= world.cell_count():
			continue
		if not registry.is_discovered(creature_cell):
			continue
		var coords: Vector2i = world.coords(creature_cell)
		var center: Vector2 = Vector2(
				(float(coords.x) + 0.5) * cell_w,
				(float(coords.y) + 0.5) * cell_h)
		var dot_color: Color = Color(0.55, 0.66, 0.34)
		var radius: float = maxf(2.0, minf(cell_w, cell_h) * 0.36)
		match entry.get("type_id", &""):
			&"barrocolmillos":
				dot_color = Color(0.66, 0.50, 0.32)
			&"sombraulla":
				dot_color = Color(0.85, 0.22, 0.16)
				radius = maxf(2.8, minf(cell_w, cell_h) * 0.48)
			&"cristaluna":
				dot_color = Color(0.36, 0.76, 0.80)
		draw_circle(center, radius + 0.9, Color(0.03, 0.03, 0.04, 0.9))
		draw_circle(center, radius, dot_color)
	# Campamentos enemigos: rombo rojo (solo descubiertos).
	for entry: Dictionary in enemy_camps:
		var camp_idx: int = int(entry.get("cell", -1))
		if camp_idx < 0 or camp_idx >= world.cell_count():
			continue
		if not registry.is_discovered(camp_idx):
			continue
		var camp_coords: Vector2i = world.coords(camp_idx)
		var camp_center: Vector2 = Vector2(
				(float(camp_coords.x) + 0.5) * cell_w,
				(float(camp_coords.y) + 0.5) * cell_h)
		var r: float = maxf(3.4, minf(cell_w, cell_h) * 0.55)
		draw_colored_polygon(PackedVector2Array([
				camp_center + Vector2(0, -r),
				camp_center + Vector2(r, 0),
				camp_center + Vector2(0, r),
				camp_center + Vector2(-r, 0)]),
				Color(0.72, 0.16, 0.12))
	# Entradas de mazmorra: rombo morado (dorado si limpiada),
	# solo si la casilla está descubierta.
	for entry: Dictionary in dungeon_entrances:
		var dungeon_idx: int = int(entry.get("cell", -1))
		if dungeon_idx < 0 or dungeon_idx >= world.cell_count():
			continue
		if not registry.is_discovered(dungeon_idx):
			continue
		var dungeon_coords: Vector2i = world.coords(dungeon_idx)
		var dungeon_center: Vector2 = Vector2(
				(float(dungeon_coords.x) + 0.5) * cell_w,
				(float(dungeon_coords.y) + 0.5) * cell_h)
		var dr: float = maxf(3.6, minf(cell_w, cell_h) * 0.58)
		var diamond: PackedVector2Array = PackedVector2Array([
			dungeon_center + Vector2(0, -dr),
			dungeon_center + Vector2(dr, 0),
			dungeon_center + Vector2(0, dr),
			dungeon_center + Vector2(-dr, 0)])
		draw_colored_polygon(diamond, Color(0.05, 0.04, 0.08, 0.9))
		var inner: float = dr * 0.68
		draw_colored_polygon(PackedVector2Array([
			dungeon_center + Vector2(0, -inner),
			dungeon_center + Vector2(inner, 0),
			dungeon_center + Vector2(0, inner),
			dungeon_center + Vector2(-inner, 0)]),
			Color(0.85, 0.66, 0.25) if bool(entry.get("cleared",
					false)) else Color(0.62, 0.38, 0.95))
	# Enemigos: rojo; Vorath mayor con anillo dorado.
	for entry: Dictionary in enemies:
		var enemy_idx: int = int(entry.get("cell", -1))
		if enemy_idx < 0 or enemy_idx >= world.cell_count():
			continue
		if not registry.is_discovered(enemy_idx):
			continue
		var enemy_coords: Vector2i = world.coords(enemy_idx)
		var enemy_center: Vector2 = Vector2(
				(float(enemy_coords.x) + 0.5) * cell_w,
				(float(enemy_coords.y) + 0.5) * cell_h)
		var is_boss: bool = entry.get("type_id", &"") == &"vorath"
		var enemy_radius: float = maxf(4.2,
				minf(cell_w, cell_h) * 0.7) if is_boss else \
				maxf(2.4, minf(cell_w, cell_h) * 0.42)
		draw_circle(enemy_center, enemy_radius + 0.9,
				Color(0.03, 0.03, 0.04, 0.9))
		draw_circle(enemy_center, enemy_radius,
				Color(0.85, 0.22, 0.16))
		if is_boss:
			draw_arc(enemy_center, enemy_radius + 2.2, 0.0, TAU, 24,
					Color(0.85, 0.66, 0.25), 1.8)
	# Unidades propias: verde hueso.
	for entry: Dictionary in units:
		var unit_idx: int = int(entry.get("cell", -1))
		if unit_idx < 0 or unit_idx >= world.cell_count():
			continue
		var unit_coords: Vector2i = world.coords(unit_idx)
		var unit_center: Vector2 = Vector2(
				(float(unit_coords.x) + 0.5) * cell_w,
				(float(unit_coords.y) + 0.5) * cell_h)
		var unit_radius: float = maxf(2.2,
				minf(cell_w, cell_h) * 0.4)
		draw_circle(unit_center, unit_radius + 0.9,
				Color(0.03, 0.04, 0.03, 0.9))
		draw_circle(unit_center, unit_radius,
				Color(0.55, 0.82, 0.48))
	if viewport_world_rect.size != Vector2.ZERO:
		var board_px: Vector2 = Vector2(world.width, world.height) \
				* BoardView.CELL_SIZE
		var scale_factor: Vector2 = size / board_px
		var view_rect: Rect2 = Rect2(
				viewport_world_rect.position * scale_factor,
				viewport_world_rect.size * scale_factor)
		view_rect = view_rect.intersection(
				Rect2(Vector2.ZERO, size))
		if view_rect.size.x > 0.0 and view_rect.size.y > 0.0:
			draw_rect(view_rect, Color(0.88, 0.84, 0.74, 0.85), false, 1.6)
	# Marco cartográfico Fase 6: título y norte sin tapar datos.
	var plate: Rect2 = Rect2(Vector2(8, size.y - 24), Vector2(74, 16))
	draw_rect(plate, Color(0.03, 0.028, 0.024, 0.88))
	draw_rect(plate, DarkTheme.BORDER, false, 1.0)
	draw_string(DarkTheme.font(), plate.position + Vector2(7, 12),
			"REGIÓN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
			DarkTheme.BONE)
	draw_string(DarkTheme.title_font(), Vector2(size.x - 18, 20),
			"N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			DarkTheme.GOLD_BRIGHT)
