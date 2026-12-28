"""Espejo Python del guardado de Fase 7 (src/save_system/).

Formato JSON versionado, determinista y con checksum:

    {"format": "mines-and-kingdoms-save", "save_version": 2,
     "metadata": {...}, "checksum": "<sha256 del payload canónico>",
     "payload": {"sim": <grafo codificado>, "presentation": {...}}}

El grafo de estado (SettlementSim y todo lo que cuelga de él: mundo,
tablero, banco, edificios, trabajadores/tareas, fauna, ejército,
enemigos/proyectiles/campamentos, mazmorras/expedición, cartas,
reliquias, progresión y los tres RNG de simulación) se codifica con
un códec controlado por lista blanca de clases. La identidad
compartida se preserva con $id/$ref (sim.grid es game.grid,
registry.world es sim.world), así que al cargar el grafo es el mismo,
no una copia parecida. Diccionarios con claves enteras viajan como
pares ($dict), bytearray como base64 ($bytes), sets como $set y
tuplas como $tuple.

Exclusiones documentadas (no son estado de partida):
- SettlementSim.events: registro histórico para presentación/tests.
- ResourceBank.listeners: callables; se reconectan al cargar.
- GridData._neighbors: caché derivada; se reconstruye al cargar.
- Cachés de optimización de la sim (Fase 7): se invalidan al cargar.
- WorldData.elevation/moisture: solo presentación tras la generación;
  viajan cuantizadas a micro-unidades ($micro), error <= 5e-7, sin
  efecto en la lógica (ninguna regla las lee tras generar).

Migración: la v1 (formato simulado de la primera iteración interna)
no tenía metadata ni checksum y le faltaban campos posteriores de la
sim; migrate_v1_to_v2 rellena los valores por defecto documentados y
envuelve el payload. Una versión mayor que la soportada se rechaza
con motivo, nunca se carga a medias. Guardado corrupto (JSON roto,
checksum que no cuadra, clase desconocida, estructura inválida) se
rechaza con SaveError.reason; la recuperación usa la copia .bak de la
ranura cuando existe y es válida, sin inventar datos.
"""
import base64
import hashlib
import json
import os

from minesweeper_reference import GridData, MinesweeperGame, SeededRng
from world_reference import DiscoveryRegistry, WorldData
from settlement_reference import (
    BuildingInstance, ResourceBank, SettlementSim, Task, Worker,
)
from fauna_reference import Creature
from combat_reference import (
    EnemyCamp, EnemyUnit, MilitaryUnit, Projectile,
)
from progression_reference import (
    DungeonChest, DungeonEnemy, DungeonEntrance, DungeonInterior,
    DungeonTrap, DungeonUnitState, Expedition,
)
from campaign_reference import CampaignState

SAVE_FORMAT = "mines-and-kingdoms-save"
SAVE_VERSION = 3
SUPPORTED_VERSIONS = (1, 2, 3)
SLOT_COUNT = 3
AUTOSAVE_SLOT = "autosave"
AUTOSAVE_PERIOD_TICKS = 600          # 60 s de juego a 10 ticks/s
AUTOSAVE_EVENT_KINDS = (
    "wave_started", "wave_cleared", "dungeon_entered",
    "dungeon_cleared", "boss_phase_changed", "boss_defeated",
    "objective_completed", "kingdom_level_up",
    "campaign_level_completed", "dragon_arrived",
)
MICRO = 1000000

# Lista blanca: id canónico (nombre de clase GDScript) -> clase espejo.
CLASSES = {
    "SettlementSim": SettlementSim,
    "WorldData": WorldData,
    "GridData": GridData,
    "MinesweeperGame": MinesweeperGame,
    "DiscoveryRegistry": DiscoveryRegistry,
    "ResourceBank": ResourceBank,
    "BuildingInstance": BuildingInstance,
    "Worker": Worker,
    "WorkerTask": Task,
    "Creature": Creature,
    "MilitaryUnit": MilitaryUnit,
    "EnemyUnit": EnemyUnit,
    "Projectile": Projectile,
    "EnemyCamp": EnemyCamp,
    "DungeonInstance": DungeonEntrance,
    "DungeonInterior": DungeonInterior,
    "DungeonChest": DungeonChest,
    "DungeonTrap": DungeonTrap,
    "DungeonEnemy": DungeonEnemy,
    "DungeonUnitState": DungeonUnitState,
    "Expedition": Expedition,
    "SeededRng": SeededRng,
    "CampaignState": CampaignState,
}
CLASS_IDS = {cls: name for name, cls in CLASSES.items()}

