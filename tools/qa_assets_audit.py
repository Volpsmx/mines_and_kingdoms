#!/usr/bin/env python3
"""QA Fase 9 — presentación / arte / audio / interfaz (estático + archivos).

Sin Godot: verifica en disco y en código lo que no necesita motor.

  * Referencias res:// desde código/config/escena: todas existen.
  * Manifiesto de sprites (docs/10, 13, 15, 19): 109 piezas con lienzo
    exacto; tiles opacos (alfa mínimo 255); el resto con transparencia
    real (esquinas alfa 0, fracción transparente y contenido opaco).
  * Halos graves de chroma key: píxeles semitransparentes (8<=alfa<=247)
    con color de clave magenta (R>120, B>90, R-G>70, B-G>40 y R>=B-15:
    la clave generada es rosada R>B; el cristal morado legítimo es B>>R,
    distinción ya usada en el procesado de Fase 5) o verde
    (G>120, G-R>70, G-B>70). Umbral de ERROR documentado: >0,5 % del
    lienzo (el máximo histórico aceptado en Fase 3 fue <0,5 %, 281 px;
    Fases 4-5 quedaron en 0-5 px). AVISO si >0,1 % o >60 px.
    Además, magenta opaco saturado (R>200, G<80, B>150) >20 px = error:
    ningún sprite del set es magenta opaco.
  * Iconos mapeados: cartas/reliquias/unidades (hud.gd) y
    militares/enemigos/jefes/criaturas/guardianes (board_view.gd)
    contra los ids de los catálogos; sin duplicados dentro de cada mapa.
  * Arte no usado por el juego inventariado con tamaño (originales,
    hojas de contacto, piezas de manifiesto sin referencia) y cobertura
    del exclude_filter de los presets de exportación.
  * Audio: 36 OGG del manifiesto, decodificación completa con ffmpeg
    (si falta, cabecera OggS/Vorbis), duración/canales/sample rate
    contra assets/audio/MANIFIESTO_AUDIO_FASE6.md, peak sin clipping
    (error si peak >= -0,3 dBFS o hay muestras >=0,999), silencio
    inicial (error >0,25 s a -60 dB), salto último->primero en loops
    de música/ambiente (error >0,15; aviso >0,06) comparado con el
    salto interno p99.9, y referencias código<->disco en ambos sentidos.
  * Fuentes Noto + licencia OFL; iconos de app en tamaños declarados.
  * Interfaz estática: mouse_filter (paneles/overlays STOP, decoración
    IGNORE), focus_mode FOCUS_NONE en interactivos (LineEdit de semilla
    FOCUS_ALL a propósito), emulación ratón/táctil desactivada, escala
    UI y contraste conectados (opción -> GameState -> aplicación),
    objetivos táctiles >=40 px donde el código fija el tamaño, y
    reinicio limpio al nueva partida (presencia de los reseteos y
    variables de estado no reasignadas en _new_game como aviso).

Uso: python3 tools/qa_assets_audit.py [--json]
Salida: resumen + errores/avisos con archivo/línea. Código 1 si hay
errores, 0 si solo hay avisos justificados.
"""
from __future__ import annotations

import json
import math
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ERRORS: list[str] = []
WARNINGS: list[str] = []
STATS: dict = {}


def err(msg: str) -> None:
    ERRORS.append(msg)


def warn(msg: str) -> None:
    WARNINGS.append(msg)


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


def line_of(text: str, needle: str) -> int:
    idx = text.find(needle)
    return text.count("\n", 0, idx) + 1 if idx >= 0 else 0


# ---------------------------------------------------------------- manifiesto
# nombre -> (lienzo, opaco). Docs 10 (61) + 13 (13) + 15 (33) + 19 (2).
SPRITES: dict[str, tuple[int, bool]] = {}


def _add(names: str, size: int, opaque: bool = False) -> None:
    for n in names.split():
        SPRITES[n] = (size, opaque)


_add("edificio_centro_mando jefe_vorath guardian_cripta guardian_mina "
     "guardian_pantano guardian_tumba", 512)
_add("jefe_dragon_ceniza", 768)
_add("edificio_casa edificio_almacen edificio_granja edificio_herreria "
     "edificio_taller edificio_mina edificio_torre_vigilancia "
     "edificio_torre_defensa edificio_muralla_recta "
     "edificio_muralla_esquina edificio_muralla_puerta edificio_cuartel "
     "edificio_campamento mazmorra_cripta_bosque mazmorra_mina_abandonada "
     "mazmorra_templo_pantano mazmorra_tumba_desierto", 384)
_add("terreno_pradera terreno_camino_piedra terreno_agua "
     "terreno_costa_arena terreno_desierto terreno_nieve terreno_pantano "
     "mazmorra_suelo mazmorra_muro", 256, opaque=True)
