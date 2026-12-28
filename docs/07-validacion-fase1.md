# 07 — Entrega y validación de la Fase 1 (núcleo jugable)

**Fecha:** 2026-12-23. **Alcance ejecutado:** cuadrícula, buscaminas estratégico, reglas matemáticas, revelado, marcadores, generación inicial, cámara y controles. Sin biomas, trabajadores, edificios ni economía: eso es Fase 2 en adelante.

## Resumen de lo implementado

- **Lógica pura sin nodos** (GDScript tipado, `RefCounted`): modelo de casilla/tablero con estados oculta/revelada/marcada/bloqueada/ocupada, número = peligros adyacentes reales calculado desde los datos, flood fill de zonas con 0, marcado sin revelar, contador de peligros restantes, derrota al revelar un peligro y victoria al revelar todo lo seguro (regla del núcleo de Fase 1; el diseño completo la cambia después a daño/emboscada, `docs/01-diseno-juego.md` §1 y §6).
- **Generación reproducible por semilla:** RNG propio xorshift32 (`SeededRng`), misma semilla = mismo tablero en GDScript y en la referencia Python. Los peligros se colocan **después** del primer clic excluyendo esa casilla y sus vecinas: la primera casilla siempre tiene número 0.
- **Anti-imposibles real:** el diseño promete resolubilidad por deducción sin adivinar. Como en Fase 1 aún no hay herramientas (exploradores, torres, cartas), el generador exige tablero **completamente resoluble por deducción** desde el primer clic, verificado por `MinesweeperSolver` con tres reglas: restricción simple, subconjuntos entre restricciones y conteo global. Si un intento no resuelve, regenera con semilla derivada determinista (intento k: `seed + k·0x9E3779B9`), con límite de 1 000 intentos; si se agotaran, la partida no arranca y el HUD pide nueva partida (en las pruebas nunca ocurrió: máximo observado 35 intentos en 64×48).
- **Presentación jugable:** escena principal `src/world/game.tscn` registrada en `project.godot` (`run/main_scene`), tablero dibujado por código (`BoardView`, arte provisional de núcleo, no arte final), cámara con WASD/flechas, arrastre y zoom con rueda con límites, HUD funcional (peligros restantes, estado, semilla, selector de dificultad, modo bandera, botón de nueva partida; ningún botón sin función), pausa con Espacio/Esc, y táctil básico: toque revelar, toque largo marcar, arrastre cámara, pinch zoom. Las señales del tablero se reenvían a `EventBus` según el contrato de Fase 0.
- **Dificultades** (tamaños y densidades del diseño): Pequeña 24×18 con 52 peligros (12 %), Estándar 40×30 con 180 (15 %), Grande 64×48 con 553 (18 %).

## Arquitectura y archivos creados/modificados

| Archivo | Tamaño |
|---|---|
| `src/core/seeded_rng.gd` | 1279 B |
| `src/core/game_state.gd` | 384 B |
| `src/core/event_bus.gd` | 1797 B |
| `src/grid/grid_data.gd` | 1898 B |
| `src/minesweeper/minesweeper_game.gd` | 3561 B |
| `src/minesweeper/minesweeper_solver.gd` | 9374 B |
| `src/generation/board_generator.gd` | 1781 B |
| `src/world/board_view.gd` | 5174 B |
| `src/world/game.gd` | 9608 B |
| `src/world/game.tscn` | 544 B |
| `src/ui/hud.gd` | 2128 B |
| `tests/reference/minesweeper_reference.py` | 14842 B |
| `tests/reference/test_minesweeper_reference.py` | 9684 B |
| `tools/validate_fase1.py` | 7126 B |
| `project.godot` | 6241 B |
| `README.md` | 2938 B |

Además: READMEs de contrato actualizados en `src/core`, `src/grid`, `src/minesweeper`, `src/generation`, `src/world`, `src/ui` y `tests/`. La lógica pura no depende de escenas ni de aleatoriedad global (verificado por el validador); la presentación lee estado y emite intenciones.

## Funcionalidades operativas

