# src/core — Núcleo y arranque

**Estado:** Fase 6: `event_bus.gd` (señales), `game_state.gd` (sesión y preferencias persistentes en `user://settings.cfg`: volúmenes, velocidad, calidad, efectos y controles reasignables; no guardado de partida) y `seeded_rng.gd` (RNG determinista de partida).

## Responsabilidad
Punto de entrada del juego, registro de autoloads, bus de eventos global y utilidades transversales sin lógica de juego.

## Contrato
Expone: `EventBus` (autoload, solo señales), `GameState` (autoload, estado de sesión), constantes globales.
Emite/escucha: reenvía señales de dominio entre módulos; no contiene reglas de juego.

## Qué NO debe hacer
No debe contener reglas de buscaminas, economía ni combate. Ningún módulo de dominio depende de escenas de UI a través de core.

Fase 7: GameState persiste también accesibilidad (escala de UI 85/100/115/130 %, contraste alto de números) en `user://settings.cfg`; el guardado de partida es de `src/save_system/`, no de aquí.