_add("decoracion_arbol_frondoso_1 decoracion_arbol_frondoso_2 "
     "decoracion_arbol_frondoso_3 decoracion_pino_1 decoracion_pino_2 "
     "decoracion_roca_grande decoracion_montana_nevada decoracion_arbustos "
     "recurso_madera recurso_piedra recurso_hierro recurso_oro "
     "recurso_alimentos recurso_cristal_magico "
     "unidad_trabajador unidad_trabajador_troncos unidad_trabajador_pico "
     "unidad_lenador unidad_minero unidad_granjero unidad_herrero "
     "unidad_constructor unidad_capataz personaje_cazador unidad_guardia "
     "unidad_anciano unidad_mercader unidad_aldeana unidad_nino "
     "criatura_ciervo_sombrio criatura_jabali_acorazado "
     "criatura_lobo_niebla criatura_arana_pantano criatura_cuervo_carronero "
     "criatura_sapo_pantano criatura_cabra_montana criatura_zorro_dos_colas "
     "criatura_tortuga_roca criatura_gusano_desierto criatura_luminiscente "
     "unidad_guerrero unidad_arquero unidad_explorador unidad_lancero "
     "unidad_caballeria unidad_mago "
     "enemigo_trasgo enemigo_orco enemigo_esqueleto enemigo_troll "
     "enemigo_arana enemigo_bestia "
     "mazmorra_cofre mazmorra_trampa mazmorra_salida "
     "carta_raciones_ceniza carta_tala_urgente carta_cantera_viva "
     "carta_marcha_vigilia carta_ojos_cuervo carta_remiendos_guerra "
     "carta_juramento_hierro carta_flechas_tejo carta_cosecha_negra "
     "carta_muro_espinas carta_corazon_mina carta_amanecer_sangriento "
     "reliquia_ojo_vorath reliquia_corona_raices reliquia_corazon_piedra "
     "reliquia_colmillo_sombraulla reliquia_moneda_rey_muerto "
     "reliquia_campana_niebla reliquia_llave_profundidades "
     "reliquia_velo_ceniza icono_region_campana", 256)

# archivo -> ((ancho, alto), opaco, esquinas_transparentes)
UI_ART: dict[str, tuple[tuple[int, int], bool, bool]] = {
    "assets/ui/fondo_menu_principal.webp": ((1920, 1080), True, False),
    "assets/ui/fondo_victoria.webp": ((1920, 1080), True, False),
    "assets/ui/fondo_derrota.webp": ((1920, 1080), True, False),
    "assets/ui/fondo_mapa_campana.webp": ((1920, 1080), True, False),
    "assets/ui/emblema_mines_and_kingdoms.webp": ((1024, 1024), False, True),
    "assets/ui/panel_ui_oscuro.png": ((1024, 640), True, False),
    "assets/ui/textura_piedra_oscura_tileable.png": ((512, 512), True, False),
    "assets/ui/icono_pausa.png": ((256, 256), False, True),
    "assets/ui/icono_ajustes.png": ((256, 256), False, True),
    "assets/ui/icono_sonido.png": ((256, 256), False, True),
    "assets/ui/icono_velocidad.png": ((256, 256), False, True),
    "assets/ui/icono_cerrar.png": ((256, 256), False, True),
    "assets/ui/icono_app_192.png": ((192, 192), False, False),
    "assets/ui/icono_app_512.png": ((512, 512), False, False),
    "assets/ui/icono_app_adaptive_432.png": ((432, 432), False, False),
}

REVIEW_ART = {  # material de revisión, no lo carga el juego (docs/10, 15)
    "hoja_contacto_pradera.png", "hoja_contacto_oscuro.png",
    "hoja_contacto_fase4_pradera.png", "hoja_contacto_fase4_oscuro.png",
    "hoja_contacto_fase5_pradera.png", "hoja_contacto_fase5_oscuro.png",
    "escena_prueba_pueblo.png", "composicion_interior_mazmorra_fase5.png",
}


# ---------------------------------------------------------------- referencias
def collect_refs() -> dict[str, list[str]]:
    """res:// literales en código, config y escena -> dónde se citan."""
    refs: dict[str, list[str]] = {}
    sources = sorted((ROOT / "src").rglob("*.gd")) + [
        ROOT / "src/world/game.tscn", ROOT / "project.godot",
        ROOT / "export_presets.cfg"]
    for path in sources:
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        for m in re.finditer(r'res://([A-Za-z0-9_./-]+)', text):
            rel = m.group(1).rstrip(".")
            where = f"{path.relative_to(ROOT)}:{text.count(chr(10), 0, m.start()) + 1}"
            refs.setdefault(rel, []).append(where)
    return refs


def check_refs(refs: dict[str, list[str]]) -> None:
    missing = 0
    for rel, wheres in sorted(refs.items()):
        if not (ROOT / rel).exists():
            err(f"referencia rota res://{rel} citada en {wheres[0]}")
            missing += 1
    STATS["referencias_res"] = len(refs)
    STATS["referencias_rotas"] = missing
    by_ext: dict[str, int] = {}
    for rel in refs:
        by_ext[Path(rel).suffix] = by_ext.get(Path(rel).suffix, 0) + 1
    STATS["referencias_por_extension"] = by_ext