Partida de buscaminas completa de principio a fin sobre la lógica probada: primer clic seguro con apertura en cascada, deducción sin adivinar garantizada por construcción, marcado, contador, victoria/derrota, reinicio con semilla nueva visible en HUD, cambio de dificultad, cámara y zoom, modo bandera y pausa. La escena y los controles están escritos para Godot 4 pero **no ejecutados en motor** (ver limitaciones).

## Pruebas ejecutadas y resultados reales

Estrategia obligatoria sin Godot: implementación espejo en Python (`tests/reference/minesweeper_reference.py`) con los mismos algoritmos y constantes que el GDScript, y suite unittest ejecutada de verdad. Cobertura: RNG determinista, números en tableros conocidos y esquinas/bordes, invariante numérico en 50 tableros, flood fill exacto y respeto a banderas, primera casilla con número 0 en **1 000 semillas** (y en esquina en 100), reproducibilidad por semilla, semillas distintas = tableros distintos, conteo exacto de peligros en los tres tamaños, resolubilidad reverificada de forma independiente, rechazo de tablero de adivinanza, marcado no revela, contador, derrota, victoria, tablero mínimo 9×9, tablero grande 64×48 y casillas bloqueadas excluidas.

Medición de generación (30 semillas por tamaño, primer clic al centro, Python): 24×18 promedio 1.2 intentos, máximo 2, 0.15 s total; 40×30 promedio 2.5, máximo 8, 0.76 s; 64×48 promedio 10.4, máximo 35, 7.53 s (≈0.25 s por tablero). En GDScript el coste puede variar; en Grande el primer clic puede tardar un instante perceptible mientras genera y verifica.

Salida completa de `python3 -m unittest discover -s tests/reference -v`:

```text
test_flood_exact_zone_and_border (test_minesweeper_reference.TestFloodFill.test_flood_exact_zone_and_border) ... ok
test_flood_respects_flags (test_minesweeper_reference.TestFloodFill.test_flood_respects_flags) ... ok
test_flood_stops_at_numbers (test_minesweeper_reference.TestFloodFill.test_flood_stops_at_numbers) ... ok
test_blocked_cells_excluded (test_minesweeper_reference.TestGameRules.test_blocked_cells_excluded) ... ok
test_danger_counter (test_minesweeper_reference.TestGameRules.test_danger_counter) ... ok
test_defeat_on_danger (test_minesweeper_reference.TestGameRules.test_defeat_on_danger) ... ok
test_flag_does_not_reveal (test_minesweeper_reference.TestGameRules.test_flag_does_not_reveal) ... ok
test_large_board_no_errors (test_minesweeper_reference.TestGameRules.test_large_board_no_errors) ... ok
test_minimum_board (test_minesweeper_reference.TestGameRules.test_minimum_board) ... ok
test_reveal_revealed_cell_is_noop (test_minesweeper_reference.TestGameRules.test_reveal_revealed_cell_is_noop) ... ok
test_victory_revealing_all_safe (test_minesweeper_reference.TestGameRules.test_victory_revealing_all_safe) ... ok
test_different_seeds_different_boards (test_minesweeper_reference.TestGeneration.test_different_seeds_different_boards) ... ok
test_exact_danger_count (test_minesweeper_reference.TestGeneration.test_exact_danger_count) ... ok
test_first_cell_always_zero_many_seeds (test_minesweeper_reference.TestGeneration.test_first_cell_always_zero_many_seeds) ... ok
test_first_cell_corner_safe (test_minesweeper_reference.TestGeneration.test_first_cell_corner_safe) ... ok
test_generated_boards_are_solvable (test_minesweeper_reference.TestGeneration.test_generated_boards_are_solvable) ... ok
test_generation_attempts_reported (test_minesweeper_reference.TestGeneration.test_generation_attempts_reported) ... ok
test_same_seed_same_board (test_minesweeper_reference.TestGeneration.test_same_seed_same_board) ... ok
test_solver_rejects_guess_board (test_minesweeper_reference.TestGeneration.test_solver_rejects_guess_board) ... ok
test_corner_and_edge_counts (test_minesweeper_reference.TestNumbers.test_corner_and_edge_counts) ... ok
test_known_board_numbers (test_minesweeper_reference.TestNumbers.test_known_board_numbers) ... ok
test_number_invariant_random_boards (test_minesweeper_reference.TestNumbers.test_number_invariant_random_boards) ... ok
test_different_seeds_different_sequence (test_minesweeper_reference.TestSeededRng.test_different_seeds_different_sequence) ... ok
test_randbelow_bounds (test_minesweeper_reference.TestSeededRng.test_randbelow_bounds) ... ok
test_same_seed_same_sequence (test_minesweeper_reference.TestSeededRng.test_same_seed_same_sequence) ... ok
test_seed_zero_is_usable (test_minesweeper_reference.TestSeededRng.test_seed_zero_is_usable) ... ok

----------------------------------------------------------------------
Ran 26 tests in 6.829s

OK
```

