class_name EnemyUnit
extends RefCounted
## Enemigo de Fase 4 (módulo enemies, datos y estado puros); también
## representa al jefe si type_id está en BossCatalog. La IA por tick
## vive en SettlementSim para que el espejo Python sea exacto.
## Espejo de tests/reference/combat_reference.py (EnemyUnit).
##
## ai_state: patrol/chase/attack/flee/siege/return. objective:
## wave/camp/ambush/debug/boss_call. anchor_cell es el origen
## (huida del trasgo, correa del campamento). Los muertos y huidos
## quedan registrados con alive = false (escaped distingue huida).

var enemy_id: int
var type_id: StringName
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var hp_max: int
var hp: int
var alive: bool = true
var escaped: bool = false
var ai_state: StringName
var objective: StringName
var anchor_cell: int
var wave_index: int
var camp_id: int
var path: PackedInt32Array = PackedInt32Array()
var dest_cell: int
var target_kind: StringName = &""
var target_id: int = -1
var cooldown: int = 0
var repath_counter: int = 0
var last_target_cell: int = -1
var charge_counter: int = 0
var slow_ticks: int = 0
var poison_ticks: int = 0
var poison_counter: int = 0
var wander_counter: int = 0
var patrol_target_cell: int
## Jefe (Vorath): fase 1-3, llamada única, golpe telegrafiado.
var boss_phase: int = 0
var boss_called: bool = false
var slam_counter: int = 0
var slam_telegraph_ticks: int = 0
var slam_cell: int = -1
## Fase 5: última unidad que lo dañó (XP de asesino); -1 si ninguna.
var last_attacker_unit_id: int = -1
## Dragón (Fase 8): vuelo/tierra, aliento telegrafiado y segunda
## llamada en furia. En el resto de enemigos quedan a cero.
var dragon_flying: bool = false
var dragon_state_ticks: int = 0
var breath_counter: int = 0
var breath_telegraph_ticks: int = 0
var breath_cell: int = -1
var dragon_called_final: bool = false


func _init(enemy_id_in: int, type_id_in: StringName, cell_idx_in: int,
		board_width: int, objective_in: StringName = &"debug",
		anchor_cell_in: int = -1, wave_index_in: int = 0,
		camp_id_in: int = -1) -> void:
	enemy_id = enemy_id_in
	type_id = type_id_in
	cell_idx = cell_idx_in
	pos_milli_x = (cell_idx_in % board_width) * 1000 + 500
	pos_milli_y = (cell_idx_in / board_width) * 1000 + 500
	hp_max = int(definition().get("hp", 1))
	hp = hp_max
	objective = objective_in
	ai_state = &"patrol" if objective_in == &"camp" else &"chase"
	anchor_cell = cell_idx_in if anchor_cell_in < 0 else anchor_cell_in
	wave_index = wave_index_in
	camp_id = camp_id_in
	dest_cell = cell_idx_in
	patrol_target_cell = anchor_cell
	boss_phase = 1 if BossCatalog.has_boss(type_id_in) else 0


func is_boss() -> bool:
	return BossCatalog.has_boss(type_id)


## Entrada de catálogo (enemigo o jefe, copia).
func definition() -> Dictionary:
	if EnemyCatalog.has_enemy(type_id):
		return EnemyCatalog.get_entry(type_id)
	return BossCatalog.get_entry(type_id)
