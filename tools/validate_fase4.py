#!/usr/bin/env python3
"""Validación de la Fase 4 de MINES & KINGDOMS (ejército y combate).

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos de Fases 0-4.
  2. Archivos .gd presentes (incluidos military/combat/enemies/
     bosses de Fase 4), class_name únicos, lógica pura sin
     aleatoriedad global ni nodos de presentación.
  3. Constantes espejadas GDScript <-> espejo Python: catálogos de
     unidades/enemigos/jefe completos (nombre, vida, daño, armadura,
     alcance, enfriamiento, velocidad, vista, coste, botín),
     constantes de combate/oleadas/campamentos/jefe/emboscada y
     motivos de órdenes.
  4. Auditoría estática de presentación/entrada: paneles y minimapa
     MOUSE_FILTER_STOP, controles FOCUS_NONE, emulación ratón/táctil
     desactivada, dibujantes/respaldos por unidad/enemigo/jefe,
     selección en grupo, órdenes, aviso de oleada, barra de jefe,
     panel de reclutamiento.
  5. Sprites de Fase 4 OBLIGATORIOS (integración final cerrada):
     los 13 contratados de docs/13-sprites-fase4.md existen, son
     PNG RGBA de 8 bits con las dimensiones exactas (256x256,
     jefe 512x512) y alfa real (esquinas transparentes, contenido
     opaco y fondo transparente), sus rutas están en el código y
     sus tamaños de dibujo son los de docs/13. También se exige
     personaje_cazador.png (cazador aldeano restaurado, distinto
     del explorador militar) y que la caza lo use.
  6. Toda referencia res:// existe en disco, sin excepciones.
  7. La suite de la referencia Python pasa de verdad (subprocess):
     149 pruebas de Fases 1-3 + 45 de combate = 194.

NO valida importación en Godot, parseo/ejecución de GDScript en
motor, escena en ejecución ni exports: en esta máquina no hay
Godot instalado (limitación en docs/12-validacion-fase4.md).

Uso:  python3 tools/validate_fase4.py
Sale con código 0 si todo pasa, 1 si algo falla.
"""

import hashlib
import re
import struct
import zlib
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
    "13-sprites-fase4.md",
]
EXPECTED_GD = [
    "src/core/event_bus.gd", "src/core/game_state.gd",
    "src/core/seeded_rng.gd", "src/grid/grid_data.gd",
    "src/minesweeper/minesweeper_game.gd",
    "src/minesweeper/minesweeper_solver.gd",
    "src/generation/board_generator.gd",
    "src/generation/value_noise.gd", "src/generation/world_data.gd",
    "src/generation/world_generator.gd",
    "src/generation/match_generator.gd",
    "src/exploration/discovery_registry.gd",
    "src/economy/resource_bank.gd",
    "src/buildings/building_catalog.gd",
    "src/buildings/building_instance.gd",
    "src/buildings/placement_validator.gd",
    "src/workers/pathfinder.gd", "src/workers/worker.gd",
    "src/workers/worker_task.gd", "src/workers/task_queue.gd",
    "src/enemies/fauna_catalog.gd", "src/enemies/creature.gd",
    "src/military/unit_catalog.gd", "src/military/military_unit.gd",
    "src/enemies/enemy_catalog.gd", "src/enemies/enemy_unit.gd",
    "src/enemies/enemy_camp.gd", "src/bosses/boss_catalog.gd",
    "src/combat/combat_system.gd", "src/combat/projectile.gd",
    "src/world/settlement_sim.gd", "src/world/board_view.gd",
    "src/world/game.gd", "src/ui/hud.gd", "src/ui/minimap.gd",
]
PURE_LOGIC_DIRS = ["src/core", "src/grid", "src/minesweeper",
                   "src/generation", "src/exploration", "src/economy",
                   "src/buildings", "src/workers", "src/enemies",
                   "src/military", "src/combat", "src/bosses"]
PURE_LOGIC_FILES = ["src/world/settlement_sim.gd"]

