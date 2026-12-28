#!/usr/bin/env python3
"""Validación estructural de la Fase 0 de MINES & KINGDOMS.

Comprueba, solo con la biblioteca estándar de Python:
  1. Estructura completa de módulos src/ y assets/.
  2. README de contrato presente y no vacío en cada módulo.
  3. Documentos docs/00..05 presentes y no vacíos.
  4. project.godot parseable (formato INI de Godot) con claves esperadas.
  5. export_presets.cfg presente con los 4 presets objetivo.
  6. Sin referencias res:// a archivos inexistentes en la configuración.
  7. README raíz y .gitignore presentes.

NO valida importación en Godot ni parseo de GDScript en motor:
en esta máquina no hay binario de Godot instalado (limitación documentada).

Uso:  python3 tools/validate_fase0.py
Sale con código 0 si todo pasa, 1 si algo falla.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

MODULES = [
    "core", "world", "grid", "minesweeper", "exploration", "workers",
    "buildings", "economy", "military", "combat", "enemies", "bosses",
    "dungeons", "progression", "cards", "relics", "ui", "audio",
    "save_system", "generation",
]
ASSET_DIRS = ["sprites", "tiles", "audio", "fonts", "ui"]
DOCS = [
    "00-vision-y-alcance.md", "01-diseno-juego.md", "02-arquitectura.md",
    "03-plan-de-pruebas.md", "04-fases-y-entregables.md",
    "05-direccion-artistica.md",
]
EXPECTED_PROJECT_KEYS = [
    ("application", "config/name"),
    ("display", "window/size/viewport_width"),
    ("display", "window/size/viewport_height"),
    ("display", "window/stretch/mode"),
    ("rendering", "renderer/rendering_method"),
    ("input", "reveal_tile"),
    ("input", "flag_tile"),
    ("input", "pause_game"),
    ("autoload", "EventBus"),
]
EXPECTED_PRESETS = ["Windows Desktop", "Linux", "macOS", "Android"]

failures: list[str] = []
checks = 0


def check(ok: bool, label: str) -> None:
    global checks
    checks += 1
    print(f"[{'OK ' if ok else 'FAIL'}] {label}")
    if not ok:
        failures.append(label)


def parse_godot_ini(path: Path) -> dict[str, dict[str, str]]:
    """Parser mínimo del formato de project.godot / export_presets.cfg.

    Las secciones van entre corchetes; las claves son clave=valor y los
    valores pueden ocupar varias líneas (diccionarios de input). Solo se
    registran claves cuya asignación empieza al principio de línea.
    """
    sections: dict[str, dict[str, str]] = {}
    current = ""
    sections[current] = {}
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith(";"):
            continue
        m = re.match(r"^\[(.+)\]$", line)
        if m:
            current = m.group(1)
            sections.setdefault(current, {})
            continue
        m = re.match(r"^([A-Za-z0-9_/\-\.]+)=(.*)$", line)
        if m:
            sections[current][m.group(1)] = m.group(2)
    return sections


def main() -> int:
    print(f"Validando Fase 0 en: {ROOT}")

    for mod in MODULES:
        d = ROOT / "src" / mod
        check(d.is_dir(), f"módulo src/{mod} existe")
        readme = d / "README.md"
        check(readme.is_file() and readme.stat().st_size > 200,
              f"src/{mod}/README.md presente y con contenido")

    for sub in ASSET_DIRS:
        check((ROOT / "assets" / sub).is_dir(), f"assets/{sub} existe")

    check((ROOT / "tests").is_dir(), "tests/ existe")
    check((ROOT / "tests" / "README.md").is_file(), "tests/README.md existe")
    check((ROOT / "tools").is_dir(), "tools/ existe")

    for doc in DOCS:
        p = ROOT / "docs" / doc
        check(p.is_file() and p.stat().st_size > 1000,
              f"docs/{doc} presente y no vacío")

    for name in ["README.md", ".gitignore"]:
        p = ROOT / name
        check(p.is_file() and p.stat().st_size > 0, f"{name} presente")

    project = ROOT / "project.godot"
    check(project.is_file(), "project.godot existe")
    config_text = ""
    if project.is_file():
        config_text = project.read_text(encoding="utf-8")
        parsed = parse_godot_ini(project)
        check(parsed.get("", {}).get("config_version") == "5",
              "project.godot config_version=5 (Godot 4)")
        for section, key in EXPECTED_PROJECT_KEYS:
            check(key in parsed.get(section, {}),
                  f"project.godot [{section}] {key}")

    presets = ROOT / "export_presets.cfg"
    check(presets.is_file(), "export_presets.cfg existe")
    if presets.is_file():
        config_text += presets.read_text(encoding="utf-8")
        parsed = parse_godot_ini(presets)
        platforms = [v.get("platform", "").strip('"')
                     for k, v in parsed.items()
                     if re.fullmatch(r"preset\.\d+", k)]
        for expected in EXPECTED_PRESETS:
            check(expected in platforms,
                  f"export_presets.cfg preset {expected}")

    refs = sorted(set(re.findall(r"res://([A-Za-z0-9_/\-\.]+)", config_text)))
    for ref in refs:
        check((ROOT / ref).exists(), f"referencia res://{ref} existe en disco")

    gd_files = sorted(ROOT.rglob("*.gd"))
    for gd in gd_files:
        rel = gd.relative_to(ROOT)
        text = gd.read_text(encoding="utf-8")
        check("ESQUELETO DE FASE 0" in text,
              f"{rel} marcado como esqueleto de Fase 0")

    print()
    print(f"Comprobaciones: {checks} · Fallos: {len(failures)}")
    if failures:
        print("RESULTADO: FALLO")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("RESULTADO: OK — estructura y configuración de Fase 0 válidas")
    print("Limitación: sin Godot instalado no se validó importación del "
          "proyecto, parseo GDScript en motor ni exportación.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
