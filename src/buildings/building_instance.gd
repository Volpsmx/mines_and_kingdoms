class_name BuildingInstance
extends RefCounted
## Instancia de edificio colocada en el mundo (módulo buildings, datos
## puros). La lógica que la hace avanzar vive en SettlementSim.
##
## state: &"site" (en obra, sin efectos) o &"built" (en pie, efectos
## activos). Una mejora en curso mantiene state &"built" con
## upgrading = true y los efectos del nivel viejo hasta completarse.
## Como en el espejo Python, la obra inicial y la mejora llevan
## contadores separados: build_progress/build_work y
## upgrade_progress/upgrade_work. Al completar la obra inicial,
## build_progress queda igual a build_work. production_progress es el
## avance del ciclo de producción (solo productores con trabajador).

const STATE_SITE: StringName = &"site"
const STATE_BUILT: StringName = &"built"

var instance_id: int
var building_id: StringName
var cell_idx: int
var level: int = 1
var state: StringName = STATE_SITE
var hp: int
var hp_max: int
var build_progress: int = 0
var build_work: int = 0
var upgrading: bool = false
var upgrade_progress: int = 0
var upgrade_work: int = 0
var production_progress: int = 0

## Trabajo requerido por la obra activa (mejora si upgrading, si no la
## construcción inicial). Para la barra de progreso junto a
## active_work_progress().
var build_work_required: int:
	get:
		return upgrade_work if upgrading else build_work


func _init(instance_id_in: int, building_id_in: StringName,
		cell_idx_in: int, hp_in: int, hp_max_in: int,
		build_work_in: int, state_in: StringName) -> void:
	instance_id = instance_id_in
	building_id = building_id_in
	cell_idx = cell_idx_in
	hp = hp_in
	hp_max = hp_max_in
	build_work = build_work_in if state_in == STATE_SITE else 0
	state = state_in


func is_built() -> bool:
	return state == STATE_BUILT


func is_site() -> bool:
	return state == STATE_SITE


## True si hay obra activa (construcción inicial o mejora).
func has_active_work() -> bool:
	return is_site() or upgrading


## Progreso de la obra activa (mejora si upgrading, si no construcción).
func active_work_progress() -> int:
	return upgrade_progress if upgrading else build_progress


func display_name() -> String:
	return BuildingCatalog.display_name_of(building_id)
