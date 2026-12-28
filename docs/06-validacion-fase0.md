# 06 — Validación de la Fase 0

**Fecha:** 2026-12-23 13:54 CST (America/Mexico_City)
**Comando ejecutado:** `python3 tools/validate_fase0.py` (desde la raíz del proyecto)
**Entorno:** Python 3.12.3. Sin binario de Godot en la máquina (`which godot godot4` vacío, verificado antes de empezar).

## Qué se validó
Estructura completa de los 20 módulos `src/` con su README de contrato, carpetas `assets/` (sprites, tiles, audio, fonts, ui), `tests/` y `tools/`, documentos `docs/00` a `docs/05` presentes y no vacíos, `project.godot` parseable con las claves esperadas (nombre, ventana 1280×720 con stretch, render GL Compatibility, acciones de entrada reveal/flag/pause, autoload EventBus), `export_presets.cfg` con los presets Windows/Linux/macOS/Android, y que toda referencia `res://` de la configuración apunta a un archivo existente.

## Salida completa

```
Validando Fase 0 en: /home/hatch/workspace/mines-and-kingdoms
[OK ] módulo src/core existe
[OK ] src/core/README.md presente y con contenido
[OK ] módulo src/world existe
[OK ] src/world/README.md presente y con contenido
[OK ] módulo src/grid existe
[OK ] src/grid/README.md presente y con contenido
[OK ] módulo src/minesweeper existe
[OK ] src/minesweeper/README.md presente y con contenido
[OK ] módulo src/exploration existe
[OK ] src/exploration/README.md presente y con contenido
[OK ] módulo src/workers existe
[OK ] src/workers/README.md presente y con contenido
[OK ] módulo src/buildings existe
[OK ] src/buildings/README.md presente y con contenido
[OK ] módulo src/economy existe
[OK ] src/economy/README.md presente y con contenido
[OK ] módulo src/military existe
[OK ] src/military/README.md presente y con contenido
[OK ] módulo src/combat existe
[OK ] src/combat/README.md presente y con contenido
[OK ] módulo src/enemies existe
[OK ] src/enemies/README.md presente y con contenido
[OK ] módulo src/bosses existe
[OK ] src/bosses/README.md presente y con contenido
[OK ] módulo src/dungeons existe
[OK ] src/dungeons/README.md presente y con contenido
[OK ] módulo src/progression existe
[OK ] src/progression/README.md presente y con contenido
[OK ] módulo src/cards existe
[OK ] src/cards/README.md presente y con contenido
[OK ] módulo src/relics existe
[OK ] src/relics/README.md presente y con contenido
[OK ] módulo src/ui existe
[OK ] src/ui/README.md presente y con contenido
[OK ] módulo src/audio existe
[OK ] src/audio/README.md presente y con contenido
[OK ] módulo src/save_system existe
[OK ] src/save_system/README.md presente y con contenido
[OK ] módulo src/generation existe
[OK ] src/generation/README.md presente y con contenido
[OK ] assets/sprites existe
[OK ] assets/tiles existe
[OK ] assets/audio existe
[OK ] assets/fonts existe
[OK ] assets/ui existe
[OK ] tests/ existe
[OK ] tests/README.md existe
[OK ] tools/ existe
[OK ] docs/00-vision-y-alcance.md presente y no vacío
[OK ] docs/01-diseno-juego.md presente y no vacío
[OK ] docs/02-arquitectura.md presente y no vacío
[OK ] docs/03-plan-de-pruebas.md presente y no vacío
[OK ] docs/04-fases-y-entregables.md presente y no vacío
[OK ] docs/05-direccion-artistica.md presente y no vacío
[OK ] README.md presente
[OK ] .gitignore presente
[OK ] project.godot existe
[OK ] project.godot config_version=5 (Godot 4)
[OK ] project.godot [application] config/name
[OK ] project.godot [display] window/size/viewport_width
[OK ] project.godot [display] window/size/viewport_height
[OK ] project.godot [display] window/stretch/mode
[OK ] project.godot [rendering] renderer/rendering_method
[OK ] project.godot [input] reveal_tile
[OK ] project.godot [input] flag_tile
[OK ] project.godot [input] pause_game
[OK ] project.godot [autoload] EventBus
[OK ] export_presets.cfg existe
[OK ] export_presets.cfg preset Windows Desktop
[OK ] export_presets.cfg preset Linux
[OK ] export_presets.cfg preset macOS
[OK ] export_presets.cfg preset Android
[OK ] referencia res://src/core/event_bus.gd existe en disco
[OK ] src/core/event_bus.gd marcado como esqueleto de Fase 0

Comprobaciones: 74 · Fallos: 0
RESULTADO: OK — estructura y configuración de Fase 0 válidas
Limitación: sin Godot instalado no se validó importación del proyecto, parseo GDScript en motor ni exportación.
```

**Código de salida:** 0. **Comprobaciones:** 74. **Fallos:** 0.

## Errores encontrados y corregidos durante la fase
- Una errata en `docs/01-diseno-juego.md` ("anticalabaza…") corregida a "anti-caballería y anti-bestias" antes de validar.
- La validación no encontró fallos estructurales ni de configuración; no hubo que corregir nada para que pasara.

## Limitaciones reales (lo que NO se validó)
Sin Godot instalado en esta máquina no se pudo validar, y queda pendiente en cuanto el motor esté disponible:
1. Importación del proyecto en el editor de Godot 4.
2. Parseo de `src/core/event_bus.gd` por el motor (es GDScript tipado escrito a mano y marcado como esqueleto; su sintaxis no fue verificada por Godot).
3. Que los presets de `export_presets.cfg` exporten de verdad (requieren plantillas de exportación, iconos y firma Android).
4. Escena principal: no existe todavía, por diseño de Fase 0; llega en la Fase 1.

Ninguna funcionalidad de gameplay existe aún y ninguna se afirma como implementada.
