# src/progression — Progresión y campaña

**Estado:** Fase 8 implementada: progresión de Fase 5 + campaña
completa (`campaign_catalog.gd`, `campaign_state.gd`) con espejo
Python probado (`campaign_reference.py`).

## Responsabilidad
Renombre y nivel del reino 1..6 (umbrales 0/50/120/220/350/520;
renombre directo: oleada 10×número, campamento 15, mazmorra
25×nivel, Vorath 50) y 8 objetivos verificables (oleada,
campamento, mazmorra, reliquia, jefe) con recompensa en recursos,
renombre y draft en dos de ellos. Experiencia de unidad: niveles
1..5 (umbrales acumulados 0/30/80/150/240), XP del asesino completa
y asistencia cercana (Chebyshev ≤5) a la mitad, en mapa y mazmorra;
por nivel extra vida máxima +base/10 (cura esa cantidad al subir),
daño +2 y armadura +(nivel−1)/2. Topes de apilado de modificadores
temporales de cartas.

## Contrato
Expone: `ProgressionCatalog` (umbrales de renombre/XP, `XP_BY_ENEMY`,
`MODIFIER_CAPS`, `OBJECTIVE_ORDER`/`OBJECTIVES`, curvas
`kingdom_level_for_renown`/`unit_level_for_xp` y bonus por nivel).
Campaña: `CampaignCatalog` (6 regiones en orden con semilla,
tamaño, sesgo de bioma en miliunidades, densidad, modificadores,
desbloqueos de edificios/unidades, objetivos verificables,
recompensa, textos intro/cierre, pasos de tutorial y ayudas
contextuales) y `CampaignState` (desbloqueos, completados,
reliquias que viajan, hasta 3 cartas que viajan, recompensa
pendiente, tutorial saltable que avanza solo con la acción real,
ayudas de una sola vez). Los recursos no viajan salvo la
recompensa del nivel.
Vía `SettlementSim`: `renown`, `kingdom_level()`,
`objectives_state()`, `completed_objectives`, contadores de
métricas, `campaign`, `campaign_status()`, `campaign_outcome`,
`building_locked_by_campaign()`/`unit_locked_by_campaign()`
(motivo `locked_by_campaign`), `note_flag_placed()`,
`skip_tutorial()`.
Emite (vía `SettlementSim`): `objective_completed`,
`kingdom_level_up`, `unit_level_up`, `campaign_level_completed`,
`campaign_level_failed`, `tutorial_advanced`, `tutorial_skipped`,
`context_hint`.

## Qué NO debe hacer
No define cartas ni reliquias; las consume de `cards` y `relics`.