# ---------------------------------------------------------------- imágenes
def image_stats(path: Path):
    """(tamaño, modo, alfa_min, esquinas, frac_transp, frac_opaco, halo, magenta_opaco)"""
    import numpy as np
    from PIL import Image
    with Image.open(path) as im:
        im.load()
        size, mode = im.size, im.mode
        rgba = np.asarray(im.convert("RGBA")).astype(np.int16)
    a = rgba[:, :, 3]
    r, g, b = rgba[:, :, 0], rgba[:, :, 1], rgba[:, :, 2]
    corners = [int(a[0, 0]), int(a[0, -1]), int(a[-1, 0]), int(a[-1, -1])]
    semi = (a >= 8) & (a <= 247)
    magenta_key = ((r > 120) & (b > 90) & (r - g > 70) & (b - g > 40)
                   & (r >= b - 15))  # clave rosada; cristal morado: B>>R
    green_key = (g > 120) & (g - r > 70) & (g - b > 70)
    halo = int((semi & (magenta_key | green_key)).sum())
    magenta_opaque = int(((a > 247) & (r > 200) & (g < 80) & (b > 150)).sum())
    return {
        "size": size, "mode": mode, "alpha_min": int(a.min()),
        "corners": corners,
        "frac_transp": float((a < 8).mean()),
        "frac_opaque": float((a > 247).mean()),
        "halo": halo, "magenta_opaque": magenta_opaque,
        "bbox_touches": bool((a[0, :] > 8).any() or (a[-1, :] > 8).any()
                             or (a[:, 0] > 8).any() or (a[:, -1] > 8).any()),
    }


def check_image(rel: str, expected: tuple[int, int], opaque: bool,
                corners_transp: bool, halo_check: bool = True) -> dict | None:
    path = ROOT / rel
    if not path.exists():
        err(f"falta {rel}")
        return None
    try:
        st = image_stats(path)
    except Exception as exc:  # archivo corrupto / no decodifica
        err(f"{rel} no decodifica: {exc}")
        return None
    if st["size"] != expected:
        err(f"{rel}: lienzo {st['size']} != esperado {expected}")
    if opaque:
        if st["alpha_min"] != 255:
            err(f"{rel}: tile/fondo debe ser opaco, alfa mínimo {st['alpha_min']}")
    else:
        if st["frac_transp"] < 0.01:
            err(f"{rel}: sin transparencia real (frac. transparente "
                f"{st['frac_transp']:.3f})")
        if st["frac_opaque"] < 0.03:
            err(f"{rel}: contenido opaco casi vacío ({st['frac_opaque']:.3f})")
        if corners_transp and any(c != 0 for c in st["corners"]):
            err(f"{rel}: esquinas no transparentes {st['corners']}")
    if halo_check and not opaque:
        canvas = expected[0] * expected[1]
        frac = st["halo"] / canvas
        if frac > 0.005:
            err(f"{rel}: halo grave de clave {st['halo']} px "
                f"({frac:.2%} del lienzo > 0,5 %)")
        elif frac > 0.001 or st["halo"] > 60:
            warn(f"{rel}: halo de clave {st['halo']} px ({frac:.3%} del lienzo)")
        if st["magenta_opaque"] > 20:
            err(f"{rel}: {st['magenta_opaque']} px magenta opaco saturado")
    return st


def check_sprites() -> None:
    halos = {}
    checked = 0
    for name, (size, opaque) in sorted(SPRITES.items()):
        rel = f"assets/sprites/{name}.png"
        st = check_image(rel, (size, size), opaque, corners_transp=not opaque)
        if st:
            checked += 1
            if not opaque:
                halos[name] = st["halo"]
    STATS["sprites_manifiesto"] = len(SPRITES)
    STATS["sprites_comprobados"] = checked
    STATS["sprites_opacos"] = sum(1 for _, o in SPRITES.values() if o)
    STATS["halo_max"] = max(halos.items(), key=lambda kv: kv[1]) if halos else None
    STATS["halo_total_px"] = sum(halos.values())
    STATS["halos_top"] = sorted(halos.items(), key=lambda kv: -kv[1])[:8]
    # PNG en la raíz de sprites que no están en el manifiesto ni son revisión
    extra = []
    for p in sorted((ROOT / "assets/sprites").glob("*.png")):
        if p.stem not in SPRITES and p.name not in REVIEW_ART:
            extra.append(p.name)
    if extra:
        warn(f"sprites fuera de manifiesto y de revisión: {extra}")
    STATS["sprites_revision"] = sorted(
        n for n in REVIEW_ART if (ROOT / "assets/sprites" / n).exists())


def check_ui_art() -> None:
    for rel, (size, opaque, corners) in sorted(UI_ART.items()):
        check_image(rel, size, opaque, corners_transp=corners)
    STATS["arte_ui_comprobado"] = len(UI_ART)


# ---------------------------------------------------------------- mapeos
def parse_dict_map(text: str, const_name: str) -> dict[str, str]:
    m = re.search(rf"const {const_name}[^=]*=\s*\{{(.*?)\n\}}", text, re.S)
    if not m:
        return {}
    return dict(re.findall(r'&"([^"]+)":\s*"res://([^"]+)"', m.group(1)))


def catalog_ids(rel: str) -> list[str]:
    return re.findall(r'"id":\s*&"([^"]+)"', read(rel))


