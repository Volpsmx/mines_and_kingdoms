"""Implementación de referencia en Python de la lógica pura de Fase 2.

Replica exactamente los algoritmos de GDScript:
- src/generation/value_noise.gd    -> hash32 / value_noise / fbm
- src/generation/world_data.gd     -> Biome / ResourceType / WorldData
- src/generation/world_generator.gd-> generate_world (biomas, ríos,
  conectividad, recursos, zona inicial y garantías)
- src/generation/match_generator.gd-> generate_match (mundo + peligros
  resolubles desde la zona inicial)
- src/exploration/discovery_registry.gd -> DiscoveryRegistry

Sin Godot en la máquina, esta referencia permite ejecutar de verdad las
pruebas de los algoritmos. No prueba el GDScript en motor.

Reglas de convivencia terreno/buscaminas (decisión Fase 2, documentada
en docs/08-validacion-fase2.md):
- Agua profunda y cumbres son casillas BLOQUEADAS: sin peligro, no
  revelables, no cuentan como seguras para la victoria.
- Río y costa son revelables y nunca contienen peligro.
- Los depósitos de recursos nunca contienen peligro.
- Radio inicial (Chebyshev 2 alrededor del campamento) sin peligros.
- El resto de casillas jugables puede contener peligro; los números
  siguen siendo exactamente los peligros adyacentes reales.
"""
from enum import IntEnum

from minesweeper_reference import (
    GridData, SeededRng, TileState, derive_attempt_seed,
    generate_dangers,
)

MASK32 = 0xFFFFFFFF


class Biome(IntEnum):
    PLAINS = 0
    FOREST = 1
    MOUNTAIN = 2
    SNOW = 3
    DESERT = 4
    SWAMP = 5
    WATER = 6
    COAST = 7
    RIVER = 8


BIOME_NAMES = [
    "Pradera", "Bosque", "Montaña", "Nieve", "Desierto", "Pantano",
    "Agua", "Costa", "Río",
]


class ResourceType(IntEnum):
    NONE = 0
    WOOD = 1
    STONE = 2
    IRON = 3
    GOLD = 4
    FOOD = 5
    CRYSTAL = 6


RESOURCE_NAMES = [
    "Ninguno", "Madera", "Piedra", "Hierro", "Oro", "Alimentos",
    "Cristales mágicos",
]

# Parámetros de generación (espejados en world_generator.gd).
SEA_LEVEL = 0.335
COAST_BAND = 0.03
MOUNTAIN_ELEVATION = 0.68
PEAK_ELEVATION = 0.845
SNOW_TEMPERATURE = 0.20
DESERT_TEMPERATURE = 0.55
DESERT_MOISTURE = 0.40
SWAMP_MOISTURE = 0.66
FOREST_MOISTURE = 0.50
MIN_PLAYABLE_FRACTION = 0.55
MAX_WATER_FRACTION = 0.40
MAX_WORLD_ATTEMPTS = 100
START_DANGER_RADIUS = 2
START_RESOURCE_RADIUS = 6
DANGER_ATTEMPTS_PER_WORLD = 250
MAX_MATCH_WORLDS = 8

# Tabla de depósitos por bioma: (recurso, probabilidad/10000, base, rango).
# Se tira un solo dado 0..9999 por casilla elegible y gana el primer
# tramo acumulado que lo contiene: máximo un depósito por casilla.
RESOURCE_TABLE = {
    Biome.PLAINS: [(ResourceType.FOOD, 600, 30, 60),
                   (ResourceType.WOOD, 150, 30, 60)],
    Biome.FOREST: [(ResourceType.WOOD, 1800, 40, 80),
                   (ResourceType.FOOD, 300, 20, 40)],
    Biome.MOUNTAIN: [(ResourceType.STONE, 1600, 50, 90),
                     (ResourceType.IRON, 700, 30, 60),
                     (ResourceType.GOLD, 120, 20, 40),
                     (ResourceType.CRYSTAL, 50, 5, 15)],
    Biome.SNOW: [(ResourceType.STONE, 600, 40, 80),
                 (ResourceType.IRON, 300, 25, 50),
                 (ResourceType.CRYSTAL, 80, 5, 15)],
    Biome.DESERT: [(ResourceType.STONE, 500, 40, 80),
                   (ResourceType.GOLD, 150, 20, 40),
                   (ResourceType.CRYSTAL, 40, 5, 15)],
    Biome.SWAMP: [(ResourceType.WOOD, 600, 30, 60),
                  (ResourceType.FOOD, 400, 20, 40),
                  (ResourceType.CRYSTAL, 60, 5, 15)],
    Biome.WATER: [],
    Biome.COAST: [(ResourceType.FOOD, 1000, 30, 50)],
    Biome.RIVER: [(ResourceType.FOOD, 800, 25, 45)],
}

