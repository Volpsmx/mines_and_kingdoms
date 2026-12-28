class_name CombatSystem
extends RefCounted
## Constantes y reglas puras de combate de Fase 4 (módulo combat).
## Espejo exacto de tests/reference/combat_reference.py. La
## orquestación por tick vive en SettlementSim (como trabajadores y
## fauna); aquí viven la fórmula de daño y las constantes para que
## ningún otro módulo invente números.
##
## Daño exacto: mitigado = max(1, bruto - armadura_efectiva), con
## armadura_efectiva = armadura contra físico y armadura/2 (división
## entera) contra mágico. Contra edificios: bruto + bonus de asedio
## - armadura de edificio (BUILDING_ARMOR), mínimo 1. Todo entero:
## posiciones y alcances en milésimas de casilla, tiempos en ticks.

const COMBAT_RNG_SEED_XOR: int = 0xC04BA7
const RECRUIT_QUEUE_MAX: int = 5
const UPKEEP_PERIOD_TICKS: int = 600
const SEPARATION_MILLI: int = 600
const SEPARATION_PUSH_MILLI: int = 40
const REPATH_TICKS: int = 20
const EXPLORER_REVEAL_PERIOD_TICKS: int = 20
const AMBUSH_RADIUS: int = 3
const AMBUSH_EXPLORER_RADIUS: int = 5
const AMBUSH_DAMAGE: int = 15
const AMBUSH_COMPOSITION: Array[StringName] = [
	&"trasgo", &"trasgo", &"orco",
]
const TOWER_RANGE_MILLI: int = 5000
const TOWER_DAMAGE: int = 18
const TOWER_COOLDOWN_TICKS: int = 15
const TOWER_PROJECTILE_SPEED_MILLI: int = 700
const TOWER_SIGHT_CELLS: int = 6
const WAVE_FIRST_TICK: int = 3600
const WAVE_INTERVAL_TICKS: int = 3600
const WAVE_WARNING_TICKS: int = 600
const WAVE_RETRY_TICKS: int = 100
const WAVE_MIN_CAMP_DISTANCE: int = 10
const WAVE_CLEAR_GOLD_BASE: int = 10
const WAVE_CLEAR_GOLD_PER_WAVE: int = 5
const CAMP_FIRST_TICK: int = 5400
const CAMP_INTERVAL_TICKS: int = 5400
const CAMP_MIN_CAMP_DISTANCE: int = 8
const CAMP_LEASH_CELLS: int = 8
## Botín de campamento despejado (oro 30, alimentos 15).
const CAMP_REWARD: Dictionary = {4: 30, 5: 15}
const BOSS_WAVE: int = 5
const BOSS_PHASE2_PERCENT: int = 60
const BOSS_PHASE3_PERCENT: int = 30
const BOSS_CALL_COUNT: int = 4
const BOSS_SLAM_PERIOD_TICKS: int = 120
const BOSS_SLAM_TELEGRAPH_TICKS: int = 20
const BOSS_SLAM_RADIUS_MILLI: int = 2000
const BOSS_SLAM_DAMAGE: int = 35
## Recompensa de Vorath (también es su botín en BossCatalog).
const BOSS_REWARD: Dictionary = {3: 30, 4: 120, 5: 40, 6: 10}
## Dragón de campaña (Fase 8): Vharok, la Corona de Ceniza.
## Ciclo vuelo/tierra, aliento telegrafiado, llamada por fases y
## debilidades tácticas reales (ver SettlementSim._damage_enemy y
## _dragon_damage_bonus). Espejo en campaign_reference.py.
const DRAGON_GROUNDED_TICKS: int = 180
const DRAGON_FLIGHT_TICKS: int = 120
const DRAGON_BREATH_PERIOD_TICKS: int = 150
const DRAGON_BREATH_FURY_PERIOD_TICKS: int = 90
const DRAGON_BREATH_TELEGRAPH_TICKS: int = 25
const DRAGON_BREATH_RADIUS_MILLI: int = 2600
const DRAGON_BREATH_DAMAGE: int = 55
const DRAGON_BREATH_BUILDING_DAMAGE: int = 45
const DRAGON_LAND_RADIUS_MILLI: int = 1800
const DRAGON_LAND_DAMAGE: int = 25
const DRAGON_CALL_PHASE2: Array[StringName] = [
	&"trasgo", &"trasgo", &"orco", &"esqueleto",
]
const DRAGON_CALL_PHASE3: Array[StringName] = [
	&"orco", &"arana", &"bestia",
]
const DRAGON_FURY_DAMAGE_BONUS: int = 12
const DRAGON_GROUNDED_ARMOR_PENALTY: int = 3
const DRAGON_FLYING_ARMOR_BONUS: int = 3
const DRAGON_LANCER_BONUS: int = 18
const DRAGON_ARCHER_BONUS: int = 8
const DRAGON_MAGE_BONUS: int = 6
const DRAGON_REWARD: Dictionary = {3: 60, 4: 300, 5: 80, 6: 30}
const SPIDER_SLOW_TICKS: int = 40
const SPIDER_POISON_TICKS: int = 40
const SPIDER_POISON_PERIOD_TICKS: int = 10
const SPIDER_POISON_DAMAGE: int = 1
const CHARGE_TICKS: int = 15
const CHARGE_BONUS: int = 12
const BEAST_CHARGE_TICKS: int = 12
const BEAST_CHARGE_BONUS: int = 10
const LANCER_BONUS: int = 10
const MAGE_AOE_RADIUS_MILLI: int = 1500
const FLEE_HP_PERCENT: int = 25

## Armadura por edificio contra daño de asedio.
const BUILDING_ARMOR: Dictionary = {
	&"command_center": 2, &"house": 0, &"warehouse": 1, &"farm": 0,
	&"mine": 1, &"barracks": 2, &"defensive_tower": 2, &"wall": 3,
	&"workshop": 0, &"smithy": 1, &"watchtower": 1, &"gate": 2,
}


static func mitigated_damage(raw: int, armor: int,
		damage_type: StringName = &"physical") -> int:
	var effective: int = armor / 2 if damage_type == &"magic" else armor
	return maxi(1, raw - effective)


static func building_damage(raw: int, siege_bonus: int,
		building_id: StringName, extra_armor: int = 0) -> int:
	return maxi(1, raw + siege_bonus
			- int(BUILDING_ARMOR.get(building_id, 0)) - extra_armor)


static func chebyshev_cells(a: int, b: int, width: int) -> int:
	return maxi(absi(a % width - b % width),
			absi(a / width - b / width))


static func dist2_milli(ax: int, ay: int, bx: int, by: int) -> int:
	return (ax - bx) * (ax - bx) + (ay - by) * (ay - by)


## Raíz cuadrada entera exacta (sin floats en la lógica).
static func isqrt(value: int) -> int:
	if value <= 0:
		return 0
	var x: int = value
	var y: int = (x + 1) / 2
	while y < x:
		x = y
		y = (x + value / x) / 2
	return x
