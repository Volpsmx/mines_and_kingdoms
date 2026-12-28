# src/world — Mundo y mapa

Representa el mapa jugable y coordina la partida: terreno, niebla,
cámara, consulta de casillas y avance de la simulación por tick fijo.

## Archivos

- **`game.tscn` / `game.gd`**: escena principal. Generación, cámara
  exterior e interior, controles, construcción, selección, caza,
  órdenes militares, mazmorras, cartas, guardado y reenvío de señales
  a `EventBus`.
- **`board_view.gd`** (`BoardView`): dibuja el exterior y el interior
  de las mazmorras. Usa sprites si existen y, si no, dibujo por
  código. Nunca muestra entradas no descubiertas ni enemigos o
  trampas ocultos.
- **`settlement_sim.gd`** (`SettlementSim`): simulación sin nodos y
  determinista. Economía, edificios, trabajadores, fauna, ejército,
  combate, oleadas, jefe, expediciones, cartas, reliquias y
  progresión.

## Contrato

- **Expone:** `BoardView` (`cell_at_world`, `board_pixel_size`,
  `set_dungeon_entrances`, `set_dungeon_snapshot`, `refresh`),
  `SettlementSim` (órdenes del jugador y `tick()`) y la escena
  principal.
- **Escucha:** señales de `MinesweeperGame`, `DiscoveryRegistry` y
  `SettlementSim`.

## Rendimiento del tablero

- El terreno y los bordes de niebla se pintan en una textura (un
  `SubViewport` con un segundo `BoardView`). Encima se dibujan las
  entidades y los efectos.
- La textura solo se repinta cuando cambia la firma calculada en
  `_update_terrain_cache()`. **Si agregas algo que cambie el aspecto
  de una casilla, inclúyelo en la firma** o no se verá.
- La niebla y el terreno ya no se animan, y se pintan sin detalle
  fino.
- `refresh()` agrupa las peticiones de redibujo (unos 30 por segundo).

## Qué NO debe hacer

No decide reglas numéricas ni el contenido de las casillas; eso es de
`minesweeper` y `generation`. La vista solo lee estado y no muestra
contenido de casillas no descubiertas.

## Pruebas

La lógica tiene una copia en Python en `tests/reference/`. Las pruebas
corren sobre esa copia, no sobre este código.

## Pendiente

`game.gd` y `board_view.gd` imprimen líneas `LENTO ...` para medir
tiempos. Es temporal y hay que quitarlo antes de publicar.
