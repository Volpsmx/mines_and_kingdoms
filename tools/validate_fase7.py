#!/usr/bin/env python3
"""Validación de la Fase 7 de MINES & KINGDOMS (guardado,
optimización y compatibilidad) sobre Fases 0-6.

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos (incluido
     docs/18-validacion-fase7.md).
  2. Archivos .gd presentes (incluidos save_codec/save_manager),
     class_name únicos.
  3. Constantes de guardado espejadas GDScript <-> espejo Python
     (formato, versión, ranuras, periodo/eventos de autosave) y
     lista blanca de clases serializables presente en ambos lados.
  4. Integración UI/flujo: panel de ranuras con confirmación,
     Continuar conectado al autoguardado, autosave por periodo y
     eventos, pausa al perder foco, guardado al cerrar,
     accesibilidad (escala de UI, contraste de números).
  5. Optimización: fondos/emblema WebP ligeros, iconos de app,
     exclusiones de exportación, caché de puertas y A* en línea.
  6. Presets de exportación de las 4 plataformas con paquete,
     versión e iconos Android.
  7. Toda referencia res:// en código/config existe en disco.
  8. La suite de la referencia Python pasa de verdad
     (subprocess): 246 de Fases 1-6 + 10 de guardado = 256,
     incluida la ida y vuelta exacta en 3 tamaños y mazmorra.

NO valida importación en Godot, FileAccess real en motor,
rendimiento en dispositivo ni exports: en esta máquina no hay
Godot instalado (limitación en docs/18-validacion-fase7.md).

Uso:  python3 tools/validate_fase7.py
Sale con código 0 si todo pasa, 1 si algo falla.
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tests" / "reference"))

MODULES = [
    "core", "world", "grid", "minesweeper", "exploration", "workers",
    "buildings", "economy", "military", "combat", "enemies", "bosses",
    "dungeons", "progression", "cards", "relics", "ui", "audio",
    "save_system", "generation",
]
DOCS = [
    "00-vision-y-alcance.md", "01-diseno-juego.md", "02-arquitectura.md",
    "03-plan-de-pruebas.md", "04-fases-y-entregables.md",
    "05-direccion-artistica.md", "06-validacion-fase0.md",
    "07-validacion-fase1.md", "08-validacion-fase2.md",
    "09-validacion-fase3.md", "10-sprites.md",
    "11-integracion-sprites.md", "12-validacion-fase4.md",
    "13-sprites-fase4.md", "14-validacion-fase5.md",
    "15-sprites-fase5.md", "16-validacion-fase6.md",
    "17-arte-audio-fase6.md", "18-validacion-fase7.md",
]

CHECKS = 0
FAILURES = []


def check(condition, message):
    global CHECKS
    CHECKS += 1
    if not condition:
        FAILURES.append(message)


def read(rel):
    path = ROOT / rel
    return path.read_text(encoding="utf-8") if path.exists() else ""


def main():
    # 1. Estructura y documentos.
    for module in MODULES:
        check((ROOT / "src" / module / "README.md").exists(),
              f"falta contrato src/{module}/README.md")
    for doc in DOCS:
        check((ROOT / "docs" / doc).exists(), f"falta docs/{doc}")
    check((ROOT / "README.md").exists(), "falta README raíz")
    check("Fase 7" in read("README.md"), "README raíz sin Fase 7")

    # 2. Archivos GDScript y class_name únicos.
    gd_files = sorted((ROOT / "src").rglob("*.gd"))
    check(len(gd_files) == 52,
          f"se esperaban 52 .gd, hay {len(gd_files)}")
    for rel in ("src/save_system/save_codec.gd",
                "src/save_system/save_manager.gd"):
        check((ROOT / rel).exists(), f"falta {rel}")
    class_names = {}
    for path in gd_files:
        text = path.read_text(encoding="utf-8")
        for name in re.findall(r"^class_name (\w+)", text, re.M):
            check(name not in class_names,
                  f"class_name duplicado {name}")
            class_names[name] = path

    # 3. Constantes de guardado espejadas.
    import save_reference as save_ref
    codec = read("src/save_system/save_codec.gd")
    manager = read("src/save_system/save_manager.gd")
    check(f'"{save_ref.SAVE_FORMAT}"' in codec,
          "SAVE_FORMAT no espejado en save_codec.gd")
    check(re.search(rf"SAVE_VERSION: int = {save_ref.SAVE_VERSION}\b",
                    codec) is not None,
          "SAVE_VERSION no espejado")
    check(re.search(rf"SLOT_COUNT: int = {save_ref.SLOT_COUNT}\b",
                    codec) is not None,
          "SLOT_COUNT no espejado")
    check(re.search(
        rf"AUTOSAVE_PERIOD_TICKS: int = "
        rf"{save_ref.AUTOSAVE_PERIOD_TICKS}\b", codec) is not None,
        "AUTOSAVE_PERIOD_TICKS no espejado")
    for kind in save_ref.AUTOSAVE_EVENT_KINDS:
        check(f'&"{kind}"' in codec,
              f"evento de autosave {kind} no espejado")
    for reason in ("corrupt_json", "unknown_format", "version_future",
                   "version_unsupported", "invalid_structure",
                   "checksum_mismatch", "unknown_class",
                   "invalid_reference", "slot_empty", "invalid_slot"):
        check(f'&"{reason}"' in codec or f'&"{reason}"' in manager,
              f"motivo de rechazo {reason} ausente en GDScript")
    # Lista blanca: cada clase canónica existe como class_name o
    # como clave del códec GDScript.
    for canonical in save_ref.CLASSES:
        check(canonical in class_names or f'"{canonical}"' in codec,
              f"clase serializable {canonical} sin contraparte GD")
        check(f'"{canonical}"' in codec,
              f"clase {canonical} fuera de la lista blanca GD")
    check("sha256" in codec.lower() or "HashingContext" in codec,
          "checksum SHA-256 ausente en save_codec.gd")
    check(".bak" in manager and ".tmp" in manager,
          "escritura atómica tmp/bak ausente en save_manager.gd")
    check("user://saves" in manager,
          "directorio de guardados user://saves ausente")

    # 4. Integración UI/flujo y accesibilidad.
    screens = read("src/ui/screens.gd")
    game = read("src/world/game.gd")
    game_state = read("src/core/game_state.gd")
    board_view = read("src/world/board_view.gd")
    for needle in ("show_save_panel", "save_slot_requested",
                   "load_slot_requested", "delete_slot_requested",
                   "¿Seguro? Sobrescribir", "¿Seguro? Borrar",
                   "Cargar partida", "Guardar / cargar",
                   "Autoguardado", "ui_scale_option",
                   "high_contrast_numbers"):
        check(needle in screens, f"screens.gd sin {needle!r}")
    for needle in ("_on_load_slot_requested", "_adopt_loaded_sim",
                   "_maybe_autosave", "_autosave_now",
                   "has_autosave", "NOTIFICATION_APPLICATION_FOCUS_OUT",
                   "NOTIFICATION_WM_CLOSE_REQUEST",
                   "auto_accept_quit = false",
                   "content_scale_factor"):
        check(needle in game, f"game.gd sin {needle!r}")
    for kind in save_ref.AUTOSAVE_EVENT_KINDS:
        check(f'&"{kind}"' in game,
              f"game.gd no pide autosave en {kind}")
    check("UI_SCALE_OPTIONS" in game_state
          and "high_contrast_numbers" in game_state
          and '"accessibility"' in game_state,
          "accesibilidad no persistida en GameState")
    check("high_contrast_numbers" in board_view,
          "contraste alto de números ausente en board_view.gd")

    # 5. Optimización de activos y sim.
    for name, max_bytes in (
            ("fondo_menu_principal.webp", 600_000),
            ("fondo_victoria.webp", 600_000),
            ("fondo_derrota.webp", 600_000),
            ("emblema_mines_and_kingdoms.webp", 400_000)):
        path = ROOT / "assets" / "ui" / name
        check(path.exists(), f"falta assets/ui/{name}")
        if path.exists():
            check(path.stat().st_size < max_bytes,
                  f"{name} demasiado pesado: {path.stat().st_size}")
    for name in ("icono_app_512.png", "icono_app_192.png",
                 "icono_app_adaptive_432.png"):
        check((ROOT / "assets" / "ui" / name).exists(),
              f"falta icono {name}")
    sim = read("src/world/settlement_sim.gd")
    check("_gate_cells_cache" in sim and "_gate_cells_dirty" in sim,
          "caché de puertas ausente en settlement_sim.gd")
    pathfinder = read("src/workers/pathfinder.gd")
    check("goal_xs" in pathfinder and "dist.fill(-1)" in pathfinder,
          "A* optimizado ausente en pathfinder.gd")

    # 6. Presets de exportación.
    presets = read("export_presets.cfg")
    for platform in ("Windows Desktop", "Linux", "macOS", "Android"):
        check(f'platform="{platform}"' in presets,
              f"preset {platform} ausente")
    check("com.moontauk.minesandkingdoms" in presets,
          "paquete Android ausente")
    check('version/name="0.7.0"' in presets,
          "versión Android 0.7.0 ausente")
    check("assets/sprites/originales/*" in presets,
          "exclude_filter de originales ausente")
    check("icono_app_192.png" in presets,
          "icono launcher Android ausente en presets")
    project = read("project.godot")
    check("Fase 7" in project, "project.godot sin Fase 7")
    check("icono_app_512.png" in project,
          "config/icon ausente en project.godot")
    check('window/handheld/orientation="landscape"' in project,
          "orientación landscape ausente")
    check("emulate_mouse_from_touch=false" in project
          and "emulate_touch_from_mouse=false" in project,
          "emulación ratón/táctil debe seguir desactivada")

    # 7. Referencias res:// existentes.
    refs = set()
    for path in gd_files:
        refs.update(re.findall(r'res://[\w./*-]+',
                               path.read_text(encoding="utf-8")))
    refs.update(re.findall(r'res://[\w./*-]+', project))
    refs.update(re.findall(r'res://[\w./*-]+', presets))
    for ref in sorted(refs):
        rel = ref[len("res://"):]
        if "*" in rel or rel.endswith("/"):
            continue
        check((ROOT / rel).exists(), f"referencia rota {ref}")

    # 8. Suite Python completa (ida y vuelta incluida).
    proc = subprocess.run(
        [sys.executable, "-m", "unittest", "discover",
         "-s", "tests/reference", "-p", "test_*.py"],
        cwd=ROOT, capture_output=True, text=True)
    output = proc.stdout + proc.stderr
    match = re.search(r"Ran (\d+) tests", output)
    check(proc.returncode == 0,
          "suite Python falló:\n" + output[-2000:])
    check(match is not None and int(match.group(1)) == 256,
          f"suite Python: {match.group(1) if match else '?'} "
          "pruebas, se esperaban 256")

    print(f"validate_fase7: {CHECKS} comprobaciones, "
          f"{len(FAILURES)} fallos")
    for failure in FAILURES:
        print("FALLO:", failure)
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
