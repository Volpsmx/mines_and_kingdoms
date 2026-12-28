"""Espejo Python de los catálogos y reglas puras de Fase 4.

Unidades (src/military/), enemigos y oleadas (src/enemies/), jefe
(src/bosses/) y fórmula de daño/proyectiles (src/combat/). La
orquestación por tick vive en settlement_reference.SettlementSim,
igual que en GDScript vive en SettlementSim. Todo entero: posiciones
en milésimas de casilla, alcances en milésimas, enfriamientos en
ticks (10 ticks/s). Balance provisional documentado en
docs/12-validacion-fase4.md.

Regla de daño exacta: mitigado = max(1, bruto - armadura_efectiva),
donde armadura_efectiva = armadura contra físico y armadura//2
contra mágico. Contra edificios: bruto + bonus_asedio - armadura de
edificio (BUILDING_ARMOR), mínimo 1.
"""
from world_reference import ResourceType

WOOD = ResourceType.WOOD
STONE = ResourceType.STONE
IRON = ResourceType.IRON
GOLD = ResourceType.GOLD
FOOD = ResourceType.FOOD
CRYSTAL = ResourceType.CRYSTAL

# ------------------------------------------------------------ constantes
COMBAT_RNG_SEED_XOR = 0xC04BA7
RECRUIT_QUEUE_MAX = 5
UPKEEP_PERIOD_TICKS = 600  # mismo tick que el consumo de alimentos
SEPARATION_MILLI = 600
SEPARATION_PUSH_MILLI = 40
REPATH_TICKS = 20
EXPLORER_REVEAL_PERIOD_TICKS = 20
AMBUSH_RADIUS = 3
AMBUSH_EXPLORER_RADIUS = 5
AMBUSH_DAMAGE = 15
AMBUSH_COMPOSITION = ("trasgo", "trasgo", "orco")
TOWER_RANGE_MILLI = 5000
TOWER_DAMAGE = 18
TOWER_COOLDOWN_TICKS = 15
TOWER_PROJECTILE_SPEED_MILLI = 700
TOWER_SIGHT_CELLS = 6
WAVE_FIRST_TICK = 3600
WAVE_INTERVAL_TICKS = 3600
WAVE_WARNING_TICKS = 600
WAVE_RETRY_TICKS = 100
WAVE_MIN_CAMP_DISTANCE = 10
WAVE_CLEAR_GOLD_BASE = 10
WAVE_CLEAR_GOLD_PER_WAVE = 5
CAMP_FIRST_TICK = 5400
CAMP_INTERVAL_TICKS = 5400
CAMP_MIN_CAMP_DISTANCE = 8
CAMP_LEASH_CELLS = 8
CAMP_REWARD = {GOLD: 30, FOOD: 15}
BOSS_WAVE = 5
BOSS_PHASE2_PERCENT = 60
BOSS_PHASE3_PERCENT = 30
BOSS_CALL_COUNT = 4
BOSS_SLAM_PERIOD_TICKS = 120
BOSS_SLAM_TELEGRAPH_TICKS = 20
BOSS_SLAM_RADIUS_MILLI = 2000
BOSS_SLAM_DAMAGE = 35
BOSS_REWARD = {GOLD: 120, CRYSTAL: 10, FOOD: 40, IRON: 30}
# Dragón de campaña (Fase 8), espejo de CombatSystem.
DRAGON_GROUNDED_TICKS = 180
DRAGON_FLIGHT_TICKS = 120
DRAGON_BREATH_PERIOD_TICKS = 150
DRAGON_BREATH_FURY_PERIOD_TICKS = 90
DRAGON_BREATH_TELEGRAPH_TICKS = 25
DRAGON_BREATH_RADIUS_MILLI = 2600
DRAGON_BREATH_DAMAGE = 55
DRAGON_BREATH_BUILDING_DAMAGE = 45
DRAGON_LAND_RADIUS_MILLI = 1800
DRAGON_LAND_DAMAGE = 25
DRAGON_CALL_PHASE2 = ("trasgo", "trasgo", "orco", "esqueleto")
DRAGON_CALL_PHASE3 = ("orco", "arana", "bestia")
DRAGON_FURY_DAMAGE_BONUS = 12
DRAGON_GROUNDED_ARMOR_PENALTY = 3
DRAGON_FLYING_ARMOR_BONUS = 3
DRAGON_LANCER_BONUS = 18
DRAGON_ARCHER_BONUS = 8
DRAGON_MAGE_BONUS = 6
DRAGON_REWARD = {IRON: 60, GOLD: 300, FOOD: 80, CRYSTAL: 30}
SPIDER_SLOW_TICKS = 40
SPIDER_POISON_TICKS = 40
SPIDER_POISON_PERIOD_TICKS = 10
SPIDER_POISON_DAMAGE = 1
CHARGE_TICKS = 15
CHARGE_BONUS = 12
BEAST_CHARGE_TICKS = 12
BEAST_CHARGE_BONUS = 10
LANCER_BONUS = 10
MAGE_AOE_RADIUS_MILLI = 1500
FLEE_HP_PERCENT = 25

