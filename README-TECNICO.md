# MINES & KINGDOMS — README técnico (v1.0.1)

## Arquitectura

Godot 4.x, GDScript tipado, render 2D GL Compatibility, viewport
1280×720 con stretch `canvas_items`/`expand`, landscape en handheld.
Separación estricta lógica pura / presentación: las reglas viven en
clases sin nodos y la presentación (`src/world/board_view.gd`,
`src/ui/`) solo lee estado y envía órdenes.

- `src/` — 20 módulos, cada uno con su `README.md` de contrato:
  core (EventBus, GameState, RNG con semilla), world (simulación y
  vista), grid, minesweeper, exploration, generation (mundo
  procedural por semilla, resoluble por deducción), workers,
  buildings, economy (6 recursos), military, combat, enemies
  (fauna cazable + enemigos), bosses (Vorath, Vharok), dungeons,
  progression (campaña, tutorial, objetivos), cards (12), relics
  (8), ui, audio, save_system.
- Simulación por tick fijo determinista (10/s, todo entero) en
  `src/world/settlement_sim.gd`; misma semilla + mismas órdenes =
  mismo resultado.
- Guardado v3 JSON en `user://saves/` con checksum SHA-256,
  migración v1→v2→v3, escritura atómica con `.bak`, 3 ranuras +
  autoguardado y perfil de campaña aparte.
- Autoloads: `EventBus`, `GameState`, `AudioManager`.
- Arte: set de sprites dark/grimdark en `assets/sprites/`
  (manifiestos en `docs/10`, `13`, `15` y `17`), fondos UI WebP,
  fuentes Noto con licencia OFL 1.1 en `assets/fonts/`, 36 OGG
  originales en `assets/audio/`. Los originales de generación y
  hojas de contacto quedan en el proyecto pero fuera de los
  paquetes (ver `exclude_filter` en `export_presets.cfg`).

## Cómo probar (sin Godot)

La lógica tiene un espejo en Python (`tests/reference/`) que se
prueba de verdad con Python 3.12, sin dependencias:

```bash
python3 tools/validate_fase9.py          # todo (varios minutos)
python3 tools/validate_fase9.py --quick  # sin playthrough completo
python3 -m unittest discover -s tests/reference -p "test_*.py"
python3 tools/qa_playthrough.py   # campaña I->VI + partida libre
python3 tools/qa_fuzz.py          # invariantes + guardado ida/vuelta
python3 tools/qa_gdscript_audit.py
python3 tools/qa_assets_audit.py
```

Los validadores históricos por fase siguen en `tools/validate_fase*.py`.
Informes: `docs/20-validacion-fase9-entrega-final.md` y los
`docs/qa-fase9-*.md`.

## Cómo exportar (requisitos exactos)

Ninguna exportación se ha ejecutado todavía: en la máquina de
desarrollo no había Godot. Los presets de `export_presets.cfg`
(Windows, Linux, macOS, Android; versión 1.0.1, paquete
`com.moontauk.minesandkingdoms`) están revisados y excluyen el arte
no usado, incluidos los subdirectorios de originales.

Requisitos por plataforma:

- **Todas**: Godot 4.x estable y las plantillas de exportación de
  la **misma versión** (Editor → Gestionar plantillas de
  exportación). Primero importa el proyecto y verifica
  `docs/21-primera-apertura-godot.md`.
- **Windows**: plantilla Windows; salida
  `build/windows/MinesAndKingdoms.exe`. Sin firma, Windows
  SmartScreen avisará a los jugadores.
- **Linux**: plantilla Linux; salida
  `build/linux/MinesAndKingdoms.x86_64` (dar permiso de ejecución).
- **macOS**: plantilla macOS; salida `build/macos/MinesAndKingdoms.zip`.
  Para distribuir fuera de tu máquina necesitas cuenta Apple
  Developer, firma con Developer ID y notarización; sin eso,
  Gatekeeper bloqueará la app en otros Mac.
- **Android**: Android SDK + JDK 17 configurados en Godot
  (Editor → Ajustes → Exportar → Android), plantilla Android y un
  **keystore propio** para firmar el APK/AAB
  (`build/android/MinesAndKingdoms.apk`, arm64-v8a). Guarda el
  keystore: perderlo impide publicar actualizaciones en tiendas con
  la misma identidad. El icono adaptativo usa
  `assets/ui/icono_app_adaptive_432.png` como primer plano; el
  fondo adaptativo está vacío (revisar en la primera exportación).

Tras exportar, verifica en cada build: arranque al menú, partida
nueva, guardar/cargar, audio, y que el paquete no incluya
`assets/sprites/originales/` (el comodín `originales/*` debe
excluir también subdirectorios; si no, los patrones por
subdirectorio ya están añadidos en los presets).