def check_mappings() -> None:
    hud = read("src/ui/hud.gd")
    board = read("src/world/board_view.gd")
    sprite_paths = parse_dict_map(board, "SPRITE_PATHS")
    groups = [
        ("cartas", catalog_ids("src/cards/card_catalog.gd"),
         parse_dict_map(hud, "CARD_ICON_PATHS")),
        ("reliquias", catalog_ids("src/relics/relic_catalog.gd"),
         parse_dict_map(hud, "RELIC_ICON_PATHS")),
        ("unidades", catalog_ids("src/military/unit_catalog.gd"),
         parse_dict_map(hud, "UNIT_ICON_PATHS")),
        ("unidades_board", catalog_ids("src/military/unit_catalog.gd"),
         {k.removeprefix("military_"): v for k, v in sprite_paths.items()
          if k.startswith("military_")}),
        ("enemigos", catalog_ids("src/enemies/enemy_catalog.gd"),
         {k.removeprefix("enemy_"): v for k, v in sprite_paths.items()
          if k.startswith("enemy_")}),
        ("jefes", catalog_ids("src/bosses/boss_catalog.gd"),
         {k.removeprefix("boss_"): v for k, v in sprite_paths.items()
          if k.startswith("boss_")}),
        ("criaturas", catalog_ids("src/enemies/fauna_catalog.gd"),
         {k.removeprefix("creature_"): v for k, v in sprite_paths.items()
          if k.startswith("creature_")}),
    ]
    summary = {}
    for name, ids, mapping in groups:
        for cid in ids:
            if cid not in mapping:
                err(f"mapeo {name}: id '{cid}' sin icono/sprite")
            elif not (ROOT / mapping[cid]).exists():
                err(f"mapeo {name}: '{cid}' -> {mapping[cid]} no existe")
        files = [mapping[c] for c in ids if c in mapping]
        if len(files) != len(set(files)):
            err(f"mapeo {name}: archivos duplicados entre ids {files}")
        summary[name] = f"{len(ids)} ids / {len(mapping)} entradas"
    # Guardianes: mapa semántico tipo de mazmorra -> clave de sprite
    gm = re.search(r"const GUARDIAN_SPRITE_KEYS[^=]*=\s*\{(.*?)\n\}", board, re.S)
    guardians = dict(re.findall(r'&"([^"]+)":\s*&"([^"]+)"', gm.group(1))) if gm else {}
    for dungeon, key in guardians.items():
        if key not in sprite_paths or not (ROOT / sprite_paths[key]).exists():
            err(f"guardián {dungeon}: clave {key} sin sprite en disco")
    summary["guardianes"] = f"{len(guardians)} tipos"
    # Edificios/recursos del HUD
    building_icons = parse_dict_map(hud, "BUILDING_ICON_PATHS")
    for key, rel in building_icons.items():
        if not (ROOT / rel).exists():
            err(f"BUILDING_ICON_PATHS[{key}] -> {rel} no existe")
    summary["BUILDING_ICON_PATHS"] = f"{len(building_icons)} entradas"
    res_block = re.search(r"const RESOURCE_ICON_PATHS.*?\{(.*?)\n\}",
                          hud, re.S)
    resource_icons = re.findall(r'\d+:\s*"res://([^"]+)"',
                                res_block.group(1)) if res_block else []
    for rel in resource_icons:
        if not (ROOT / rel).exists():
            err(f"RESOURCE_ICON_PATHS -> {rel} no existe")
    summary["RESOURCE_ICON_PATHS"] = f"{len(resource_icons)} entradas"
    STATS["mapeos"] = summary


# ---------------------------------------------------------------- arte no usado
def check_unused_art(refs: dict[str, list[str]]) -> None:
    used = set(refs)
    cats: dict[str, list[tuple[str, int]]] = {
        "originales": [], "revision": [], "manifiesto_sin_uso": [],
        "ui_sin_uso": [], "otro": [],
    }
    for base in ("assets/sprites", "assets/ui"):
        for p in sorted((ROOT / base).rglob("*")):
            if not p.is_file() or p.suffix.lower() not in (
                    ".png", ".webp", ".jpg", ".jpeg"):
                continue
            rel = str(p.relative_to(ROOT))
            if rel in used:
                continue
            if "/originales/" in rel:
                cats["originales"].append((rel, p.stat().st_size))
            elif p.name in REVIEW_ART:
                cats["revision"].append((rel, p.stat().st_size))
            elif base == "assets/sprites" and p.stem in SPRITES:
                cats["manifiesto_sin_uso"].append((rel, p.stat().st_size))
            elif base == "assets/ui":
                cats["ui_sin_uso"].append((rel, p.stat().st_size))
            else:
                cats["otro"].append((rel, p.stat().st_size))
    STATS["arte_no_usado"] = {
        k: {"archivos": len(v), "mb": round(sum(s for _, s in v) / 1e6, 2),
            "detalle": [(r, round(s / 1e6, 3)) for r, s in v]}
        for k, v in cats.items()}
    # Cobertura del exclude_filter en los 4 presets
    presets = read("export_presets.cfg")
    filters = re.findall(r'exclude_filter="([^"]*)"', presets)
    STATS["presets_exclude_filter"] = len(filters)
    for i, f in enumerate(filters):
        for needle in ("assets/sprites/originales/", "hoja_contacto",
                       "escena_prueba_pueblo", "composicion_interior"):
            if needle not in f:
                err(f"preset {i}: exclude_filter no cubre '{needle}'")
    if filters and "originales/*" in filters[0]:
        warn("exclude_filter usa 'assets/sprites/originales/*': verificar en "
             "la exportación real que el comodín excluye también los "
             "subdirectorios (clave_clara_descartada/, fase8/, "
             "ui_fase6_png/); si no, usar 'originales/**' o patrones por "
             "subdirectorio")
    shipped = cats["manifiesto_sin_uso"] + cats["ui_sin_uso"] + cats["otro"]
    if shipped:
        warn("arte sin referencia que SÍ entraría en el paquete (no está en "
             f"exclude_filter): {[(r, round(s/1e6,2)) for r, s in shipped]} "
             f"total {sum(s for _, s in shipped)/1e6:.2f} MB")


