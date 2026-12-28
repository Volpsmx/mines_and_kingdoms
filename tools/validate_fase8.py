#!/usr/bin/env python3
"""Validación de la Fase 8 de MINES & KINGDOMS (campaña, tutorial
y clímax) sobre Fases 0-7.

Comprueba con Python stdlib:
  1. Estructura de módulos y documentos (incluido
     docs/19-validacion-fase8.md y README en Fase 8).
  2. Archivos .gd (54, incluidos campaign_catalog/campaign_state),
     class_name únicos.
  3. Catálogo de campaña espejado GDScript <-> Python: 6 regiones
     con semilla/tamaño/densidad/oleadas/objetivos, pasos de
     tutorial y ayudas contextuales; dificultad creciente medida.
  4. Dragón espejado: constantes de combate, catálogo de jefe,
     debilidades y llamadas; sprite 768x768 RGBA, mapa de campaña
     e icono presentes.
  5. Integración sim/presentación: desbloqueos con motivo,
     objetivos, tutorial por acción, mapa de campaña, HUD de
     objetivos/tutorial, marcador y telegrafiado en tablero,
     música de jefe y fin de nivel/campaña.
  6. Guardado v3 espejado: migración v1->v2->v3, perfil de
     campaña, CampaignState en lista blanca de ambos lados y API
     de SaveManager usada correctamente por game.gd (sin los
     nombres latentes de Fase 7).
  7. Toda referencia res:// en código/config existe en disco.
  8. La suite Python completa pasa de verdad (subprocess):
     256 de Fases 1-7 + 22 de campaña = 278.

NO valida importación en Godot ni balance en partidas reales: en
esta máquina no hay Godot instalado (limitación en
docs/19-validacion-fase8.md).

Uso:  python3 tools/validate_fase8.py
Sale con código 0 si todo pasa, 1 si algo falla.
"""

import re
import struct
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
    "19-validacion-fase8.md",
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


def png_size(rel):
    path = ROOT / rel
    if not path.exists():
        return None
    data = path.read_bytes()[:33]
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    width, height = struct.unpack(">II", data[16:24])
    return width, height, data[25]  # bit depth, color type en 25