# Sprites contratados de Fase 4 (docs/13-sprites-fase4.md):
# obligatorios desde la integración final. Nombre -> lienzo exacto.
CONTRACTED_SPRITES = {
    "unidad_guerrero.png": 256, "unidad_arquero.png": 256,
    "unidad_explorador.png": 256, "unidad_lancero.png": 256,
    "unidad_caballeria.png": 256, "unidad_mago.png": 256,
    "enemigo_trasgo.png": 256, "enemigo_orco.png": 256,
    "enemigo_esqueleto.png": 256, "enemigo_troll.png": 256,
    "enemigo_arana.png": 256, "enemigo_bestia.png": 256,
    "jefe_vorath.png": 512,
}
# Cazador aldeano de Fase 3 restaurado como pieza propia en la
# integración: unidad_explorador.png es el explorador MILITAR.
HUNTER_SPRITE = "personaje_cazador.png"
# Tamaños de dibujo exigidos en la presentación (docs/13).
DRAW_SIZES = {
    "guerrero": 36.0, "arquero": 36.0, "explorador": 36.0,
    "lancero": 38.0, "caballeria": 54.0, "mago": 38.0,
    "trasgo": 27.0, "orco": 46.0, "esqueleto": 36.0,
    "troll": 58.0, "arana": 54.0, "bestia": 58.0, "vorath": 108.0,
}

failures: list[str] = []
checks = 0


def check(ok: bool, label: str) -> None:
    global checks
    checks += 1
    print(f"[{'OK ' if ok else 'FAIL'}] {label}")
    if not ok:
        failures.append(label)


