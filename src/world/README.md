# src/world — Mundo y mapa

**Estado:** Fase 6 implementada: estados de pantalla, estadísticas de fin, velocidad, shake, audio por estado, banners/fades y efectos presupuestados en `board_view.gd`. Base Fase 5: `game.tscn`/`game.gd` (escena principal, generación, cámara exterior/interior con restauración, controles, construcción/selección/caza, órdenes militares con grupo, inspección/entrada de mazmorra, órdenes de expedición, modo objetivo de carta sobre el exterior y reenvío de las 23 señales Fase 5 a `EventBus`), `board_view.gd` (exterior e interior de mazmorra con sprites precargados si existen y respaldo por código dark detallado, Y-sort por base con recorte a lo visible; snapshots filtrados por descubrimiento/visibilidad: nunca dibuja entradas no descubiertas ni enemigos/trampas ocultos) y `settlement_sim.gd` (orquestador puro sin nodos: economía, edificios con puerta por facción, trabajadores, fauna, ejército, combate, oleadas, campamentos, jefe, emboscada, expediciones, cartas/draft, reliquias, progresión y XP por tick fijo determinista, con espejo Python probado). Detalle en `docs/16-validacion-fase6.md`.

## Responsabilidad
Representación del mapa jugable y coordinación de la partida: terreno, niebla, cámara, consulta espacial de casillas y avance de la simulación por tick fijo.

## Contrato
Expone: `BoardView` (dibujo exterior/interior, `cell_at_world`, `board_pixel_size`, `set_dungeon_entrances`, `set_dungeon_snapshot`), `SettlementSim` (órdenes del jugador —incluidas expedición y cartas— y `tick()`), escena principal coordinadora.
Escucha: señales de `MinesweeperGame`, `DiscoveryRegistry` y `SettlementSim`, reenviadas a `EventBus`.

## Qué NO debe hacer
No decide reglas numéricas ni contenido de casillas; eso es de `minesweeper` y `generation`. No muestra terreno ni contenido de casillas no descubiertas. La vista solo lee estado: ninguna regla vive en el dibujo.

Fase 7: game.gd adopta la sim cargada reseteando presentación, autosave por periodo/eventos fuera del tick, pausa+autosave al perder foco y guardado seguro al cerrar; caché de puertas en la sim y A* optimizado sin cambiar reglas (docs/18-validacion-fase7.md).
