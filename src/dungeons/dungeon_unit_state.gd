class_name DungeonUnitState
extends RefCounted
## Estado interior de una unidad de la expedición (Fase 5). La unidad
## es la misma MilitaryUnit; su posición exterior se conserva aparte
## en la propia unidad y no se toca mientras está dentro. order:
## idle/move/attack/hold/retreat. Espejo de
## progression_reference.DungeonUnitState.

var unit_id: int
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var order: StringName = &"idle"
var state: StringName = &"idle"
var path: PackedInt32Array = PackedInt32Array()
var dest_cell: int
var target_enemy_id: int = -1
var repath_counter: int = 0
var last_target_cell: int = -1


func _init(p_unit_id: int, p_cell: int, width: int) -> void:
	unit_id = p_unit_id
	cell_idx = p_cell
	pos_milli_x = (p_cell % width) * 1000 + 500
	pos_milli_y = (p_cell / width) * 1000 + 500
	dest_cell = p_cell
