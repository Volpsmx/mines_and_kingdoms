# src/dungeons — Mazmorras

**Estado:** Fase 5 implementada (lógica pura + espejo Python
probado; presentación pendiente de integración). Sin ejecución en
Godot en esta máquina: el GDScript espeja el Python probado.

## Responsabilidad
Mazmorras explorables integradas al tablero: entradas deterministas
por semilla (3/5/8 según área), tipos por bioma
(`cripta_bosque`, `mina_abandonada`, `templo_pantano`,
`tumba_desierto`), nivel 1..5 por distancia/bioma (peligro visible
solo si la casilla está descubierta), interior por semilla derivada
(salas no solapadas + pasillos en L, garantía BFS con reparación
determinista), cofres con botín exacto, trampas con conteo exacto de
trampas activas adyacentes, enemigos de Fase 4 escalados y guardián
propio por tipo con fases (llamada en fase 2, golpe de área
telegrafiado en fase 3). Expedición de hasta 6 unidades —las mismas
`MilitaryUnit`; si mueren dentro, mueren— mientras el mundo exterior
sigue tickeando. Primera limpieza al matar al guardián: recompensa,
reliquia única garantizada y draft; reentrada persistente y sin
recompensa repetida.

## Contrato
Expone: `DungeonCatalog` (tipos, guardianes, trampas, botín,
escalado), `DungeonGenerator.generate(seed, tipo, nivel)`,
`DungeonInstance` (entrada + interior perezoso persistente),
`DungeonInterior`, `DungeonEnemy`, `DungeonChest`, `DungeonTrap`,
`DungeonUnitState`, `Expedition`.
Vía `SettlementSim`: `dungeons`, `active_expedition`,
`dungeon_info(id)`/`dungeons_info()`, `active_dungeon()`,
`active_dungeon_info()` (suelo/visibilidad/explorado, números de
trampa en suelo visible, cofres/enemigos visibles, trampas
reveladas, unidades, guardián), órdenes `order_enter_dungeon`,
`order_dungeon_move/attack/hold/retreat/exit` con motivos exactos
(`unknown_dungeon`, `expedition_active`, `dungeon_not_discovered`,
`no_units`, `too_many_units`, `duplicate_unit`, `unknown_unit`,
`unit_too_far`, `no_expedition`, `out_of_bounds`, `not_floor`,
`no_path`, `unknown_enemy`, `enemy_dead`, `not_at_entrance`).
Emite (vía `SettlementSim`): `dungeon_entered`, `dungeon_unit_exited`,
`dungeon_exited`, `dungeon_wipe`, `dungeon_cleared`,
`dungeon_enemy_died`, `dungeon_chest_looted`,
`dungeon_trap_triggered`, `dungeon_trap_disabled`,
`dungeon_guardian_phase/called/slam_telegraphed/slam`.

## Qué NO debe hacer
No es una pantalla decorativa: comparte unidades, recursos y reglas
con el mapa principal. Los números de trampa son solo del interior;
nunca toca los números del buscaminas. Sin separación interior
(documentado): las entidades pueden compartir casilla.
