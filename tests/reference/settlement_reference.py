"""Espejo Python exacto de la lógica pura de Fase 3 (asentamiento).

Replica la especificación cerrada de Fase 3: economía, catálogo de
edificios, validación de colocación, pathfinding A* determinista,
trabajadores, tareas y SettlementSim con tick fijo. Todo entero: las
posiciones van en milésimas de casilla y no hay aleatoriedad ni floats
en la lógica. Importa GridData/TileState/MinesweeperGame de
minesweeper_reference y Biome/ResourceType/WorldData/DiscoveryRegistry
de world_reference (mismo directorio, como los tests existentes).

Decisiones ante ambigüedades de la spec (interpretación más simple,
documentada aquí y espejada en GDScript):
- Las órdenes devuelven (True, "ok") o (False, motivo). Los motivos de
  colocación son los exactos de la spec; para el resto de órdenes se
  usan motivos cortos estables (unknown_instance, unknown_worker,
  out_of_bounds, no_deposit, not_discovered, not_revealed,
  not_transitable, no_path, not_built, not_damaged, max_level,
  already_upgrading, cannot_afford, population_cap,
  cannot_demolish_command_center, no_command_center, invalid_amount).
- "Adyacente" sin calificar = 4 direcciones (coherente con el
  movimiento ortogonal). Solo la mina (depósito) y la torre de
  vigilancia (radio Chebyshev) usan 8 direcciones, como dice la spec.
- not_revealed se dispara con casilla HIDDEN o FLAGGED; una casilla
  OCCUPIED sigue hasta occupied y una BLOCKED hasta blocked_terrain,
  para que esos motivos sean alcanzables en el orden dado.
- blocks_path hace BFS desde el conjunto de adyacentes transitables al
  centro de mando (los trabajadores pueden salir por cualquiera).
- Una orden repetida sobre el mismo objetivo (gather/repair/build) no
  duplica la tarea: sube su prioridad a 10 y devuelve ok.
- order_move desasigna la tarea actual del trabajador (queda abierta,
  salvo si era move, que se cancela) y le asigna el movimiento.
- La auto-asignación evalúa a los trabajadores IDLE contra las tareas
  existentes al empezar el paso 5 del tick y crea como máximo una
  tarea gather por trabajador y por depósito en ese paso; un depósito
  con tarea gather abierta no recibe otra (GATHER_MAX_WORKERS es por
  depósito, no solo por tarea).
- Si no hay dropoff alcanzable al volver con carga, el trabajador
  espera en RETURNING sin ruta y reintenta cada tick.
- El contador de consumo de madera de reparación vive en la tarea
  (persiste si cambia el reparador); se consume al completar cada
  bloque de 25 ticks efectivos de reparación (ticks 25, 50, ...).
- Demoler emite building_destroyed (la spec no define señal aparte) y
  el reembolso se aplica tras recalcular la capacidad resultante.
- La capacidad base y la población del centro de mando solo cuentan
  mientras el centro está en pie; si se destruye, capacity pasa a ser
  solo la de los almacenes y pop_cap solo la de las casas.
- Al revelar la torre de vigilancia vía game.reveal, el flood fill
  puede tocar casillas OCCUPIED de edificios: se restauran a OCCUPIED
  y se descuentan de revealed_safe para no alterar el estado del
  buscaminas. Los números nunca cambian.
- Ids de edificios, trabajadores y tareas empiezan en 1 y crecen.

Fauna cazable (addendum de Fase 3; catálogo/Creature/constantes en
fauna_reference.py, integración aquí en SettlementSim). Decisiones
ante ambigüedades de la spec de fauna:
- La semilla del RNG de fauna es world.seed ^ 0xFA07A (en Python el
  campo es WorldData.seed; la spec lo llama seed_value, nombre GDScript).
- spawn_creature (API de prueba) emite creature_spawned igual que la
  aparición automática, no está sujeto al tope de población (es
  depuración) y una casilla con depósito devuelve "occupied", igual
  que una con otra criatura viva. Orden de motivos: unknown_creature,
  out_of_bounds, not_discovered, not_transitable, invalid_biome,
  too_close_to_camp, occupied.
- Las criaturas muertas quedan en sim.creatures con alive=False (para
  que order_hunt responda creature_dead y no unknown_creature); los
  trabajadores muertos quedan en sim.workers con alive=False, hp
  recortado a 0, y población/alimentos/asignación cuentan solo vivos.
  order_move/order_stop_worker sobre un muerto: unknown_worker.
- El objetivo de una tarea de zona es la criatura viva más cercana a
  la casilla de la zona (Chebyshev, desempate menor id) dentro del
  radio; si la presa sale del radio se busca otra y si no hay ninguna
  la tarea se completa en la limpieza (paso 4) o al actualizar al
  cazador. Repetir order_hunt/order_hunt_zone no duplica: sube la
  prioridad a 10 (misma regla que gather).
- Cazador adyacente (Chebyshev <= 1) está WORKING y sigue a la presa
  (se mueve hacia su casilla) mientras el contador de ataque corre:
  si se quedara quieto, cualquier presa que huye abandonaría la
  adyacencia en menos de 15 ticks y nunca recibiría un golpe. Solo
  si al empezar su actualización ya no está adyacente se reinicia el
  contador y vuelve a perseguir. Así el brumol (huida 210) y el
  barrocolmillos (150) son cazables a velocidad 220 y la cristaluna
  (260) se escapa, como pide su diseño de rara escurridiza.
- Cazador adyacente (Chebyshev <= 1) se asigna WORKING aunque no haya
  ruta hasta la casilla de la criatura; si no está adyacente y no hay
  ruta, la tarea no es asignable a ese trabajador. Al perseguir, si
  pierde la ruta espera en MOVING y reintenta cada tick. Tras moverse
  y quedar adyacente pasa a WORKING; el contador de ataque empieza a
  contar al tick siguiente.
- La huida del cazador (hp <= 8) se dispara en cuanto recibe el daño
  (paso 8) o al actualizarse cazando (paso 7): abandona la tarea y
  vuelve RETURNING sin carga a una adyacente al centro de mando; si
  no hay ruta o no hay centro, queda IDLE donde está. La asignación
  de tareas HUNT salta trabajadores con hp <= 8.
- La casilla de la criatura es el último centro alcanzado, como la
  del trabajador (ver fauna_reference.py).
- El depredador se mueve primero y daña después, dentro de su
  actualización del paso 8, en ticks múltiplos de 20.
- Muerte de trabajador: libera su tarea (move/work_at se cancelan,
  el resto vuelve a abierta), la carga se pierde, evento worker_died.
- Regeneración: el contador solo avanza si el trabajador está vivo,
  con hp < 30, sin cazar y sin huir; cazar/huir/estar lleno lo
  reinicia a 0. +1 hp cada 50 ticks elegibles.
- Deambulación sin candidatas: la criatura se queda, objetivo = su
  casilla y contador a 0. Si ninguna vecina reduce la distancia al
  objetivo, se queda y contador = 200 (retarget al tick siguiente).
- Botín: add() por recurso en orden de índice ascendente; lo que no
  cabe en capacidad se pierde. Eventos: creature_spawned(id, type_id,
  cell), creature_hunted(id, type_id), worker_died(worker_id).
- El centro de mando tiene max_level 1: es precolocado, no construible
  y la spec no da su build_work, así que no es mejorable en Fase 3.
"""
import heapq
from collections import deque

from fauna_reference import (
    CREATURE_ATTACK_TICKS, FAUNA_BY_ID, FAUNA_CATALOG,
    FAUNA_MAX_CREATURES, FAUNA_MIN_CAMP_DISTANCE, FAUNA_RNG_SEED_XOR,
    FAUNA_SPAWN_PERIOD_TICKS, HUNT_ATTACK_TICKS, HUNT_DAMAGE,
    HUNT_MAX_WORKERS, HUNT_ZONE_RADIUS, WANDER_RADIUS,
    WANDER_RETARGET_TICKS, WORKER_FLEE_HP, WORKER_REGEN_TICKS,
    Creature, chebyshev,
)
from combat_reference import (
    AMBUSH_COMPOSITION, AMBUSH_DAMAGE, AMBUSH_EXPLORER_RADIUS,
    AMBUSH_RADIUS, BEAST_CHARGE_BONUS, BEAST_CHARGE_TICKS,
    BOSS_CALL_COUNT, BOSS_PHASE2_PERCENT, BOSS_PHASE3_PERCENT,
    BOSS_SLAM_DAMAGE, BOSS_SLAM_PERIOD_TICKS, BOSS_SLAM_RADIUS_MILLI,
    BOSS_SLAM_TELEGRAPH_TICKS, BOSS_WAVE, CAMP_FIRST_TICK,
    CAMP_INTERVAL_TICKS, CAMP_LEASH_CELLS, CAMP_MIN_CAMP_DISTANCE,
    CAMP_REWARD, CHARGE_BONUS, CHARGE_TICKS, COMBAT_RNG_SEED_XOR,
    DRAGON_BREATH_BUILDING_DAMAGE, DRAGON_BREATH_DAMAGE,
    DRAGON_BREATH_FURY_PERIOD_TICKS, DRAGON_BREATH_PERIOD_TICKS,
    DRAGON_BREATH_RADIUS_MILLI, DRAGON_BREATH_TELEGRAPH_TICKS,
    DRAGON_ARCHER_BONUS, DRAGON_CALL_PHASE2, DRAGON_CALL_PHASE3,
    DRAGON_FLIGHT_TICKS, DRAGON_FURY_DAMAGE_BONUS,
    DRAGON_GROUNDED_TICKS, DRAGON_LANCER_BONUS, DRAGON_MAGE_BONUS,
    DRAGON_LAND_DAMAGE, DRAGON_LAND_RADIUS_MILLI,
    ENEMY_CATALOG, EXPLORER_REVEAL_PERIOD_TICKS, FLEE_HP_PERCENT,
    LANCER_BONUS, MAGE_AOE_RADIUS_MILLI, RECRUIT_QUEUE_MAX, REPATH_TICKS,
    SEPARATION_MILLI, SEPARATION_PUSH_MILLI, SPIDER_POISON_DAMAGE,
    SPIDER_POISON_PERIOD_TICKS, SPIDER_POISON_TICKS, SPIDER_SLOW_TICKS,
    TOWER_COOLDOWN_TICKS, TOWER_DAMAGE, TOWER_PROJECTILE_SPEED_MILLI,
    TOWER_RANGE_MILLI, UNIT_CATALOG, WAVE_CLEAR_GOLD_BASE,
    WAVE_CLEAR_GOLD_PER_WAVE, WAVE_FIRST_TICK, WAVE_INTERVAL_TICKS,
    WAVE_MIN_CAMP_DISTANCE, WAVE_RETRY_TICKS, WAVE_WARNING_TICKS,
    BUILDING_ARMOR, EnemyCamp, EnemyUnit, MilitaryUnit, Projectile,
    building_damage,
    camp_composition, chebyshev_cells, dist2_milli, enemy_entry, isqrt,
    mitigated_damage, wave_composition,
)
from minesweeper_reference import (
    GameStatus, SeededRng, TileContent, TileState, compute_numbers,
)
from progression_reference import (
    CARD_CATALOG, CARD_DRAFT_OPTIONS, CARD_HAND_LIMIT,
    CARD_INITIAL_HAND, CARD_ORDER, CARD_RNG_SEED_XOR,
    DUNGEON_CATALOG, DUNGEON_CLEAR_RENOWN_PER_LEVEL,
    DUNGEON_ORDER, DUNGEON_RNG_SEED_XOR, DUNGEON_SIGHT_CELLS,
    EXPEDITION_ENTER_RADIUS, EXPEDITION_MAX_UNITS,
    GUARDIAN_CALL_COUNT, GUARDIAN_CATALOG, GUARDIAN_PHASE2_PERCENT,
    GUARDIAN_PHASE3_PERCENT, GUARDIAN_SLAM_DAMAGE_BASE,
    GUARDIAN_SLAM_DAMAGE_PER_LEVEL, GUARDIAN_SLAM_PERIOD_TICKS,
    GUARDIAN_SLAM_RADIUS_MILLI, GUARDIAN_SLAM_TELEGRAPH_TICKS,
    MODIFIER_CAPS, OBJECTIVE_CATALOG, OBJECTIVE_ORDER,
    RELIC_CATALOG, RELIC_EXHAUSTED_REWARD, RELIC_ORDER,
    RELIC_RNG_SEED_XOR, RENOWN_BOSS, RENOWN_CAMP,
    RENOWN_WAVE_PER_INDEX, TRAP_DISARM_TICKS, XP_ASSIST_RADIUS,
    XP_BY_ENEMY, DungeonEnemy, DungeonEntrance,
    DungeonUnitState, Expedition,
    build_deck, chest_loot, dungeon_count_for_area,
    dungeon_level_for, dungeon_type_for_biome, guardian_reward,
    guardian_xp, kingdom_level_for_renown, scaled_enemy_stats,
    trap_stats, unit_armor_bonus, unit_damage_bonus, unit_hp_bonus,
    unit_level_for_xp,
)
from world_reference import Biome, ResourceType

# ------------------------------------------------------------ constantes

TICKS_PER_SECOND = 10
RESOURCE_COUNT = 7
START_RESOURCES = {
    ResourceType.WOOD: 60,
    ResourceType.STONE: 30,
    ResourceType.IRON: 0,
    ResourceType.GOLD: 20,
    ResourceType.FOOD: 40,
    ResourceType.CRYSTAL: 0,
}
BASE_CAPACITY = 200
FOOD_PERIOD_TICKS = 600
INITIAL_WORKERS = 3
COMMAND_POP = 5
HOUSE_POP = 4
TRAIN_COST = {ResourceType.FOOD: 20, ResourceType.GOLD: 5}
TRAIN_TICKS = 100
SPEED_MILLI = 220
CARRY_CAPACITY = 10
WORKER_HP = 30
GATHER_TICKS_PER_UNIT = 10
GATHER_TICKS_WITH_WORKSHOP = 7
BUILD_MAX_WORKERS = 3
GATHER_MAX_WORKERS = 2
REPAIR_MAX_WORKERS = 1
WORK_AT_SLOTS = 1
REPAIR_HP_PER_TICK = 2
REPAIR_WOOD_EVERY_TICKS = 25
MAX_BUILDING_LEVEL = 3
WATCHTOWER_RADIUS = 3

PRIORITY_PLAYER = 10
PRIORITY_AUTO_BUILD = 5
PRIORITY_AUTO_GATHER = 0

WORKER_IDLE = "IDLE"
WORKER_MOVING = "MOVING"
WORKER_WORKING = "WORKING"
WORKER_RETURNING = "RETURNING"
WORKER_WAITING = "WAITING"

TASK_GATHER = "gather"
TASK_BUILD = "build"
TASK_REPAIR = "repair"
TASK_WORK_AT = "work_at"
TASK_MOVE = "move"
TASK_HUNT = "hunt"

# Coste de entrar a una casilla por bioma (agua intransitable).
BIOME_ENTER_COST = {
    Biome.PLAINS: 10,
    Biome.FOREST: 12,
    Biome.MOUNTAIN: 18,
    Biome.SNOW: 14,
    Biome.DESERT: 14,
    Biome.SWAMP: 16,
    Biome.WATER: -1,
    Biome.COAST: 10,
    Biome.RIVER: 20,
}
# Fase 7: misma tabla indexada por entero de bioma para el bucle A*.
ENTER_COST_BY_BIOME = tuple(
    BIOME_ENTER_COST[Biome(i)] for i in range(9))

# ------------------------------------------------------------ catálogo

