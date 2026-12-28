class_name MilitaryUnit
extends RefCounted
## Unidad militar del jugador (módulo military, datos y estado
## puros). La actualización por tick vive en SettlementSim para que
## el espejo Python sea exacto, igual que Worker. Espejo de
## tests/reference/combat_reference.py (MilitaryUnit).
##
## Posición en milésimas de casilla; cell_idx es la casilla que ocupa
## la posición (pos/1000), a diferencia del trabajador. order:
## idle/move/attack_move/attack/hold/patrol. state:
## idle/moving/chasing/attacking/holding. anchor_cell es el reposo
## (y el extremo A de patrulla); patrol_b_cell el extremo B.

var unit_id: int
var type_id: StringName
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var hp_max: int
var hp: int
var alive: bool = true
var order: StringName = &"idle"
var state: StringName = &"idle"
var path: PackedInt32Array = PackedInt32Array()
var dest_cell: int
var anchor_cell: int
var patrol_b_cell: int
var patrol_to_b: bool = true
var target_enemy_id: int = -1
var cooldown: int = 0
var repath_counter: int = 0
var last_target_cell: int = -1
var charge_counter: int = 0
var slow_ticks: int = 0
var poison_ticks: int = 0
var poison_counter: int = 0
var reveal_counter: int = 0
## Fase 5: experiencia/nivel 1..5 (ProgressionCatalog) e interior de
## mazmorra (la posición exterior se conserva mientras está dentro).
var xp: int = 0
var level: int = 1
var in_dungeon: bool = false


func _init(unit_id_in: int, type_id_in: StringName, cell_idx_in: int,
		board_width: int) -> void:
	unit_id = unit_id_in
	type_id = type_id_in
	cell_idx = cell_idx_in
	pos_milli_x = (cell_idx_in % board_width) * 1000 + 500
	pos_milli_y = (cell_idx_in / board_width) * 1000 + 500
	hp_max = int(UnitCatalog.get_entry(type_id_in).get("hp", 1))
	hp = hp_max
	dest_cell = cell_idx_in
	anchor_cell = cell_idx_in
	patrol_b_cell = cell_idx_in


## Entrada del catálogo de este tipo (copia, ver UnitCatalog).
func definition() -> Dictionary:
	return UnitCatalog.get_entry(type_id)