# ---------------------------------------------------------------- audio
def audio_manifest() -> dict[str, dict]:
    """Tabla del manifiesto Fase 6: archivo -> duración/canales/peak/RMS."""
    text = read("assets/audio/MANIFIESTO_AUDIO_FASE6.md")
    out = {}
    for m in re.finditer(
            r"\| `([a-z0-9_]+\.ogg)` \| ([\d.]+) \| (\d) \| (-?[\d.]+) \| "
            r"(-?[\d.]+) \|", text):
        out[m.group(1)] = {"dur": float(m.group(2)), "ch": int(m.group(3)),
                           "peak_db": float(m.group(4)),
                           "rms_db": float(m.group(5))}
    return out


def decode_ogg(path: Path):
    """Decodifica con ffmpeg a float32 interleaved; None si no hay ffmpeg."""
    if not shutil.which("ffmpeg"):
        return None
    proc = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le",
         "-acodec", "pcm_f32le", "-"],
        capture_output=True, timeout=120)
    if proc.returncode != 0 or not proc.stdout:
        raise RuntimeError(proc.stderr.decode(errors="replace")[:200])
    import numpy as np
    return np.frombuffer(proc.stdout, dtype=np.float32)


def probe_ogg(path: Path) -> dict:
    if shutil.which("ffprobe"):
        proc = subprocess.run(
            ["ffprobe", "-v", "error", "-select_streams", "a:0",
             "-show_entries", "stream=codec_name,sample_rate,channels",
             "-show_entries", "format=duration", "-of", "json", str(path)],
            capture_output=True, text=True, timeout=60)
        data = json.loads(proc.stdout or "{}")
        stream = (data.get("streams") or [{}])[0]
        return {"codec": stream.get("codec_name"),
                "sr": int(stream.get("sample_rate") or 0),
                "ch": int(stream.get("channels") or 0),
                "dur": float((data.get("format") or {}).get("duration") or 0)}
    head = path.read_bytes()[:64]
    return {"codec": "vorbis" if b"vorbis" in path.read_bytes()[:4096] else "?",
            "sr": 0, "ch": 0, "dur": 0.0, "ogg": head[:4] == b"OggS"}


def check_audio(refs: dict[str, list[str]]) -> None:
    import numpy as np
    manifest = audio_manifest()
    on_disk = {p.name for p in (ROOT / "assets/audio").glob("*.ogg")}
    referenced = {Path(r).name for r in refs if r.startswith("assets/audio/")}
    STATS["audio_manifiesto"] = len(manifest)
    STATS["audio_en_disco"] = len(on_disk)
    STATS["audio_referenciados"] = len(referenced)
    for name in sorted(set(manifest) - on_disk):
        err(f"audio del manifiesto ausente en disco: {name}")
    for name in sorted(on_disk - set(manifest)):
        err(f"audio en disco fuera del manifiesto: {name}")
    for name in sorted(referenced - on_disk):
        err(f"audio referenciado en código y ausente: {name}")
    for name in sorted(on_disk - referenced):
        err(f"audio en disco sin referencia en código: {name}")
    rows = []
    for name in sorted(on_disk):
        path = ROOT / "assets/audio" / name
        info = probe_ogg(path)
        exp = manifest.get(name, {})
        if info["codec"] != "vorbis":
            err(f"{name}: codec {info['codec']} != vorbis")
        if info["sr"] and info["sr"] != 44100:
            err(f"{name}: sample rate {info['sr']} != 44100")
        if exp and info["ch"] and info["ch"] != exp["ch"]:
            err(f"{name}: canales {info['ch']} != manifiesto {exp['ch']}")
        if exp and info["dur"] and abs(info["dur"] - exp["dur"]) > 0.06:
            err(f"{name}: duración {info['dur']:.2f}s != manifiesto "
                f"{exp['dur']:.2f}s")
        row = {"archivo": name, "dur": round(info["dur"], 2),
               "ch": info["ch"], "sr": info["sr"]}
        try:
            samples = decode_ogg(path)
        except Exception as exc:
            err(f"{name}: ffmpeg no decodifica: {exc}")
            samples = None
        if samples is not None and info["ch"]:
            frames = samples.reshape(-1, info["ch"]).astype(np.float64)
            peak = float(np.abs(frames).max())
            peak_db = 20 * math.log10(peak) if peak > 0 else -999.0
            rms_db = 20 * math.log10(float(np.sqrt((frames ** 2).mean())))
            clipping = int((np.abs(frames) >= 0.999).sum())
            mono = np.abs(frames).max(axis=1)
            above = np.nonzero(mono > 0.001)[0]  # -60 dBFS
            lead = float(above[0]) / 44100 if len(above) else 0.0
            trail = float(len(mono) - 1 - above[-1]) / 44100 if len(above) else 0.0
            row.update({"peak_db": round(peak_db, 2),
                        "rms_db": round(rms_db, 2), "clipping": clipping,
                        "silencio_inicial_s": round(lead, 3),
                        "silencio_final_s": round(trail, 3)})
            if clipping or peak_db >= -0.3:
                err(f"{name}: clipping/peak {peak_db:.2f} dBFS, "
                    f"{clipping} muestras >=0,999")
            if lead > 0.25:
                err(f"{name}: silencio inicial {lead:.3f}s > 0,25s")
            elif lead > 0.05:
                warn(f"{name}: silencio inicial {lead:.3f}s")
            if exp and abs(peak_db - exp["peak_db"]) > 0.6:
                warn(f"{name}: peak medido {peak_db:.2f} dBFS difiere del "
                     f"manifiesto {exp['peak_db']:.2f}")
            if name.startswith(("musica_", "ambiente_")):
                jump = float(np.abs(frames[0] - frames[-1]).max())
                internal = np.abs(np.diff(frames, axis=0)).max(axis=1)
                p999 = float(np.percentile(internal, 99.9))
                row.update({"loop_salto": round(jump, 4),
                            "salto_interno_p999": round(p999, 4)})
                if jump > 0.15:
                    err(f"{name}: salto de loop último->primero {jump:.4f} "
                        f"> 0,15 (click probable)")
                elif jump > 0.06:
                    warn(f"{name}: salto de loop {jump:.4f} "
                         f"(p99.9 interno {p999:.4f})")
        rows.append(row)
    STATS["audio"] = rows
    peaks = [r["peak_db"] for r in rows if "peak_db" in r]
    loops = [(r["archivo"], r["loop_salto"]) for r in rows if "loop_salto" in r]
    STATS["audio_peak_max_db"] = max(peaks) if peaks else None
    STATS["audio_loops"] = loops
    STATS["audio_total_mb"] = round(
        sum((ROOT / "assets/audio" / n).stat().st_size for n in on_disk) / 1e6, 2)
    # Loop activado en código para música/ambiente, no para SFX
    mgr = read("src/audio/audio_manager.gd")
    if mgr.count(".loop = true") < 2:
        err("audio_manager.gd: loop no activado para música y ambiente")
    STATS["audio_loop_en_codigo"] = mgr.count(".loop = true")