# Armadura por edificio contra daño de asedio (0 si no figura).
BUILDING_ARMOR = {
    "command_center": 2, "house": 0, "warehouse": 1, "farm": 0,
    "mine": 1, "barracks": 2, "defensive_tower": 2, "wall": 3,
    "workshop": 0, "smithy": 1, "watchtower": 1, "gate": 2,
}

# ------------------------------------------------------------ unidades
# Campos: id, name, role, hp, damage, armor, range_milli,
# cooldown_ticks, speed_milli, sight_cells, cost, train_ticks,
# pop_cost, upkeep_food (por periodo de 600 ticks), projectile_speed
# (0 = cuerpo a cuerpo), damage_type ("physical"/"magic"), tags.
UNIT_CATALOG = {
    "guerrero": {
        "id": "guerrero", "name": "Guerrero de la Vigilia",
        "role": "Línea de frente: aguanta y sostiene la posición",
        "hp": 90, "damage": 12, "armor": 4, "range_milli": 1200,
        "cooldown_ticks": 10, "speed_milli": 220, "sight_cells": 5,
        "cost": {FOOD: 20, IRON: 10, GOLD: 5}, "train_ticks": 100,
        "pop_cost": 1, "upkeep_food": 1, "projectile_speed_milli": 0,
        "damage_type": "physical", "tags": ("infantry",),
    },
    "arquero": {
        "id": "arquero", "name": "Arquero de Tejo Negro",
        "role": "Daño a distancia frágil: mata antes del contacto",
        "hp": 55, "damage": 10, "armor": 1, "range_milli": 4500,
        "cooldown_ticks": 14, "speed_milli": 230, "sight_cells": 6,
        "cost": {FOOD: 15, WOOD: 15, GOLD: 5}, "train_ticks": 120,
        "pop_cost": 1, "upkeep_food": 1, "projectile_speed_milli": 600,
        "damage_type": "physical", "tags": ("ranged",),
    },
    "explorador": {
        "id": "explorador", "name": "Explorador de Niebla",
        "role": "Revela casillas seguras adyacentes sin riesgo y "
                "protege del peligro en radio mayor",
        "hp": 60, "damage": 7, "armor": 1, "range_milli": 1400,
        "cooldown_ticks": 8, "speed_milli": 320, "sight_cells": 7,
        "cost": {FOOD: 15, WOOD: 10}, "train_ticks": 80,
        "pop_cost": 1, "upkeep_food": 1, "projectile_speed_milli": 0,
        "damage_type": "physical", "tags": ("scout",),
    },
    "lancero": {
        "id": "lancero", "name": "Lancero de la Marca",
        "role": "Anti-caballería y anti-bestias: +10 de daño contra "
                "bestias y arañas, alcance de lanza",
        "hp": 80, "damage": 10, "armor": 3, "range_milli": 1600,
        "cooldown_ticks": 12, "speed_milli": 230, "sight_cells": 5,
        "cost": {FOOD: 20, WOOD: 15, IRON: 10}, "train_ticks": 120,
        "pop_cost": 1, "upkeep_food": 1, "projectile_speed_milli": 0,
        "damage_type": "physical", "tags": ("infantry", "anti_beast"),
    },
    "caballeria": {
        "id": "caballeria", "name": "Caballería de Ceniza",
        "role": "Carga rápida: +12 de daño tras 1,5 s en movimiento",
        "hp": 110, "damage": 16, "armor": 3, "range_milli": 1300,
        "cooldown_ticks": 12, "speed_milli": 380, "sight_cells": 6,
        "cost": {FOOD: 30, IRON: 15, GOLD: 15}, "train_ticks": 180,
        "pop_cost": 2, "upkeep_food": 2, "projectile_speed_milli": 0,
        "damage_type": "physical", "tags": ("mounted",),
    },
    "mago": {
        "id": "mago", "name": "Mago del Velo",
        "role": "Daño mágico en área (radio 1.5) que mitiga la "
                "mitad de la armadura; cuesta cristales",
        "hp": 50, "damage": 14, "armor": 0, "range_milli": 4200,
        "cooldown_ticks": 20, "speed_milli": 210, "sight_cells": 6,
        "cost": {FOOD: 20, CRYSTAL: 8, GOLD: 20}, "train_ticks": 200,
        "pop_cost": 2, "upkeep_food": 1, "projectile_speed_milli": 450,
        "damage_type": "magic", "tags": ("ranged", "magic"),
    },
}
UNIT_ORDER = ("guerrero", "arquero", "explorador", "lancero",
              "caballeria", "mago")

