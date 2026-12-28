# src/ui — Interfaz

**Estado:** Fase 6 implementada: `dark_theme.gd` y `screens.gd` con menú principal, nueva partida, opciones, créditos, pausa, victoria/derrota, banners y fades; HUD/minimapa pulidos. Base Fase 5: `hud.gd` con barra de recursos/población/ejército/reino, aviso de oleada, barra de vida de Vorath o del guardián visible, panel de construcción (12 edificios, puerta con requisito de muralla), entrenar trabajador, auto-asignación, panel de selección (edificio/reclutamiento, trabajador, criatura, unidades con nivel/XP y botones de orden exterior o interior, enemigo/jefe, entrada de mazmorra con botón Entrar solo si es válido, enemigo interior) e información de casilla exterior/interior; panel derecho colapsable con scroll y pestañas Cartas (mano, draft 1 de 3 con descarte si mano llena, robar, modificadores), Reliquias y Objetivos, en clave dark/grimdark; `minimap.gd` con lo descubierto, edificios, criaturas, unidades exteriores, enemigos/campamentos y entradas de mazmorra descubiertas, y rectángulo de cámara exterior. Pantallas completas en Fase 6. Detalle en `docs/16-validacion-fase6.md`.

## Responsabilidad
HUD, menús, pantallas (principal, nueva partida, dificultad, inventario, construcción, ejército, cartas, reliquias, mapa, configuración, pausa, victoria, derrota) y adaptación PC/Android.

## Contrato
Expone: escenas de UI que leen estado y emiten intenciones del jugador por señales; la escena principal las traduce a órdenes de `SettlementSim`.
Escucha: `resources_changed` y señales de la sim vía la escena principal.

## Qué NO debe hacer
La UI nunca muta el estado del juego directamente: emite intenciones y los sistemas deciden. Los paneles consumen sus clics y los controles no roban el foco a los atajos.

Fase 7: panel de guardar/cargar con ranuras, metadatos y confirmación de sobrescribir/borrar (`show_save_panel`/`refresh_save_panel`, señales `save_panel_requested`/`save_slot_requested`/`load_slot_requested`/`delete_slot_requested`); opciones de accesibilidad (escala de UI, contraste de números). Solo emite intenciones; game.gd habla con SaveManager.
