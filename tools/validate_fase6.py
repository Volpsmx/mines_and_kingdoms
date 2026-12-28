#!/usr/bin/env python3
"""Validación de la Fase 6 de MINES & KINGDOMS (interfaz,
presentación, animaciones/efectos y audio) sobre Fases 0-5.

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos de Fases 0-5 (incluidos
     docs/16-validacion-fase6.md y docs/17-arte-audio-fase6.md).
  2. Archivos .gd presentes (incluidos dungeons/cards/relics/
     progression de Fase 5), class_name únicos, lógica pura sin
     aleatoriedad global ni nodos de presentación.
  3. Constantes y catálogos espejados GDScript <-> espejo Python:
     unidades/enemigos/jefe (Fase 4) y mazmorras/guardianes/
     trampas/cartas/reliquias/objetivos/renombre/XP/modificadores/
     puerta (Fase 5), con nombres y descripciones exactos.
  4. Auditoría estática de presentación/entrada: paneles y minimapa
     MOUSE_FILTER_STOP, controles FOCUS_NONE, emulación ratón/táctil
     desactivada, entradas de mazmorra solo descubiertas, interior
     filtrado (sin enemigos/trampas ocultos ni guardián no visible),
     mano/draft/reliquias/objetivos, objetivo de carta con
     cancelación, puerta en construcción, Esc/Espacio y órdenes en
     pausa rechazadas.
  5. Sprites obligatorios: los 13 de Fase 4 + cazador aldeano y los
     33 de Fase 5 de docs/15-sprites-fase5.md (4 entradas 384,
     suelo/muro opacos 256 con alfa mínimo 255, cofre/trampa/salida,
     4 guardianes 512, 12 iconos de carta y 8 de reliquia con el
     mapeo semántico documentado), PNG RGBA 8 bits con dimensiones
     exactas y alfa real, rutas en código y tamaños de dibujo.
  6. Toda referencia res:// existe en disco, sin excepciones.
  7. La suite de la referencia Python pasa de verdad (subprocess):
     194 pruebas de Fases 1-4 + 52 de Fase 5 = 246.

NO valida importación en Godot, parseo/ejecución de GDScript en
motor, escena en ejecución ni exports: en esta máquina no hay
Godot instalado (limitación en docs/16-validacion-fase6.md).

Uso:  python3 tools/validate_fase6.py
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
    "13-sprites-fase4.md", "14-validacion-fase5.md",
    "15-sprites-fase5.md", "16-validacion-fase6.md",
    "17-arte-audio-fase6.md",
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
    "src/dungeons/dungeon_catalog.gd",
    "src/dungeons/dungeon_chest.gd", "src/dungeons/dungeon_enemy.gd",
    "src/dungeons/dungeon_generator.gd",
    "src/dungeons/dungeon_instance.gd",
    "src/dungeons/dungeon_interior.gd",
    "src/dungeons/dungeon_trap.gd",
    "src/dungeons/dungeon_unit_state.gd",
    "src/dungeons/expedition.gd", "src/cards/card_catalog.gd",
    "src/relics/relic_catalog.gd",
    "src/progression/progression_catalog.gd",
    "src/world/settlement_sim.gd", "src/world/board_view.gd",
    "src/world/game.gd", "src/ui/dark_theme.gd",
    "src/ui/screens.gd", "src/audio/audio_manager.gd", "src/ui/hud.gd", "src/ui/minimap.gd",
]
PURE_LOGIC_DIRS = ["src/core", "src/grid", "src/minesweeper",
                   "src/generation", "src/exploration", "src/economy",
                   "src/buildings", "src/workers", "src/enemies",
                   "src/military", "src/combat", "src/bosses",
                   "src/dungeons", "src/cards", "src/relics",
                   "src/progression"]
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

# Sprites de Fase 5 (docs/15-sprites-fase5.md): nombre -> lienzo.
# Suelo/muro son tiles opacos (alfa 255 en todo el lienzo); el
# resto exige alfa real con esquinas transparentes.
FASE5_SPRITES = {
    "mazmorra_cripta_bosque.png": 384,
    "mazmorra_mina_abandonada.png": 384,
    "mazmorra_templo_pantano.png": 384,
    "mazmorra_tumba_desierto.png": 384,
    "mazmorra_suelo.png": 256, "mazmorra_muro.png": 256,
    "mazmorra_cofre.png": 256, "mazmorra_trampa.png": 256,
    "mazmorra_salida.png": 256,
    "guardian_cripta.png": 512, "guardian_mina.png": 512,
    "guardian_pantano.png": 512, "guardian_tumba.png": 512,
}
OPAQUE_TILES = {"mazmorra_suelo.png", "mazmorra_muro.png"}
# Mapeo semántico id lógico -> icono (docs/14 y docs/15): los
# nombres de icono no coinciden literalmente con la lógica.
CARD_ICONS = {
    "cosecha_negra": "carta_cosecha_negra.png",
    "veta_menor": "carta_cantera_viva.png",
    "vendaje_de_campo": "carta_raciones_ceniza.png",
    "paso_de_niebla": "carta_ojos_cuervo.png",
    "manos_incansables": "carta_tala_urgente.png",
    "reparacion_urgente": "carta_remiendos_guerra.png",
    "filo_consagrado": "carta_juramento_hierro.png",
    "muro_de_sombras": "carta_muro_espinas.png",
    "lluvia_de_flechas": "carta_flechas_tejo.png",
    "marcha_de_ceniza": "carta_marcha_vigilia.png",
    "corazon_del_reino": "carta_corazon_mina.png",
    "juicio_del_velo": "carta_amanecer_sangriento.png",
}
RELIC_ICONS = {
    "corazon_de_piedra": "reliquia_corazon_piedra.png",
    "filo_de_ceniza": "reliquia_colmillo_sombraulla.png",
    "escudo_del_umbral": "reliquia_velo_ceniza.png",
    "moneda_del_cuervo": "reliquia_moneda_rey_muerto.png",
    "ojo_del_explorador": "reliquia_llave_profundidades.png",
    "campana_de_vigia": "reliquia_campana_niebla.png",
    "manto_de_niebla": "reliquia_ojo_vorath.png",
    "frasco_antiveneno": "reliquia_corona_raices.png",
}
GUARDIAN_SPRITES = {
    "cripta_bosque": "guardian_cripta.png",
    "mina_abandonada": "guardian_mina.png",
    "templo_pantano": "guardian_pantano.png",
    "tumba_desierto": "guardian_tumba.png",
}
ENTRANCE_SPRITES = {
    "cripta_bosque": "mazmorra_cripta_bosque.png",
    "mina_abandonada": "mazmorra_mina_abandonada.png",
    "templo_pantano": "mazmorra_templo_pantano.png",
    "tumba_desierto": "mazmorra_tumba_desierto.png",
}

failures: list[str] = []
checks = 0


def check(ok: bool, label: str) -> None:
    global checks
    checks += 1
    print(f"[{'OK ' if ok else 'FAIL'}] {label}")
    if not ok:
        failures.append(label)


def _png_alphas(path: Path, size: int):
    """PNG firma+IHDR exacto (size x size, RGBA 8 bits) y alfa
    real decodificado con stdlib: esquinas transparentes, al
    menos 5 % de píxeles transparentes y 5 % opacos."""
    data = path.read_bytes()
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    if data[12:16] != b"IHDR":
        return None
    width, height, depth, color = struct.unpack(">IIBB", data[16:26])
    if (width, height, depth, color) != (size, size, 8, 6):
        return None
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
        return None
    stride = width * 4
    if len(raw) != height * (stride + 1):
        return None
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
            return None
        alphas[y * width:(y + 1) * width] = line[3::4]
        prev = line
    return alphas


def png_rgba_alpha_ok(path: Path, size: int) -> bool:
    """Alfa real: esquinas transparentes, >5 % transparente y
    >5 % opaco (sprites recortados, no rectángulos)."""
    alphas = _png_alphas(path, size)
    if not alphas:
        return False
    corners = (alphas[0], alphas[size - 1],
               alphas[(size - 1) * size], alphas[-1])
    transparent = sum(1 for a in alphas if a == 0)
    opaque = sum(1 for a in alphas if a > 200)
    total = size * size
    return (all(a == 0 for a in corners)
            and transparent > total * 0.05
            and opaque > total * 0.05)


def png_opaque_tile_ok(path: Path, size: int) -> bool:
    """Tile opaco: alfa mínimo 255 en todo el lienzo."""
    alphas = _png_alphas(path, size)
    return bool(alphas) and min(alphas) == 255


def gd_dict_literal(d: dict) -> str:
    items = ", ".join(f"{k}: {d[k]}" for k in sorted(d))
    return "{" + items + "}"


def main() -> int:
    print(f"Validando Fase 6 en: {ROOT}")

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
    for name in ("DarkTheme", "GameScreens"):
        check(name in class_names, f"clase de Fase 6 registrada: {name}")
    for name in ("DungeonCatalog", "DungeonChest", "DungeonEnemy",
                 "DungeonGenerator", "DungeonInstance",
                 "DungeonInterior", "DungeonTrap",
                 "DungeonUnitState", "Expedition", "CardCatalog",
                 "RelicCatalog", "ProgressionCatalog"):
        check(name in class_names, f"clase de Fase 5 registrada: {name}")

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

    # --- Constantes espejadas Fase 5: mazmorras/cartas/reliquias ---
    import progression_reference as prog

    dungeon_gd = (ROOT / "src/dungeons/dungeon_catalog.gd").read_text(
        encoding="utf-8")
    card_gd = (ROOT / "src/cards/card_catalog.gd").read_text(
        encoding="utf-8")
    relic_gd = (ROOT / "src/relics/relic_catalog.gd").read_text(
        encoding="utf-8")
    prog_gd = (ROOT / "src/progression/progression_catalog.gd").read_text(
        encoding="utf-8")
    building_gd = (ROOT / "src/buildings/building_catalog.gd").read_text(
        encoding="utf-8")
    prog_py = (ROOT / "tests/reference/progression_reference.py").read_text(
        encoding="utf-8")

    for type_id in prog.DUNGEON_ORDER:
        entry = prog.DUNGEON_CATALOG[type_id]
        ok = (entry["name"] in dungeon_gd
              and entry["description"] in dungeon_gd
              and f'&"{type_id}"' in dungeon_gd
              and f'&"{entry["guardian_id"]}"' in dungeon_gd
              and gd_dict_literal(
                  {int(k): v for k, v in entry["chest_bonus"].items()})
              in dungeon_gd)
        check(ok, f"mazmorra espejada completa: {type_id} "
                  f"({entry['name']})")
    for guardian_id in prog.GUARDIAN_ORDER:
        entry = prog.GUARDIAN_CATALOG[guardian_id]
        ok = (entry["name"] in dungeon_gd and entry["role"] in dungeon_gd
              and f'&"{guardian_id}"' in dungeon_gd)
        for key in stat_keys + ("projectile_speed_milli",):
            ok = ok and f'"{key}": {entry[key]}' in dungeon_gd
        check(ok, f"guardián espejado completo: {guardian_id} "
                  f"({entry['name']})")
    for trap_id in prog.TRAP_ORDER:
        check(f'&"{trap_id}"' in dungeon_gd
              and prog.TRAP_NAMES[trap_id] in dungeon_gd,
              f"trampa espejada: {trap_id} ({prog.TRAP_NAMES[trap_id]})")
    for card_id in prog.CARD_ORDER:
        entry = prog.CARD_CATALOG[card_id]
        ok = (entry["name"] in card_gd
              and entry["description"] in card_gd
              and f'&"{card_id}"' in card_gd
              and f'"rarity": &"{entry["rarity"]}"' in card_gd
              and f'"target": &"{entry["target"]}"' in card_gd
              and f'"reveal_radius": {entry["reveal_radius"]}' in card_gd
              and f'"duration_ticks": {entry["duration_ticks"]}' in card_gd
              and gd_dict_literal(
                  {int(k): v for k, v in entry["cost"].items()}) in card_gd)
        check(ok, f"carta espejada completa: {card_id} ({entry['name']})")
    for relic_id in prog.RELIC_ORDER:
        entry = prog.RELIC_CATALOG[relic_id]
        ok = (entry["name"] in relic_gd
              and entry["description"] in relic_gd
              and f'&"{relic_id}"' in relic_gd
              and f'"effect_kind": &"{entry["effect_kind"]}"' in relic_gd
              and f'"magnitude": {entry["magnitude"]}' in relic_gd)
        check(ok, f"reliquia espejada completa: {relic_id} "
                  f"({entry['name']})")
    for objective_id in prog.OBJECTIVE_ORDER:
        entry = prog.OBJECTIVE_CATALOG[objective_id]
        ok = (entry["name"] in prog_gd
              and entry["description"] in prog_gd
              and f'&"{objective_id}"' in prog_gd
              and f'"target": {entry["target"]}' in prog_gd
              and f'"renown": {entry["renown"]}' in prog_gd
              and gd_dict_literal(
                  {int(k): v for k, v in entry["reward"].items()})
              in prog_gd)
        check(ok, f"objetivo espejado completo: {objective_id} "
                  f"({entry['name']})")

    # Constantes Fase 5: nombre GD -> (valor espejo, texto GD, texto PY).
    fase5_constants = [
        ("EXPEDITION_MAX_UNITS", prog.EXPEDITION_MAX_UNITS, dungeon_gd),
        ("EXPEDITION_ENTER_RADIUS", prog.EXPEDITION_ENTER_RADIUS,
         dungeon_gd),
        ("DUNGEON_SIGHT_CELLS", prog.DUNGEON_SIGHT_CELLS, dungeon_gd),
        ("TRAP_DISARM_TICKS", prog.TRAP_DISARM_TICKS, dungeon_gd),
        ("GUARDIAN_PHASE2_PERCENT", prog.GUARDIAN_PHASE2_PERCENT,
         dungeon_gd),
        ("GUARDIAN_PHASE3_PERCENT", prog.GUARDIAN_PHASE3_PERCENT,
         dungeon_gd),
        ("GUARDIAN_CALL_COUNT", prog.GUARDIAN_CALL_COUNT, dungeon_gd),
        ("GUARDIAN_SLAM_PERIOD_TICKS", prog.GUARDIAN_SLAM_PERIOD_TICKS,
         dungeon_gd),
        ("GUARDIAN_SLAM_TELEGRAPH_TICKS",
         prog.GUARDIAN_SLAM_TELEGRAPH_TICKS, dungeon_gd),
        ("GUARDIAN_SLAM_RADIUS_MILLI", prog.GUARDIAN_SLAM_RADIUS_MILLI,
         dungeon_gd),
        ("GUARDIAN_SLAM_DAMAGE_BASE", prog.GUARDIAN_SLAM_DAMAGE_BASE,
         dungeon_gd),
        ("GUARDIAN_SLAM_DAMAGE_PER_LEVEL",
         prog.GUARDIAN_SLAM_DAMAGE_PER_LEVEL, dungeon_gd),
        ("DUNGEON_CLEAR_RENOWN_PER_LEVEL",
         prog.DUNGEON_CLEAR_RENOWN_PER_LEVEL, dungeon_gd),
        ("RENOWN_WAVE_PER_INDEX", prog.RENOWN_WAVE_PER_INDEX, prog_gd),
        ("RENOWN_CAMP", prog.RENOWN_CAMP, prog_gd),
        ("RENOWN_BOSS", prog.RENOWN_BOSS, prog_gd),
        ("XP_MAX_LEVEL", prog.XP_MAX_LEVEL, prog_gd),
        ("XP_ASSIST_RADIUS", prog.XP_ASSIST_RADIUS, prog_gd),
    ]
    for name, value, gd_text in fase5_constants:
        check(f"const {name}: int = {value}" in gd_text
              and f"{name} = {value}" in prog_py,
              f"constante Fase 5 espejada: {name} = {value}")
    # Cartas: el espejo prefija CARD_ donde el GD no.
    for gd_name, py_name in (("HAND_LIMIT", "CARD_HAND_LIMIT"),
                             ("INITIAL_HAND", "CARD_INITIAL_HAND"),
                             ("DRAFT_OPTIONS", "CARD_DRAFT_OPTIONS"),
                             ("COPIES_COMMON", "CARD_COPIES_COMMON"),
                             ("COPIES_RARE", "CARD_COPIES_RARE"),
                             ("COPIES_EPIC", "CARD_COPIES_EPIC")):
        value = getattr(prog, py_name)
        check(f"const {gd_name}: int = {value}" in card_gd
              and f"{py_name} = {value}" in prog_py,
              f"constante de cartas espejada: {gd_name} = {value}")
    for seed in ("0xD06E07", "0xCA2D5", "0xBE11C"):
        check(seed in dungeon_gd + card_gd + relic_gd
              and seed in prog_py,
              f"semilla RNG Fase 5 espejada: {seed}")
    check("RENOWN_THRESHOLDS: Array[int] = ["
          + ", ".join(str(v) for v in prog.RENOWN_THRESHOLDS) + "]"
          in prog_gd,
          f"umbrales de renombre espejados: {prog.RENOWN_THRESHOLDS}")
    check("XP_THRESHOLDS: Array[int] = ["
          + ", ".join(str(v) for v in prog.XP_THRESHOLDS) + "]" in prog_gd,
          f"umbrales de XP espejados: {prog.XP_THRESHOLDS}")
    for enemy_id, xp in sorted(prog.XP_BY_ENEMY.items()):
        check(f'&"{enemy_id}": {xp}' in prog_gd,
              f"XP por enemigo espejada: {enemy_id} = {xp}")
    for kind, cap in sorted(prog.MODIFIER_CAPS.items()):
        check(f'&"{kind}": {cap}' in prog_gd,
              f"tope de modificador espejado: {kind} = {cap}")
    check(gd_dict_literal({int(k): v for k, v in
                           prog.RELIC_EXHAUSTED_REWARD.items()}) in relic_gd,
          "recompensa de relicario agotado espejada (60 oro, 5 cristales)")

    # Puerta de muralla: catálogo, armadura y motivos.
    for token in ('&"gate"', '"Puerta de muralla"', '"cost": {2: 15, 3: 5}',
                  '"hp": 180', '"prereq": &"wall"', '"gate": true',
                  "is_gate"):
        check(token in building_gd, f"puerta en catálogo: {token}")
    check(f'&"gate": {prog.GATE_ARMOR}' in combat_gd,
          f"armadura de puerta espejada: {prog.GATE_ARMOR}")
    for token in ("order_enter_dungeon", "order_dungeon_move",
                  "order_dungeon_attack", "order_dungeon_hold",
                  "order_dungeon_retreat", "order_dungeon_exit",
                  "dungeon_info", "dungeons_info", "active_dungeon_info",
                  "choose_card", "discard_card", "draw_card",
                  "play_card", "has_relic", "grant_relic",
                  "kingdom_level", "objectives_state",
                  "active_expedition", "active_draft", "draft_queue",
                  "active_modifiers", "relics_owned", "renown"):
        check(token in sim_gd and token in settle_py + prog_py,
              f"API Fase 5 espejada: {token}")
    for reason in ("unknown_dungeon", "expedition_active",
                   "dungeon_not_discovered", "too_many_units",
                   "duplicate_unit", "unit_too_far", "no_expedition",
                   "not_floor", "no_path", "not_at_entrance",
                   "dungeon_entrance", "no_draft", "not_in_draft",
                   "discard_not_in_hand", "hand_full", "not_in_hand",
                   "deck_empty", "unknown_card", "invalid_target",
                   "no_safe_cells", "no_valid_target", "cannot_afford"):
        check(reason in sim_gd and reason in settle_py + prog_py,
              f"motivo Fase 5 espejado: {reason}")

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

    # --- Auditoría de presentación Fase 5 ---
    for token in ("dungeon_cripta_bosque", "dungeon_mina_abandonada",
                  "dungeon_templo_pantano", "dungeon_tumba_desierto",
                  "dungeon_floor", "dungeon_wall", "dungeon_chest",
                  "dungeon_trap", "dungeon_exit", "guardian_cripta",
                  "guardian_mina", "guardian_pantano", "guardian_tumba",
                  "building_gate", "GUARDIAN_SPRITE_KEYS",
                  "DUNGEON_ENTRANCE_SIZE: float = 64.0",
                  "GUARDIAN_SPRITE_SIZE: float = 108.0",
                  "set_dungeon_entrances", "set_dungeon_snapshot",
                  "_draw_dungeon", "_draw_dungeon_entrance",
                  "_draw_dungeon_floor", "_draw_dungeon_wall",
                  "_draw_trap_number", "_draw_guardian",
                  "_draw_card_target", "_draw_level_badge",
                  "card_target_cell", "card_target_radius"):
        check(token in board_gd, f"BoardView Fase 5: {token}")
    check("explored[idx] == 1" in board_gd
          and "trap_numbers" in board_gd,
          "interior: no visto es niebla y números solo del snapshot")
    for token in ("CARD_ICON_PATHS", "RELIC_ICON_PATHS",
                  "enter_dungeon_requested",
                  "attack_dungeon_enemy_requested", "card_play_requested",
                  "card_discard_requested", "card_draw_requested",
                  "draft_choose_requested", "card_target_cancelled",
                  "show_dungeon_selection",
                  "show_dungeon_enemy_selection", "update_phase5",
                  "update_guardian", "_phase5_panel", "ScrollContainer",
                  "Entrar en la mazmorra", "Retirarse a la entrada (R)",
                  "Salir (T, en la entrada)", "Robar carta",
                  "Elegir esta", "requiere Muralla"):
        check(token in hud_gd, f"HUD Fase 5: {token}")
    check(hud_gd.count("FOCUS_NONE") >= 10,
          "HUD Fase 5: panel/cartas/draft sin foco de teclado")
    for card_id, icon in sorted(CARD_ICONS.items()):
        check(f'&"{card_id}": "res://assets/sprites/{icon}"' in hud_gd,
              f"icono de carta mapeado: {card_id} -> {icon}")
    for relic_id, icon in sorted(RELIC_ICONS.items()):
        check(f'&"{relic_id}": "res://assets/sprites/{icon}"' in hud_gd,
              f"icono de reliquia mapeado: {relic_id} -> {icon}")
    check('&"gate": "res://assets/sprites/edificio_muralla_puerta.png"'
          in hud_gd, "icono HUD de puerta reutilizado")
    for token in ("set_dungeon_entrances", "dungeon_entrances",
                  "registry.is_discovered"):
        check(token in minimap_gd, f"minimapa Fase 5: {token}")
    for token in ("_dungeon_entrance_snapshots", "_valid_enter_units",
                  "_enter_block_message", "_dungeon_selection_info",
                  "_on_enter_dungeon_requested", "_sync_dungeon_view",
                  "_push_dungeon_snapshots", "_capture_dungeon_positions",
                  "_apply_primary_dungeon", "_issue_dungeon_move",
                  "_on_attack_dungeon_enemy_requested",
                  "_dungeon_enemy_selection_info",
                  "_dungeon_tile_info_text", "_phase5_hud_info",
                  "_on_card_play_requested", "_play_card_at",
                  "_cancel_card_target", "_on_card_discard_requested",
                  "_on_card_draw_requested", "_on_draft_choose_requested",
                  "_phase5_signal_pairs", "_exterior_camera_pos",
                  "_dungeon_camera_pos", "KEY_R", "KEY_T",
                  "order_enter_dungeon", "order_dungeon_move",
                  "order_dungeon_attack", "order_dungeon_hold",
                  "order_dungeon_retreat", "order_dungeon_exit",
                  "play_card", "choose_card", "discard_card",
                  "draw_card"):
        check(token in game_gd, f"escena principal Fase 5: {token}")
    check('bool(info.get("discovered", false))' in game_gd,
          "entradas solo descubiertas llegan a vista/minimapa")
    check("guardian_visible" in game_gd and "slam_cell" in game_gd,
          "guardián/telegrafía solo si visible (sin filtrar posición)")
    check("unit.in_dungeon" in game_gd and "exterior_units" in game_gd,
          "unidades dentro no se dibujan ni seleccionan fuera")
    check("_card_target_id != &\"\"" in game_gd
          and "KEY_ESCAPE" in game_gd,
          "Esc cancela objetivo de carta antes que pausar")
    check("Pausa: reanuda (Espacio) para dar órdenes" in game_gd,
          "órdenes en pausa rechazadas con mensaje")
    event_bus_gd = (ROOT / "src/core/event_bus.gd").read_text(
        encoding="utf-8")
    for signal_name in ("dungeon_entered", "dungeon_unit_exited",
                        "dungeon_exited", "dungeon_wipe",
                        "dungeon_cleared", "dungeon_enemy_died",
                        "dungeon_chest_looted", "dungeon_trap_triggered",
                        "dungeon_trap_disabled", "dungeon_guardian_phase",
                        "dungeon_guardian_called",
                        "dungeon_guardian_slam_telegraphed",
                        "dungeon_guardian_slam", "draft_started",
                        "card_chosen", "card_discarded", "card_drawn",
                        "card_played", "relic_acquired",
                        "relic_exhausted_reward", "objective_completed",
                        "kingdom_level_up", "unit_level_up"):
        check(f"signal {signal_name}" in event_bus_gd
              and f"EventBus.{signal_name}.emit" in game_gd,
              f"señal Fase 5 en EventBus y reenviada: {signal_name}")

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

    # --- Sprites de Fase 5 obligatorios (docs/15) ---
    fase5_required = dict(FASE5_SPRITES)
    for icon in list(CARD_ICONS.values()) + list(RELIC_ICONS.values()):
        fase5_required[icon] = 256
    present5 = 0
    for name, size in sorted(fase5_required.items()):
        check(f"res://assets/sprites/{name}" in board_gd
              or f"res://assets/sprites/{name}" in hud_gd,
              f"ruta Fase 5 en código: {name}")
        p = ROOT / "assets" / "sprites" / name
        check(p.is_file() and p.stat().st_size > 5000,
              f"sprite Fase 5 presente: {name}")
        if p.is_file():
            present5 += 1
            if name in OPAQUE_TILES:
                check(png_opaque_tile_ok(p, size),
                      f"tile opaco {size}x{size} alfa mínimo 255: {name}")
            else:
                check(png_rgba_alpha_ok(p, size),
                      f"sprite Fase 5 PNG RGBA {size}x{size} con alfa "
                      f"real (esquinas transparentes): {name}")
    print(f"Sprites Fase 5 presentes: {present5}/"
          f"{len(fase5_required)} (33 de docs/15)")
    for type_id, sprite in sorted(GUARDIAN_SPRITES.items()):
        check(f'&"{type_id}": &"guardian_' in board_gd
              and sprite in board_gd,
              f"guardián por tipo de mazmorra: {type_id} -> {sprite}")
    for type_id, sprite in sorted(ENTRANCE_SPRITES.items()):
        check(f'&"dungeon_{type_id}": '
              f'"res://assets/sprites/{sprite}"' in board_gd,
              f"entrada por tipo: {type_id} -> {sprite}")
    check('&"building_gate": '
          '"res://assets/sprites/edificio_muralla_puerta.png"' in board_gd,
          "sprite de puerta reutilizado en BoardView")
    check('&"gate": 56.0' in board_gd,
          "tamaño de dibujo de puerta: 56 px")


    # --- Auditoría Fase 6: pantallas, ajustes, efectos y audio ---
    screens_gd = (ROOT / "src/ui/screens.gd").read_text(encoding="utf-8")
    theme_gd = (ROOT / "src/ui/dark_theme.gd").read_text(encoding="utf-8")
    audio_gd = (ROOT / "src/audio/audio_manager.gd").read_text(
        encoding="utf-8")
    state_gd = (ROOT / "src/core/game_state.gd").read_text(
        encoding="utf-8")
    for token in ("show_menu", "show_pause", "show_end",
                  "show_banner", "fade_transition", "Nueva partida",
                  "Continuar", "Opciones", "Créditos", "Salir",
                  "EL REINO RESISTE", "LA NIEBLA SE LO TRAGA",
                  "Controles reasignables", "Restaurar controles",
                  "fondo_menu_principal.png", "fondo_victoria.png",
                  "fondo_derrota.png", "emblema_mines_and_kingdoms.png",
                  "MOUSE_FILTER_STOP", "ScrollContainer",
                  "_apply_responsive"):
        check(token in screens_gd, f"pantallas Fase 6: {token}")
    for token in ("panel_style_textured", "panel_ui_oscuro.png",
                  "NotoSerifDisplay", "NotoSans", "FOCUS_NONE",
                  "style_slider", "style_check", "style_option",
                  "style_line_edit"):
        check(token in theme_gd or token in screens_gd,
              f"tema dark Fase 6: {token}")
    for token in ("music_volume", "sfx_volume", "ambience_volume",
                  "ui_volume", "game_speed_index", "quality",
                  "screen_shake", "floating_damage",
                  "ambient_particles", "rebind_action",
                  "reset_bindings", "user://settings.cfg",
                  "No es el guardado de partida de Fase 7"):
        check(token in state_gd, f"ajustes Fase 6: {token}")
    for token in ("MUSIC_PATHS", "AMBIENCE_PATHS", "SFX_PATHS",
                  "set_music_state", "set_ambience", "play_sfx",
                  "play_ui", "duck_music", "register_ui_tree",
                  "AudioServer.add_bus", "SFX_POOL_SIZE"):
        check(token in audio_gd, f"audio Fase 6: {token}")
    check('AudioManager="*res://src/audio/audio_manager.gd"'
          in project_text, "AudioManager registrado como autoload")
    check('theme/custom_font="res://assets/fonts/NotoSans-Regular.ttf"'
          in project_text, "fuente libre NotoSans en proyecto")
    for token in ("pause_requested", "options_requested",
                  "main_menu_requested", "speed_cycle_requested",
                  "RESOURCE_ICON_PATHS", "icono_pausa.png",
                  "icono_velocidad.png", "icono_ajustes.png",
                  "set_paused", "set_speed_label"):
        check(token in hud_gd, f"HUD Fase 6: {token}")
    for token in ("REGIÓN", "DarkTheme.GOLD", "DarkTheme.font()"):
        check(token in minimap_gd, f"minimapa Fase 6: {token}")
    for token in ("set_presentation_options", "spawn_burst",
                  "spawn_floating_text", "spawn_death_ghost",
                  "_spawn_ambient", "_spawn_movement_dust",
                  "_observe_hp", "_draw_effects", "quality_level",
                  "presentation_paused"):
        check(token in board_gd, f"efectos Fase 6: {token}")
    for token in ("_screens", "_screen_state", "_check_end_state",
                  "_end_stats", "_update_audio_state",
                  "AudioManager.set_music_state",
                  "AudioManager.play_sfx", "show_banner",
                  "fade_transition", "game_speed()",
                  "_on_speed_cycle_requested", "_shake"):
        check(token in game_gd, f"integración Fase 6: {token}")
    check("_screen_state != &\"playing\"" in game_gd,
          "menú/pausa/fin bloquean sim y órdenes")
    check("246" not in screens_gd, "pantallas sin cifras de prueba")

    # Arte UI Fase 6: dimensiones exactas y archivos reales.
    ui_assets = {
        "fondo_menu_principal.png": (1920, 1080),
        "fondo_victoria.png": (1920, 1080),
        "fondo_derrota.png": (1920, 1080),
        "emblema_mines_and_kingdoms.png": (1024, 1024),
        "panel_ui_oscuro.png": (1024, 640),
        "textura_piedra_oscura_tileable.png": (512, 512),
        "icono_pausa.png": (256, 256),
        "icono_ajustes.png": (256, 256),
        "icono_sonido.png": (256, 256),
        "icono_velocidad.png": (256, 256),
        "icono_cerrar.png": (256, 256),
    }
    for name, (width, height) in sorted(ui_assets.items()):
        path = ROOT / "assets" / "ui" / name
        ok = path.is_file() and path.stat().st_size > 5000
        if ok:
            data = path.read_bytes()[:26]
            ok = data[:8] == b"\x89PNG\r\n\x1a\n" and \
                struct.unpack(">II", data[16:24]) == (width, height)
        check(ok, f"arte UI Fase 6 {width}x{height}: {name}")
    for name in ("NotoSans-Regular.ttf", "NotoSans-Bold.ttf",
                 "NotoSerifDisplay-Bold.ttf",
                 "NotoSerifDisplay-ExtraBold.ttf",
                 "LICENCIA_OFL-1.1_Noto_copyright.txt"):
        path = ROOT / "assets" / "fonts" / name
        check(path.is_file() and path.stat().st_size > 1000,
              f"fuente/licencia Fase 6: {name}")

    # Audio Fase 6: OGG reales referenciados, duración con ffprobe
    # si está disponible; cabecera OggS siempre.
    import shutil
    audio_refs = sorted(set(re.findall(
        r"res://(assets/audio/[A-Za-z0-9_\-]+\.ogg)", audio_gd)))
    check(len(audio_refs) >= 30,
          f"audio referenciado en AudioManager: {len(audio_refs)}")
    ffprobe = shutil.which("ffprobe")
    for ref in audio_refs:
        path = ROOT / ref
        ok = path.is_file() and path.stat().st_size > 3000
        if ok:
            ok = path.read_bytes()[:4] == b"OggS"
        duration = -1.0
        if ok and ffprobe:
            probe = subprocess.run(
                [ffprobe, "-v", "error", "-show_entries",
                 "format=duration", "-of", "csv=p=0", str(path)],
                capture_output=True, text=True)
            try:
                duration = float(probe.stdout.strip())
            except ValueError:
                duration = -1.0
            ok = duration > 0.05
            if "/musica_" in ref or "/ambiente_" in ref:
                ok = ok and duration >= 20.0
        check(ok, f"audio OGG válido ({duration:.2f}s): {ref}")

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
    print("RESULTADO: OK — Fase 6 estructuralmente válida; pantallas, "
          "efectos y audio verificados; lógica sin regresión en Python")
    print("Limitación: sin Godot instalado no se validó importación, "
          "parseo/ejecución GDScript en motor, escena en ejecución ni "
          "exportación. Los sprites de Fases 4-5 están exigidos y "
          "verificados en disco; su escala/pivote en motor queda para "
          "la primera apertura en Godot 4.x.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