Salida completa de `python3 tools/validate_fase1.py`:

```text
Validando Fase 1 en: /home/hatch/workspace/mines-and-kingdoms
[OK ] src/core/README.md presente y con contenido
[OK ] src/world/README.md presente y con contenido
[OK ] src/grid/README.md presente y con contenido
[OK ] src/minesweeper/README.md presente y con contenido
[OK ] src/exploration/README.md presente y con contenido
[OK ] src/workers/README.md presente y con contenido
[OK ] src/buildings/README.md presente y con contenido
[OK ] src/economy/README.md presente y con contenido
[OK ] src/military/README.md presente y con contenido
[OK ] src/combat/README.md presente y con contenido
[OK ] src/enemies/README.md presente y con contenido
[OK ] src/bosses/README.md presente y con contenido
[OK ] src/dungeons/README.md presente y con contenido
[OK ] src/progression/README.md presente y con contenido
[OK ] src/cards/README.md presente y con contenido
[OK ] src/relics/README.md presente y con contenido
[OK ] src/ui/README.md presente y con contenido
[OK ] src/audio/README.md presente y con contenido
[OK ] src/save_system/README.md presente y con contenido
[OK ] src/generation/README.md presente y con contenido
[OK ] docs/00-vision-y-alcance.md presente y no vacío
[OK ] docs/01-diseno-juego.md presente y no vacío
[OK ] docs/02-arquitectura.md presente y no vacío
[OK ] docs/03-plan-de-pruebas.md presente y no vacío
[OK ] docs/04-fases-y-entregables.md presente y no vacío
[OK ] docs/05-direccion-artistica.md presente y no vacío
[OK ] docs/06-validacion-fase0.md presente y no vacío
[OK ] project.godot existe
[OK ] project.godot registra run/main_scene
[OK ] escena principal src/world/game.tscn existe
[OK ] autoload EventBus registrado
[OK ] autoload GameState registrado
[OK ] acción de entrada reveal_tile definida
[OK ] acción de entrada flag_tile definida
[OK ] acción de entrada camera_left definida
[OK ] acción de entrada camera_right definida
[OK ] acción de entrada camera_up definida
[OK ] acción de entrada camera_down definida
[OK ] acción de entrada zoom_in definida
[OK ] acción de entrada zoom_out definida
[OK ] acción de entrada pause_game definida
[OK ] src/core/event_bus.gd presente y con contenido
[OK ] src/core/game_state.gd presente y con contenido
[OK ] src/core/seeded_rng.gd presente y con contenido
[OK ] src/grid/grid_data.gd presente y con contenido
[OK ] src/minesweeper/minesweeper_game.gd presente y con contenido
[OK ] src/minesweeper/minesweeper_solver.gd presente y con contenido
[OK ] src/generation/board_generator.gd presente y con contenido
[OK ] src/world/board_view.gd presente y con contenido
[OK ] src/world/game.gd presente y con contenido
[OK ] src/ui/hud.gd presente y con contenido
[OK ] class_name únicos (7 clases)
[OK ] src/core/seeded_rng.gd sin aleatoriedad global
[OK ] src/core/seeded_rng.gd sin dependencia de nodos de presentación
[OK ] src/grid/grid_data.gd sin aleatoriedad global
[OK ] src/grid/grid_data.gd sin dependencia de nodos de presentación
[OK ] src/minesweeper/minesweeper_game.gd sin aleatoriedad global
[OK ] src/minesweeper/minesweeper_game.gd sin dependencia de nodos de presentación
[OK ] src/minesweeper/minesweeper_solver.gd sin aleatoriedad global
[OK ] src/minesweeper/minesweeper_solver.gd sin dependencia de nodos de presentación
[OK ] src/generation/board_generator.gd sin aleatoriedad global
[OK ] src/generation/board_generator.gd sin dependencia de nodos de presentación
[OK ] constante de algoritmo espejada: << 13
[OK ] constante de algoritmo espejada: >> 17
[OK ] constante de algoritmo espejada: << 5
[OK ] constante de algoritmo espejada: 0x9E3779B9
[OK ] constante de algoritmo espejada: 0xFFFFFFFF
[OK ] referencia res://src/core/event_bus.gd existe en disco
[OK ] referencia res://src/core/game_state.gd existe en disco
[OK ] referencia res://src/ui/hud.gd existe en disco
[OK ] referencia res://src/world/board_view.gd existe en disco
[OK ] referencia res://src/world/game.gd existe en disco
[OK ] referencia res://src/world/game.tscn existe en disco

Ejecutando suite de referencia Python...
----------------------------------------------------------------------
Ran 26 tests in 6.966s

OK
[OK ] suite tests/reference pasa (unittest)

Comprobaciones: 74 · Fallos: 0
RESULTADO: OK — Fase 1 estructuralmente válida y algoritmos probados en referencia Python
Limitación: sin Godot instalado no se validó importación, parseo/ejecución GDScript en motor, escena en ejecución ni exportación.
```