# Campos de cada entrada: id, name, cost (ResourceType->cantidad),
# build_work, hp, buildable, max_level, pop_bonus y capacity_bonus por
# nivel, dropoff, producer, production_period/resource/amount/inputs
# (la mina usa production_alt_* cuando hay hierro adyacente), terrain
# ("any" salvo agua/río, "farm", "mine"), prereq, blocks_movement,
# reveal_radius. Balance provisional según la spec.
BUILDING_CATALOG = {
    "command_center": {
        "id": "command_center", "name": "Centro de mando",
        "cost": {ResourceType.WOOD: 100, ResourceType.STONE: 50},
        "build_work": 0, "hp": 500, "buildable": False,
        "max_level": 1, "pop_bonus": COMMAND_POP,
        "capacity_bonus": BASE_CAPACITY, "dropoff": True,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": True, "gate": False,
    },
    "house": {
        "id": "house", "name": "Casa",
        "cost": {ResourceType.WOOD: 30},
        "build_work": 100, "hp": 120, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": HOUSE_POP,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "warehouse": {
        "id": "warehouse", "name": "Almacén",
        "cost": {ResourceType.WOOD: 40, ResourceType.STONE: 10},
        "build_work": 150, "hp": 200, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 200, "dropoff": True,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "farm": {
        "id": "farm", "name": "Granja",
        "cost": {ResourceType.WOOD: 25},
        "build_work": 120, "hp": 100, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": True, "production_period": 20,
        "production_resource": ResourceType.FOOD,
        "production_amount": 1, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "farm", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "mine": {
        "id": "mine", "name": "Mina",
        "cost": {ResourceType.WOOD: 30, ResourceType.STONE: 20},
        "build_work": 180, "hp": 180, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": True, "production_period": 30,
        "production_resource": ResourceType.STONE,
        "production_amount": 1, "production_inputs": {},
        "production_alt_period": 40,
        "production_alt_resource": ResourceType.IRON,
        "terrain": "mine", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "barracks": {
        "id": "barracks", "name": "Cuartel",
        "cost": {ResourceType.WOOD: 60, ResourceType.STONE: 30,
                 ResourceType.IRON: 10},
        "build_work": 300, "hp": 300, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": "house", "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "defensive_tower": {
        "id": "defensive_tower", "name": "Torre defensiva",
        "cost": {ResourceType.STONE: 60, ResourceType.WOOD: 20,
                 ResourceType.IRON: 10},
        "build_work": 300, "hp": 400, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "wall": {
        "id": "wall", "name": "Muralla",
        "cost": {ResourceType.STONE: 10},
        "build_work": 40, "hp": 250, "buildable": True,
        "max_level": 1, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "gate": {
        "id": "gate", "name": "Puerta de muralla",
        "cost": {ResourceType.STONE: 15, ResourceType.IRON: 5},
        "build_work": 60, "hp": 180, "buildable": True,
        "max_level": 1, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": "wall", "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": True,
    },
    "workshop": {
        "id": "workshop", "name": "Taller",
        "cost": {ResourceType.WOOD: 50, ResourceType.STONE: 20},
        "build_work": 220, "hp": 180, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "smithy": {
        "id": "smithy", "name": "Herrería",
        "cost": {ResourceType.STONE: 40, ResourceType.WOOD: 20,
                 ResourceType.IRON: 5},
        "build_work": 260, "hp": 200, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": True, "production_period": 40,
        "production_resource": ResourceType.GOLD,
        "production_amount": 2,
        "production_inputs": {ResourceType.IRON: 1,
                              ResourceType.WOOD: 1},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": 0, "trains_workers": False, "gate": False,
    },
    "watchtower": {
        "id": "watchtower", "name": "Torre de vigilancia",
        "cost": {ResourceType.WOOD: 40, ResourceType.STONE: 20,
                 ResourceType.CRYSTAL: 2},
        "build_work": 240, "hp": 150, "buildable": True,
        "max_level": MAX_BUILDING_LEVEL, "pop_bonus": 0,
        "capacity_bonus": 0, "dropoff": False,
        "producer": False, "production_period": 0,
        "production_resource": ResourceType.NONE,
        "production_amount": 0, "production_inputs": {},
        "production_alt_period": 0,
        "production_alt_resource": ResourceType.NONE,
        "terrain": "any", "prereq": None, "blocks_movement": True,
        "reveal_radius": WATCHTOWER_RADIUS, "trains_workers": False, "gate": False,
    },
}

# Alias con el nombre de la spec (BuildingCatalog como dict).
BuildingCatalog = BUILDING_CATALOG


def hp_max_for_level(building_id: str, level: int) -> int:
    base = BUILDING_CATALOG[building_id]["hp"]
    return base * (100 + 50 * (level - 1)) // 100


def production_period_for_level(base_period: int, level: int) -> int:
    return base_period * 100 // (100 + 25 * (level - 1))


def upgrade_cost(building_id: str, current_level: int) -> dict:
    """Coste de mejorar de current_level a current_level+1."""
    return {resource: amount * current_level
            for resource, amount
            in BUILDING_CATALOG[building_id]["cost"].items()}


def demolish_refund(building_id: str) -> dict:
    """floor(coste_base / 2) por recurso; las mejoras no se reembolsan."""
    return {resource: amount // 2
            for resource, amount
            in BUILDING_CATALOG[building_id]["cost"].items()}


def adjacent4(idx: int, width: int, height: int) -> list[int]:
    """Vecinos ortogonales en orden norte, este, sur, oeste."""
    x, y = idx % width, idx // width
    result = []
    if y > 0:
        result.append(idx - width)
    if x + 1 < width:
        result.append(idx + 1)
    if y + 1 < height:
        result.append(idx + width)
    if x > 0:
        result.append(idx - 1)
    return result


def adjacent8(idx: int, width: int, height: int) -> list[int]:
    x, y = idx % width, idx // width
    result = []
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            if dx == 0 and dy == 0:
                continue
            nx, ny = x + dx, y + dy
            if 0 <= nx < width and 0 <= ny < height:
                result.append(ny * width + nx)
    return result


def cell_center_milli(idx: int, width: int) -> tuple[int, int]:
    return ((idx % width) * 1000 + 500, (idx // width) * 1000 + 500)


# ------------------------------------------------------------ economía

class ResourceBank:
    """Banco de recursos: amounts[7], capacidad igual para todos.

    Si la capacidad baja bajo lo almacenado, lo almacenado se conserva
    pero add() no añade hasta bajar de la capacidad. Nunca se destruyen
    recursos por perder un almacén. Cada cambio real notifica a los
    listeners (espejo de la señal resources_changed).
    """

    def __init__(self, amounts=None, capacity: int = BASE_CAPACITY):
        self.amounts = [0] * RESOURCE_COUNT
        if amounts:
            if isinstance(amounts, dict):
                for resource, amount in amounts.items():
                    self.amounts[int(resource)] = int(amount)
            else:
                for i, amount in enumerate(amounts):
                    self.amounts[i] = int(amount)
        self.capacity = int(capacity)
        self.listeners = []
        self.changed_count = 0

    def _notify(self) -> None:
        self.changed_count += 1
        for listener in list(self.listeners):
            listener()

    def amount(self, resource) -> int:
        return self.amounts[int(resource)]

    def space(self, resource) -> int:
        return max(0, self.capacity - self.amounts[int(resource)])

    def can_afford(self, cost: dict) -> bool:
        return all(self.amounts[int(resource)] >= amount
                   for resource, amount in cost.items())

    def spend(self, cost: dict) -> bool:
        """Atómico: si no alcanza todo, no gasta nada."""
        if not self.can_afford(cost):
            return False
        spent = False
        for resource, amount in cost.items():
            if amount:
                self.amounts[int(resource)] -= amount
                spent = True
        if spent:
            self._notify()
        return True

    def add(self, resource, amount: int) -> int:
        """Añade con clamp a capacidad; devuelve lo realmente añadido."""
        resource = int(resource)
        if resource == ResourceType.NONE or amount <= 0:
            return 0
        added = min(amount, self.space(resource))
        if added > 0:
            self.amounts[resource] += added
            self._notify()
        return added

    def set_capacity(self, capacity: int) -> None:
        capacity = int(capacity)
        if capacity != self.capacity:
            self.capacity = capacity
            self._notify()


# ------------------------------------------------------------ entidades

class BuildingInstance:
    """Edificio concreto: estado "site" (obra) o "built" (en pie)."""

    def __init__(self, instance_id: int, building_id: str, cell: int,
                 state: str = "site", level: int = 1):
        self.instance_id = instance_id
        self.building_id = building_id
        self.cell = cell
        self.state = state
        self.level = level
        self.hp_max = hp_max_for_level(building_id, level)
        self.hp = self.hp_max
        entry = BUILDING_CATALOG[building_id]
        self.build_progress = 0
        self.build_work = entry["build_work"] if state == "site" else 0
        self.upgrading = False
        self.upgrade_progress = 0
        self.upgrade_work = 0
        self.production_progress = 0

    @property
    def id(self) -> int:
        return self.instance_id

    @property
    def definition(self) -> dict:
        return BUILDING_CATALOG[self.building_id]

    @property
    def is_built(self) -> bool:
        return self.state == "built"


class Worker:
    """Trabajador: posición entera en milésimas de casilla."""

    def __init__(self, worker_id: int, cell: int, width: int):
        self.worker_id = worker_id
        self.state = WORKER_IDLE
        self.cell_idx = cell
        self.pos_milli_x, self.pos_milli_y = cell_center_milli(cell, width)
        self.hp = WORKER_HP
        self.task_id = -1
        self.path: list[int] = []
        self.carry_resource = ResourceType.NONE
        self.carry_amount = 0
        self.gather_counter = 0
        self.dropoff_building_id = -1
        self.alive = True
        self.fleeing = False
        self.attack_counter = 0
        self.hunt_creature_id = -1
        self.hunt_last_creature_cell = -1
        self.hunt_repath_counter = 0
        self.regen_counter = 0
        # Fase 4: estados de la araña de velo.
        self.slow_ticks = 0
        self.poison_ticks = 0
        self.poison_counter = 0

    @property
    def id(self) -> int:
        return self.worker_id


class Task:
    """Tarea abierta asignable a trabajadores (máx. max_workers)."""

    def __init__(self, task_id: int, kind: str, priority: int,
                 target_cell: int = -1, building_instance_id: int = -1,
                 max_workers: int = 1, is_upgrade: bool = False,
                 target_creature_id: int = -1, zone_cell: int = -1):
        self.task_id = task_id
        self.kind = kind
        self.priority = priority
        self.target_cell = target_cell
        self.building_instance_id = building_instance_id
        self.max_workers = max_workers
        self.is_upgrade = is_upgrade
        self.assigned_worker_ids: list[int] = []
        self.repair_counter = 0
        self.target_creature_id = target_creature_id
        self.zone_cell = zone_cell

    @property
    def id(self) -> int:
        return self.task_id

    @property
    def type(self) -> str:
        return self.kind


# ------------------------------------------------------------ pathfinding

def is_transitable(world, grid, registry, building_cells, idx: int,
                   gate_cells=frozenset()) -> bool:
    """Transitable: descubierta, REVEALED, no bloqueada, sin edificio.
    Depósito revelado sí; marcada/oculta no. Fase 5: una puerta de
    muralla construida (gate_cells) es transitable para el jugador
    aunque su casilla esté OCCUPIED; para enemigos/fauna se pasa
    gate_cells vacío y la puerta bloquea como la muralla."""
    if idx < 0 or idx >= world.width * world.height:
        return False
    if idx in building_cells and idx not in gate_cells:
        return False
    if world.blocked[idx] or world.biomes[idx] == Biome.WATER:
        return False
    if not registry.is_discovered(idx):
        return False
    if idx in gate_cells:
        return True
    return grid.states[idx] == TileState.REVEALED


def find_path(world, grid, registry, building_cells, start: int,
              goal: int, goal_adjacent_ok: bool = False,
              gate_cells=frozenset()) -> dict:
    """A* determinista 4 direcciones.

    Devuelve {"path": [índices sin start, con destino], "cost": int};
    sin ruta path vacío y cost -1. Si goal no es transitable y
    goal_adjacent_ok, el destino es la adyacente transitable de menor
    coste total (desempate menor índice); si goal es transitable se va
    a goal aunque goal_adjacent_ok. La casilla inicial siempre se
    considera transitable (salir de dentro de un edificio).
    Desempate de cola (f, h, índice); vecinos N, E, S, O.
    """
    width, height = world.width, world.height
    count = width * height
    if not (0 <= start < count and 0 <= goal < count):
        return {"path": [], "cost": -1}
    if is_transitable(world, grid, registry, building_cells, goal,
                      gate_cells):
        goals = {goal}
    elif goal_adjacent_ok:
        goals = {n for n in adjacent4(goal, width, height)
                 if is_transitable(world, grid, registry,
                                   building_cells, n, gate_cells)}
        if start in goals or start == goal:
            return {"path": [], "cost": 0}
        if not goals:
            return {"path": [], "cost": -1}
    elif start == goal:
        return {"path": [], "cost": 0}
    else:
        return {"path": [], "cost": -1}
    if start in goals:
        return {"path": [], "cost": 0}

    goal_coords = [(g % width, g // width) for g in goals]
    # Fase 7: referencias locales y transitabilidad en línea. Mismo
    # orden de vecinos (N, E, S, O), mismo desempate (f, h, índice)
    # y misma condición de mejora estricta: la ruta no cambia.
    biomes = world.biomes
    blocked = world.blocked
    states = grid.states
    discovered = registry.discovered
    water = Biome.WATER
    revealed = TileState.REVEALED
    enter_cost = ENTER_COST_BY_BIOME
    heappop = heapq.heappop
    heappush = heapq.heappush

    def heuristic(idx: int) -> int:
        x, y = idx % width, idx // width
        return min(abs(x - gx) + abs(y - gy)
                   for gx, gy in goal_coords) * 10

    best_g = {start: 0}
    parent = {start: -1}
    start_h = heuristic(start)
    heap = [(start_h, start_h, start, 0)]
    found = -1
    while heap:
        _f, _h, idx, g = heappop(heap)
        if g > best_g.get(idx, -1):
            continue
        if idx in goals:
            found = idx
            break
        x, y = idx % width, idx // width
        neighbors = []
        if y > 0:
            neighbors.append(idx - width)
        if x + 1 < width:
            neighbors.append(idx + 1)
        if y + 1 < height:
            neighbors.append(idx + width)
        if x > 0:
            neighbors.append(idx - 1)
        for neighbor in neighbors:
            if neighbor in building_cells \
                    and neighbor not in gate_cells:
                continue
            if blocked[neighbor] or biomes[neighbor] == water:
                continue
            if not discovered[neighbor]:
                continue
            if neighbor not in gate_cells \
                    and states[neighbor] != revealed:
                continue
            new_g = g + enter_cost[biomes[neighbor]]
            if neighbor not in best_g or new_g < best_g[neighbor]:
                best_g[neighbor] = new_g
                parent[neighbor] = idx
                h = heuristic(neighbor)
                heappush(heap, (new_g + h, h, neighbor, new_g))
    if found < 0:
        return {"path": [], "cost": -1}
    path = []
    cursor = found
    while cursor != start:
        path.append(cursor)
        cursor = parent[cursor]
    path.reverse()
    return {"path": path, "cost": best_g[found]}


class Pathfinder:
    """Fachada con el nombre de la spec; la lógica vive en find_path."""

    is_transitable = staticmethod(is_transitable)
    find_path = staticmethod(find_path)


# ------------------------------------------------------------ colocación

def _terrain_valid(world, entry: dict, cell: int) -> bool:
    biome = Biome(world.biomes[cell])
    rule = entry["terrain"]
    if rule == "farm":
        return biome in (Biome.PLAINS, Biome.COAST)
    if rule == "mine":
        if biome in (Biome.MOUNTAIN, Biome.DESERT, Biome.SNOW):
            return True
        for neighbor in adjacent8(cell, world.width, world.height):
            if world.resources[neighbor] in (ResourceType.STONE,
                                             ResourceType.IRON) \
                    and world.resource_amounts[neighbor] > 0:
                return True
        return False
    return biome not in (Biome.WATER, Biome.RIVER)


def _blocks_path(world, grid, registry, buildings, candidate: int,
                 candidate_is_gate: bool = False) -> bool:
    building_cells = {b.cell for b in buildings}
    blocked_cells = building_cells | {candidate}
    # Fase 5: las puertas construidas dejan pasar al jugador y una
    # puerta candidata también (una vez construida no encierra).
    gate_cells = {b.cell for b in buildings
                  if b.building_id == "gate" and b.is_built}
    if candidate_is_gate:
        gate_cells.add(candidate)
    command = None
    for building in buildings:
        if building.building_id == "command_center":
            command = building
            break
    if command is None:
        return True
    starts = [n for n in adjacent4(command.cell, world.width,
                                   world.height)
              if is_transitable(world, grid, registry, blocked_cells, n,
                                gate_cells)]
    if not starts:
        return True
    visited = set(starts)
    queue = deque(starts)
    while queue:
        idx = queue.popleft()
        for neighbor in adjacent4(idx, world.width, world.height):
            if neighbor not in visited and is_transitable(
                    world, grid, registry, blocked_cells, neighbor,
                    gate_cells):
                visited.add(neighbor)
                queue.append(neighbor)
    for building in buildings:
        if not any(n in visited for n in adjacent4(
                building.cell, world.width, world.height)):
            return True
    for idx in range(world.width * world.height):
        if world.resources[idx] != ResourceType.NONE \
                and world.resource_amounts[idx] > 0 \
                and registry.is_discovered(idx) and idx not in visited:
            return True
    if not any(n in visited for n in adjacent4(
            candidate, world.width, world.height)):
        return True
    return False


def validate_placement(world, grid, registry, bank, buildings,
                       building_id: str, cell: int) -> str:
    """Motivo de rechazo exacto de la spec, o "" si es válido.

    Orden: unknown_building, not_buildable, out_of_bounds,
    not_discovered, not_revealed, blocked_terrain, deposit_present,
    occupied, invalid_terrain, missing_prereq, cannot_afford,
    blocks_path.
    """
    if building_id not in BUILDING_CATALOG:
        return "unknown_building"
    entry = BUILDING_CATALOG[building_id]
    if not entry["buildable"]:
        return "not_buildable"
    if not isinstance(cell, int) or cell < 0 \
            or cell >= world.width * world.height:
        return "out_of_bounds"
    if not registry.is_discovered(cell):
        return "not_discovered"
    if grid.states[cell] in (TileState.HIDDEN, TileState.FLAGGED):
        return "not_revealed"
    if world.blocked[cell] or grid.states[cell] == TileState.BLOCKED:
        return "blocked_terrain"
    if world.resources[cell] != ResourceType.NONE:
        return "deposit_present"
    if any(b.cell == cell for b in buildings):
        return "occupied"
    if not _terrain_valid(world, entry, cell):
        return "invalid_terrain"
    prereq = entry["prereq"]
    if prereq is not None and not any(
            b.building_id == prereq and b.is_built for b in buildings):
        return "missing_prereq"
    if not bank.can_afford(entry["cost"]):
        return "cannot_afford"
    if _blocks_path(world, grid, registry, buildings, cell,
                    entry.get("gate", False)):
        return "blocks_path"
    return ""


class PlacementValidator:
    """Fachada con el nombre de la spec."""

    validate = staticmethod(validate_placement)


# ------------------------------------------------------------ simulación

class SettlementSim:
    """Orquestador puro de Fase 3. Constructor (world, grid, game,
    registry): centro de mando en start_cell, banco inicial, 3
    trabajadores en adyacentes transitables de menor índice."""

    def __init__(self, world, grid, game, registry,
                 wave_difficulty_percent=100, campaign_config=None):
        self.world = world
        self.grid = grid
        self.game = game
        self.registry = registry
        self.events: list[tuple] = []
        self.bank = ResourceBank(START_RESOURCES, BASE_CAPACITY)
        self.bank.listeners.append(
            lambda: self.events.append(("resources_changed",)))
        self.buildings: dict[int, BuildingInstance] = {}
        self.workers: dict[int, Worker] = {}
        self.tasks: dict[int, Task] = {}
        self.creatures: dict[int, Creature] = {}
        self.fauna_rng = SeededRng(world.seed ^ FAUNA_RNG_SEED_XOR)
        self._next_building_id = 1
        self._next_worker_id = 1
        self._next_task_id = 1
        self._next_creature_id = 1
        self.tick_count = 0
        # Fase 7: cachés de casillas con edificio/puerta. Se invalidan
        # al colocar, retirar o completar un edificio; el tamaño se
        # comprueba además por si una prueba inserta edificios a mano.
        self._building_cells_cache = None
        self._gate_cells_cache = None
        self._cells_cache_dirty = True
        self._cells_cache_size = -1
        self.auto_assign = True
        self.starving = False
        self.settlement_defeated = False
        self.train_queue: list[int] = []  # ticks restantes, FIFO
        # --- Fase 4: ejército, combate, enemigos, oleadas, jefe ---
        self.units: dict[int, MilitaryUnit] = {}
        self.enemies: dict[int, EnemyUnit] = {}
        self.projectiles: dict[int, Projectile] = {}
        self.camps: dict[int, EnemyCamp] = {}
        self.recruit_queues: dict[int, list] = {}
        self.tower_cooldowns: dict[int, int] = {}
        self.combat_rng = SeededRng(world.seed ^ COMBAT_RNG_SEED_XOR)
        self.wave_difficulty_percent = wave_difficulty_percent
        self.military_starving = False
        self.next_wave_index = 1
        self.active_wave_index = 0
        self.next_wave_tick = WAVE_FIRST_TICK
        self.wave_warning_announced = False
        self.wave_enemy_ids: list[int] = []
        self.boss_defeated = False
        self.camps_spawned = 0
        self.next_camp_tick = CAMP_FIRST_TICK
        self.impacts: list[tuple] = []  # (tick, x, y, kind) presentación
        self._next_unit_id = 1
        self._next_enemy_id = 1
        self._next_projectile_id = 1
        self._next_camp_id = 1
        # --- Fase 5: mazmorras, cartas, reliquias, progresión ---
        self.dungeons: dict[int, DungeonEntrance] = {}
        self.active_expedition = None
        self.card_rng = SeededRng(world.seed ^ CARD_RNG_SEED_XOR)
        self.deck: list = build_deck(self.card_rng)
        self.hand: list = []
        self.discard_pile: list = []
        for _i in range(CARD_INITIAL_HAND):
            self.hand.append(self.deck.pop())
        self.active_draft = None  # {"source": str, "options": [ids]}
        self.draft_queue: list = []  # fuentes en cola
        self.active_modifiers: list = []  # dicts kind/magnitude/expires
        relic_rng = SeededRng(world.seed ^ RELIC_RNG_SEED_XOR)
        self.relic_order: list = list(RELIC_ORDER)
        relic_rng.shuffle(self.relic_order)
        self.relics_owned: list = []
        self.renown = 0
        self.completed_objectives: set = set()
        self.waves_cleared_count = 0
        self.camps_cleared_count = 0
        self.dungeons_cleared_count = 0
        # --- Fase 8: campaña, tutorial, dragón, métricas ---
        self.campaign = None
        self.campaign_level_id = ""
        self.campaign_outcome = ""
        self.allowed_buildings = []
        self.allowed_units = []
        self.dungeon_count_override = -1
        self.fauna_cap_bonus = 0
        self.wave_interval_ticks = WAVE_INTERVAL_TICKS
        self.camp_interval_ticks = CAMP_INTERVAL_TICKS
        self.dragon_tick = 0
        self.dragon_reveal_percent = 0
        self.dragon_spawned = False
        self.dragon_defeated = False
        self.buildings_completed_count = 0
        self.flags_placed_count = 0
        self.gather_orders_count = 0
        self.dungeons_entered_count = 0
        self.units_recruited_count = 0
        self.cards_played_count = 0
        self.creatures_hunted_count = 0
        self._apply_campaign_config(campaign_config or {})
        self._place_dungeon_entrances()
        command = BuildingInstance(self._next_building_id,
                                   "command_center", world.start_cell,
                                   state="built", level=1)
        self._next_building_id += 1
        self.buildings[command.instance_id] = command
        grid.states[world.start_cell] = TileState.OCCUPIED
        spawns = sorted(
            n for n in adjacent4(world.start_cell, world.width,
                                 world.height)
            if is_transitable(world, grid, registry,
                              self.building_cells, n))
        for i in range(INITIAL_WORKERS):
            cell = spawns[i] if i < len(spawns) else world.start_cell
            self._spawn_worker(cell)

    # ------------------------------------------------ campaña (Fase 8)
    def _apply_campaign_config(self, config):
        if not config:
            return
        self.campaign_level_id = config.get("level_id", "")
        self.campaign = config.get("campaign_state")
        if self.campaign is not None:
            self.campaign.current_level_id = self.campaign_level_id
        self.allowed_buildings = list(config.get("allowed_buildings", []))
        self.allowed_units = list(config.get("allowed_units", []))
        self.dungeon_count_override = int(config.get("dungeon_count", -1))
        self.fauna_cap_bonus = int(config.get("fauna_cap_bonus", 0))
        self.next_wave_tick = int(config.get("first_wave_tick",
                                             self.next_wave_tick))
        self.wave_interval_ticks = int(config.get(
            "wave_interval_ticks", self.wave_interval_ticks))
        self.next_camp_tick = int(config.get("camp_first_tick",
                                             self.next_camp_tick))
        self.camp_interval_ticks = int(config.get(
            "camp_interval_ticks", self.camp_interval_ticks))
        self.dragon_tick = int(config.get("dragon_tick", 0))
        self.dragon_reveal_percent = int(
            config.get("dragon_reveal_percent", 0))
        for resource in sorted(config.get("start_bonus", {})):
            self.bank.add(resource, config["start_bonus"][resource])
        if self.campaign is not None:
            for relic_id in self.campaign.carried_relics:
                if relic_id in RELIC_CATALOG \
                        and relic_id not in self.relics_owned:
                    self.relics_owned.append(relic_id)
            for card_id in self.campaign.carried_cards:
                if card_id in CARD_CATALOG \
                        and len(self.hand) < CARD_HAND_LIMIT:
                    if card_id in self.deck:
                        self.deck.remove(card_id)
                    self.hand.append(card_id)

    def is_campaign(self):
        return self.campaign is not None and bool(self.campaign_level_id)

    def building_locked_by_campaign(self, building_id):
        return self.is_campaign() and bool(self.allowed_buildings) \
            and building_id not in self.allowed_buildings

    def unit_locked_by_campaign(self, type_id):
        return self.is_campaign() and bool(self.allowed_units) \
            and type_id not in self.allowed_units

    def reveal_percent(self):
        total = self.game.total_safe
        return 100 if total <= 0 else self.game.revealed_safe * 100 // total

    def campaign_metric(self, kind):
        return {
            "reveal_percent": self.reveal_percent(),
            "buildings_built": self.buildings_completed_count,
            "waves_cleared": self.waves_cleared_count,
            "camps_cleared": self.camps_cleared_count,
            "dungeons_cleared": self.dungeons_cleared_count,
            "relics_owned": len(self.relics_owned),
            "dragon_defeated": 1 if self.dragon_defeated else 0,
            "units_alive": len(self.alive_units),
        }.get(kind, 0)

    def campaign_status(self):
        from campaign_reference import LEVELS, TUTORIAL_EVENTS, \
    evaluate_objectives
        if not self.is_campaign():
            return {"active": False, "objectives": [],
                    "outcome": self.campaign_outcome}
        metrics = {kind: self.campaign_metric(kind)
                   for kind, _t in LEVELS[self.campaign_level_id]
                   ["objectives"]}
        objectives = [
            {"kind": kind, "target": target, "current": current,
             "done": done}
            for kind, target, current, done in evaluate_objectives(
                self.campaign_level_id, metrics)]
        return {"active": True, "level_id": self.campaign_level_id,
                "objectives": objectives,
                "outcome": self.campaign_outcome}

    def _campaign_check(self):
        from campaign_reference import LEVELS
        if not self.is_campaign() or self.campaign_outcome:
            return
        if self.settlement_defeated or self.game.status == GameStatus.LOST:
            self.campaign_outcome = "defeat"
            self.events.append(("campaign_level_failed",
                                self.campaign_level_id))
            return
        if not all(o["done"]
                   for o in self.campaign_status()["objectives"]):
            return
        self.campaign_outcome = "victory"
        self.campaign.complete_level(
            self.campaign_level_id, list(self.relics_owned),
            list(self.hand),
            LEVELS[self.campaign_level_id]["reward"])
        self.events.append(("campaign_level_completed",
                            self.campaign_level_id))

    def _note_tutorial(self, event):
        if self.campaign is None:
            return
        from campaign_reference import TUTORIAL_EVENTS
        advanced = self.campaign.note_tutorial_event(event)
        while self.campaign.tutorial_active() \
                and self._tutorial_step_satisfied(
                    TUTORIAL_EVENTS[self.campaign.tutorial_step]):
            self.campaign.tutorial_step += 1
            advanced = True
        if advanced:
            self.events.append(("tutorial_advanced",
                                self.campaign.tutorial_step))

    def _tutorial_step_satisfied(self, event):
        if event == "flag_placed":
            return self.flags_placed_count > 0
        if event == "gather_ordered":
            return self.gather_orders_count > 0
        if event in ("house_built", "barracks_built"):
            wanted = "house" if event == "house_built" else "barracks"
            return any(b.building_id == wanted and b.is_built
                       and b.hp > 0 for b in self.buildings.values())
        if event == "unit_recruited":
            return self.units_recruited_count > 0
        if event == "creature_hunted":
            return self.creatures_hunted_count > 0
        if event == "card_played":
            return self.cards_played_count > 0
        if event == "dungeon_entered":
            return self.dungeons_entered_count > 0
        if event == "wave_cleared":
            return self.waves_cleared_count > 0
        return False

    def note_flag_placed(self):
        self.flags_placed_count += 1
        self._note_tutorial("flag_placed")

    def skip_tutorial(self):
        if self.campaign is not None \
                and not self.campaign.tutorial_skipped:
            self.campaign.skip_tutorial()
            self.events.append(("tutorial_skipped",))

    def _note_hint(self, hint_id):
        if self.campaign is not None \
                and self.campaign.note_hint(hint_id):
            self.events.append(("context_hint", hint_id))

    # ------------------------------------------------ derivados

    def _refresh_cells_cache(self) -> None:
        if (not self._cells_cache_dirty
                and self._cells_cache_size == len(self.buildings)):
            return
        self._building_cells_cache = {
            b.cell for b in self.buildings.values()}
        self._gate_cells_cache = {
            b.cell for b in self.buildings.values()
            if b.building_id == "gate" and b.is_built}
        self._cells_cache_size = len(self.buildings)
        self._cells_cache_dirty = False

    @property
    def building_cells(self) -> set:
        self._refresh_cells_cache()
        return self._building_cells_cache

    @property
    def gate_cells(self) -> set:
        """Casillas de puerta de muralla construida (Fase 5)."""
        self._refresh_cells_cache()
        return self._gate_cells_cache

    def _transitable(self, cell: int, faction: str = "player") -> bool:
        """Transitable por facción: el jugador pasa por puertas
        construidas; enemigos y fauna hostil, no."""
        gates = self.gate_cells if faction == "player" else frozenset()
        return is_transitable(self.world, self.grid, self.registry,
                              self.building_cells, cell, gates)

    def _find_path(self, start: int, goal: int,
                   goal_adjacent_ok: bool = False,
                   faction: str = "player") -> dict:
        gates = self.gate_cells if faction == "player" else frozenset()
        return find_path(self.world, self.grid, self.registry,
                         self.building_cells, start, goal,
                         goal_adjacent_ok, gates)

    @property
    def exterior_units(self) -> list:
        """Unidades vivas en el mapa principal (fuera de mazmorra)."""
        return [u for u in self.alive_units if not u.in_dungeon]

    @property
    def kingdom_level(self) -> int:
        return kingdom_level_for_renown(self.renown)

    @property
    def command_center(self):
        for building in self.buildings.values():
            if building.building_id == "command_center":
                return building
        return None

    @property
    def pop_cap(self) -> int:
        total = 0
        for building in self.buildings.values():
            if building.is_built:
                total += building.definition["pop_bonus"] * building.level
        return total

    @property
    def population(self) -> int:
        alive = sum(1 for w in self.workers.values() if w.alive)
        return alive + len(self.train_queue) + self.military_population

    @property
    def military_population(self) -> int:
        total = sum(UNIT_CATALOG[u.type_id]["pop_cost"]
                    for u in self.units.values() if u.alive)
        for queue in self.recruit_queues.values():
            for type_id, _ticks in queue:
                total += UNIT_CATALOG[type_id]["pop_cost"]
        return total

    @property
    def military_upkeep(self) -> int:
        """Alimentos por periodo (600 ticks) del ejército en pie."""
        return sum(UNIT_CATALOG[u.type_id]["upkeep_food"]
                   for u in self.units.values() if u.alive)

    @property
    def alive_units(self) -> list:
        return [self.units[i] for i in sorted(self.units)
                if self.units[i].alive]

    @property
    def alive_enemies(self) -> list:
        return [self.enemies[i] for i in sorted(self.enemies)
                if self.enemies[i].alive]

    @property
    def boss(self):
        for enemy in self.alive_enemies:
            if enemy.is_boss:
                return enemy
        return None

    def recruit_queue_count(self, barracks_id=-1) -> int:
        if barracks_id >= 0:
            return len(self.recruit_queues.get(barracks_id, []))
        return sum(len(q) for q in self.recruit_queues.values())

    @property
    def fauna_cap(self) -> int:
        """Tope efectivo: min(12, 2 + descubiertas_jugables // 120),
        donde descubiertas_jugables = descubiertas no bloqueadas."""
        discovered_playable = sum(
            1 for idx in range(self.world.width * self.world.height)
            if not self.world.blocked[idx]
            and self.registry.is_discovered(idx))
        return min(FAUNA_MAX_CREATURES + self.fauna_cap_bonus,
                   2 + discovered_playable // 120
                   + self.fauna_cap_bonus)

    @property
    def alive_creatures(self) -> list:
        return [self.creatures[cid] for cid in sorted(self.creatures)
                if self.creatures[cid].alive]

    @property
    def capacity(self) -> int:
        return self.bank.capacity

    @property
    def gather_ticks(self) -> int:
        base = GATHER_TICKS_PER_UNIT
        if any(b.building_id == "workshop" and b.is_built
               for b in self.buildings.values()):
            base = GATHER_TICKS_WITH_WORKSHOP
        return max(1, base - self._modifier("gather_reduction"))

    def _recalc_derived(self) -> None:
        capacity = 0
        for building in self.buildings.values():
            if building.is_built:
                capacity += building.definition["capacity_bonus"] \
                    * building.level
        if self.has_relic("corazon_de_piedra"):
            capacity += 100
        self.bank.set_capacity(capacity)

    def get_building(self, instance_id: int):
        return self.buildings.get(instance_id)

    def get_worker(self, worker_id: int):
        return self.workers.get(worker_id)

    def get_creature(self, creature_id: int):
        return self.creatures.get(creature_id)

    def get_unit(self, unit_id: int):
        return self.units.get(unit_id)

    def get_enemy(self, enemy_id: int):
        return self.enemies.get(enemy_id)

    def _spawn_worker(self, cell: int) -> Worker:
        worker = Worker(self._next_worker_id, cell, self.world.width)
        self._next_worker_id += 1
        self.workers[worker.worker_id] = worker
        return worker

    # ------------------------------------------------ tareas: gestión

    def _create_task(self, kind: str, priority: int, target_cell: int = -1,
                     building_instance_id: int = -1,
                     max_workers: int = 1,
                     is_upgrade: bool = False,
                     target_creature_id: int = -1,
                     zone_cell: int = -1) -> Task:
        task = Task(self._next_task_id, kind, priority, target_cell,
                    building_instance_id, max_workers, is_upgrade,
                    target_creature_id, zone_cell)
        self._next_task_id += 1
        self.tasks[task.task_id] = task
        return task

    def _idle_worker(self, worker: Worker) -> None:
        worker.task_id = -1
        worker.state = WORKER_IDLE
        worker.path = []
        worker.gather_counter = 0
        worker.dropoff_building_id = -1
        worker.fleeing = False
        worker.attack_counter = 0
        worker.hunt_creature_id = -1
        worker.hunt_last_creature_cell = -1
        worker.hunt_repath_counter = 0

    def _unassign_worker(self, worker: Worker) -> None:
        task = self.tasks.get(worker.task_id)
        if task is not None and worker.worker_id in task.assigned_worker_ids:
            task.assigned_worker_ids.remove(worker.worker_id)
        self._idle_worker(worker)

    def _remove_task(self, task: Task, event: str = "",
                     reason: str = "") -> None:
        assigned = list(task.assigned_worker_ids)
        self.tasks.pop(task.task_id, None)
        for worker_id in assigned:
            worker = self.workers.get(worker_id)
            if worker is not None and worker.task_id == task.task_id:
                self._idle_worker(worker)
        if event == "task_completed":
            if assigned:
                for worker_id in assigned:
                    self.events.append(
                        ("task_completed", worker_id, task.task_id))
            else:
                self.events.append(("task_completed", -1, task.task_id))
        elif event == "task_failed":
            if assigned:
                for worker_id in assigned:
                    self.events.append(("task_failed", worker_id,
                                        task.task_id, reason))
            else:
                self.events.append(("task_failed", -1, task.task_id,
                                    reason))

    def _complete_task(self, task: Task) -> None:
        self._remove_task(task, event="task_completed")

    def _cancel_task(self, task: Task, reason: str) -> None:
        self._remove_task(task, event="task_failed", reason=reason)

    def _find_task(self, kind: str, target_cell: int = -1,
                   building_instance_id: int = -1):
        for task in self.tasks.values():
            if task.kind != kind:
                continue
            if target_cell >= 0 and task.target_cell == target_cell:
                return task
            if building_instance_id >= 0 \
                    and task.building_instance_id == building_instance_id:
                return task
        return None

    # ------------------------------------------------ edificios: gestión

    def _remove_building(self, building: BuildingInstance,
                         refund: bool = False) -> None:
        # Fase 4: perder el cuartel cancela su cola con reembolso de
        # la mitad (floor) por unidad encolada; la torre pierde su
        # enfriamiento. Documentado en docs/12.
        queue = self.recruit_queues.pop(building.instance_id, [])
        for type_id, _ticks in queue:
            for resource, amount in UNIT_CATALOG[type_id]["cost"].items():
                self.bank.add(resource, amount // 2)
        self.tower_cooldowns.pop(building.instance_id, None)
        for task in list(self.tasks.values()):
            if task.building_instance_id == building.instance_id:
                self._cancel_task(task, "building_gone")
        self.buildings.pop(building.instance_id, None)
        self._cells_cache_dirty = True
        self.grid.states[building.cell] = TileState.REVEALED
        if building.building_id == "command_center":
            self.settlement_defeated = True
        self._recalc_derived()
        if refund:
            for resource, amount in demolish_refund(
                    building.building_id).items():
                self.bank.add(resource, amount)
        self.events.append(("building_destroyed", building.instance_id,
                            building.cell))

    def _complete_building_work(self, building: BuildingInstance,
                                task: Task) -> None:
        was_upgrade = building.upgrading
        if was_upgrade:
            old_hp_max = building.hp_max
            building.level += 1
            building.hp_max = hp_max_for_level(building.building_id,
                                               building.level)
            building.hp += building.hp_max - old_hp_max
            building.upgrading = False
            building.upgrade_progress = 0
            building.upgrade_work = 0
        else:
            building.state = "built"
            building.build_progress = building.build_work
            self._cells_cache_dirty = True
        self._recalc_derived()
        self.events.append(("building_completed", building.instance_id,
                            building.cell))
        if not was_upgrade:
            self.buildings_completed_count += 1
            if building.building_id == "house":
                self._note_tutorial("house_built")
            elif building.building_id == "barracks":
                self._note_tutorial("barracks_built")
        if not was_upgrade and building.definition["reveal_radius"] > 0:
            self._watchtower_reveal(building)
        if building.definition["producer"] and self._find_task(
                TASK_WORK_AT,
                building_instance_id=building.instance_id) is None:
            self._create_task(TASK_WORK_AT, PRIORITY_AUTO_BUILD,
                              target_cell=building.cell,
                              building_instance_id=building.instance_id,
                              max_workers=WORK_AT_SLOTS)
        self._complete_task(task)

    def _watchtower_reveal(self, building: BuildingInstance) -> None:
        """Revela ocultas seguras en radio Chebyshev 3, índice
        ascendente, vía game.reveal. No altera números ni peligros."""
        width, height = self.world.width, self.world.height
        cx, cy = building.cell % width, building.cell // width
        radius = building.definition["reveal_radius"] \
            + (2 if self.has_relic("campana_de_vigia") else 0)
        cells = []
        for y in range(max(0, cy - radius), min(height, cy + radius + 1)):
            for x in range(max(0, cx - radius),
                           min(width, cx + radius + 1)):
                cells.append(y * width + x)
        for idx in sorted(cells):
            if self.grid.states[idx] != TileState.HIDDEN:
                continue
            if self.grid.is_danger(idx):
                continue
            newly = self.game.reveal(idx)
            if not newly:
                continue
            building_cells = self.building_cells
            occupied_touched = [c for c in newly if c in building_cells]
            for cell in occupied_touched:
                self.grid.states[cell] = TileState.OCCUPIED
            if occupied_touched:
                self.game.revealed_safe -= len(occupied_touched)
                if self.game.revealed_safe < self.game.total_safe:
                    from minesweeper_reference import GameStatus
                    if self.game.status == GameStatus.WON:
                        self.game.status = GameStatus.PLAYING
            self.registry.register_revealed(
                [c for c in newly if c not in building_cells])

    # ------------------------------------------------ órdenes

    def placement_reason(self, building_id: str, cell: int) -> str:
        """Motivo de rechazo de colocación o "" si es válida.
        Fase 5: no se construye sobre una entrada de mazmorra
        (motivo dungeon_entrance, tras unknown/not_buildable/
        out_of_bounds y antes del resto de la validación)."""
        if building_id in BUILDING_CATALOG \
                and BUILDING_CATALOG[building_id]["buildable"] \
                and self.building_locked_by_campaign(building_id):
            return "locked_by_campaign"
        if building_id in BUILDING_CATALOG \
                and BUILDING_CATALOG[building_id]["buildable"] \
                and isinstance(cell, int) and 0 <= cell \
                < self.world.width * self.world.height \
                and any(d.cell == cell for d in self.dungeons.values()):
            return "dungeon_entrance"
        return validate_placement(self.world, self.grid, self.registry,
                                  self.bank,
                                  list(self.buildings.values()),
                                  building_id, cell)

    def place_building(self, building_id: str, cell: int):
        reason = self.placement_reason(building_id, cell)
        if reason:
            return (False, reason)
        entry = BUILDING_CATALOG[building_id]
        if not self.bank.spend(entry["cost"]):
            return (False, "cannot_afford")
        building = BuildingInstance(self._next_building_id, building_id,
                                    cell, state="site", level=1)
        self._next_building_id += 1
        self.buildings[building.instance_id] = building
        self._cells_cache_dirty = True
        self.grid.states[cell] = TileState.OCCUPIED
        self._create_task(TASK_BUILD, PRIORITY_AUTO_BUILD,
                          target_cell=cell,
                          building_instance_id=building.instance_id,
                          max_workers=BUILD_MAX_WORKERS)
        self.events.append(("building_placed", building.instance_id,
                            cell))
        return (True, "ok")

    def demolish_building(self, instance_id: int):
        building = self.buildings.get(instance_id)
        if building is None:
            return (False, "unknown_instance")
        if building.building_id == "command_center":
            return (False, "cannot_demolish_command_center")
        self._remove_building(building, refund=True)
        return (True, "ok")

    def order_upgrade(self, instance_id: int):
        building = self.buildings.get(instance_id)
        if building is None:
            return (False, "unknown_instance")
        if not building.is_built:
            return (False, "not_built")
        if building.level >= building.definition["max_level"]:
            return (False, "max_level")
        if building.upgrading:
            return (False, "already_upgrading")
        cost = upgrade_cost(building.building_id, building.level)
        if not self.bank.spend(cost):
            return (False, "cannot_afford")
        building.upgrading = True
        building.upgrade_progress = 0
        building.upgrade_work = building.definition["build_work"]
        self._create_task(TASK_BUILD, PRIORITY_PLAYER,
                          target_cell=building.cell,
                          building_instance_id=building.instance_id,
                          max_workers=BUILD_MAX_WORKERS, is_upgrade=True)
        return (True, "ok")

    def order_build(self, instance_id: int):
        """Clic en obra: sube la prioridad de su tarea build a 10."""
        building = self.buildings.get(instance_id)
        if building is None:
            return (False, "unknown_instance")
        task = self._find_task(TASK_BUILD,
                               building_instance_id=instance_id)
        if task is None:
            if building.is_built and not building.upgrading:
                return (False, "not_built")
            task = self._create_task(
                TASK_BUILD, PRIORITY_PLAYER, target_cell=building.cell,
                building_instance_id=instance_id,
                max_workers=BUILD_MAX_WORKERS,
                is_upgrade=building.upgrading)
        else:
            task.priority = PRIORITY_PLAYER
        return (True, "ok")

    def order_gather(self, cell: int):
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self.registry.is_discovered(cell):
            return (False, "not_discovered")
        if self.world.resources[cell] == ResourceType.NONE \
                or self.world.resource_amounts[cell] <= 0:
            return (False, "no_deposit")
        if self.grid.states[cell] != TileState.REVEALED:
            return (False, "not_revealed")
        task = self._find_task(TASK_GATHER, target_cell=cell)
        if task is None:
            self._create_task(TASK_GATHER, PRIORITY_PLAYER,
                              target_cell=cell,
                              max_workers=GATHER_MAX_WORKERS)
        else:
            task.priority = PRIORITY_PLAYER
        self.gather_orders_count += 1
        self._note_tutorial("gather_ordered")
        return (True, "ok")

    def order_repair(self, instance_id: int):
        building = self.buildings.get(instance_id)
        if building is None:
            return (False, "unknown_instance")
        if not building.is_built:
            return (False, "not_built")
        if building.hp >= building.hp_max:
            return (False, "not_damaged")
        task = self._find_task(TASK_REPAIR,
                               building_instance_id=instance_id)
        if task is None:
            self._create_task(TASK_REPAIR, PRIORITY_PLAYER,
                              target_cell=building.cell,
                              building_instance_id=instance_id,
                              max_workers=REPAIR_MAX_WORKERS)
        else:
            task.priority = PRIORITY_PLAYER
        return (True, "ok")

    def order_move(self, worker_id: int, cell: int):
        worker = self.workers.get(worker_id)
        if worker is None or not worker.alive:
            return (False, "unknown_worker")
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if cell != worker.cell_idx and not is_transitable(
                self.world, self.grid, self.registry,
                self.building_cells, cell):
            return (False, "not_transitable")
        result = self._find_path(worker.cell_idx, cell, False)
        if result["cost"] < 0:
            return (False, "no_path")
        old_task = self.tasks.get(worker.task_id)
        if old_task is not None and old_task.kind == TASK_MOVE:
            self._cancel_task(old_task, "stopped")
        elif old_task is not None:
            self._unassign_worker(worker)
        worker.fleeing = False
        task = self._create_task(TASK_MOVE, PRIORITY_PLAYER,
                                 target_cell=cell, max_workers=1)
        task.assigned_worker_ids.append(worker.worker_id)
        worker.task_id = task.task_id
        worker.state = WORKER_MOVING
        worker.path = list(result["path"])
        worker.gather_counter = 0
        worker.dropoff_building_id = -1
        return (True, "ok")

    def order_stop_worker(self, worker_id: int):
        worker = self.workers.get(worker_id)
        if worker is None or not worker.alive:
            return (False, "unknown_worker")
        task = self.tasks.get(worker.task_id)
        if task is not None and task.kind == TASK_MOVE:
            self._cancel_task(task, "stopped")
        elif task is not None:
            self._unassign_worker(worker)
        else:
            self._idle_worker(worker)
        if worker.cell_idx in self.building_cells:
            exits = sorted(
                n for n in adjacent4(worker.cell_idx, self.world.width,
                                     self.world.height)
                if self._transitable(n))
            if exits:
                worker.cell_idx = exits[0]
                worker.pos_milli_x, worker.pos_milli_y = \
                    cell_center_milli(exits[0], self.world.width)
        return (True, "ok")

    def order_train_worker(self):
        if self.command_center is None:
            return (False, "no_command_center")
        if self.population >= self.pop_cap:
            return (False, "population_cap")
        if not self.bank.spend(TRAIN_COST):
            return (False, "cannot_afford")
        self.train_queue.append(TRAIN_TICKS)
        return (True, "ok")

    def set_auto_assign(self, enabled: bool):
        self.auto_assign = bool(enabled)
        return (True, "ok")

    def damage_building(self, instance_id: int, amount: int):
        building = self.buildings.get(instance_id)
        if building is None:
            return (False, "unknown_instance")
        if amount <= 0:
            return (False, "invalid_amount")
        building.hp -= amount
        if building.hp <= 0:
            self._remove_building(building, refund=False)
        return (True, "ok")

    # ------------------------------------------------ fauna: órdenes

    def spawn_creature(self, type_id: str, cell: int):
        """API de depuración/prueba documentada (la presentación no la
        usa en juego normal): valida bioma/transitable/distancia y
        crea la criatura con hp completo. No está sujeta al tope."""
        if type_id not in FAUNA_BY_ID:
            return (False, "unknown_creature")
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self.registry.is_discovered(cell):
            return (False, "not_discovered")
        if not self._transitable(cell, "hostile"):
            return (False, "not_transitable")
        if Biome(self.world.biomes[cell]) \
                not in FAUNA_BY_ID[type_id]["biomes"]:
            return (False, "invalid_biome")
        if chebyshev(cell, self.world.start_cell,
                     self.world.width) < FAUNA_MIN_CAMP_DISTANCE:
            return (False, "too_close_to_camp")
        if self.world.resources[cell] != ResourceType.NONE or any(
                c.alive and c.cell_idx == cell
                for c in self.creatures.values()):
            return (False, "occupied")
        self._create_creature(type_id, cell)
        return (True, "ok")

    def _create_creature(self, type_id: str, cell: int) -> Creature:
        creature = Creature(self._next_creature_id, type_id, cell,
                            self.world.width)
        self._next_creature_id += 1
        self.creatures[creature.creature_id] = creature
        self.events.append(("creature_spawned", creature.creature_id,
                            type_id, cell))
        return creature

    def order_hunt(self, creature_id: int):
        creature = self.creatures.get(creature_id)
        if creature is None:
            return (False, "unknown_creature")
        if not creature.alive:
            return (False, "creature_dead")
        for task in self.tasks.values():
            if task.kind == TASK_HUNT \
                    and task.target_creature_id == creature_id:
                task.priority = PRIORITY_PLAYER
                return (True, "ok")
        self._create_task(TASK_HUNT, PRIORITY_PLAYER,
                          max_workers=HUNT_MAX_WORKERS,
                          target_creature_id=creature_id)
        return (True, "ok")

    def order_hunt_zone(self, cell: int):
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self.registry.is_discovered(cell):
            return (False, "not_discovered")
        for task in self.tasks.values():
            if task.kind == TASK_HUNT and task.zone_cell == cell:
                task.priority = PRIORITY_PLAYER
                return (True, "ok")
        self._create_task(TASK_HUNT, PRIORITY_PLAYER, target_cell=cell,
                          max_workers=HUNT_MAX_WORKERS, zone_cell=cell)
        return (True, "ok")

    # ------------------------------------------------ tick

    def tick(self) -> None:
        """Orden exacto: 1 contador, 2 alimentos+manutención,
        2b fauna, 2c oleadas/campamentos, 3 entrenamiento,
        3b reclutamiento, 4 limpieza, 5 auto-gather, 6 asignación,
        7 trabajadores, 7b unidades, 7c torres, 7d enemigos/jefe,
        7e proyectiles, 7f separación y estados, 7g expedición de
        mazmorra (el mundo exterior sigue tickeando), 8 fauna,
        9 regeneración, 10 oleada/campamento despejados."""
        self.tick_count += 1
        self._prune_modifiers()
        if self.tick_count % FOOD_PERIOD_TICKS == 0:
            self._consume_food()
        self._fauna_spawn_attempt()
        self._wave_schedule_step()
        self._camp_schedule_step()
        self._update_training()
        self._update_recruitment()
        self._cleanup_tasks()
        if self.auto_assign:
            self._create_auto_gather_tasks()
        self._assign_idle_workers()
        for worker_id in sorted(self.workers):
            worker = self.workers[worker_id]
            if worker.alive and worker.state != WORKER_IDLE:
                self._update_worker(worker)
        for unit in self.exterior_units:
            self._update_unit(unit)
        self._update_towers()
        for enemy in self.alive_enemies:
            if enemy.alive:
                self._update_enemy(enemy)
        self._update_projectiles()
        self._separation_step()
        self._status_effects_step()
        self._expedition_tick()
        self._update_fauna()
        self._regenerate_workers()
        self._wave_cleared_step()
        self._camp_cleared_step()
        self._dragon_schedule_step()
        self._campaign_check()

    def run_ticks(self, count: int) -> None:
        for _ in range(count):
            self.tick()

    def _consume_food(self) -> None:
        """1 alimento por trabajador + manutención militar, en el
        mismo tick cada 600. Pago único: si no alcanza el total se
        consume lo que haya y hay hambruna general y militar (el
        ejército pega mitad, floor, y se mueve a mitad de velocidad
        hasta el siguiente pago completo)."""
        need = sum(1 for w in self.workers.values() if w.alive) \
            + self.military_upkeep
        available = self.bank.amount(ResourceType.FOOD)
        if available >= need:
            if need > 0:
                self.bank.spend({ResourceType.FOOD: need})
            self.starving = False
            self.military_starving = False
        else:
            if available > 0:
                self.bank.spend({ResourceType.FOOD: available})
            self.starving = True
            self.military_starving = self.military_upkeep > 0

    def _update_training(self) -> None:
        if not self.train_queue:
            return
        if self.train_queue[0] > 0:
            self.train_queue[0] -= 1
        if self.train_queue[0] > 0:
            return
        command = self.command_center
        if command is None:
            return
        spawns = sorted(
            n for n in adjacent4(command.cell, self.world.width,
                                 self.world.height)
            if self._transitable(n))
        if not spawns:
            return  # espera a que haya hueco
        self.train_queue.pop(0)
        worker = self._spawn_worker(spawns[0])
        self.events.append(("worker_trained", worker.worker_id))

    def _deposit_alive(self, cell: int) -> bool:
        return self.world.resources[cell] != ResourceType.NONE \
            and self.world.resource_amounts[cell] > 0

    def _cleanup_tasks(self) -> None:
        for task in list(self.tasks.values()):
            if task.kind in (TASK_BUILD, TASK_REPAIR, TASK_WORK_AT):
                building = self.buildings.get(task.building_instance_id)
                if building is None:
                    self._cancel_task(task, "building_gone")
                    continue
                if task.kind == TASK_BUILD:
                    if task.is_upgrade and not building.upgrading:
                        self._complete_task(task)
                    elif not task.is_upgrade and building.is_built \
                            and not building.upgrading:
                        self._complete_task(task)
                elif task.kind == TASK_REPAIR \
                        and building.hp >= building.hp_max:
                    self._complete_task(task)
                elif task.kind == TASK_WORK_AT and not building.is_built:
                    self._cancel_task(task, "building_gone")
            elif task.kind == TASK_HUNT:
                if task.target_creature_id >= 0:
                    creature = self.creatures.get(
                        task.target_creature_id)
                    if creature is None or not creature.alive:
                        self._complete_task(task)
                elif self._zone_target(task) is None:
                    self._complete_task(task)
            elif task.kind == TASK_GATHER \
                    and not self._deposit_alive(task.target_cell):
                carriers = [wid for wid in task.assigned_worker_ids
                            if self.workers[wid].carry_amount > 0]
                if not carriers:
                    self._complete_task(task)
                else:
                    for wid in list(task.assigned_worker_ids):
                        if wid not in carriers:
                            self._unassign_worker(self.workers[wid])

    # ------------------------------------------------ asignación

    def _best_dropoff(self, worker: Worker):
        """(coste, building_id, path) del dropoff alcanzable más
        cercano; desempate menor id de edificio. None si no hay."""
        best = None
        for building in sorted(self.buildings.values(),
                               key=lambda b: b.instance_id):
            if not building.is_built \
                    or not building.definition["dropoff"]:
                continue
            result = self._find_path(worker.cell_idx, building.cell, True)
            if result["cost"] < 0:
                continue
            candidate = (result["cost"], building.instance_id,
                         result["path"])
            if best is None or candidate[:2] < best[:2]:
                best = candidate
        return best

    def _plan_assignment(self, worker: Worker, task: Task):
        """Ruta/estado inicial si la tarea es asignable a este
        trabajador ahora; None si no hay hueco, objetivo inválido o
        ruta. Devuelve (path, state, dropoff_building_id)."""
        if len(task.assigned_worker_ids) >= task.max_workers:
            return None
        if task.kind == TASK_MOVE:
            return None  # move se asigna directamente al ordenar
        if task.kind == TASK_HUNT:
            if worker.hp <= WORKER_FLEE_HP:
                return None  # herido: no vuelve a cazar hasta regenerar
            creature = self._hunt_target(task)
            if creature is None:
                return None
            if chebyshev(worker.cell_idx, creature.cell_idx,
                         self.world.width) <= 1:
                return ([], WORKER_WORKING, -1)
            result = self._find_path(worker.cell_idx, creature.cell_idx, True)
            if result["cost"] < 0:
                return None
            state = WORKER_WORKING if not result["path"] \
                else WORKER_MOVING
            return (result["path"], state, -1)
        if task.kind == TASK_GATHER:
            if not self._deposit_alive(task.target_cell):
                return None
            deposit_resource = ResourceType(
                self.world.resources[task.target_cell])
            needs_return = worker.carry_amount > 0 and (
                worker.carry_amount >= CARRY_CAPACITY
                or worker.carry_resource != deposit_resource)
            if needs_return:
                dropoff = self._best_dropoff(worker)
                if dropoff is None:
                    return None
                path = dropoff[2]
                state = WORKER_WAITING if not path else WORKER_RETURNING
                return (path, state, dropoff[1])
            result = self._find_path(worker.cell_idx, task.target_cell, False)
            if result["cost"] < 0:
                return None
            state = WORKER_WORKING if not result["path"] else WORKER_MOVING
            return (result["path"], state, -1)
        building = self.buildings.get(task.building_instance_id)
        if building is None:
            return None
        if task.kind == TASK_BUILD:
            if task.is_upgrade and not building.upgrading:
                return None
            if not task.is_upgrade and building.is_built:
                return None
        elif task.kind == TASK_REPAIR:
            if not building.is_built or building.hp >= building.hp_max:
                return None
        elif task.kind == TASK_WORK_AT:
            if not building.is_built:
                return None
        result = self._find_path(worker.cell_idx, building.cell, True)
        if result["cost"] < 0:
            return None
        state = WORKER_WORKING if not result["path"] else WORKER_MOVING
        return (result["path"], state, -1)

    def _zone_target(self, task: Task):
        """Criatura viva más cercana a la casilla de la zona dentro
        del radio (Chebyshev, desempate menor id); None si no hay."""
        best = None
        for creature in self.alive_creatures:
            distance = chebyshev(creature.cell_idx, task.zone_cell,
                                 self.world.width)
            if distance > HUNT_ZONE_RADIUS:
                continue
            candidate = (distance, creature.creature_id)
            if best is None or candidate < best[0]:
                best = (candidate, creature)
        return best[1] if best is not None else None

    def _hunt_target(self, task: Task):
        """Criatura objetivo de una tarea HUNT (directa o de zona)."""
        if task.target_creature_id >= 0:
            creature = self.creatures.get(task.target_creature_id)
            return creature if creature is not None \
                and creature.alive else None
        return self._zone_target(task)

    def _create_auto_gather_tasks(self) -> None:
        idle = [self.workers[wid] for wid in sorted(self.workers)
                if self.workers[wid].alive
                and self.workers[wid].state == WORKER_IDLE]
        if not idle:
            return
        existing = list(self.tasks.values())
        busy = {task.target_cell for task in existing
                if task.kind == TASK_GATHER}
        if not any(self._deposit_alive(idx) and idx not in busy
                   and self.registry.is_discovered(idx)
                   and self.grid.states[idx] == TileState.REVEALED
                   for idx in range(self.world.width
                                    * self.world.height)):
            return
        eligible = []
        for worker in idle:
            if not any(self._plan_assignment(worker, task) is not None
                       for task in existing):
                eligible.append(worker)
        busy_deposits = {task.target_cell for task in existing
                         if task.kind == TASK_GATHER}
        chosen: set[int] = set()
        for worker in eligible:
            best = self._best_auto_deposit(worker, busy_deposits | chosen)
            if best is not None:
                chosen.add(best)
                self._create_task(TASK_GATHER, PRIORITY_AUTO_GATHER,
                                  target_cell=best,
                                  max_workers=GATHER_MAX_WORKERS)

    def _best_auto_deposit(self, worker: Worker, excluded: set):
        """Depósito descubierto alcanzable de menor coste de ruta
        (Dijkstra desde el trabajador); desempate menor índice."""
        width, height = self.world.width, self.world.height
        building_cells = self.building_cells
        start = worker.cell_idx
        dist = {start: 0}
        heap = [(0, start)]
        best = None
        while heap:
            cost, idx = heapq.heappop(heap)
            if cost > dist.get(idx, -1):
                continue
            if best is not None and cost > best[0]:
                break  # Dijkstra: ya no puede mejorar ni empatar
            if idx not in excluded and self._deposit_alive(idx) \
                    and self.registry.is_discovered(idx) \
                    and self.grid.states[idx] == TileState.REVEALED:
                candidate = (cost, idx)
                if best is None or candidate < best:
                    best = candidate
            for neighbor in adjacent4(idx, width, height):
                if not self._transitable(neighbor):
                    continue
                new_cost = cost + BIOME_ENTER_COST[
                    Biome(self.world.biomes[neighbor])]
                if neighbor not in dist or new_cost < dist[neighbor]:
                    dist[neighbor] = new_cost
                    heapq.heappush(heap, (new_cost, neighbor))
        return best[1] if best is not None else None

    def _assign_idle_workers(self) -> None:
        ordered_tasks = sorted(self.tasks.values(),
                               key=lambda t: (-t.priority, t.task_id))
        for worker_id in sorted(self.workers):
            worker = self.workers[worker_id]
            if not worker.alive or worker.state != WORKER_IDLE:
                continue
            for task in ordered_tasks:
                plan = self._plan_assignment(worker, task)
                if plan is None:
                    continue
                path, state, dropoff_id = plan
                task.assigned_worker_ids.append(worker.worker_id)
                worker.task_id = task.task_id
                worker.path = list(path)
                worker.state = state
                worker.gather_counter = 0
                worker.dropoff_building_id = dropoff_id
                worker.attack_counter = 0
                worker.hunt_repath_counter = 0
                if task.kind == TASK_HUNT:
                    creature = self._hunt_target(task)
                    worker.hunt_creature_id = \
                        creature.creature_id if creature else -1
                    worker.hunt_last_creature_cell = \
                        creature.cell_idx if creature else -1
                if task.kind == TASK_WORK_AT \
                        and state == WORKER_WORKING:
                    self._enter_building(worker, task)
                break

    def _enter_building(self, worker: Worker, task: Task) -> None:
        building = self.buildings[task.building_instance_id]
        worker.cell_idx = building.cell
        worker.pos_milli_x, worker.pos_milli_y = cell_center_milli(
            building.cell, self.world.width)

    # ------------------------------------------------ trabajadores

    def _progress_allowed(self) -> bool:
        return not self.starving or self.tick_count % 2 == 0

    def _move_step(self, worker: Worker) -> bool:
        """Avanza SPEED_MILLI hacia el centro de la siguiente casilla
        (eje x primero). True si llegó a esa casilla este tick."""
        target = worker.path[0]
        tx, ty = cell_center_milli(target, self.world.width)
        speed = SPEED_MILLI * (100
                               + self._modifier("worker_speed_percent")) // 100
        budget = speed // 2 if worker.slow_ticks > 0 else speed
        dx = tx - worker.pos_milli_x
        move_x = max(-budget, min(budget, dx))
        worker.pos_milli_x += move_x
        budget -= abs(move_x)
        dy = ty - worker.pos_milli_y
        move_y = max(-budget, min(budget, dy))
        worker.pos_milli_y += move_y
        if worker.pos_milli_x == tx and worker.pos_milli_y == ty:
            worker.path.pop(0)
            worker.cell_idx = target
            return True
        return False

    def _update_worker(self, worker: Worker) -> None:
        if worker.fleeing:
            self._update_fleeing(worker)
            return
        task = self.tasks.get(worker.task_id)
        if task is None:
            self._idle_worker(worker)
            return
        if task.kind == TASK_HUNT:
            self._update_hunter(worker, task)
            return
        if worker.state == WORKER_MOVING:
            if not worker.path:
                self._on_arrive_at_task(worker, task)
            elif self._move_step(worker) and not worker.path:
                self._on_arrive_at_task(worker, task)
        elif worker.state == WORKER_RETURNING:
            self._update_returning(worker, task)
        elif worker.state == WORKER_WAITING:
            self._attempt_deposit(worker, task)
        elif worker.state == WORKER_WORKING:
            self._update_working(worker, task)

    def _on_arrive_at_task(self, worker: Worker, task: Task) -> None:
        if task.kind == TASK_MOVE:
            self._complete_task(task)
        elif task.kind == TASK_GATHER:
            if not self._deposit_alive(task.target_cell):
                if worker.carry_amount > 0:
                    self._start_return(worker)
                else:
                    self._finish_gather_worker(worker, task)
            else:
                worker.state = WORKER_WORKING
                worker.gather_counter = 0
        elif task.kind == TASK_WORK_AT:
            if task.building_instance_id in self.buildings:
                self._enter_building(worker, task)
                worker.state = WORKER_WORKING
            else:
                self._unassign_worker(worker)
        else:  # build / repair
            worker.state = WORKER_WORKING

    def _start_return(self, worker: Worker) -> None:
        dropoff = self._best_dropoff(worker)
        if dropoff is None:
            worker.state = WORKER_RETURNING
            worker.path = []
            worker.dropoff_building_id = -1
            return
        worker.dropoff_building_id = dropoff[1]
        worker.path = list(dropoff[2])
        worker.state = WORKER_WAITING if not worker.path \
            else WORKER_RETURNING

    def _update_returning(self, worker: Worker, task: Task) -> None:
        dropoff = self.buildings.get(worker.dropoff_building_id)
        if dropoff is None or not dropoff.is_built \
                or not dropoff.definition["dropoff"]:
            self._start_return(worker)
            if worker.state == WORKER_WAITING:
                self._attempt_deposit(worker, task)
            return
        if not worker.path:
            self._attempt_deposit(worker, task)
        elif self._move_step(worker) and not worker.path:
            self._attempt_deposit(worker, task)

    def _attempt_deposit(self, worker: Worker, task: Task) -> None:
        if worker.carry_amount > 0:
            added = self.bank.add(worker.carry_resource,
                                  worker.carry_amount)
            worker.carry_amount -= added
            if worker.carry_amount > 0:
                worker.state = WORKER_WAITING
                return
            worker.carry_resource = ResourceType.NONE
        worker.dropoff_building_id = -1
        if task.kind != TASK_GATHER:
            self._unassign_worker(worker)
            return
        if not self._deposit_alive(task.target_cell):
            self._finish_gather_worker(worker, task)
            return
        result = self._find_path(worker.cell_idx, task.target_cell, False)
        if result["cost"] < 0:
            self._unassign_worker(worker)
            return
        worker.path = list(result["path"])
        worker.gather_counter = 0
        worker.state = WORKER_WORKING if not worker.path else WORKER_MOVING

    def _finish_gather_worker(self, worker: Worker, task: Task) -> None:
        """Depósito agotado y este trabajador ya entregó: si quedan
        asignados la tarea sigue para ellos; si es el último, completa."""
        others = [wid for wid in task.assigned_worker_ids
                  if wid != worker.worker_id]
        if others:
            self._unassign_worker(worker)
        else:
            self._complete_task(task)

    def _update_working(self, worker: Worker, task: Task) -> None:
        if task.kind == TASK_GATHER:
            self._work_gather(worker, task)
        elif task.kind == TASK_BUILD:
            self._work_build(worker, task)
        elif task.kind == TASK_REPAIR:
            self._work_repair(worker, task)
        elif task.kind == TASK_WORK_AT:
            self._work_produce(worker, task)
        elif task.kind == TASK_HUNT:
            self._update_hunter(worker, task)
        else:
            self._unassign_worker(worker)

    def _work_gather(self, worker: Worker, task: Task) -> None:
        cell = task.target_cell
        if not self._deposit_alive(cell):
            if worker.carry_amount > 0:
                self._start_return(worker)
            else:
                self._finish_gather_worker(worker, task)
            return
        deposit_resource = ResourceType(self.world.resources[cell])
        if worker.carry_amount >= CARRY_CAPACITY or (
                worker.carry_amount > 0
                and worker.carry_resource != deposit_resource):
            self._start_return(worker)
            return
        if not self._progress_allowed():
            return
        worker.gather_counter += 1
        if worker.gather_counter < self.gather_ticks:
            return
        worker.gather_counter = 0
        self.world.resource_amounts[cell] -= 1
        worker.carry_resource = deposit_resource
        worker.carry_amount += 1
        if self.world.resource_amounts[cell] <= 0:
            self.world.resource_amounts[cell] = 0
            self.world.resources[cell] = ResourceType.NONE
        if worker.carry_amount >= CARRY_CAPACITY \
                or not self._deposit_alive(cell):
            self._start_return(worker)

    def _work_build(self, worker: Worker, task: Task) -> None:
        building = self.buildings.get(task.building_instance_id)
        if building is None:
            self._unassign_worker(worker)
            return
        if not self._progress_allowed():
            return
        if task.is_upgrade:
            building.upgrade_progress += 1
            if building.upgrade_progress >= building.upgrade_work:
                self._complete_building_work(building, task)
        else:
            building.build_progress += 1
            if building.build_progress >= building.build_work:
                self._complete_building_work(building, task)

    def _work_repair(self, worker: Worker, task: Task) -> None:
        building = self.buildings.get(task.building_instance_id)
        if building is None:
            self._unassign_worker(worker)
            return
        if building.hp >= building.hp_max:
            self._complete_task(task)
            return
        if not self._progress_allowed():
            return
        next_counter = task.repair_counter + 1
        if next_counter % REPAIR_WOOD_EVERY_TICKS == 0:
            if not self.bank.spend({ResourceType.WOOD: 1}):
                return  # sin madera: este tick no repara ni avanza
        task.repair_counter = next_counter
        building.hp = min(building.hp_max,
                          building.hp + REPAIR_HP_PER_TICK)
        if building.hp >= building.hp_max:
            self._complete_task(task)

    def _production_plan(self, building: BuildingInstance):
        """(periodo, recurso_salida, cantidad, insumos) según nivel y,
        para la mina, hierro adyacente en el momento de producir."""
        entry = building.definition
        period = entry["production_period"]
        resource = entry["production_resource"]
        if building.building_id == "mine":
            for neighbor in adjacent8(building.cell, self.world.width,
                                      self.world.height):
                if self.world.resources[neighbor] == ResourceType.IRON \
                        and self.world.resource_amounts[neighbor] > 0:
                    period = entry["production_alt_period"]
                    resource = entry["production_alt_resource"]
                    break
        period = production_period_for_level(period, building.level)
        return (period, resource, entry["production_amount"],
                entry["production_inputs"])

    def _work_produce(self, worker: Worker, task: Task) -> None:
        building = self.buildings.get(task.building_instance_id)
        if building is None or not building.is_built:
            self._unassign_worker(worker)
            return
        if not self._progress_allowed():
            return
        period, resource, amount, inputs = self._production_plan(building)
        if building.production_progress < period:
            building.production_progress += 1
        if building.production_progress >= period:
            if self.bank.space(resource) >= amount \
                    and self.bank.can_afford(inputs):
                if inputs:
                    self.bank.spend(inputs)
                self.bank.add(resource, amount)
                building.production_progress = 0
            else:
                # Salida que no cabe o faltan insumos: se detiene en
                # el periodo hasta que quepa / haya insumos.
                building.production_progress = period

    # ------------------------------------------------ fauna: sistema

    def _fauna_spawn_attempt(self) -> None:
        """Paso 2b: intento de aparición en múltiplos de 300 ticks si
        hay hueco bajo el tope. Tipo por peso, candidatas válidas en
        orden de índice, una sola tirada elige la casilla."""
        if self.tick_count % FAUNA_SPAWN_PERIOD_TICKS != 0:
            return
        if len(self.alive_creatures) >= self.fauna_cap:
            return
        roll = self.fauna_rng.randbelow(100)
        entry = FAUNA_CATALOG[-1]
        cumulative = 0
        for candidate in FAUNA_CATALOG:
            cumulative += candidate["spawn_weight"]
            if roll < cumulative:
                entry = candidate
                break
        creature_cells = {c.cell_idx for c in self.alive_creatures}
        building_cells = self.building_cells
        candidates = []
        for idx in range(self.world.width * self.world.height):
            if idx in creature_cells:
                continue
            if Biome(self.world.biomes[idx]) not in entry["biomes"]:
                continue
            if self.world.resources[idx] != ResourceType.NONE:
                continue
            if chebyshev(idx, self.world.start_cell,
                         self.world.width) < FAUNA_MIN_CAMP_DISTANCE:
                continue
            if not self._transitable(idx, "hostile"):
                continue
            candidates.append(idx)
        if not candidates:
            return  # sin candidatas: no se consume más RNG
        cell = candidates[self.fauna_rng.randbelow(len(candidates))]
        self._create_creature(entry["id"], cell)

    def _update_fauna(self) -> None:
        """Paso 8: cada criatura viva en orden de id deambula/huye y,
        si es depredadora, daña después de moverse en ticks % 20."""
        for creature in self.alive_creatures:
            self._update_creature(creature)
            damage = creature.definition["damage"]
            if damage > 0 \
                    and self.tick_count % CREATURE_ATTACK_TICKS == 0:
                for worker_id in sorted(self.workers):
                    worker = self.workers[worker_id]
                    if worker.alive and chebyshev(
                            worker.cell_idx, creature.cell_idx,
                            self.world.width) <= 1:
                        self._damage_worker(worker, damage)

    def _update_creature(self, creature: Creature) -> None:
        entry = creature.definition
        goal = None
        speed = entry["speed_milli"]
        if entry["flee_speed_milli"] > 0:
            workers = [w for w in self.workers.values() if w.alive]
            if workers and min(
                    chebyshev(w.cell_idx, creature.cell_idx,
                              self.world.width) for w in workers) <= 2:
                goal = self._flee_goal(creature, workers)
                speed = entry["flee_speed_milli"]
        if goal is None:
            creature.wander_counter += 1
            arrived = creature.step_target_idx < 0 \
                and creature.cell_idx == creature.wander_target_idx
            if arrived or creature.wander_counter \
                    >= WANDER_RETARGET_TICKS:
                self._retarget_wander(creature)
            goal = creature.wander_target_idx
        self._move_creature(creature, goal, speed)

    def _flee_goal(self, creature: Creature, workers) -> int:
        """Casilla transitable descubierta en radio Chebyshev 3 que
        maximiza la distancia al trabajador más cercano (menor
        índice en empate). Incluye la casilla actual si es la mejor."""
        width, height = self.world.width, self.world.height
        cx, cy = creature.cell_idx % width, creature.cell_idx // width
        building_cells = self.building_cells
        best_cell = creature.cell_idx
        best_score = -1
        for y in range(max(0, cy - 3), min(height, cy + 4)):
            for x in range(max(0, cx - 3), min(width, cx + 4)):
                idx = y * width + x
                if not self._transitable(idx, "hostile"):
                    continue
                score = min(chebyshev(idx, w.cell_idx, width)
                            for w in workers)
                if score > best_score:
                    best_score = score
                    best_cell = idx
        return best_cell

    def _retarget_wander(self, creature: Creature) -> None:
        """Nuevo objetivo en radio Chebyshev 4: bioma válido si hay
        candidatas, si no cualquier transitable descubierta."""
        width, height = self.world.width, self.world.height
        cx, cy = creature.cell_idx % width, creature.cell_idx // width
        building_cells = self.building_cells
        valid_biome = []
        any_transitable = []
        for y in range(max(0, cy - WANDER_RADIUS),
                       min(height, cy + WANDER_RADIUS + 1)):
            for x in range(max(0, cx - WANDER_RADIUS),
                           min(width, cx + WANDER_RADIUS + 1)):
                idx = y * width + x
                if not self._transitable(idx, "hostile"):
                    continue
                any_transitable.append(idx)
                if Biome(self.world.biomes[idx]) \
                        in creature.definition["biomes"]:
                    valid_biome.append(idx)
        candidates = valid_biome or any_transitable
        creature.wander_counter = 0
        if not candidates:
            creature.wander_target_idx = creature.cell_idx
            return
        creature.wander_target_idx = candidates[
            self.fauna_rng.randbelow(len(candidates))]

    def _move_creature(self, creature: Creature, goal: int,
                       speed: int) -> None:
        """Movimiento casilla a casilla: siguiente vecina ortogonal
        transitable descubierta que reduce la distancia Manhattan al
        objetivo (orden norte, este, sur, oeste); posición en
        milésimas hacia su centro, eje x primero, sin pasarse."""
        width, height = self.world.width, self.world.height
        if creature.step_target_idx < 0:
            if creature.cell_idx == goal:
                return
            gx, gy = goal % width, goal // width
            cx, cy = creature.cell_idx % width, \
                creature.cell_idx // width
            current = abs(cx - gx) + abs(cy - gy)
            chosen = -1
            for neighbor in adjacent4(creature.cell_idx, width, height):
                nx, ny = neighbor % width, neighbor // width
                if abs(nx - gx) + abs(ny - gy) >= current:
                    continue
                if not self._transitable(neighbor, "hostile"):
                    continue
                chosen = neighbor
                break
            if chosen < 0:
                creature.wander_counter = WANDER_RETARGET_TICKS
                return
            creature.step_target_idx = chosen
        tx, ty = cell_center_milli(creature.step_target_idx, width)
        budget = speed
        dx = tx - creature.pos_milli_x
        move_x = max(-budget, min(budget, dx))
        creature.pos_milli_x += move_x
        budget -= abs(move_x)
        dy = ty - creature.pos_milli_y
        move_y = max(-budget, min(budget, dy))
        creature.pos_milli_y += move_y
        if creature.pos_milli_x == tx and creature.pos_milli_y == ty:
            creature.cell_idx = creature.step_target_idx
            creature.step_target_idx = -1

    def _damage_worker(self, worker: Worker, amount: int) -> None:
        if not worker.alive:
            return
        worker.hp -= amount
        if worker.hp <= 0:
            self._kill_worker(worker)
            return
        task = self.tasks.get(worker.task_id)
        if worker.hp <= WORKER_FLEE_HP and task is not None \
                and task.kind == TASK_HUNT:
            self._start_flee(worker)

    def _kill_worker(self, worker: Worker) -> None:
        worker.hp = 0
        worker.alive = False
        worker.carry_resource = ResourceType.NONE
        worker.carry_amount = 0  # la carga se pierde (documentado)
        task = self.tasks.get(worker.task_id)
        if task is not None and task.kind in (TASK_MOVE, TASK_WORK_AT):
            self._cancel_task(task, "worker_died")
        elif task is not None:
            self._unassign_worker(worker)
        else:
            self._idle_worker(worker)
        self.events.append(("worker_died", worker.worker_id))

    def _start_flee(self, worker: Worker) -> None:
        """El cazador herido abandona la caza y vuelve al centro de
        mando (RETURNING sin carga); al llegar queda IDLE."""
        task = self.tasks.get(worker.task_id)
        if task is not None:
            self._unassign_worker(worker)
        else:
            self._idle_worker(worker)
        command = self.command_center
        if command is None:
            return
        result = self._find_path(worker.cell_idx, command.cell, True)
        if result["cost"] < 0 or not result["path"]:
            return  # sin ruta o ya adyacente: IDLE donde está
        worker.fleeing = True
        worker.state = WORKER_RETURNING
        worker.path = list(result["path"])

    def _update_fleeing(self, worker: Worker) -> None:
        if not worker.path:
            self._idle_worker(worker)
        elif self._move_step(worker) and not worker.path:
            self._idle_worker(worker)

    def _update_hunter(self, worker: Worker, task: Task) -> None:
        if worker.hp <= WORKER_FLEE_HP:
            self._start_flee(worker)
            return
        if task.target_creature_id >= 0:
            creature = self._hunt_target(task)
            if creature is None:
                self._complete_task(task)
                return
        else:
            current = self.creatures.get(worker.hunt_creature_id)
            if current is not None and current.alive and chebyshev(
                    current.cell_idx, task.zone_cell,
                    self.world.width) <= HUNT_ZONE_RADIUS:
                creature = current
            else:
                creature = self._zone_target(task)
                if creature is None:
                    self._complete_task(task)
                    return
                if creature.creature_id != worker.hunt_creature_id:
                    worker.hunt_creature_id = creature.creature_id
                    worker.attack_counter = 0
                    worker.hunt_last_creature_cell = -1
                    worker.hunt_repath_counter = 0
        if chebyshev(worker.cell_idx, creature.cell_idx,
                     self.world.width) <= 1:
            worker.state = WORKER_WORKING
            worker.attack_counter += 1
            if worker.attack_counter >= HUNT_ATTACK_TICKS:
                worker.attack_counter = 0
                creature.hp -= HUNT_DAMAGE
                if creature.hp <= 0:
                    self._kill_creature(creature)
                    return
            # Sigue a la presa dentro de la adyacencia (ver docstring):
            # sin esto ninguna presa que huye recibiría un golpe.
            if worker.cell_idx != creature.cell_idx:
                result = self._find_path(worker.cell_idx, creature.cell_idx, True)
                worker.path = list(result["path"]) \
                    if result["cost"] >= 0 else []
                if worker.path:
                    self._move_step(worker)
            else:
                worker.path = []
            return
        worker.attack_counter = 0
        worker.state = WORKER_MOVING
        worker.hunt_repath_counter += 1
        if creature.cell_idx != worker.hunt_last_creature_cell \
                or worker.hunt_repath_counter >= 20 or not worker.path:
            result = self._find_path(worker.cell_idx, creature.cell_idx, True)
            if result["cost"] < 0:
                worker.path = []
                worker.hunt_repath_counter = 20  # reintenta cada tick
                return
            worker.path = list(result["path"])
            worker.hunt_last_creature_cell = creature.cell_idx
            worker.hunt_repath_counter = 0
        if worker.path:
            self._move_step(worker)
            if chebyshev(worker.cell_idx, creature.cell_idx,
                         self.world.width) <= 1:
                worker.state = WORKER_WORKING
                worker.path = []

    def _kill_creature(self, creature: Creature) -> None:
        creature.hp = 0
        creature.alive = False
        # Botín al banco en orden de índice de recurso ascendente; lo
        # que no cabe en capacidad se pierde (documentado).
        for resource, amount in sorted(
                creature.definition["loot"].items(),
                key=lambda item: int(item[0])):
            self.bank.add(resource, amount)
        self.creatures_hunted_count += 1
        self._note_tutorial("creature_hunted")
        self.events.append(("creature_hunted", creature.creature_id,
                            creature.type_id))
        for task in list(self.tasks.values()):
            if task.kind != TASK_HUNT:
                continue
            if task.target_creature_id == creature.creature_id:
                self._complete_task(task)
            elif task.zone_cell >= 0:
                for worker_id in task.assigned_worker_ids:
                    hunter = self.workers.get(worker_id)
                    if hunter is not None and hunter.hunt_creature_id \
                            == creature.creature_id:
                        hunter.hunt_creature_id = -1
                        hunter.attack_counter = 0
                        hunter.hunt_last_creature_cell = -1
                        hunter.hunt_repath_counter = 0

    def _regenerate_workers(self) -> None:
        """Paso 9: +1 hp cada 50 ticks si no caza ni huye."""
        for worker_id in sorted(self.workers):
            worker = self.workers[worker_id]
            task = self.tasks.get(worker.task_id)
            hunting = task is not None and task.kind == TASK_HUNT
            if not worker.alive or worker.hp >= WORKER_HP \
                    or hunting or worker.fleeing:
                worker.regen_counter = 0
                continue
            worker.regen_counter += 1
            if worker.regen_counter >= WORKER_REGEN_TICKS:
                worker.hp += 1
                worker.regen_counter = 0

    # ------------------------------------------------ Fase 4: ejército
    # Órdenes devuelven (ok, motivo) como el resto. Motivos nuevos:
    # unknown_unit, unknown_enemy, enemy_dead, not_barracks,
    # queue_full, no_units, already_revealed, flagged, blocked,
    # game_over. spawn_unit/spawn_enemy son API de prueba documentada
    # (la presentación no las usa en juego normal).

    def order_recruit(self, barracks_id: int, type_id: str):
        building = self.buildings.get(barracks_id)
        if building is None:
            return (False, "unknown_instance")
        if building.building_id != "barracks":
            return (False, "not_barracks")
        if not building.is_built:
            return (False, "not_built")
        if type_id not in UNIT_CATALOG:
            return (False, "unknown_unit")
        if self.unit_locked_by_campaign(type_id):
            return (False, "locked_by_campaign")
        queue = self.recruit_queues.setdefault(barracks_id, [])
        if len(queue) >= RECRUIT_QUEUE_MAX:
            return (False, "queue_full")
        entry = UNIT_CATALOG[type_id]
        if self.population + entry["pop_cost"] > self.pop_cap:
            return (False, "population_cap")
        if not self.bank.spend(entry["cost"]):
            return (False, "cannot_afford")
        ticks = (entry["train_ticks"] * 100
                 + (100 + 25 * (building.level - 1)) - 1) \
            // (100 + 25 * (building.level - 1))
        queue.append([type_id, ticks])
        return (True, "ok")

    def cancel_recruit(self, barracks_id: int):
        """Cancela la última unidad encolada con reembolso completo."""
        queue = self.recruit_queues.get(barracks_id, [])
        if not queue:
            return (False, "queue_empty")
        type_id, _ticks = queue.pop()
        for resource, amount in UNIT_CATALOG[type_id]["cost"].items():
            self.bank.add(resource, amount)
        return (True, "ok")

    def _update_recruitment(self) -> None:
        for barracks_id in sorted(self.recruit_queues):
            queue = self.recruit_queues[barracks_id]
            if not queue:
                continue
            building = self.buildings.get(barracks_id)
            if building is None or not building.is_built:
                continue
            if queue[0][1] > 0:
                queue[0][1] -= 1
            if queue[0][1] > 0:
                continue
            spawns = sorted(
                n for n in adjacent4(building.cell, self.world.width,
                                     self.world.height)
                if self._transitable(n))
            if not spawns:
                continue  # espera hueco con el temporizador a 0
            type_id = queue.pop(0)[0]
            unit = self._create_unit(type_id, spawns[0])
            self.units_recruited_count += 1
            self._note_tutorial("unit_recruited")
            self.events.append(("unit_recruited", unit.unit_id, type_id,
                                barracks_id))

    def _create_unit(self, type_id: str, cell: int) -> MilitaryUnit:
        unit = MilitaryUnit(self._next_unit_id, type_id, cell,
                            self.world.width)
        self._next_unit_id += 1
        self.units[unit.unit_id] = unit
        return unit

    def spawn_unit(self, type_id: str, cell: int):
        if type_id not in UNIT_CATALOG:
            return (False, "unknown_unit")
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self._transitable(cell):
            return (False, "not_transitable")
        unit = self._create_unit(type_id, cell)
        self.events.append(("unit_recruited", unit.unit_id, type_id, -1))
        return (True, "ok")

    def _create_enemy(self, type_id: str, cell: int,
                      objective: str = "debug", anchor_cell: int = -1,
                      wave_index: int = 0, camp_id: int = -1) -> EnemyUnit:
        enemy = EnemyUnit(self._next_enemy_id, type_id, cell,
                          self.world.width, objective, anchor_cell,
                          wave_index, camp_id)
        self._next_enemy_id += 1
        self.enemies[enemy.enemy_id] = enemy
        self.events.append(("enemy_spawned", enemy.enemy_id, type_id,
                            cell))
        if type_id == "vorath":
            self._note_hint("first_boss")
        return enemy

    def spawn_enemy(self, type_id: str, cell: int,
                    objective: str = "debug"):
        if enemy_entry(type_id) is None:
            return (False, "unknown_enemy")
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self._transitable(cell, "hostile"):
            return (False, "not_transitable")
        self._create_enemy(type_id, cell, objective)
        return (True, "ok")

    # ------------------------------------------------ órdenes militares
    def _valid_units(self, unit_ids):
        result = []
        for unit_id in unit_ids:
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive or unit.in_dungeon:
                return None
            result.append(unit)
        return result

    def _formation_cells(self, center: int, count: int):
        """Casillas de formación distintas y transitables alrededor
        del centro, ordenadas por (Chebyshev, dy, dx) en radio 3."""
        width, height = self.world.width, self.world.height
        cx, cy = center % width, center // width
        candidates = []
        for dy in range(-3, 4):
            for dx in range(-3, 4):
                x, y = cx + dx, cy + dy
                if not (0 <= x < width and 0 <= y < height):
                    continue
                cell = y * width + x
                if self._transitable(cell):
                    candidates.append((max(abs(dx), abs(dy)), dy, dx, cell))
        candidates.sort()
        cells = [c[3] for c in candidates[:count]]
        while len(cells) < count:
            cells.append(center)
        return cells

    def _order_units_to_cell(self, unit_ids, cell: int, order: str):
        units = self._valid_units(unit_ids)
        if units is None:
            return (False, "unknown_unit")
        if not units:
            return (False, "no_units")
        if not isinstance(cell, int) or cell < 0 \
                or cell >= self.world.width * self.world.height:
            return (False, "out_of_bounds")
        if not self._transitable(cell):
            return (False, "not_transitable")
        units = sorted(units, key=lambda u: u.unit_id)
        dests = self._formation_cells(cell, len(units))
        paths = []
        for unit, dest in zip(units, dests):
            result = self._find_path(unit.cell_idx, dest, False)
            if result["cost"] < 0:
                return (False, "no_path")
            paths.append(list(result["path"]))
        for unit, dest, path in zip(units, dests, paths):
            if order == "patrol":
                unit.anchor_cell = unit.cell_idx
                unit.patrol_b_cell = dest
                unit.patrol_to_b = True
            unit.order = order
            unit.dest_cell = dest
            unit.target_enemy_id = -1
            unit.path = path
            unit.state = "moving" if path else "idle"
            unit.last_target_cell = -1
            unit.repath_counter = 0
        return (True, "ok")

    def order_units_move(self, unit_ids, cell: int):
        return self._order_units_to_cell(unit_ids, cell, "move")

    def order_units_attack_move(self, unit_ids, cell: int):
        return self._order_units_to_cell(unit_ids, cell, "attack_move")

    def order_units_patrol(self, unit_ids, cell: int):
        return self._order_units_to_cell(unit_ids, cell, "patrol")

    def order_units_attack(self, unit_ids, enemy_id: int):
        units = self._valid_units(unit_ids)
        if units is None:
            return (False, "unknown_unit")
        if not units:
            return (False, "no_units")
        enemy = self.enemies.get(enemy_id)
        if enemy is None:
            return (False, "unknown_enemy")
        if not enemy.alive:
            return (False, "enemy_dead")
        for unit in units:
            unit.order = "attack"
            unit.target_enemy_id = enemy_id
            unit.path = []
            unit.last_target_cell = -1
            unit.repath_counter = 0
            unit.state = "chasing"
        return (True, "ok")

    def order_units_hold(self, unit_ids):
        units = self._valid_units(unit_ids)
        if units is None:
            return (False, "unknown_unit")
        if not units:
            return (False, "no_units")
        for unit in units:
            unit.order = "hold"
            unit.anchor_cell = unit.cell_idx
            unit.dest_cell = unit.cell_idx
            unit.target_enemy_id = -1
            unit.path = []
            unit.state = "holding"
        return (True, "ok")

    def order_units_stop(self, unit_ids):
        units = self._valid_units(unit_ids)
        if units is None:
            return (False, "unknown_unit")
        if not units:
            return (False, "no_units")
        for unit in units:
            unit.order = "idle"
            unit.anchor_cell = unit.cell_idx
            unit.dest_cell = unit.cell_idx
            unit.target_enemy_id = -1
            unit.path = []
            unit.state = "idle"
        return (True, "ok")

    # ------------------------------------------------ revelado/emboscada
    def reveal_cell(self, idx: int):
        """Revelado del jugador con la regla de Fase 4.

        Devuelve (ok, motivo, resultado) con resultado en
        revealed/ambush/lost/won/none. Peligro con ejército en radio
        (Chebyshev 3, explorador 5): emboscada — el peligro se
        convierte en enemigos (2 trasgos y 1 orco), la unidad más
        cercana recibe AMBUSH_DAMAGE bruto físico, la casilla queda
        revelada y el peligro sale del tablero con los números
        recalculados exactos. Sin ejército: derrota, como antes."""
        if not isinstance(idx, int) or idx < 0 \
                or idx >= self.world.width * self.world.height:
            return (False, "out_of_bounds", "none")
        if self.game.status != GameStatus.PLAYING:
            return (False, "game_over", "none")
        state = self.grid.states[idx]
        if state == TileState.REVEALED or state == TileState.OCCUPIED:
            return (False, "already_revealed", "none")
        if state == TileState.FLAGGED:
            return (False, "flagged", "none")
        if state == TileState.BLOCKED:
            return (False, "blocked", "none")
        if self.grid.is_danger(idx):
            protectors = []
            for unit in self.exterior_units:
                radius = AMBUSH_EXPLORER_RADIUS \
                    if unit.type_id == "explorador" else AMBUSH_RADIUS
                if self.has_relic("manto_de_niebla"):
                    radius += 2
                if chebyshev_cells(unit.cell_idx, idx,
                                   self.world.width) <= radius:
                    protectors.append(unit)
            if not protectors:
                self.game.reveal(idx)
                self.registry.register_revealed([idx])
                return (True, "ok", "lost")
            nearest = min(
                protectors,
                key=lambda u: (dist2_milli(u.pos_milli_x, u.pos_milli_y,
                                           *cell_center_milli(
                                               idx, self.world.width)),
                               u.unit_id))
            self.grid.contents[idx] = TileContent.EMPTY
            self.game.danger_count -= 1
            compute_numbers(self.grid)
            self.grid.states[idx] = TileState.REVEALED
            self.game.revealed_safe += 1
            self.registry.register_revealed([idx])
            spawns = [idx] + sorted(
                n for n in adjacent8(idx, self.world.width,
                                     self.world.height)
                if self._transitable(n, "hostile"))
            for i, type_id in enumerate(AMBUSH_COMPOSITION):
                cell = spawns[i] if i < len(spawns) else idx
                self._create_enemy(type_id, cell, "ambush",
                                   anchor_cell=idx)
            self._damage_unit(nearest, AMBUSH_DAMAGE, "physical",
                              "ambush")
            self._note_tutorial("tile_revealed")
            self._note_hint("first_ambush")
            self.events.append(("ambush", idx, nearest.unit_id))
            if self.game.revealed_safe >= self.game.total_safe:
                self.game.status = GameStatus.WON
                return (True, "ok", "won")
            return (True, "ok", "ambush")
        newly = self.game.reveal(idx)
        if not newly:
            return (False, "already_revealed", "none")
        self._register_revealed_restoring_occupied(newly)
        self._note_tutorial("tile_revealed")
        if self.game.status == GameStatus.WON:
            return (True, "ok", "won")
        return (True, "ok", "revealed")

    def _register_revealed_restoring_occupied(self, newly) -> None:
        building_cells = self.building_cells
        occupied = [c for c in newly if c in building_cells]
        for cell in occupied:
            self.grid.states[cell] = TileState.OCCUPIED
        if occupied:
            self.game.revealed_safe -= len(occupied)
            if self.game.revealed_safe < self.game.total_safe \
                    and self.game.status == GameStatus.WON:
                self.game.status = GameStatus.PLAYING
        self.registry.register_revealed(
            [c for c in newly if c not in building_cells])

    # ------------------------------------------------ movimiento combate
    def _combat_speed(self, entity, is_player: bool) -> int:
        entry = entity.definition()
        speed = entry["speed_milli"]
        if getattr(entity, "boss_phase", 0) >= 3:
            speed += 60
        if is_player:
            speed = speed * (100
                             + self._modifier("unit_speed_percent")) // 100
        if entity.slow_ticks > 0:
            speed //= 2
        if is_player and self.military_starving:
            speed //= 2
        return max(1, speed)

    def _combat_move_step(self, entity, speed: int) -> bool:
        """Avanza hacia el centro de path[0] (eje x primero, sobrante
        descartado, como el trabajador). True si se movió."""
        if not entity.path:
            return False
        target = entity.path[0]
        tx, ty = cell_center_milli(target, self.world.width)
        budget = speed
        dx = tx - entity.pos_milli_x
        move_x = max(-budget, min(budget, dx))
        entity.pos_milli_x += move_x
        budget -= abs(move_x)
        dy = ty - entity.pos_milli_y
        move_y = max(-budget, min(budget, dy))
        entity.pos_milli_y += move_y
        entity.cell_idx = (entity.pos_milli_y // 1000) * self.world.width \
            + entity.pos_milli_x // 1000
        entity.charge_counter += 1
        if entity.pos_milli_x == tx and entity.pos_milli_y == ty:
            entity.path.pop(0)
            entity.cell_idx = target
        return True

    def _combat_path_to(self, entity, goal: int,
                        adjacent_ok: bool = False) -> bool:
        result = self._find_path(entity.cell_idx, goal, adjacent_ok, ("player" if isinstance(entity, MilitaryUnit) else "hostile"))
        if result["cost"] < 0:
            entity.path = []
            return False
        entity.path = list(result["path"])
        return True

    def _chase_step(self, entity, target_cell: int, speed: int,
                    adjacent_ok: bool = True) -> None:
        entity.repath_counter += 1
        if target_cell != entity.last_target_cell \
                or entity.repath_counter >= REPATH_TICKS \
                or not entity.path:
            self._combat_path_to(entity, target_cell, adjacent_ok)
            entity.last_target_cell = target_cell
            entity.repath_counter = 0
        self._combat_move_step(entity, speed)

    @staticmethod
    def _in_range(entity, tx: int, ty: int, range_milli: int) -> bool:
        return dist2_milli(entity.pos_milli_x, entity.pos_milli_y,
                           tx, ty) <= range_milli * range_milli

    # ------------------------------------------------ daño y muerte
    def _damage_enemy(self, enemy, raw: int, damage_type: str,
                      source_type: str,
                      source_unit_id: int = -1) -> None:
        if not enemy.alive:
            return
        entry = enemy.definition()
        armor = entry["armor"]
        if enemy.type_id == "dragon_ceniza":
            from campaign_reference import dragon_damage_taken
            taken = dragon_damage_taken(raw, armor, damage_type,
                                        source_type,
                                        enemy.dragon_flying)
            if taken == 0:
                return
            if source_unit_id >= 0:
                enemy.last_attacker_unit_id = source_unit_id
            enemy.hp -= taken
        else:
            if source_unit_id >= 0:
                enemy.last_attacker_unit_id = source_unit_id
            enemy.hp -= mitigated_damage(raw, armor, damage_type)
        if enemy.hp <= 0:
            self._kill_enemy(enemy, source_unit_id)
            return
        if enemy.is_boss:
            self._boss_phase_check(enemy)

    def _kill_enemy(self, enemy, killer_unit_id: int = -1) -> None:
        enemy.hp = 0
        enemy.alive = False
        entry = enemy.definition()
        self._add_loot(entry["loot"], gold_bonus=True)
        self.events.append(("enemy_died", enemy.enemy_id, enemy.type_id,
                            enemy.cell_idx))
        self._award_kill_xp_main(enemy, killer_unit_id)
        if enemy.is_boss:
            first_kill = False
            if enemy.type_id == "vorath" and not self.boss_defeated:
                self.boss_defeated = True
                first_kill = True
            elif enemy.type_id == "dragon_ceniza" \
                    and not self.dragon_defeated:
                self.dragon_defeated = True
                first_kill = True
            if first_kill:
                self.events.append(("boss_defeated", enemy.type_id))
                self._add_renown(RENOWN_BOSS * (
                    2 if enemy.type_id == "dragon_ceniza" else 1))
                self._grant_next_relic("boss")
                self._queue_draft("boss")
                self._check_objectives()
                self._campaign_check()
        for unit in self.units.values():
            if unit.target_enemy_id == enemy.enemy_id:
                unit.target_enemy_id = -1

    def _damage_unit(self, unit, raw: int, damage_type: str,
                     source_type: str) -> None:
        if not unit.alive:
            return
        unit.hp -= mitigated_damage(raw, self._unit_armor_total(unit),
                                    damage_type)
        if source_type == "arana" and unit.hp > 0:
            unit.slow_ticks = SPIDER_SLOW_TICKS // 2 \
                if self.has_relic("frasco_antiveneno") \
                else SPIDER_SLOW_TICKS
            if unit.poison_ticks == 0:
                unit.poison_counter = 0
            unit.poison_ticks = SPIDER_POISON_TICKS
        if unit.hp <= 0:
            unit.hp = 0
            unit.alive = False
            unit.path = []
            self.events.append(("unit_died", unit.unit_id, unit.type_id,
                                unit.cell_idx))

    def _damage_worker_combat(self, worker, raw: int,
                              source_type: str) -> None:
        if not worker.alive:
            return
        if source_type == "arana":
            worker.slow_ticks = SPIDER_SLOW_TICKS // 2 \
                if self.has_relic("frasco_antiveneno") \
                else SPIDER_SLOW_TICKS
            if worker.poison_ticks == 0:
                worker.poison_counter = 0
            worker.poison_ticks = SPIDER_POISON_TICKS
        self._damage_worker(worker, raw)

    def _damage_building_combat(self, building, raw: int,
                                siege_bonus: int) -> None:
        if building.instance_id not in self.buildings:
            return
        building.hp -= building_damage(
            raw, siege_bonus, building.building_id,
            self._modifier("building_armor"))
        self.events.append(("structure_under_attack",
                            building.instance_id, building.cell))
        if building.hp <= 0:
            self._remove_building(building, refund=False)

    def _spawn_projectile(self, faction, x, y, target_kind, target_id,
                          target_x, target_y, speed, damage,
                          damage_type, aoe_radius, source_type,
                          source_unit_id=-1):
        projectile = Projectile(
            self._next_projectile_id, faction, x, y, target_kind,
            target_id, target_x, target_y, speed, damage, damage_type,
            aoe_radius, source_type, source_unit_id)
        self._next_projectile_id += 1
        self.projectiles[projectile.projectile_id] = projectile
        return projectile

    def _attack_enemy_with(self, attacker, entry, enemy,
                           raw_bonus: int = 0) -> None:
        raw = self._unit_raw_damage(attacker, entry, raw_bonus)
        if entry["projectile_speed_milli"] > 0:
            aoe = MAGE_AOE_RADIUS_MILLI \
                if attacker.type_id == "mago" else 0
            self._spawn_projectile(
                "player", attacker.pos_milli_x, attacker.pos_milli_y,
                "enemy", enemy.enemy_id, enemy.pos_milli_x,
                enemy.pos_milli_y, entry["projectile_speed_milli"], raw,
                entry["damage_type"], aoe, attacker.type_id,
                attacker.unit_id)
        else:
            self._damage_enemy(enemy, raw, entry["damage_type"],
                               attacker.type_id, attacker.unit_id)

    # ------------------------------------------------ unidades: tick
    def _acquire_enemy(self, unit):
        entry = unit.definition()
        best = None
        best_key = None
        for enemy in self.alive_enemies:
            if chebyshev_cells(unit.cell_idx, enemy.cell_idx,
                               self.world.width) > entry["sight_cells"]:
                continue
            key = (dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
                               enemy.pos_milli_x, enemy.pos_milli_y),
                   enemy.hp, enemy.enemy_id)
            if best_key is None or key < best_key:
                best_key = key
                best = enemy
        return best

    def _update_unit(self, unit) -> None:
        if not unit.alive:
            return
        entry = unit.definition()
        if unit.cooldown > 0:
            unit.cooldown -= 1
        if unit.type_id == "explorador":
            unit.reveal_counter += 1
            if unit.reveal_counter >= EXPLORER_REVEAL_PERIOD_TICKS:
                unit.reveal_counter = 0
                self._explorer_reveal(unit)
        target = self.enemies.get(unit.target_enemy_id)
        if target is not None and not target.alive:
            target = None
            unit.target_enemy_id = -1
        if target is None and unit.order in (
                "idle", "attack_move", "patrol", "hold"):
            target = self._acquire_enemy(unit)
            if target is not None:
                unit.target_enemy_id = target.enemy_id
        speed = self._combat_speed(unit, True)
        if target is not None:
            if self._in_range(unit, target.pos_milli_x,
                              target.pos_milli_y, entry["range_milli"]):
                unit.state = "attacking"
                if unit.cooldown == 0:
                    bonus = 0
                    if unit.type_id == "lancero" and (
                            "beast" in target.definition()["tags"]
                            or "mounted" in target.definition()["tags"]):
                        bonus += LANCER_BONUS
                    # Debilidades de Vharok (Fase 8, espejo de
                    # settlement_sim.gd): lancero en tierra +18,
                    # arquero +8 y mago +6 siempre.
                    if target.type_id == "dragon_ceniza":
                        if unit.type_id == "lancero" \
                                and not target.dragon_flying:
                            bonus += DRAGON_LANCER_BONUS
                        elif unit.type_id == "arquero":
                            bonus += DRAGON_ARCHER_BONUS
                        elif unit.type_id == "mago":
                            bonus += DRAGON_MAGE_BONUS
                    if unit.type_id == "caballeria" \
                            and unit.charge_counter >= CHARGE_TICKS:
                        bonus += CHARGE_BONUS
                    self._attack_enemy_with(unit, entry, target, bonus)
                    unit.cooldown = entry["cooldown_ticks"]
                    unit.charge_counter = 0
                return
            if unit.order == "hold":
                unit.state = "holding"
                unit.target_enemy_id = -1
                return
            unit.state = "chasing"
            self._chase_step(unit, target.cell_idx, speed)
            return
        if unit.order == "attack":
            unit.order = "idle"
            unit.anchor_cell = unit.cell_idx
            unit.dest_cell = unit.cell_idx
            unit.state = "idle"
            return
        if unit.order == "hold":
            unit.state = "holding"
            return
        if unit.order == "patrol":
            goal = unit.patrol_b_cell if unit.patrol_to_b \
                else unit.anchor_cell
            if unit.cell_idx == goal and not unit.path:
                unit.patrol_to_b = not unit.patrol_to_b
                goal = unit.patrol_b_cell if unit.patrol_to_b \
                    else unit.anchor_cell
                self._combat_path_to(unit, goal)
            elif not unit.path:
                self._combat_path_to(unit, goal)
            unit.state = "moving" if unit.path else "idle"
            self._combat_move_step(unit, speed)
            return
        if unit.order in ("move", "attack_move"):
            if not unit.path:
                unit.order = "idle"
                unit.anchor_cell = unit.dest_cell
                unit.state = "idle"
                return
            unit.state = "moving"
            self._combat_move_step(unit, speed)
            if not unit.path:
                unit.order = "idle"
                unit.anchor_cell = unit.dest_cell
                unit.state = "idle"
            return
        # idle: volver al ancla si se alejó peleando
        if unit.cell_idx != unit.anchor_cell:
            if not unit.path:
                if not self._combat_path_to(unit, unit.anchor_cell):
                    unit.anchor_cell = unit.cell_idx
                    unit.state = "idle"
                    return
            unit.state = "moving"
            self._combat_move_step(unit, speed)
            if not unit.path:
                unit.state = "idle"
        else:
            unit.state = "idle"

    def _explorer_reveal(self, unit) -> None:
        width, height = self.world.width, self.world.height
        cx, cy = unit.cell_idx % width, unit.cell_idx // width
        radius = 2 if self.has_relic("manto_de_niebla") else 1
        revealed = 0
        for y in range(max(0, cy - radius), min(height, cy + radius + 1)):
            for x in range(max(0, cx - radius),
                           min(width, cx + radius + 1)):
                idx = y * width + x
                if self.grid.states[idx] != TileState.HIDDEN:
                    continue
                if self.grid.is_danger(idx):
                    continue
                newly = self.game.reveal(idx)
                if newly:
                    self._register_revealed_restoring_occupied(newly)
                    revealed += len(newly)
        if revealed:
            self.events.append(("explorer_revealed", unit.unit_id,
                                revealed))

    # ------------------------------------------------ torres
    def _update_towers(self) -> None:
        for building_id in sorted(self.buildings):
            building = self.buildings[building_id]
            if building.building_id != "defensive_tower" \
                    or not building.is_built:
                continue
            cooldown = self.tower_cooldowns.get(building_id, 0)
            if cooldown > 0:
                cooldown -= 1
                self.tower_cooldowns[building_id] = cooldown
            if cooldown > 0:
                continue
            bx, by = cell_center_milli(building.cell, self.world.width)
            range_milli = TOWER_RANGE_MILLI + 500 * (building.level - 1) \
                + (1000 if self.has_relic("campana_de_vigia") else 0)
            best = None
            best_key = None
            for enemy in self.alive_enemies:
                d2 = dist2_milli(bx, by, enemy.pos_milli_x,
                                 enemy.pos_milli_y)
                if d2 > range_milli * range_milli:
                    continue
                key = (d2, enemy.hp, enemy.enemy_id)
                if best_key is None or key < best_key:
                    best_key = key
                    best = enemy
            if best is None:
                continue
            damage = TOWER_DAMAGE + 6 * (building.level - 1)
            self._spawn_projectile(
                "player", bx, by, "enemy", best.enemy_id,
                best.pos_milli_x, best.pos_milli_y,
                TOWER_PROJECTILE_SPEED_MILLI, damage, "physical", 0,
                "defensive_tower")
            self.tower_cooldowns[building_id] = \
                TOWER_COOLDOWN_TICKS - 3 * (building.level - 1)

    # ------------------------------------------------ enemigos: IA
    def _enemy_pick_target(self, enemy):
        """Devuelve (kind, objeto) según priorización documentada:
        troll/jefe: edificio en radio 6 antes que unidad (salvo
        unidad ya en alcance); resto: unidad militar en vista,
        trabajador en radio 3, edificio objetivo (centro de mando o
        el más cercano). Campamento: solo quien entre en vista."""
        entry = enemy.definition()
        width = self.world.width
        units_in_sight = [
            u for u in self.exterior_units
            if chebyshev_cells(enemy.cell_idx, u.cell_idx, width)
            <= entry["sight_cells"]]
        nearest_unit = min(
            units_in_sight,
            key=lambda u: (dist2_milli(enemy.pos_milli_x,
                                       enemy.pos_milli_y,
                                       u.pos_milli_x, u.pos_milli_y),
                           u.hp, u.unit_id), default=None)
        if enemy.type_id in ("troll", "vorath"):
            if nearest_unit is not None and self._in_range(
                    enemy, nearest_unit.pos_milli_x,
                    nearest_unit.pos_milli_y, entry["range_milli"] + 500):
                return ("unit", nearest_unit)
            buildings = [
                b for b in self.buildings.values()
                if chebyshev_cells(enemy.cell_idx, b.cell, width) <= 6]
            if buildings:
                return ("building", min(
                    buildings,
                    key=lambda b: (chebyshev_cells(enemy.cell_idx, b.cell,
                                                   width),
                                   b.instance_id)))
        if nearest_unit is not None:
            return ("unit", nearest_unit)
        workers_near = [
            w for w in self.workers.values() if w.alive
            and chebyshev_cells(enemy.cell_idx, w.cell_idx, width) <= 3]
        if workers_near:
            return ("worker", min(
                workers_near,
                key=lambda w: (dist2_milli(enemy.pos_milli_x,
                                           enemy.pos_milli_y,
                                           w.pos_milli_x, w.pos_milli_y),
                               w.hp, w.worker_id)))
        if enemy.objective == "camp":
            return ("", None)
        command = self.command_center
        if command is not None:
            return ("building", command)
        if self.buildings:
            return ("building", min(
                self.buildings.values(),
                key=lambda b: (chebyshev_cells(enemy.cell_idx, b.cell,
                                               width), b.instance_id)))
        return ("", None)

    def _update_enemy(self, enemy) -> None:
        if not enemy.alive:
            return
        entry = enemy.definition()
        if enemy.cooldown > 0:
            enemy.cooldown -= 1
        if enemy.type_id == "dragon_ceniza" \
                and self._dragon_step(enemy, entry):
            return
        if enemy.type_id == "vorath" and self._boss_slam_step(enemy):
            return
        speed = self._combat_speed(enemy, False)
        # Huida del trasgo con poca vida (salvo emboscada acorralada).
        if entry["flee_low_hp"] and enemy.hp * 100 \
                <= enemy.hp_max * FLEE_HP_PERCENT:
            enemy.ai_state = "flee"
            if enemy.cell_idx == enemy.anchor_cell:
                enemy.alive = False
                enemy.escaped = True
                self.events.append(("enemy_escaped", enemy.enemy_id,
                                    enemy.type_id))
                return
            if not enemy.path:
                if not self._combat_path_to(enemy, enemy.anchor_cell):
                    pass  # acorralado: sigue y pelea abajo
                else:
                    self._combat_move_step(enemy, speed)
                    return
            else:
                self._combat_move_step(enemy, speed)
                return
        kind, target = self._enemy_pick_target(enemy)
        if kind == "":
            # Campamento sin intrusos: patrulla con correa / retorno.
            if chebyshev_cells(enemy.cell_idx, enemy.anchor_cell,
                               self.world.width) > CAMP_LEASH_CELLS:
                enemy.ai_state = "return"
                self._chase_step(enemy, enemy.anchor_cell, speed,
                                 adjacent_ok=False)
                return
            enemy.ai_state = "patrol"
            enemy.wander_counter += 1
            if not enemy.path or enemy.wander_counter >= 100:
                enemy.wander_counter = 0
                candidates = []
                width, height = self.world.width, self.world.height
                ax, ay = enemy.anchor_cell % width, \
                    enemy.anchor_cell // width
                for y in range(max(0, ay - 3), min(height, ay + 4)):
                    for x in range(max(0, ax - 3), min(width, ax + 4)):
                        cell = y * width + x
                        if self._transitable(cell, "hostile"):
                            candidates.append(cell)
                if candidates:
                    goal = candidates[self.combat_rng.randbelow(
                        len(candidates))]
                    enemy.patrol_target_cell = goal
                    self._combat_path_to(enemy, goal)
            self._combat_move_step(enemy, speed)
            return
        enemy.target_kind = kind
        if kind in ("unit", "worker"):
            enemy.target_id = target.unit_id if kind == "unit" \
                else target.worker_id
            dist2 = dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                                target.pos_milli_x, target.pos_milli_y)
            if entry["min_range_milli"] > 0 and dist2 \
                    < entry["min_range_milli"] ** 2:
                enemy.ai_state = "chase"
                self._retreat_step(enemy, target, speed)
                return
            if dist2 <= entry["range_milli"] ** 2:
                enemy.ai_state = "attack"
                if enemy.cooldown == 0:
                    bonus = BEAST_CHARGE_BONUS if enemy.type_id == "bestia" \
                        and enemy.charge_counter >= BEAST_CHARGE_TICKS \
                        else 0
                    self._enemy_attack_person(enemy, entry, kind, target,
                                              bonus)
                    enemy.cooldown = self._enemy_cooldown(enemy, entry)
                    enemy.charge_counter = 0
                return
            # Fase 5: persona inalcanzable tras muralla/puerta: en
            # vez de atascarse, asedia el edificio bloqueante.
            if self._find_path(enemy.cell_idx, target.cell_idx, True,
                               "hostile")["cost"] < 0:
                blocker = self._blocking_building(enemy)
                if blocker is not None:
                    enemy.ai_state = "siege"
                    enemy.target_kind = "building"
                    enemy.target_id = blocker.instance_id
                    bx, by = cell_center_milli(blocker.cell,
                                               self.world.width)
                    if self._in_range(enemy, bx, by,
                                      entry["range_milli"]):
                        if enemy.cooldown == 0:
                            self._damage_building_combat(
                                blocker, entry["damage"],
                                entry["siege_bonus"])
                            enemy.cooldown = self._enemy_cooldown(
                                enemy, entry)
                            enemy.charge_counter = 0
                        return
                    self._chase_step(enemy, blocker.cell, speed)
                    return
            enemy.ai_state = "chase"
            self._chase_step(enemy, target.cell_idx, speed)
            return
        # Edificio: asedio.
        building = target
        enemy.target_id = building.instance_id
        bx, by = cell_center_milli(building.cell, self.world.width)
        if self._in_range(enemy, bx, by, entry["range_milli"]):
            enemy.ai_state = "siege"
            if enemy.cooldown == 0:
                bonus = BEAST_CHARGE_BONUS if enemy.type_id == "bestia" \
                    and enemy.charge_counter >= BEAST_CHARGE_TICKS else 0
                if entry["projectile_speed_milli"] > 0:
                    self._spawn_projectile(
                        "enemy", enemy.pos_milli_x, enemy.pos_milli_y,
                        "building", building.instance_id, bx, by,
                        entry["projectile_speed_milli"],
                        entry["damage"] + bonus + entry["siege_bonus"],
                        entry["damage_type"], 0, enemy.type_id)
                else:
                    self._damage_building_combat(
                        building, entry["damage"] + bonus,
                        entry["siege_bonus"])
                enemy.cooldown = self._enemy_cooldown(enemy, entry)
                enemy.charge_counter = 0
            return
        enemy.ai_state = "siege"
        # ¿Hay ruta hasta una adyacente del objetivo? Si no, la
        # muralla/edificio que bloquea con adyacente alcanzable más
        # barata pasa a ser el objetivo de asedio.
        result = self._find_path(enemy.cell_idx, building.cell, True, "hostile")
        if result["cost"] >= 0:
            enemy.repath_counter += 1
            if building.cell != enemy.last_target_cell \
                    or enemy.repath_counter >= REPATH_TICKS \
                    or not enemy.path:
                enemy.path = list(result["path"])
                enemy.last_target_cell = building.cell
                enemy.repath_counter = 0
            self._combat_move_step(enemy, speed)
            return
        blocker = self._blocking_building(enemy)
        if blocker is None:
            enemy.ai_state = "patrol"
            enemy.path = []
            return
        enemy.target_id = blocker.instance_id
        bx, by = cell_center_milli(blocker.cell, self.world.width)
        if self._in_range(enemy, bx, by, entry["range_milli"]):
            if enemy.cooldown == 0:
                self._damage_building_combat(
                    blocker, entry["damage"], entry["siege_bonus"])
                enemy.cooldown = self._enemy_cooldown(enemy, entry)
                enemy.charge_counter = 0
            return
        self._chase_step(enemy, blocker.cell, speed)

    def _enemy_cooldown(self, enemy, entry) -> int:
        cooldown = entry["cooldown_ticks"]
        if enemy.is_boss and enemy.boss_phase >= 3:
            cooldown //= 2
        return max(1, cooldown)

    def _enemy_attack_person(self, enemy, entry, kind, target,
                             bonus: int) -> None:
        raw = entry["damage"] + bonus
        # Furia de Vharok en fase 3 (espejo de settlement_sim.gd).
        if enemy.type_id == "dragon_ceniza" and enemy.boss_phase >= 3:
            raw += DRAGON_FURY_DAMAGE_BONUS
        if entry["projectile_speed_milli"] > 0:
            self._spawn_projectile(
                "enemy", enemy.pos_milli_x, enemy.pos_milli_y, kind,
                target.unit_id if kind == "unit" else target.worker_id,
                target.pos_milli_x, target.pos_milli_y,
                entry["projectile_speed_milli"], raw,
                entry["damage_type"], 0, enemy.type_id)
        elif kind == "unit":
            self._damage_unit(target, raw, entry["damage_type"],
                              enemy.type_id)
        else:
            self._damage_worker_combat(target, raw, enemy.type_id)

    def _retreat_step(self, enemy, target, speed: int) -> None:
        """Esqueleto: paso a la vecina transitable que más aleja del
        objetivo (orden N,E,S,O en empate)."""
        best_cell = -1
        best_dist2 = dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                                 target.pos_milli_x, target.pos_milli_y)
        for neighbor in adjacent4(enemy.cell_idx, self.world.width,
                                  self.world.height):
            if not self._transitable(neighbor, "hostile"):
                continue
            nx, ny = cell_center_milli(neighbor, self.world.width)
            d2 = dist2_milli(nx, ny, target.pos_milli_x,
                             target.pos_milli_y)
            if d2 > best_dist2:
                best_dist2 = d2
                best_cell = neighbor
        if best_cell >= 0:
            enemy.path = [best_cell]
            self._combat_move_step(enemy, speed)

    def _blocking_building(self, enemy):
        best = None
        best_key = None
        for building in self.buildings.values():
            result = self._find_path(enemy.cell_idx, building.cell, True, "hostile")
            if result["cost"] < 0:
                continue
            key = (result["cost"], building.instance_id)
            if best_key is None or key < best_key:
                best_key = key
                best = building
        return best

    # ------------------------------------------------ jefe
    def _boss_phase_check(self, boss) -> None:
        percent = boss.hp * 100 // boss.hp_max
        new_phase = 1
        if percent <= BOSS_PHASE3_PERCENT:
            new_phase = 3
        elif percent <= BOSS_PHASE2_PERCENT:
            new_phase = 2
        if new_phase <= boss.boss_phase:
            return
        boss.boss_phase = new_phase
        self.events.append(("boss_phase_changed", boss.type_id,
                            new_phase))
        composition = []
        if boss.type_id == "dragon_ceniza":
            if new_phase >= 2 and not boss.boss_called:
                boss.boss_called = True
                composition = list(DRAGON_CALL_PHASE2)
            if new_phase >= 3 and not boss.dragon_called_final:
                boss.dragon_called_final = True
                composition += list(DRAGON_CALL_PHASE3)
        elif new_phase >= 2 and not boss.boss_called:
            boss.boss_called = True
            composition = ["trasgo"] * BOSS_CALL_COUNT
        if not composition:
            return
        spawns = sorted(
            n for n in adjacent8(boss.cell_idx, self.world.width,
                                 self.world.height)
            if self._transitable(n, "hostile"))
        for i, type_id in enumerate(composition):
            cell = spawns[i] if i < len(spawns) else boss.cell_idx
            called = self._create_enemy(
                type_id, cell, "boss_call", anchor_cell=cell,
                wave_index=boss.wave_index)
            if self.active_wave_index > 0:
                self.wave_enemy_ids.append(called.enemy_id)

    def _boss_slam_step(self, boss) -> bool:
        """Golpe de área telegrafiado en furia (fase 3). True si el
        jefe está plantado telegrafiando/golpeando este tick."""
        if boss.boss_phase < 3:
            return False
        if boss.slam_telegraph_ticks > 0:
            boss.slam_telegraph_ticks -= 1
            if boss.slam_telegraph_ticks == 0:
                sx, sy = cell_center_milli(boss.slam_cell,
                                           self.world.width)
                for unit in self.exterior_units:
                    if dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
                                   sx, sy) <= BOSS_SLAM_RADIUS_MILLI ** 2:
                        self._damage_unit(unit, BOSS_SLAM_DAMAGE,
                                          "physical", "vorath")
                for worker in list(self.workers.values()):
                    if worker.alive and dist2_milli(
                            worker.pos_milli_x, worker.pos_milli_y, sx, sy) \
                            <= BOSS_SLAM_RADIUS_MILLI ** 2:
                        self._damage_worker_combat(
                            worker, BOSS_SLAM_DAMAGE, "vorath")
                self.impacts.append((self.tick_count, sx, sy, "slam"))
                self.events.append(("boss_slam", boss.slam_cell))
                boss.slam_counter = 0
            return True
        boss.slam_counter += 1
        if boss.slam_counter < BOSS_SLAM_PERIOD_TICKS:
            return False
        targets = [(u.cell_idx, u.pos_milli_x, u.pos_milli_y)
                   for u in self.exterior_units]
        targets += [(w.cell_idx, w.pos_milli_x, w.pos_milli_y)
                    for w in self.workers.values() if w.alive]
        near = [t for t in targets
                if chebyshev_cells(boss.cell_idx, t[0], self.world.width)
                <= boss.definition()["sight_cells"] + 2]
        if not near:
            boss.slam_counter = BOSS_SLAM_PERIOD_TICKS - 1
            return False
        nearest = min(near, key=lambda t: dist2_milli(
            boss.pos_milli_x, boss.pos_milli_y, t[1], t[2]))
        boss.slam_cell = nearest[0]
        boss.slam_telegraph_ticks = BOSS_SLAM_TELEGRAPH_TICKS
        self.events.append(("boss_slam_telegraphed", boss.slam_cell))
        return True


    # ------------------------------------------------ dragón (Fase 8)
    def _dragon_schedule_step(self):
        if self.dragon_spawned or self.dragon_defeated \
                or self.dragon_tick <= 0:
            return
        due = self.tick_count >= self.dragon_tick or (
            self.dragon_reveal_percent > 0
            and self.reveal_percent() >= self.dragon_reveal_percent)
        if not due:
            return
        candidates = self._spawn_candidates(12) \
            or self._spawn_candidates(6)
        if not candidates:
            return
        center = self.command_center.cell if self.command_center \
            else self.world.start_cell
        cell = max(candidates, key=lambda c: (
            chebyshev_cells(c, center, self.world.width), -c))
        self.dragon_spawned = True
        dragon = self._create_enemy("dragon_ceniza", cell, "dragon",
                                    anchor_cell=cell)
        dragon.dragon_flying = True
        self._note_hint("dragon_arrived")
        self.events.append(("dragon_arrived", cell))
        self.events.append(("dragon_flight_changed", True))

    def _dragon_step(self, enemy, entry):
        enemy.dragon_state_ticks += 1
        if enemy.breath_telegraph_ticks > 0:
            enemy.ai_state = "attack"
            enemy.breath_telegraph_ticks -= 1
            if enemy.breath_telegraph_ticks == 0:
                self._dragon_breath_impact(enemy)
            return True
        enemy.breath_counter += 1
        period = DRAGON_BREATH_FURY_PERIOD_TICKS \
            if enemy.boss_phase >= 3 else DRAGON_BREATH_PERIOD_TICKS
        if enemy.breath_counter >= period:
            target = self._dragon_breath_target(enemy, entry)
            if target >= 0:
                enemy.breath_counter = 0
                enemy.breath_cell = target
                enemy.breath_telegraph_ticks = \
                    DRAGON_BREATH_TELEGRAPH_TICKS
                enemy.ai_state = "attack"
                self._note_hint("dragon_breath")
                self.events.append(
                    ("dragon_breath_telegraphed", target))
                return True
        if enemy.dragon_flying:
            if enemy.dragon_state_ticks >= DRAGON_FLIGHT_TICKS:
                self._dragon_land(enemy)
                return True
            self._dragon_flight_move(enemy, entry)
            return True
        if enemy.dragon_state_ticks >= DRAGON_GROUNDED_TICKS:
            enemy.dragon_flying = True
            enemy.dragon_state_ticks = 0
            enemy.path = []
            self.events.append(("dragon_flight_changed", True))
            return True
        return False

    def _dragon_breath_target(self, enemy, entry):
        sight = entry["sight_cells"] + 2
        cells = [u.cell_idx for u in self.exterior_units]
        cells += [w.cell_idx for w in self.workers.values() if w.alive]
        if self.command_center:
            cells.append(self.command_center.cell)
        best_cell, best_score = -1, 0
        for cell in cells:
            if chebyshev_cells(enemy.cell_idx, cell,
                               self.world.width) > sight:
                continue
            cx, cy = cell_center_milli(cell, self.world.width)
            score = 2 * sum(
                1 for u in self.exterior_units
                if dist2_milli(u.pos_milli_x, u.pos_milli_y, cx, cy)
                <= DRAGON_BREATH_RADIUS_MILLI ** 2)
            score += sum(
                1 for w in self.workers.values() if w.alive
                and dist2_milli(w.pos_milli_x, w.pos_milli_y, cx, cy)
                <= DRAGON_BREATH_RADIUS_MILLI ** 2)
            if score > best_score:
                best_score, best_cell = score, cell
        return best_cell

    def _dragon_breath_impact(self, enemy):
        cell = enemy.breath_cell
        enemy.breath_cell = -1
        if cell < 0:
            return
        cx, cy = cell_center_milli(cell, self.world.width)
        radius2 = DRAGON_BREATH_RADIUS_MILLI ** 2
        for unit in self.exterior_units:
            if dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
                           cx, cy) <= radius2:
                self._damage_unit(unit, DRAGON_BREATH_DAMAGE,
                                  "magic", enemy.type_id)
        for worker in list(self.workers.values()):
            if worker.alive and dist2_milli(
                    worker.pos_milli_x, worker.pos_milli_y,
                    cx, cy) <= radius2:
                self._damage_worker_combat(
                    worker, DRAGON_BREATH_DAMAGE, enemy.type_id)
        for building in list(self.buildings.values()):
            bx, by = cell_center_milli(building.cell, self.world.width)
            if dist2_milli(bx, by, cx, cy) <= radius2:
                self._damage_building_combat(
                    building, DRAGON_BREATH_BUILDING_DAMAGE, 0)
        self.events.append(("dragon_breath", cell))
        self.impacts.append((self.tick_count, cx, cy, "dragon_breath"))

    def _dragon_flight_move(self, enemy, entry):
        center = self.command_center
        if center is None:
            return
        tx, ty = cell_center_milli(center.cell, self.world.width)
        enemy.ai_state = "siege"
        enemy.target_kind = "building"
        enemy.target_id = center.instance_id
        if dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                       tx, ty) <= entry["range_milli"] ** 2:
            if enemy.cooldown == 0:
                raw = entry["damage"] + entry["siege_bonus"]
                if enemy.boss_phase >= 3:
                    raw += DRAGON_FURY_DAMAGE_BONUS
                self._spawn_projectile(
                    "enemy", enemy.pos_milli_x, enemy.pos_milli_y,
                    "building", center.instance_id, tx, ty,
                    entry["projectile_speed_milli"], raw, "magic", 0,
                    enemy.type_id)
                enemy.cooldown = entry["cooldown_ticks"]
            return
        dx, dy = tx - enemy.pos_milli_x, ty - enemy.pos_milli_y
        dist = isqrt(dx * dx + dy * dy)
        if dist <= 0:
            return
        speed = entry["speed_milli"] * 7 // 4
        enemy.pos_milli_x += self._trunc_div(dx * speed, dist)
        enemy.pos_milli_y += self._trunc_div(dy * speed, dist)
        enemy.pos_milli_x = min(max(enemy.pos_milli_x, 500),
                                self.world.width * 1000 - 500)
        enemy.pos_milli_y = min(max(enemy.pos_milli_y, 500),
                                self.world.height * 1000 - 500)
        enemy.cell_idx = (enemy.pos_milli_y // 1000) * self.world.width \
            + enemy.pos_milli_x // 1000

    def _dragon_land(self, enemy):
        landing = enemy.cell_idx
        if not self._transitable(landing, "hostile"):
            landing = -1
            ox, oy = enemy.cell_idx % self.world.width, \
                enemy.cell_idx // self.world.width
            for radius in range(1, 5):
                for y in range(max(0, oy - radius),
                               min(self.world.height, oy + radius + 1)):
                    for x in range(max(0, ox - radius),
                                   min(self.world.width,
                                       ox + radius + 1)):
                        idx = y * self.world.width + x
                        if self._transitable(idx, "hostile"):
                            landing = idx
                            break
                    if landing >= 0:
                        break
                if landing >= 0:
                    break
        if landing < 0:
            enemy.dragon_state_ticks = 0
            return
        enemy.cell_idx = landing
        enemy.pos_milli_x, enemy.pos_milli_y = cell_center_milli(
            landing, self.world.width)
        enemy.path = []
        enemy.dragon_flying = False
        enemy.dragon_state_ticks = 0
        radius2 = DRAGON_LAND_RADIUS_MILLI ** 2
        for unit in self.exterior_units:
            if dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
                           enemy.pos_milli_x,
                           enemy.pos_milli_y) <= radius2:
                self._damage_unit(unit, DRAGON_LAND_DAMAGE,
                                  "physical", enemy.type_id)
        for worker in list(self.workers.values()):
            if worker.alive and dist2_milli(
                    worker.pos_milli_x, worker.pos_milli_y,
                    enemy.pos_milli_x, enemy.pos_milli_y) <= radius2:
                self._damage_worker_combat(
                    worker, DRAGON_LAND_DAMAGE, enemy.type_id)
        self.impacts.append((self.tick_count, enemy.pos_milli_x,
                             enemy.pos_milli_y, "dragon_land"))
        self.events.append(("dragon_flight_changed", False))

    # ------------------------------------------------ proyectiles
    @staticmethod
    def _trunc_div(a: int, b: int) -> int:
        quotient = abs(a) // abs(b)
        return quotient if (a < 0) == (b < 0) else -quotient

    def _projectile_target(self, projectile):
        if projectile.target_kind == "enemy":
            return self.enemies.get(projectile.target_id)
        if projectile.target_kind == "unit":
            return self.units.get(projectile.target_id)
        if projectile.target_kind == "worker":
            return self.workers.get(projectile.target_id)
        return self.buildings.get(projectile.target_id)

    def _update_projectiles(self) -> None:
        for projectile_id in sorted(self.projectiles):
            projectile = self.projectiles[projectile_id]
            if not projectile.alive:
                continue
            target = self._projectile_target(projectile)
            target_alive = target is not None and (
                target.alive if hasattr(target, "alive") else True)
            if target_alive:
                if projectile.target_kind == "building":
                    projectile.target_x, projectile.target_y = \
                        cell_center_milli(target.cell, self.world.width)
                else:
                    projectile.target_x = target.pos_milli_x
                    projectile.target_y = target.pos_milli_y
            dx = projectile.target_x - projectile.pos_milli_x
            dy = projectile.target_y - projectile.pos_milli_y
            dist = isqrt(dx * dx + dy * dy)
            if dist > projectile.speed_milli:
                projectile.pos_milli_x += self._trunc_div(
                    dx * projectile.speed_milli, dist)
                projectile.pos_milli_y += self._trunc_div(
                    dy * projectile.speed_milli, dist)
                continue
            projectile.pos_milli_x = projectile.target_x
            projectile.pos_milli_y = projectile.target_y
            projectile.alive = False
            projectile.impacted = True
            self.impacts.append((self.tick_count, projectile.pos_milli_x,
                                 projectile.pos_milli_y,
                                 projectile.source_type))
            if target_alive:
                if projectile.target_kind == "enemy":
                    self._damage_enemy(target, projectile.damage,
                                       projectile.damage_type,
                                       projectile.source_type,
                                       projectile.source_unit_id)
                elif projectile.target_kind == "unit":
                    self._damage_unit(target, projectile.damage,
                                      projectile.damage_type,
                                      projectile.source_type)
                elif projectile.target_kind == "worker":
                    self._damage_worker_combat(
                        target, projectile.damage,
                        projectile.source_type)
                elif projectile.target_kind == "building":
                    # El daño ya incluye bonus de asedio al disparar;
                    # aquí solo resta la armadura del edificio.
                    self._damage_building_combat(target,
                                                 projectile.damage, 0)
            if projectile.aoe_radius_milli > 0 \
                    and projectile.faction == "player":
                splash = max(1, projectile.damage // 2)
                for enemy in self.alive_enemies:
                    if enemy.enemy_id == projectile.target_id:
                        continue
                    if dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                                   projectile.pos_milli_x,
                                   projectile.pos_milli_y) \
                            <= projectile.aoe_radius_milli ** 2:
                        self._damage_enemy(enemy, splash,
                                           projectile.damage_type,
                                           projectile.source_type,
                                           projectile.source_unit_id)
        if len(self.impacts) > 64:
            self.impacts = self.impacts[-64:]

    # ------------------------------------------------ separación/estados
    def _separation_step(self) -> None:
        # Fase 7: posiciones en listas locales, mismo orden de pares
        # y mismos empujes (la secuencia exacta no cambia).
        combatants = self.exterior_units + self.alive_enemies
        xs = [c.pos_milli_x for c in combatants]
        ys = [c.pos_milli_y for c in combatants]
        limit = SEPARATION_MILLI ** 2
        push = SEPARATION_PUSH_MILLI
        for i in range(len(combatants)):
            a = combatants[i]
            for j in range(i + 1, len(combatants)):
                dx = xs[j] - xs[i]
                if dx >= SEPARATION_MILLI or dx <= -SEPARATION_MILLI:
                    continue
                dy = ys[j] - ys[i]
                if dx * dx + dy * dy >= limit:
                    continue
                b = combatants[j]
                if abs(dx) >= abs(dy):
                    sign = 1 if dx >= 0 else -1
                    self._push_combatant(a, -sign * push, 0)
                    self._push_combatant(b, sign * push, 0)
                else:
                    sign = 1 if dy >= 0 else -1
                    self._push_combatant(a, 0, -sign * push)
                    self._push_combatant(b, 0, sign * push)
                xs[i], ys[i] = a.pos_milli_x, a.pos_milli_y
                xs[j], ys[j] = b.pos_milli_x, b.pos_milli_y

    def _push_combatant(self, entity, dx: int, dy: int) -> None:
        new_x = entity.pos_milli_x + dx
        new_y = entity.pos_milli_y + dy
        if new_x < 0 or new_y < 0:
            return
        cell = (new_y // 1000) * self.world.width + new_x // 1000
        if cell != entity.cell_idx and not self._transitable(
                cell, "player" if isinstance(entity, MilitaryUnit)
                else "hostile"):
            return
        entity.pos_milli_x = new_x
        entity.pos_milli_y = new_y
        entity.cell_idx = cell

    def _status_effects_step(self) -> None:
        persons = [(u, "unit") for u in self.exterior_units] \
            + [(w, "worker") for w in self.workers.values() if w.alive]
        for person, kind in persons:
            if person.slow_ticks > 0:
                person.slow_ticks -= 1
            if person.poison_ticks > 0:
                person.poison_ticks -= 1
                person.poison_counter += 1
                if person.poison_counter >= SPIDER_POISON_PERIOD_TICKS:
                    person.poison_counter = 0
                    if self.has_relic("frasco_antiveneno"):
                        pass
                    elif kind == "unit":
                        self._damage_unit(person, SPIDER_POISON_DAMAGE,
                                          "physical", "poison")
                    else:
                        self._damage_worker(person,
                                            SPIDER_POISON_DAMAGE)

    # ------------------------------------------------ oleadas/campamentos
    def _spawn_candidates(self, min_distance: int):
        """Celdas de aparición de oleada/campamento/dragón.

        Fase 9 (QA playthrough): solo celdas con camino hostil hasta
        el centro. Antes bastaba "transitable y lejos": un orco de
        oleada 5 nació en una bolsa revelada rodeada de banderas y
        agua, inalcanzable para el ejército y sin poder llegar al
        centro; con el tablero ya ganado las banderas no se pueden
        revelar, así que la oleada no podía limpiarse nunca
        (soft-lock medido, semilla libre 20261223).
        """
        center = self.command_center.cell if self.command_center \
            else self.world.start_cell
        width, height = self.world.width, self.world.height
        reachable = {center}
        queue = [center]
        while queue:
            idx = queue.pop()
            for neighbor in adjacent4(idx, width, height):
                if neighbor not in reachable and \
                        self._transitable(neighbor, "hostile"):
                    reachable.add(neighbor)
                    queue.append(neighbor)
        return [idx for idx in range(width * height)
                if idx in reachable
                and chebyshev_cells(idx, center, width)
                >= min_distance
                and self._transitable(idx, "hostile")]

    def _wave_schedule_step(self) -> None:
        if self.active_wave_index > 0:
            return
        warning_ticks = WAVE_WARNING_TICKS + (
            300 if self.has_relic("campana_de_vigia") else 0)
        if not self.wave_warning_announced and self.tick_count \
                >= self.next_wave_tick - warning_ticks:
            self.wave_warning_announced = True
            self.events.append(("wave_warning", self.next_wave_index,
                                self.next_wave_tick - self.tick_count))
        if self.tick_count < self.next_wave_tick:
            return
        candidates = self._spawn_candidates(WAVE_MIN_CAMP_DISTANCE)
        if not candidates:
            self.next_wave_tick = self.tick_count + WAVE_RETRY_TICKS
            self.events.append(("wave_delayed", self.next_wave_index))
            return
        wave_index = self.next_wave_index
        composition = wave_composition(wave_index,
                                       self.wave_difficulty_percent)
        self.wave_enemy_ids = []
        for type_id in composition:
            cell = candidates[self.combat_rng.randbelow(len(candidates))]
            enemy = self._create_enemy(type_id, cell, "wave",
                                       anchor_cell=cell,
                                       wave_index=wave_index)
            self.wave_enemy_ids.append(enemy.enemy_id)
        self.active_wave_index = wave_index
        self.wave_warning_announced = False
        self.next_wave_tick = self.tick_count + self.wave_interval_ticks
        self.events.append(("wave_started", wave_index,
                            len(composition)))

    def _wave_cleared_step(self) -> None:
        if self.active_wave_index <= 0:
            return
        for enemy_id in self.wave_enemy_ids:
            enemy = self.enemies.get(enemy_id)
            if enemy is not None and enemy.alive:
                return
        wave_index = self.active_wave_index
        self.active_wave_index = 0
        self.next_wave_index = wave_index + 1
        self.wave_enemy_ids = []
        self.bank.add(ResourceType.GOLD, self._gold_loot_amount(
            WAVE_CLEAR_GOLD_BASE
            + WAVE_CLEAR_GOLD_PER_WAVE * wave_index))
        warning_ticks = WAVE_WARNING_TICKS + (
            300 if self.has_relic("campana_de_vigia") else 0)
        self.next_wave_tick = max(
            self.next_wave_tick,
            self.tick_count + warning_ticks + 1)
        self.waves_cleared_count += 1
        self._note_tutorial("wave_cleared")
        self._add_renown(RENOWN_WAVE_PER_INDEX * wave_index)
        self.events.append(("wave_cleared", wave_index))
        self._queue_draft("wave")
        self._check_objectives()

    def _camp_schedule_step(self) -> None:
        if self.tick_count < self.next_camp_tick:
            return
        if any(not camp.cleared for camp in self.camps.values()):
            self.next_camp_tick = self.tick_count + WAVE_RETRY_TICKS
            return
        candidates = self._spawn_candidates(CAMP_MIN_CAMP_DISTANCE)
        if not candidates:
            self.next_camp_tick = self.tick_count + WAVE_RETRY_TICKS
            return
        cell = candidates[self.combat_rng.randbelow(len(candidates))]
        self.camps_spawned += 1
        composition = camp_composition(self.camps_spawned)
        spawns = [cell] + sorted(
            n for n in adjacent8(cell, self.world.width,
                                 self.world.height)
            if self._transitable(n, "hostile"))
        camp_id = self._next_camp_id
        self._next_camp_id += 1
        guard_ids = []
        for i, type_id in enumerate(composition):
            spawn_cell = spawns[i] if i < len(spawns) else cell
            guard = self._create_enemy(type_id, spawn_cell, "camp",
                                       anchor_cell=cell, camp_id=camp_id)
            guard_ids.append(guard.enemy_id)
        self.camps[camp_id] = EnemyCamp(camp_id, cell, guard_ids)
        self.next_camp_tick = self.tick_count + self.camp_interval_ticks
        self.events.append(("camp_spawned", camp_id, cell,
                            len(composition)))

    def _camp_cleared_step(self) -> None:
        for camp in list(self.camps.values()):
            if camp.cleared:
                continue
            if any(self.enemies.get(gid) is not None
                   and self.enemies[gid].alive
                   for gid in camp.guard_ids):
                continue
            camp.cleared = True
            self._add_loot(CAMP_REWARD, gold_bonus=True)
            self.camps_cleared_count += 1
            self._add_renown(RENOWN_CAMP)
            self.events.append(("camp_cleared", camp.camp_id))
            self._queue_draft("camp")
            self._check_objectives()

    # ------------------------------------------------ Fase 5: mazmorras
    def _place_dungeon_entrances(self) -> None:
        """Entradas deterministas por semilla: 3/5/8 según área.
        Candidatas seguras (sin peligro), sin recurso, no bloqueadas
        ni agua, lejos del inicio y separadas entre sí; relajación
        determinista por etapas si faltan candidatas:
        (distancia_inicio, separación) = (8,8),(6,6),(4,4),(3,2),
        (2,1),(0,1). Si ni así hay suficientes (mapa diminuto), se
        colocan las que haya. Tipo por bioma y nivel por distancia/
        bioma (progression_reference)."""
        width, height = self.world.width, self.world.height
        count = self.dungeon_count_override \
            if self.dungeon_count_override >= 0 \
            else dungeon_count_for_area(width * height)
        candidates = [
            idx for idx in range(width * height)
            if idx != self.world.start_cell
            and not self.world.blocked[idx]
            and self.world.biomes[idx] != Biome.WATER
            and self.world.resources[idx] == ResourceType.NONE
            and not self.grid.is_danger(idx)
            and self.grid.states[idx] != TileState.BLOCKED]
        rng = SeededRng(self.world.seed ^ DUNGEON_RNG_SEED_XOR)
        rng.shuffle(candidates)
        placed = []
        for min_distance, separation in ((8, 8), (6, 6), (4, 4),
                                         (3, 2), (2, 1), (0, 1)):
            for cell in candidates:
                if len(placed) >= count:
                    break
                if cell in placed:
                    continue
                distance = chebyshev_cells(cell, self.world.start_cell,
                                           width)
                if distance < min_distance:
                    continue
                if any(chebyshev_cells(cell, other, width) < separation
                       for other in placed):
                    continue
                placed.append(cell)
            if len(placed) >= count:
                break
        for i, cell in enumerate(placed):
            dungeon_id = i + 1
            biome = self.world.biomes[cell]
            distance = chebyshev_cells(cell, self.world.start_cell,
                                       width)
            seed = (self.world.seed
                    ^ (DUNGEON_RNG_SEED_XOR
                       + dungeon_id * 0x9E3779B9)) & 0xFFFFFFFF
            self.dungeons[dungeon_id] = DungeonEntrance(
                dungeon_id, cell, dungeon_type_for_biome(biome),
                dungeon_level_for(distance, biome), seed)

    def get_dungeon(self, dungeon_id: int):
        return self.dungeons.get(dungeon_id)

    @property
    def active_dungeon(self):
        if self.active_expedition is None:
            return None
        return self.dungeons.get(self.active_expedition.dungeon_id)

    def dungeon_info(self, dungeon_id: int):
        """Info de presentación de una entrada: tipo, nombre y
        peligro (nivel) solo son visibles si la casilla está
        descubierta; en caso contrario van a None."""
        dungeon = self.dungeons.get(dungeon_id)
        if dungeon is None:
            return None
        discovered = self.registry.is_discovered(dungeon.cell)
        entry = DUNGEON_CATALOG[dungeon.dungeon_type]
        return {
            "dungeon_id": dungeon.dungeon_id,
            "cell": dungeon.cell,
            "discovered": discovered,
            "dungeon_type": dungeon.dungeon_type if discovered else None,
            "name": entry["name"] if discovered else None,
            "danger_level": dungeon.level if discovered else None,
            "cleared": dungeon.cleared,
        }

    def dungeons_info(self) -> list:
        return [self.dungeon_info(dungeon_id)
                for dungeon_id in sorted(self.dungeons)]

    # ------------------------------------------------ Fase 5: modificadores
    def _modifier(self, kind: str) -> int:
        """Suma de modificadores temporales activos de un tipo, con
        el tope de apilado de MODIFIER_CAPS."""
        total = sum(m["magnitude"] for m in self.active_modifiers
                    if m["kind"] == kind
                    and m["expires_tick"] > self.tick_count)
        return min(total, MODIFIER_CAPS.get(kind, total))

    def _prune_modifiers(self) -> None:
        self.active_modifiers = [
            m for m in self.active_modifiers
            if m["expires_tick"] > self.tick_count]

    def has_relic(self, relic_id: str) -> bool:
        return relic_id in self.relics_owned

    def _unit_bonus_damage(self, unit) -> int:
        """Bonus de daño de reliquia+cartas (tope +10) + nivel."""
        relic = 3 if self.has_relic("filo_de_ceniza") else 0
        return min(10, relic + self._modifier("unit_damage")) \
            + unit_damage_bonus(unit.level)

    def _unit_armor_total(self, unit) -> int:
        relic = 2 if self.has_relic("escudo_del_umbral") else 0
        return unit.definition()["armor"] + unit_armor_bonus(unit.level) \
            + min(6, relic + self._modifier("unit_armor"))

    def _unit_raw_damage(self, unit, entry, bonus: int = 0) -> int:
        raw = entry["damage"] + bonus + self._unit_bonus_damage(unit)
        if self.military_starving:
            raw = max(1, raw // 2)
        return raw

    def _gold_loot_amount(self, amount: int) -> int:
        if self.has_relic("moneda_del_cuervo"):
            return amount + (amount + 1) // 2
        return amount

    def _add_loot(self, loot: dict, gold_bonus: bool = False,
                  dungeon_bonus: bool = False) -> None:
        """Botín al banco en orden de recurso, con clamp de
        capacidad. dungeon_bonus aplica el Ojo del Explorador a todo
        el botín de mazmorra; gold_bonus aplica la Moneda del Cuervo
        al oro (después del bonus de mazmorra)."""
        for resource in sorted(loot, key=int):
            amount = loot[resource]
            if dungeon_bonus and self.has_relic("ojo_del_explorador"):
                amount = amount + (amount + 1) // 2
            if gold_bonus and int(resource) == int(ResourceType.GOLD):
                amount = self._gold_loot_amount(amount)
            self.bank.add(resource, amount)

    # ------------------------------------------------ Fase 5: reliquias
    def grant_relic(self, relic_id: str):
        """Concede una reliquia concreta. En juego normal solo lo
        llaman el guardián de mazmorra y Vorath vía
        _grant_next_relic; expuesto como API de prueba documentada
        (como spawn_unit). Sin duplicados."""
        if relic_id not in RELIC_CATALOG:
            return (False, "unknown_relic")
        if relic_id in self.relics_owned:
            return (False, "duplicate_relic")
        self.relics_owned.append(relic_id)
        if relic_id == "corazon_de_piedra":
            self._recalc_derived()
        self.events.append(("relic_acquired", relic_id))
        self._note_hint("first_relic")
        self._check_objectives()
        return (True, "ok")

    def _grant_next_relic(self, source: str) -> None:
        """Siguiente reliquia no poseída en el orden determinista por
        semilla. Si se agotaron las 8, recompensa sustituta exacta:
        60 de oro y 5 cristales."""
        for relic_id in self.relic_order:
            if relic_id not in self.relics_owned:
                self.grant_relic(relic_id)
                return
        for resource in sorted(RELIC_EXHAUSTED_REWARD, key=int):
            self.bank.add(resource, RELIC_EXHAUSTED_REWARD[resource])
        self.events.append(("relic_exhausted_reward",
                            RELIC_EXHAUSTED_REWARD[ResourceType.GOLD],
                            RELIC_EXHAUSTED_REWARD[ResourceType.CRYSTAL]))

    # ------------------------------------------------ Fase 5: progresión
    def _add_renown(self, amount: int) -> None:
        old_level = self.kingdom_level
        self.renown += amount
        if self.kingdom_level > old_level:
            self.events.append(("kingdom_level_up", self.kingdom_level))

    def _objective_progress(self, metric: str) -> int:
        if metric == "waves":
            return self.waves_cleared_count
        if metric == "camps":
            return self.camps_cleared_count
        if metric == "dungeons":
            return self.dungeons_cleared_count
        if metric == "relics":
            return len(self.relics_owned)
        if metric == "boss":
            return 1 if self.boss_defeated else 0
        return 0

    def objectives_state(self) -> list:
        """Objetivos con progreso para presentación."""
        result = []
        for objective_id in OBJECTIVE_ORDER:
            entry = OBJECTIVE_CATALOG[objective_id]
            result.append({
                "id": objective_id, "name": entry["name"],
                "description": entry["description"],
                "progress": min(self._objective_progress(
                    entry["metric"]), entry["target"]),
                "target": entry["target"],
                "completed": objective_id in self.completed_objectives,
                "renown": entry["renown"],
                "reward": dict(entry["reward"]),
                "draft": entry["draft"],
            })
        return result

    def _check_objectives(self) -> None:
        for objective_id in OBJECTIVE_ORDER:
            if objective_id in self.completed_objectives:
                continue
            entry = OBJECTIVE_CATALOG[objective_id]
            if self._objective_progress(entry["metric"]) \
                    < entry["target"]:
                continue
            self.completed_objectives.add(objective_id)
            self._add_renown(entry["renown"])
            for resource in sorted(entry["reward"], key=int):
                self.bank.add(resource, entry["reward"][resource])
            self.events.append(("objective_completed", objective_id))
            if entry["draft"]:
                self._queue_draft("objective:" + objective_id)

    # ------------------------------------------------ Fase 5: experiencia
    def _award_xp(self, unit, amount: int) -> None:
        if not unit.alive or amount <= 0:
            return
        unit.xp += amount
        new_level = unit_level_for_xp(unit.xp)
        while unit.level < new_level:
            unit.level += 1
            base_hp = unit.definition()["hp"]
            new_hp_max = base_hp + unit_hp_bonus(base_hp, unit.level)
            unit.hp += new_hp_max - unit.hp_max
            unit.hp_max = new_hp_max
            self.events.append(("unit_level_up", unit.unit_id,
                                unit.level))

    def _award_kill_xp_main(self, enemy, killer_unit_id: int) -> None:
        """XP de muerte en el mapa principal: asesino completo,
        asistencias vivas exteriores en Chebyshev <=5 la mitad."""
        amount = XP_BY_ENEMY.get(enemy.type_id, 10)
        for unit in self.exterior_units:
            if unit.unit_id == killer_unit_id:
                self._award_xp(unit, amount)
            elif chebyshev_cells(unit.cell_idx, enemy.cell_idx,
                                 self.world.width) <= XP_ASSIST_RADIUS:
                self._award_xp(unit, amount // 2)

    # ------------------------------------------------ Fase 5: cartas
    def _queue_draft(self, source: str) -> None:
        """Draft 1 de 3; si ya hay uno activo, la fuente se encola."""
        if self.active_draft is None and not self.draft_queue:
            self._start_draft(source)
        else:
            self.draft_queue.append(source)

    def _reshuffle_discard(self) -> None:
        if self.discard_pile:
            self.deck.extend(self.discard_pile)
            self.discard_pile = []
            self.card_rng.shuffle(self.deck)

    def _start_draft(self, source: str) -> None:
        if len(self.deck) < CARD_DRAFT_OPTIONS:
            self._reshuffle_discard()
        options = [self.deck.pop()
                   for _i in range(min(CARD_DRAFT_OPTIONS,
                                       len(self.deck)))]
        self.active_draft = {"source": source, "options": options}
        self.events.append(("draft_started", source, tuple(options)))

    def choose_card(self, card_id: str, discard_card_id=None):
        """Elige 1 de 3 del draft activo. Con la mano llena exige
        discard_card_id de la mano (descarte opcional también sin
        mano llena). Las no elegidas van al descarte."""
        if self.active_draft is None:
            return (False, "no_draft")
        if card_id not in self.active_draft["options"]:
            return (False, "not_in_draft")
        if discard_card_id is not None:
            if discard_card_id not in self.hand:
                return (False, "discard_not_in_hand")
        elif len(self.hand) >= CARD_HAND_LIMIT:
            return (False, "hand_full")
        if discard_card_id is not None:
            self.hand.remove(discard_card_id)
            self.discard_pile.append(discard_card_id)
            self.events.append(("card_discarded", discard_card_id))
        source = self.active_draft["source"]
        for option in self.active_draft["options"]:
            if option != card_id:
                self.discard_pile.append(option)
        self.hand.append(card_id)
        self.active_draft = None
        self.events.append(("card_chosen", card_id, source))
        if self.draft_queue:
            self._start_draft(self.draft_queue.pop(0))
        return (True, "ok")

    def _draw_one(self) -> bool:
        if len(self.hand) >= CARD_HAND_LIMIT:
            return False
        if not self.deck:
            self._reshuffle_discard()
        if not self.deck:
            return False
        card_id = self.deck.pop()
        self.hand.append(card_id)
        self.events.append(("card_drawn", card_id))
        return True

    def draw_card(self):
        if len(self.hand) >= CARD_HAND_LIMIT:
            return (False, "hand_full")
        if not self.deck and not self.discard_pile:
            return (False, "deck_empty")
        self._draw_one()
        return (True, "ok")

    def discard_card(self, card_id: str):
        """Descarta una carta de la mano y roba una de reemplazo."""
        if card_id not in self.hand:
            return (False, "not_in_hand")
        self.hand.remove(card_id)
        self.discard_pile.append(card_id)
        self.events.append(("card_discarded", card_id))
        self._draw_one()
        return (True, "ok")

    def _card_reveal_cells(self, target_cell: int, radius: int) -> list:
        width, height = self.world.width, self.world.height
        cx, cy = target_cell % width, target_cell // width
        cells = []
        for y in range(max(0, cy - radius), min(height, cy + radius + 1)):
            for x in range(max(0, cx - radius),
                           min(width, cx + radius + 1)):
                idx = y * width + x
                if self.grid.states[idx] == TileState.HIDDEN \
                        and not self.grid.is_danger(idx):
                    cells.append(idx)
        return sorted(cells)

    def play_card(self, card_id: str, target_cell: int = -1):
        """Juega una carta de la mano. Orden de motivos:
        unknown_card, not_in_hand, game_over, invalid_target,
        out_of_bounds, no_safe_cells/no_valid_target (momento y
        objetivo), cannot_afford. Al jugarla va al descarte y se
        roba una de reemplazo."""
        entry = CARD_CATALOG.get(card_id)
        if entry is None:
            return (False, "unknown_card")
        if card_id not in self.hand:
            return (False, "not_in_hand")
        if self.settlement_defeated:
            return (False, "game_over")
        if entry["target"] == "cell":
            if target_cell < 0:
                return (False, "invalid_target")
            if target_cell >= self.world.width * self.world.height:
                return (False, "out_of_bounds")
        reveal_cells = []
        if entry["reveal_radius"] > 0:
            reveal_cells = self._card_reveal_cells(
                target_cell, entry["reveal_radius"])
            if not reveal_cells and entry["damage_amount"] == 0:
                return (False, "no_safe_cells")
        damage_targets = []
        if entry["damage_scope"] == "discovered":
            damage_targets = [
                e for e in self.alive_enemies
                if self.registry.is_discovered(e.cell_idx)]
            if not damage_targets:
                return (False, "no_valid_target")
        elif entry["damage_scope"] == "target_radius":
            damage_targets = [
                e for e in self.alive_enemies
                if self.registry.is_discovered(e.cell_idx)
                and chebyshev_cells(e.cell_idx, target_cell,
                                    self.world.width)
                <= entry["damage_radius"]]
            if not damage_targets and not reveal_cells:
                return (False, "no_valid_target")
        if entry["heal_units"] > 0 and not entry["modifiers"] \
                and entry["repair_buildings"] == 0:
            if not any(u.hp < u.hp_max for u in self.alive_units):
                return (False, "no_valid_target")
        if entry["repair_buildings"] > 0 and entry["heal_units"] == 0 \
                and not entry["modifiers"]:
            if not any(b.is_built and b.hp < b.hp_max
                       for b in self.buildings.values()):
                return (False, "no_valid_target")
        if not self.bank.spend(entry["cost"]):
            return (False, "cannot_afford")
        self.hand.remove(card_id)
        self.discard_pile.append(card_id)
        for resource in sorted(entry["gain"], key=int):
            self.bank.add(resource, entry["gain"][resource])
        if entry["heal_units"] > 0:
            for unit in self.alive_units:
                unit.hp = min(unit.hp_max,
                              unit.hp + entry["heal_units"])
        if entry["repair_buildings"] > 0:
            for building in self.buildings.values():
                if building.is_built:
                    building.hp = min(
                        building.hp_max,
                        building.hp + entry["repair_buildings"])
        if reveal_cells:
            for idx in reveal_cells:
                if self.grid.states[idx] != TileState.HIDDEN \
                        or self.grid.is_danger(idx):
                    continue
                newly = self.game.reveal(idx)
                if newly:
                    self._register_revealed_restoring_occupied(newly)
        for enemy in damage_targets:
            if enemy.alive:
                self._damage_enemy(enemy, entry["damage_amount"],
                                   entry["damage_type"], card_id, -1)
        for kind, magnitude in entry["modifiers"]:
            self.active_modifiers.append({
                "card_id": card_id, "kind": kind,
                "magnitude": magnitude,
                "expires_tick": self.tick_count
                + entry["duration_ticks"]})
        self.cards_played_count += 1
        self._note_tutorial("card_played")
        self.events.append(("card_played", card_id, target_cell))
        self._draw_one()
        return (True, "ok")

    # ------------------------------------------------ Fase 5: expedición
    def order_enter_dungeon(self, dungeon_id: int, unit_ids):
        """Entra en una mazmorra con hasta 6 unidades vivas a radio
        Chebyshev <=2 de la entrada. Una sola expedición activa.
        Motivos: unknown_dungeon, expedition_active,
        dungeon_not_discovered, no_units, too_many_units,
        duplicate_unit, unknown_unit, unit_too_far."""
        dungeon = self.dungeons.get(dungeon_id)
        if dungeon is None:
            return (False, "unknown_dungeon")
        if self.active_expedition is not None:
            return (False, "expedition_active")
        if not self.registry.is_discovered(dungeon.cell):
            return (False, "dungeon_not_discovered")
        unit_ids = list(unit_ids)
        if not unit_ids:
            return (False, "no_units")
        if len(unit_ids) > EXPEDITION_MAX_UNITS:
            return (False, "too_many_units")
        if len(set(unit_ids)) != len(unit_ids):
            return (False, "duplicate_unit")
        units = []
        for unit_id in unit_ids:
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive or unit.in_dungeon:
                return (False, "unknown_unit")
            units.append(unit)
        for unit in units:
            if chebyshev_cells(unit.cell_idx, dungeon.cell,
                               self.world.width) \
                    > EXPEDITION_ENTER_RADIUS:
                return (False, "unit_too_far")
        interior = dungeon.ensure_interior()
        expedition = Expedition(dungeon_id, sorted(unit_ids))
        expedition.exited_count = 0
        candidates = []
        ex, ey = interior.coords(interior.entrance_cell)
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                x, y = ex + dx, ey + dy
                if 0 <= x < interior.width and 0 <= y < interior.height:
                    cell = interior.index(x, y)
                    if interior.is_floor(cell):
                        candidates.append(
                            (max(abs(dx), abs(dy)), dy, dx, cell))
        candidates.sort()
        cells = [c[3] for c in candidates]
        for i, unit_id in enumerate(sorted(unit_ids)):
            cell = cells[i] if i < len(cells) \
                else interior.entrance_cell
            expedition.unit_states[unit_id] = DungeonUnitState(
                unit_id, cell, interior.width)
            unit = self.units[unit_id]
            unit.in_dungeon = True
            unit.order = "idle"
            unit.state = "idle"
            unit.path = []
            unit.target_enemy_id = -1
        self.active_expedition = expedition
        self._dungeon_update_visibility()
        self.dungeons_entered_count += 1
        self._note_tutorial("dungeon_entered")
        self.events.append(("dungeon_entered", dungeon_id,
                            tuple(sorted(unit_ids))))
        return (True, "ok")

    def _valid_dungeon_units(self, unit_ids):
        expedition = self.active_expedition
        if expedition is None:
            return None, (False, "no_expedition")
        unit_ids = list(unit_ids)
        if not unit_ids:
            return None, (False, "no_units")
        units = []
        for unit_id in unit_ids:
            unit = self.units.get(unit_id)
            if unit_id not in expedition.unit_states \
                    or unit is None or not unit.alive:
                return None, (False, "unknown_unit")
            units.append(unit)
        return units, (True, "ok")

    def _dungeon_path(self, interior, start: int, goal: int,
                      goal_adjacent_ok: bool = False) -> list:
        """A* uniforme sobre suelo interior; [] sin ruta o ya allí,
        None si no hay ruta (distinto de estar en el destino)."""
        width, height = interior.width, interior.height
        if interior.is_floor(goal):
            goals = {goal}
        elif goal_adjacent_ok:
            goals = set()
            gx, gy = goal % width, goal // width
            for nx, ny in ((gx, gy - 1), (gx + 1, gy), (gx, gy + 1),
                           (gx - 1, gy)):
                if 0 <= nx < width and 0 <= ny < height \
                        and interior.is_floor(ny * width + nx):
                    goals.add(ny * width + nx)
            if start in goals or start == goal:
                return []
            if not goals:
                return None
        elif start == goal:
            return []
        else:
            return None
        if start in goals:
            return []
        best_g = {start: 0}
        parent = {start: -1}
        heap = [(0, 0, start, 0)]
        found = -1
        while heap:
            _f, _h, idx, g = heapq.heappop(heap)
            if g > best_g.get(idx, -1):
                continue
            if idx in goals:
                found = idx
                break
            x, y = idx % width, idx // width
            for nx, ny in ((x, y - 1), (x + 1, y), (x, y + 1),
                           (x - 1, y)):
                if not (0 <= nx < width and 0 <= ny < height):
                    continue
                neighbor = ny * width + nx
                if not interior.is_floor(neighbor):
                    continue
                new_g = g + 10
                if neighbor not in best_g or new_g < best_g[neighbor]:
                    best_g[neighbor] = new_g
                    parent[neighbor] = idx
                    h = min(abs(nx - (goal % width))
                            + abs(ny - (goal // width)), 999) * 10
                    heapq.heappush(heap, (new_g + h, h, neighbor, new_g))
        if found < 0:
            return None
        path = []
        cursor = found
        while cursor != start:
            path.append(cursor)
            cursor = parent[cursor]
        path.reverse()
        return path

    def order_dungeon_move(self, unit_ids, cell: int):
        units, result = self._valid_dungeon_units(unit_ids)
        if units is None:
            return result
        interior = self.active_dungeon.ensure_interior()
        if not isinstance(cell, int) or cell < 0 \
                or cell >= interior.width * interior.height:
            return (False, "out_of_bounds")
        if not interior.is_floor(cell):
            return (False, "not_floor")
        expedition = self.active_expedition
        paths = []
        for unit in units:
            state = expedition.unit_states[unit.unit_id]
            path = self._dungeon_path(interior, state.cell_idx, cell)
            if path is None:
                return (False, "no_path")
            paths.append(path)
        for unit, path in zip(units, paths):
            state = expedition.unit_states[unit.unit_id]
            state.order = "move"
            state.dest_cell = cell
            state.target_enemy_id = -1
            state.path = list(path)
            state.state = "moving" if path else "idle"
        return (True, "ok")

    def order_dungeon_attack(self, unit_ids, enemy_id: int):
        units, result = self._valid_dungeon_units(unit_ids)
        if units is None:
            return result
        interior = self.active_dungeon.ensure_interior()
        enemy = interior.enemies.get(enemy_id)
        if enemy is None:
            return (False, "unknown_enemy")
        if not enemy.alive:
            return (False, "enemy_dead")
        for unit in units:
            state = self.active_expedition.unit_states[unit.unit_id]
            state.order = "attack"
            state.target_enemy_id = enemy_id
            state.path = []
            state.last_target_cell = -1
            state.repath_counter = 0
            state.state = "chasing"
        return (True, "ok")

    def order_dungeon_hold(self, unit_ids):
        units, result = self._valid_dungeon_units(unit_ids)
        if units is None:
            return result
        for unit in units:
            state = self.active_expedition.unit_states[unit.unit_id]
            state.order = "hold"
            state.dest_cell = state.cell_idx
            state.target_enemy_id = -1
            state.path = []
            state.state = "holding"
        return (True, "ok")

    def order_dungeon_retreat(self, unit_ids):
        """Retirada: cada unidad va a la entrada interior y sale
        automáticamente al llegar (conservando el botín)."""
        units, result = self._valid_dungeon_units(unit_ids)
        if units is None:
            return result
        interior = self.active_dungeon.ensure_interior()
        paths = []
        for unit in units:
            state = self.active_expedition.unit_states[unit.unit_id]
            path = self._dungeon_path(interior, state.cell_idx,
                                      interior.entrance_cell)
            if path is None:
                return (False, "no_path")
            paths.append(path)
        for unit, path in zip(units, paths):
            state = self.active_expedition.unit_states[unit.unit_id]
            state.order = "retreat"
            state.dest_cell = interior.entrance_cell
            state.target_enemy_id = -1
            state.path = list(path)
            state.state = "moving"
        self._dungeon_check_exits()
        return (True, "ok")

    def order_dungeon_exit(self, unit_ids):
        """Salida inmediata: solo desde la casilla de entrada."""
        units, result = self._valid_dungeon_units(unit_ids)
        if units is None:
            return result
        interior = self.active_dungeon.ensure_interior()
        for unit in units:
            state = self.active_expedition.unit_states[unit.unit_id]
            if state.cell_idx != interior.entrance_cell:
                return (False, "not_at_entrance")
        for unit in list(units):
            self._exit_dungeon_unit(unit)
        self._dungeon_check_end()
        return (True, "ok")

    def _exit_dungeon_unit(self, unit) -> None:
        expedition = self.active_expedition
        dungeon = self.active_dungeon
        unit.in_dungeon = False
        unit.cell_idx = dungeon.cell
        unit.pos_milli_x, unit.pos_milli_y = cell_center_milli(
            dungeon.cell, self.world.width)
        unit.anchor_cell = dungeon.cell
        unit.dest_cell = dungeon.cell
        unit.order = "idle"
        unit.state = "idle"
        unit.path = []
        unit.target_enemy_id = -1
        expedition.unit_states.pop(unit.unit_id, None)
        if unit.unit_id in expedition.unit_ids:
            expedition.unit_ids.remove(unit.unit_id)
        expedition.exited_count += 1
        self.events.append(("dungeon_unit_exited", dungeon.dungeon_id,
                            unit.unit_id))

    def _dungeon_check_exits(self) -> None:
        """Unidades en retirada que ya están en la entrada salen."""
        expedition = self.active_expedition
        if expedition is None:
            return
        interior = self.active_dungeon.ensure_interior()
        for unit_id in list(expedition.unit_ids):
            unit = self.units.get(unit_id)
            state = expedition.unit_states.get(unit_id)
            if unit is None or state is None or not unit.alive:
                continue
            if state.order == "retreat" \
                    and state.cell_idx == interior.entrance_cell \
                    and not state.path:
                self._exit_dungeon_unit(unit)
        self._dungeon_check_end()

    def _dungeon_check_end(self) -> None:
        expedition = self.active_expedition
        if expedition is None:
            return
        alive_inside = [uid for uid in expedition.unit_ids
                        if self.units.get(uid) is not None
                        and self.units[uid].alive]
        if alive_inside:
            return
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        interior.visible = bytearray(interior.width * interior.height)
        reason = "wipe" if expedition.exited_count == 0 else "exited"
        self.active_expedition = None
        self.events.append(("dungeon_exited", dungeon.dungeon_id,
                            reason))
        if reason == "wipe":
            self.events.append(("dungeon_wipe", dungeon.dungeon_id))

    def _dungeon_update_visibility(self) -> None:
        expedition = self.active_expedition
        if expedition is None:
            return
        interior = self.active_dungeon.ensure_interior()
        interior.visible = bytearray(interior.width * interior.height)
        for unit_id, state in expedition.unit_states.items():
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive:
                continue
            radius = 6 if unit.type_id == "explorador" \
                else DUNGEON_SIGHT_CELLS
            cx, cy = interior.coords(state.cell_idx)
            for y in range(max(0, cy - radius),
                           min(interior.height, cy + radius + 1)):
                for x in range(max(0, cx - radius),
                               min(interior.width, cx + radius + 1)):
                    idx = interior.index(x, y)
                    interior.visible[idx] = 1
                    interior.explored[idx] = 1

    def active_dungeon_info(self):
        """Estado interior para presentación: suelo, visibilidad/
        explorado, números de trampa en suelo visible, cofres y
        enemigos visibles, trampas reveladas, unidades y guardián."""
        expedition = self.active_expedition
        if expedition is None:
            return None
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        trap_numbers = {}
        for idx in range(interior.width * interior.height):
            if interior.visible[idx] and interior.floor[idx]:
                trap_numbers[idx] = interior.trap_number(idx)
        guardian = interior.guardian()
        return {
            "dungeon_id": dungeon.dungeon_id,
            "dungeon_type": dungeon.dungeon_type,
            "level": dungeon.level,
            "cleared": dungeon.cleared,
            "width": interior.width, "height": interior.height,
            "floor": bytes(interior.floor),
            "rooms": tuple(interior.rooms),
            "entrance_cell": interior.entrance_cell,
            "guardian_cell": interior.guardian_cell,
            "visible": bytes(interior.visible),
            "explored": bytes(interior.explored),
            "trap_numbers": trap_numbers,
            "chests": [
                {"chest_id": c.chest_id, "cell": c.cell,
                 "looted": c.looted}
                for c in (interior.chests[i]
                          for i in sorted(interior.chests))
                if interior.visible[c.cell]],
            "traps": [
                {"trap_id": t.trap_id, "cell": t.cell,
                 "trap_type": t.trap_type, "active": t.active,
                 "disabled": t.disabled, "triggered": t.triggered}
                for t in (interior.traps[i]
                          for i in sorted(interior.traps))
                if t.revealed],
            "enemies": [
                {"enemy_id": e.enemy_id, "type_id": e.type_id,
                 "cell": e.cell_idx, "pos_milli_x": e.pos_milli_x,
                 "pos_milli_y": e.pos_milli_y, "hp": e.hp,
                 "hp_max": e.hp_max, "ai_state": e.ai_state,
                 "is_guardian": e.is_guardian}
                for e in interior.alive_enemies()
                if interior.visible[e.cell_idx]],
            "units": [
                {"unit_id": uid, "cell": state.cell_idx,
                 "pos_milli_x": state.pos_milli_x,
                 "pos_milli_y": state.pos_milli_y,
                 "order": state.order, "state": state.state}
                for uid, state in sorted(expedition.unit_states.items())
                if self.units[uid].alive],
            "guardian": None if guardian is None else {
                "enemy_id": guardian.enemy_id,
                "type_id": guardian.type_id,
                "name": guardian.definition()["name"],
                "hp": guardian.hp, "hp_max": guardian.hp_max,
                "phase": guardian.phase, "alive": guardian.alive,
                "cell": guardian.cell_idx,
                "slam_telegraph_ticks":
                    guardian.slam_telegraph_ticks,
                "slam_cell": guardian.slam_cell,
            },
        }

    # ------------------------------------------------ expedición: tick
    def _dungeon_move_step(self, entity, interior, speed: int) -> bool:
        if not entity.path:
            return False
        target = entity.path[0]
        tx = (target % interior.width) * 1000 + 500
        ty = (target // interior.width) * 1000 + 500
        budget = speed
        dx = tx - entity.pos_milli_x
        move_x = max(-budget, min(budget, dx))
        entity.pos_milli_x += move_x
        budget -= abs(move_x)
        dy = ty - entity.pos_milli_y
        move_y = max(-budget, min(budget, dy))
        entity.pos_milli_y += move_y
        entity.cell_idx = (entity.pos_milli_y // 1000) * interior.width \
            + entity.pos_milli_x // 1000
        if entity.pos_milli_x == tx and entity.pos_milli_y == ty:
            entity.path.pop(0)
            entity.cell_idx = target
        return True

    def _dungeon_chase_step(self, entity, interior, target_cell: int,
                            speed: int) -> None:
        entity.repath_counter += 1
        if target_cell != entity.last_target_cell \
                or entity.repath_counter >= REPATH_TICKS \
                or not entity.path:
            path = self._dungeon_path(interior, entity.cell_idx,
                                      target_cell,
                                      goal_adjacent_ok=True)
            entity.path = list(path) if path else []
            entity.last_target_cell = target_cell
            entity.repath_counter = 0
        self._dungeon_move_step(entity, interior, speed)

    def _dungeon_trap_and_chest_check(self, unit, state) -> None:
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        trap = interior.trap_at(state.cell_idx)
        if trap is not None:
            trap.active = False
            trap.triggered = True
            trap.revealed = True
            stats = trap_stats(trap.trap_type, dungeon.level)
            damage = stats["damage"]
            slow = stats["slow_ticks"]
            poison = stats["poison_ticks"]
            if self.has_relic("ojo_del_explorador"):
                damage = max(1, damage // 2)
                slow //= 2
                poison //= 2
            if slow > 0:
                unit.slow_ticks = max(unit.slow_ticks, slow)
            if poison > 0:
                if unit.poison_ticks == 0:
                    unit.poison_counter = 0
                unit.poison_ticks = max(unit.poison_ticks, poison)
            self.events.append(("dungeon_trap_triggered",
                                dungeon.dungeon_id, trap.trap_id,
                                unit.unit_id))
            self._damage_unit(unit, damage, "physical", "trap")
            if not unit.alive:
                return
        for chest in interior.chests.values():
            if chest.cell == state.cell_idx and not chest.looted:
                chest.looted = True
                self._add_loot(
                    chest_loot(dungeon.dungeon_type, dungeon.level),
                    gold_bonus=True, dungeon_bonus=True)
                self.events.append(("dungeon_chest_looted",
                                    dungeon.dungeon_id, chest.chest_id,
                                    unit.unit_id))

    def _damage_dungeon_enemy(self, enemy, raw: int, damage_type: str,
                              source_unit_id: int = -1) -> None:
        if not enemy.alive:
            return
        enemy.aggro = True
        enemy.hp -= mitigated_damage(raw, enemy.definition()["armor"],
                                     damage_type)
        if enemy.hp <= 0:
            self._kill_dungeon_enemy(enemy, source_unit_id)
            return
        if enemy.is_guardian:
            self._guardian_phase_check(enemy)

    def _kill_dungeon_enemy(self, enemy, killer_unit_id: int) -> None:
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        enemy.hp = 0
        enemy.alive = False
        expedition = self.active_expedition
        if enemy.is_guardian:
            amount = guardian_xp(dungeon.level)
        else:
            amount = XP_BY_ENEMY.get(enemy.type_id, 10)
            loot = ENEMY_CATALOG[enemy.type_id]["loot"]
            self._add_loot(loot, gold_bonus=True)
        if expedition is not None:
            for unit_id, state in list(expedition.unit_states.items()):
                unit = self.units.get(unit_id)
                if unit is None or not unit.alive:
                    continue
                if unit_id == killer_unit_id:
                    self._award_xp(unit, amount)
                elif chebyshev_cells(state.cell_idx, enemy.cell_idx,
                                     interior.width) \
                        <= XP_ASSIST_RADIUS:
                    self._award_xp(unit, amount // 2)
                if state.target_enemy_id == enemy.enemy_id:
                    state.target_enemy_id = -1
        self.events.append(("dungeon_enemy_died", dungeon.dungeon_id,
                            enemy.enemy_id, enemy.type_id))
        if enemy.is_guardian and not dungeon.cleared:
            dungeon.cleared = True
            self.dungeons_cleared_count += 1
            self._add_loot(guardian_reward(dungeon.level),
                           gold_bonus=True, dungeon_bonus=True)
            self._add_renown(DUNGEON_CLEAR_RENOWN_PER_LEVEL
                             * dungeon.level)
            self.events.append(("dungeon_cleared", dungeon.dungeon_id))
            self._grant_next_relic("dungeon")
            self._queue_draft("dungeon")
            self._check_objectives()

    def _guardian_phase_check(self, guardian) -> None:
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        percent = guardian.hp * 100 // guardian.hp_max
        new_phase = 1
        if percent <= GUARDIAN_PHASE3_PERCENT:
            new_phase = 3
        elif percent <= GUARDIAN_PHASE2_PERCENT:
            new_phase = 2
        if new_phase <= guardian.phase:
            return
        guardian.phase = new_phase
        self.events.append(("dungeon_guardian_phase",
                            dungeon.dungeon_id, new_phase))
        if new_phase >= 2 and not guardian.called:
            guardian.called = True
            call_type = guardian.definition()["call_type"]
            gx, gy = interior.coords(guardian.cell_idx)
            spawns = []
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if dx == 0 and dy == 0:
                        continue
                    x, y = gx + dx, gy + dy
                    if 0 <= x < interior.width \
                            and 0 <= y < interior.height:
                        cell = interior.index(x, y)
                        if interior.is_floor(cell):
                            spawns.append(cell)
            spawns.sort()
            called = 0
            for cell in spawns[:GUARDIAN_CALL_COUNT]:
                enemy = DungeonEnemy(
                    interior._next_enemy_id, call_type, cell,
                    interior.width,
                    scaled_enemy_stats(call_type, dungeon.level),
                    anchor_cell=interior.guardian_cell)
                enemy.aggro = True
                interior.enemies[enemy.enemy_id] = enemy
                interior._next_enemy_id += 1
                called += 1
            self.events.append(("dungeon_guardian_called",
                                dungeon.dungeon_id, called))

    def _guardian_slam_step(self, guardian) -> bool:
        """Golpe de área telegrafiado en fase 3. True si el guardián
        está plantado telegrafiando/golpeando este tick."""
        if guardian.phase < 3:
            return False
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        expedition = self.active_expedition
        if guardian.slam_telegraph_ticks > 0:
            guardian.slam_telegraph_ticks -= 1
            if guardian.slam_telegraph_ticks == 0:
                sx = (guardian.slam_cell % interior.width) * 1000 + 500
                sy = (guardian.slam_cell // interior.width) * 1000 + 500
                damage = GUARDIAN_SLAM_DAMAGE_BASE \
                    + GUARDIAN_SLAM_DAMAGE_PER_LEVEL * dungeon.level
                for unit_id, state in list(
                        expedition.unit_states.items()):
                    unit = self.units.get(unit_id)
                    if unit is None or not unit.alive:
                        continue
                    if dist2_milli(state.pos_milli_x, state.pos_milli_y,
                                   sx, sy) \
                            <= GUARDIAN_SLAM_RADIUS_MILLI ** 2:
                        self._damage_unit(
                            unit, damage,
                            guardian.definition()["damage_type"],
                            guardian.type_id)
                self.events.append(("dungeon_guardian_slam",
                                    dungeon.dungeon_id,
                                    guardian.slam_cell))
                guardian.slam_counter = 0
            return True
        guardian.slam_counter += 1
        if guardian.slam_counter < GUARDIAN_SLAM_PERIOD_TICKS:
            return False
        near = []
        for unit_id, state in expedition.unit_states.items():
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive:
                continue
            if chebyshev_cells(guardian.cell_idx, state.cell_idx,
                               interior.width) \
                    <= guardian.definition()["sight_cells"] + 2:
                near.append(state)
        if not near:
            guardian.slam_counter = GUARDIAN_SLAM_PERIOD_TICKS - 1
            return False
        nearest = min(near, key=lambda st: dist2_milli(
            guardian.pos_milli_x, guardian.pos_milli_y,
            st.pos_milli_x, st.pos_milli_y))
        guardian.slam_cell = nearest.cell_idx
        guardian.slam_telegraph_ticks = GUARDIAN_SLAM_TELEGRAPH_TICKS
        self.events.append(("dungeon_guardian_slam_telegraphed",
                            dungeon.dungeon_id, guardian.slam_cell))
        return True

    def _expedition_tick(self) -> None:
        expedition = self.active_expedition
        if expedition is None:
            return
        dungeon = self.active_dungeon
        interior = dungeon.ensure_interior()
        # Unidades de la expedición.
        for unit_id in sorted(list(expedition.unit_states)):
            unit = self.units.get(unit_id)
            state = expedition.unit_states.get(unit_id)
            if unit is None or state is None or not unit.alive:
                continue
            entry = unit.definition()
            if unit.cooldown > 0:
                unit.cooldown -= 1
            speed = self._combat_speed(unit, True)
            target = interior.enemies.get(state.target_enemy_id)
            if target is not None and not target.alive:
                target = None
                state.target_enemy_id = -1
            if target is None and state.order in ("idle", "hold"):
                best = None
                best_key = None
                for enemy in interior.alive_enemies():
                    if chebyshev_cells(state.cell_idx, enemy.cell_idx,
                                       interior.width) \
                            > entry["sight_cells"]:
                        continue
                    key = (dist2_milli(state.pos_milli_x,
                                       state.pos_milli_y,
                                       enemy.pos_milli_x,
                                       enemy.pos_milli_y),
                           enemy.hp, enemy.enemy_id)
                    if best_key is None or key < best_key:
                        best_key = key
                        best = enemy
                if best is not None:
                    target = best
                    state.target_enemy_id = best.enemy_id
            if target is not None and state.order in (
                    "idle", "hold", "attack"):
                if dist2_milli(state.pos_milli_x, state.pos_milli_y,
                               target.pos_milli_x, target.pos_milli_y) \
                        <= entry["range_milli"] ** 2:
                    state.state = "attacking"
                    if unit.cooldown == 0:
                        bonus = 0
                        if unit.type_id == "lancero" and (
                                "beast" in target.definition()["tags"]
                                or "mounted"
                                in target.definition()["tags"]):
                            bonus += LANCER_BONUS
                        if unit.type_id == "caballeria" \
                                and unit.charge_counter >= CHARGE_TICKS:
                            bonus += CHARGE_BONUS
                        raw = self._unit_raw_damage(unit, entry, bonus)
                        if entry["projectile_speed_milli"] > 0:
                            aoe = MAGE_AOE_RADIUS_MILLI \
                                if unit.type_id == "mago" else 0
                            projectile = Projectile(
                                self._next_projectile_id, "player",
                                state.pos_milli_x, state.pos_milli_y,
                                "dungeon_enemy", target.enemy_id,
                                target.pos_milli_x, target.pos_milli_y,
                                entry["projectile_speed_milli"], raw,
                                entry["damage_type"], aoe, unit.type_id,
                                unit.unit_id)
                            self._next_projectile_id += 1
                            expedition.projectiles[
                                projectile.projectile_id] = projectile
                        else:
                            self._damage_dungeon_enemy(
                                target, raw, entry["damage_type"],
                                unit.unit_id)
                        unit.cooldown = entry["cooldown_ticks"]
                        unit.charge_counter = 0
                    continue
                if state.order == "hold":
                    state.state = "holding"
                    state.target_enemy_id = -1
                    continue
                state.state = "chasing"
                old_cell = state.cell_idx
                self._dungeon_chase_step(state, interior,
                                         target.cell_idx, speed)
                unit.charge_counter += 1
                if state.cell_idx != old_cell:
                    self._dungeon_trap_and_chest_check(unit, state)
                continue
            if state.order == "attack":
                state.order = "idle"
                state.state = "idle"
                continue
            if state.order in ("move", "retreat"):
                if not state.path:
                    if state.order == "move":
                        state.order = "idle"
                    state.state = "idle"
                    continue
                state.state = "moving"
                old_cell = state.cell_idx
                self._dungeon_move_step(state, interior, speed)
                unit.charge_counter += 1
                if state.cell_idx != old_cell:
                    self._dungeon_trap_and_chest_check(unit, state)
                if not state.path and state.order == "move":
                    state.order = "idle"
                    state.state = "idle"
                continue
            state.state = "holding" if state.order == "hold" else "idle"
        self._dungeon_check_exits()
        if self.active_expedition is None:
            return
        expedition = self.active_expedition
        # Enemigos interiores: idle/chase/attack/retreat.
        for enemy in interior.alive_enemies():
            if not enemy.alive:
                continue
            entry = enemy.definition()
            if enemy.cooldown > 0:
                enemy.cooldown -= 1
            if enemy.is_guardian and self._guardian_slam_step(enemy):
                continue
            speed = entry["speed_milli"]
            if enemy.is_guardian and enemy.phase >= 3:
                speed += 40
            targets = []
            for unit_id, state in expedition.unit_states.items():
                unit = self.units.get(unit_id)
                if unit is None or not unit.alive:
                    continue
                distance = chebyshev_cells(enemy.cell_idx,
                                           state.cell_idx,
                                           interior.width)
                if enemy.aggro or distance <= entry["sight_cells"]:
                    targets.append((dist2_milli(
                        enemy.pos_milli_x, enemy.pos_milli_y,
                        state.pos_milli_x, state.pos_milli_y),
                        unit.hp, unit_id, unit, state))
            if not targets:
                enemy.ai_state = "idle"
                continue
            targets.sort(key=lambda t: t[:3])
            _d2, _hp, _uid, unit, state = targets[0]
            enemy.target_unit_id = unit.unit_id
            # Huida del trasgo hacia la cámara del guardián.
            if entry.get("flee_low_hp") \
                    and enemy.hp * 100 <= enemy.hp_max * FLEE_HP_PERCENT \
                    and enemy.cell_idx != enemy.anchor_cell:
                path = self._dungeon_path(interior, enemy.cell_idx,
                                          enemy.anchor_cell)
                if path:
                    enemy.ai_state = "retreat"
                    enemy.path = list(path)
                    self._dungeon_move_step(enemy, interior, speed)
                    continue
            dist2 = dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                                state.pos_milli_x, state.pos_milli_y)
            if entry.get("min_range_milli", 0) > 0 \
                    and dist2 < entry["min_range_milli"] ** 2:
                enemy.ai_state = "retreat"
                ex, ey = interior.coords(enemy.cell_idx)
                best_cell = -1
                best_dist2 = dist2
                for nx, ny in ((ex, ey - 1), (ex + 1, ey), (ex, ey + 1),
                               (ex - 1, ey)):
                    if not (0 <= nx < interior.width
                            and 0 <= ny < interior.height):
                        continue
                    cell = interior.index(nx, ny)
                    if not interior.is_floor(cell):
                        continue
                    d2 = dist2_milli(nx * 1000 + 500, ny * 1000 + 500,
                                     state.pos_milli_x,
                                     state.pos_milli_y)
                    if d2 > best_dist2:
                        best_dist2 = d2
                        best_cell = cell
                if best_cell >= 0:
                    enemy.path = [best_cell]
                    self._dungeon_move_step(enemy, interior, speed)
                continue
            if dist2 <= entry["range_milli"] ** 2:
                enemy.ai_state = "attack"
                if enemy.cooldown == 0:
                    bonus = BEAST_CHARGE_BONUS \
                        if enemy.type_id == "bestia" \
                        and enemy.charge_counter >= BEAST_CHARGE_TICKS \
                        else 0
                    raw = entry["damage"] + bonus
                    if entry["projectile_speed_milli"] > 0:
                        projectile = Projectile(
                            self._next_projectile_id, "enemy",
                            enemy.pos_milli_x, enemy.pos_milli_y,
                            "dungeon_unit", unit.unit_id,
                            state.pos_milli_x, state.pos_milli_y,
                            entry["projectile_speed_milli"], raw,
                            entry["damage_type"], 0, enemy.type_id)
                        self._next_projectile_id += 1
                        expedition.projectiles[
                            projectile.projectile_id] = projectile
                    else:
                        self._damage_unit(unit, raw,
                                          entry["damage_type"],
                                          enemy.type_id)
                    enemy.cooldown = entry["cooldown_ticks"]
                    enemy.charge_counter = 0
                continue
            enemy.ai_state = "chase"
            self._dungeon_chase_step(enemy, interior, state.cell_idx,
                                     speed)
            enemy.charge_counter += 1
        # Proyectiles interiores.
        for projectile_id in sorted(expedition.projectiles):
            projectile = expedition.projectiles[projectile_id]
            if not projectile.alive:
                continue
            target_alive = False
            if projectile.target_kind == "dungeon_enemy":
                target = interior.enemies.get(projectile.target_id)
                if target is not None and target.alive:
                    target_alive = True
                    projectile.target_x = target.pos_milli_x
                    projectile.target_y = target.pos_milli_y
            else:
                state = expedition.unit_states.get(projectile.target_id)
                unit = self.units.get(projectile.target_id)
                if state is not None and unit is not None and unit.alive:
                    target_alive = True
                    projectile.target_x = state.pos_milli_x
                    projectile.target_y = state.pos_milli_y
            dx = projectile.target_x - projectile.pos_milli_x
            dy = projectile.target_y - projectile.pos_milli_y
            dist = isqrt(dx * dx + dy * dy)
            if dist > projectile.speed_milli:
                projectile.pos_milli_x += self._trunc_div(
                    dx * projectile.speed_milli, dist)
                projectile.pos_milli_y += self._trunc_div(
                    dy * projectile.speed_milli, dist)
                continue
            projectile.pos_milli_x = projectile.target_x
            projectile.pos_milli_y = projectile.target_y
            projectile.alive = False
            projectile.impacted = True
            if target_alive:
                if projectile.target_kind == "dungeon_enemy":
                    self._damage_dungeon_enemy(
                        target, projectile.damage,
                        projectile.damage_type,
                        projectile.source_unit_id)
                else:
                    self._damage_unit(unit, projectile.damage,
                                      projectile.damage_type,
                                      projectile.source_type)
            if projectile.aoe_radius_milli > 0 \
                    and projectile.faction == "player":
                splash = max(1, projectile.damage // 2)
                for enemy in interior.alive_enemies():
                    if enemy.enemy_id == projectile.target_id:
                        continue
                    if dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
                                   projectile.pos_milli_x,
                                   projectile.pos_milli_y) \
                            <= projectile.aoe_radius_milli ** 2:
                        self._damage_dungeon_enemy(
                            enemy, splash, projectile.damage_type,
                            projectile.source_unit_id)
        # Explorador: revela y desactiva trampas adyacentes.
        for unit_id, state in list(expedition.unit_states.items()):
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive \
                    or unit.type_id != "explorador":
                continue
            adjacent = [t for t in interior.traps.values()
                        if t.active and chebyshev_cells(
                            state.cell_idx, t.cell, interior.width) <= 1]
            for trap in adjacent:
                trap.revealed = True
            if adjacent:
                trap = min(adjacent, key=lambda t: t.trap_id)
                trap.disarm_progress += 1
                if trap.disarm_progress >= TRAP_DISARM_TICKS:
                    trap.active = False
                    trap.disabled = True
                    self.events.append(("dungeon_trap_disabled",
                                        dungeon.dungeon_id,
                                        trap.trap_id, unit_id))
        # Estados (ralentización/veneno) de la expedición.
        for unit_id in list(expedition.unit_states):
            unit = self.units.get(unit_id)
            if unit is None or not unit.alive:
                continue
            if unit.slow_ticks > 0:
                unit.slow_ticks -= 1
            if unit.poison_ticks > 0:
                unit.poison_ticks -= 1
                unit.poison_counter += 1
                if unit.poison_counter >= SPIDER_POISON_PERIOD_TICKS:
                    unit.poison_counter = 0
                    if not self.has_relic("frasco_antiveneno"):
                        self._damage_unit(unit, SPIDER_POISON_DAMAGE,
                                          "physical", "poison")
        self._dungeon_update_visibility()
        self._dungeon_check_end()


    # ------------------------------------------------ foto de estado

    def snapshot(self) -> tuple:
        """Foto completa comparable (determinismo): banco, edificios,
        trabajadores, tareas, depósitos, tablero y descubrimiento."""
        buildings = tuple(sorted(
            (b.instance_id, b.building_id, b.cell, b.state, b.level,
             b.hp, b.hp_max, b.build_progress, b.upgrading,
             b.upgrade_progress, b.production_progress)
            for b in self.buildings.values()))
        workers = tuple(sorted(
            (w.worker_id, w.state, w.cell_idx, w.pos_milli_x,
             w.pos_milli_y, w.task_id, int(w.carry_resource),
             w.carry_amount, tuple(w.path), w.hp, w.alive, w.fleeing)
            for w in self.workers.values()))
        tasks = tuple(sorted(
            (t.task_id, t.kind, t.priority, t.target_cell,
             t.building_instance_id, tuple(t.assigned_worker_ids),
             t.target_creature_id, t.zone_cell)
            for t in self.tasks.values()))
        creatures = tuple(sorted(
            (c.creature_id, c.type_id, c.cell_idx, c.pos_milli_x,
             c.pos_milli_y, c.hp, c.alive, c.wander_target_idx,
             c.wander_counter, c.step_target_idx)
            for c in self.creatures.values()))
        deposits = tuple(
            (idx, int(self.world.resources[idx]),
             self.world.resource_amounts[idx])
            for idx in range(self.world.width * self.world.height)
            if self.world.resources[idx] != ResourceType.NONE)
        units = tuple(sorted(
            (u.unit_id, u.type_id, u.cell_idx, u.pos_milli_x,
             u.pos_milli_y, u.hp, u.hp_max, u.alive, u.order, u.state,
             tuple(u.path), u.target_enemy_id, u.cooldown,
             u.xp, u.level, u.in_dungeon, u.slow_ticks, u.poison_ticks)
            for u in self.units.values()))
        enemies = tuple(sorted(
            (e.enemy_id, e.type_id, e.cell_idx, e.pos_milli_x,
             e.pos_milli_y, e.hp, e.alive, e.escaped, e.ai_state,
             tuple(e.path), e.target_kind, e.target_id, e.cooldown,
             e.boss_phase, e.dragon_flying, e.dragon_state_ticks,
             e.breath_counter, e.breath_telegraph_ticks,
             e.breath_cell)
            for e in self.enemies.values()))
        projectiles = tuple(sorted(
            (p.projectile_id, p.faction, p.pos_milli_x, p.pos_milli_y,
             p.target_kind, p.target_id, p.damage, p.alive)
            for p in self.projectiles.values()))
        queues = tuple(sorted(
            (bid, tuple((t, ticks) for t, ticks in queue))
            for bid, queue in self.recruit_queues.items()))
        return (
            self.tick_count, tuple(self.bank.amounts), self.bank.capacity,
            self.pop_cap, self.population, self.starving,
            self.settlement_defeated, tuple(self.train_queue),
            buildings, workers, tasks, creatures, deposits,
            bytes(self.grid.states), bytes(self.registry.discovered),
            bytes(self.grid.contents), tuple(self.grid.numbers),
            self.game.danger_count, self.game.revealed_safe,
            units, enemies, projectiles, queues,
            self.military_starving, self.next_wave_index,
            self.active_wave_index, self.next_wave_tick,
            tuple(self.wave_enemy_ids), self.boss_defeated,
            self.camps_spawned,
            tuple(sorted((c.camp_id, c.cell_idx, c.cleared,
                          tuple(c.guard_ids))
                         for c in self.camps.values())),
            # --- Fase 5 ---
            tuple(sorted(
                (d.dungeon_id, d.cell, d.dungeon_type, d.level,
                 d.cleared,
                 None if d.interior is None else (
                     tuple(sorted(
                         (e.enemy_id, e.type_id, e.cell_idx, e.hp,
                          e.alive, e.ai_state, e.phase)
                         for e in d.interior.enemies.values())),
                     tuple(sorted(
                         (c.chest_id, c.cell, c.looted)
                         for c in d.interior.chests.values())),
                     tuple(sorted(
                         (t.trap_id, t.cell, t.trap_type, t.active,
                          t.revealed, t.disabled, t.triggered)
                         for t in d.interior.traps.values())),
                     bytes(d.interior.explored),
                     bytes(d.interior.visible),
                 ))
                for d in self.dungeons.values())),
            None if self.active_expedition is None else (
                self.active_expedition.dungeon_id,
                tuple(self.active_expedition.unit_ids),
                tuple(sorted(
                    (uid, st.cell_idx, st.pos_milli_x, st.pos_milli_y,
                     st.order, st.state, tuple(st.path),
                     st.target_enemy_id)
                    for uid, st in
                    self.active_expedition.unit_states.items())),
                tuple(sorted(
                    (pr.projectile_id, pr.faction, pr.pos_milli_x,
                     pr.pos_milli_y, pr.target_kind, pr.target_id,
                     pr.damage, pr.alive)
                    for pr in
                    self.active_expedition.projectiles.values())),
            ),
            tuple(self.hand), tuple(self.deck),
            tuple(self.discard_pile),
            None if self.active_draft is None else (
                self.active_draft["source"],
                tuple(self.active_draft["options"])),
            tuple(self.draft_queue),
            tuple(sorted((m["card_id"], m["kind"], m["magnitude"],
                          m["expires_tick"])
                         for m in self.active_modifiers)),
            tuple(self.relics_owned), tuple(self.relic_order),
            self.renown, self.kingdom_level,
            tuple(sorted(self.completed_objectives)),
            self.waves_cleared_count, self.camps_cleared_count,
            self.dungeons_cleared_count,
            # --- Fase 8 ---
            self.campaign_level_id, self.campaign_outcome,
            tuple(self.allowed_buildings), tuple(self.allowed_units),
            self.dragon_spawned, self.dragon_defeated,
            self.buildings_completed_count,
            self.units_recruited_count, self.cards_played_count,
            self.creatures_hunted_count, self.flags_placed_count,
            self.gather_orders_count, self.dungeons_entered_count,
            None if self.campaign is None else (
                self.campaign.unlocked_level_index,
                tuple(self.campaign.completed_levels),
                self.campaign.campaign_completed,
                tuple(self.campaign.carried_relics),
                tuple(self.campaign.carried_cards),
                tuple(sorted(self.campaign.pending_bonus.items())),
                self.campaign.tutorial_step,
                self.campaign.tutorial_skipped,
                tuple(self.campaign.hints_seen)),
        )