def png_rgba_alpha_ok(path: Path, size: int) -> bool:
    """PNG firma+IHDR exacto (size x size, RGBA 8 bits) y alfa
    real decodificado con stdlib: esquinas transparentes, al
    menos 5 % de píxeles transparentes y 5 % opacos."""
    data = path.read_bytes()
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return False
    if data[12:16] != b"IHDR":
        return False
    width, height, depth, color = struct.unpack(">IIBB", data[16:26])
    if (width, height, depth, color) != (size, size, 8, 6):
        return False
    idat = b""
    pos = 8
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        if kind == b"IDAT":
            idat += data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IEND":
            break
    try:
        raw = zlib.decompress(idat)
    except zlib.error:
        return False
    stride = width * 4
    if len(raw) != height * (stride + 1):
        return False
    alphas = bytearray(width * height)
    prev = bytearray(stride)
    offset = 0
    for y in range(height):
        filt = raw[offset]
        line = bytearray(raw[offset + 1:offset + 1 + stride])
        offset += stride + 1
        if filt == 1:
            for i in range(4, stride):
                line[i] = (line[i] + line[i - 4]) & 0xFF
        elif filt == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif filt == 3:
            for i in range(stride):
                left = line[i - 4] if i >= 4 else 0
                line[i] = (line[i] + (left + prev[i]) // 2) & 0xFF
        elif filt == 4:
            for i in range(stride):
                a = line[i - 4] if i >= 4 else 0
                b = prev[i]
                c = prev[i - 4] if i >= 4 else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pred = a if (pa <= pb and pa <= pc) else (
                    b if pb <= pc else c)
                line[i] = (line[i] + pred) & 0xFF
        elif filt != 0:
            return False
        alphas[y * width:(y + 1) * width] = line[3::4]
        prev = line
    corners = (alphas[0], alphas[width - 1],
               alphas[(height - 1) * width], alphas[-1])
    transparent = sum(1 for a in alphas if a == 0)
    opaque = sum(1 for a in alphas if a > 200)
    total = width * height
    return (all(a == 0 for a in corners)
            and transparent > total * 0.05
            and opaque > total * 0.05)


def gd_dict_literal(d: dict) -> str:
    items = ", ".join(f"{k}: {d[k]}" for k in sorted(d))
    return "{" + items + "}"


def main() -> int:
    print(f"Validando Fase 4 en: {ROOT}")

    for mod in MODULES:
        readme = ROOT / "src" / mod / "README.md"
        check(readme.is_file() and readme.stat().st_size > 200,
              f"src/{mod}/README.md presente y con contenido")
    for doc in DOCS:
        p = ROOT / "docs" / doc
        check(p.is_file() and p.stat().st_size > 1000,
              f"docs/{doc} presente y no vacío")

    project_text = (ROOT / "project.godot").read_text(encoding="utf-8")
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
        m = re.search(r"^class_name\s+(\w+)",
                      gd.read_text(encoding="utf-8"), re.M)
        if m:
            if m.group(1) in class_names:
                duplicates.append(m.group(1))
            class_names[m.group(1)] = str(gd.relative_to(ROOT))
    check(not duplicates,
          f"class_name únicos ({len(class_names)} clases"
          + (f", duplicadas: {duplicates}" if duplicates else "") + ")")
    for name in ("UnitCatalog", "MilitaryUnit", "EnemyCatalog",
                 "EnemyUnit", "EnemyCamp", "BossCatalog",
                 "CombatSystem", "Projectile"):
        check(name in class_names, f"clase de Fase 4 registrada: {name}")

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

    # --- Constantes espejadas: catálogos completos ---
    import combat_reference as combat

    unit_gd = (ROOT / "src/military/unit_catalog.gd").read_text(
        encoding="utf-8")
    enemy_gd = (ROOT / "src/enemies/enemy_catalog.gd").read_text(
        encoding="utf-8")
    boss_gd = (ROOT / "src/bosses/boss_catalog.gd").read_text(
        encoding="utf-8")
    combat_gd = (ROOT / "src/combat/combat_system.gd").read_text(
        encoding="utf-8")
    sim_gd = (ROOT / "src/world/settlement_sim.gd").read_text(
        encoding="utf-8")
    combat_py = (ROOT / "tests/reference/combat_reference.py").read_text(
        encoding="utf-8")
    settle_py = (ROOT / "tests/reference/settlement_reference.py").read_text(
        encoding="utf-8")

    stat_keys = ("hp", "damage", "armor", "range_milli",
                 "cooldown_ticks", "speed_milli", "sight_cells")
    for type_id in combat.UNIT_ORDER:
        entry = combat.UNIT_CATALOG[type_id]
        ok = entry["name"] in unit_gd and f'&"{type_id}"' in unit_gd
        for key in stat_keys + ("train_ticks", "pop_cost",
                                "upkeep_food",
                                "projectile_speed_milli"):
            ok = ok and f'"{key}": {entry[key]}' in unit_gd
        ok = ok and gd_dict_literal(entry["cost"]) in unit_gd
        check(ok, f"unidad espejada completa: {type_id} "
                  f"({entry['name']})")
    for type_id in combat.ENEMY_ORDER:
        entry = combat.ENEMY_CATALOG[type_id]
        ok = entry["name"] in enemy_gd and f'&"{type_id}"' in enemy_gd
        for key in stat_keys + ("siege_bonus",
                                "projectile_speed_milli"):
            ok = ok and f'"{key}": {entry[key]}' in enemy_gd
        ok = ok and gd_dict_literal(entry["loot"]) in enemy_gd
        check(ok, f"enemigo espejado completo: {type_id} "
                  f"({entry['name']})")
    for type_id, entry in combat.BOSS_CATALOG.items():
        ok = entry["name"] in boss_gd and f'&"{type_id}"' in boss_gd
        for key in stat_keys + ("siege_bonus",):
            ok = ok and f'"{key}": {entry[key]}' in boss_gd
        ok = ok and gd_dict_literal(entry["loot"]) in boss_gd
        check(ok, f"jefe espejado completo: {type_id} "
                  f"({entry['name']})")

    # Constantes de combate con valor idéntico en ambos lados.
    constants = [
        "RECRUIT_QUEUE_MAX", "UPKEEP_PERIOD_TICKS", "SEPARATION_MILLI",
        "SEPARATION_PUSH_MILLI", "REPATH_TICKS",
        "EXPLORER_REVEAL_PERIOD_TICKS", "AMBUSH_RADIUS",
        "AMBUSH_EXPLORER_RADIUS", "AMBUSH_DAMAGE", "TOWER_RANGE_MILLI",
        "TOWER_DAMAGE", "TOWER_COOLDOWN_TICKS",
        "TOWER_PROJECTILE_SPEED_MILLI", "WAVE_FIRST_TICK",
        "WAVE_INTERVAL_TICKS", "WAVE_WARNING_TICKS", "WAVE_RETRY_TICKS",
        "WAVE_MIN_CAMP_DISTANCE", "WAVE_CLEAR_GOLD_BASE",
        "WAVE_CLEAR_GOLD_PER_WAVE", "CAMP_FIRST_TICK",
        "CAMP_INTERVAL_TICKS", "CAMP_MIN_CAMP_DISTANCE",
        "CAMP_LEASH_CELLS", "BOSS_WAVE", "BOSS_PHASE2_PERCENT",
        "BOSS_PHASE3_PERCENT", "BOSS_CALL_COUNT",
        "BOSS_SLAM_PERIOD_TICKS", "BOSS_SLAM_TELEGRAPH_TICKS",
        "BOSS_SLAM_RADIUS_MILLI", "BOSS_SLAM_DAMAGE",
        "SPIDER_SLOW_TICKS", "SPIDER_POISON_TICKS",
        "SPIDER_POISON_PERIOD_TICKS", "SPIDER_POISON_DAMAGE",
        "CHARGE_TICKS", "CHARGE_BONUS", "BEAST_CHARGE_TICKS",
        "BEAST_CHARGE_BONUS", "LANCER_BONUS", "MAGE_AOE_RADIUS_MILLI",
        "FLEE_HP_PERCENT",
    ]
    for name in constants:
        value = getattr(combat, name)
        check(f"const {name}: int = {value}" in combat_gd
              and f"{name} = {value}" in combat_py,
              f"constante de combate espejada: {name} = {value}")
    check("0xC04BA7" in combat_gd and "0xC04BA7" in combat_py,
          "semilla RNG de combate espejada: 0xC04BA7")
    for building_id, armor in combat.BUILDING_ARMOR.items():
        check(f'&"{building_id}": {armor}' in combat_gd,
              f"armadura de edificio espejada: {building_id} = {armor}")
    check(gd_dict_literal(combat.CAMP_REWARD) in combat_gd,
          "botín de campamento espejado")
    check(gd_dict_literal(combat.BOSS_REWARD) in combat_gd,
          "recompensa de Vorath espejada")
    for token in ("wave_composition", "camp_composition"):
        check(token in enemy_gd and token in combat_py,
              f"composición oleada/campamento espejada: {token}")
    check("3 + 2 * n" in enemy_gd and "3 + 2 * n" in combat_py,
          "trasgos de oleada espejados: 3 + 2n")
    check("2 + camp_index" in enemy_gd
          and "2 + camp_index" in combat_py,
          "trasgos de campamento espejados: 2 + n")

    # API y motivos de órdenes espejados sim GD <-> espejo.
    for token in ("order_recruit", "cancel_recruit", "spawn_unit",
                  "spawn_enemy", "order_units_move",
                  "order_units_attack_move", "order_units_patrol",
                  "order_units_attack", "order_units_hold",
                  "order_units_stop", "reveal_cell",
                  "military_population", "military_upkeep",
                  "military_starving", "wave_enemy_ids",
                  "recruit_queues", "tower_cooldowns"):
        check(token in sim_gd and token in settle_py,
              f"API de combate espejada: {token}")
    for reason in ("unknown_unit", "unknown_enemy", "enemy_dead",
                   "not_barracks", "queue_full", "queue_empty",
                   "no_units", "already_revealed", "flagged",
                   "blocked", "game_over"):
        check(reason in sim_gd and reason in settle_py,
              f"motivo de orden espejado: {reason}")
    for state in ("patrol", "chase", "attack", "flee", "siege",
                  "return"):
        check(f'&"{state}"' in sim_gd and f'"{state}"' in settle_py,
              f"estado de IA espejado: {state}")

    # --- Auditoría de presentación/entrada ---
    hud_gd = (ROOT / "src/ui/hud.gd").read_text(encoding="utf-8")
    minimap_gd = (ROOT / "src/ui/minimap.gd").read_text(encoding="utf-8")
    board_gd = (ROOT / "src/world/board_view.gd").read_text(
        encoding="utf-8")
    game_gd = (ROOT / "src/world/game.gd").read_text(encoding="utf-8")
    check("MOUSE_FILTER_STOP" in hud_gd,
          "HUD: paneles consumen clics (MOUSE_FILTER_STOP)")
    check("MOUSE_FILTER_STOP" in minimap_gd,
          "minimapa consume clics (MOUSE_FILTER_STOP)")
    check(hud_gd.count("FOCUS_NONE") >= 5,
          "HUD: controles sin foco (Espacio no reactiva botones)")
    for token in ("military_guerrero", "military_arquero",
                  "military_lancero", "military_caballeria",
                  "military_mago", "enemy_trasgo", "enemy_orco",
                  "enemy_esqueleto", "enemy_troll", "enemy_arana",
                  "enemy_bestia", "boss_vorath", "_draw_unit_code",
                  "_draw_enemy_code", "_draw_horse_rider",
                  "_draw_projectiles", "_draw_impacts",
                  "_draw_slam_telegraph", "_draw_order_markers",
                  "_draw_enemy_camp", "drag_select_rect",
                  "selected_unit_ids", "selected_enemy_id",
                  "_combatant_hp_bar"):
        check(token in board_gd,
              f"BoardView Fase 4: {token}")
    for type_id in combat.UNIT_ORDER:
        check(f'&"{type_id}"' in board_gd,
              f"BoardView respaldo/tamaño unidad: {type_id}")
    for type_id in list(combat.ENEMY_ORDER) + ["vorath"]:
        check(f'&"{type_id}"' in board_gd,
              f"BoardView respaldo/tamaño enemigo: {type_id}")
    for token in ("recruit_requested", "cancel_recruit_requested",
                  "unit_order_requested", "attack_enemy_requested",
                  "show_unit_selection", "show_enemy_selection",
                  "update_military", "_boss_bar", "_wave_label",
                  "_recruit_box", "UNIT_ICON_PATHS"):
        check(token in hud_gd, f"HUD Fase 4: {token}")
    for token in ("set_units", "set_enemies", "set_enemy_camps",
                  "is_discovered"):
        check(token in minimap_gd, f"minimapa Fase 4: {token}")
    for token in ("reveal_cell", "order_recruit", "order_units_move",
                  "order_units_attack_move", "order_units_patrol",
                  "order_units_hold", "order_units_stop",
                  "order_units_attack", "_finish_drag_select",
                  "ctrl_pressed", "KEY_F", "KEY_P", "KEY_H", "KEY_X",
                  "KEY_M", "wave_percent", "_pending_order",
                  "_push_combat_snapshots", "_update_military_hud",
                  "_recruit_info"):
        check(token in game_gd, f"escena principal Fase 4: {token}")

    # --- Sprites de Fase 4 obligatorios (integración final) ---
    required = dict(CONTRACTED_SPRITES)
    required[HUNTER_SPRITE] = 256
    present = 0
    for name, size in sorted(required.items()):
        if name != HUNTER_SPRITE:
            check(f"res://assets/sprites/{name}" in board_gd
                  or f"res://assets/sprites/{name}" in hud_gd,
                  f"ruta contratada en código: {name}")
        p = ROOT / "assets" / "sprites" / name
        check(p.is_file() and p.stat().st_size > 5000,
              f"sprite obligatorio presente: {name}")
        if p.is_file():
            present += 1
            check(png_rgba_alpha_ok(p, size),
                  f"sprite PNG RGBA {size}x{size} con alfa real "
                  f"(esquinas transparentes): {name}")
    print(f"Sprites obligatorios presentes: {present}/"
          f"{len(required)} (13 de Fase 4 + cazador aldeano)")

    # Choque explorador resuelto: caza -> personaje_cazador,
    # militar -> unidad_explorador, archivos distintos.
    check(f'&"unit_hunter": "res://assets/sprites/{HUNTER_SPRITE}"'
          in board_gd,
          "cazador aldeano registrado: unit_hunter -> "
          "personaje_cazador.png")
    check('&"military_explorador": '
          '"res://assets/sprites/unidad_explorador.png"' in board_gd,
          "explorador militar registrado: military_explorador -> "
          "unidad_explorador.png")
    check('task_type == "hunt"' in board_gd
          and "return &\"unit_hunter\"" in board_gd,
          "la caza usa el cazador aldeano, no el militar")
    check('&"explorador": '
          '"res://assets/sprites/unidad_explorador.png"' in hud_gd,
          "icono HUD de reclutamiento: explorador militar")
    hunter_p = ROOT / "assets" / "sprites" / HUNTER_SPRITE
    explorer_p = ROOT / "assets" / "sprites" / "unidad_explorador.png"
    if hunter_p.is_file() and explorer_p.is_file():
        check(hashlib.sha256(hunter_p.read_bytes()).digest()
              != hashlib.sha256(explorer_p.read_bytes()).digest(),
              "cazador aldeano y explorador militar son PNG "
              "distintos (sin rol duplicado)")

    # Tamaños de dibujo docs/13 y presentación a escala.
    for type_id, draw_size in sorted(DRAW_SIZES.items()):
        check(f'&"{type_id}": {draw_size}' in board_gd,
              f"tamaño de dibujo docs/13: {type_id} = {draw_size} px")
    for token in ("_draw_selection_ring", "clampf(size * 0.62",
                  "pos.y * CELL_SIZE + 13.0",
                  "pos.y * CELL_SIZE + 13.5"):
        check(token in board_gd,
              f"presentación a escala/Y-sort por base: {token}")

    # Referencias res://: todas existen, sin excepciones.
    refs: set[str] = set()
    for pattern in ("project.godot", "export_presets.cfg"):
        p = ROOT / pattern
        if p.is_file():
            refs.update(re.findall(r"res://([A-Za-z0-9_/\-.]+)",
                                   p.read_text(encoding="utf-8")))
    for path in list(ROOT.rglob("*.tscn")) + list(ROOT.rglob("*.gd")):
        refs.update(re.findall(r"res://([A-Za-z0-9_/\-.]+)",
                               path.read_text(encoding="utf-8")))
    for ref in sorted(refs):
        check((ROOT / ref).exists(),
              f"referencia res://{ref} existe en disco")

    print("\nEjecutando suite de referencia Python...")
    result = subprocess.run(
        [sys.executable, "-m", "unittest", "discover",
         "-s", "tests/reference"],
        cwd=ROOT, capture_output=True, text=True)
    tail = "\n".join(
        (result.stdout + result.stderr).strip().splitlines()[-4:])
    print(tail)
    check(result.returncode == 0, "suite tests/reference pasa (unittest)")

    print()
    print(f"Comprobaciones: {checks} · Fallos: {len(failures)}")
    if failures:
        print("RESULTADO: FALLO")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("RESULTADO: OK — Fase 4 estructuralmente válida y combate "
          "probado en referencia Python")
    print("Limitación: sin Godot instalado no se validó importación, "
          "parseo/ejecución GDScript en motor, escena en ejecución ni "
          "exportación. Los 13 sprites de Fase 4 y el cazador aldeano "
          "están exigidos y verificados en disco; su escala/pivote en "
          "motor queda para la primera apertura en Godot 4.x.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
