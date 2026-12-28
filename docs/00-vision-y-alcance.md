# 00 — Visión y alcance

**Proyecto:** MINES & KINGDOMS (nombre provisional)
**Fase actual:** 0 — Especificación y arquitectura. Este documento no describe funcionalidades implementadas; describe el producto objetivo.

## Visión

Un juego de estrategia en tiempo real pausable, en 2D pixel art cenital, donde el tablero es un buscaminas vivo: cada casilla oculta puede esconder recursos, enemigos, trampas, mazmorras o tesoros, y los números dicen la verdad sobre los peligros adyacentes. Sobre esa deducción se construye un reino: trabajadores que excavan y construyen, una economía de seis recursos, un ejército que defiende el asentamiento y expediciones a mazmorras, hasta enfrentar al dragón.

La referencia de género es WarSweeper: Orcos y Estrategia; se conserva la esencia jugable (buscaminas + construcción + ejército) y todo lo demás es original: identidad visual, personajes, nombres, interfaz, contenido y código. No se copia ningún recurso, nombre ni interfaz de la referencia.

## Pilares de diseño

1. **Los números dicen la verdad.** Cada número es exactamente la cantidad de peligros en las casillas adyacentes. Ningún sistema (edificios, unidades, reliquias) altera esa regla; pueden revelar, marcar o proteger, nunca mentir.
2. **Deducir es progresar.** Expandir el reino exige leer el tablero; la información es el recurso más valioso.
3. **Sistemas conectados.** Recursos, construcción, reclutamiento, cartas y reliquias se alimentan entre sí. Nada decorativo.
4. **Del campamento a la fortaleza.** Progresión visible: primer asentamiento → expansión → regiones nuevas → mazmorras → jefes → dragón.
5. **Justo y reproducible.** Mapas por semilla, primera casilla segura, sin configuraciones imposibles, objetivos alcanzables garantizados.

## Qué es y qué NO es

**Es:** un jugador; campaña por regiones más partidas generadas por semilla; PC (Windows, Linux, macOS) y Android; Godot 4, GDScript tipado; pixel art cenital original.

**No es:** multijugador; un clon visual o de contenido de la referencia; un juego de turnos puros (el mundo corre en tiempo real pausable, el revelado es por decisión del jugador); un prototipo con sistemas simulados.

## Plataformas y tecnología

- Motor: Godot 4 (versión estable al iniciar cada fase; se fija y se documenta en el README raíz).
- Lenguaje: GDScript con tipado estático obligatorio.
- Render: 2D, TileMapLayer para mapas, Resources para datos, Signals/EventBus para comunicación.
- Objetivo de rendimiento: escritorio modesto y Android de gama media a 60 FPS en mapas estándar (ver `02-arquitectura.md`).

## Criterios de "terminado" (producto)

El juego se considera terminado cuando, en una build exportada y probada:

- Se puede jugar una campaña completa y partidas por semilla de principio a fin.
- Buscaminas, trabajadores, construcción, economía, ejército, combate, enemigos, jefes, mazmorras, cartas, reliquias y generación procedural están integrados y funcionan entre sí.
- Guardar y cargar restaura la partida completa, con guardado automático y varios espacios.
- No hay botones sin función, recursos sin referencia ni errores críticos conocidos.
- Las pruebas de `03-plan-de-pruebas.md` pasan en PC y en al menos un dispositivo Android real.

## Alcance por fases

El desarrollo sigue las 10 fases (0 a 9) del prompt maestro; ver `04-fases-y-entregables.md`. Ninguna fase se declara terminada sin sus criterios de salida verificados.