# ---------------------------------------------------------------- fuentes/iconos
def check_fonts_icons() -> None:
    fonts = ["NotoSans-Regular.ttf", "NotoSans-Bold.ttf",
             "NotoSerifDisplay-Bold.ttf", "NotoSerifDisplay-ExtraBold.ttf"]
    for name in fonts:
        p = ROOT / "assets/fonts" / name
        if not p.exists():
            err(f"fuente ausente: {name}")
            continue
        head = p.read_bytes()[:4]
        if head not in (b"\x00\x01\x00\x00", b"true", b"OTTO", b"ttcf"):
            err(f"{name}: cabecera TTF no reconocida {head!r}")
        try:
            from PIL import ImageFont
            ImageFont.truetype(str(p), 24).getbbox("MINES & KINGDOMS ñáéíóú¡¿")
        except Exception as exc:
            err(f"{name}: no carga/renderiza con PIL: {exc}")
    lic = ROOT / "assets/fonts/LICENCIA_OFL-1.1_Noto_copyright.txt"
    if not lic.exists():
        err("falta la licencia OFL de las fuentes Noto")
    else:
        text = lic.read_text(encoding="utf-8", errors="replace")
        for needle in ("SIL Open Font License", "Version 1.1", "Copyright"):
            if needle not in text:
                err(f"licencia de fuentes sin '{needle}'")
    STATS["fuentes"] = fonts
    # Iconos de app: tamaños declarados en project.godot / presets
    project = read("project.godot")
    presets = read("export_presets.cfg")
    declared = {}
    for label, text, pattern in [
            ("config/icon", project, r'config/icon="res://([^"]+)"'),
            ("launcher 192", presets,
             r'launcher_icons/main_192x192="res://([^"]+)"'),
            ("adaptive 432", presets,
             r'launcher_icons/adaptive_foreground_432x432="res://([^"]+)"')]:
        m = re.search(pattern, text)
        if not m:
            err(f"icono de app no declarado: {label}")
            continue
        declared[label] = m.group(1)
        if not (ROOT / m.group(1)).exists():
            err(f"icono declarado {label} ausente: {m.group(1)}")
    if 'adaptive_background_432x432=""' in presets:
        warn("Android: adaptive_background_432x432 vacío; el fondo del "
             "icono adaptativo lo pondrá el sistema (revisar en export)")
    STATS["iconos_app_declarados"] = declared


# ---------------------------------------------------------------- interfaz
def func_body(text: str, name: str) -> tuple[str, int]:
    m = re.search(rf"^func {re.escape(name)}\b.*?(?=^func |\Z)", text,
                  re.S | re.M)
    if not m:
        return "", 0
    return m.group(0), text.count("\n", 0, m.start()) + 1