## Errores encontrados y corregidos

1. **Doble descuento en la propagación del solver** (referencia Python, detectado al medir generación: ningún tablero resolvía): al activar restricciones durante el flood fill, los cambios en cola volvían a descontar vecinos ya excluidos. Corregido recalculando cada restricción desde sus 8 vecinos en vez de decrementar a ciegas; el mismo arreglo está en el GDScript espejo.
2. **Solver demasiado lento en 64×48** en el primer prototipo (reconstruía restricciones y pares de subconjunto en cada paso). Corregido con propagación por cola y subconjuntos solo al atascarse, más vecindad cacheada en `GridData`: de ~1.2 s a ~0.25 s promedio por tablero grande en Python.
3. **Cast de enum dudoso** en `GridData.state()` (`as TileState`), sustituido por `TileState.values()[...]` antes de cualquier ejecución en motor.
4. `tools/validate_fase0.py` quedó histórico: exigía que todo `.gd` fuera esqueleto de Fase 0, lo cual ya no aplica. Lo sustituye `tools/validate_fase1.py`; el documento de Fase 0 conserva su salida original.

## Limitaciones pendientes (honestas)

- **Sin Godot en la máquina:** el GDScript no se parseó ni ejecutó en motor, la escena principal no se corrió, y no se probaron controles, cámara, HUD ni táctil en ejecución real. Las pruebas validan los algoritmos vía espejo Python y la estructura/configuración vía validador; la primera apertura en Godot 4 puede revelar errores de sintaxis o de API que aquí no se pudieron detectar.
- Arte provisional por código, sin pixel art, animaciones ni audio (Fases 6/8). Sin guardado (Fase 7). Sin biomas, recursos, trabajadores, edificios, economía, combate, mazmorras ni cartas (Fases 2-5).
- La generación en Grande puede tardar un instante en el primer clic; si en motor resultara lenta, la mitigación prevista es generar en hilo o precargar, a medir con Godot instalado.
- `export_presets.cfg` sigue sin probarse.

## Instrucciones para ejecutar

1. Instala Godot 4.x estable desde godotengine.org.
2. Importa `project.godot` de esta carpeta en el gestor de proyectos.
3. Pulsa Ejecutar (F5): abre el tablero jugable. Clic izquierdo revelar, clic derecho marcar, arrastrar o WASD/flechas cámara, rueda zoom, Espacio/Esc pausa. Táctil: toque revelar, toque largo marcar, arrastre cámara, pinch zoom, o activa Modo bandera en el HUD.
4. Pruebas sin motor: `python3 -m unittest discover -s tests/reference -v` y `python3 tools/validate_fase1.py`.

## Qué sigue (sin implementar)

Fase 2 — Mundo y exploración: terrenos y biomas, niebla de guerra, recursos en el mapa y generación procedural completa con validaciones, sobre este núcleo. No se avanza hasta aprobar esta entrega.
