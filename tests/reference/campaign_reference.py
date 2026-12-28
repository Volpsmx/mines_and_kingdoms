"""Espejo Python de la campaña de Fase 8.

Refleja src/progression/campaign_catalog.gd y campaign_state.gd:
seis regiones en orden con semilla, tamaño, sesgo de bioma,
modificadores reales, desbloqueos, objetivos verificables y
recompensa; estado persistente (desbloqueos, reliquias/cartas que
viajan, tutorial, ayudas) y reglas puras del dragón (fases,
debilidades) que SettlementSim aplica en GDScript.
"""
from combat_reference import (
    BOSS_PHASE2_PERCENT, BOSS_PHASE3_PERCENT,
    DRAGON_ARCHER_BONUS, DRAGON_FLYING_ARMOR_BONUS,
    DRAGON_GROUNDED_ARMOR_PENALTY, DRAGON_LANCER_BONUS,
    DRAGON_MAGE_BONUS, mitigated_damage,
)

LEVEL_ORDER = (
    "vigilia_nace", "bosque_ceniza", "pantano_velo",
    "marca_piedra", "nieve_vigilia", "corona_ceniza",
)

# Índices de recurso: 1 madera, 2 piedra, 3 hierro, 4 oro,
# 5 alimento, 6 cristal (WorldData.ResourceType).
LEVELS = {
    "vigilia_nace": {
        "name": "I. Nace la Vigilia", "region": "Valle de la Vigilia",
        "biome_label": "Pradera y bosque claro",
        "seed": 8101, "width": 24, "height": 18,
        "density_percent": 10, "wave_percent": 60,
        "first_wave_tick": 7200, "wave_interval_ticks": 5400,
        "camp_first_tick": 14400, "camp_interval_ticks": 9000,
        "dungeon_count": 1, "fauna_cap_bonus": 0,
        "bias": {"elevation": 0, "moisture": -40, "temperature": 0},
        "start_bonus": {1: 40, 5: 30},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks"),
        "allowed_units": ("guerrero", "arquero"),
        "objectives": (("reveal_percent", 75), ("buildings_built", 4)),
        "reward": {1: 40, 4: 20},
        "dragon_tick": 0, "dragon_reveal_percent": 0,
    },
    "bosque_ceniza": {
        "name": "II. El Bosque de Ceniza", "region": "Bosque de Ceniza",
        "biome_label": "Bosque denso",
        "seed": 8202, "width": 32, "height": 24,
        "density_percent": 12, "wave_percent": 80,
        "first_wave_tick": 3600, "wave_interval_ticks": 4800,
        "camp_first_tick": 7200, "camp_interval_ticks": 7200,
        "dungeon_count": 2, "fauna_cap_bonus": 2,
        "bias": {"elevation": 0, "moisture": 140, "temperature": -20},
        "start_bonus": {1: 30, 4: 20},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks",
                              "mine", "workshop", "watchtower"),
        "allowed_units": ("guerrero", "arquero", "explorador",
                          "lancero"),
        "objectives": (("reveal_percent", 45), ("waves_cleared", 1)),
        "reward": {2: 40, 6: 4},
        "dragon_tick": 0, "dragon_reveal_percent": 0,
    },
    "pantano_velo": {
        "name": "III. El Pantano del Velo",
        "region": "Pantano del Velo",
        "biome_label": "Pantano y agua negra",
        "seed": 8303, "width": 40, "height": 30,
        "density_percent": 13, "wave_percent": 95,
        "first_wave_tick": 3600, "wave_interval_ticks": 4500,
        "camp_first_tick": 5400, "camp_interval_ticks": 6600,
        "dungeon_count": 4, "fauna_cap_bonus": 3,
        "bias": {"elevation": -20, "moisture": 180, "temperature": 20},
        "start_bonus": {5: 40, 6: 5},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks",
                              "mine", "workshop", "watchtower",
                              "defensive_tower", "wall", "gate"),
        "allowed_units": ("guerrero", "arquero", "explorador",
                          "lancero", "caballeria"),
        "objectives": (("dungeons_cleared", 1), ("reveal_percent", 40)),
        "reward": {3: 40, 4: 40},
        "dragon_tick": 0, "dragon_reveal_percent": 0,
    },
    "marca_piedra": {
        "name": "IV. La Marca de Piedra", "region": "Marca de Piedra",
        "biome_label": "Montaña y cantera",
        "seed": 8404, "width": 40, "height": 30,
        "density_percent": 14, "wave_percent": 110,
        "first_wave_tick": 3000, "wave_interval_ticks": 4200,
        "camp_first_tick": 4500, "camp_interval_ticks": 6000,
        "dungeon_count": 4, "fauna_cap_bonus": 2,
        "bias": {"elevation": 70, "moisture": -40, "temperature": -40},
        "start_bonus": {2: 60, 3: 30},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks",
                              "mine", "workshop", "watchtower",
                              "defensive_tower", "wall", "gate",
                              "smithy"),
        "allowed_units": ("guerrero", "arquero", "explorador",
                          "lancero", "caballeria", "mago"),
        "objectives": (("camps_cleared", 1), ("waves_cleared", 2)),
        "reward": {3: 50, 6: 8},
        "dragon_tick": 0, "dragon_reveal_percent": 0,
    },
    "nieve_vigilia": {
        "name": "V. La Nieve de la Vigilia",
        "region": "Nieve de la Vigilia",
        "biome_label": "Nieve y bosque helado",
        "seed": 8505, "width": 48, "height": 36,
        "density_percent": 15, "wave_percent": 125,
        "first_wave_tick": 3000, "wave_interval_ticks": 3900,
        "camp_first_tick": 4500, "camp_interval_ticks": 5400,
        "dungeon_count": 6, "fauna_cap_bonus": 3,
        "bias": {"elevation": 30, "moisture": 40, "temperature": -180},
        "start_bonus": {4: 60, 6: 8},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks",
                              "mine", "workshop", "watchtower",
                              "defensive_tower", "wall", "gate",
                              "smithy"),
        "allowed_units": ("guerrero", "arquero", "explorador",
                          "lancero", "caballeria", "mago"),
        "objectives": (("waves_cleared", 3), ("relics_owned", 1)),
        "reward": {1: 80, 2: 80, 3: 40, 4: 80, 5: 80, 6: 12},
        "dragon_tick": 0, "dragon_reveal_percent": 0,
    },
    "corona_ceniza": {
        "name": "VI. La Corona de Ceniza", "region": "Corona de Ceniza",
        "biome_label": "Volcán, desierto y ceniza",
        "seed": 8606, "width": 48, "height": 36,
        "density_percent": 15, "wave_percent": 130,
        "first_wave_tick": 3600, "wave_interval_ticks": 4200,
        "camp_first_tick": 5400, "camp_interval_ticks": 6000,
        "dungeon_count": 5, "fauna_cap_bonus": 4,
        "bias": {"elevation": 50, "moisture": -120, "temperature": 120},
        "start_bonus": {1: 80, 2: 80, 3: 40, 4: 80, 5: 80, 6: 12},
        "allowed_buildings": ("house", "warehouse", "farm", "barracks",
                              "mine", "workshop", "watchtower",
                              "defensive_tower", "wall", "gate",
                              "smithy"),
        "allowed_units": ("guerrero", "arquero", "explorador",
                          "lancero", "caballeria", "mago"),
        "objectives": (("dragon_defeated", 1),),
        "reward": {4: 300, 6: 30},
        "dragon_tick": 5400, "dragon_reveal_percent": 50,
    },
}