# Campos que no viajan (ver docstring) por id de clase.
TRANSIENT_FIELDS = {
    "SettlementSim": {"events", "_building_cells_cache",
                      "_gate_cells_cache", "_cells_cache_dirty",
                      "_cells_cache_size"},
    "ResourceBank": {"listeners"},
    "GridData": {"_neighbors"},
}

# Campos de la sim que la v1 no tenía: valor por defecto al migrar.
V1_SIM_DEFAULTS = {
    "active_modifiers": [],
    "draft_queue": [],
    "active_draft": None,
    "completed_objectives": {"$set": []},
    "impacts": [],
    "military_starving": False,
    "wave_warning_announced": False,
}

# Campos de campaña/dragón que la v2 no tenía (Fase 8).
V2_SIM_DEFAULTS = {
    "campaign": None,
    "campaign_level_id": "",
    "campaign_outcome": "",
    "allowed_buildings": [],
    "allowed_units": [],
    "dungeon_count_override": -1,
    "fauna_cap_bonus": 0,
    "wave_interval_ticks": 3600,
    "camp_interval_ticks": 5400,
    "dragon_tick": 0,
    "dragon_reveal_percent": 0,
    "dragon_spawned": False,
    "dragon_defeated": False,
    "buildings_completed_count": 0,
    "units_recruited_count": 0,
    "cards_played_count": 0,
    "creatures_hunted_count": 0,
    "flags_placed_count": 0,
    "gather_orders_count": 0,
    "dungeons_entered_count": 0,
}

V2_ENEMY_DEFAULTS = {
    "dragon_flying": False,
    "dragon_state_ticks": 0,
    "breath_counter": 0,
    "breath_telegraph_ticks": 0,
    "breath_cell": -1,
    "dragon_called_final": False,
}


class SaveError(Exception):
    """Rechazo de guardado con motivo estable (espejo de StringName)."""

    def __init__(self, reason: str):
        super().__init__(reason)
        self.reason = reason


# ---------------------------------------------------------------- códec

class _Encoder:
    def __init__(self):
        self._ids = {}

    def encode(self, value):
        if value is None or isinstance(value, (bool, str)):
            return value
        if isinstance(value, int):
            return int(value)
        if isinstance(value, float):
            return {"$float": repr(value)}
        if isinstance(value, (list, tuple)):
            items = [self.encode(v) for v in value]
            return items if isinstance(value, list) \
                else {"$tuple": items}
        if isinstance(value, (set, frozenset)):
            return {"$set": [self.encode(v)
                             for v in sorted(value, key=repr)]}
        if isinstance(value, (bytes, bytearray)):
            return {"$bytes": base64.b64encode(bytes(value))
                    .decode("ascii")}
        if isinstance(value, dict):
            return {"$dict": [[self.encode(k), self.encode(v)]
                              for k, v in value.items()]}
        cls = type(value)
        if cls in CLASS_IDS:
            return self._encode_object(value)
        raise SaveError("unserializable_type")

    def _encode_object(self, obj):
        oid = id(obj)
        if oid in self._ids:
            return {"$ref": self._ids[oid]}
        ref_id = len(self._ids) + 1
        self._ids[oid] = ref_id
        class_id = CLASS_IDS[type(obj)]
        transient = TRANSIENT_FIELDS.get(class_id, set())
        props = {}
        for name in sorted(obj.__dict__):
            if name in transient:
                continue
            raw = obj.__dict__[name]
            if class_id == "WorldData" and name in (
                    "elevation", "moisture"):
                props[name] = {"$micro": [int(round(v * MICRO))
                                          for v in raw]}
            else:
                props[name] = self.encode(raw)
        return {"$obj": class_id, "$id": ref_id, "props": props}


