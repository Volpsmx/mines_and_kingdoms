# src/buildings — Construcción

**Estado:** Fase 3 implementada y Fase 5 añade la puerta de
muralla: `building_catalog.gd` (12 edificios, balance provisional;
`gate` tras `wall`, coste piedra 15 + hierro 5, hp 180, prerrequisito
`wall`, campo `gate` en todas las entradas, armadura de edificio 2),
`building_instance.gd`, `placement_validator.gd`. Pathfinding por
facción: la puerta construida es transitable solo para el jugador
(`Pathfinder` recibe `gate_cells`; enemigos/fauna pasan el conjunto
vacío), en obra bloquea a todos, los enemigos la atacan como
estructura y el validador la trata como transitable para el jugador
(no encierra). No se construye sobre una entrada de mazmorra
(`dungeon_entrance`, en `SettlementSim.placement_reason`). Lógica
pura con espejo Python probado.

## Responsabilidad
Catálogo de edificios, colocación en rejilla con validación completa (descubierta, revelada, terreno, depósito, ocupación, requisito, coste y `blocks_path`), obra progresiva con constructores, mejora niveles I-III, reparación, demolición con reembolso y destrucción por daño.

## Contrato
Expone: `BuildingCatalog` (datos y consultas), `PlacementValidator.validate(...) -> motivo o &""`, `BuildingInstance`.
Emite (vía `SettlementSim`): `building_placed`, `building_completed`, `building_destroyed`.

## Qué NO debe hacer
No cobra recursos directamente: solicita el gasto a `economy` y aborta si no alcanza. No se construye sobre peligro sin revelar ni sobre depósito; los edificios ocupan la casilla (`OCCUPIED`) sin alterar los números del buscaminas.