TUTORIAL_EVENTS = (
    "tile_revealed", "flag_placed", "gather_ordered", "house_built",
    "barracks_built", "unit_recruited", "creature_hunted",
    "card_played", "dungeon_entered", "wave_cleared",
)

CONTEXT_HINTS = (
    "first_ambush", "first_boss", "first_relic",
    "dragon_arrived", "dragon_breath",
)

MAX_CARRIED_CARDS = 3
MELEE_TYPES = ("guerrero", "explorador", "lancero", "caballeria")


class CampaignState:
    """Estado persistente de campaña (espejo de campaign_state.gd)."""

    def __init__(self):
        self.unlocked_level_index = 0
        self.completed_levels = []
        self.current_level_id = ""
        self.campaign_completed = False
        self.carried_relics = []
        self.carried_cards = []
        self.pending_bonus = {}
        self.tutorial_step = 0
        self.tutorial_skipped = False
        self.hints_seen = []

    def duplicate_state(self):
        copy = CampaignState()
        copy.unlocked_level_index = self.unlocked_level_index
        copy.completed_levels = list(self.completed_levels)
        copy.current_level_id = self.current_level_id
        copy.campaign_completed = self.campaign_completed
        copy.carried_relics = list(self.carried_relics)
        copy.carried_cards = list(self.carried_cards)
        copy.pending_bonus = dict(self.pending_bonus)
        copy.tutorial_step = self.tutorial_step
        copy.tutorial_skipped = self.tutorial_skipped
        copy.hints_seen = list(self.hints_seen)
        return copy

    def is_unlocked(self, index):
        return 0 <= index <= self.unlocked_level_index \
            and index < len(LEVEL_ORDER)

    def is_completed(self, level_id):
        return level_id in self.completed_levels

    def complete_level(self, level_id, relics, hand, reward):
        first_time = level_id not in self.completed_levels
        if first_time:
            self.completed_levels.append(level_id)
        index = LEVEL_ORDER.index(level_id)
        self.unlocked_level_index = max(
            self.unlocked_level_index,
            min(index + 1, len(LEVEL_ORDER) - 1))
        if index == len(LEVEL_ORDER) - 1:
            self.campaign_completed = True
        self.carried_relics = list(relics)
        self.carried_cards = list(hand[:MAX_CARRIED_CARDS])
        self.pending_bonus = dict(reward)
        return first_time

    def tutorial_active(self):
        return not self.tutorial_skipped \
            and self.tutorial_step < len(TUTORIAL_EVENTS)

    def note_tutorial_event(self, event):
        if not self.tutorial_active():
            return False
        if TUTORIAL_EVENTS[self.tutorial_step] != event:
            return False
        self.tutorial_step += 1
        return True

    def skip_tutorial(self):
        self.tutorial_skipped = True

    def note_hint(self, hint_id):
        if hint_id in self.hints_seen:
            return False
        self.hints_seen.append(hint_id)
        return True


