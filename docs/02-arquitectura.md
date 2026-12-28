# 02 — Arquitectura

**Estado:** Fase 0. Arquitectura definitiva a implementar por fases; en esta fase solo existen los contratos (README por módulo) y un esqueleto de autoloads documentado.

## Principios
1. **Separación estricta:** datos (Resources y estructuras puras) ≠ lógica (sistemas sin nodos visuales) ≠ presentación (escenas, TileMapLayer, UI).
2. **La lógica del buscaminas no conoce la pantalla.** `grid`, `minesweeper` y `generation` son código puro testeable sin abrir el juego.
3. **Comunicación por eventos:** los sistemas emiten señales vía `EventBus` (autoload); la UI emite intenciones, nunca muta estado.
4. **GDScript tipado obligatorio:** tipos en variables, parámetros y retornos; sin `Variant` salvo frontera de serialización.
5. **Determinismo:** toda aleatoriedad de partida sale de un RNG con semilla de la partida; prohibido `randi()` global en lógica.

## Módulos y contratos
Veinte módulos en `src/`: core, world, grid, minesweeper, exploration, workers, buildings, economy, military, combat, enemies, bosses, dungeons, progression, cards, relics, ui, audio, save_system, generation. Cada uno declara responsabilidad, contrato y prohibiciones en su `README.md`. Regla de dependencias: los módulos de datos/lógica no dependen de `ui` ni de `world`; `world` y `ui` leen estado y reaccionan a eventos.

Contratos clave:
- `grid` expone el tablero y la vecindad; nadie más calcula vecinos por su cuenta.
- `minesweeper` es el único que revela, marca y declara victoria/derrota del tablero.
- `economy` es el único que mueve recursos; construir/reclutar pide gasto y aborta si no alcanza.
- `combat` es el único que aplica daño.
- `save_system` serializa estado, no nodos: cada sistema expone `to_dict()` / `from_dict()` versionados.

## Escenas (previstas, Fase 1+)
- `Main.tscn` → menú principal.
- `Game.tscn` → mundo (TileMapLayers: terreno, decoración, niebla), entidades, HUD.
- Entidades como escenas pequeñas instanciadas por sistemas (trabajador, unidad, enemigo, edificio), nunca lógica de reglas dentro de la escena.

## Autoloads
- `EventBus`: solo señales de dominio. Esqueleto creado en Fase 0 (`src/core/event_bus.gd`), sin lógica.
- `GameState`: estado de sesión (partida actual, configuración). Se crea en Fase 1.

## Guardado versionado
- Archivo JSON (o binario si el tamaño lo exige) con `save_version` entero en la raíz.
- Cada sistema serializa su parte con su propia sub-versión si cambia su formato.
- Migraciones explícitas `migrate_vN_to_vN+1`; un guardado de versión mayor que la soportada se rechaza con mensaje claro, nunca se carga a medias.
- Guardado automático en archivo temporal + renombrado atómico para no corromper el anterior.

## Generación por semilla
- `MapGenerator.generate(seed, config) -> BoardData` puro y determinista.
- Validaciones dentro del generador: conectividad de objetivos, recursos mínimos, radio inicial sin peligros, primera casilla segura (colocación de peligros diferida o regeneración determinista).
- La semilla y la configuración se guardan en la partida para reproducir y depurar.

## Rendimiento
- Mapas grandes por **chunks** de TileMapLayer y entidades activas solo cerca de la cámara/acción; IA con tick escalonado (no todas las unidades piensan cada frame).
- Límites objetivo *(provisional, a medir en Fase 7)*: ≤ 300 entidades activas simultáneas en Android gama media, pathfinding con presupuesto por frame y rutas cacheadas por destino común.
- Pathfinding: A* sobre rejilla con coste por terreno; recálculo solo cuando cambia el tablero (edificio, revelado que abre paso).

## Riesgos técnicos y mitigación
| Riesgo | Impacto | Mitigación |
|---|---|---|
| Rendimiento en Android con mapas grandes | FPS bajo, batería | Chunks, entidades dormidas fuera de pantalla, tick de IA escalonado, perfilado desde Fase 2 |
| Pathfinding con muchos trabajadores | Picos de CPU | Presupuesto por frame, caché de rutas, destinos compartidos (almacén, obra) |
| Inconsistencia numérica al modificar casillas | Se rompe el pilar del juego | Los números se derivan siempre de los peligros reales; prueba automatizada de invariante tras cada operación |
| Tableros imposibles o injustos | Frustración, partidas muertas | Validación de resolubilidad y conectividad en el generador; pruebas con miles de semillas |
| Guardados que rompen entre versiones | Pérdida de partidas | Versionado + migraciones + pruebas de carga de guardados antiguos |
| Alcance total (10 sistemas) | Proyecto infinito | Fases con criterios de salida; cada fase deja una versión ejecutable; nada de implementar todo a la vez |
| Arte pixel art consistente en volumen | Cuello de botella de contenido | Dirección artística cerrada en Fase 0 (`05-direccion-artistica.md`), escala y paleta únicas, sprites por bioma reutilizables |

## Convenciones GDScript
- `class_name` en sistemas y datos; señales en pasado (`tile_revealed`); constantes en MAYÚSCULAS; archivos en `snake_case`.
- Sin lógica en `_process` de entidades salvo movimiento/animación; las decisiones van en ticks de sistema.
- Todo sistema nuevo entra con su prueba en `tests/` en la misma fase.
