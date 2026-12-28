#!/usr/bin/env python3
"""Validación final de la Fase 9 de MINES & KINGDOMS (QA y entrega).

Corre TODO lo verificable sin Godot y sale 1 si algo falla:
  1. Estructura y documentos de entrega (README jugador/técnico,
     CHANGELOG, docs/20 y docs/21, informes QA).
  2. Versión coherente (la de project.godot) en presets y CHANGELOG.
  3. Auditoría GDScript completa (tools/qa_gdscript_audit.py).
  4. Auditoría de arte/audio/interfaz (tools/qa_assets_audit.py).
  5. Suite espejo Python completa (tests/reference/).
  6. Partidas completas simuladas: campaña I->VI + partida libre
     (tools/qa_playthrough.py).
  7. Fuzzing con invariantes y guardado ida y vuelta
     (tools/qa_fuzz.py; --quick para una pasada corta).

Uso: python3 tools/validate_fase9.py [--quick]
Sin --quick puede tardar varios minutos (playthrough + fuzzing).
NO valida ejecución en Godot ni exportaciones: no hay Godot en
esta máquina (ver docs/21-primera-apertura-godot.md).
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHECKS = 0
FAILURES = []


def check(condition, message):
    global CHECKS
    CHECKS += 1
    if not condition:
        FAILURES.append(message)
        print(f"  FALLO: {message}")


def read(rel):
    path = ROOT / rel
    return path.read_text(encoding="utf-8") if path.exists() else ""


def run(label, argv):
    print(f"== {label}: {' '.join(argv)}")
    result = subprocess.run(argv, cwd=ROOT, capture_output=True,
                            text=True)
    tail = (result.stdout + result.stderr).strip().splitlines()
    for line in tail[-6:]:
        print(f"   {line}")
    check(result.returncode == 0,
          f"{label} salió con código {result.returncode}")
    return result


def main():
    quick = "--quick" in sys.argv

    print("== Estructura y documentos de entrega")
    for rel in [
        "README.md", "README-TECNICO.md", "CHANGELOG.md",
        "docs/20-validacion-fase9-entrega-final.md",
        "docs/21-primera-apertura-godot.md",
        "docs/qa-fase9-playthrough.md",
        "docs/qa-fase9-gdscript.md",
        "docs/qa-fase9-arte-audio.md",
        "tools/qa_playthrough.py", "tools/qa_fuzz.py",
        "tools/qa_gdscript_audit.py", "tools/qa_assets_audit.py",
        "project.godot", "export_presets.cfg",
    ]:
        check((ROOT / rel).exists(), f"falta {rel}")

    project = read("project.godot")
    presets = read("export_presets.cfg")
    # La versión vigente manda project.godot (1.0.1 tras el arreglo
    # del menú); presets y CHANGELOG deben coincidir con ella.
    match = re.search(r'config/version="([^"]+)"', project)
    version = match.group(1) if match else ""
    print(f"== Versión {version} coherente")
    check(bool(version), "project.godot sin config/version")
    check(f'version/name="{version}"' in presets,
          f"preset Android sin version/name {version}")
    check(version in read("CHANGELOG.md"),
          f"CHANGELOG sin entrada {version}")
    for platform in ["Windows Desktop", "Linux", "macOS", "Android"]:
        check(f'platform="{platform}"' in presets,
              f"preset {platform} ausente")
    check(presets.count("exclude_filter=") == 4,
          "exclude_filter no está en los 4 presets")
    for pattern in ["originales/clave_clara_descartada/*",
                    "originales/fase8/*",
                    "originales/ui_fase6_png/*"]:
        check(presets.count(pattern) == 4,
              f"exclusión {pattern} no está en los 4 presets")

    run("Auditoría GDScript",
        [sys.executable, "tools/qa_gdscript_audit.py"])
    run("Auditoría arte/audio/interfaz",
        [sys.executable, "tools/qa_assets_audit.py"])
    run("Suite espejo Python",
        [sys.executable, "-m", "unittest", "discover",
         "-s", "tests/reference", "-p", "test_*.py"])
    if quick:
        run("Fuzzing (rápido)",
            [sys.executable, "tools/qa_fuzz.py", "--quick"])
        print("== Playthrough omitido por --quick "
              "(la validación completa lo incluye)")
    else:
        run("Partidas completas simuladas",
            [sys.executable, "tools/qa_playthrough.py"])
        run("Fuzzing con invariantes",
            [sys.executable, "tools/qa_fuzz.py"])

    print(f"\nchecks: {CHECKS}, fallos: {len(FAILURES)}")
    if FAILURES:
        print("RESULTADO: FALLO — Fase 9 no validada")
        return 1
    print("RESULTADO: OK — Fase 9 validada en todo lo verificable "
          "sin Godot; pendiente solo la verificación en motor "
          "(docs/21-primera-apertura-godot.md)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
