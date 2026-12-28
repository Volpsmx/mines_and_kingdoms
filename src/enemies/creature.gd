class_name Creature
extends RefCounted
## Criatura extraña cazable (módulo enemies, datos y estado puros;
## addendum de Fase 3). La actualización por tick (deambular, huir,
## daño de depredador) vive en SettlementSim para que el espejo
## Python sea exacto, igual que la lógica de trabajadores no vive en
## Worker. Espejo de tests/reference/fauna_reference.py (Creature).
##
## Posición en milésimas de casilla, siempre entera: el centro de la
## casilla (x, y) es (x*1000+500, y*1000+500). cell_idx es la última
## casilla cuyo centro se alcanzó, igual que el trabajador (no
## pos // 1000: cambiaría a mitad de cruce y la adyacencia con el
## cazador sería asimétrica). El movimiento es casilla a casilla:
## step_target_idx es la casilla cuyo centro se está cruzando (-1 si
## está en un centro); la decisión de la siguiente casilla solo se
## toma al estar en un centro, y si el objetivo cambia a mitad de
## cruce (huida) se termina de cruzar la casilla actual.
## wander_target_idx inicial = casilla de nacimiento, así que en la
## primera actualización deambula (elige objetivo con el RNG).
## Las criaturas muertas quedan registradas con alive = false y
## hp recortado a 0; población, aparición y caza cuentan solo vivas.

var creature_id: int
var type_id: StringName
var width: int
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var hp_max: int
var hp: int
var alive: bool = true
var wander_target_idx: int
var wander_counter: int = 0
var step_target_idx: int = -1


func _init(creature_id_in: int, type_id_in: StringName,
		cell_idx_in: int, board_width: int) -> void:
	creature_id = creature_id_in
	type_id = type_id_in
	width = board_width
	cell_idx = cell_idx_in
	pos_milli_x = (cell_idx_in % board_width) * 1000 + 500
	pos_milli_y = (cell_idx_in / board_width) * 1000 + 500
	hp_max = FaunaCatalog.hp_of(type_id_in)
	hp = hp_max
	wander_target_idx = cell_idx_in


## Entrada del catálogo de este tipo (copia, ver FaunaCatalog).
func definition() -> Dictionary:
	return FaunaCatalog.get_entry(type_id)