# Recursos básicos garantizados cerca del inicio y biomas donde se
# fuerzan si faltan: (recurso, biomas válidos, cantidad forzada).
BASIC_RESOURCES = [
    (ResourceType.WOOD, (Biome.FOREST, Biome.PLAINS, Biome.SWAMP), 40),
    (ResourceType.FOOD,
     (Biome.PLAINS, Biome.COAST, Biome.FOREST, Biome.RIVER), 30),
    (ResourceType.STONE,
     (Biome.MOUNTAIN, Biome.PLAINS, Biome.FOREST, Biome.DESERT), 50),
]


# ---------------------------------------------------------------- ruido

def hash32(x: int, y: int, seed: int) -> int:
    """Hash entero de punto de red; idéntico en GDScript (máscara 32)."""
    h = (seed ^ ((x * 0x27D4EB2D) & MASK32)
         ^ ((y * 0x165667B1) & MASK32)) & MASK32
    h ^= h >> 15
    h = (h * 0x85EBCA6B) & MASK32
    h ^= h >> 13
    h = (h * 0xC2B2AE35) & MASK32
    h ^= h >> 16
    return h


def _lattice(ix: int, iy: int, seed: int) -> float:
    return hash32(ix, iy, seed) / 4294967296.0


def _smooth(t: float) -> float:
    return t * t * (3.0 - 2.0 * t)


