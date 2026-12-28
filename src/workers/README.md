# src/workers — Trabajadores

**Estado:** Fase 3 implementada: `worker.gd`, `worker_task.gd`, `task_queue.gd`, `pathfinder.gd` (A* determinista con coste por bioma). La actualización por tick vive en `SettlementSim`; espejo Python probado.

## Responsabilidad
Unidades obreras: estados (ocioso, yendo, trabajando, volviendo, esperando, huyendo), órdenes del jugador y auto-asignación, cola de tareas con prioridad y topes por tarea (sin duplicados), rutas sobre terreno descubierto/revelado, recolección y transporte, construcción, reparación, trabajo en productores y caza de fauna.

## Contrato
Expone: `Worker` (datos/estado, posición en milésimas), `WorkerTask`, `TaskQueue`, `Pathfinder.find_path(...)`.
Emite (vía `SettlementSim`): `task_completed`, `task_failed`, `worker_trained`, `worker_died`.

## Qué NO debe hacer
No decide costes ni producción; pide recursos a `economy` y obra a `buildings`. No camina por niebla, casillas marcadas ni peligros; no revela casillas por su cuenta.