def check_interface() -> None:
    project = read("project.godot")
    for key in ("pointing/emulate_mouse_from_touch=false",
                "pointing/emulate_touch_from_mouse=false"):
        if key not in project:
            err(f"project.godot: falta {key}")
    STATS["emulacion_desactivada"] = True
    hud = read("src/ui/hud.gd")
    screens = read("src/ui/screens.gd")
    theme = read("src/ui/dark_theme.gd")
    minimap = read("src/ui/minimap.gd")
    game = read("src/world/game.gd")
    board = read("src/world/board_view.gd")
    state = read("src/core/game_state.gd")

    # focus_mode: todo interactivo creado a mano queda FOCUS_NONE vía
    # asignación directa o vía estilo (style_button/check/option/slider
    # y make_button fijan FOCUS_NONE en dark_theme.gd).
    for needle in ("button.focus_mode = Control.FOCUS_NONE",
                   "slider.focus_mode = Control.FOCUS_NONE",
                   "check.focus_mode = Control.FOCUS_NONE",
                   "option.focus_mode = Control.FOCUS_NONE"):
        if needle not in theme:
            err(f"dark_theme.gd: falta {needle}")
    interactive = ("Button", "CheckBox", "OptionButton", "HSlider",
                   "ScrollContainer", "ProgressBar")
    checked_focus = 0
    for rel, text in (("src/ui/hud.gd", hud), ("src/ui/screens.gd", screens)):
        lines = text.splitlines()
        for i, line in enumerate(lines):
            m = re.search(r"(\w+)(?::\s*\w+)?\s*=\s*(" +
                          "|".join(interactive) + r")\.new\(\)", line)
            if not m:
                continue
            var = m.group(1)
            window = "\n".join(lines[i:i + 16])
            ok = (f"{var}.focus_mode = Control.FOCUS_NONE" in window or
                  f"style_button({var})" in window or
                  f"_style_button({var})" in window or
                  f"style_check({var})" in window or
                  f"style_option({var})" in window or
                  f"style_slider({var})" in window)
            checked_focus += 1
            if not ok:
                err(f"{rel}:{i + 1}: {m.group(2)} '{var}' sin FOCUS_NONE "
                    f"ni estilo que lo fije (Espacio podría reactivarlo)")
    # LineEdit de semilla: único FOCUS_ALL, a propósito (escribir la semilla)
    if "edit.focus_mode = Control.FOCUS_ALL" not in theme:
        warn("dark_theme.gd: LineEdit sin FOCUS_ALL explícito")
    STATS["interactivos_focus_comprobados"] = checked_focus

    # mouse_filter: paneles y overlays STOP; decoración IGNORE.
    for rel, text in (("src/ui/hud.gd", hud), ("src/ui/screens.gd", screens)):
        lines = text.splitlines()
        for i, line in enumerate(lines):
            m = re.search(r"(\w+)(?::\s*\w+)?\s*=\s*(PanelContainer|"
                          r"TextureRect|ColorRect)\.new\(\)", line)
            if not m:
                continue
            var, kind = m.group(1), m.group(2)
            window = "\n".join(lines[i:i + 14])
            if kind == "PanelContainer":
                # El banner es la excepción documentada: IGNORE a propósito.
                if (f"{var}.mouse_filter = Control.MOUSE_FILTER_STOP" not in window
                        and f"{var}.mouse_filter = Control.MOUSE_FILTER_IGNORE"
                        not in window):
                    err(f"{rel}:{i + 1}: PanelContainer '{var}' sin "
                        f"mouse_filter explícito")
            elif f"{var}.mouse_filter = Control.MOUSE_FILTER_IGNORE" not in window:
                err(f"{rel}:{i + 1}: {kind} decorativo '{var}' sin "
                    f"MOUSE_FILTER_IGNORE (podría robar clics)")
    if "mouse_filter = Control.MOUSE_FILTER_STOP" not in minimap:
        err("minimap.gd: sin MOUSE_FILTER_STOP")
    if "root.mouse_filter = Control.MOUSE_FILTER_STOP" not in screens:
        err("screens.gd: overlay raíz sin MOUSE_FILTER_STOP")
    STATS["mouse_filter_stop"] = sum(
        t.count("MOUSE_FILTER_STOP") for t in (hud, screens, minimap))
    STATS["mouse_filter_ignore"] = sum(
        t.count("MOUSE_FILTER_IGNORE") for t in (hud, screens, theme))

    # Objetivos táctiles >= ~40 px donde el código fija el tamaño.
    touch: list[tuple[str, float]] = []

    def touch_check(label: str, height: float | None) -> None:
        if height is None:
            err(f"objetivo táctil sin altura mínima fijada: {label}")
            return
        touch.append((label, height))
        if height < 40:
            err(f"objetivo táctil {label}: {height:g}px < 40px")

    m = re.search(r"func make_button\(.*?min_height: float = ([\d.]+)",
                  theme, re.S)
    touch_check("DarkTheme.make_button (defecto)",
                float(m.group(1)) if m else None)
    for label, pattern in [
            ("DarkTheme slider", r"slider\.custom_minimum_size = Vector2\(180, ([\d.]+)\)"),
            ("DarkTheme check", r"check\.custom_minimum_size\.y = ([\d.]+)"),
            ("DarkTheme option", r"option\.custom_minimum_size\.y = ([\d.]+)"),
            ("DarkTheme line_edit", r"edit\.custom_minimum_size\.y = ([\d.]+)")]:
        m = re.search(pattern, theme)
        touch_check(label, float(m.group(1)) if m else None)
    body, _ = func_body(hud, "_make_button")
    m = re.search(r"custom_minimum_size = Vector2\([\d.]+, ([\d.]+)\)", body)
    touch_check("hud._make_button (selección/órdenes/cartas)",
                float(m.group(1)) if m else None)
    for var in ("_pause_button", "_speed_button", "options_button",
                "menu_button"):
        m = re.search(rf"{var}\.custom_minimum_size = Vector2\([\d.]+, ([\d.]+)\)",
                      hud)
        touch_check(f"hud {var}", float(m.group(1)) if m else None)
    for label, pattern in [
            ("hud reclutar", r"button\.custom_minimum_size = Vector2\(150\.0, ([\d.]+)\)"),
            ("hud construir", r"button\.custom_minimum_size = Vector2\(150\.0, ([\d.]+)\)")]:
        ms = re.findall(pattern, hud)
        idx = 1 if label == "hud construir" and len(ms) > 1 else 0
        touch_check(label, float(ms[idx]) if ms else None)
    # Botones sueltos del HUD sin _make_button: altura mínima explícita
    for var in ("restart_button", "skip_button", "_train_button",
                "_phase5_toggle"):
        m = re.search(rf"{var}\.custom_minimum_size = Vector2\([\d.]+, ([\d.]+)\)",
                      hud)
        touch_check(f"hud {var}", float(m.group(1)) if m else None)
    STATS["objetivos_tactiles"] = touch

    # Escala UI y contraste: opción -> GameState -> aplicación real.
    for needle, where, text in [
            ("GameState.ui_scale_index = index", "screens", screens),
            ("GameState.high_contrast_numbers = enabled", "screens", screens),
            ("content_scale_factor = GameState.ui_scale()", "game", game),
            ("settings_changed.connect(_apply_presentation_settings)",
             "game", game),
            ("high_contrast_numbers", "board_view", board),
            ("UI_SCALE_OPTIONS", "game_state", state)]:
        if needle not in text:
            err(f"accesibilidad: falta '{needle}' en {where}")
    m = re.search(r"UI_SCALE_OPTIONS[^=]*= \[([^\]]+)\]", state)
    STATS["escala_ui_opciones"] = m.group(1) if m else "?"

    # Reinicio limpio al nueva partida.
    body, start = func_body(game, "_new_game")
    for needle in ("_board_view.clear_settlement()", "_hud.reset_panels()",
                   "_flag_mode = false", "_build_mode_id = &\"\"",
                   "_selected_unit_ids = []", "_touches.clear()",
                   "_end_shown = false", "_stats = {"):
        if needle not in body:
            err(f"game.gd _new_game (línea {start}): falta {needle}")
    hud_reset, hud_start = func_body(hud, "reset_panels")
    for needle in ("clear_selection()", "_phase5_signature = \"\"",
                   "_hand_cache = []", "_draft_options_cache = []",
                   "_campaign_locked_buildings = []"):
        if needle not in hud_reset:
            err(f"hud.gd reset_panels (línea {hud_start}): falta {needle}")
    board_clear, _ = func_body(board, "clear_settlement")
    for needle in ("buildings = []", "workers = []", "_wear.clear()",
                   "_particles.clear()", "dungeon_mode = false"):
        if needle not in board_clear:
            err(f"board_view.gd clear_settlement: falta {needle}")
    # Variables de estado de game.gd no reasignadas en _new_game (aviso:
    # algunas son cachés inofensivas; revisar las que guardan partida).
    declared = re.findall(r"^var (_\w+)", game, re.M)
    assigned = set(re.findall(r"^\t(_\w+)(?:\.\w+\(\))?\s*(?:=|\.clear\(\))",
                              body, re.M))
    not_reset = [v for v in declared
                 if v not in assigned and v not in (
                     "_board_view", "_camera", "_hud", "_minimap",
                     "_screens", "_save_manager", "_campaign_progress",
                     "_game", "_world", "_registry", "_sim")]
    # _sim se reasigna dentro de _new_game tras crear la partida
    not_reset = [v for v in not_reset if f"{v} =" not in body]
    if not_reset:
        warn("game.gd _new_game no reasigna estas variables de estado "
             f"(revisar si alguna arrastra partida anterior): {not_reset}")
    STATS["estado_no_reasignado_en_new_game"] = not_reset


