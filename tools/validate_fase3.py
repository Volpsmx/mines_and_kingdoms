#!/usr/bin/env python3
"""Validación de la Fase 3 de MINES & KINGDOMS.

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos de Fases 0-3.
  2. Escena principal registrada en project.godot y existente.
  3. Archivos .gd de Fases 1-3 presentes, class_name únicos, lógica pura
     sin aleatoriedad global ni nodos de presentación.
  4. Constantes de algoritmo y de Fase 3 espejadas GDScript <-> Python
     (xorshift32, hash de ruido, umbrales de bioma, tick/economía/
     trabajadores y catálogo de edificios: costes, obra, vida).
  5. Auditoría estática de presentación: paneles que consumen clics
     (MOUSE_FILTER_STOP), botones sin foco (FOCUS_NONE), emulación
     ratón/táctil desactivada, dibujante por tipo de edificio.
  6. Sprites dark integrados: los 61 PNG del manifiesto existen con
     firma PNG y dimensiones esperadas, BoardView los precarga con
     Y-sort y respaldo por código, HUD usa iconos, filtrado lineal.
  7. Toda referencia res:// en configuración, escenas y scripts existe.
  8. La suite de la referencia Python pasa de verdad (subprocess).

NO valida importación en Godot, parseo/ejecución de GDScript en motor,
escena en ejecución ni exports: en esta máquina no hay Godot instalado
(limitación documentada en docs/09-validacion-fase3.md).

Uso:  python3 tools/validate_fase3.py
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
    "09-validacion-fase3.md", "10-sprites.md",
    "11-integracion-sprites.md",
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
    "src/economy/resource_bank.gd",
    "src/buildings/building_catalog.gd",
    "src/buildings/building_instance.gd",
    "src/buildings/placement_validator.gd",
    "src/workers/pathfinder.gd",
    "src/workers/worker.gd",
    "src/workers/worker_task.gd",
    "src/workers/task_queue.gd",
    "src/enemies/fauna_catalog.gd",
    "src/enemies/creature.gd",
    "src/world/settlement_sim.gd",
    "src/world/board_view.gd",
    "src/world/game.gd",
    "src/ui/hud.gd",
    "src/ui/minimap.gd",
]
PURE_LOGIC_DIRS = ["src/core", "src/grid", "src/minesweeper",
                   "src/generation", "src/exploration", "src/economy",
                   "src/buildings", "src/workers", "src/enemies"]
PURE_LOGIC_FILES = ["src/world/settlement_sim.gd"]

failures: list[str] = []
checks = 0


def check(ok: bool, label: str) -> None:
    global checks
    checks += 1
    print(f"[{'OK ' if ok else 'FAIL'}] {label}")
    if not ok:
        failures.append(label)


def main() -> int:
    print(f"Validando Fase 3 en: {ROOT}")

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
    check("pointing/emulate_mouse_from_touch=false" in project_text
          and "pointing/emulate_touch_from_mouse=false" in project_text,
          "emulación ratón/táctil desactivada (sin doble disparo)")

    for rel in EXPECTED_GD:
        p = ROOT / rel
        check(p.is_file() and p.stat().st_size > 200,
              f"{rel} presente y con contenido")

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

    pure_files: list[Path] = []
    for rel_dir in PURE_LOGIC_DIRS:
        pure_files.extend(sorted((ROOT / rel_dir).glob("*.gd")))
    pure_files.extend(ROOT / rel for rel in PURE_LOGIC_FILES)
    for gd in pure_files:
        if gd.name in ("event_bus.gd", "game_state.gd"):
            continue
        text = gd.read_text(encoding="utf-8")
        rel = gd.relative_to(ROOT)
        check("randi(" not in text and "randf(" not in text
              and "RandomNumberGenerator" not in text,
              f"{rel} sin aleatoriedad global")
        check("extends Node" not in text and "extends Node2D" not in text
              and "extends Control" not in text
              and "extends CanvasLayer" not in text,
              f"{rel} sin dependencia de nodos de presentación")

    # Constantes espejadas GDScript <-> referencia Python.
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

    sim_gd = (ROOT / "src/world/settlement_sim.gd").read_text(
        encoding="utf-8")
    worker_gd = (ROOT / "src/workers/worker.gd").read_text(encoding="utf-8")
    catalog_gd = (ROOT / "src/buildings/building_catalog.gd").read_text(
        encoding="utf-8")
    settle_py = (ROOT / "tests/reference/settlement_reference.py").read_text(
        encoding="utf-8")
    fase3_tokens = [
        "TICKS_PER_SECOND", "BASE_CAPACITY", "FOOD_PERIOD_TICKS",
        "INITIAL_WORKERS", "TRAIN_TICKS", "GATHER_TICKS_PER_UNIT",
        "GATHER_TICKS_WITH_WORKSHOP", "BUILD_MAX_WORKERS",
        "GATHER_MAX_WORKERS", "REPAIR_MAX_WORKERS", "WORK_AT_SLOTS",
        "REPAIR_HP_PER_TICK", "REPAIR_WOOD_EVERY_TICKS",
        "MAX_BUILDING_LEVEL", "WATCHTOWER_RADIUS", "PRIORITY_PLAYER",
        "PRIORITY_AUTO_GATHER", "SPEED_MILLI", "CARRY_CAPACITY",
    ]
    gd_all = sim_gd + worker_gd + catalog_gd
    for token in fase3_tokens:
        check(token in gd_all and token in settle_py,
              f"constante de Fase 3 espejada: {token}")
    # Valores numéricos clave idénticos en ambos lados.
    for token in ("= 10", "= 200", "= 600", "= 100", "= 220", "= 25"):
        check(token in gd_all and token in settle_py,
              f"valor numérico de Fase 3 presente en ambos: {token}")
    # Catálogo: los 11 ids y costes/obra/vida de referencia.
    for building_id in ("command_center", "house", "warehouse", "farm",
                        "mine", "barracks", "defensive_tower", "wall",
                        "workshop", "smithy", "watchtower"):
        check(building_id in catalog_gd and building_id in settle_py,
              f"edificio en catálogo GDScript y espejo: {building_id}")
    for token in ("500", "300", "260", "240", "220", "180", "150",
                  "120", "100", "40"):
        check(token in catalog_gd and token in settle_py,
              f"número de catálogo presente en ambos: {token}")
    # Motivos de colocación exactos en ambos lados.
    validator_gd = (ROOT / "src/buildings/placement_validator.gd").read_text(
        encoding="utf-8")
    for reason in ("unknown_building", "not_buildable", "out_of_bounds",
                   "not_discovered", "not_revealed", "blocked_terrain",
                   "deposit_present", "occupied", "invalid_terrain",
                   "missing_prereq", "cannot_afford", "blocks_path"):
        check(reason in validator_gd and reason in settle_py,
              f"motivo de colocación espejado: {reason}")

    fauna_gd = (ROOT / "src/enemies/fauna_catalog.gd").read_text(
        encoding="utf-8")
    fauna_py = (ROOT / "tests/reference/fauna_reference.py").read_text(
        encoding="utf-8")
    for token in ("FAUNA_SPAWN_PERIOD_TICKS", "FAUNA_MAX_CREATURES",
                  "FAUNA_MIN_CAMP_DISTANCE", "HUNT_MAX_WORKERS",
                  "HUNT_DAMAGE", "HUNT_ATTACK_TICKS",
                  "CREATURE_ATTACK_TICKS", "WORKER_FLEE_HP",
                  "WORKER_REGEN_TICKS", "WANDER_RETARGET_TICKS",
                  "HUNT_ZONE_RADIUS", "0xFA07A", "brumol",
                  "barrocolmillos", "sombraulla", "cristaluna"):
        check(token in fauna_gd and token in fauna_py,
              f"constante/tipo de fauna espejado: {token}")

    # Auditoría estática de presentación/entrada.
    hud_gd = (ROOT / "src/ui/hud.gd").read_text(encoding="utf-8")
    minimap_gd = (ROOT / "src/ui/minimap.gd").read_text(encoding="utf-8")
    board_gd = (ROOT / "src/world/board_view.gd").read_text(encoding="utf-8")
    game_gd = (ROOT / "src/world/game.gd").read_text(encoding="utf-8")
    check("MOUSE_FILTER_STOP" in hud_gd,
          "HUD: paneles consumen clics (MOUSE_FILTER_STOP)")
    check("MOUSE_FILTER_STOP" in minimap_gd,
          "minimapa consume clics (MOUSE_FILTER_STOP)")
    check(hud_gd.count("FOCUS_NONE") >= 3,
          "HUD: controles sin foco (Espacio no reactiva botones)")
    check(board_gd.count("func _draw_building_") >= 11,
          "BoardView: dibujante por tipo de edificio (11+)")
    check("SettlementSim" in game_gd,
          "escena principal crea y avanza SettlementSim")
    check("_paused = false" in game_gd,
          "nueva partida resetea la pausa")

    # Sprites dark integrados (docs/10-sprites.md + 11).
    import struct as _struct
    sprite_expect = {}
    for name in ("edificio_casa", "edificio_almacen", "edificio_granja",
                 "edificio_herreria", "edificio_taller", "edificio_mina",
                 "edificio_torre_vigilancia", "edificio_torre_defensa",
                 "edificio_muralla_recta", "edificio_muralla_esquina",
                 "edificio_muralla_puerta", "edificio_cuartel",
                 "edificio_campamento"):
        sprite_expect[name] = 384
    sprite_expect["edificio_centro_mando"] = 512
    for name in ("terreno_pradera", "terreno_camino_piedra",
                 "terreno_agua", "terreno_costa_arena",
                 "terreno_desierto", "terreno_nieve", "terreno_pantano",
                 "decoracion_arbol_frondoso_1",
                 "decoracion_arbol_frondoso_2",
                 "decoracion_arbol_frondoso_3", "decoracion_pino_1",
                 "decoracion_pino_2", "decoracion_roca_grande",
                 "decoracion_montana_nevada", "decoracion_arbustos",
                 "recurso_madera", "recurso_piedra", "recurso_hierro",
                 "recurso_oro", "recurso_alimentos",
                 "recurso_cristal_magico", "unidad_trabajador",
                 "unidad_trabajador_troncos", "unidad_trabajador_pico",
                 "unidad_lenador", "unidad_minero", "unidad_granjero",
                 "unidad_herrero", "unidad_constructor",
                 "unidad_capataz", "personaje_cazador", "unidad_guardia",
                 "unidad_anciano", "unidad_mercader", "unidad_aldeana",
                 "unidad_nino", "criatura_ciervo_sombrio",
                 "criatura_jabali_acorazado", "criatura_lobo_niebla",
                 "criatura_arana_pantano", "criatura_cuervo_carronero",
                 "criatura_sapo_pantano", "criatura_cabra_montana",
                 "criatura_zorro_dos_colas", "criatura_tortuga_roca",
                 "criatura_gusano_desierto", "criatura_luminiscente"):
        sprite_expect[name] = 256
    check(len(sprite_expect) == 61,
          f"manifiesto de sprites: 61 piezas ({len(sprite_expect)})")
    for name, size in sorted(sprite_expect.items()):
        p = ROOT / "assets" / "sprites" / f"{name}.png"
        ok = p.is_file() and p.stat().st_size > 5000
        if ok:
            head = p.read_bytes()[:24]
            ok = head[:8] == b"\x89PNG\r\n\x1a\n" and \
                _struct.unpack(">II", head[16:24]) == (size, size)
        check(ok, f"sprite {name}.png existe, PNG {size}x{size}")
    for token in ("SPRITE_PATHS", "_load_sprites", "_draw_entities",
                  "sort_y", "TEXTURE_FILTER_LINEAR",
                  "_draw_worker_code", "_draw_building_shape",
                  "creature_brumol", "creature_barrocolmillos",
                  "creature_sombraulla", "creature_cristaluna",
                  "unit_hunter", "terrain_path"):
        check(token in board_gd,
              f"BoardView integra sprites: {token}")
    check("BUILDING_ICON_PATHS" in hud_gd and "expand_icon" in hud_gd,
          "HUD: iconos de sprite en panel de construcción")
    check("default_texture_filter=1" in project_text,
          "project.godot: filtrado lineal para sprites pictóricos")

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
    print("RESULTADO: OK — Fase 3 estructuralmente válida y algoritmos "
          "probados en referencia Python")
    print("Limitación: sin Godot instalado no se validó importación, "
          "parseo/ejecución GDScript en motor, escena en ejecución ni "
          "exportación.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
