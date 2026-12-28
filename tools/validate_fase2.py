#!/usr/bin/env python3
"""Validación de la Fase 2 de MINES & KINGDOMS.

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos de Fases 0-2.
  2. Escena principal registrada en project.godot y existente.
  3. Archivos .gd de Fases 1-2 presentes, class_name únicos, sin
     aleatoriedad global en la lógica pura y constantes de algoritmo
     espejadas con la referencia Python (xorshift32, hash de ruido,
     umbrales de bioma y límites de generación).
  4. Toda referencia res:// en configuración, escenas y scripts existe.
  5. La suite de pruebas de la referencia Python pasa de verdad
     (subprocess: python3 -m unittest discover -s tests/reference).

NO valida importación en Godot, parseo/ejecución de GDScript en motor,
escena en ejecución ni exports: en esta máquina no hay Godot instalado
(limitación documentada en docs/08-validacion-fase2.md).

Uso:  python3 tools/validate_fase2.py
Sale con código 0 si todo pasa, 1 si algo falla.
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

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
]
EXPECTED_GD = [
    "src/core/event_bus.gd",
    "src/core/game_state.gd",
    "src/core/seeded_rng.gd",
    "src/grid/grid_data.gd",
    "src/minesweeper/minesweeper_game.gd",
    "src/minesweeper/minesweeper_solver.gd",
    "src/generation/board_generator.gd",
    "src/generation/value_noise.gd",
    "src/generation/world_data.gd",
    "src/generation/world_generator.gd",
    "src/generation/match_generator.gd",
    "src/exploration/discovery_registry.gd",
    "src/world/board_view.gd",
    "src/world/game.gd",
    "src/ui/hud.gd",
    "src/ui/minimap.gd",
]
PURE_LOGIC_DIRS = ["src/core", "src/grid", "src/minesweeper",
                   "src/generation", "src/exploration"]

failures: list[str] = []
checks = 0


def check(ok: bool, label: str) -> None:
    global checks
    checks += 1
    print(f"[{'OK ' if ok else 'FAIL'}] {label}")
    if not ok:
        failures.append(label)


def main() -> int:
    print(f"Validando Fase 2 en: {ROOT}")

    for mod in MODULES:
        readme = ROOT / "src" / mod / "README.md"
        check(readme.is_file() and readme.stat().st_size > 200,
              f"src/{mod}/README.md presente y con contenido")
    for doc in DOCS:
        p = ROOT / "docs" / doc
        check(p.is_file() and p.stat().st_size > 1000,
              f"docs/{doc} presente y no vacío")

    project = ROOT / "project.godot"
    project_text = project.read_text(encoding="utf-8") if project.is_file() else ""
    check(project.is_file(), "project.godot existe")
    main_scene = re.search(r'run/main_scene="res://([^"]+)"', project_text)
    check(main_scene is not None, "project.godot registra run/main_scene")
    if main_scene:
        scene_path = ROOT / main_scene.group(1)
        check(scene_path.is_file(),
              f"escena principal {main_scene.group(1)} existe")
    for autoload in ("EventBus", "GameState"):
        check(f'{autoload}="*res://' in project_text,
              f"autoload {autoload} registrado")
    for action in ("reveal_tile", "flag_tile", "camera_left",
                   "camera_right", "camera_up", "camera_down",
                   "zoom_in", "zoom_out", "pause_game"):
        check(f"\n{action}=" in project_text,
              f"acción de entrada {action} definida")

    for rel in EXPECTED_GD:
        p = ROOT / rel
        check(p.is_file() and p.stat().st_size > 200,
              f"{rel} presente y con contenido")

    # class_name únicos en todo el proyecto.
    class_names: dict[str, str] = {}
    duplicates: list[str] = []
    for gd in sorted(ROOT.rglob("*.gd")):
        m = re.search(r"^class_name\s+(\w+)", gd.read_text(encoding="utf-8"),
                      re.M)
        if m:
            name = m.group(1)
            if name in class_names:
                duplicates.append(name)
            class_names[name] = str(gd.relative_to(ROOT))
    check(not duplicates,
          f"class_name únicos ({len(class_names)} clases"
          + (f", duplicadas: {duplicates}" if duplicates else "") + ")")

    # Lógica pura sin aleatoriedad global ni nodos de presentación.
    for rel_dir in PURE_LOGIC_DIRS:
        for gd in sorted((ROOT / rel_dir).glob("*.gd")):
            if gd.name in ("event_bus.gd", "game_state.gd"):
                continue  # autoloads de sesión/eventos, no lógica pura
            text = gd.read_text(encoding="utf-8")
            rel = gd.relative_to(ROOT)
            check("randi(" not in text and "randf(" not in text
                  and "RandomNumberGenerator" not in text,
                  f"{rel} sin aleatoriedad global")
            check("extends Node" not in text and "extends Node2D" not in text
                  and "extends Control" not in text,
                  f"{rel} sin dependencia de nodos de presentación")

    # Constantes de algoritmo espejadas GDScript <-> referencia Python.
    rng_gd = (ROOT / "src/core/seeded_rng.gd").read_text(encoding="utf-8")
    ref_py = (ROOT / "tests/reference/minesweeper_reference.py").read_text(
        encoding="utf-8")
    for token in ("<< 13", ">> 17", "<< 5", "0x9E3779B9", "0xFFFFFFFF"):
        check(token in rng_gd and token in ref_py,
              f"constante de algoritmo espejada: {token}")
    world_gd = "".join(
        (ROOT / rel).read_text(encoding="utf-8")
        for rel in ("src/generation/value_noise.gd",
                    "src/generation/world_generator.gd",
                    "src/generation/match_generator.gd"))
    world_py = (ROOT / "tests/reference/world_reference.py").read_text(
        encoding="utf-8")
    for token in ("0x27D4EB2D", "0x165667B1", "0x85EBCA6B", "0xC2B2AE35",
                  "0x51AB3C9D", "0x77C2E1F5", "0.335", "0.845", "0.68",
                  "0.55", "0.40", "4242", "777", "9000"):
        check(token in world_gd and token in world_py,
              f"constante de mundo espejada: {token}")

    # Referencias res:// en configuración, escenas y scripts.
    refs: set[str] = set()
    for pattern in ("project.godot", "export_presets.cfg"):
        p = ROOT / pattern
        if p.is_file():
            refs.update(re.findall(r"res://([A-Za-z0-9_/\\-\\.]+)",
                                   p.read_text(encoding="utf-8")))
    for path in list(ROOT.rglob("*.tscn")) + list(ROOT.rglob("*.gd")):
        refs.update(re.findall(r"res://([A-Za-z0-9_/\\-\\.]+)",
                               path.read_text(encoding="utf-8")))
    for ref in sorted(refs):
        check((ROOT / ref).exists(), f"referencia res://{ref} existe en disco")

    # Suite Python de la referencia, ejecutada de verdad.
    print("\nEjecutando suite de referencia Python...")
    result = subprocess.run(
        [sys.executable, "-m", "unittest", "discover",
         "-s", "tests/reference"],
        cwd=ROOT, capture_output=True, text=True)
    tail = "\n".join((result.stdout + result.stderr).strip().splitlines()[-4:])
    print(tail)
    check(result.returncode == 0, "suite tests/reference pasa (unittest)")

    print()
    print(f"Comprobaciones: {checks} · Fallos: {len(failures)}")
    if failures:
        print("RESULTADO: FALLO")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("RESULTADO: OK — Fase 2 estructuralmente válida y algoritmos "
          "probados en referencia Python")
    print("Limitación: sin Godot instalado no se validó importación, "
          "parseo/ejecución GDScript en motor, escena en ejecución ni "
          "exportación.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
