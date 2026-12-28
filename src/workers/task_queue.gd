class_name TaskQueue
extends RefCounted
## Cola de tareas abiertas (módulo workers, lógica pura). Solo guarda y
## busca tareas; la asignación y la ejecución viven en SettlementSim.
## Los ids de tarea crecen desde 1 y nunca se reutilizan.

var tasks: Array[WorkerTask] = []
var next_task_id: int = 1


func create_task(type: WorkerTask.Type, priority: int, max_workers: int,
		target_cell: int, building_instance_id: int,
		is_upgrade: bool = false) -> WorkerTask:
	var task: WorkerTask = WorkerTask.new(next_task_id, type, priority,
			max_workers, target_cell, building_instance_id, is_upgrade)
	next_task_id += 1
	tasks.append(task)
	return task


func get_task(task_id: int) -> WorkerTask:
	for task: WorkerTask in tasks:
		if task.task_id == task_id:
			return task
	return null


func remove_task(task_id: int) -> void:
	for i: int in range(tasks.size()):
		if tasks[i].task_id == task_id:
			tasks[i].open = false
			tasks.remove_at(i)
			return


## Primera tarea abierta del tipo dado sobre el mismo objetivo, con la
## semántica del espejo: coincide si target_cell >= 0 y es su casilla, o
## si building_instance_id >= 0 y es su edificio.
func find_open_task(type: WorkerTask.Type, target_cell: int,
		building_instance_id: int) -> WorkerTask:
	for task: WorkerTask in tasks:
		if not task.open or task.type != type:
			continue
		if target_cell >= 0 and task.target_cell == target_cell:
			return task
		if building_instance_id >= 0 \
				and task.building_instance_id == building_instance_id:
			return task
	return null