class _Decoder:
    def __init__(self):
        self._objects = {}

    def decode(self, value):
        if value is None or isinstance(value, (bool, int, str)):
            return value
        if isinstance(value, list):
            return [self.decode(v) for v in value]
        if isinstance(value, dict):
            return self._decode_tagged(value)
        raise SaveError("invalid_structure")

    def _decode_tagged(self, value):
        if "$ref" in value:
            ref = value["$ref"]
            if ref not in self._objects:
                raise SaveError("invalid_reference")
            return self._objects[ref]
        if "$obj" in value:
            return self._decode_object(value)
        if "$dict" in value:
            return {self.decode(k): self.decode(v)
                    for k, v in value["$dict"]}
        if "$tuple" in value:
            return tuple(self.decode(v) for v in value["$tuple"])
        if "$set" in value:
            return {self.decode(v) for v in value["$set"]}
        if "$bytes" in value:
            try:
                return bytearray(base64.b64decode(
                    value["$bytes"], validate=True))
            except Exception:
                raise SaveError("invalid_structure")
        if "$micro" in value:
            return [v / MICRO for v in value["$micro"]]
        if "$float" in value:
            try:
                return float(value["$float"])
            except (TypeError, ValueError):
                raise SaveError("invalid_structure")
        if "$name" in value:      # StringName de GDScript
            return str(value["$name"])
        if "$ints" in value:      # PackedInt32Array de GDScript
            return [int(v) for v in value["$ints"]]
        if "$rect" in value:      # Rect2i de GDScript -> tupla espejo
            return tuple(int(v) for v in value["$rect"])
        raise SaveError("invalid_structure")

    def _decode_object(self, value):
        class_id = value.get("$obj")
        cls = CLASSES.get(class_id)
        if cls is None:
            raise SaveError("unknown_class")
        props = value.get("props")
        ref_id = value.get("$id")
        if not isinstance(props, dict) or not isinstance(ref_id, int):
            raise SaveError("invalid_structure")
        if ref_id in self._objects:
            raise SaveError("invalid_reference")
        obj = object.__new__(cls)
        obj.__dict__ = {}
        self._objects[ref_id] = obj
        for name, raw in props.items():
            obj.__dict__[name] = self.decode(raw)
        return obj


def _fixup_loaded(sim: SettlementSim) -> None:
    """Reconstruye lo derivado/transitorio tras decodificar."""
    sim.events = []
    sim._building_cells_cache = None
    sim._gate_cells_cache = None
    sim._cells_cache_dirty = True
    sim._cells_cache_size = -1
    sim.bank.listeners = [
        lambda: sim.events.append(("resources_changed",))]
    grid = sim.grid
    grid._neighbors = [grid._compute_neighbors(i)
                       for i in range(grid.width * grid.height)]


# ------------------------------------------------------------ documento

def canonical_json(value) -> str:
    """JSON canónico para checksum: claves ordenadas, sin espacios."""
    return json.dumps(value, sort_keys=True, separators=(",", ":"),
                      ensure_ascii=False)


def payload_checksum(payload) -> str:
    return hashlib.sha256(
        canonical_json(payload).encode("utf-8")).hexdigest()


def build_metadata(sim: SettlementSim, difficulty_index: int,
                   seed_value: int, saved_at_unix: int) -> dict:
    return {
        "saved_at_unix": int(saved_at_unix),
        "difficulty_index": int(difficulty_index),
        "seed_value": int(seed_value),
        "width": sim.world.width,
        "height": sim.world.height,
        "tick": sim.tick_count,
        "play_seconds": sim.tick_count // 10,
        "next_wave_index": sim.next_wave_index,
        "active_wave_index": sim.active_wave_index,
        "kingdom_level": sim.kingdom_level,
        "renown": sim.renown,
        "in_dungeon": sim.active_expedition is not None,
        "campaign_level_id": getattr(sim, "campaign_level_id", ""),
        "campaign_outcome": getattr(sim, "campaign_outcome", ""),
        "campaign_unlocked": (
            sim.campaign.unlocked_level_index
            if getattr(sim, "campaign", None) is not None else -1),
        "campaign_completed": (
            sim.campaign.campaign_completed
            if getattr(sim, "campaign", None) is not None else False),
    }


def sim_to_document(sim: SettlementSim, difficulty_index: int = 0,
                    seed_value: int = 0, saved_at_unix: int = 0,
                    stats: dict = None) -> dict:
    payload = {
        "sim": _Encoder().encode(sim),
        "presentation": {
            "difficulty_index": int(difficulty_index),
            "seed_value": int(seed_value),
            "stats": dict(stats or {}),
        },
    }
    return {
        "format": SAVE_FORMAT,
        "save_version": SAVE_VERSION,
        "metadata": build_metadata(sim, difficulty_index, seed_value,
                                   saved_at_unix),
        "checksum": payload_checksum(payload),
        "payload": payload,
    }


def document_to_text(document: dict) -> str:
    return json.dumps(document, ensure_ascii=False, sort_keys=True)


