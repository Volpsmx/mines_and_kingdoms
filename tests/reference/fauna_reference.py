"""Espejo Python de la fauna cazable (addendum de Fase 3).

Catálogo, constantes y Creature, espejo de src/enemies/fauna_catalog.gd
y src/enemies/creature.gd. La integración (aparición, deambulación,
caza, daño, regeneración) vive en SettlementSim dentro de
settlement_reference.py, igual que la lógica de trabajadores vive en
el orquestador y no en Worker. Todo entero y determinista: la única
aleatoriedad es el SeededRng de fauna de la sim.

Decisiones ante ambigüedades de la spec (documentadas también en
settlement_reference.py):
- FAUNA_CATALOG es una lista en el orden fijo de la spec (el orden
  importa para la tirada por pesos); FAUNA_BY_ID indexa por type_id.
- cell_idx de la criatura es la última casilla cuyo centro alcanzó,
  igual que el trabajador (la spec dice "cell_idx derivada"; derivarla
  de pos // 1000 la cambiaría a mitad de cruce y la adyacencia con el
  cazador sería asimétrica: el contador de ataque se reiniciaría con
  la presa a menos de una casilla física de distancia).
- El movimiento es casilla a casilla: step_target_idx es la casilla
  cuyo centro se está cruzando; la decisión de la siguiente casilla
  solo se toma al estar en un centro. Si el objetivo cambia a mitad de
  cruce (huida), se termina de cruzar la casilla actual.
- wander_target_idx inicial = casilla de nacimiento, así que en la
  primera actualización deambula (elige objetivo con el RNG).
"""
from minesweeper_reference import TileState  # noqa: F401  (re-export útil)
from world_reference import Biome, ResourceType

# ------------------------------------------------------------ constantes

FAUNA_SPAWN_PERIOD_TICKS = 300
FAUNA_MAX_CREATURES = 12
FAUNA_MIN_CAMP_DISTANCE = 6
FAUNA_SPAWN_TRIES = 20  # simplificación exacta de la spec: 1 tirada
HUNT_MAX_WORKERS = 2
HUNT_DAMAGE = 5
HUNT_ATTACK_TICKS = 15
CREATURE_ATTACK_TICKS = 20
WORKER_FLEE_HP = 8
WORKER_REGEN_TICKS = 50
WANDER_RETARGET_TICKS = 200
WANDER_RADIUS = 4
HUNT_ZONE_RADIUS = 6
FAUNA_RNG_SEED_XOR = 0xFA07A

# ------------------------------------------------------------ catálogo

# Campos: id, name, biomes, hp, speed_milli, flee_speed_milli (0 = no
# huye), loot (ResourceType->cantidad, solo los 6 recursos), damage
# (por golpe de depredador, 0 = pacífica), spawn_weight. Orden fijo:
# la tirada de aparición recorre esta lista acumulando pesos.
FAUNA_CATALOG = [
    {
        "id": "brumol", "name": "Brumol",
        "biomes": (Biome.PLAINS, Biome.FOREST),
        "hp": 10, "speed_milli": 140, "flee_speed_milli": 210,
        "loot": {ResourceType.FOOD: 8},
        "damage": 0, "spawn_weight": 50,
    },
    {
        "id": "barrocolmillos", "name": "Barrocolmillos",
        "biomes": (Biome.SWAMP, Biome.FOREST),
        "hp": 30, "speed_milli": 110, "flee_speed_milli": 150,
        "loot": {ResourceType.FOOD: 14, ResourceType.GOLD: 3},
        "damage": 0, "spawn_weight": 25,
    },
    {
        "id": "sombraulla", "name": "Sombraúlla",
        "biomes": (Biome.FOREST, Biome.SNOW, Biome.MOUNTAIN),
        "hp": 40, "speed_milli": 170, "flee_speed_milli": 0,
        "loot": {ResourceType.FOOD: 10, ResourceType.GOLD: 6,
                 ResourceType.CRYSTAL: 1},
        "damage": 4, "spawn_weight": 15,
    },
    {
        "id": "cristaluna", "name": "Cristaluna",
        "biomes": (Biome.DESERT, Biome.SNOW),
        "hp": 16, "speed_milli": 190, "flee_speed_milli": 260,
        "loot": {ResourceType.CRYSTAL: 3, ResourceType.FOOD: 4},
        "damage": 0, "spawn_weight": 10,
    },
]

FAUNA_BY_ID = {entry["id"]: entry for entry in FAUNA_CATALOG}

# Alias con el nombre de la spec (FaunaCatalog).
FaunaCatalog = FAUNA_CATALOG


def chebyshev(a: int, b: int, width: int) -> int:
    return max(abs(a % width - b % width), abs(a // width - b // width))


class Creature:
    """Criatura extraña cazable: posición entera en milésimas."""

    def __init__(self, creature_id: int, type_id: str, cell: int,
                 width: int):
        self.creature_id = creature_id
        self.type_id = type_id
        self.width = width
        self.pos_milli_x = (cell % width) * 1000 + 500
        self.pos_milli_y = (cell // width) * 1000 + 500
        self.hp_max = FAUNA_BY_ID[type_id]["hp"]
        self.hp = self.hp_max
        self.alive = True
        self.wander_target_idx = cell
        self.wander_counter = 0
        self.step_target_idx = -1
        self._cell_idx = cell

    @property
    def id(self) -> int:
        return self.creature_id

    @property
    def definition(self) -> dict:
        return FAUNA_BY_ID[self.type_id]

    @property
    def cell_idx(self) -> int:
        """Última casilla cuyo centro alcanzó (como el trabajador)."""
        return self._cell_idx

    @cell_idx.setter
    def cell_idx(self, cell: int) -> None:
        self._cell_idx = cell
