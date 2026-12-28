# src/bosses — Jefes

**Estado:** Fase 8 implementada: `boss_catalog.gd` con Vorath, el
Troll de Guerra (oleada 5; llamada al 60 %, furia con golpe de
área telegrafiado al 30 %) y Vharok, la Corona de Ceniza, dragón
clímax de campaña (2400 PV; llega a los 9 min o al revelar el
50 % en la región final; ciclo vuelo 120 ticks / tierra 180,
aliento en área telegrafiado 25 ticks radio 2,6 casillas, llamada
al 60 % y segunda llamada + furia al 30 %). Debilidades reales: en
vuelo el cuerpo a cuerpo no lo alcanza y su armadura física sube
+3; en tierra baja −3 y los lanceros hacen +18 (arqueros +8,
magos +6 siempre). Barra de vida en HUD y tablero, sprite a
152 px con Y-sort. La IA la orquesta `SettlementSim` reutilizando
`EnemyUnit`, con espejo Python probado.

## Responsabilidad
Catálogo de jefes: estadísticas, fases, condición de aparición y
recompensa real a la economía.

## Contrato
Expone: `BossCatalog` (CATALOG, get_entry, has_boss).
Emite (vía `SettlementSim`): `boss_phase_changed`,
`boss_slam_telegraphed`, `boss_slam`, `boss_defeated`,
`dragon_arrived`, `dragon_flight_changed`,
`dragon_breath_telegraphed`, `dragon_breath`.

## Qué NO debe hacer
No sustituye el combate normal: se apoya en `combat` para daño y
objetivos.