# ------------------------------------------------------------ enemigos
# Campos como unidades más: loot, siege_bonus, flee_low_hp,
# min_range_milli (mantiene distancia), tags.
ENEMY_CATALOG = {
    "trasgo": {
        "id": "trasgo", "name": "Trasgo de Ceniza",
        "role": "Enjambre rápido y débil; huye con poca vida",
        "hp": 35, "damage": 6, "armor": 0, "range_milli": 1100,
        "cooldown_ticks": 8, "speed_milli": 300, "sight_cells": 5,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 0, "flee_low_hp": True, "min_range_milli": 0,
        "loot": {GOLD: 4, FOOD: 2}, "tags": ("swarm",),
    },
    "orco": {
        "id": "orco", "name": "Orco Desollador",
        "role": "Infantería dura de línea",
        "hp": 95, "damage": 12, "armor": 3, "range_milli": 1200,
        "cooldown_ticks": 11, "speed_milli": 220, "sight_cells": 5,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 2, "flee_low_hp": False, "min_range_milli": 0,
        "loot": {GOLD: 10, IRON: 4}, "tags": ("infantry",),
    },
    "esqueleto": {
        "id": "esqueleto", "name": "Esqueleto Arquero",
        "role": "A distancia; retrocede si te acercas demasiado",
        "hp": 50, "damage": 9, "armor": 1, "range_milli": 4200,
        "cooldown_ticks": 15, "speed_milli": 210, "sight_cells": 6,
        "projectile_speed_milli": 550, "damage_type": "physical",
        "siege_bonus": 0, "flee_low_hp": False, "min_range_milli": 1800,
        "loot": {GOLD: 8}, "tags": ("ranged", "undead"),
    },
    "troll": {
        "id": "troll", "name": "Troll de Asedio",
        "role": "Tanque lento que demuele edificios y murallas",
        "hp": 260, "damage": 22, "armor": 4, "range_milli": 1500,
        "cooldown_ticks": 18, "speed_milli": 170, "sight_cells": 5,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 18, "flee_low_hp": False, "min_range_milli": 0,
        "loot": {GOLD: 25, STONE: 10, FOOD: 10}, "tags": ("siege",),
    },
    "arana": {
        "id": "arana", "name": "Araña de Velo",
        "role": "Rápida; su mordida ralentiza y envenena",
        "hp": 60, "damage": 8, "armor": 1, "range_milli": 1200,
        "cooldown_ticks": 9, "speed_milli": 340, "sight_cells": 6,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 0, "flee_low_hp": False, "min_range_milli": 0,
        "loot": {GOLD: 8, CRYSTAL: 1}, "tags": ("beast", "poison"),
    },
    "bestia": {
        "id": "bestia", "name": "Bestia de Guerra",
        "role": "Carga brutal: +10 de daño tras 1,2 s corriendo",
        "hp": 140, "damage": 16, "armor": 2, "range_milli": 1300,
        "cooldown_ticks": 13, "speed_milli": 330, "sight_cells": 6,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 4, "flee_low_hp": False, "min_range_milli": 0,
        "loot": {FOOD: 16, GOLD: 12}, "tags": ("beast", "mounted"),
    },
}
ENEMY_ORDER = ("trasgo", "orco", "esqueleto", "troll", "arana", "bestia")