def main():
    # 1. Estructura y documentos.
    for module in MODULES:
        check((ROOT / "src" / module / "README.md").exists(),
              f"falta contrato src/{module}/README.md")
    for doc in DOCS:
        check((ROOT / "docs" / doc).exists(), f"falta docs/{doc}")
    check("Fase 8" in read("README.md"), "README raíz sin Fase 8")
    check("Fase 8" in read("docs/04-fases-y-entregables.md"),
          "docs/04 sin Fase 8")

    # 2. GDScript y class_name únicos.
    gd_files = sorted((ROOT / "src").rglob("*.gd"))
    check(len(gd_files) == 54,
          f"se esperaban 54 .gd, hay {len(gd_files)}")
    for rel in ("src/progression/campaign_catalog.gd",
                "src/progression/campaign_state.gd"):
        check((ROOT / rel).exists(), f"falta {rel}")
    class_names = {}
    for path in gd_files:
        text = path.read_text(encoding="utf-8")
        for name in re.findall(r"^class_name (\w+)", text, re.M):
            check(name not in class_names,
                  f"class_name duplicado {name}")
            class_names[name] = path
    check("CampaignCatalog" in class_names, "sin CampaignCatalog")
    check("CampaignState" in class_names, "sin CampaignState")

    # 3. Catálogo de campaña espejado.
    import campaign_reference as camp
    catalog = read("src/progression/campaign_catalog.gd")
    state_gd = read("src/progression/campaign_state.gd")
    scores = [camp.difficulty_score(x) for x in camp.LEVEL_ORDER]
    check(scores == sorted(scores) and scores[0] < scores[-1],
          "dificultad de campaña no creciente")
    for level_id in camp.LEVEL_ORDER:
        level = camp.LEVELS[level_id]
        check(f'&"{level_id}"' in catalog,
              f"región {level_id} no espejada")
        for key in ("seed", "width", "height", "density_percent",
                    "wave_percent", "first_wave_tick",
                    "dungeon_count", "fauna_cap_bonus"):
            check(re.search(rf'"{key}": {level[key]}\b', catalog)
                  is not None,
                  f"{level_id}.{key}={level[key]} no espejado")
        for kind, target in level["objectives"]:
            check(f'&"{kind}"' in catalog,
                  f"objetivo {kind} no espejado")
        for building_id in level["allowed_buildings"]:
            check(f'&"{building_id}"' in catalog,
                  f"edificio {building_id} no en catálogo")
    for event in camp.TUTORIAL_EVENTS:
        check(f'&"{event}"' in catalog,
              f"paso de tutorial {event} no espejado")
    for hint in camp.CONTEXT_HINTS:
        check(f'&"{hint}"' in catalog,
              f"ayuda {hint} no espejada")
    for token in ("complete_level", "note_tutorial_event",
                  "skip_tutorial", "note_hint", "MAX_CARRIED_CARDS"):
        check(token in state_gd, f"CampaignState sin {token}")

    # 4. Dragón espejado y arte.
    import combat_reference as combat
    combat_gd = read("src/combat/combat_system.gd")
    boss_gd = read("src/bosses/boss_catalog.gd")
    for name in ("DRAGON_GROUNDED_TICKS", "DRAGON_FLIGHT_TICKS",
                 "DRAGON_BREATH_PERIOD_TICKS",
                 "DRAGON_BREATH_FURY_PERIOD_TICKS",
                 "DRAGON_BREATH_TELEGRAPH_TICKS",
                 "DRAGON_BREATH_RADIUS_MILLI", "DRAGON_BREATH_DAMAGE",
                 "DRAGON_BREATH_BUILDING_DAMAGE",
                 "DRAGON_LAND_RADIUS_MILLI", "DRAGON_LAND_DAMAGE",
                 "DRAGON_FURY_DAMAGE_BONUS",
                 "DRAGON_GROUNDED_ARMOR_PENALTY",
                 "DRAGON_FLYING_ARMOR_BONUS", "DRAGON_LANCER_BONUS",
                 "DRAGON_ARCHER_BONUS", "DRAGON_MAGE_BONUS"):
        value = getattr(combat, name)
        check(re.search(rf"{name}: int = {value}\b", combat_gd)
              is not None, f"{name}={value} no espejado")
    dragon = combat.BOSS_CATALOG["dragon_ceniza"]
    check('&"dragon_ceniza"' in boss_gd, "dragón no en BossCatalog")
    check(re.search(rf'"hp": {dragon["hp"]}\b', boss_gd) is not None,
          "PV del dragón no espejados")
    check("Vharok, la Corona de Ceniza" in boss_gd,
          "nombre del dragón no espejado")
    size = png_size("assets/sprites/jefe_dragon_ceniza.png")
    check(size is not None and size[0] == 768 and size[1] == 768,
          f"sprite dragón no 768x768: {size}")
    check(size is not None and size[2] == 6,
          "sprite dragón sin alfa RGBA (color type 6)")
    size = png_size("assets/sprites/icono_region_campana.png")
    check(size is not None and size[0] == 256 and size[1] == 256,
          f"icono región no 256x256: {size}")
    map_path = ROOT / "assets/ui/fondo_mapa_campana.webp"
    check(map_path.exists() and map_path.stat().st_size > 50000,
          "fondo de mapa de campaña ausente o diminuto")

    # 5. Integración sim/presentación.
    sim = read("src/world/settlement_sim.gd")
    for token in ("locked_by_campaign", "_campaign_check",
                  "campaign_status", "_dragon_schedule_step",
                  "_dragon_step", "_dragon_breath_impact",
                  "_note_tutorial", "_note_hint",
                  "dragon_defeated", "campaign_level_completed"):
        check(token in sim, f"sim sin {token}")
    game = read("src/world/game.gd")
    for token in ("_show_campaign_map", "_on_campaign_level_requested",
                  "_update_campaign_hud", "_tutorial_target_cell",
                  "_on_sim_dragon_arrived", "show_campaign_end",
                  "load_campaign_profile", "save_campaign_profile",
                  "note_flag_placed"):
        check(token in game, f"game.gd sin {token}")
    screens = read("src/ui/screens.gd")
    for token in ("campaign_map_requested", "campaign_level_requested",
                  "campaign_next_requested", "campaign_retry_requested",
                  "show_campaign", "show_campaign_end",
                  "fondo_mapa_campana.webp",
                  "icono_region_campana.png"):
        check(token in screens, f"screens.gd sin {token}")
    hud = read("src/ui/hud.gd")
    for token in ("tutorial_skip_requested", "update_campaign",
                  "set_campaign_locked_buildings"):
        check(token in hud, f"hud.gd sin {token}")
    board = read("src/world/board_view.gd")
    for token in ("jefe_dragon_ceniza.png", "dragon_ceniza\": 152.0",
                  "_draw_dragon_breath_telegraph",
                  "_draw_tutorial_marker", "tutorial_cell"):
        check(token in board, f"board_view.gd sin {token}")
    gen = read("src/generation/world_generator.gd")
    check("bias" in gen and "bias_elevation" in gen,
          "world_generator sin sesgo de bioma")
    check("bias" in read("src/generation/match_generator.gd"),
          "match_generator sin sesgo")

    # 6. Guardado v3 y API correcta.
    import save_reference as save_ref
    codec = read("src/save_system/save_codec.gd")
    manager = read("src/save_system/save_manager.gd")
    check(save_ref.SAVE_VERSION == 3, "espejo no está en v3")
    check(re.search(r"SAVE_VERSION: int = 3\b", codec) is not None,
          "codec no está en v3")
    for token in ("migrate_v2_to_v3", "V2_SIM_DEFAULTS",
                  "campaign_to_document", "campaign_from_document",
                  '"CampaignState"'):
        check(token in codec, f"codec sin {token}")
    for token in ("save_campaign_profile", "load_campaign_profile",
                  "campaign.json"):
        check(token in manager, f"manager sin {token}")
    check("CampaignState" in save_ref.CLASSES,
          "CampaignState fuera de lista blanca Python")
    for bad in ("save_to_slot", "load_from_slot", "cell_discovered",
                "state_changed.connect"):
        check(bad not in game,
              f"game.gd aún usa API latente {bad}")
    check("_save_manager.save_slot(" in game,
          "game.gd no usa save_slot real")
    check("_save_manager.load_slot(" in game,
          "game.gd no usa load_slot real")
    check("_minimap.setup(_world, _registry)" in game,
          "game.gd no usa minimap.setup real")

    # 7. Referencias res:// existentes.
    refs = set()
    for path in list((ROOT / "src").rglob("*.gd")) + [
            ROOT / "project.godot", ROOT / "export_presets.cfg"]:
        if not path.exists():
            continue
        for ref in re.findall(r'res://([^"\s\)]+)',
                              path.read_text(encoding="utf-8")):
            refs.add(ref)
    for ref in sorted(refs):
        check((ROOT / ref).exists(), f"referencia rota res://{ref}")

    # 8. Suite Python completa.
    result = subprocess.run(
        [sys.executable, "-m", "unittest", "discover",
         "-p", "test_*.py"],
        cwd=ROOT / "tests" / "reference",
        capture_output=True, text=True, timeout=1200)
    output = result.stdout + result.stderr
    match = re.search(r"Ran (\d+) tests", output)
    check(result.returncode == 0,
          "suite Python falló:\n" + output[-2000:])
    check(match is not None and int(match.group(1)) >= 278,
          f"suite Python con {match.group(1) if match else '?'} "
          "tests, se esperaban >= 278")
    if match:
        print(f"suite Python: {match.group(1)} tests OK")

    print(f"checks: {CHECKS}, fallos: {len(FAILURES)}")
    for failure in FAILURES:
        print("FALLO:", failure)
    return 1 if FAILURES else 0


if __name__ == "__main__":
    sys.exit(main())