def evaluate_objectives(level_id, metrics):
    """[(kind, target, current, done)] con métricas de la sim."""
    result = []
    for kind, target in LEVELS[level_id]["objectives"]:
        current = int(metrics.get(kind, 0))
        result.append((kind, target, current, current >= target))
    return result


def level_won(level_id, metrics):
    return all(done for *_rest, done
               in evaluate_objectives(level_id, metrics))


def difficulty_score(level_id):
    """Medida comparable de dificultad: tamaño, densidad, oleadas y
    prisa. Debe crecer región a región (probado en tests)."""
    level = LEVELS[level_id]
    area = level["width"] * level["height"]
    return (area * level["density_percent"] * level["wave_percent"]
            // 100 + max(0, 7200 - level["first_wave_tick"]) // 10)


# --- Dragón: reglas puras que aplica SettlementSim -------------------

def dragon_phase(hp, hp_max):
    percent = hp * 100 // hp_max
    if percent <= BOSS_PHASE3_PERCENT:
        return 3
    if percent <= BOSS_PHASE2_PERCENT:
        return 2
    return 1


def dragon_damage_taken(raw, armor, damage_type, source_type, flying):
    """Daño mitigado que recibe Vharok; 0 si el cuerpo a cuerpo
    intenta alcanzarlo en vuelo."""
    if flying and source_type in MELEE_TYPES:
        return 0
    effective = armor
    if flying:
        if damage_type != "magic":
            effective += DRAGON_FLYING_ARMOR_BONUS
    else:
        effective = max(0, armor - DRAGON_GROUNDED_ARMOR_PENALTY)
    return mitigated_damage(raw, effective, damage_type)


def dragon_attacker_bonus(unit_type, flying):
    if unit_type == "lancero" and not flying:
        return DRAGON_LANCER_BONUS
    if unit_type == "arquero":
        return DRAGON_ARCHER_BONUS
    if unit_type == "mago":
        return DRAGON_MAGE_BONUS
    return 0
