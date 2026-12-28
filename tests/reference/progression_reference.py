"""Espejo Python de la lógica pura de Fase 5 (contenido y progresión).

Catálogos y reglas puras de mazmorras (src/dungeons/), cartas
(src/cards/), reliquias (src/relics/) y progresión/experiencia
(src/progression/ + src/military/). La orquestación por tick vive en
settlement_reference.SettlementSim, igual que en GDScript vive en
SettlementSim. Todo entero y determinista: posiciones en milésimas de
casilla, tiempos en ticks (10 ticks/s), aleatoriedad solo de SeededRng
con semillas derivadas de la semilla del mundo.

Balance provisional documentado (sin partidas reales en motor):
- Entradas de mazmorra: 3/5/8 según área <=500/<=1500/resto.
- Nivel de mazmorra 1..5: min(5, 1 + dist_Chebyshev//8 + bono_bioma),
  bono 1 en montaña/nieve/desierto/pantano, 0 en el resto.
- Interior: rejilla (18+2*nivel) x (14+2*nivel), salas rectangulares
  no solapadas (con 1 casilla de separación) unidas por pasillos en L
  entre centros consecutivos; garantía BFS entrada -> cofres,
  guardián y todo el suelo, con reparación determinista (tallar un
  pasillo en L entrada->celda inalcanzable) si una generación no la
  cumpliera. Enemigos de Fase 4 escalados por nivel:
  vida * (100+25*(nivel-1))//100, daño +2*(nivel-1),
  armadura + (nivel-1)//2. Guardián propio por tipo, escalado
  vida * (100+30*(nivel-1))//100 y daño +3*(nivel-1), con fases
  60%/30%: llamada de 2 esbirros en fase 2 y golpe de área
  telegrafiado en fase 3.
- Trampas: el número de una casilla de suelo es exactamente las
  trampas activas en sus 8 adyacentes (se recalcula al desactivar o
  disparar una; no toca los números del mapa principal).
- Cartas: mazo de 28 (común x3, rara x2, épica x1), mano inicial 2,
  límite 5, draft 1 de 3. Reliquias: 8 únicas sin duplicados.
- Experiencia de unidad: niveles 1..5, umbrales acumulados
  0/30/80/150/240; por nivel extra vida máxima +base//10 (y cura esa
  cantidad al subir), daño +2, armadura +(nivel-1)//2.
- Renombre del reino: niveles 1..6 con umbrales
  0/50/120/220/350/520; objetivos verificables con recompensa.
"""
from collections import deque

from combat_reference import ENEMY_CATALOG
from minesweeper_reference import SeededRng
from world_reference import Biome, ResourceType

WOOD = ResourceType.WOOD
STONE = ResourceType.STONE
IRON = ResourceType.IRON
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL

MASK32 = 0xFFFFFFFF

# ------------------------------------------------------------ constantes
DUNGEON_RNG_SEED_XOR = 0xD06E07
CARD_RNG_SEED_XOR = 0xCA2D5
RELIC_RNG_SEED_XOR = 0xBE11C
EXPEDITION_MAX_UNITS = 6
EXPEDITION_ENTER_RADIUS = 2
DUNGEON_SIGHT_CELLS = 4
TRAP_DISARM_TICKS = 30
GUARDIAN_PHASE2_PERCENT = 60
GUARDIAN_PHASE3_PERCENT = 30
GUARDIAN_CALL_COUNT = 2
GUARDIAN_SLAM_PERIOD_TICKS = 100
GUARDIAN_SLAM_TELEGRAPH_TICKS = 15
GUARDIAN_SLAM_RADIUS_MILLI = 1500
GUARDIAN_SLAM_DAMAGE_BASE = 25
GUARDIAN_SLAM_DAMAGE_PER_LEVEL = 5
DUNGEON_CLEAR_RENOWN_PER_LEVEL = 25

CARD_HAND_LIMIT = 5
CARD_INITIAL_HAND = 2
CARD_DRAFT_OPTIONS = 3
CARD_COPIES_COMMON = 3
CARD_COPIES_RARE = 2
CARD_COPIES_EPIC = 1
# Topes de apilado de modificadores temporales + reliquias.
MODIFIER_CAPS = {
    "unit_damage": 10,
    "unit_armor": 6,
    "unit_speed_percent": 60,
    "worker_speed_percent": 60,
    "gather_reduction": 4,
    "building_armor": 6,
}
RELIC_EXHAUSTED_REWARD = {GOLD: 60, CRYSTAL: 5}

XP_THRESHOLDS = (0, 30, 80, 150, 240)  # acumulado por nivel 1..5
XP_MAX_LEVEL = 5
XP_BY_ENEMY = {
    "trasgo": 10, "orco": 20, "esqueleto": 15, "troll": 40,
    "arana": 15, "bestia": 25, "vorath": 100, "dragon_ceniza": 300,
}
XP_ASSIST_RADIUS = 5