def main() -> int:
    refs = collect_refs()
    check_refs(refs)
    check_sprites()
    check_ui_art()
    check_mappings()
    check_unused_art(refs)
    check_audio(refs)
    check_fonts_icons()
    check_interface()
    if "--json" in sys.argv:
        print(json.dumps({"stats": STATS, "errores": ERRORS,
                          "avisos": WARNINGS}, ensure_ascii=False, indent=1,
                         default=str))
    else:
        print(f"Referencias res://: {STATS['referencias_res']} "
              f"({STATS['referencias_por_extension']}), rotas: "
              f"{STATS['referencias_rotas']}")
        print(f"Sprites manifiesto: {STATS['sprites_comprobados']}/"
              f"{STATS['sprites_manifiesto']} ({STATS['sprites_opacos']} "
              f"opacos); halo máx {STATS['halo_max']}, total "
              f"{STATS['halo_total_px']} px; top {STATS['halos_top']}")
        print(f"Mapeos: {STATS['mapeos']}")
        for cat, info in STATS["arte_no_usado"].items():
            print(f"Arte no usado [{cat}]: {info['archivos']} archivos, "
                  f"{info['mb']} MB")
        print(f"Audio: {STATS['audio_en_disco']} OGG, "
              f"{STATS['audio_total_mb']} MB, peak máx "
              f"{STATS['audio_peak_max_db']} dBFS, loops "
              f"{STATS['audio_loops']}")
        print(f"Interfaz: focus comprobados "
              f"{STATS['interactivos_focus_comprobados']}, STOP "
              f"{STATS['mouse_filter_stop']}, IGNORE "
              f"{STATS['mouse_filter_ignore']}, táctiles "
              f"{STATS['objetivos_tactiles']}")
        for w in WARNINGS:
            print(f"AVISO: {w}")
        for e in ERRORS:
            print(f"ERROR: {e}")
        print(f"RESULTADO: {len(ERRORS)} errores, {len(WARNINGS)} avisos")
    return 1 if ERRORS else 0


if __name__ == "__main__":
    raise SystemExit(main())