# Jefe menor de Fase 4 + dragón clímax de campaña (Fase 8).
BOSS_CATALOG = {
    "vorath": {
        "id": "vorath", "name": "Vorath, el Troll de Guerra",
        "role": "Jefe menor: llamada de trasgos al 60% y furia con "
                "golpe de área telegrafiado al 30%",
        "hp": 900, "damage": 30, "armor": 5, "range_milli": 1700,
        "cooldown_ticks": 16, "speed_milli": 185, "sight_cells": 7,
        "projectile_speed_milli": 0, "damage_type": "physical",
        "siege_bonus": 25, "flee_low_hp": False, "min_range_milli": 0,
        "loot": dict(BOSS_REWARD), "tags": ("boss", "siege"),
    },
    "dragon_ceniza": {
        "id": "dragon_ceniza", "name": "Vharok, la Corona de Ceniza",
        "role": "Clímax de campaña: vuelo, aliento telegrafiado, "
                "llamada al 60 % y furia al 30 %",
        "hp": 2400, "damage": 38, "armor": 7, "range_milli": 5200,
        "cooldown_ticks": 24, "speed_milli": 240, "sight_cells": 10,
        "projectile_speed_milli": 650, "damage_type": "magic",
        "siege_bonus": 45, "flee_low_hp": False, "min_range_milli": 0,
        "loot": dict(DRAGON_REWARD),
        "tags": ("boss", "dragon", "flying", "siege"),
    },
}


def enemy_entry(type_id):
    if type_id in ENEMY_CATALOG:
        return ENEMY_CATALOG[type_id]
    return BOSS_CATALOG.get(type_id)


