class_name WorkerTask
extends RefCounted
## Tarea de trabajador (módulo workers, datos puros). Archivo propio
## porque GDScript exige un archivo por class_name.
##
## Tipos: GATHER (target_cell = depósito), BUILD / REPAIR / WORK_AT
## (building_instance_id), MOVE (target_cell destino), HUNT (fauna
## cazable: target_creature_id para una criatura concreta, o
## zone_cell = casilla de zona con radio
## FaunaCatalog.HUNT_ZONE_RADIUS y target_cell = la misma casilla).
## Prioridades: orden del jugador 10, build/work_at automática 5,
## auto-gather 0. Un trabajador tiene como máximo una tarea; una
## tarea admite hasta max_workers asignados a la vez. is_upgrade
## distingue la tarea build de mejora de la de construcción inicial.
## repair_counter cuenta los ticks efectivos de reparación (consumo
## de madera cada 25) y vive en la tarea: persiste si cambia el
## reparador.

enum Type { GATHER, BUILD, REPAIR, WORK_AT, MOVE, HUNT }

var task_id: int
var type: Type
var priority: int
var max_workers: int
var target_cell: int = -1
var building_instance_id: int = -1
var assigned_worker_ids: Array[int] = []
var open: bool = true
var is_upgrade: bool = false
var repair_counter: int = 0
## Solo HUNT directa: criatura objetivo, o -1 en tarea de zona.
var target_creature_id: int = -1
## Solo HUNT de zona: casilla central de la zona, o -1 en directa.
var zone_cell: int = -1


func _init(task_id_in: int, type_in: Type, priority_in: int,
		max_workers_in: int, target_cell_in: int,
		building_instance_id_in: int, is_upgrade_in: bool = false,
		target_creature_id_in: int = -1,
		zone_cell_in: int = -1) -> void:
	task_id = task_id_in
	type = type_in
	priority = priority_in
	max_workers = max_workers_in
	target_cell = target_cell_in
	building_instance_id = building_instance_id_in
	is_upgrade = is_upgrade_in
	target_creature_id = target_creature_id_in
	zone_cell = zone_cell_in


func has_free_slot() -> bool:
	return open and assigned_worker_ids.size() < max_workers


func is_assigned(worker_id: int) -> bool:
	return assigned_worker_ids.has(worker_id)


func type_name() -> StringName:
	match type:
		Type.GATHER:
			return &"gather"
		Type.BUILD:
			return &"build"
		Type.REPAIR:
			return &"repair"
		Type.WORK_AT:
			return &"work_at"
		Type.MOVE:
			return &"move"
		Type.HUNT:
			return &"hunt"
	return &"unknown"
