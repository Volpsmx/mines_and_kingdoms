class_name DungeonEnemy
extends RefCounted
## Enemigo interior de mazmorra (Fase 5, datos y estado puros);
## también representa al guardián si is_guardian. Estadísticas ya
## escaladas por nivel de mazmorra. La IA por tick vive en
## SettlementSim para que el espejo Python sea exacto. ai_state:
## idle/chase/attack/retreat. Espejo de
## progression_reference.DungeonEnemy.

var enemy_id: int
var type_id: StringName
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var stats: Dictionary
var hp_max: int
var hp: int
var alive: bool = true
var is_guardian: bool = false
var ai_state: StringName = &"idle"
var anchor_cell: int
var path: PackedInt32Array = PackedInt32Array()
var dest_cell: int
var target_unit_id: int = -1
var cooldown: int = 0
var repath_counter: int = 0
var last_target_cell: int = -1
var charge_counter: int = 0
var aggro: bool = false
## Guardián: fase 1-3, llamada única en fase 2, golpe telegrafiado
## en fase 3.
var phase: int = 0
var called: bool = false
var slam_counter: int = 0
var slam_telegraph_ticks: int = 0
var slam_cell: int = -1


func _init(p_enemy_id: int, p_type_id: StringName, p_cell: int,
		width: int, p_stats: Dictionary,
		p_is_guardian: bool = false, p_anchor_cell: int = -1) -> void:
	enemy_id = p_enemy_id
	type_id = p_type_id
	cell_idx = p_cell
	pos_milli_x = (p_cell % width) * 1000 + 500
	pos_milli_y = (p_cell / width) * 1000 + 500
	stats = p_stats
	hp_max = int(p_stats["hp"])
	hp = int(p_stats["hp"])
	is_guardian = p_is_guardian
	anchor_cell = p_cell if p_anchor_cell < 0 else p_anchor_cell
	dest_cell = p_cell
	phase = 1 if p_is_guardian else 0


func definition() -> Dictionary:
	return stats