def wave_composition(wave_index, difficulty_percent=100):
    """Composición exacta de la oleada n (1-based) como lista de ids.

    Base: trasgos 3+2n, orcos max(0,n-1), esqueletos max(0,n-2),
    arañas max(0,n-2), bestias max(0,n-2) desde la 3, trolls
    max(0,(n-2)//2) desde la 4. La oleada BOSS_WAVE añade a Vorath.
    Cada cuenta se escala por dificultad: ceil(base*percent/100),
    salvo Vorath (siempre 1). Orden de aparición: el de ENEMY_ORDER
    y Vorath al final.
    """
    n = wave_index
    base = {
        "trasgo": 3 + 2 * n,
        "orco": max(0, n - 1),
        "esqueleto": max(0, n - 2),
        "troll": max(0, (n - 2) // 2),
        "arana": max(0, n - 2),
        "bestia": max(0, n - 2) if n >= 3 else 0,
    }
    result = []
    for type_id in ENEMY_ORDER:
        count = base[type_id]
        if count > 0:
            count = (count * difficulty_percent + 99) // 100
        result.extend([type_id] * count)
    if n == BOSS_WAVE:
        result.append("vorath")
    return result


def camp_composition(camp_index):
    """Guardias del campamento n (1-based): trasgos y un orco, con
    esqueleto desde el 2.º y araña desde el 3.º."""
    result = ["trasgo"] * (2 + camp_index) + ["orco"]
    if camp_index >= 2:
        result.append("esqueleto")
    if camp_index >= 3:
        result.append("arana")
    return result


# ------------------------------------------------------------ reglas
def mitigated_damage(raw, armor, damage_type="physical"):
    effective = armor // 2 if damage_type == "magic" else armor
    return max(1, raw - effective)


def building_damage(raw, siege_bonus, building_id, extra_armor=0):
    return max(1, raw + siege_bonus
               - BUILDING_ARMOR.get(building_id, 0) - extra_armor)


def chebyshev_cells(a, b, width):
    return max(abs(a % width - b % width), abs(a // width - b // width))


def dist2_milli(ax, ay, bx, by):
    return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)


def isqrt(value):
    """Raíz cuadrada entera exacta (sin floats en la lógica)."""
    if value <= 0:
        return 0
    x = value
    y = (x + 1) // 2
    while y < x:
        x = y
        y = (x + value // x) // 2
    return x


# ------------------------------------------------------------ entidades
class MilitaryUnit:
    """Unidad del jugador. order: idle/move/attack_move/attack/
    hold/patrol. anchor = casilla de reposo/patrulla A."""

    def __init__(self, unit_id, type_id, cell, width):
        entry = UNIT_CATALOG[type_id]
        self.unit_id = unit_id
        self.type_id = type_id
        self.cell_idx = cell
        self.pos_milli_x = (cell % width) * 1000 + 500
        self.pos_milli_y = (cell // width) * 1000 + 500
        self.hp_max = entry["hp"]
        self.hp = entry["hp"]
        self.alive = True
        self.order = "idle"
        self.state = "idle"  # idle/moving/chasing/attacking/holding
        self.path = []
        self.dest_cell = cell
        self.anchor_cell = cell
        self.patrol_b_cell = cell
        self.patrol_to_b = True
        self.target_enemy_id = -1
        self.cooldown = 0
        self.repath_counter = 0
        self.last_target_cell = -1
        self.charge_counter = 0
        self.slow_ticks = 0
        self.poison_ticks = 0
        self.poison_counter = 0
        self.reveal_counter = 0
        # Fase 5: experiencia/nivel e interior de mazmorra.
        self.xp = 0
        self.level = 1
        self.in_dungeon = False

    @property
    def id(self):
        return self.unit_id

    def definition(self):
        return UNIT_CATALOG[self.type_id]


class EnemyUnit:
    """Enemigo (o jefe si type_id está en BOSS_CATALOG).
    ai_state: patrol/chase/attack/flee/siege/return.
    objective: wave/camp/ambush/debug/boss_call."""

    def __init__(self, enemy_id, type_id, cell, width, objective="debug",
                 anchor_cell=-1, wave_index=0, camp_id=-1):
        entry = enemy_entry(type_id)
        self.enemy_id = enemy_id
        self.type_id = type_id
        self.cell_idx = cell
        self.pos_milli_x = (cell % width) * 1000 + 500
        self.pos_milli_y = (cell // width) * 1000 + 500
        self.hp_max = entry["hp"]
        self.hp = entry["hp"]
        self.alive = True
        self.escaped = False
        self.ai_state = "patrol" if objective == "camp" else "chase"
        self.objective = objective
        self.anchor_cell = cell if anchor_cell < 0 else anchor_cell
        self.wave_index = wave_index
        self.camp_id = camp_id
        self.path = []
        self.dest_cell = cell
        self.target_kind = ""  # unit/worker/building
        self.target_id = -1
        self.cooldown = 0
        self.repath_counter = 0
        self.last_target_cell = -1
        self.charge_counter = 0
        self.slow_ticks = 0
        self.poison_ticks = 0
        self.poison_counter = 0
        self.wander_counter = 0
        self.patrol_target_cell = self.anchor_cell
        # Jefe
        self.boss_phase = 1 if type_id in BOSS_CATALOG else 0
        self.boss_called = False
        self.slam_counter = 0
        self.slam_telegraph_ticks = 0
        self.slam_cell = -1
        # Fase 5: última unidad que lo dañó (XP de muerte).
        self.last_attacker_unit_id = -1
        # Dragón (Fase 8): vuelo/tierra y aliento telegrafiado.
        self.dragon_flying = False
        self.dragon_state_ticks = 0
        self.breath_counter = 0
        self.breath_telegraph_ticks = 0
        self.breath_cell = -1
        self.dragon_called_final = False

    @property
    def id(self):
        return self.enemy_id

    @property
    def is_boss(self):
        return self.type_id in BOSS_CATALOG

    def definition(self):
        return enemy_entry(self.type_id)


class Projectile:
    """Proyectil simulado en lógica: persigue la posición actual del
    objetivo (o su última posición si muere) y al impactar aplica
    daño; con aoe_radius>0 salpica mitad (floor) a los demás
    enemigos del bando contrario dentro del radio."""

    def __init__(self, projectile_id, faction, x, y, target_kind,
                 target_id, target_x, target_y, speed, damage,
                 damage_type, aoe_radius, source_type,
                 source_unit_id=-1):
        self.projectile_id = projectile_id
        self.faction = faction  # "player" / "enemy"
        self.pos_milli_x = x
        self.pos_milli_y = y
        self.target_kind = target_kind  # unit/worker/enemy/building
        self.target_id = target_id
        self.target_x = target_x
        self.target_y = target_y
        self.speed_milli = speed
        self.damage = damage
        self.damage_type = damage_type
        self.aoe_radius_milli = aoe_radius
        self.source_type = source_type
        self.source_unit_id = source_unit_id
        self.alive = True
        self.impacted = False


class EnemyCamp:
    """Campamento enemigo en zona descubierta: guardias en patrulla
    con correa; al morir todos, botín y campamento despejado."""

    def __init__(self, camp_id, cell, guard_ids):
        self.camp_id = camp_id
        self.cell_idx = cell
        self.guard_ids = list(guard_ids)
        self.cleared = False