RENOWN_THRESHOLDS = (0, 50, 120, 220, 350, 520)  # nivel reino 1..6
RENOWN_WAVE_PER_INDEX = 10
RENOWN_CAMP = 15
RENOWN_BOSS = 50

GATE_ARMOR = 2


def dungeon_count_for_area(area: int) -> int:
    if area <= 500:
        return 3
    if area <= 1500:
        return 5
    return 8


def dungeon_type_for_biome(biome: int) -> str:
    biome = Biome(biome)
    if biome in (Biome.MOUNTAIN, Biome.SNOW):
        return "mina_abandonada"
    if biome == Biome.SWAMP or biome == Biome.RIVER:
        return "templo_pantano"
    if biome == Biome.DESERT:
        return "tumba_desierto"
    return "cripta_bosque"  # pradera, bosque, costa


def dungeon_level_for(distance: int, biome: int) -> int:
    bonus = 1 if Biome(biome) in (
        Biome.MOUNTAIN, Biome.SNOW, Biome.DESERT, Biome.SWAMP) else 0
    return min(5, 1 + distance // 8 + bonus)


# ------------------------------------------------------------ mazmorras
# Campos: id, name, description, guardian_id, enemy_pool (tipos de
# Fase 4 que habitan el interior), chest_bonus (extra por cofre).
DUNGEON_CATALOG = {
    "cripta_bosque": {
        "id": "cripta_bosque", "name": "Cripta del Bosque",
        "description": "Tumbas bajo las raíces: trasgos y arañas "
                       "guardan al Guardián de Raíces.",
        "guardian_id": "guardian_raices",
        "enemy_pool": ("trasgo", "arana", "esqueleto"),
        "chest_bonus": {FOOD: 15},
    },
    "mina_abandonada": {
        "id": "mina_abandonada", "name": "Mina Abandonada",
        "description": "Galerías derrumbadas con orcos y trolls; "
                       "el Capataz de la Mina Muerta no suelta el pico.",
        "guardian_id": "capataz_mina_muerta",
        "enemy_pool": ("orco", "trasgo", "troll"),
        "chest_bonus": {IRON: 10},
    },
    "templo_pantano": {
        "id": "templo_pantano", "name": "Templo del Pantano",
        "description": "Piedra ahogada y velas verdes: la Sacerdotisa "
                       "Ahogada oficia entre arañas y esqueletos.",
        "guardian_id": "sacerdotisa_ahogada",
        "enemy_pool": ("arana", "esqueleto", "bestia"),
        "chest_bonus": {CRYSTAL: 2},
    },
    "tumba_desierto": {
        "id": "tumba_desierto", "name": "Tumba del Desierto",
        "description": "Cámaras de arena y oro viejo custodiadas por "
                       "el Rey de Arena y sus esqueletos.",
        "guardian_id": "rey_de_arena",
        "enemy_pool": ("esqueleto", "bestia", "orco"),
        "chest_bonus": {GOLD: 20},
    },
}
DUNGEON_ORDER = ("cripta_bosque", "mina_abandonada", "templo_pantano",
                 "tumba_desierto")

# Guardianes propios por tipo de mazmorra. Mecánica común con variante:
# fase 2 (<=60%) llama call_count esbirros de call_type una sola vez;
# fase 3 (<=30%) golpe de área telegrafiado (daño según nivel).
GUARDIAN_CATALOG = {
    "guardian_raices": {
        "id": "guardian_raices", "name": "Guardián de Raíces",
        "role": "Coloso vegetal: llama trasgos y golpea el suelo "
                "con raíces",
        "hp": 260, "damage": 18, "armor": 3, "range_milli": 1300,
        "cooldown_ticks": 12, "speed_milli": 200, "sight_cells": 6,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "call_type": "trasgo", "tags": ("guardian", "beast"),
    },
    "capataz_mina_muerta": {
        "id": "capataz_mina_muerta", "name": "Capataz de la Mina Muerta",
        "role": "Troll acorazado con pico de asedio: llama trasgos "
                "y derrumba la galería",
        "hp": 320, "damage": 20, "armor": 5, "range_milli": 1500,
        "cooldown_ticks": 14, "speed_milli": 170, "sight_cells": 5,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "call_type": "trasgo", "tags": ("guardian", "siege"),
    },
    "sacerdotisa_ahogada": {
        "id": "sacerdotisa_ahogada", "name": "Sacerdotisa Ahogada",
        "role": "Hechicera del pantano: daño mágico a distancia, "
                "llama arañas y ahoga el suelo en fase 3",
        "hp": 240, "damage": 16, "armor": 2, "range_milli": 3800,
        "cooldown_ticks": 16, "speed_milli": 210, "sight_cells": 7,
        "projectile_speed_milli": 500, "damage_type": "magic",
        "call_type": "arana", "tags": ("guardian", "magic", "ranged"),
    },
    "rey_de_arena": {
        "id": "rey_de_arena", "name": "Rey de Arena",
        "role": "Monarca momificado rápido: llama esqueletos y "
                "levanta una tormenta de arena telegrafiada",
        "hp": 300, "damage": 22, "armor": 4, "range_milli": 1400,
        "cooldown_ticks": 13, "speed_milli": 230, "sight_cells": 6,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "call_type": "esqueleto", "tags": ("guardian", "undead"),
    },
}
GUARDIAN_ORDER = ("guardian_raices", "capataz_mina_muerta",
                  "sacerdotisa_ahogada", "rey_de_arena")

TRAP_ORDER = ("pinchos", "ralentizacion", "veneno")
TRAP_NAMES = {
    "pinchos": "Trampa de pinchos",
    "ralentizacion": "Trampa de brea",
    "veneno": "Trampa de veneno",
}


def trap_stats(trap_type: str, level: int) -> dict:
    """Daño/ralentización/veneno exactos al pisar la trampa."""
    if trap_type == "pinchos":
        return {"damage": 8 + 2 * level, "slow_ticks": 0,
                "poison_ticks": 0}
    if trap_type == "ralentizacion":
        return {"damage": 3 + level, "slow_ticks": 60,
                "poison_ticks": 0}
    return {"damage": 2 + level, "slow_ticks": 0, "poison_ticks": 60}


def chest_loot(dungeon_type: str, level: int) -> dict:
    """Botín exacto de un cofre (antes de reliquias)."""
    loot = {GOLD: 20 + 15 * level, CRYSTAL: level, IRON: 5 * level,
            FOOD: 10 + 5 * level}
    for resource, amount in DUNGEON_CATALOG[dungeon_type][
            "chest_bonus"].items():
        loot[resource] = loot.get(resource, 0) + amount
    return loot


def guardian_reward(level: int) -> dict:
    """Recompensa exacta de primera limpieza (antes de reliquias)."""
    return {GOLD: 40 + 20 * level, CRYSTAL: 3 + level, FOOD: 20}


def scaled_enemy_stats(type_id: str, level: int) -> dict:
    """Estadísticas de un enemigo de Fase 4 dentro de la mazmorra."""
    base = ENEMY_CATALOG[type_id]
    stats = dict(base)
    stats["hp"] = base["hp"] * (100 + 25 * (level - 1)) // 100
    stats["damage"] = base["damage"] + 2 * (level - 1)
    stats["armor"] = base["armor"] + (level - 1) // 2
    return stats


def scaled_guardian_stats(guardian_id: str, level: int) -> dict:
    base = GUARDIAN_CATALOG[guardian_id]
    stats = dict(base)
    stats["hp"] = base["hp"] * (100 + 30 * (level - 1)) // 100
    stats["damage"] = base["damage"] + 3 * (level - 1)
    stats["armor"] = base["armor"] + (level - 1) // 2
    stats["siege_bonus"] = 0
    stats["flee_low_hp"] = False
    stats["min_range_milli"] = 0
    stats["loot"] = {}
    return stats


def guardian_xp(level: int) -> int:
    return 30 + 10 * level


# ------------------------------------------------------------ cartas
# Campos: id, name, rarity (comun/rara/epica), category, cost,
# description (exacta), target ("none"/"cell"), duration_ticks y
# efecto estructurado que SettlementSim interpreta:
#   gain {recurso: cantidad}, heal_units, repair_buildings,
#   reveal_radius (Chebyshev, solo seguras), damage_amount/type/scope
#   ("none"/"discovered"/"target_radius")/radius,
#   modifiers ((kind, magnitud), ...) durante duration_ticks.
def _card(card_id, name, rarity, category, cost, description,
          target="none", duration_ticks=0, gain=None, heal_units=0,
          repair_buildings=0, reveal_radius=0, damage_amount=0,
          damage_type="physical", damage_scope="none", damage_radius=0,
          modifiers=()):
    return {
        "id": card_id, "name": name, "rarity": rarity,
        "category": category, "cost": dict(cost),
        "description": description, "target": target,
        "duration_ticks": duration_ticks, "gain": dict(gain or {}),
        "heal_units": heal_units, "repair_buildings": repair_buildings,
        "reveal_radius": reveal_radius, "damage_amount": damage_amount,
        "damage_type": damage_type, "damage_scope": damage_scope,
        "damage_radius": damage_radius,
        "modifiers": tuple(modifiers),
    }


CARD_CATALOG = {
    "cosecha_negra": _card(
        "cosecha_negra", "Cosecha Negra", "comun", "economia",
        {GOLD: 5}, "Gana 40 de alimentos y 20 de madera.",
        gain={FOOD: 40, WOOD: 20}),
    "veta_menor": _card(
        "veta_menor", "Veta Menor", "comun", "economia",
        {WOOD: 10}, "Gana 25 de piedra y 10 de hierro.",
        gain={STONE: 25, IRON: 10}),
    "vendaje_de_campo": _card(
        "vendaje_de_campo", "Vendaje de Campo", "comun", "militar",
        {FOOD: 10}, "Cura 25 de vida a todas tus unidades vivas.",
        heal_units=25),
    "paso_de_niebla": _card(
        "paso_de_niebla", "Paso de Niebla", "comun", "exploracion",
        {GOLD: 5},
        "Revela las casillas seguras ocultas en radio 2 de la "
        "casilla objetivo. Nunca revela peligros.",
        target="cell", reveal_radius=2),
    "manos_incansables": _card(
        "manos_incansables", "Manos Incansables", "comun",
        "trabajadores", {FOOD: 15},
        "Durante 60 s tus trabajadores se mueven un 50 % más "
        "rápido y recolectan 0,3 s antes por unidad.",
        duration_ticks=600,
        modifiers=(("worker_speed_percent", 50),
                   ("gather_reduction", 3))),
    "reparacion_urgente": _card(
        "reparacion_urgente", "Reparación Urgente", "comun", "defensa",
        {STONE: 15}, "Repara 60 de vida a todos tus edificios en pie.",
        repair_buildings=60),
    "filo_consagrado": _card(
        "filo_consagrado", "Filo Consagrado", "rara", "militar",
        {IRON: 10, GOLD: 10},
        "Durante 90 s tus unidades hacen +4 de daño bruto.",
        duration_ticks=900, modifiers=(("unit_damage", 4),)),
    "muro_de_sombras": _card(
        "muro_de_sombras", "Muro de Sombras", "rara", "defensa",
        {STONE: 20, CRYSTAL: 5},
        "Durante 90 s tus edificios tienen +3 de armadura y "
        "tus unidades +2 de armadura.",
        duration_ticks=900,
        modifiers=(("building_armor", 3), ("unit_armor", 2))),
    "lluvia_de_flechas": _card(
        "lluvia_de_flechas", "Lluvia de Flechas", "rara", "habilidad",
        {WOOD: 15, GOLD: 10},
        "Hace 25 de daño físico a todos los enemigos descubiertos "
        "del mapa principal.",
        damage_amount=25, damage_scope="discovered"),
    "marcha_de_ceniza": _card(
        "marcha_de_ceniza", "Marcha de Ceniza", "rara", "trabajadores",
        {FOOD: 20},
        "Durante 60 s tus unidades se mueven un 40 % más rápido "
        "y tus trabajadores un 25 % más rápido.",
        duration_ticks=600,
        modifiers=(("unit_speed_percent", 40),
                   ("worker_speed_percent", 25))),
    "corazon_del_reino": _card(
        "corazon_del_reino", "Corazón del Reino", "epica", "defensa",
        {CRYSTAL: 10, GOLD: 30},
        "Cura 80 de vida a todas tus unidades, repara 150 a tus "
        "edificios y da +3 de armadura a tus unidades durante "
        "120 s.",
        duration_ticks=1200, heal_units=80, repair_buildings=150,
        modifiers=(("unit_armor", 3),)),
    "juicio_del_velo": _card(
        "juicio_del_velo", "Juicio del Velo", "epica", "habilidad",
        {CRYSTAL: 12},
        "Hace 60 de daño mágico a los enemigos descubiertos en "
        "radio 3 de la casilla objetivo y revela las casillas "
        "seguras ocultas en ese radio. Nunca revela peligros.",
        target="cell", reveal_radius=3, damage_amount=60,
        damage_type="magic", damage_scope="target_radius",
        damage_radius=3),
}
CARD_ORDER = (
    "cosecha_negra", "veta_menor", "vendaje_de_campo", "paso_de_niebla",
    "manos_incansables", "reparacion_urgente", "filo_consagrado",
    "muro_de_sombras", "lluvia_de_flechas", "marcha_de_ceniza",
    "corazon_del_reino", "juicio_del_velo",
)


def build_deck(rng: SeededRng) -> list:
    """Mazo determinista barajado: común x3, rara x2, épica x1 (28)."""
    copies = {"comun": CARD_COPIES_COMMON, "rara": CARD_COPIES_RARE,
              "epica": CARD_COPIES_EPIC}
    deck = []
    for card_id in CARD_ORDER:
        deck.extend([card_id] * copies[CARD_CATALOG[card_id]["rarity"]])
    rng.shuffle(deck)
    return deck


# ------------------------------------------------------------ reliquias
# Campos: id, name, description (exacta), effect_kind y magnitudes.
# Los efectos se aplican en SettlementSim en los puntos documentados;
# ninguna reliquia altera los números del buscaminas.
RELIC_CATALOG = {
    "corazon_de_piedra": {
        "id": "corazon_de_piedra", "name": "Corazón de Piedra",
        "description": "Capacidad de almacenamiento +100 permanente.",
        "effect_kind": "capacity", "magnitude": 100,
        "secondary_magnitude": 0,
    },
    "filo_de_ceniza": {
        "id": "filo_de_ceniza", "name": "Filo de Ceniza",
        "description": "Tus unidades hacen +3 de daño bruto "
                       "(tope de apilado con cartas: +10).",
        "effect_kind": "unit_damage", "magnitude": 3,
        "secondary_magnitude": 0,
    },
    "escudo_del_umbral": {
        "id": "escudo_del_umbral", "name": "Escudo del Umbral",
        "description": "Tus unidades tienen +2 de armadura "
                       "(tope de apilado con cartas: +6).",
        "effect_kind": "unit_armor", "magnitude": 2,
        "secondary_magnitude": 0,
    },
    "moneda_del_cuervo": {
        "id": "moneda_del_cuervo", "name": "Moneda del Cuervo",
        "description": "El oro de botín (enemigos, cofres, guardián, "
                       "oleadas y campamentos) aumenta en la mitad, "
                       "redondeada hacia arriba.",
        "effect_kind": "gold_loot_percent", "magnitude": 50,
        "secondary_magnitude": 0,
    },
    "ojo_del_explorador": {
        "id": "ojo_del_explorador", "name": "Ojo del Explorador",
        "description": "El botín de cofres y guardián de mazmorra "
                       "aumenta en la mitad (redondeada hacia arriba) "
                       "y el daño y la duración de las trampas se "
                       "reducen a la mitad.",
        "effect_kind": "dungeon_loot_percent", "magnitude": 50,
        "secondary_magnitude": 0,
    },
    "campana_de_vigia": {
        "id": "campana_de_vigia", "name": "Campana de Vigía",
        "description": "Aviso de oleada 30 s antes, alcance de "
                       "la torre defensiva +1 casilla y radio de "
                       "revelado de la torre de vigilancia +2.",
        "effect_kind": "tower_watch", "magnitude": 300,
        "secondary_magnitude": 1000,
    },
    "manto_de_niebla": {
        "id": "manto_de_niebla", "name": "Manto de Niebla",
        "description": "El explorador revela seguras en radio 2 y el "
                       "radio de protección contra emboscadas aumenta "
                       "en +2.",
        "effect_kind": "scout", "magnitude": 2,
        "secondary_magnitude": 2,
    },
    "frasco_antiveneno": {
        "id": "frasco_antiveneno", "name": "Frasco Antiveneno",
        "description": "El veneno no daña a tus unidades ni "
                       "trabajadores y la ralentización de la araña "
                       "dura la mitad.",
        "effect_kind": "antivenom", "magnitude": 0,
        "secondary_magnitude": 0,
    },
}
RELIC_ORDER = (
    "corazon_de_piedra", "filo_de_ceniza", "escudo_del_umbral",
    "moneda_del_cuervo", "ojo_del_explorador", "campana_de_vigia",
    "manto_de_niebla", "frasco_antiveneno",
)


# ------------------------------------------------------------ progresión
OBJECTIVE_CATALOG = {
    "primera_oleada": {
        "id": "primera_oleada", "name": "Primera oleada",
        "description": "Despeja la primera oleada enemiga.",
        "metric": "waves", "target": 1, "renown": 20,
        "reward": {GOLD: 30}, "draft": False,
    },
    "tercera_oleada": {
        "id": "tercera_oleada", "name": "La Marca resiste",
        "description": "Despeja la tercera oleada enemiga.",
        "metric": "waves", "target": 3, "renown": 40,
        "reward": {GOLD: 50, CRYSTAL: 3}, "draft": False,
    },
    "primer_campamento": {
        "id": "primer_campamento", "name": "Campamento arrasado",
        "description": "Despeja un campamento enemigo.",
        "metric": "camps", "target": 1, "renown": 30,
        "reward": {FOOD: 30}, "draft": False,
    },
    "primera_mazmorra": {
        "id": "primera_mazmorra", "name": "Bajo la tierra",
        "description": "Limpia una mazmorra derrotando a su guardián.",
        "metric": "dungeons", "target": 1, "renown": 50,
        "reward": {CRYSTAL: 5}, "draft": False,
    },
    "primera_reliquia": {
        "id": "primera_reliquia", "name": "Reliquia recuperada",
        "description": "Consigue una reliquia.",
        "metric": "relics", "target": 1, "renown": 40,
        "reward": {GOLD: 40}, "draft": False,
    },
    "tres_reliquias": {
        "id": "tres_reliquias", "name": "Relicario del reino",
        "description": "Consigue tres reliquias.",
        "metric": "relics", "target": 3, "renown": 80,
        "reward": {CRYSTAL: 8}, "draft": True,
    },
    "vorath_derrotado": {
        "id": "vorath_derrotado", "name": "Vorath ha caído",
        "description": "Derrota a Vorath, el Troll de Guerra.",
        "metric": "boss", "target": 1, "renown": 100,
        "reward": {GOLD: 80}, "draft": False,
    },
    "tres_mazmorras": {
        "id": "tres_mazmorras", "name": "Señor de las profundidades",
        "description": "Limpia tres mazmorras.",
        "metric": "dungeons", "target": 3, "renown": 90,
        "reward": {GOLD: 100, CRYSTAL: 10}, "draft": True,
    },
}
OBJECTIVE_ORDER = (
    "primera_oleada", "tercera_oleada", "primer_campamento",
    "primera_mazmorra", "primera_reliquia", "tres_reliquias",
    "vorath_derrotado", "tres_mazmorras",
)


def kingdom_level_for_renown(renown: int) -> int:
    level = 1
    for index, threshold in enumerate(RENOWN_THRESHOLDS):
        if renown >= threshold:
            level = index + 1
    return level


def unit_level_for_xp(xp: int) -> int:
    level = 1
    for index, threshold in enumerate(XP_THRESHOLDS):
        if xp >= threshold:
            level = index + 1
    return min(level, XP_MAX_LEVEL)


def unit_hp_bonus(base_hp: int, level: int) -> int:
    return (level - 1) * (base_hp // 10)


def unit_damage_bonus(level: int) -> int:
    return (level - 1) * 2


def unit_armor_bonus(level: int) -> int:
    return (level - 1) // 2


# ------------------------------------------------------------ entidades
class DungeonChest:
    def __init__(self, chest_id: int, cell: int):
        self.chest_id = chest_id
        self.cell = cell
        self.looted = False


class DungeonTrap:
    def __init__(self, trap_id: int, cell: int, trap_type: str):
        self.trap_id = trap_id
        self.cell = cell
        self.trap_type = trap_type
        self.active = True
        self.revealed = False
        self.triggered = False
        self.disabled = False
        self.disarm_progress = 0


class DungeonEnemy:
    """Enemigo interior (o guardián si is_guardian). ai_state:
    idle/chase/attack/retreat. Estadísticas ya escaladas por nivel."""

    def __init__(self, enemy_id: int, type_id: str, cell: int,
                 width: int, stats: dict, is_guardian: bool = False,
                 anchor_cell: int = -1):
        self.enemy_id = enemy_id
        self.type_id = type_id
        self.cell_idx = cell
        self.pos_milli_x = (cell % width) * 1000 + 500
        self.pos_milli_y = (cell // width) * 1000 + 500
        self.stats = stats
        self.hp_max = stats["hp"]
        self.hp = stats["hp"]
        self.alive = True
        self.is_guardian = is_guardian
        self.ai_state = "idle"
        self.anchor_cell = cell if anchor_cell < 0 else anchor_cell
        self.path = []
        self.dest_cell = cell
        self.target_unit_id = -1
        self.cooldown = 0
        self.repath_counter = 0
        self.last_target_cell = -1
        self.charge_counter = 0
        self.aggro = False
        self.phase = 1 if is_guardian else 0
        self.called = False
        self.slam_counter = 0
        self.slam_telegraph_ticks = 0
        self.slam_cell = -1

    @property
    def id(self):
        return self.enemy_id

    def definition(self) -> dict:
        return self.stats


class DungeonInterior:
    """Interior generado: suelo/muros, salas, entrada, cofres,
    trampas y enemigos persistentes entre expediciones."""

    def __init__(self, width: int, height: int, dungeon_type: str,
                 level: int, seed: int):
        self.width = width
        self.height = height
        self.dungeon_type = dungeon_type
        self.level = level
        self.seed = seed
        self.floor = bytearray(width * height)
        self.rooms = []  # (x, y, w, h)
        self.entrance_cell = -1
        self.guardian_cell = -1
        self.guardian_enemy_id = -1
        self.chests = {}
        self.traps = {}
        self.enemies = {}
        self.explored = bytearray(width * height)
        self.visible = bytearray(width * height)
        self.generation_attempts = 1
        self.repairs = 0
        self._next_enemy_id = 1

    def index(self, x: int, y: int) -> int:
        return y * self.width + x

    def coords(self, idx: int):
        return (idx % self.width, idx // self.width)

    def is_floor(self, idx: int) -> bool:
        return 0 <= idx < self.width * self.height \
            and self.floor[idx] == 1

    def alive_enemies(self) -> list:
        return [self.enemies[i] for i in sorted(self.enemies)
                if self.enemies[i].alive]

    def guardian(self):
        return self.enemies.get(self.guardian_enemy_id)

    def trap_at(self, cell: int):
        for trap in self.traps.values():
            if trap.cell == cell and trap.active:
                return trap
        return None

    def trap_number(self, cell: int) -> int:
        """Trampas activas en las 8 adyacentes (conteo exacto)."""
        x, y = self.coords(cell)
        count = 0
        for trap in self.traps.values():
            if not trap.active:
                continue
            tx, ty = self.coords(trap.cell)
            if max(abs(tx - x), abs(ty - y)) == 1:
                count += 1
        return count

    def reachable_from_entrance(self) -> set:
        seen = set()
        if not self.is_floor(self.entrance_cell):
            return seen
        queue = deque([self.entrance_cell])
        seen.add(self.entrance_cell)
        while queue:
            cell = queue.popleft()
            x, y = self.coords(cell)
            for nx, ny in ((x, y - 1), (x + 1, y), (x, y + 1),
                           (x - 1, y)):
                if 0 <= nx < self.width and 0 <= ny < self.height:
                    idx = self.index(nx, ny)
                    if self.floor[idx] and idx not in seen:
                        seen.add(idx)
                        queue.append(idx)
        return seen


class DungeonEntrance:
    """Entrada en el mapa principal + interior persistente (perezoso)."""

    def __init__(self, dungeon_id: int, cell: int, dungeon_type: str,
                 level: int, seed: int):
        self.dungeon_id = dungeon_id
        self.cell = cell
        self.dungeon_type = dungeon_type
        self.level = level
        self.seed = seed
        self.cleared = False
        self.interior = None

    @property
    def id(self):
        return self.dungeon_id

    def ensure_interior(self) -> DungeonInterior:
        if self.interior is None:
            self.interior = generate_dungeon_interior(
                self.seed, self.dungeon_type, self.level)
        return self.interior


class DungeonUnitState:
    """Estado interior de una unidad de la expedición (la unidad es
    la misma MilitaryUnit; su posición exterior se conserva aparte)."""

    def __init__(self, unit_id: int, cell: int, width: int):
        self.unit_id = unit_id
        self.cell_idx = cell
        self.pos_milli_x = (cell % width) * 1000 + 500
        self.pos_milli_y = (cell // width) * 1000 + 500
        self.order = "idle"  # idle/move/attack/hold/retreat
        self.state = "idle"
        self.path = []
        self.dest_cell = cell
        self.target_enemy_id = -1
        self.repath_counter = 0
        self.last_target_cell = -1


class Expedition:
    def __init__(self, dungeon_id: int, unit_ids: list):
        self.dungeon_id = dungeon_id
        self.unit_ids = list(unit_ids)
        self.unit_states = {}
        self.projectiles = {}
        self.exited_count = 0


# ------------------------------------------------------------ generación
def _carve_room(interior: DungeonInterior, room) -> None:
    x, y, w, h = room
    for cy in range(y, y + h):
        for cx in range(x, x + w):
            interior.floor[interior.index(cx, cy)] = 1


def _carve_corridor(interior: DungeonInterior, a: int, b: int,
                    horizontal_first: bool) -> None:
    ax, ay = interior.coords(a)
    bx, by = interior.coords(b)
    x, y = ax, ay
    interior.floor[interior.index(x, y)] = 1
    steps = []
    if horizontal_first:
        steps = [("x", bx), ("y", by)]
    else:
        steps = [("y", by), ("x", bx)]
    for axis, target in steps:
        while (x if axis == "x" else y) != target:
            if axis == "x":
                x += 1 if target > x else -1
            else:
                y += 1 if target > y else -1
            interior.floor[interior.index(x, y)] = 1


def _rooms_overlap(a, b) -> bool:
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    return not (ax + aw + 1 <= bx or bx + bw + 1 <= ax
                or ay + ah + 1 <= by or by + bh + 1 <= ay)


def _generate_once(seed: int, dungeon_type: str,
                   level: int) -> DungeonInterior:
    width = 18 + 2 * level
    height = 14 + 2 * level
    interior = DungeonInterior(width, height, dungeon_type, level, seed)
    rng = SeededRng(seed)
    target_rooms = 5 + level
    rooms = []
    for _attempt in range(200):
        if len(rooms) >= target_rooms:
            break
        room_w = 3 + rng.randbelow(4)
        room_h = 3 + rng.randbelow(3)
        room_x = 1 + rng.randbelow(width - room_w - 1)
        room_y = 1 + rng.randbelow(height - room_h - 1)
        room = (room_x, room_y, room_w, room_h)
        if any(_rooms_overlap(room, other) for other in rooms):
            continue
        rooms.append(room)
    interior.rooms = rooms
    for room in rooms:
        _carve_room(interior, room)
    centers = [interior.index(x + w // 2, y + h // 2)
               for (x, y, w, h) in rooms]
    entrance_room = min(
        range(len(rooms)),
        key=lambda i: (abs(centers[i] % width) + abs(centers[i] // width),
                       i))
    interior.entrance_cell = centers[entrance_room]
    ex, ey = interior.coords(interior.entrance_cell)
    guardian_room = max(
        range(len(rooms)),
        key=lambda i: (abs(centers[i] % width - ex)
                       + abs(centers[i] // width - ey), -i))
    interior.guardian_cell = centers[guardian_room]
    ordered = sorted(centers,
                     key=lambda c: (c % width, c // width, c))
    for i in range(len(ordered) - 1):
        _carve_corridor(interior, ordered[i], ordered[i + 1],
                        rng.randbelow(2) == 0)
    # Colocación determinista sobre suelo barajado.
    floor_cells = [idx for idx in range(width * height)
                   if interior.floor[idx]]
    shuffled = list(floor_cells)
    rng.shuffle(shuffled)

    def cheb(a: int, b: int) -> int:
        return max(abs(a % width - b % width),
                   abs(a // width - b // width))

    used = {interior.entrance_cell, interior.guardian_cell}
    entrance_room_cells = set()
    rx, ry, rw, rh = rooms[entrance_room]
    for cy in range(ry, ry + rh):
        for cx in range(rx, rx + rw):
            entrance_room_cells.add(interior.index(cx, cy))

    def place(count: int, min_entrance_dist: int,
              avoid_entrance_room: bool) -> list:
        chosen = []
        for relax in (0, 1):
            for cell in shuffled:
                if len(chosen) >= count:
                    return chosen
                if cell in used or cell in chosen:
                    continue
                if relax == 0:
                    if cheb(cell, interior.entrance_cell) \
                            < min_entrance_dist:
                        continue
                    if avoid_entrance_room \
                            and cell in entrance_room_cells:
                        continue
                chosen.append(cell)
        return chosen

    chest_count = 2 + level // 2
    for i, cell in enumerate(place(chest_count, 3, True)):
        interior.chests[i + 1] = DungeonChest(i + 1, cell)
        used.add(cell)
    trap_count = 4 + 2 * level
    for i, cell in enumerate(place(trap_count, 2, False)):
        interior.traps[i + 1] = DungeonTrap(
            i + 1, cell, TRAP_ORDER[i % len(TRAP_ORDER)])
        used.add(cell)
    enemy_count = 3 + 2 * level
    pool = DUNGEON_CATALOG[dungeon_type]["enemy_pool"]
    for i, cell in enumerate(place(enemy_count, 4, True)):
        type_id = pool[i % len(pool)]
        enemy = DungeonEnemy(
            interior._next_enemy_id, type_id, cell, width,
            scaled_enemy_stats(type_id, level),
            anchor_cell=interior.guardian_cell)
        interior.enemies[enemy.enemy_id] = enemy
        interior._next_enemy_id += 1
        used.add(cell)
    guardian_id = DUNGEON_CATALOG[dungeon_type]["guardian_id"]
    guardian = DungeonEnemy(
        interior._next_enemy_id, guardian_id, interior.guardian_cell,
        width, scaled_guardian_stats(guardian_id, level),
        is_guardian=True, anchor_cell=interior.guardian_cell)
    interior.enemies[guardian.enemy_id] = guardian
    interior.guardian_enemy_id = guardian.enemy_id
    interior._next_enemy_id += 1
    _repair_reachability(interior)
    return interior


def _repair_reachability(interior: DungeonInterior) -> None:
    """Garantía BFS: si algún suelo/cofre/guardián no es alcanzable
    desde la entrada, se talla un pasillo en L determinista
    (horizontal primero) hasta la primera celda inalcanzable en
    orden de índice, y se repite. Documentado en el contrato."""
    for _round in range(interior.width * interior.height):
        reachable = interior.reachable_from_entrance()
        unreachable = [idx for idx in range(
            interior.width * interior.height)
            if interior.floor[idx] and idx not in reachable]
        if not unreachable:
            return
        _carve_corridor(interior, interior.entrance_cell,
                        unreachable[0], True)
        interior.repairs += 1


def generate_dungeon_interior(seed: int, dungeon_type: str,
                              level: int) -> DungeonInterior:
    """Interior determinista por semilla derivada. Si una generación
    no logra 4 salas, se reintenta con semilla derivada
    (seed + intento*0x9E3779B9) hasta 20 veces; el último intento se
    acepta con las salas que tenga (la garantía BFS se repara igual).
    """
    interior = None
    for attempt in range(20):
        attempt_seed = (seed + attempt * 0x9E3779B9) & MASK32
        interior = _generate_once(attempt_seed, dungeon_type, level)
        interior.generation_attempts = attempt + 1
        if len(interior.rooms) >= 4:
            break
    return interior