def value_noise(x: float, y: float, seed: int) -> float:
    """Ruido de valor bilineal con smoothstep, en [0, 1)."""
    ix = int(x // 1)
    iy = int(y // 1)
    fx = x - ix
    fy = y - iy
    sx = _smooth(fx)
    sy = _smooth(fy)
    v00 = _lattice(ix, iy, seed)
    v10 = _lattice(ix + 1, iy, seed)
    v01 = _lattice(ix, iy + 1, seed)
    v11 = _lattice(ix + 1, iy + 1, seed)
    top = v00 + (v10 - v00) * sx
    bottom = v01 + (v11 - v01) * sx
    return top + (bottom - top) * sy


def fbm(x: float, y: float, seed: int, octaves: int = 4) -> float:
    """Suma fractal de ruido de valor, normalizada a [0, 1)."""
    total = 0.0
    amplitude = 1.0
    norm = 0.0
    fx, fy = x, y
    for octave in range(octaves):
        total += amplitude * value_noise(
            fx, fy, (seed + octave * 0x9E3779B9) & MASK32)
        norm += amplitude
        amplitude *= 0.5
        fx *= 2.0
        fy *= 2.0
    return total / norm


# ---------------------------------------------------------------- datos

class WorldData:
    """Datos puros del mundo generado (módulo generation)."""

    def __init__(self, width: int, height: int, seed: int) -> None:
        self.width = width
        self.height = height
        self.seed = seed                # semilla efectiva del mundo
        count = width * height
        self.biomes = bytearray(count)          # Biome
        self.blocked = bytearray(count)         # 1 = intransitable
        self.elevation = [0.0] * count
        self.moisture = [0.0] * count
        self.resources = bytearray(count)       # ResourceType
        self.resource_amounts = [0] * count
        self.start_cell = -1
        self.playable_count = 0
        self.sealed_count = 0           # bolsas aisladas selladas
        self.river_count = 0
        self.generation_attempts = 0    # intentos hasta cumplir garantías
        self.forced_basics = 0          # depósitos básicos forzados

    def index(self, x: int, y: int) -> int:
        return y * self.width + x

    def coords(self, idx: int) -> tuple[int, int]:
        return (idx % self.width, idx // self.width)

    def biome(self, idx: int) -> Biome:
        return Biome(self.biomes[idx])

    def resource(self, idx: int) -> ResourceType:
        return ResourceType(self.resources[idx])


# ------------------------------------------------------------ generación

def _classify(elevation: float, moisture: float,
              temperature: float) -> tuple[Biome, bool]:
    """Bioma y bloqueo según elevación/humedad/temperatura.

    Prioridad documentada: agua y cumbre primero (bloqueadas), luego
    costa, nieve por frío, montaña por altura, desierto cálido y seco,
    pantano húmedo y bajo, bosque húmedo y pradera por defecto. Así la
    nieve (frío/altura) y el desierto (calor/sequedad) no pueden quedar
    pegados sin una banda intermedia de temperatura.
    """
    if elevation < SEA_LEVEL:
        return Biome.WATER, True
    if elevation > PEAK_ELEVATION:
        return (Biome.SNOW if temperature < 0.35 else Biome.MOUNTAIN), True
    if elevation < SEA_LEVEL + COAST_BAND:
        return Biome.COAST, False
    if temperature < SNOW_TEMPERATURE:
        return Biome.SNOW, False
    if elevation > MOUNTAIN_ELEVATION:
        return Biome.MOUNTAIN, False
    if temperature > DESERT_TEMPERATURE and moisture < DESERT_MOISTURE:
        return Biome.DESERT, False
    if moisture > SWAMP_MOISTURE and elevation < SEA_LEVEL + 0.13:
        return Biome.SWAMP, False
    if moisture > FOREST_MOISTURE:
        return Biome.FOREST, False
    return Biome.PLAINS, False


def _carve_rivers(world: WorldData, seed: int) -> None:
    """Ríos por descenso más pronunciado desde fuentes altas.

    Cada río baja en 4 direcciones (con tolerancia de meseta de
    0.0001) hasta agua o borde del mapa; si cae en una depresión sin
    salida, esa casilla se convierte en lago (agua bloqueada) y el río
    termina ahí. Las casillas del cauce pasan a bioma RIVER jugable.
    """
    width, height = world.width, world.height
    count = width * height
    rng = SeededRng(derive_attempt_seed(seed, 777))
    sources = [i for i in range(count)
               if world.elevation[i] > 0.66
               and world.biomes[i] != Biome.WATER]
    rng.shuffle(sources)
    max_rivers = max(1, count // 650)
    chosen: list[int] = []
    for source in sources:
        sx, sy = world.coords(source)
        if all(abs(sx - world.coords(c)[0])
               + abs(sy - world.coords(c)[1]) >= 7 for c in chosen):
            chosen.append(source)
        if len(chosen) >= max_rivers:
            break
    for source in chosen:
        path: list[int] = []
        visited: set[int] = set()
        current = source
        for _step in range(count):
            if world.biomes[current] == Biome.WATER:
                break
            path.append(current)
            visited.add(current)
            cx, cy = world.coords(current)
            if cx == 0 or cy == 0 or cx == width - 1 or cy == height - 1:
                break
            best = -1
            best_elevation = world.elevation[current] + 0.0001
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = cx + dx, cy + dy
                if 0 <= nx < width and 0 <= ny < height:
                    ni = world.index(nx, ny)
                    if ni not in visited \
                            and world.elevation[ni] < best_elevation:
                        best_elevation = world.elevation[ni]
                        best = ni
            if best < 0:
                # Depresión sin salida: lago en la casilla actual.
                world.biomes[current] = Biome.WATER
                world.blocked[current] = 1
                path.pop()
                break
            current = best
        for idx in path:
            if world.biomes[idx] != Biome.WATER:
                world.biomes[idx] = Biome.RIVER
                world.blocked[idx] = 0
                world.river_count += 1


def _seal_isolated_pockets(world: WorldData) -> None:
    """Deja jugable solo la componente conexa (8 direcciones) mayor.

    Las bolsas jugables aisladas por agua/cumbres se sellan como
    bloqueadas: así todo lo jugable es alcanzable desde cualquier
    casilla jugable, incluida la zona inicial.
    """
    width, height = world.width, world.height
    count = width * height
    component = [-1] * count
    components: list[list[int]] = []
    for i in range(count):
        if world.blocked[i] or component[i] >= 0:
            continue
        cid = len(components)
        stack = [i]
        component[i] = cid
        cells: list[int] = []
        while stack:
            cell = stack.pop()
            cells.append(cell)
            cx, cy = world.coords(cell)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < width and 0 <= ny < height:
                        ni = world.index(nx, ny)
                        if not world.blocked[ni] and component[ni] < 0:
                            component[ni] = cid
                            stack.append(ni)
        components.append(cells)
    if components:
        main = 0
        for k in range(1, len(components)):
            if len(components[k]) > len(components[main]):
                main = k
        for k, cells in enumerate(components):
            if k != main:
                for idx in cells:
                    world.blocked[idx] = 1
                    world.sealed_count += 1
    world.playable_count = sum(1 for i in range(count)
                               if not world.blocked[i])


def _place_resources(world: WorldData, seed: int) -> None:
    """Depósitos por bioma; máximo uno por casilla, nunca en bloqueadas."""
    rng = SeededRng(derive_attempt_seed(seed, 4242))
    for idx in range(world.width * world.height):
        if world.blocked[idx]:
            continue
        table = RESOURCE_TABLE[Biome(world.biomes[idx])]
        if not table:
            continue
        roll = rng.randbelow(10000)
        accumulated = 0
        for rtype, probability, base, span in table:
            accumulated += probability
            if roll < accumulated:
                world.resources[idx] = rtype
                world.resource_amounts[idx] = base + rng.randbelow(span)
                break


def _pick_start(world: WorldData) -> int:
    """Mejor casilla de campamento: pradera/bosque sin depósito, con
    recursos básicos y agua/bosque cercanos y lejos del borde."""
    width, height = world.width, world.height
    radius = START_RESOURCE_RADIUS
    best = -1
    best_score = -1
    for y in range(height):
        for x in range(width):
            idx = world.index(x, y)
            if world.blocked[idx] or world.resources[idx] != ResourceType.NONE:
                continue
            if world.biomes[idx] not in (Biome.PLAINS, Biome.FOREST):
                continue
            score = 0
            kinds: set[int] = set()
            for dy in range(-radius, radius + 1):
                for dx in range(-radius, radius + 1):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < width and 0 <= ny < height:
                        ni = world.index(nx, ny)
                        if world.resources[ni] != ResourceType.NONE:
                            kinds.add(world.resources[ni])
                            score += 2
                        if world.biomes[ni] == Biome.FOREST:
                            score += 1
                        if world.biomes[ni] in (Biome.COAST, Biome.RIVER):
                            score += 1
            for basic, _biomes, _amount in BASIC_RESOURCES:
                if basic in kinds:
                    score += 25
            score += min(x, y, width - 1 - x, height - 1 - y, 6)
            if score > best_score:
                best_score = score
                best = idx
    return best


def _force_basic_resources(world: WorldData) -> None:
    """Garantiza madera, alimentos y piedra a radio 6 del inicio.

    Si falta alguno, se coloca en la casilla válida más cercana
    (radio de búsqueda 8, desempate por índice) con cantidad base.
    """
    width, height = world.width, world.height
    sx, sy = world.coords(world.start_cell)
    radius = START_RESOURCE_RADIUS
    for basic, valid_biomes, amount in BASIC_RESOURCES:
        found = False
        for ny in range(max(0, sy - radius), min(height, sy + radius + 1)):
            for nx in range(max(0, sx - radius),
                            min(width, sx + radius + 1)):
                if world.resources[world.index(nx, ny)] == basic:
                    found = True
        if found:
            continue
        candidates: list[tuple[int, int]] = []
        search = radius + 2
        for ny in range(max(0, sy - search), min(height, sy + search + 1)):
            for nx in range(max(0, sx - search),
                            min(width, sx + search + 1)):
                ni = world.index(nx, ny)
                if ni != world.start_cell and not world.blocked[ni] \
                        and world.resources[ni] == ResourceType.NONE \
                        and Biome(world.biomes[ni]) in valid_biomes:
                    candidates.append(
                        (max(abs(nx - sx), abs(ny - sy)), ni))
        if candidates:
            candidates.sort()
            target = candidates[0][1]
            world.resources[target] = basic
            world.resource_amounts[target] = amount
            world.forced_basics += 1


def _generate_world_once(width: int, height: int, seed: int,
                         bias: dict | None = None) -> WorldData:
    # Sesgo de bioma de campaña en miliunidades (Fase 8); None = libre.
    bias = bias or {}
    bias_elevation = bias.get("elevation", 0) / 1000.0
    bias_moisture = bias.get("moisture", 0) / 1000.0
    bias_temperature = bias.get("temperature", 0) / 1000.0
    world = WorldData(width, height, seed)
    scale = max(width, height) / 3.2
    for y in range(height):
        for x in range(width):
            idx = world.index(x, y)
            elevation = fbm(x / scale, y / scale, seed)
            nx = x / (width - 1) if width > 1 else 0.5
            ny = y / (height - 1) if height > 1 else 0.5
            edge = max(abs(nx - 0.5), abs(ny - 0.5)) * 2.0
            falloff = 0.0
            if edge > 0.62:
                t = edge - 0.62
                falloff = t * t * 0.60
            elevation = 0.5 + (elevation - 0.5) * 1.38 - falloff \
                + bias_elevation
            world.elevation[idx] = min(1.0, max(0.0, elevation))
            moisture = fbm(x / scale, y / scale,
                           (seed ^ 0x51AB3C9D) & MASK32)
            world.moisture[idx] = min(
                1.0, max(0.0, 0.5 + (moisture - 0.5) * 1.35
                          + bias_moisture))
            latitude = 1.0 - abs(ny - 0.5) * 1.25
            lapse = max(0.0, world.elevation[idx] - SEA_LEVEL) * 0.70
            temp_noise = (fbm(x / (scale * 1.6), y / (scale * 1.6),
                              (seed ^ 0x77C2E1F5) & MASK32) - 0.5) * 0.35
            temperature = min(
                1.0, max(0.0, latitude - lapse + temp_noise
                          + bias_temperature))
            biome, blocked = _classify(
                world.elevation[idx], world.moisture[idx], temperature)
            world.biomes[idx] = biome
            world.blocked[idx] = 1 if blocked else 0
    _carve_rivers(world, seed)
    _seal_isolated_pockets(world)
    _place_resources(world, seed)
    world.start_cell = _pick_start(world)
    if world.start_cell >= 0:
        _force_basic_resources(world)
    return world


def _has_basic_resources(world: WorldData) -> bool:
    """True si madera, alimentos y piedra están a radio
    START_RESOURCE_RADIUS del campamento. Garantía de aceptación:
    _force_basic_resources busca a radio 8 y podría no encontrar
    candidato, así que generate_world verifica y regenera."""
    if world.start_cell < 0:
        return False
    sx, sy = world.coords(world.start_cell)
    radius = START_RESOURCE_RADIUS
    for basic_type, _biomes, _amount in BASIC_RESOURCES:
        found = any(
            world.resources[world.index(nx, ny)] == basic_type
            for ny in range(max(0, sy - radius),
                            min(world.height, sy + radius + 1))
            for nx in range(max(0, sx - radius),
                            min(world.width, sx + radius + 1)))
        if not found:
            return False
    return True


def generate_world(width: int, height: int, seed: int,
                   bias: dict | None = None) -> WorldData | None:
    """Mundo reproducible con garantías, o None si agota los intentos.

    Garantías: fracción jugable >= MIN_PLAYABLE_FRACTION, agua
    <= MAX_WATER_FRACTION, zona inicial válida y básicos a radio 6.
    Intento k usa derive_attempt_seed(seed, k); el intento 0 es la
    semilla tal cual.
    """
    count = width * height
    for attempt in range(MAX_WORLD_ATTEMPTS):
        effective = derive_attempt_seed(seed, attempt)
        world = _generate_world_once(width, height, effective, bias)
        water = sum(1 for b in world.biomes if b == Biome.WATER)
        if world.start_cell >= 0 \
                and _has_basic_resources(world) \
                and world.playable_count / count >= MIN_PLAYABLE_FRACTION \
                and water / count <= MAX_WATER_FRACTION:
            world.generation_attempts = attempt + 1
            return world
    return None


def danger_forbidden_mask(world: WorldData) -> bytearray:
    """Casillas donde nunca va un peligro: bloqueadas, depósitos,
    río/costa y radio inicial del campamento."""
    width, height = world.width, world.height
    forbidden = bytearray(width * height)
    for idx in range(width * height):
        if world.blocked[idx] \
                or world.resources[idx] != ResourceType.NONE \
                or world.biomes[idx] in (Biome.RIVER, Biome.COAST):
            forbidden[idx] = 1
    sx, sy = world.coords(world.start_cell)
    radius = START_DANGER_RADIUS
    for ny in range(max(0, sy - radius), min(height, sy + radius + 1)):
        for nx in range(max(0, sx - radius), min(width, sx + radius + 1)):
            forbidden[world.index(nx, ny)] = 1
    return forbidden


class MatchData:
    """Resultado de generate_match: mundo + tablero con peligros."""

    def __init__(self, world: WorldData, grid: GridData,
                 danger_count: int, danger_attempts: int,
                 worlds_tried: int) -> None:
        self.world = world
        self.grid = grid
        self.danger_count = danger_count
        self.danger_attempts = danger_attempts
        self.worlds_tried = worlds_tried


def generate_match(width: int, height: int, seed: int,
                   density: float,
                   bias: dict | None = None) -> MatchData | None:
    """Partida completa reproducible: mundo + peligros resolubles.

    La densidad se aplica sobre casillas jugables. Los peligros se
    colocan excluyendo la máscara prohibida y la zona inicial, y se
    exige tablero resoluble por deducción desde el campamento
    (MinesweeperSolver de Fase 1). Si un mundo agota
    DANGER_ATTEMPTS_PER_WORLD intentos de peligros, se regenera el
    mundo con semilla derivada (hasta MAX_MATCH_WORLDS mundos).
    Devuelve None si todo se agota: la presentación pide otra semilla.
    """
    for world_try in range(MAX_MATCH_WORLDS):
        base_seed = seed if world_try == 0 \
            else derive_attempt_seed(seed, 9000 + world_try)
        world = generate_world(width, height, base_seed, bias)
        if world is None:
            continue
        grid = GridData(width, height)
        for idx in range(width * height):
            if world.blocked[idx]:
                grid.states[idx] = TileState.BLOCKED
        # Redondeo mitad-hacia-arriba, espejo del round() de GDScript
        # (el round() de Python es bancario y no coincidiría en .5).
        danger_count = int(density * world.playable_count + 0.5)
        forbidden = danger_forbidden_mask(world)
        excluded = {world.start_cell,
                    *grid.neighbor_indices(world.start_cell)}
        candidates = [
            i for i in range(width * height)
            if i not in excluded and not forbidden[i]
            and grid.states[i] != TileState.BLOCKED
        ]
        if danger_count < 0 or danger_count > len(candidates):
            continue
        try:
            attempts = generate_dangers(
                grid, world.seed, danger_count, world.start_cell,
                DANGER_ATTEMPTS_PER_WORLD, forbidden)
        except RuntimeError:
            continue  # este mundo no resolvió: regenerar con otra semilla
        return MatchData(world, grid, danger_count, attempts,
                         world_try + 1)
    return None


# ------------------------------------------------------------ exploración

class DiscoveryRegistry:
    """Registro de lo descubierto (módulo exploration).

    Una casilla está descubierta si fue revelada o si es bloqueada
    adyacente a una revelada (se ve la orilla/cumbre sin poder entrar).
    Acumula biomas y tipos de recurso vistos para fases futuras.
    """

    def __init__(self, world: WorldData) -> None:
        self.world = world
        self.discovered = bytearray(world.width * world.height)
        self.discovered_count = 0
        self.biomes_seen: set[int] = set()
        self.resources_seen: set[int] = set()
        self.resource_cells_seen = 0

    def register_revealed(self, cells: list[int]) -> list[int]:
        """Registra casillas reveladas; devuelve las recién descubiertas
        (incluidas bloqueadas adyacentes que se ven por primera vez)."""
        newly: list[int] = []
        width, height = self.world.width, self.world.height
        for idx in cells:
            targets = [idx]
            cx, cy = self.world.coords(idx)
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < width and 0 <= ny < height:
                        ni = self.world.index(nx, ny)
                        if self.world.blocked[ni]:
                            targets.append(ni)
            for target in targets:
                if self.discovered[target]:
                    continue
                self.discovered[target] = 1
                self.discovered_count += 1
                newly.append(target)
                self.biomes_seen.add(self.world.biomes[target])
                if self.world.resources[target] != ResourceType.NONE:
                    self.resources_seen.add(self.world.resources[target])
                    self.resource_cells_seen += 1
        return newly

    def is_discovered(self, idx: int) -> bool:
        return bool(self.discovered[idx])
