# src/enemies — Fauna cazable (Fase 3) y enemigos (Fase 4)

**Estado:** Fase 3 fauna cazable (`fauna_catalog.gd`, `creature.gd`)
y Fase 4 enemigos militares: `enemy_catalog.gd` (6 tipos con rol,
estadísticas, botín y composición exacta de oleadas/campamentos),
`enemy_unit.gd` (estado con máquina de IA verificable:
patrol/chase/attack/flee/siege/return) y `enemy_camp.gd`
(campamentos en zona descubierta). Aparición, IA, oleadas,
campamentos y emboscada los orquesta `SettlementSim`, con espejo
Python probado. Detalle en `docs/12-validacion-fase4.md`.

## Responsabilidad
Criaturas cazables por trabajadores y enemigos militares con
priorización de objetivos documentada; botín real a la economía.

## Contrato
Expone: `FaunaCatalog`, `Creature`, `EnemyCatalog` (ORDER,
CATALOG, `wave_composition`, `camp_composition`), `EnemyUnit`,
`EnemyCamp`.
Emite (vía `SettlementSim`): `creature_spawned`,
`creature_hunted`, `enemy_spawned`, `enemy_died`,
`enemy_escaped`, `camp_spawned`, `camp_cleared`.

## Qué NO debe hacer
La fauna no es objetivo de enemigos ni de unidades militares;
cazar es tarea de trabajador. Nada aparece en niebla: oleadas y
campamentos solo en zona descubierta válida o se retrasan.