def migrate_v1_to_v2(document: dict) -> dict:
    """v1: sin metadata/checksum y sin campos posteriores de la sim."""
    payload = document.get("payload")
    if not isinstance(payload, dict) or "sim" not in payload:
        raise SaveError("invalid_structure")
    sim_node = payload["sim"]
    if not isinstance(sim_node, dict) or sim_node.get("$obj") \
            != "SettlementSim":
        raise SaveError("invalid_structure")
    props = sim_node.setdefault("props", {})
    for name, default in V1_SIM_DEFAULTS.items():
        props.setdefault(name, json.loads(json.dumps(default)))
    payload.setdefault("presentation", {
        "difficulty_index": 0, "seed_value": 0, "stats": {}})
    return {
        "format": SAVE_FORMAT,
        "save_version": 2,
        "metadata": {"migrated_from": 1},
        "checksum": payload_checksum(payload),
        "payload": payload,
    }


def _apply_node_defaults(node, defaults):
    props = node.setdefault("props", {})
    for name, default in defaults.items():
        props.setdefault(name, json.loads(json.dumps(default)))


def _walk_objects(node):
    if isinstance(node, dict):
        if "$obj" in node:
            yield node
        for value in node.values():
            yield from _walk_objects(value)
    elif isinstance(node, list):
        for value in node:
            yield from _walk_objects(value)


def migrate_v2_to_v3(document: dict) -> dict:
    """v2 -> v3: campos de campaña/dragón con defecto de modo libre."""
    payload = document.get("payload")
    if not isinstance(payload, dict) or "sim" not in payload:
        raise SaveError("invalid_structure")
    sim_node = payload["sim"]
    if not isinstance(sim_node, dict) or sim_node.get("$obj") \
            != "SettlementSim":
        raise SaveError("invalid_structure")
    _apply_node_defaults(sim_node, V2_SIM_DEFAULTS)
    for node in _walk_objects(payload["sim"]):
        if node.get("$obj") == "EnemyUnit":
            _apply_node_defaults(node, V2_ENEMY_DEFAULTS)
    metadata = dict(document.get("metadata", {}))
    metadata.setdefault("migrated_from", 2)
    return {
        "format": SAVE_FORMAT,
        "save_version": 3,
        "metadata": metadata,
        "checksum": payload_checksum(payload),
        "payload": payload,
    }


def campaign_to_document(state, saved_at_unix: int = 0) -> dict:
    """Perfil de campaña suelto: mismo documento versionado."""
    payload = {"campaign": _Encoder().encode(state)}
    return {
        "format": SAVE_FORMAT,
        "save_version": SAVE_VERSION,
        "metadata": {
            "saved_at_unix": int(saved_at_unix),
            "campaign_unlocked": state.unlocked_level_index,
            "campaign_completed": state.campaign_completed,
        },
        "checksum": payload_checksum(payload),
        "payload": payload,
    }


def campaign_from_document(document: dict):
    payload = document["payload"]
    if "campaign" not in payload:
        raise SaveError("invalid_structure")
    state = _Decoder().decode(payload["campaign"])
    if not isinstance(state, CampaignState):
        raise SaveError("invalid_structure")
    return state


def parse_document(text: str) -> dict:
    """Valida y devuelve el documento v3 (migrado si era v1/v2)."""
    try:
        document = json.loads(text)
    except (ValueError, TypeError):
        raise SaveError("corrupt_json")
    if not isinstance(document, dict):
        raise SaveError("invalid_structure")
    if document.get("format", SAVE_FORMAT) != SAVE_FORMAT:
        raise SaveError("unknown_format")
    version = document.get("save_version")
    if not isinstance(version, int):
        raise SaveError("invalid_structure")
    if version > SAVE_VERSION:
        raise SaveError("version_future")
    if version == 1:
        document = migrate_v1_to_v2(document)
        version = 2
    if version == 2:
        document = migrate_v2_to_v3(document)
    elif version != SAVE_VERSION:
        raise SaveError("version_unsupported")
    payload = document.get("payload")
    if not isinstance(payload, dict) or (
            "sim" not in payload and "campaign" not in payload):
        raise SaveError("invalid_structure")
    if document.get("checksum") != payload_checksum(payload):
        raise SaveError("checksum_mismatch")
    return document


def sim_from_document(document: dict):
    """(sim, presentation) desde un documento ya validado/migrado."""
    payload = document["payload"]
    sim = _Decoder().decode(payload["sim"])
    if not isinstance(sim, SettlementSim):
        raise SaveError("invalid_structure")
    _fixup_loaded(sim)
    return sim, payload.get("presentation", {})


