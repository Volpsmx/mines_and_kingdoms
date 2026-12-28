# src/military — Ejército

**Estado:** Fase 4 implementada y Fase 5 añade experiencia:
`MilitaryUnit.xp/level` (niveles 1..5, ver `src/progression`) e
`in_dungeon` (las unidades en expedición quedan fuera de órdenes
exteriores, objetivo enemigo, separación y estados del mapa;
`SettlementSim.exterior_units()` las excluye y `alive_units()` sigue
incluyendo todas). `unit_catalog.gd` (6 unidades con
rol, estadísticas, coste, tiempo, población y manutención; balance
provisional) y `military_unit.gd` (datos/estado puros). El
reclutamiento (cuartel, cola 5, coste al ordenar, población,
cancelación con reembolso, tiempo según nivel), la manutención y
hambruna militar, las órdenes (mover/atacar/atacar-mover/
mantener/patrullar/detener, grupo con formación y separación) y
el tick de unidades los orquesta `SettlementSim`, con espejo
Python probado (`tests/reference/combat_reference.py` +
`settlement_reference.py`). Detalle en
`docs/12-validacion-fase4.md`.

## Responsabilidad
Catálogo y estado de las unidades del jugador; reglas de
reclutamiento y órdenes a través de la sim.

## Contrato
Expone: `UnitCatalog` (ORDER, CATALOG, get_entry, cost_of,
pop_cost_of, upkeep_of), `MilitaryUnit`.
Emite (vía `SettlementSim`): `unit_recruited`, `unit_died`,
`explorer_revealed`, `unit_level_up`.

## Qué NO debe hacer
No resuelve daño: la fórmula vive en `combat` y la orquestación
por tick en `SettlementSim`.
