# src/grid — Rejilla lógica

**Estado:** Fase 1 implementada: `grid_data.gd` (`GridData`, enums de estado/contenido, vecindad cacheada).

## Responsabilidad
Estructura de datos de la cuadrícula: coordenadas, vecindad (8 direcciones), estados de casilla y serialización del tablero.

## Contrato
Expone: `Grid` (ancho, alto, acceso por Vector2i, vecinos), enum `TileState` (oculta, descubierta, marcada, bloqueada, ocupada).
Sin dependencias de presentación.

## Qué NO debe hacer
No dibuja nada ni conoce sprites. No calcula números de peligro (eso es `minesweeper`).