def sim_from_text(text: str):
    return sim_from_document(parse_document(text))


# ------------------------------------------------------------ ranuras

class SaveSlots:
    """Ranuras en disco: slot_1..3 + autosave, escritura atómica con
    copia .bak de la versión anterior para recuperación."""

    def __init__(self, directory: str):
        self.directory = directory

    def _path(self, slot) -> str:
        if slot == AUTOSAVE_SLOT:
            name = "autosave.json"
        elif isinstance(slot, int) and 1 <= slot <= SLOT_COUNT:
            name = "slot_%d.json" % slot
        else:
            raise SaveError("invalid_slot")
        return os.path.join(self.directory, name)

    def save(self, slot, sim: SettlementSim, difficulty_index: int = 0,
             seed_value: int = 0, saved_at_unix: int = 0,
             stats: dict = None) -> dict:
        document = sim_to_document(sim, difficulty_index, seed_value,
                                   saved_at_unix, stats)
        path = self._path(slot)
        os.makedirs(self.directory, exist_ok=True)
        tmp_path = path + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as handle:
            handle.write(document_to_text(document))
            handle.flush()
            os.fsync(handle.fileno())
        if os.path.exists(path):
            os.replace(path, path + ".bak")
        os.replace(tmp_path, path)
        return document["metadata"]

    def _load_path(self, path: str):
        with open(path, "r", encoding="utf-8") as handle:
            return sim_from_text(handle.read())

    def load(self, slot):
        """(sim, presentation, recovered). Si el archivo principal
        está corrupto y la copia .bak es válida, carga la copia y lo
        dice (recovered=True); si no, propaga el motivo."""
        path = self._path(slot)
        if not os.path.exists(path):
            raise SaveError("slot_empty")
        try:
            sim, presentation = self._load_path(path)
            return sim, presentation, False
        except SaveError as error:
            backup = path + ".bak"
            if os.path.exists(backup):
                try:
                    sim, presentation = self._load_path(backup)
                    return sim, presentation, True
                except SaveError:
                    pass
            raise error

    def delete(self, slot) -> bool:
        path = self._path(slot)
        removed = False
        for candidate in (path, path + ".bak", path + ".tmp"):
            if os.path.exists(candidate):
                os.remove(candidate)
                removed = True
        return removed

    def slot_info(self, slot) -> dict:
        """Metadatos visibles sin cargar la partida; {} si vacía y
        {"corrupt": reason} si el archivo no valida."""
        path = self._path(slot)
        if not os.path.exists(path):
            return {}
        try:
            with open(path, "r", encoding="utf-8") as handle:
                document = parse_document(handle.read())
        except SaveError as error:
            return {"corrupt": error.reason}
        except OSError:
            return {"corrupt": "unreadable"}
        info = dict(document.get("metadata", {}))
        info["save_version"] = document["save_version"]
        return info

    def save_campaign_profile(self, state,
                              saved_at_unix: int = 0) -> dict:
        document = campaign_to_document(state, saved_at_unix)
        path = os.path.join(self.directory, "campaign.json")
        os.makedirs(self.directory, exist_ok=True)
        tmp_path = path + ".tmp"
        with open(tmp_path, "w", encoding="utf-8") as handle:
            handle.write(document_to_text(document))
            handle.flush()
            os.fsync(handle.fileno())
        if os.path.exists(path):
            os.replace(path, path + ".bak")
        os.replace(tmp_path, path)
        return document["metadata"]

    def load_campaign_profile(self):
        """Estado guardado o None; recupera .bak si el principal
        está corrupto."""
        path = os.path.join(self.directory, "campaign.json")
        for candidate in (path, path + ".bak"):
            if not os.path.exists(candidate):
                continue
            try:
                with open(candidate, "r", encoding="utf-8") as handle:
                    return campaign_from_document(
                        parse_document(handle.read()))
            except (SaveError, OSError):
                continue
        return None

    def list_slots(self) -> list:
        return [self.slot_info(slot)
                for slot in range(1, SLOT_COUNT + 1)] \
            + [self.slot_info(AUTOSAVE_SLOT)]


def autosave_due(last_autosave_tick: int, tick: int,
                 pending_event_kinds=()) -> bool:
    """Política de autosave: periodo o evento clave pendiente."""
    if tick - last_autosave_tick >= AUTOSAVE_PERIOD_TICKS:
        return True
    return any(kind in AUTOSAVE_EVENT_KINDS
               for kind in pending_event_kinds)
