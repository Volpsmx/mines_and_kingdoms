class_name EnemyCamp
extends RefCounted
## Campamento enemigo en zona descubierta (módulo enemies, datos
## puros): guardias en patrulla con correa alrededor de cell_idx;
## al morir o huir todos, botín a la economía y cleared = true.
## Espejo de tests/reference/combat_reference.py (EnemyCamp).

var camp_id: int
var cell_idx: int
var guard_ids: Array[int] = []
var cleared: bool = false


func _init(camp_id_in: int, cell_idx_in: int,
		guard_ids_in: Array[int]) -> void:
	camp_id = camp_id_in
	cell_idx = cell_idx_in
	guard_ids = guard_ids_in.duplicate()
