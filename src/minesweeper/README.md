# src/minesweeper — Núcleo buscaminas

**Estado:** Fase 1 implementada: `minesweeper_game.gd` (revelar/marcar/victoria/derrota) y `minesweeper_solver.gd` (números, flood fill, verificador de resolubilidad).

## Responsabilidad
Reglas matemáticas del buscaminas estratégico: conteo de peligros adyacentes, revelado, flood fill de zonas seguras, marcado, victoria/derrota y garantía de primera casilla segura.

## Contrato
Expone: `MinesweeperRules` (reveal, toggle_flag, is_victory, is_defeat) sobre datos de `grid`.
Emite: `tile_revealed`, `tile_flagged`, `board_won`, `board_lost` vía EventBus.

## Qué NO debe hacer
Nunca altera los números por edificios o unidades: los números siempre reflejan peligros reales adyacentes. Sin referencias a nodos visuales.
