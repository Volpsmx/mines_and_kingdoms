class_name Worker
extends RefCounted
## Trabajador (módulo workers, datos y estado puros). La actualización
## por tick vive en SettlementSim para que el espejo Python sea exacto.
##
## Posición en milésimas de casilla, siempre entera: el centro de la
## casilla (x, y) es (x*1000+500, y*1000+500). cell_idx es la última
## casilla cuyo centro se alcanzó (o la del edificio si está dentro);
## durante el movimiento entre centros sigue siendo la de origen.
## path guarda los índices restantes por recorrer (sin la casilla de
## partida, con el destino); cada llegada consume el primer paso.

enum State { IDLE, MOVING, WORKING, RETURNING, WAITING }

const SPEED_MILLI: int = 220
const CARRY_CAPACITY: int = 10
const MAX_HP: int = 30

var worker_id: int
var state: State = State.IDLE
var cell_idx: int
var pos_milli_x: int = 0
var pos_milli_y: int = 0
var hp: int = MAX_HP
var alive: bool = true
## Tarea asignada (WorkerTask.task_id) o -1.
var task_id: int = -1
var path: PackedInt32Array = PackedInt32Array()
## Carga: carry_resource = WorldData.ResourceType (0 = sin carga).
var carry_resource: int = 0
var carry_amount: int = 0
## Contador de ticks de recolección hacia la siguiente unidad.
var gather_counter: int = 0
## Edificio dropoff al que se está entregando, o -1.
var dropoff_building_id: int = -1
## Edificio productor dentro del que se trabaja, o -1.
var inside_building_id: int = -1
## Fauna cazable (addendum de Fase 3). fleeing: cazador herido
## (hp <= FaunaCatalog.WORKER_FLEE_HP) volviendo RETURNING sin carga
## al centro de mando, sin tarea; al llegar queda IDLE.
var fleeing: bool = false
## Ticks de adyacencia continua a la presa hacia el siguiente golpe.
var attack_counter: int = 0
## Criatura que se está cazando (tarea HUNT) o -1; en tarea de zona
## es la presa actual dentro del radio.
var hunt_creature_id: int = -1
## Casilla de la presa en el último cálculo de ruta de persecución.
var hunt_last_creature_cell: int = -1
## Ticks desde el último cálculo de ruta de persecución (repath cada
## 20, o al cambiar la presa de casilla).
var hunt_repath_counter: int = 0
## Ticks elegibles hacia el siguiente +1 hp de regeneración.
var regen_counter: int = 0
## Fase 4: mordida de la araña de velo (ralentización y veneno).
var slow_ticks: int = 0
var poison_ticks: int = 0
var poison_counter: int = 0


func _init(worker_id_in: int, cell_idx_in: int, board_width: int) -> void:
	worker_id = worker_id_in
	cell_idx = cell_idx_in
	set_position_to_cell(cell_idx_in, board_width)


func is_idle() -> bool:
	return state == State.IDLE and task_id == -1


## Coloca la posición exacta en el centro de una casilla.
func set_position_to_cell(idx: int, board_width: int) -> void:
	cell_idx = idx
	pos_milli_x = (idx % board_width) * 1000 + 500
	pos_milli_y = (idx / board_width) * 1000 + 500
