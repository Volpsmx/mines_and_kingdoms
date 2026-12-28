class_name SettlementSim
extends RefCounted
## Orquestador puro del asentamiento (Fases 3-5): economía,
## construcción, trabajadores, fauna, ejército, combate, enemigos,
## oleadas, primer jefe, mazmorras con expedición, cartas, reliquias,
## progresión y puerta de muralla sobre el mundo de Fase 2. Sin nodos; la
## presentación avanza tick() con acumulador de tiempo fijo
## (TICKS_PER_SECOND pasos por segundo de juego) y reenvía las señales
## a EventBus. Todo entero: posiciones en milésimas de casilla, sin
## floats en la lógica. Balance provisional según la spec de Fase 3.
## Comportamiento alineado con el espejo ejecutado
## tests/reference/settlement_reference.py.
##
## Invariante numérico: los números son siempre los peligros
## adyacentes reales. La torre de vigilancia y el explorador solo
## revelan casillas ocultas seguras. Fase 4 añade reveal_cell: un
## peligro revelado con ejército en radio se convierte en emboscada
## (el peligro sale del tablero y los números se recalculan exactos);
## sin ejército, revelar un peligro sigue siendo derrota.
##
## "Adyacente" sin calificar son las 4 ortogonales (trabajar, entregar,
## spawn, salir de un edificio, blocks_path); solo la mina usa las 8 y
## la torre de vigilancia el radio Chebyshev 3, como dice la spec.
##
## Órdenes: devuelven Array [ok: bool, reason: StringName]; reason es
## &"ok" si ok. Motivos de colocación: los de PlacementValidator, en su
## orden exacto. Fase 5: entradas de mazmorra deterministas por
## semilla (3/5/8 según área) con interior persistente por semilla
## derivada; una expedición activa de hasta 6 unidades (las mismas
## MilitaryUnit: si mueren dentro, mueren) mientras el mundo exterior
## sigue tickeando. Cartas: mazo de 28, mano 2/5, draft 1 de 3 tras
## oleada/campamento/mazmorra/jefe con cola. Reliquias: 8 únicas de
## guardianes/Vorath. Renombre/objetivos y XP de unidad 1..5. Puerta
## de muralla: pathfinding por facción (el jugador pasa construida;
## enemigos/fauna no; en obra bloquea a todos). Motivos de Fase 5 en
## los contratos de src/dungeons, src/cards, src/relics y
## src/progression. Otros motivos: unknown_instance, unknown_worker,
## out_of_bounds, no_deposit, not_discovered, not_revealed,
## not_transitable, no_path, not_built, not_damaged, max_level,
## already_upgrading, cannot_afford, population_cap,
## cannot_demolish_command_center, no_command_center, invalid_amount,
## not_producer (solo order_work_at, API extra sin espejo).
##
## Fauna cazable (addendum de Fase 3; catálogo/Creature/constantes en
## src/enemies/, espejo en tests/reference/fauna_reference.py): las
## criaturas extrañas aparecen de forma controlada en zona descubierta
## y se cazan con tareas HUNT conectadas a la economía (botín al
## banco); no es el combate militar de Fase 4. Decisiones del espejo:
## semilla fauna_rng = world.seed_value ^ 0xFA07A; spawn_creature (API
## de depuración) emite creature_spawned, sin tope, depósito =
## occupied, motivos unknown_creature, out_of_bounds, not_discovered,
## not_transitable, invalid_biome, too_close_to_camp, occupied. Los
## muertos (criaturas y trabajadores) quedan registrados con
## alive = false y hp recortado a 0; población, alimentos y asignación
## cuentan solo vivos. El cazador en WORKING sigue a la presa hacia su
## casilla mientras el contador de ataque corre (si no, las presas que
## huyen serían incazables); solo si al empezar su actualización ya no
## está adyacente se reinicia el contador y persigue. Objetivo de zona
## = criatura viva más cercana a la casilla de la zona; si sale del
## radio se busca otra y sin presas la tarea se completa en limpieza.
## Repetir órdenes de caza no duplica: sube la prioridad a 10.
##
## El constructor espera el mundo ya revelado en la zona inicial
## (start_cell revelada y registrada, como hace la presentación de
## Fase 2): coloca el centro de mando en start_cell y los trabajadores
## iniciales en adyacentes transitables de menor índice. Si faltan
## adyacentes transitables, los restantes nacen sobre el centro.

signal resources_changed
signal building_placed(instance_id: int, cell_idx: int)
signal building_completed(instance_id: int, cell_idx: int)
signal building_destroyed(instance_id: int, cell_idx: int)
signal worker_trained(worker_id: int)
signal task_completed(worker_id: int, task_id: int)
signal task_failed(worker_id: int, task_id: int, reason: StringName)
signal creature_spawned(creature_id: int, type_id: StringName,
		cell_idx: int)
signal creature_hunted(creature_id: int, type_id: StringName)
signal worker_died(worker_id: int)
signal unit_recruited(unit_id: int, type_id: StringName,
		barracks_id: int)
signal unit_died(unit_id: int, type_id: StringName, cell_idx: int)
signal enemy_spawned(enemy_id: int, type_id: StringName, cell_idx: int)
signal enemy_died(enemy_id: int, type_id: StringName, cell_idx: int)
signal enemy_escaped(enemy_id: int, type_id: StringName)
signal structure_under_attack(instance_id: int, cell_idx: int)
signal wave_warning(wave_index: int, ticks_left: int)
signal wave_started(wave_index: int, enemy_count: int)
signal wave_cleared(wave_index: int)
signal wave_delayed(wave_index: int)
signal camp_spawned(camp_id: int, cell_idx: int, guard_count: int)
signal camp_cleared(camp_id: int)
signal boss_phase_changed(boss_id: StringName, phase: int)
signal boss_defeated(boss_id: StringName)
signal boss_slam_telegraphed(cell_idx: int)
signal boss_slam(cell_idx: int)
signal ambush(cell_idx: int, unit_id: int)
signal explorer_revealed(unit_id: int, revealed_count: int)
## Fase 5: hechos para presentación (reenviar a EventBus).
signal dungeon_entered(dungeon_id: int, unit_ids: Array)
signal dungeon_unit_exited(unit_id: int)
signal dungeon_exited(dungeon_id: int, reason: StringName)
signal dungeon_wipe(dungeon_id: int)
signal dungeon_cleared(dungeon_id: int)
signal dungeon_enemy_died(enemy_id: int, type_id: StringName)
signal dungeon_chest_looted(chest_id: int, loot: Dictionary)
signal dungeon_trap_triggered(trap_id: int, trap_type: StringName,
		unit_id: int)
signal dungeon_trap_disabled(trap_id: int)
signal dungeon_guardian_phase(phase: int)
signal dungeon_guardian_called(count: int)
signal dungeon_guardian_slam_telegraphed(cell_idx: int)
signal dungeon_guardian_slam(cell_idx: int)
signal draft_started(source: StringName, options: Array)
signal card_chosen(card_id: StringName)
signal card_discarded(card_id: StringName)
signal card_drawn(card_id: StringName)
signal card_played(card_id: StringName)
signal relic_acquired(relic_id: StringName)
signal relic_exhausted_reward
signal objective_completed(objective_id: StringName)
signal kingdom_level_up(level: int)
signal unit_level_up(unit_id: int, level: int)
## Fase 8: campaña, tutorial y dragón.
signal campaign_level_completed(level_id: StringName)
signal campaign_level_failed(level_id: StringName)
signal tutorial_advanced(step_index: int)
signal tutorial_skipped
signal context_hint(hint_id: StringName)
signal dragon_arrived(cell_idx: int)
signal dragon_flight_changed(flying: bool)
signal dragon_breath_telegraphed(cell_idx: int)
signal dragon_breath(cell_idx: int)

const TICKS_PER_SECOND: int = 10
const BASE_CAPACITY: int = 200
const FOOD_PERIOD_TICKS: int = 600
const INITIAL_WORKERS: int = 3
const COMMAND_POP: int = 5
const HOUSE_POP: int = 4
const TRAIN_TICKS: int = 100
## Coste de entrenar: alimentos 20, oro 5 (claves ResourceType).
const TRAIN_COST: Dictionary = {5: 20, 4: 5}
## Recursos iniciales: madera 60, piedra 30, hierro 0, oro 20,
## alimentos 40, cristales 0.
const START_RESOURCES: Dictionary = {1: 60, 2: 30, 3: 0, 4: 20, 5: 40, 6: 0}
const GATHER_TICKS_PER_UNIT: int = 10
const GATHER_TICKS_WITH_WORKSHOP: int = 7
const BUILD_MAX_WORKERS: int = 3
const GATHER_MAX_WORKERS: int = 2
const REPAIR_MAX_WORKERS: int = 1
const WORK_AT_SLOTS: int = 1
const REPAIR_HP_PER_TICK: int = 2
const REPAIR_WOOD_EVERY_TICKS: int = 25
const MAX_BUILDING_LEVEL: int = 3
const PRIORITY_PLAYER: int = 10
const PRIORITY_AUTO: int = 5
const PRIORITY_AUTO_GATHER: int = 0
const WATCHTOWER_RADIUS: int = 3

var world: WorldData
var grid: GridData
var game: MinesweeperGame
var registry: DiscoveryRegistry
var bank: ResourceBank
var buildings: Array[BuildingInstance] = []
var workers: Array[Worker] = []
## Criaturas en orden de id creciente, incluidas las muertas
## (alive = false); la presentación filtra las vivas.
var creatures: Array[Creature] = []
## RNG propio de fauna (aparición y deambulación), determinista por
## semilla del mundo; no se mezcla con el de generación.
var fauna_rng: SeededRng
var task_queue: TaskQueue = TaskQueue.new()
## Casilla -> instance_id, para pathfinding y validación.
var building_cells: Dictionary = {}
## Fase 7: caché de casillas de puerta construida. Se invalida al
## crear, retirar o completar un edificio; no viaja en el guardado.
var _gate_cells_cache: Dictionary = {}
var _gate_cells_dirty: bool = true
var tick_count: int = 0
var auto_assign: bool = true
var starving: bool = false
var settlement_defeated: bool = false
## Derivados de los edificios en pie; se recalculan al instante cuando
## un edificio se completa, destruye, demuele o mejora.
var pop_cap: int = 0
var capacity: int = 0
## Trabajadores ordenados aún no aparecidos (incluye el que se está
## entrenando, FIFO: solo avanza el temporizador del primero) y ticks
## restantes del entrenamiento en curso.
var train_queue: int = 0
var train_timer: int = 0

var _next_building_instance_id: int = 1
var _next_worker_id: int = 1
var _next_creature_id: int = 1
var _command_center_id: int = -1
## --- Fase 4: ejército, combate, enemigos, oleadas, jefe ---
## units/enemies/projectiles/camps en orden de id creciente,
## incluidos muertos/huidos (alive = false); la presentación filtra.
var units: Array[MilitaryUnit] = []
var enemies: Array[EnemyUnit] = []
var projectiles: Array[Projectile] = []
var camps: Array[EnemyCamp] = []
## barracks instance_id -> Array de [type_id, ticks_restantes].
var recruit_queues: Dictionary = {}
## defensive_tower instance_id -> enfriamiento restante.
var tower_cooldowns: Dictionary = {}
var combat_rng: SeededRng
var wave_difficulty_percent: int = 100
var military_starving: bool = false
var next_wave_index: int = 1
var active_wave_index: int = 0
var next_wave_tick: int = CombatSystem.WAVE_FIRST_TICK
var wave_warning_announced: bool = false
var wave_enemy_ids: Array[int] = []
var vorath_defeated: bool = false
var camps_spawned: int = 0
var next_camp_tick: int = CombatSystem.CAMP_FIRST_TICK
## Impactos recientes [tick, x, y, kind] solo para presentación.
var impacts: Array = []
var _next_unit_id: int = 1
var _next_enemy_id: int = 1
var _next_projectile_id: int = 1
var _next_camp_id: int = 1
## --- Fase 5: mazmorras, cartas, reliquias, progresión ---
## dungeons: dungeon_id -> DungeonInstance (entrada + interior
## perezoso persistente). active_expedition: Expedition o null.
var dungeons: Dictionary = {}
var active_expedition: Expedition = null
var card_rng: SeededRng
var deck: Array[StringName] = []
var hand: Array[StringName] = []
var discard_pile: Array[StringName] = []
## {source: StringName, options: Array[StringName]} o {} si no hay.
var active_draft: Dictionary = {}
var draft_queue: Array[StringName] = []
## Modificadores temporales: Array de {kind, magnitude, expires_tick}.
var active_modifiers: Array = []
var relic_order: Array[StringName] = []
var relics_owned: Array[StringName] = []
var renown: int = 0
var completed_objectives: Array[StringName] = []
var waves_cleared_count: int = 0
var camps_cleared_count: int = 0
var dungeons_cleared_count: int = 0
## --- Fase 8: campaña, tutorial, dragón y contadores de métricas ---
## campaign es null en modo libre. allowed_* vacíos = todo permitido.
var campaign: CampaignState = null
var campaign_level_id: StringName = &""
var campaign_outcome: StringName = &""  # "" / victory / defeat
var allowed_buildings: Array = []
var allowed_units: Array = []
var dungeon_count_override: int = -1
var fauna_cap_bonus: int = 0
var wave_interval_ticks: int = CombatSystem.WAVE_INTERVAL_TICKS
var camp_interval_ticks: int = CombatSystem.CAMP_INTERVAL_TICKS
var dragon_tick: int = 0
var dragon_reveal_percent: int = 0
var dragon_spawned: bool = false
var dragon_defeated: bool = false
var buildings_completed_count: int = 0
var units_recruited_count: int = 0
var cards_played_count: int = 0
var creatures_hunted_count: int = 0
var flags_placed_count: int = 0
var gather_orders_count: int = 0
var dungeons_entered_count: int = 0


func _init(world_in: WorldData, grid_in: GridData,
		game_in: MinesweeperGame, registry_in: DiscoveryRegistry,
		wave_difficulty_percent_in: int = 100,
		campaign_config: Dictionary = {}) -> void:
	world = world_in
	grid = grid_in
	game = game_in
	registry = registry_in
	wave_difficulty_percent = wave_difficulty_percent_in
	fauna_rng = SeededRng.new(
			world.seed_value ^ FaunaCatalog.FAUNA_RNG_SEED_XOR)
	combat_rng = SeededRng.new(
			world.seed_value ^ CombatSystem.COMBAT_RNG_SEED_XOR)
	bank = ResourceBank.new(START_RESOURCES, BASE_CAPACITY)
	bank.resources_changed.connect(_on_bank_resources_changed)
	card_rng = SeededRng.new(
			world.seed_value ^ CardCatalog.CARD_RNG_SEED_XOR)
	deck = CardCatalog.build_deck(card_rng)
	for i: int in range(CardCatalog.INITIAL_HAND):
		hand.append(deck.pop_back())
	var relic_rng: SeededRng = SeededRng.new(
			world.seed_value ^ RelicCatalog.RELIC_RNG_SEED_XOR)
	relic_order.assign(RelicCatalog.ORDER)
	for i: int in range(relic_order.size() - 1, 0, -1):
		var j: int = relic_rng.randbelow(i + 1)
		var tmp: StringName = relic_order[i]
		relic_order[i] = relic_order[j]
		relic_order[j] = tmp
	_apply_campaign_config(campaign_config)
	_place_dungeon_entrances()
	var center: BuildingInstance = _create_building_instance(
			&"command_center", world.start_cell,
			BuildingInstance.STATE_BUILT)
	_command_center_id = center.instance_id
	_recalc_derived()
	var spawn_cells: PackedInt32Array = _adjacent_transitable_cells(
			world.start_cell)
	for i: int in range(INITIAL_WORKERS):
		if i < spawn_cells.size():
			_spawn_worker(spawn_cells[i])
		else:
			_spawn_worker(world.start_cell)


func _on_bank_resources_changed() -> void:
	resources_changed.emit()

## Aplica la configuración de nivel de campaña (Fase 8) antes de
## colocar mazmorras y centro de mando: desbloqueos, modificadores
## reales (oleadas, campamentos, mazmorras, fauna, recursos),
## reliquias/cartas que viajan y programación del dragón.
func _apply_campaign_config(config: Dictionary) -> void:
	if config.is_empty():
		return
	campaign_level_id = StringName(config.get("level_id", &""))
	campaign = config.get("campaign_state", null)
	if campaign != null:
		campaign.current_level_id = campaign_level_id
	allowed_buildings = (config.get("allowed_buildings", []) as Array) \
			.duplicate()
	allowed_units = (config.get("allowed_units", []) as Array) \
			.duplicate()
	dungeon_count_override = int(config.get("dungeon_count", -1))
	fauna_cap_bonus = int(config.get("fauna_cap_bonus", 0))
	next_wave_tick = int(config.get("first_wave_tick", next_wave_tick))
	wave_interval_ticks = int(config.get("wave_interval_ticks",
			wave_interval_ticks))
	next_camp_tick = int(config.get("camp_first_tick", next_camp_tick))
	camp_interval_ticks = int(config.get("camp_interval_ticks",
			camp_interval_ticks))
	dragon_tick = int(config.get("dragon_tick", 0))
	dragon_reveal_percent = int(config.get("dragon_reveal_percent", 0))
	var bonus: Dictionary = config.get("start_bonus", {})
	var resources: Array = bonus.keys()
	resources.sort()
	for resource in resources:
		bank.add(int(resource), int(bonus[resource]))
	if campaign != null:
		for relic_id in campaign.carried_relics:
			var rid: StringName = StringName(relic_id)
			if RelicCatalog.has_relic(rid) \
					and not relics_owned.has(rid):
				relics_owned.append(rid)
		for card_id in campaign.carried_cards:
			var cid: StringName = StringName(card_id)
			if CardCatalog.has_card(cid) \
					and hand.size() < CardCatalog.HAND_LIMIT:
				deck.erase(cid)
				hand.append(cid)


func is_campaign() -> bool:
	return campaign != null and campaign_level_id != &""


func building_locked_by_campaign(building_id: StringName) -> bool:
	return is_campaign() and not allowed_buildings.is_empty() \
			and not allowed_buildings.has(building_id)


func unit_locked_by_campaign(type_id: StringName) -> bool:
	return is_campaign() and not allowed_units.is_empty() \
			and not allowed_units.has(type_id)


## Porcentaje entero de casillas seguras jugables reveladas.
func reveal_percent() -> int:
	var total: int = game.total_safe()
	if total <= 0:
		return 100
	return game.revealed_safe * 100 / total


func campaign_metric(kind: StringName) -> int:
	match kind:
		&"reveal_percent":
			return reveal_percent()
		&"buildings_built":
			return buildings_completed_count
		&"waves_cleared":
			return waves_cleared_count
		&"camps_cleared":
			return camps_cleared_count
		&"dungeons_cleared":
			return dungeons_cleared_count
		&"relics_owned":
			return relics_owned.size()
		&"dragon_defeated":
			return 1 if dragon_defeated else 0
		&"units_alive":
			return alive_units().size()
	return 0


## Estado de objetivos del nivel para HUD/mapa.
func campaign_status() -> Dictionary:
	if not is_campaign():
		return {"active": false, "objectives": [],
				"outcome": campaign_outcome}
	var level: Dictionary = CampaignCatalog.get_level(campaign_level_id)
	var objectives: Array = []
	for objective in level.get("objectives", []):
		var kind: StringName = StringName(objective["kind"])
		var target: int = int(objective["target"])
		var current: int = campaign_metric(kind)
		objectives.append({
			"kind": kind, "target": target, "current": current,
			"done": current >= target,
			"label": CampaignCatalog.objective_label(kind, target),
		})
	return {"active": true, "level_id": campaign_level_id,
			"objectives": objectives, "outcome": campaign_outcome}


## Victoria: todos los objetivos. Derrota: centro caído o tablero
## perdido. Al completar se desbloquea la siguiente región y se
## guarda lo que viaja (reliquias, hasta 3 cartas, recompensa).
func _campaign_check() -> void:
	if not is_campaign() or campaign_outcome != &"":
		return
	if settlement_defeated \
			or game.status == MinesweeperGame.Status.LOST:
		campaign_outcome = &"defeat"
		campaign_level_failed.emit(campaign_level_id)
		return
	var status: Dictionary = campaign_status()
	for objective in status["objectives"]:
		if not bool(objective["done"]):
			return
	campaign_outcome = &"victory"
	var level: Dictionary = CampaignCatalog.get_level(campaign_level_id)
	campaign.complete_level(campaign_level_id,
			Array(relics_owned), Array(hand),
			level.get("reward", {}))
	campaign_level_completed.emit(campaign_level_id)


## Tutorial: avanza solo con la acción real del paso actual.
## Avanza el tutorial con la acción real y, en cascada, acredita
## pasos posteriores que el jugador ya hizo fuera de orden (p. ej.
## construyó la casa antes de que tocara recolectar): nadie queda
## bloqueado esperando repetir una acción ya hecha.
func _note_tutorial(event: StringName) -> void:
	if campaign == null:
		return
	var advanced: bool = campaign.note_tutorial_event(event)
	while campaign.tutorial_active() and _tutorial_step_satisfied(
			StringName(CampaignCatalog.tutorial_step(
					campaign.tutorial_step).get("event", &""))):
		campaign.tutorial_step += 1
		advanced = true
	if advanced:
		tutorial_advanced.emit(campaign.tutorial_step)


## ¿El paso ya está cumplido por el estado real? tile_revealed no
## se acredita en cascada: el campamento fundado ya revela casillas
## y el paso debe enseñar a revelar de verdad.
func _tutorial_step_satisfied(event: StringName) -> bool:
	match event:
		&"flag_placed":
			return flags_placed_count > 0
		&"gather_ordered":
			return gather_orders_count > 0
		&"house_built", &"barracks_built":
			var wanted: StringName = &"house" \
					if event == &"house_built" else &"barracks"
			for building: BuildingInstance in buildings:
				if building.building_id == wanted \
						and building.is_built() and building.hp > 0:
					return true
			return false
		&"unit_recruited":
			return units_recruited_count > 0
		&"creature_hunted":
			return creatures_hunted_count > 0
		&"card_played":
			return cards_played_count > 0
		&"dungeon_entered":
			return dungeons_entered_count > 0
		&"wave_cleared":
			return waves_cleared_count > 0
	return false


func note_flag_placed() -> void:
	flags_placed_count += 1
	_note_tutorial(&"flag_placed")


func skip_tutorial() -> void:
	if campaign != null and not campaign.tutorial_skipped:
		campaign.skip_tutorial()
		tutorial_skipped.emit()


## Ayuda contextual de una sola vez por campaña.
func _note_hint(hint_id: StringName) -> void:
	if campaign != null and campaign.note_hint(hint_id):
		context_hint.emit(hint_id)


# --- Consultas para la presentación -------------------------------------

func get_building(instance_id: int) -> BuildingInstance:
	for building: BuildingInstance in buildings:
		if building.instance_id == instance_id:
			return building
	return null


func building_at_cell(cell_idx: int) -> BuildingInstance:
	if building_cells.has(cell_idx):
		return get_building(int(building_cells[cell_idx]))
	return null


func command_center() -> BuildingInstance:
	return get_building(_command_center_id)


func get_worker(worker_id: int) -> Worker:
	for worker: Worker in workers:
		if worker.worker_id == worker_id:
			return worker
	return null


func get_creature(creature_id: int) -> Creature:
	for creature: Creature in creatures:
		if creature.creature_id == creature_id:
			return creature
	return null


## Criaturas vivas en orden de id (las muertas quedan registradas).
func alive_creatures() -> Array[Creature]:
	var result: Array[Creature] = []
	for creature: Creature in creatures:
		if creature.alive:
			result.append(creature)
	return result


## Tope efectivo de fauna: min(12, 2 + descubiertas_jugables // 120),
## donde descubiertas_jugables = descubiertas no bloqueadas.
func fauna_cap() -> int:
	var discovered_playable: int = 0
	for idx: int in range(world.cell_count()):
		if world.blocked[idx] == 0 and registry.is_discovered(idx):
			discovered_playable += 1
	return mini(FaunaCatalog.FAUNA_MAX_CREATURES + fauna_cap_bonus,
			2 + discovered_playable / 120 + fauna_cap_bonus)


func _alive_worker_count() -> int:
	var count: int = 0
	for worker: Worker in workers:
		if worker.alive:
			count += 1
	return count


## Población = trabajadores vivos + cola de entrenamiento +
## población militar (unidades vivas y en cola, con su pop_cost).
func population() -> int:
	return _alive_worker_count() + train_queue + military_population()


func military_population() -> int:
	var total: int = 0
	for unit: MilitaryUnit in units:
		if unit.alive:
			total += UnitCatalog.pop_cost_of(unit.type_id)
	for barracks_id in recruit_queues.keys():
		var queue: Array = recruit_queues[barracks_id]
		for item in queue:
			var entry: Array = item
			total += UnitCatalog.pop_cost_of(
					StringName(entry[0]))
	return total


## Alimentos por periodo (600 ticks) del ejército en pie.
func military_upkeep() -> int:
	var total: int = 0
	for unit: MilitaryUnit in units:
		if unit.alive:
			total += UnitCatalog.upkeep_of(unit.type_id)
	return total


func get_unit(unit_id: int) -> MilitaryUnit:
	for unit: MilitaryUnit in units:
		if unit.unit_id == unit_id:
			return unit
	return null


func get_enemy(enemy_id: int) -> EnemyUnit:
	for enemy: EnemyUnit in enemies:
		if enemy.enemy_id == enemy_id:
			return enemy
	return null


func alive_units() -> Array[MilitaryUnit]:
	var result: Array[MilitaryUnit] = []
	for unit: MilitaryUnit in units:
		if unit.alive:
			result.append(unit)
	return result


## Unidades vivas en el mapa principal (fuera de mazmorra).
func exterior_units() -> Array[MilitaryUnit]:
	var result: Array[MilitaryUnit] = []
	for unit: MilitaryUnit in units:
		if unit.alive and not unit.in_dungeon:
			result.append(unit)
	return result


## Casillas con puerta de muralla construida (Fase 5).
func gate_cells() -> Dictionary:
	if _gate_cells_dirty:
		_gate_cells_cache = {}
		for building: BuildingInstance in buildings:
			if building.building_id == &"gate" \
					and building.is_built():
				_gate_cells_cache[building.cell_idx] = true
		_gate_cells_dirty = false
	return _gate_cells_cache


func alive_enemies() -> Array[EnemyUnit]:
	var result: Array[EnemyUnit] = []
	for enemy: EnemyUnit in enemies:
		if enemy.alive:
			result.append(enemy)
	return result


func boss() -> EnemyUnit:
	for enemy: EnemyUnit in enemies:
		if enemy.alive and enemy.is_boss():
			return enemy
	return null


func recruit_queue_count(barracks_id: int = -1) -> int:
	if barracks_id >= 0:
		var queue: Array = recruit_queues.get(barracks_id, [])
		return queue.size()
	var total: int = 0
	for key in recruit_queues.keys():
		var queue: Array = recruit_queues[key]
		total += queue.size()
	return total


func training_queue_count() -> int:
	return train_queue


func has_workshop() -> bool:
	for building: BuildingInstance in buildings:
		if building.building_id == &"workshop" and building.is_built():
			return true
	return false


func gather_ticks_per_unit() -> int:
	var base: int = GATHER_TICKS_WITH_WORKSHOP if has_workshop() \
			else GATHER_TICKS_PER_UNIT
	return maxi(1, base - _modifier(&"gather_reduction"))


## Alias con el nombre del espejo Python.
func gather_ticks() -> int:
	return gather_ticks_per_unit()


## Transitable por facción: el jugador pasa por puertas construidas;
## enemigos y fauna hostil (&"hostile"), no.
func is_transitable_cell(cell_idx: int,
		faction: StringName = &"player") -> bool:
	var gates: Dictionary = gate_cells() if faction == &"player" \
			else {}
	return Pathfinder.is_transitable(world, grid, registry,
			building_cells, cell_idx, gates)


func _find_path(start: int, goal: int, goal_adjacent_ok: bool = false,
		faction: StringName = &"player") -> Dictionary:
	var gates: Dictionary = gate_cells() if faction == &"player" \
			else {}
	return Pathfinder.find_path(world, grid, registry, building_cells,
			start, goal, goal_adjacent_ok, gates)


## Motivo de rechazo de una colocación, o &"" si es válida. Para el
## fantasma de construcción sin cobrar nada.
func placement_reason(building_id: StringName,
		cell_idx: int) -> StringName:
	# Fase 5: no se construye sobre una entrada de mazmorra (motivo
	# tras unknown_building/not_buildable/out_of_bounds).
	if not BuildingCatalog.has_building(building_id):
		return &"unknown_building"
	if not BuildingCatalog.is_buildable(building_id):
		return &"not_buildable"
	if building_locked_by_campaign(building_id):
		return &"locked_by_campaign"
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return &"out_of_bounds"
	for dungeon_id in dungeons.keys():
		var dungeon: DungeonInstance = dungeons[dungeon_id]
		if dungeon.cell == cell_idx:
			return &"dungeon_entrance"
	return PlacementValidator.validate(world, grid, registry,
			building_cells, buildings, bank, building_id, cell_idx)


func validate_placement(building_id: StringName,
		cell_idx: int) -> StringName:
	return placement_reason(building_id, cell_idx)


func can_place_building(building_id: StringName, cell_idx: int) -> Array:
	var reason: StringName = placement_reason(building_id, cell_idx)
	if reason == &"":
		return [true, &"ok"]
	return [false, reason]


# --- Órdenes -------------------------------------------------------------
# Una orden repetida sobre el mismo objetivo (gather/repair/build) no
# duplica la tarea: sube su prioridad a 10 y devuelve ok.

## Cobra el coste, marca la casilla OCCUPIED, crea la obra en estado
## site y su tarea build automática de prioridad 5. Los efectos del
## edificio no aplican hasta completarse.
func place_building(building_id: StringName, cell_idx: int) -> Array:
	var reason: StringName = placement_reason(building_id, cell_idx)
	if reason != &"":
		return [false, reason]
	if not bank.spend(BuildingCatalog.cost_of(building_id)):
		return [false, &"cannot_afford"]
	var building: BuildingInstance = _create_building_instance(
			building_id, cell_idx, BuildingInstance.STATE_SITE)
	task_queue.create_task(WorkerTask.Type.BUILD, PRIORITY_AUTO,
			BUILD_MAX_WORKERS, cell_idx, building.instance_id)
	building_placed.emit(building.instance_id, cell_idx)
	return [true, &"ok"]


## Demuele un edificio propio (nunca el centro de mando). Emite
## building_destroyed y reembolsa floor(coste_base / 2) por recurso,
## tras recalcular la capacidad resultante. En obra también cancela
## su tarea.
func demolish_building(instance_id: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	if building.building_id == &"command_center":
		return [false, &"cannot_demolish_command_center"]
	_remove_building(building, true)
	return [true, &"ok"]


## Mejora a nivel+1: coste = coste_base * nivel actual, trabajo = el
## build_work base. El edificio sigue built con los efectos del nivel
## viejo hasta completar. Una sola obra/mejora activa por edificio. El
## centro de mando tiene max_level 1: no es mejorable en Fase 3.
func order_upgrade(instance_id: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	if not building.is_built():
		return [false, &"not_built"]
	if building.level >= BuildingCatalog.max_level_of(
			building.building_id):
		return [false, &"max_level"]
	if building.upgrading:
		return [false, &"already_upgrading"]
	var cost: Dictionary = BuildingCatalog.upgrade_cost(
			building.building_id, building.level)
	if not bank.spend(cost):
		return [false, &"cannot_afford"]
	building.upgrading = true
	building.upgrade_progress = 0
	building.upgrade_work = BuildingCatalog.build_work_of(
			building.building_id)
	task_queue.create_task(WorkerTask.Type.BUILD, PRIORITY_PLAYER,
			BUILD_MAX_WORKERS, building.cell_idx, building.instance_id,
			true)
	return [true, &"ok"]


## Clic en obra: sube la prioridad de su tarea build a 10 (o la crea si
## no existía y hay obra activa).
func order_build(instance_id: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	var task: WorkerTask = task_queue.find_open_task(
			WorkerTask.Type.BUILD, -1, instance_id)
	if task == null:
		if building.is_built() and not building.upgrading:
			return [false, &"not_built"]
		task_queue.create_task(WorkerTask.Type.BUILD, PRIORITY_PLAYER,
				BUILD_MAX_WORKERS, building.cell_idx, instance_id,
				building.upgrading)
	else:
		task.priority = PRIORITY_PLAYER
	return [true, &"ok"]


## Orden de recolectar un depósito descubierto, revelado y con cantidad.
func order_gather(cell_idx: int) -> Array:
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not registry.is_discovered(cell_idx):
		return [false, &"not_discovered"]
	if world.resources[cell_idx] == WorldData.ResourceType.NONE \
			or world.resource_amounts[cell_idx] <= 0:
		return [false, &"no_deposit"]
	if grid.states[cell_idx] != GridData.TileState.REVEALED:
		return [false, &"not_revealed"]
	var task: WorkerTask = task_queue.find_open_task(
			WorkerTask.Type.GATHER, cell_idx, -1)
	if task == null:
		task_queue.create_task(WorkerTask.Type.GATHER, PRIORITY_PLAYER,
				GATHER_MAX_WORKERS, cell_idx, -1)
	else:
		task.priority = PRIORITY_PLAYER
	gather_orders_count += 1
	_note_tutorial(&"gather_ordered")
	return [true, &"ok"]


func order_repair(instance_id: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	if not building.is_built():
		return [false, &"not_built"]
	if building.hp >= building.hp_max:
		return [false, &"not_damaged"]
	var task: WorkerTask = task_queue.find_open_task(
			WorkerTask.Type.REPAIR, -1, instance_id)
	if task == null:
		task_queue.create_task(WorkerTask.Type.REPAIR, PRIORITY_PLAYER,
				REPAIR_MAX_WORKERS, building.cell_idx, instance_id)
	else:
		task.priority = PRIORITY_PLAYER
	return [true, &"ok"]


## API extra sin espejo: recrea o refuerza el puesto de un productor en
## pie (la tarea automática se crea al completarse el edificio).
func order_work_at(instance_id: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	if not building.is_built():
		return [false, &"not_built"]
	if not BuildingCatalog.is_producer(building.building_id):
		return [false, &"not_producer"]
	var task: WorkerTask = task_queue.find_open_task(
			WorkerTask.Type.WORK_AT, -1, instance_id)
	if task == null:
		task_queue.create_task(WorkerTask.Type.WORK_AT, PRIORITY_PLAYER,
				WORK_AT_SLOTS, building.cell_idx, instance_id)
	else:
		task.priority = PRIORITY_PLAYER
	return [true, &"ok"]


## Mueve un trabajador concreto a una casilla transitable. Desasigna su
## tarea actual (queda abierta, salvo si era move, que se cancela con
## task_failed "stopped") y le asigna el movimiento directamente.
func order_move(worker_id: int, cell_idx: int) -> Array:
	var worker: Worker = get_worker(worker_id)
	if worker == null or not worker.alive:
		return [false, &"unknown_worker"]
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if cell_idx != worker.cell_idx and not is_transitable_cell(cell_idx):
		return [false, &"not_transitable"]
	var route: Dictionary = _find_path(worker.cell_idx, cell_idx, false)
	if int(route["cost"]) < 0:
		return [false, &"no_path"]
	_detach_for_order(worker)
	worker.fleeing = false
	var task: WorkerTask = task_queue.create_task(WorkerTask.Type.MOVE,
			PRIORITY_PLAYER, 1, cell_idx, -1)
	task.assigned_worker_ids.append(worker.worker_id)
	worker.task_id = task.task_id
	worker.state = Worker.State.MOVING
	var path: PackedInt32Array = route["path"]
	worker.path = path
	worker.gather_counter = 0
	worker.dropoff_building_id = -1
	worker.inside_building_id = -1
	return [true, &"ok"]


## Detiene un trabajador: si su tarea era move se cancela con
## task_failed "stopped"; cualquier otra vuelve a abierta (también
## work_at: la asignación puede reasignarla al siguiente tick). Queda
## IDLE donde está; si su casilla contiene un edificio sale a la
## adyacente (4) transitable de menor índice si existe.
func order_stop_worker(worker_id: int) -> Array:
	var worker: Worker = get_worker(worker_id)
	if worker == null or not worker.alive:
		return [false, &"unknown_worker"]
	_detach_for_order(worker)
	if building_cells.has(worker.cell_idx):
		var exits: PackedInt32Array = _adjacent_transitable_cells(
				worker.cell_idx)
		if exits.size() > 0:
			worker.set_position_to_cell(exits[0], world.width)
	return [true, &"ok"]


## Entrena un trabajador: valida población (contando la cola) y coste,
## cobra al ordenar y encola FIFO.
func order_train_worker() -> Array:
	if command_center() == null:
		return [false, &"no_command_center"]
	if population() >= pop_cap:
		return [false, &"population_cap"]
	if not bank.spend(TRAIN_COST):
		return [false, &"cannot_afford"]
	if train_queue == 0:
		train_timer = TRAIN_TICKS
	train_queue += 1
	return [true, &"ok"]


func set_auto_assign(enabled: bool) -> Array:
	auto_assign = enabled
	return [true, &"ok"]


## Daña un edificio; si hp llega a 0 se destruye (libera casilla,
## cancela tareas, recalcula derivados; si era el centro de mando,
## settlement_defeated = true). Sin fuente de daño en Fase 3 salvo
## esta API; la usará la Fase 4.
func damage_building(instance_id: int, amount: int) -> Array:
	var building: BuildingInstance = get_building(instance_id)
	if building == null:
		return [false, &"unknown_instance"]
	if amount <= 0:
		return [false, &"invalid_amount"]
	building.hp -= amount
	if building.hp <= 0:
		_remove_building(building, false)
	return [true, &"ok"]


# --- Fauna: órdenes ---------------------------------------------------------
# TaskQueue.create_task no admite los campos de caza, así que la tarea
# HUNT se crea por la vía normal y target_creature_id / zone_cell se
# fijan justo después, antes de que ningún tick la vea.

## API de depuración/prueba documentada (la presentación no la usa en
## juego normal): valida bioma/transitable/distancia y crea la
## criatura con hp completo. No está sujeta al tope de población y
## emite creature_spawned igual que la aparición automática. Una
## casilla con depósito devuelve occupied, igual que una con otra
## criatura viva.
func spawn_creature(type_id: StringName, cell_idx: int) -> Array:
	if not FaunaCatalog.has_creature(type_id):
		return [false, &"unknown_creature"]
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not registry.is_discovered(cell_idx):
		return [false, &"not_discovered"]
	if not is_transitable_cell(cell_idx, &"hostile"):
		return [false, &"not_transitable"]
	if not FaunaCatalog.is_valid_biome(type_id,
			world.biomes[cell_idx]):
		return [false, &"invalid_biome"]
	if FaunaCatalog.chebyshev(cell_idx, world.start_cell,
			world.width) < FaunaCatalog.FAUNA_MIN_CAMP_DISTANCE:
		return [false, &"too_close_to_camp"]
	if world.resources[cell_idx] != WorldData.ResourceType.NONE:
		return [false, &"occupied"]
	for creature: Creature in creatures:
		if creature.alive and creature.cell_idx == cell_idx:
			return [false, &"occupied"]
	_create_creature(type_id, cell_idx)
	return [true, &"ok"]


func _create_creature(type_id: StringName, cell_idx: int) -> Creature:
	var creature: Creature = Creature.new(_next_creature_id, type_id,
			cell_idx, world.width)
	_next_creature_id += 1
	creatures.append(creature)
	creature_spawned.emit(creature.creature_id, type_id, cell_idx)
	return creature


## Orden de cazar una criatura concreta. Repetirla sobre la misma no
## duplica la tarea: sube su prioridad a 10.
func order_hunt(creature_id: int) -> Array:
	var creature: Creature = get_creature(creature_id)
	if creature == null:
		return [false, &"unknown_creature"]
	if not creature.alive:
		return [false, &"creature_dead"]
	for task: WorkerTask in task_queue.tasks:
		if task.type == WorkerTask.Type.HUNT \
				and task.target_creature_id == creature_id:
			task.priority = PRIORITY_PLAYER
			return [true, &"ok"]
	var task: WorkerTask = task_queue.create_task(
			WorkerTask.Type.HUNT, PRIORITY_PLAYER,
			FaunaCatalog.HUNT_MAX_WORKERS, -1, -1)
	task.target_creature_id = creature_id
	return [true, &"ok"]


## Orden de cazar en una zona (radio HUNT_ZONE_RADIUS): objetivo = la
## criatura viva más cercana a la casilla de la zona; al morir o salir
## del radio se busca otra y sin presas la tarea se completa. Una sola
## tarea de zona por casilla (repetir sube la prioridad a 10).
func order_hunt_zone(cell_idx: int) -> Array:
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not registry.is_discovered(cell_idx):
		return [false, &"not_discovered"]
	for task: WorkerTask in task_queue.tasks:
		if task.type == WorkerTask.Type.HUNT \
				and task.zone_cell == cell_idx:
			task.priority = PRIORITY_PLAYER
			return [true, &"ok"]
	var task: WorkerTask = task_queue.create_task(
			WorkerTask.Type.HUNT, PRIORITY_PLAYER,
			FaunaCatalog.HUNT_MAX_WORKERS, cell_idx, -1)
	task.zone_cell = cell_idx
	return [true, &"ok"]


# --- Tick de simulación ---------------------------------------------------
# Orden exacto: 1 contador, 2 alimentos+manutención, 2b fauna,
# 2c oleadas/campamentos, 3 entrenamiento, 3b reclutamiento,
# 4 limpieza, 5 auto-gather, 6 asignación, 7 trabajadores,
# 7b unidades, 7c torres, 7d enemigos/jefe, 7e proyectiles,
# 7f separación y estados, 7g expedición de mazmorra (el mundo
# exterior sigue tickeando), 8 fauna, 9 regeneración,
# 10 oleada/campamento despejados.

func tick() -> void:
	tick_count += 1
	_prune_modifiers()
	if tick_count % FOOD_PERIOD_TICKS == 0:
		_consume_food()
	_fauna_spawn_attempt()
	_wave_schedule_step()
	_camp_schedule_step()
	_training_step()
	_update_recruitment()
	_cleanup_tasks()
	if auto_assign:
		_create_auto_gather_tasks()
	_assign_idle_workers()
	for worker: Worker in workers:
		if worker.alive and worker.state != Worker.State.IDLE:
			_update_worker(worker)
	for unit: MilitaryUnit in exterior_units():
		_update_unit(unit)
	_update_towers()
	for enemy: EnemyUnit in alive_enemies():
		if enemy.alive:
			_update_enemy(enemy)
	_update_projectiles()
	_separation_step()
	_status_effects_step()
	_expedition_tick()
	_update_fauna()
	_regenerate_workers()
	_wave_cleared_step()
	_camp_cleared_step()
	_dragon_schedule_step()
	_campaign_check()


## Cada FOOD_PERIOD_TICKS se consume 1 alimento por trabajador vivo
## más la manutención militar, en un pago único. Si no alcanza el
## total se consume lo que haya y hay hambruna general y militar
## (el ejército pega mitad, floor, y se mueve a mitad de velocidad)
## hasta el siguiente pago completo.
func _consume_food() -> void:
	var needed: int = _alive_worker_count() + military_upkeep()
	var available: int = bank.amount(WorldData.ResourceType.FOOD)
	if available >= needed:
		if needed > 0:
			bank.spend_resource(WorldData.ResourceType.FOOD, needed)
		starving = false
		military_starving = false
	else:
		bank.spend_resource(WorldData.ResourceType.FOOD, available)
		starving = true
		military_starving = military_upkeep() > 0


## Con hambre, el progreso de recolectar/construir/reparar/producir
## solo avanza en ticks pares.
func _work_progress_allowed() -> bool:
	return not starving or tick_count % 2 == 0


func _training_step() -> void:
	if train_queue <= 0:
		return
	if train_timer > 0:
		train_timer -= 1
	if train_timer > 0:
		return
	# Temporizador cumplido: aparece en la adyacente (4) transitable de
	# menor índice al centro de mando; si no hay, espera al siguiente
	# tick con el temporizador a 0.
	var center: BuildingInstance = command_center()
	if center == null:
		return
	var spawn_cells: PackedInt32Array = _adjacent_transitable_cells(
			center.cell_idx)
	if spawn_cells.is_empty():
		return
	var worker: Worker = _spawn_worker(spawn_cells[0])
	train_queue -= 1
	if train_queue > 0:
		train_timer = TRAIN_TICKS
	worker_trained.emit(worker.worker_id)


func _deposit_alive(cell_idx: int) -> bool:
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return false
	return world.resources[cell_idx] != WorldData.ResourceType.NONE \
			and world.resource_amounts[cell_idx] > 0


## Limpieza de tareas inválidas, con la semántica del espejo: edificio
## desaparecido cancela con task_failed "building_gone"; obra ya
## completada o reparación ya sana completa la tarea; caza a criatura
## muerta o zona sin presas completa la tarea; depósito agotado
## completa la tarea si nadie lleva carga, y si hay porteadores
## desasigna en silencio a los que no llevan nada.
func _cleanup_tasks() -> void:
	var task_ids: Array[int] = []
	for task: WorkerTask in task_queue.tasks:
		task_ids.append(task.task_id)
	for task_id: int in task_ids:
		var task: WorkerTask = task_queue.get_task(task_id)
		if task == null:
			continue
		if task.type == WorkerTask.Type.BUILD \
				or task.type == WorkerTask.Type.REPAIR \
				or task.type == WorkerTask.Type.WORK_AT:
			var building: BuildingInstance = get_building(
					task.building_instance_id)
			if building == null:
				_cancel_task(task, &"building_gone")
				continue
			if task.type == WorkerTask.Type.BUILD:
				if task.is_upgrade and not building.upgrading:
					_complete_task(task)
				elif not task.is_upgrade and building.is_built() \
						and not building.upgrading:
					_complete_task(task)
			elif task.type == WorkerTask.Type.REPAIR \
					and building.hp >= building.hp_max:
				_complete_task(task)
			elif task.type == WorkerTask.Type.WORK_AT \
					and not building.is_built():
				_cancel_task(task, &"building_gone")
		elif task.type == WorkerTask.Type.HUNT:
			if task.target_creature_id >= 0:
				var creature: Creature = get_creature(
						task.target_creature_id)
				if creature == null or not creature.alive:
					_complete_task(task)
			elif _zone_target(task) == null:
				_complete_task(task)
		elif task.type == WorkerTask.Type.GATHER \
				and not _deposit_alive(task.target_cell):
			var carriers: Array[int] = []
			for worker_id: int in task.assigned_worker_ids:
				var worker: Worker = get_worker(worker_id)
				if worker != null and worker.carry_amount > 0:
					carriers.append(worker_id)
			if carriers.is_empty():
				_complete_task(task)
			else:
				var assigned: Array[int] = []
				for worker_id: int in task.assigned_worker_ids:
					assigned.append(worker_id)
				for worker_id: int in assigned:
					if not carriers.has(worker_id):
						var worker: Worker = get_worker(worker_id)
						if worker != null:
							_unassign_worker(worker)


# --- Asignación -------------------------------------------------------------

## Plan de asignación de una tarea a un trabajador ahora mismo, o {}
## si no hay hueco, el objetivo ya no es válido o no hay ruta.
## Devuelve {"path": PackedInt32Array, "state": int,
## "dropoff": int}: estado inicial WORKING si ya está en su sitio,
## MOVING si tiene que ir, RETURNING/WAITING si primero entrega carga.
func _plan_assignment(worker: Worker, task: WorkerTask) -> Dictionary:
	if task.assigned_worker_ids.size() >= task.max_workers:
		return {}
	if task.type == WorkerTask.Type.MOVE:
		return {}
	if task.type == WorkerTask.Type.HUNT:
		if worker.hp <= FaunaCatalog.WORKER_FLEE_HP:
			return {}
		var creature: Creature = _hunt_target(task)
		if creature == null:
			return {}
		if FaunaCatalog.chebyshev(worker.cell_idx, creature.cell_idx,
				world.width) <= 1:
			return {"path": PackedInt32Array(),
					"state": Worker.State.WORKING, "dropoff": -1}
		var hunt_route: Dictionary = _find_path(worker.cell_idx, creature.cell_idx, true)
		if int(hunt_route["cost"]) < 0:
			return {}
		var hunt_path: PackedInt32Array = hunt_route["path"]
		var hunt_state: int = Worker.State.WORKING \
				if hunt_path.is_empty() else Worker.State.MOVING
		return {"path": hunt_path, "state": hunt_state, "dropoff": -1}
	if task.type == WorkerTask.Type.GATHER:
		if not _deposit_alive(task.target_cell):
			return {}
		var deposit_resource: int = world.resources[task.target_cell]
		var needs_return: bool = worker.carry_amount > 0 and (
				worker.carry_amount >= Worker.CARRY_CAPACITY
				or worker.carry_resource != deposit_resource)
		if needs_return:
			var dropoff: Array = _choose_dropoff(worker)
			if dropoff.is_empty():
				return {}
			var dropoff_path: PackedInt32Array = dropoff[2]
			var return_state: int = Worker.State.WAITING \
					if dropoff_path.is_empty() \
					else Worker.State.RETURNING
			return {"path": dropoff_path, "state": return_state,
					"dropoff": int(dropoff[1])}
		var route: Dictionary = _find_path(worker.cell_idx, task.target_cell, false)
		if int(route["cost"]) < 0:
			return {}
		var path: PackedInt32Array = route["path"]
		var state: int = Worker.State.WORKING if path.is_empty() \
				else Worker.State.MOVING
		return {"path": path, "state": state, "dropoff": -1}
	var building: BuildingInstance = get_building(
			task.building_instance_id)
	if building == null:
		return {}
	if task.type == WorkerTask.Type.BUILD:
		if task.is_upgrade and not building.upgrading:
			return {}
		if not task.is_upgrade and building.is_built():
			return {}
	elif task.type == WorkerTask.Type.REPAIR:
		if not building.is_built() or building.hp >= building.hp_max:
			return {}
	elif task.type == WorkerTask.Type.WORK_AT:
		if not building.is_built():
			return {}
	var route: Dictionary = _find_path(worker.cell_idx, building.cell_idx, true)
	if int(route["cost"]) < 0:
		return {}
	var path: PackedInt32Array = route["path"]
	var state: int = Worker.State.WORKING if path.is_empty() \
			else Worker.State.MOVING
	return {"path": path, "state": state, "dropoff": -1}


## Criatura viva más cercana a la casilla de la zona dentro del radio
## (Chebyshev, desempate menor id), o null si no hay ninguna.
func _zone_target(task: WorkerTask) -> Creature:
	var best: Creature = null
	var best_distance: int = -1
	for creature: Creature in alive_creatures():
		var distance: int = FaunaCatalog.chebyshev(creature.cell_idx,
				task.zone_cell, world.width)
		if distance > FaunaCatalog.HUNT_ZONE_RADIUS:
			continue
		if best == null or distance < best_distance:
			best = creature
			best_distance = distance
	return best


## Criatura objetivo de una tarea HUNT (directa o de zona), o null.
func _hunt_target(task: WorkerTask) -> Creature:
	if task.target_creature_id >= 0:
		var creature: Creature = get_creature(task.target_creature_id)
		if creature != null and creature.alive:
			return creature
		return null
	return _zone_target(task)


## Auto-asignación: evalúa a los IDLE contra las tareas existentes al
## empezar el paso 5 y crea como máximo una tarea gather por
## trabajador y por depósito en ese paso; un depósito con tarea gather
## abierta no recibe otra (GATHER_MAX_WORKERS es por depósito).
func _create_auto_gather_tasks() -> void:
	var idle: Array[Worker] = []
	for worker: Worker in workers:
		if worker.alive and worker.state == Worker.State.IDLE:
			idle.append(worker)
	if idle.is_empty():
		return
	var existing: Array[WorkerTask] = []
	var busy: Dictionary = {}
	for task: WorkerTask in task_queue.tasks:
		existing.append(task)
		if task.type == WorkerTask.Type.GATHER:
			busy[task.target_cell] = true
	var any_candidate: bool = false
	for idx: int in range(world.cell_count()):
		if _deposit_alive(idx) and not busy.has(idx) \
				and registry.is_discovered(idx) \
				and grid.states[idx] == GridData.TileState.REVEALED:
			any_candidate = true
			break
	if not any_candidate:
		return
	var eligible: Array[Worker] = []
	for worker: Worker in idle:
		var has_plan: bool = false
		for task: WorkerTask in existing:
			if not _plan_assignment(worker, task).is_empty():
				has_plan = true
				break
		if not has_plan:
			eligible.append(worker)
	var chosen: Dictionary = {}
	for worker: Worker in eligible:
		var excluded: Dictionary = busy.duplicate()
		for cell_key in chosen.keys():
			excluded[cell_key] = true
		var best: int = _best_auto_deposit(worker, excluded)
		if best >= 0:
			chosen[best] = true
			task_queue.create_task(WorkerTask.Type.GATHER,
					PRIORITY_AUTO_GATHER, GATHER_MAX_WORKERS, best, -1)


## Depósito descubierto y revelado alcanzable de menor coste de ruta
## (desempate: menor índice), excluyendo los ya ocupados/elegidos.
func _best_auto_deposit(worker: Worker, excluded: Dictionary) -> int:
	var costs: PackedInt32Array = Pathfinder.compute_costs(world, grid,
			registry, building_cells, worker.cell_idx, gate_cells())
	var best_cell: int = -1
	var best_cost: int = -1
	for idx: int in range(world.cell_count()):
		if excluded.has(idx) or costs[idx] < 0:
			continue
		if not _deposit_alive(idx):
			continue
		if not registry.is_discovered(idx):
			continue
		if grid.states[idx] != GridData.TileState.REVEALED:
			continue
		if best_cell < 0 or costs[idx] < best_cost:
			best_cell = idx
			best_cost = costs[idx]
	return best_cell


## Asignación: trabajadores IDLE en orden de id; cada uno elige la
## tarea abierta de mayor prioridad con hueco libre, objetivo válido y
## ruta existente (desempate: menor id de tarea).
func _assign_idle_workers() -> void:
	var ordered: Array[WorkerTask] = _sorted_open_tasks()
	for worker: Worker in workers:
		if not worker.alive or worker.state != Worker.State.IDLE:
			continue
		for task: WorkerTask in ordered:
			var plan: Dictionary = _plan_assignment(worker, task)
			if plan.is_empty():
				continue
			task.assigned_worker_ids.append(worker.worker_id)
			worker.task_id = task.task_id
			var path: PackedInt32Array = plan["path"]
			worker.path = path
			_set_worker_state(worker, int(plan["state"]))
			worker.gather_counter = 0
			worker.dropoff_building_id = int(plan["dropoff"])
			worker.inside_building_id = -1
			worker.attack_counter = 0
			worker.hunt_repath_counter = 0
			if task.type == WorkerTask.Type.HUNT:
				var creature: Creature = _hunt_target(task)
				worker.hunt_creature_id = creature.creature_id \
						if creature != null else -1
				worker.hunt_last_creature_cell = creature.cell_idx \
						if creature != null else -1
			if task.type == WorkerTask.Type.WORK_AT \
					and worker.state == Worker.State.WORKING:
				_enter_building(worker, task)
			break


func _set_worker_state(worker: Worker, state_value: int) -> void:
	if state_value == Worker.State.MOVING:
		worker.state = Worker.State.MOVING
	elif state_value == Worker.State.WORKING:
		worker.state = Worker.State.WORKING
	elif state_value == Worker.State.RETURNING:
		worker.state = Worker.State.RETURNING
	elif state_value == Worker.State.WAITING:
		worker.state = Worker.State.WAITING
	else:
		worker.state = Worker.State.IDLE


## Tareas abiertas ordenadas por prioridad descendente e id ascendente
## (ordenación por inserción: son pocas y no depende de lambdas).
func _sorted_open_tasks() -> Array[WorkerTask]:
	var result: Array[WorkerTask] = []
	for task: WorkerTask in task_queue.tasks:
		if task.open:
			result.append(task)
	for i: int in range(1, result.size()):
		var current: WorkerTask = result[i]
		var j: int = i - 1
		while j >= 0 and (result[j].priority < current.priority \
				or (result[j].priority == current.priority \
						and result[j].task_id > current.task_id)):
			result[j + 1] = result[j]
			j -= 1
		result[j + 1] = current
	return result


func _enter_building(worker: Worker, task: WorkerTask) -> void:
	var building: BuildingInstance = get_building(
			task.building_instance_id)
	if building == null:
		return
	worker.inside_building_id = building.instance_id
	worker.set_position_to_cell(building.cell_idx, world.width)


# --- Edificios: ciclo de vida ----------------------------------------------

func _create_building_instance(building_id: StringName, cell_idx: int,
		state: StringName) -> BuildingInstance:
	var hp_max: int = BuildingCatalog.hp_max_for_level(building_id, 1)
	var building: BuildingInstance = BuildingInstance.new(
			_next_building_instance_id, building_id, cell_idx,
			hp_max, hp_max, BuildingCatalog.build_work_of(building_id),
			state)
	_next_building_instance_id += 1
	buildings.append(building)
	building_cells[cell_idx] = building.instance_id
	_gate_cells_dirty = true
	grid.states[cell_idx] = GridData.TileState.OCCUPIED
	return building


## Retira un edificio (demolición con reembolso o destrucción sin él):
## cancela sus tareas con task_failed "building_gone", libera la
## casilla a REVEALED, recalcula derivados, aplica el reembolso y
## emite building_destroyed. Un trabajador dentro queda IDLE sobre la
## casilla liberada; uno que entregaba ahí reelige dropoff al volver.
func _remove_building(building: BuildingInstance, refund: bool) -> void:
	# Fase 4: perder el cuartel cancela su cola con reembolso de la
	# mitad (floor) por unidad encolada; la torre pierde su
	# enfriamiento. Documentado en docs/12-validacion-fase4.md.
	if recruit_queues.has(building.instance_id):
		var queue: Array = recruit_queues[building.instance_id]
		for item in queue:
			var entry: Array = item
			var cost: Dictionary = UnitCatalog.cost_of(
					StringName(entry[0]))
			for key in cost.keys():
				bank.add(int(key), int(cost[key]) / 2)
		recruit_queues.erase(building.instance_id)
	tower_cooldowns.erase(building.instance_id)
	var instance_id: int = building.instance_id
	var cell_idx: int = building.cell_idx
	var was_command_center: bool = building.building_id \
			== &"command_center"
	var task_ids: Array[int] = []
	for task: WorkerTask in task_queue.tasks:
		if task.building_instance_id == instance_id:
			task_ids.append(task.task_id)
	for task_id: int in task_ids:
		var task: WorkerTask = task_queue.get_task(task_id)
		if task != null:
			_cancel_task(task, &"building_gone")
	buildings.erase(building)
	building_cells.erase(cell_idx)
	_gate_cells_dirty = true
	grid.states[cell_idx] = GridData.TileState.REVEALED
	if was_command_center:
		settlement_defeated = true
	_recalc_derived()
	if refund:
		var base_cost: Dictionary = BuildingCatalog.cost_of(
				building.building_id)
		for key in base_cost.keys():
			bank.add(int(key), int(base_cost[key]) / 2)
	building_destroyed.emit(instance_id, cell_idx)


## Completa la obra activa de un edificio (inicial o mejora), llamada
## una sola vez desde el constructor que cruza el umbral. Orden de
## eventos del espejo: building_completed, revelado de vigilancia si
## es construcción inicial, creación de la tarea work_at si es
## productor y no existe, y task_completed al final.
func _complete_building_work(building: BuildingInstance,
		task: WorkerTask) -> void:
	var was_upgrade: bool = building.upgrading
	if was_upgrade:
		var old_hp_max: int = building.hp_max
		building.level += 1
		building.hp_max = BuildingCatalog.hp_max_for_level(
				building.building_id, building.level)
		building.hp += building.hp_max - old_hp_max
		building.upgrading = false
		building.upgrade_progress = 0
		building.upgrade_work = 0
	else:
		building.state = BuildingInstance.STATE_BUILT
		_gate_cells_dirty = true
		building.build_progress = building.build_work
	_recalc_derived()
	if not was_upgrade:
		buildings_completed_count += 1
		if building.building_id == &"house":
			_note_tutorial(&"house_built")
		elif building.building_id == &"barracks":
			_note_tutorial(&"barracks_built")
	building_completed.emit(building.instance_id, building.cell_idx)
	if not was_upgrade \
			and BuildingCatalog.reveal_radius_of(building.building_id) > 0:
		_watchtower_reveal(building)
	if BuildingCatalog.is_producer(building.building_id) \
			and task_queue.find_open_task(WorkerTask.Type.WORK_AT, -1,
					building.instance_id) == null:
		task_queue.create_task(WorkerTask.Type.WORK_AT, PRIORITY_AUTO,
				WORK_AT_SLOTS, building.cell_idx, building.instance_id)
	_complete_task(task)


## La torre de vigilancia revela sin riesgo las casillas ocultas
## seguras en radio Chebyshev 3, en orden de índice ascendente, vía
## game.reveal (el flood fill puede extenderse más allá del radio).
## El flood fill pisa casillas OCCUPIED de edificios: se restauran a
## OCCUPIED y se descuentan de revealed_safe (con vuelta a PLAYING si
## eso deshace la victoria) para no alterar el estado del buscaminas.
## Los números nunca cambian.
func _watchtower_reveal(building: BuildingInstance) -> void:
	var radius: int = BuildingCatalog.reveal_radius_of(
			building.building_id) \
			+ (2 if has_relic(&"campana_de_vigia") else 0)
	var center: Vector2i = world.coords(building.cell_idx)
	for y: int in range(maxi(0, center.y - radius),
			mini(world.height, center.y + radius + 1)):
		for x: int in range(maxi(0, center.x - radius),
				mini(world.width, center.x + radius + 1)):
			var idx: int = world.index(x, y)
			if grid.states[idx] != GridData.TileState.HIDDEN:
				continue
			if grid.is_danger(idx):
				continue
			var newly: PackedInt32Array = game.reveal(idx)
			if newly.is_empty():
				continue
			var occupied_touched: PackedInt32Array = PackedInt32Array()
			var to_register: PackedInt32Array = PackedInt32Array()
			for cell: int in newly:
				if building_cells.has(cell):
					occupied_touched.append(cell)
				else:
					to_register.append(cell)
			for cell: int in occupied_touched:
				grid.states[cell] = GridData.TileState.OCCUPIED
			if occupied_touched.size() > 0:
				game.revealed_safe -= occupied_touched.size()
				if game.revealed_safe < game.total_safe() \
						and game.status == MinesweeperGame.Status.WON:
					game.status = MinesweeperGame.Status.PLAYING
			registry.register_revealed(to_register)


func _recalc_derived() -> void:
	pop_cap = 0
	capacity = 0
	for building: BuildingInstance in buildings:
		if not building.is_built():
			continue
		pop_cap += BuildingCatalog.pop_per_level_of(
				building.building_id) * building.level
		capacity += BuildingCatalog.capacity_per_level_of(
				building.building_id) * building.level
	if has_relic(&"corazon_de_piedra"):
		capacity += 100
	bank.set_capacity(capacity)


func _spawn_worker(cell_idx: int) -> Worker:
	var worker: Worker = Worker.new(_next_worker_id, cell_idx,
			world.width)
	_next_worker_id += 1
	workers.append(worker)
	return worker


## Adyacentes (4) transitables en orden de índice ascendente.
func _adjacent_transitable_cells(cell_idx: int,
		faction: StringName = &"player") -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for neighbor: int in Pathfinder.adjacent_cells(world, cell_idx):
		if is_transitable_cell(neighbor, faction):
			result.append(neighbor)
	return result


# --- Tareas: gestión --------------------------------------------------------

func _idle_worker(worker: Worker) -> void:
	worker.task_id = -1
	worker.state = Worker.State.IDLE
	worker.path = PackedInt32Array()
	worker.gather_counter = 0
	worker.dropoff_building_id = -1
	worker.inside_building_id = -1
	worker.fleeing = false
	worker.attack_counter = 0
	worker.hunt_creature_id = -1
	worker.hunt_last_creature_cell = -1
	worker.hunt_repath_counter = 0


## Desasigna en silencio: la tarea queda abierta para otros.
func _unassign_worker(worker: Worker) -> void:
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if task != null:
		task.assigned_worker_ids.erase(worker.worker_id)
	_idle_worker(worker)


## Retira una tarea liberando a sus asignados y emite
## task_completed/task_failed por trabajador; sin asignados, emite el
## evento con worker_id -1, como el espejo.
func _remove_task(task: WorkerTask, event: StringName,
		reason: StringName) -> void:
	var assigned: Array[int] = []
	for worker_id: int in task.assigned_worker_ids:
		assigned.append(worker_id)
	task_queue.remove_task(task.task_id)
	for worker_id: int in assigned:
		var worker: Worker = get_worker(worker_id)
		if worker != null and worker.task_id == task.task_id:
			_idle_worker(worker)
	if event == &"task_completed":
		if assigned.is_empty():
			task_completed.emit(-1, task.task_id)
		else:
			for worker_id: int in assigned:
				task_completed.emit(worker_id, task.task_id)
	elif event == &"task_failed":
		if assigned.is_empty():
			task_failed.emit(-1, task.task_id, reason)
		else:
			for worker_id: int in assigned:
				task_failed.emit(worker_id, task.task_id, reason)


func _complete_task(task: WorkerTask) -> void:
	_remove_task(task, &"task_completed", &"")


func _cancel_task(task: WorkerTask, reason: StringName) -> void:
	_remove_task(task, &"task_failed", reason)


## Desasignación previa a una orden directa (move/stop): si la tarea
## era move se cancela con task_failed "stopped"; cualquier otra queda
## abierta.
func _detach_for_order(worker: Worker) -> void:
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if task != null and task.type == WorkerTask.Type.MOVE:
		_cancel_task(task, &"stopped")
	elif task != null:
		_unassign_worker(worker)
	else:
		_idle_worker(worker)


# --- Trabajadores: actualización por tick ----------------------------------
# Llegar a destino tras moverse consume el tick (el trabajo continuo
# empieza al siguiente); si el trabajador ya estaba en su sitio al
# asignarse, el plan lo deja WORKING y trabaja ese mismo tick. La
# entrega en dropoff y completar un move ocurren al llegar. El
# sobrante de velocidad al llegar a una casilla se descarta.

func _update_worker(worker: Worker) -> void:
	if worker.fleeing:
		_update_fleeing(worker)
		return
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if task == null:
		_idle_worker(worker)
		return
	if task.type == WorkerTask.Type.HUNT:
		_update_hunter(worker, task)
		return
	match worker.state:
		Worker.State.MOVING:
			if worker.path.is_empty():
				_on_arrival(worker, task)
			elif _move_step(worker) and worker.path.is_empty():
				_on_arrival(worker, task)
		Worker.State.RETURNING:
			_update_returning(worker, task)
		Worker.State.WAITING:
			_attempt_deposit(worker, task)
		Worker.State.WORKING:
			_do_work(worker, task)
		Worker.State.IDLE:
			pass


## Avanza SPEED_MILLI milésimas hacia el centro de la siguiente casilla
## del path (eje x primero si hay desalineación tras detenerse a mitad
## de casilla). Al llegar consume ese paso y devuelve true; el
## sobrante de velocidad se descarta.
func _move_step(worker: Worker) -> bool:
	var target: int = worker.path[0]
	var target_x: int = (target % world.width) * 1000 + 500
	var target_y: int = (target / world.width) * 1000 + 500
	var speed: int = Worker.SPEED_MILLI * (100
			+ _modifier(&"worker_speed_percent")) / 100
	var budget: int = speed / 2 if worker.slow_ticks > 0 else speed
	var move_x: int = clampi(target_x - worker.pos_milli_x,
			-budget, budget)
	worker.pos_milli_x += move_x
	budget -= absi(move_x)
	var move_y: int = clampi(target_y - worker.pos_milli_y,
			-budget, budget)
	worker.pos_milli_y += move_y
	if worker.pos_milli_x == target_x \
			and worker.pos_milli_y == target_y:
		worker.path.remove_at(0)
		worker.cell_idx = target
		return true
	return false


func _on_arrival(worker: Worker, task: WorkerTask) -> void:
	match task.type:
		WorkerTask.Type.MOVE:
			_complete_task(task)
		WorkerTask.Type.GATHER:
			if not _deposit_alive(task.target_cell):
				if worker.carry_amount > 0:
					_start_return(worker)
				else:
					_finish_gather_worker(worker, task)
			else:
				worker.state = Worker.State.WORKING
				worker.gather_counter = 0
		WorkerTask.Type.WORK_AT:
			if get_building(task.building_instance_id) != null:
				_enter_building(worker, task)
				worker.state = Worker.State.WORKING
			else:
				_unassign_worker(worker)
		WorkerTask.Type.BUILD:
			worker.state = Worker.State.WORKING
		WorkerTask.Type.REPAIR:
			worker.state = Worker.State.WORKING
		WorkerTask.Type.HUNT:
			worker.state = Worker.State.WORKING


func _do_work(worker: Worker, task: WorkerTask) -> void:
	match task.type:
		WorkerTask.Type.GATHER:
			_work_gather(worker, task)
		WorkerTask.Type.BUILD:
			_work_build(worker, task)
		WorkerTask.Type.REPAIR:
			_work_repair(worker, task)
		WorkerTask.Type.WORK_AT:
			_work_produce(worker, task)
		WorkerTask.Type.HUNT:
			_update_hunter(worker, task)
		WorkerTask.Type.MOVE:
			_unassign_worker(worker)


func _work_gather(worker: Worker, task: WorkerTask) -> void:
	var cell_idx: int = task.target_cell
	if not _deposit_alive(cell_idx):
		if worker.carry_amount > 0:
			_start_return(worker)
		else:
			_finish_gather_worker(worker, task)
		return
	var deposit_resource: int = world.resources[cell_idx]
	if worker.carry_amount >= Worker.CARRY_CAPACITY or (
			worker.carry_amount > 0
			and worker.carry_resource != deposit_resource):
		_start_return(worker)
		return
	if not _work_progress_allowed():
		return
	worker.gather_counter += 1
	if worker.gather_counter < gather_ticks_per_unit():
		return
	worker.gather_counter = 0
	world.resource_amounts[cell_idx] -= 1
	worker.carry_resource = deposit_resource
	worker.carry_amount += 1
	if world.resource_amounts[cell_idx] <= 0:
		world.resource_amounts[cell_idx] = 0
		world.resources[cell_idx] = WorldData.ResourceType.NONE
	if worker.carry_amount >= Worker.CARRY_CAPACITY \
			or not _deposit_alive(cell_idx):
		_start_return(worker)


func _work_build(worker: Worker, task: WorkerTask) -> void:
	var building: BuildingInstance = get_building(
			task.building_instance_id)
	if building == null:
		_unassign_worker(worker)
		return
	if not _work_progress_allowed():
		return
	if task.is_upgrade:
		building.upgrade_progress += 1
		if building.upgrade_progress >= building.upgrade_work:
			_complete_building_work(building, task)
	else:
		building.build_progress += 1
		if building.build_progress >= building.build_work:
			_complete_building_work(building, task)


func _work_repair(worker: Worker, task: WorkerTask) -> void:
	var building: BuildingInstance = get_building(
			task.building_instance_id)
	if building == null:
		_unassign_worker(worker)
		return
	if building.hp >= building.hp_max:
		_complete_task(task)
		return
	if not _work_progress_allowed():
		return
	# Se consume 1 madera al completar cada bloque de 25 ticks
	# efectivos de reparación (ticks 25, 50, ...); sin madera ese tick
	# no repara ni avanza el contador, que vive en la tarea.
	var next_counter: int = task.repair_counter + 1
	if next_counter % REPAIR_WOOD_EVERY_TICKS == 0:
		if not bank.spend_resource(WorldData.ResourceType.WOOD, 1):
			return
	task.repair_counter = next_counter
	building.hp = mini(building.hp_max,
			building.hp + REPAIR_HP_PER_TICK)
	if building.hp >= building.hp_max:
		_complete_task(task)


## [periodo, recurso_salida, cantidad, insumos] según nivel y, para la
## mina, hierro adyacente (8) en el momento de producir. El periodo es
## dinámico: si el hierro adyacente se agota a mitad de ciclo, pasa de
## 40 a 30 y el progreso puede completar de inmediato.
func _production_plan(building: BuildingInstance) -> Array:
	var period: int = BuildingCatalog.production_period_of(
			building.building_id)
	var resource: int = BuildingCatalog.output_resource_of(
			building.building_id)
	if building.building_id == &"mine":
		for neighbor: int in Pathfinder.adjacent_cells8(world,
				building.cell_idx):
			if world.resources[neighbor] == WorldData.ResourceType.IRON \
					and world.resource_amounts[neighbor] > 0:
				period = BuildingCatalog.production_alt_period_of(
						building.building_id)
				resource = BuildingCatalog.production_alt_resource_of(
						building.building_id)
				break
	period = BuildingCatalog.adjusted_period(period, building.level)
	return [period, resource,
			BuildingCatalog.output_amount_of(building.building_id),
			BuildingCatalog.input_cost_of(building.building_id)]


func _work_produce(worker: Worker, task: WorkerTask) -> void:
	var building: BuildingInstance = get_building(
			task.building_instance_id)
	if building == null or not building.is_built():
		_unassign_worker(worker)
		return
	if not _work_progress_allowed():
		return
	var plan: Array = _production_plan(building)
	var period: int = int(plan[0])
	var resource: int = int(plan[1])
	var amount: int = int(plan[2])
	var inputs: Dictionary = plan[3]
	if building.production_progress < period:
		building.production_progress += 1
	if building.production_progress >= period:
		if bank.space(resource) >= amount and bank.can_afford(inputs):
			if not inputs.is_empty():
				bank.spend(inputs)
			bank.add(resource, amount)
			building.production_progress = 0
		else:
			# Salida que no cabe o faltan insumos: el progreso se
			# detiene en el periodo hasta que quepa / haya insumos.
			building.production_progress = period


# --- Entrega en dropoff ------------------------------------------------------

## [coste, instance_id, path] del dropoff alcanzable más cercano
## (desempate: menor id de edificio), o [] si no hay ninguno.
func _choose_dropoff(worker: Worker) -> Array:
	var best: Array = []
	for building: BuildingInstance in buildings:
		if not building.is_built():
			continue
		if not BuildingCatalog.is_dropoff(building.building_id):
			continue
		var route: Dictionary = _find_path(worker.cell_idx, building.cell_idx, true)
		var cost: int = int(route["cost"])
		if cost < 0:
			continue
		if best.is_empty() or cost < int(best[0]) \
				or (cost == int(best[0])
						and building.instance_id < int(best[1])):
			best = [cost, building.instance_id, route["path"]]
	return best


## Pasa a entregar la carga: WAITING si ya está junto al dropoff,
## RETURNING con ruta si tiene que ir, y RETURNING sin ruta si no hay
## dropoff alcanzable (reintenta cada tick).
func _start_return(worker: Worker) -> void:
	var dropoff: Array = _choose_dropoff(worker)
	if dropoff.is_empty():
		worker.state = Worker.State.RETURNING
		worker.path = PackedInt32Array()
		worker.dropoff_building_id = -1
		return
	worker.dropoff_building_id = int(dropoff[1])
	var path: PackedInt32Array = dropoff[2]
	worker.path = path
	worker.state = Worker.State.WAITING if path.is_empty() \
			else Worker.State.RETURNING


func _update_returning(worker: Worker, task: WorkerTask) -> void:
	var dropoff: BuildingInstance = get_building(
			worker.dropoff_building_id)
	if dropoff == null or not dropoff.is_built() \
			or not BuildingCatalog.is_dropoff(dropoff.building_id):
		_start_return(worker)
		if worker.state == Worker.State.WAITING:
			_attempt_deposit(worker, task)
		return
	if worker.path.is_empty():
		_attempt_deposit(worker, task)
	elif _move_step(worker) and worker.path.is_empty():
		_attempt_deposit(worker, task)


## Entrega la carga en el dropoff; si no cabe queda WAITING
## reintentando cada tick. Al vaciar, si la tarea gather sigue viva
## vuelve al depósito; si el depósito se agotó, termina su parte.
func _attempt_deposit(worker: Worker, task: WorkerTask) -> void:
	if worker.carry_amount > 0:
		var added: int = bank.add(worker.carry_resource,
				worker.carry_amount)
		worker.carry_amount -= added
		if worker.carry_amount > 0:
			worker.state = Worker.State.WAITING
			return
		worker.carry_resource = WorldData.ResourceType.NONE
	worker.dropoff_building_id = -1
	if task.type != WorkerTask.Type.GATHER:
		_unassign_worker(worker)
		return
	if not _deposit_alive(task.target_cell):
		_finish_gather_worker(worker, task)
		return
	var route: Dictionary = _find_path(worker.cell_idx, task.target_cell, false)
	if int(route["cost"]) < 0:
		_unassign_worker(worker)
		return
	var path: PackedInt32Array = route["path"]
	worker.path = path
	worker.gather_counter = 0
	worker.state = Worker.State.WORKING if path.is_empty() \
			else Worker.State.MOVING


## Depósito agotado y este trabajador ya entregó: si quedan asignados
## la tarea sigue para ellos y él se desasigna en silencio; si es el
## último, la tarea se completa con su evento.
func _finish_gather_worker(worker: Worker, task: WorkerTask) -> void:
	var others: bool = false
	for worker_id: int in task.assigned_worker_ids:
		if worker_id != worker.worker_id:
			others = true
			break
	if others:
		_unassign_worker(worker)
	else:
		_complete_task(task)


# --- Fauna: sistema ---------------------------------------------------------
# Espejo exacto de la sección de fauna de settlement_reference.py:
# constantes, orden de tick, motivos, eventos y comportamiento entero.

## Paso 2b: intento de aparición en múltiplos de
## FAUNA_SPAWN_PERIOD_TICKS si hay hueco bajo el tope efectivo. Tipo
## por peso recorriendo el catálogo en orden, candidatas válidas en
## orden de índice ascendente y una sola tirada que elige la casilla
## (simplificación exacta de la spec). Sin candidatas no se consume
## más RNG que la tirada de tipo.
func _fauna_spawn_attempt() -> void:
	if tick_count % FaunaCatalog.FAUNA_SPAWN_PERIOD_TICKS != 0:
		return
	var alive: Array[Creature] = alive_creatures()
	if alive.size() >= fauna_cap():
		return
	var roll: int = fauna_rng.randbelow(100)
	var entry: Dictionary = FaunaCatalog.get_entry(
			FaunaCatalog.ORDER[FaunaCatalog.ORDER.size() - 1])
	var cumulative: int = 0
	for type_id: StringName in FaunaCatalog.ORDER:
		var candidate: Dictionary = FaunaCatalog.get_entry(type_id)
		cumulative += int(candidate["spawn_weight"])
		if roll < cumulative:
			entry = candidate
			break
	var creature_cells: Dictionary = {}
	for creature: Creature in alive:
		creature_cells[creature.cell_idx] = true
	var entry_id: StringName = StringName(entry["id"])
	var entry_biomes: Array = entry["biomes"]
	var candidates: PackedInt32Array = PackedInt32Array()
	for idx: int in range(world.cell_count()):
		if creature_cells.has(idx):
			continue
		if not entry_biomes.has(world.biomes[idx]):
			continue
		if world.resources[idx] != WorldData.ResourceType.NONE:
			continue
		if FaunaCatalog.chebyshev(idx, world.start_cell,
				world.width) \
				< FaunaCatalog.FAUNA_MIN_CAMP_DISTANCE:
			continue
		if not is_transitable_cell(idx, &"hostile"):
			continue
		candidates.append(idx)
	if candidates.is_empty():
		return
	var cell_idx: int = candidates[
			fauna_rng.randbelow(candidates.size())]
	_create_creature(entry_id, cell_idx)


## Paso 8: cada criatura viva en orden de id deambula o huye y, si es
## depredadora, daña después de moverse en ticks múltiplos de
## CREATURE_ATTACK_TICKS a cada trabajador vivo adyacente
## (Chebyshev <= 1), en orden de id, cace o no cace. La muerte por
## depredador libera la tarea al momento.
func _update_fauna() -> void:
	for creature: Creature in alive_creatures():
		_update_creature(creature)
		var damage: int = FaunaCatalog.damage_of(creature.type_id)
		if damage > 0 and tick_count \
				% FaunaCatalog.CREATURE_ATTACK_TICKS == 0:
			for worker: Worker in workers:
				if worker.alive and FaunaCatalog.chebyshev(
						worker.cell_idx, creature.cell_idx,
						world.width) <= 1:
					_damage_worker(worker, damage)


func _update_creature(creature: Creature) -> void:
	var entry: Dictionary = creature.definition()
	var goal: int = -1
	var speed: int = int(entry["speed_milli"])
	if int(entry["flee_speed_milli"]) > 0:
		var alive_workers: Array[Worker] = []
		for worker: Worker in workers:
			if worker.alive:
				alive_workers.append(worker)
		if not alive_workers.is_empty():
			var nearest: int = -1
			for worker: Worker in alive_workers:
				var distance: int = FaunaCatalog.chebyshev(
						worker.cell_idx, creature.cell_idx,
						world.width)
				if nearest < 0 or distance < nearest:
					nearest = distance
			if nearest <= 2:
				goal = _flee_goal(creature, alive_workers)
				speed = int(entry["flee_speed_milli"])
	if goal < 0:
		creature.wander_counter += 1
		var arrived: bool = creature.step_target_idx < 0 \
				and creature.cell_idx == creature.wander_target_idx
		if arrived or creature.wander_counter \
				>= FaunaCatalog.WANDER_RETARGET_TICKS:
			_retarget_wander(creature)
		goal = creature.wander_target_idx
	_move_creature(creature, goal, speed)


## Casilla transitable descubierta en radio Chebyshev 3 que maximiza
## la distancia al trabajador vivo más cercano (menor índice en
## empate). Incluye la casilla actual si es la mejor.
func _flee_goal(creature: Creature,
		alive_workers: Array[Worker]) -> int:
	var center: Vector2i = world.coords(creature.cell_idx)
	var best_cell: int = creature.cell_idx
	var best_score: int = -1
	for y: int in range(maxi(0, center.y - 3),
			mini(world.height, center.y + 4)):
		for x: int in range(maxi(0, center.x - 3),
				mini(world.width, center.x + 4)):
			var idx: int = world.index(x, y)
			if not is_transitable_cell(idx, &"hostile"):
				continue
			var score: int = -1
			for worker: Worker in alive_workers:
				var distance: int = FaunaCatalog.chebyshev(idx,
						worker.cell_idx, world.width)
				if score < 0 or distance < score:
					score = distance
			if score > best_score:
				best_score = score
				best_cell = idx
	return best_cell


## Nuevo objetivo de deambulación en radio Chebyshev WANDER_RADIUS:
## candidatas transitables descubiertas con bioma válido para el
## tipo, o cualquiera transitable si ninguna es del bioma, ordenadas
## por índice; elección con fauna_rng. Sin candidatas se queda:
## objetivo = su casilla y contador a 0.
func _retarget_wander(creature: Creature) -> void:
	var center: Vector2i = world.coords(creature.cell_idx)
	var radius: int = FaunaCatalog.WANDER_RADIUS
	var valid_biome: PackedInt32Array = PackedInt32Array()
	var any_transitable: PackedInt32Array = PackedInt32Array()
	for y: int in range(maxi(0, center.y - radius),
			mini(world.height, center.y + radius + 1)):
		for x: int in range(maxi(0, center.x - radius),
				mini(world.width, center.x + radius + 1)):
			var idx: int = world.index(x, y)
			if not is_transitable_cell(idx, &"hostile"):
				continue
			any_transitable.append(idx)
			if FaunaCatalog.is_valid_biome(creature.type_id,
					world.biomes[idx]):
				valid_biome.append(idx)
	var candidates: PackedInt32Array = valid_biome \
			if not valid_biome.is_empty() else any_transitable
	creature.wander_counter = 0
	if candidates.is_empty():
		creature.wander_target_idx = creature.cell_idx
		return
	creature.wander_target_idx = candidates[
			fauna_rng.randbelow(candidates.size())]


## Movimiento casilla a casilla: siguiente vecina ortogonal
## transitable descubierta que reduce la distancia Manhattan al
## objetivo (desempate: orden norte, este, sur, oeste; no es el orden
## de Pathfinder.adjacent_cells). Si ninguna reduce, se queda y
## retarget al tick siguiente (contador = WANDER_RETARGET_TICKS).
## La posición en milésimas se mueve hacia el centro de esa casilla,
## eje x primero, sin pasarse; el sobrante de velocidad se descarta.
func _move_creature(creature: Creature, goal: int, speed: int) -> void:
	if creature.step_target_idx < 0:
		if creature.cell_idx == goal:
			return
		var goal_coords: Vector2i = world.coords(goal)
		var cell_coords: Vector2i = world.coords(creature.cell_idx)
		var current: int = absi(cell_coords.x - goal_coords.x) \
				+ absi(cell_coords.y - goal_coords.y)
		var chosen: int = -1
		var offsets: Array[Vector2i] = [Vector2i(0, -1),
				Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for offset: Vector2i in offsets:
			var nx: int = cell_coords.x + offset.x
			var ny: int = cell_coords.y + offset.y
			if not world.in_bounds(nx, ny):
				continue
			if absi(nx - goal_coords.x) \
					+ absi(ny - goal_coords.y) >= current:
				continue
			var neighbor: int = world.index(nx, ny)
			if not is_transitable_cell(neighbor, &"hostile"):
				continue
			chosen = neighbor
			break
		if chosen < 0:
			creature.wander_counter = \
					FaunaCatalog.WANDER_RETARGET_TICKS
			return
		creature.step_target_idx = chosen
	var target_x: int = (creature.step_target_idx % world.width) \
			* 1000 + 500
	var target_y: int = (creature.step_target_idx / world.width) \
			* 1000 + 500
	var budget: int = speed
	var move_x: int = clampi(target_x - creature.pos_milli_x,
			-budget, budget)
	creature.pos_milli_x += move_x
	budget -= absi(move_x)
	var move_y: int = clampi(target_y - creature.pos_milli_y,
			-budget, budget)
	creature.pos_milli_y += move_y
	if creature.pos_milli_x == target_x \
			and creature.pos_milli_y == target_y:
		creature.cell_idx = creature.step_target_idx
		creature.step_target_idx = -1


## Daño a un trabajador (depredador): si muere, _kill_worker; si queda
## con hp <= WORKER_FLEE_HP cazando, huye en cuanto recibe el daño.
func _damage_worker(worker: Worker, amount: int) -> void:
	if not worker.alive:
		return
	worker.hp -= amount
	if worker.hp <= 0:
		_kill_worker(worker)
		return
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if worker.hp <= FaunaCatalog.WORKER_FLEE_HP and task != null \
			and task.type == WorkerTask.Type.HUNT:
		_start_flee(worker)


## Muerte de trabajador: alive = false, hp recortado a 0, la carga se
## pierde (documentado) y su tarea se libera al momento (move/work_at
## se cancelan con task_failed "worker_died", el resto vuelve a
## abierta). Queda registrado; población, alimentos y asignación solo
## cuentan vivos y no se le puede ordenar (unknown_worker).
func _kill_worker(worker: Worker) -> void:
	worker.hp = 0
	worker.alive = false
	worker.carry_resource = WorldData.ResourceType.NONE
	worker.carry_amount = 0
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if task != null and (task.type == WorkerTask.Type.MOVE \
			or task.type == WorkerTask.Type.WORK_AT):
		_cancel_task(task, &"worker_died")
	elif task != null:
		_unassign_worker(worker)
	else:
		_idle_worker(worker)
	worker_died.emit(worker.worker_id)


## Huida del cazador herido: abandona la tarea (vuelve a abierta sin
## él) y vuelve RETURNING sin carga hacia una adyacente al centro de
## mando; al llegar queda IDLE. Sin ruta, ya adyacente o sin centro,
## queda IDLE donde está. No vuelve a cazar hasta hp > WORKER_FLEE_HP
## (la asignación de tareas HUNT salta a los heridos).
func _start_flee(worker: Worker) -> void:
	var task: WorkerTask = task_queue.get_task(worker.task_id)
	if task != null:
		_unassign_worker(worker)
	else:
		_idle_worker(worker)
	var center: BuildingInstance = command_center()
	if center == null:
		return
	var route: Dictionary = _find_path(worker.cell_idx, center.cell_idx, true)
	var path: PackedInt32Array = route["path"]
	if int(route["cost"]) < 0 or path.is_empty():
		return
	worker.fleeing = true
	worker.state = Worker.State.RETURNING
	worker.path = path


func _update_fleeing(worker: Worker) -> void:
	if worker.path.is_empty():
		_idle_worker(worker)
	elif _move_step(worker) and worker.path.is_empty():
		_idle_worker(worker)


## Cazador: persigue a la casilla de la criatura con Pathfinder
## (goal_adjacent_ok), con repath si la criatura cambió de casilla
## desde el último cálculo, cada 20 ticks o sin ruta; sin ruta espera
## en MOVING y reintenta cada tick. Adyacente (Chebyshev <= 1) está
## WORKING y SIGUE a la presa hacia su casilla mientras el contador
## de ataque corre: si se quedara quieto, cualquier presa que huye
## abandonaría la adyacencia en menos de HUNT_ATTACK_TICKS ticks y
## nunca recibiría un golpe (así brumol y barrocolmillos son cazables
## a velocidad 220 y la cristaluna, más rápida, se escapa). Solo si
## al empezar su actualización ya no está adyacente se reinicia el
## contador y vuelve a perseguir. Al quedar adyacente tras moverse
## pasa a WORKING y el contador empieza a contar al tick siguiente.
## En tarea de zona, si la presa sale del radio o muere se busca otra
## viva más cercana a la casilla de la zona; sin ninguna, la tarea se
## completa.
func _update_hunter(worker: Worker, task: WorkerTask) -> void:
	if worker.hp <= FaunaCatalog.WORKER_FLEE_HP:
		_start_flee(worker)
		return
	var creature: Creature = null
	if task.target_creature_id >= 0:
		creature = _hunt_target(task)
		if creature == null:
			_complete_task(task)
			return
	else:
		var current: Creature = get_creature(worker.hunt_creature_id)
		if current != null and current.alive \
				and FaunaCatalog.chebyshev(current.cell_idx,
						task.zone_cell, world.width) \
						<= FaunaCatalog.HUNT_ZONE_RADIUS:
			creature = current
		else:
			creature = _zone_target(task)
			if creature == null:
				_complete_task(task)
				return
			if creature.creature_id != worker.hunt_creature_id:
				worker.hunt_creature_id = creature.creature_id
				worker.attack_counter = 0
				worker.hunt_last_creature_cell = -1
				worker.hunt_repath_counter = 0
	if FaunaCatalog.chebyshev(worker.cell_idx, creature.cell_idx,
			world.width) <= 1:
		worker.state = Worker.State.WORKING
		worker.attack_counter += 1
		if worker.attack_counter >= FaunaCatalog.HUNT_ATTACK_TICKS:
			worker.attack_counter = 0
			creature.hp -= FaunaCatalog.HUNT_DAMAGE
			if creature.hp <= 0:
				_kill_creature(creature)
				return
		if worker.cell_idx != creature.cell_idx:
			var route: Dictionary = _find_path(worker.cell_idx, creature.cell_idx, true)
			if int(route["cost"]) >= 0:
				var path: PackedInt32Array = route["path"]
				worker.path = path
			else:
				worker.path = PackedInt32Array()
			if not worker.path.is_empty():
				_move_step(worker)
		else:
			worker.path = PackedInt32Array()
		return
	worker.attack_counter = 0
	worker.state = Worker.State.MOVING
	worker.hunt_repath_counter += 1
	if creature.cell_idx != worker.hunt_last_creature_cell \
			or worker.hunt_repath_counter >= 20 \
			or worker.path.is_empty():
		var route: Dictionary = _find_path(worker.cell_idx, creature.cell_idx, true)
		if int(route["cost"]) < 0:
			worker.path = PackedInt32Array()
			worker.hunt_repath_counter = 20
			return
		var path: PackedInt32Array = route["path"]
		worker.path = path
		worker.hunt_last_creature_cell = creature.cell_idx
		worker.hunt_repath_counter = 0
	if not worker.path.is_empty():
		_move_step(worker)
		if FaunaCatalog.chebyshev(worker.cell_idx, creature.cell_idx,
				world.width) <= 1:
			worker.state = Worker.State.WORKING
			worker.path = PackedInt32Array()


## Muerte de criatura: hp recortado a 0, alive = false (queda
## registrada), botín al banco con add() por recurso en orden de
## índice ascendente (el exceso sobre capacidad se pierde,
## documentado: el cazador lo trae y lo que no cabe no entra), evento
## creature_hunted, la tarea de caza directa sobre ella se completa
## (cazadores IDLE) y los cazadores de zona que la perseguían quedan
## libres para buscar otra presa en la zona.
func _kill_creature(creature: Creature) -> void:
	creature.hp = 0
	creature.alive = false
	var loot: Dictionary = FaunaCatalog.loot_of(creature.type_id)
	var resources: Array = loot.keys()
	resources.sort()
	for resource in resources:
		bank.add(int(resource), int(loot[resource]))
	creatures_hunted_count += 1
	_note_tutorial(&"creature_hunted")
	creature_hunted.emit(creature.creature_id, creature.type_id)
	var task_ids: Array[int] = []
	for task: WorkerTask in task_queue.tasks:
		task_ids.append(task.task_id)
	for task_id: int in task_ids:
		var task: WorkerTask = task_queue.get_task(task_id)
		if task == null or task.type != WorkerTask.Type.HUNT:
			continue
		if task.target_creature_id == creature.creature_id:
			_complete_task(task)
		elif task.zone_cell >= 0:
			for worker_id: int in task.assigned_worker_ids:
				var hunter: Worker = get_worker(worker_id)
				if hunter != null and hunter.hunt_creature_id \
						== creature.creature_id:
					hunter.hunt_creature_id = -1
					hunter.attack_counter = 0
					hunter.hunt_last_creature_cell = -1
					hunter.hunt_repath_counter = 0


# --- Fase 4: ejército y combate -------------------------------------------
# Espejo de la sección de combate de settlement_reference.py: mismas
# constantes (CombatSystem/catálogos), motivos, orden de tick y
# resultados enteros. Órdenes devuelven [ok, reason]; reveal_cell
# devuelve [ok, reason, outcome]. spawn_unit/spawn_enemy son API de
# prueba documentada (la presentación no las usa en juego normal).
# Motivos nuevos: unknown_unit, unknown_enemy, enemy_dead,
# not_barracks, queue_full, queue_empty, no_units, already_revealed,
# flagged, blocked, game_over.

func order_recruit(barracks_id: int, type_id: StringName) -> Array:
	var building: BuildingInstance = get_building(barracks_id)
	if building == null:
		return [false, &"unknown_instance"]
	if building.building_id != &"barracks":
		return [false, &"not_barracks"]
	if not building.is_built():
		return [false, &"not_built"]
	if not UnitCatalog.has_unit(type_id):
		return [false, &"unknown_unit"]
	if unit_locked_by_campaign(type_id):
		return [false, &"locked_by_campaign"]
	if not recruit_queues.has(barracks_id):
		recruit_queues[barracks_id] = []
	var queue: Array = recruit_queues[barracks_id]
	if queue.size() >= CombatSystem.RECRUIT_QUEUE_MAX:
		return [false, &"queue_full"]
	var entry: Dictionary = UnitCatalog.get_entry(type_id)
	if population() + int(entry["pop_cost"]) > pop_cap:
		return [false, &"population_cap"]
	if not bank.spend(UnitCatalog.cost_of(type_id)):
		return [false, &"cannot_afford"]
	var divisor: int = 100 + 25 * (building.level - 1)
	var ticks: int = (int(entry["train_ticks"]) * 100 + divisor - 1) \
			/ divisor
	queue.append([type_id, ticks])
	return [true, &"ok"]


## Cancela la última unidad encolada con reembolso completo.
func cancel_recruit(barracks_id: int) -> Array:
	var queue: Array = recruit_queues.get(barracks_id, [])
	if queue.is_empty():
		return [false, &"queue_empty"]
	var item: Array = queue[queue.size() - 1]
	queue.remove_at(queue.size() - 1)
	var cost: Dictionary = UnitCatalog.cost_of(StringName(item[0]))
	for key in cost.keys():
		bank.add(int(key), int(cost[key]))
	return [true, &"ok"]


func _update_recruitment() -> void:
	var barracks_ids: Array = recruit_queues.keys()
	barracks_ids.sort()
	for barracks_id in barracks_ids:
		var queue: Array = recruit_queues[barracks_id]
		if queue.is_empty():
			continue
		var building: BuildingInstance = get_building(
				int(barracks_id))
		if building == null or not building.is_built():
			continue
		var item: Array = queue[0]
		if int(item[1]) > 0:
			item[1] = int(item[1]) - 1
		if int(item[1]) > 0:
			continue
		var spawns: PackedInt32Array = _adjacent_transitable_cells(
				building.cell_idx)
		if spawns.is_empty():
			continue
		var type_id: StringName = StringName(item[0])
		queue.remove_at(0)
		var unit: MilitaryUnit = _create_unit(type_id, spawns[0])
		units_recruited_count += 1
		_note_tutorial(&"unit_recruited")
		unit_recruited.emit(unit.unit_id, type_id,
				building.instance_id)


func _create_unit(type_id: StringName, cell_idx: int) -> MilitaryUnit:
	var unit: MilitaryUnit = MilitaryUnit.new(_next_unit_id, type_id,
			cell_idx, world.width)
	_next_unit_id += 1
	units.append(unit)
	return unit


func spawn_unit(type_id: StringName, cell_idx: int) -> Array:
	if not UnitCatalog.has_unit(type_id):
		return [false, &"unknown_unit"]
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not is_transitable_cell(cell_idx):
		return [false, &"not_transitable"]
	var unit: MilitaryUnit = _create_unit(type_id, cell_idx)
	unit_recruited.emit(unit.unit_id, type_id, -1)
	return [true, &"ok"]


func _create_enemy(type_id: StringName, cell_idx: int,
		objective: StringName = &"debug", anchor_cell: int = -1,
		wave_index: int = 0, camp_id: int = -1) -> EnemyUnit:
	var enemy: EnemyUnit = EnemyUnit.new(_next_enemy_id, type_id,
			cell_idx, world.width, objective, anchor_cell,
			wave_index, camp_id)
	_next_enemy_id += 1
	enemies.append(enemy)
	if enemy.is_boss() and type_id != &"dragon_ceniza":
		_note_hint(&"first_boss")
	enemy_spawned.emit(enemy.enemy_id, type_id, cell_idx)
	return enemy


func spawn_enemy(type_id: StringName, cell_idx: int,
		objective: StringName = &"debug") -> Array:
	if not EnemyCatalog.has_enemy(type_id) \
			and not BossCatalog.has_boss(type_id):
		return [false, &"unknown_enemy"]
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not is_transitable_cell(cell_idx, &"hostile"):
		return [false, &"not_transitable"]
	_create_enemy(type_id, cell_idx, objective)
	return [true, &"ok"]


# --- Órdenes militares ------------------------------------------------------

func _formation_cells(center: int, count: int) -> Array[int]:
	var cell: Vector2i = world.coords(center)
	var candidates: Array = []
	for dy: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var x: int = cell.x + dx
			var y: int = cell.y + dy
			if not world.in_bounds(x, y):
				continue
			var idx: int = world.index(x, y)
			if is_transitable_cell(idx):
				candidates.append(
						[maxi(absi(dx), absi(dy)), dy, dx, idx])
	candidates.sort_custom(
			func(a: Array, b: Array) -> bool:
				if int(a[0]) != int(b[0]):
					return int(a[0]) < int(b[0])
				if int(a[1]) != int(b[1]):
					return int(a[1]) < int(b[1])
				return int(a[2]) < int(b[2]))
	var result: Array[int] = []
	for i: int in range(mini(count, candidates.size())):
		var item: Array = candidates[i]
		result.append(int(item[3]))
	while result.size() < count:
		result.append(center)
	return result


func _order_units_to_cell(unit_ids: Array, cell_idx: int,
		order: StringName) -> Array:
	if unit_ids.is_empty():
		return [false, &"no_units"]
	var selected: Array[MilitaryUnit] = []
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive or unit.in_dungeon:
			return [false, &"unknown_unit"]
		selected.append(unit)
	if cell_idx < 0 or cell_idx >= world.cell_count():
		return [false, &"out_of_bounds"]
	if not is_transitable_cell(cell_idx):
		return [false, &"not_transitable"]
	selected.sort_custom(
			func(a: MilitaryUnit, b: MilitaryUnit) -> bool:
				return a.unit_id < b.unit_id)
	var dests: Array[int] = _formation_cells(cell_idx, selected.size())
	var paths: Array = []
	for i: int in range(selected.size()):
		var route: Dictionary = _find_path(selected[i].cell_idx, dests[i], false)
		if int(route["cost"]) < 0:
			return [false, &"no_path"]
		paths.append(route["path"])
	for i: int in range(selected.size()):
		var unit: MilitaryUnit = selected[i]
		if order == &"patrol":
			unit.anchor_cell = unit.cell_idx
			unit.patrol_b_cell = dests[i]
			unit.patrol_to_b = true
		unit.order = order
		unit.dest_cell = dests[i]
		unit.target_enemy_id = -1
		var path: PackedInt32Array = paths[i]
		unit.path = path
		unit.state = &"moving" if not path.is_empty() else &"idle"
		unit.last_target_cell = -1
		unit.repath_counter = 0
	return [true, &"ok"]


func order_units_move(unit_ids: Array, cell_idx: int) -> Array:
	return _order_units_to_cell(unit_ids, cell_idx, &"move")


func order_units_attack_move(unit_ids: Array, cell_idx: int) -> Array:
	return _order_units_to_cell(unit_ids, cell_idx, &"attack_move")


func order_units_patrol(unit_ids: Array, cell_idx: int) -> Array:
	return _order_units_to_cell(unit_ids, cell_idx, &"patrol")


func order_units_attack(unit_ids: Array, enemy_id: int) -> Array:
	if unit_ids.is_empty():
		return [false, &"no_units"]
	var selected: Array[MilitaryUnit] = []
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive or unit.in_dungeon:
			return [false, &"unknown_unit"]
		selected.append(unit)
	var enemy: EnemyUnit = get_enemy(enemy_id)
	if enemy == null:
		return [false, &"unknown_enemy"]
	if not enemy.alive:
		return [false, &"enemy_dead"]
	for unit: MilitaryUnit in selected:
		unit.order = &"attack"
		unit.target_enemy_id = enemy_id
		unit.path = PackedInt32Array()
		unit.last_target_cell = -1
		unit.repath_counter = 0
		unit.state = &"chasing"
	return [true, &"ok"]


func order_units_hold(unit_ids: Array) -> Array:
	if unit_ids.is_empty():
		return [false, &"no_units"]
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive or unit.in_dungeon:
			return [false, &"unknown_unit"]
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		unit.order = &"hold"
		unit.anchor_cell = unit.cell_idx
		unit.dest_cell = unit.cell_idx
		unit.target_enemy_id = -1
		unit.path = PackedInt32Array()
		unit.state = &"holding"
	return [true, &"ok"]


func order_units_stop(unit_ids: Array) -> Array:
	if unit_ids.is_empty():
		return [false, &"no_units"]
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive or unit.in_dungeon:
			return [false, &"unknown_unit"]
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		unit.order = &"idle"
		unit.anchor_cell = unit.cell_idx
		unit.dest_cell = unit.cell_idx
		unit.target_enemy_id = -1
		unit.path = PackedInt32Array()
		unit.state = &"idle"
	return [true, &"ok"]


# --- Revelado y emboscada ---------------------------------------------------
## Revelado del jugador con la regla de Fase 4. Devuelve
## [ok, reason, outcome], outcome en revealed/ambush/lost/won/none.
## Peligro con ejército en radio (Chebyshev 3, explorador 5):
## emboscada — 2 trasgos y 1 orco, la unidad más cercana recibe
## AMBUSH_DAMAGE bruto físico, la casilla queda revelada y el
## peligro sale del tablero con los números recalculados exactos.
## Sin ejército: derrota, como antes.
func reveal_cell(idx: int) -> Array:
	if idx < 0 or idx >= world.cell_count():
		return [false, &"out_of_bounds", &"none"]
	if game.status != MinesweeperGame.Status.PLAYING:
		return [false, &"game_over", &"none"]
	var state: int = grid.states[idx]
	if state == GridData.TileState.REVEALED \
			or state == GridData.TileState.OCCUPIED:
		return [false, &"already_revealed", &"none"]
	if state == GridData.TileState.FLAGGED:
		return [false, &"flagged", &"none"]
	if state == GridData.TileState.BLOCKED:
		return [false, &"blocked", &"none"]
	if grid.is_danger(idx):
		var protectors: Array[MilitaryUnit] = []
		for unit: MilitaryUnit in exterior_units():
			var radius: int = CombatSystem.AMBUSH_EXPLORER_RADIUS \
					if unit.type_id == &"explorador" \
					else CombatSystem.AMBUSH_RADIUS
			if has_relic(&"manto_de_niebla"):
				radius += 2
			if CombatSystem.chebyshev_cells(unit.cell_idx, idx,
					world.width) <= radius:
				protectors.append(unit)
		if protectors.is_empty():
			game.reveal(idx)
			registry.register_revealed(PackedInt32Array([idx]))
			return [true, &"ok", &"lost"]
		var center_x: int = (idx % world.width) * 1000 + 500
		var center_y: int = (idx / world.width) * 1000 + 500
		var nearest: MilitaryUnit = protectors[0]
		var best_dist: int = CombatSystem.dist2_milli(
				nearest.pos_milli_x, nearest.pos_milli_y,
				center_x, center_y)
		for unit: MilitaryUnit in protectors:
			var dist: int = CombatSystem.dist2_milli(
					unit.pos_milli_x, unit.pos_milli_y,
					center_x, center_y)
			if dist < best_dist or (dist == best_dist
					and unit.unit_id < nearest.unit_id):
				best_dist = dist
				nearest = unit
		grid.contents[idx] = GridData.TileContent.EMPTY
		game.danger_count -= 1
		MinesweeperSolver.compute_numbers(grid)
		grid.states[idx] = GridData.TileState.REVEALED
		game.revealed_safe += 1
		registry.register_revealed(PackedInt32Array([idx]))
		var spawns: Array[int] = [idx]
		for neighbor: int in Pathfinder.adjacent_cells8(world, idx):
			if is_transitable_cell(neighbor, &"hostile"):
				spawns.append(neighbor)
		for i: int in range(CombatSystem.AMBUSH_COMPOSITION.size()):
			var cell: int = spawns[i] if i < spawns.size() else idx
			_create_enemy(CombatSystem.AMBUSH_COMPOSITION[i], cell,
					&"ambush", idx)
		_damage_unit(nearest, CombatSystem.AMBUSH_DAMAGE,
				&"physical", &"ambush")
		_note_tutorial(&"tile_revealed")
		_note_hint(&"first_ambush")
		ambush.emit(idx, nearest.unit_id)
		if game.revealed_safe >= game.total_safe():
			game.status = MinesweeperGame.Status.WON
			return [true, &"ok", &"won"]
		return [true, &"ok", &"ambush"]
	var newly: PackedInt32Array = game.reveal(idx)
	if newly.is_empty():
		return [false, &"already_revealed", &"none"]
	_register_revealed_restoring_occupied(newly)
	_note_tutorial(&"tile_revealed")
	if game.status == MinesweeperGame.Status.WON:
		return [true, &"ok", &"won"]
	return [true, &"ok", &"revealed"]


func _register_revealed_restoring_occupied(
		newly: PackedInt32Array) -> void:
	var occupied_touched: PackedInt32Array = PackedInt32Array()
	var to_register: PackedInt32Array = PackedInt32Array()
	for cell: int in newly:
		if building_cells.has(cell):
			occupied_touched.append(cell)
		else:
			to_register.append(cell)
	for cell: int in occupied_touched:
		grid.states[cell] = GridData.TileState.OCCUPIED
	if occupied_touched.size() > 0:
		game.revealed_safe -= occupied_touched.size()
		if game.revealed_safe < game.total_safe() \
				and game.status == MinesweeperGame.Status.WON:
			game.status = MinesweeperGame.Status.PLAYING
	registry.register_revealed(to_register)


# --- Movimiento de combate --------------------------------------------------

func _unit_speed(unit: MilitaryUnit) -> int:
	var speed: int = int(unit.definition()["speed_milli"])
	speed = speed * (100 + _modifier(&"unit_speed_percent")) / 100
	if unit.slow_ticks > 0:
		speed /= 2
	if military_starving:
		speed /= 2
	return maxi(1, speed)


func _enemy_speed(enemy: EnemyUnit) -> int:
	var speed: int = int(enemy.definition()["speed_milli"])
	if enemy.boss_phase >= 3:
		speed += 60
	if enemy.slow_ticks > 0:
		speed /= 2
	return maxi(1, speed)


func _unit_move_step(unit: MilitaryUnit, speed: int) -> bool:
	if unit.path.is_empty():
		return false
	var target: int = unit.path[0]
	var target_x: int = (target % world.width) * 1000 + 500
	var target_y: int = (target / world.width) * 1000 + 500
	var budget: int = speed
	var move_x: int = clampi(target_x - unit.pos_milli_x,
			-budget, budget)
	unit.pos_milli_x += move_x
	budget -= absi(move_x)
	var move_y: int = clampi(target_y - unit.pos_milli_y,
			-budget, budget)
	unit.pos_milli_y += move_y
	unit.cell_idx = (unit.pos_milli_y / 1000) * world.width \
			+ unit.pos_milli_x / 1000
	unit.charge_counter += 1
	if unit.pos_milli_x == target_x and unit.pos_milli_y == target_y:
		unit.path.remove_at(0)
		unit.cell_idx = target
	return true


func _enemy_move_step(enemy: EnemyUnit, speed: int) -> bool:
	if enemy.path.is_empty():
		return false
	var target: int = enemy.path[0]
	var target_x: int = (target % world.width) * 1000 + 500
	var target_y: int = (target / world.width) * 1000 + 500
	var budget: int = speed
	var move_x: int = clampi(target_x - enemy.pos_milli_x,
			-budget, budget)
	enemy.pos_milli_x += move_x
	budget -= absi(move_x)
	var move_y: int = clampi(target_y - enemy.pos_milli_y,
			-budget, budget)
	enemy.pos_milli_y += move_y
	enemy.cell_idx = (enemy.pos_milli_y / 1000) * world.width \
			+ enemy.pos_milli_x / 1000
	enemy.charge_counter += 1
	if enemy.pos_milli_x == target_x and enemy.pos_milli_y == target_y:
		enemy.path.remove_at(0)
		enemy.cell_idx = target
	return true


func _unit_path_to(unit: MilitaryUnit, goal: int,
		adjacent_ok: bool = false) -> bool:
	var route: Dictionary = _find_path(unit.cell_idx, goal, adjacent_ok)
	if int(route["cost"]) < 0:
		unit.path = PackedInt32Array()
		return false
	var path: PackedInt32Array = route["path"]
	unit.path = path
	return true


func _enemy_path_to(enemy: EnemyUnit, goal: int,
		adjacent_ok: bool = false) -> bool:
	var route: Dictionary = _find_path(enemy.cell_idx, goal, adjacent_ok, &"hostile")
	if int(route["cost"]) < 0:
		enemy.path = PackedInt32Array()
		return false
	var path: PackedInt32Array = route["path"]
	enemy.path = path
	return true


func _unit_chase_step(unit: MilitaryUnit, target_cell: int,
		speed: int, adjacent_ok: bool = true) -> void:
	unit.repath_counter += 1
	if target_cell != unit.last_target_cell \
			or unit.repath_counter >= CombatSystem.REPATH_TICKS \
			or unit.path.is_empty():
		_unit_path_to(unit, target_cell, adjacent_ok)
		unit.last_target_cell = target_cell
		unit.repath_counter = 0
	_unit_move_step(unit, speed)


func _enemy_chase_step(enemy: EnemyUnit, target_cell: int,
		speed: int, adjacent_ok: bool = true) -> void:
	enemy.repath_counter += 1
	if target_cell != enemy.last_target_cell \
			or enemy.repath_counter >= CombatSystem.REPATH_TICKS \
			or enemy.path.is_empty():
		_enemy_path_to(enemy, target_cell, adjacent_ok)
		enemy.last_target_cell = target_cell
		enemy.repath_counter = 0
	_enemy_move_step(enemy, speed)


func _in_range_milli(x: int, y: int, tx: int, ty: int,
		range_milli: int) -> bool:
	return CombatSystem.dist2_milli(x, y, tx, ty) \
			<= range_milli * range_milli


# --- Daño y muerte ----------------------------------------------------------

func _damage_enemy(enemy: EnemyUnit, raw: int,
		damage_type: StringName, source_type: StringName,
		source_unit_id: int = -1) -> void:
	if not enemy.alive:
		return
	var entry: Dictionary = enemy.definition()
	var armor: int = int(entry["armor"])
	if enemy.type_id == &"dragon_ceniza":
		if enemy.dragon_flying:
			# En vuelo el cuerpo a cuerpo no lo alcanza.
			if source_type in [&"guerrero", &"explorador",
					&"lancero", &"caballeria"]:
				return
			if damage_type != &"magic":
				armor += CombatSystem.DRAGON_FLYING_ARMOR_BONUS
		else:
			armor = maxi(0, armor
					- CombatSystem.DRAGON_GROUNDED_ARMOR_PENALTY)
	if source_unit_id >= 0:
		enemy.last_attacker_unit_id = source_unit_id
	enemy.hp -= CombatSystem.mitigated_damage(raw, armor, damage_type)
	if enemy.hp <= 0:
		_kill_enemy(enemy, source_unit_id)
		return
	if enemy.is_boss():
		_boss_phase_check(enemy)


func _kill_enemy(enemy: EnemyUnit,
		killer_unit_id: int = -1) -> void:
	enemy.hp = 0
	enemy.alive = false
	_add_loot(enemy.definition().get("loot", {}), true)
	enemy_died.emit(enemy.enemy_id, enemy.type_id, enemy.cell_idx)
	_award_kill_xp_main(enemy, killer_unit_id)
	if enemy.is_boss():
		var first_kill: bool = false
		if enemy.type_id == &"vorath" and not vorath_defeated:
			vorath_defeated = true
			first_kill = true
		elif enemy.type_id == &"dragon_ceniza" \
				and not dragon_defeated:
			dragon_defeated = true
			first_kill = true
		if first_kill:
			boss_defeated.emit(enemy.type_id)
			_add_renown(ProgressionCatalog.RENOWN_BOSS
					* (2 if enemy.type_id == &"dragon_ceniza"
					else 1))
			_grant_next_relic(&"boss")
			_queue_draft(&"boss")
			_check_objectives()
			_campaign_check()
	for unit: MilitaryUnit in units:
		if unit.target_enemy_id == enemy.enemy_id:
			unit.target_enemy_id = -1



func _damage_unit(unit: MilitaryUnit, raw: int,
		damage_type: StringName, source_type: StringName) -> void:
	if not unit.alive:
		return
	unit.hp -= CombatSystem.mitigated_damage(raw,
			_unit_armor_total(unit), damage_type)
	if source_type == &"arana" and unit.hp > 0:
		unit.slow_ticks = CombatSystem.SPIDER_SLOW_TICKS / 2 \
				if has_relic(&"frasco_antiveneno") \
				else CombatSystem.SPIDER_SLOW_TICKS
		if unit.poison_ticks == 0:
			unit.poison_counter = 0
		unit.poison_ticks = CombatSystem.SPIDER_POISON_TICKS
	if unit.hp <= 0:
		unit.hp = 0
		unit.alive = false
		unit.path = PackedInt32Array()
		unit_died.emit(unit.unit_id, unit.type_id, unit.cell_idx)


func _damage_worker_combat(worker: Worker, raw: int,
		source_type: StringName) -> void:
	if not worker.alive:
		return
	if source_type == &"arana":
		worker.slow_ticks = CombatSystem.SPIDER_SLOW_TICKS / 2 \
				if has_relic(&"frasco_antiveneno") \
				else CombatSystem.SPIDER_SLOW_TICKS
		if worker.poison_ticks == 0:
			worker.poison_counter = 0
		worker.poison_ticks = CombatSystem.SPIDER_POISON_TICKS
	_damage_worker(worker, raw)


func _damage_building_combat(building: BuildingInstance, raw: int,
		siege_bonus: int) -> void:
	if get_building(building.instance_id) == null:
		return
	building.hp -= CombatSystem.building_damage(raw, siege_bonus,
			building.building_id, _modifier(&"building_armor"))
	structure_under_attack.emit(building.instance_id,
			building.cell_idx)
	if building.hp <= 0:
		_remove_building(building, false)


func _spawn_projectile(faction: StringName, x: int, y: int,
		target_kind: StringName, target_id: int, target_x: int,
		target_y: int, speed: int, damage: int,
		damage_type: StringName, aoe_radius: int,
		source_type: StringName,
		source_unit_id: int = -1) -> Projectile:
	var projectile: Projectile = Projectile.new(_next_projectile_id,
			faction, x, y, target_kind, target_id, target_x, target_y,
			speed, damage, damage_type, aoe_radius, source_type,
			source_unit_id)
	_next_projectile_id += 1
	projectiles.append(projectile)
	return projectile


func _attack_enemy_with(unit: MilitaryUnit, entry: Dictionary,
		enemy: EnemyUnit, raw_bonus: int = 0) -> void:
	var raw: int = _unit_raw_damage(unit, entry, raw_bonus)
	if int(entry["projectile_speed_milli"]) > 0:
		var aoe: int = CombatSystem.MAGE_AOE_RADIUS_MILLI \
				if unit.type_id == &"mago" else 0
		_spawn_projectile(&"player", unit.pos_milli_x,
				unit.pos_milli_y, &"enemy", enemy.enemy_id,
				enemy.pos_milli_x, enemy.pos_milli_y,
				int(entry["projectile_speed_milli"]), raw,
				StringName(entry["damage_type"]), aoe, unit.type_id,
				unit.unit_id)
	else:
		_damage_enemy(enemy, raw, StringName(entry["damage_type"]),
				unit.type_id, unit.unit_id)


# --- Unidades: tick ---------------------------------------------------------

func _acquire_enemy(unit: MilitaryUnit) -> EnemyUnit:
	var entry: Dictionary = unit.definition()
	var best: EnemyUnit = null
	var best_dist: int = -1
	for enemy: EnemyUnit in alive_enemies():
		if CombatSystem.chebyshev_cells(unit.cell_idx,
				enemy.cell_idx, world.width) \
				> int(entry["sight_cells"]):
			continue
		var dist: int = CombatSystem.dist2_milli(unit.pos_milli_x,
				unit.pos_milli_y, enemy.pos_milli_x,
				enemy.pos_milli_y)
		if best == null or dist < best_dist or (dist == best_dist
				and (enemy.hp < best.hp or (enemy.hp == best.hp
				and enemy.enemy_id < best.enemy_id))):
			best = enemy
			best_dist = dist
	return best


func _update_unit(unit: MilitaryUnit) -> void:
	if not unit.alive:
		return
	var entry: Dictionary = unit.definition()
	if unit.cooldown > 0:
		unit.cooldown -= 1
	if unit.type_id == &"explorador":
		unit.reveal_counter += 1
		if unit.reveal_counter \
				>= CombatSystem.EXPLORER_REVEAL_PERIOD_TICKS:
			unit.reveal_counter = 0
			_explorer_reveal(unit)
	var target: EnemyUnit = get_enemy(unit.target_enemy_id)
	if target != null and not target.alive:
		target = null
		unit.target_enemy_id = -1
	if target == null and unit.order in [&"idle", &"attack_move",
			&"patrol", &"hold"]:
		target = _acquire_enemy(unit)
		if target != null:
			unit.target_enemy_id = target.enemy_id
	var speed: int = _unit_speed(unit)
	if target != null:
		if _in_range_milli(unit.pos_milli_x, unit.pos_milli_y,
				target.pos_milli_x, target.pos_milli_y,
				int(entry["range_milli"])):
			unit.state = &"attacking"
			if unit.cooldown == 0:
				var bonus: int = 0
				var tags: Array = target.definition().get("tags", [])
				if unit.type_id == &"lancero" and (tags.has(&"beast")
						or tags.has(&"mounted")):
					bonus += CombatSystem.LANCER_BONUS
				if target.type_id == &"dragon_ceniza":
					if unit.type_id == &"lancero" \
							and not target.dragon_flying:
						bonus += CombatSystem.DRAGON_LANCER_BONUS
					elif unit.type_id == &"arquero":
						bonus += CombatSystem.DRAGON_ARCHER_BONUS
					elif unit.type_id == &"mago":
						bonus += CombatSystem.DRAGON_MAGE_BONUS
				if unit.type_id == &"caballeria" \
						and unit.charge_counter \
						>= CombatSystem.CHARGE_TICKS:
					bonus += CombatSystem.CHARGE_BONUS
				_attack_enemy_with(unit, entry, target, bonus)
				unit.cooldown = int(entry["cooldown_ticks"])
				unit.charge_counter = 0
			return
		if unit.order == &"hold":
			unit.state = &"holding"
			unit.target_enemy_id = -1
			return
		unit.state = &"chasing"
		_unit_chase_step(unit, target.cell_idx, speed)
		return
	if unit.order == &"attack":
		unit.order = &"idle"
		unit.anchor_cell = unit.cell_idx
		unit.dest_cell = unit.cell_idx
		unit.state = &"idle"
		return
	if unit.order == &"hold":
		unit.state = &"holding"
		return
	if unit.order == &"patrol":
		var goal: int = unit.patrol_b_cell if unit.patrol_to_b \
				else unit.anchor_cell
		if unit.cell_idx == goal and unit.path.is_empty():
			unit.patrol_to_b = not unit.patrol_to_b
			goal = unit.patrol_b_cell if unit.patrol_to_b \
					else unit.anchor_cell
			_unit_path_to(unit, goal)
		elif unit.path.is_empty():
			_unit_path_to(unit, goal)
		unit.state = &"moving" if not unit.path.is_empty() else &"idle"
		_unit_move_step(unit, speed)
		return
	if unit.order == &"move" or unit.order == &"attack_move":
		if unit.path.is_empty():
			unit.order = &"idle"
			unit.anchor_cell = unit.dest_cell
			unit.state = &"idle"
			return
		unit.state = &"moving"
		_unit_move_step(unit, speed)
		if unit.path.is_empty():
			unit.order = &"idle"
			unit.anchor_cell = unit.dest_cell
			unit.state = &"idle"
		return
	if unit.cell_idx != unit.anchor_cell:
		if unit.path.is_empty():
			if not _unit_path_to(unit, unit.anchor_cell):
				unit.anchor_cell = unit.cell_idx
				unit.state = &"idle"
				return
		unit.state = &"moving"
		_unit_move_step(unit, speed)
		if unit.path.is_empty():
			unit.state = &"idle"
	else:
		unit.state = &"idle"


func _explorer_reveal(unit: MilitaryUnit) -> void:
	var center: Vector2i = world.coords(unit.cell_idx)
	var radius: int = 2 if has_relic(&"manto_de_niebla") else 1
	var revealed: int = 0
	for y: int in range(maxi(0, center.y - radius),
			mini(world.height, center.y + radius + 1)):
		for x: int in range(maxi(0, center.x - radius),
				mini(world.width, center.x + radius + 1)):
			var idx: int = world.index(x, y)
			if grid.states[idx] != GridData.TileState.HIDDEN:
				continue
			if grid.is_danger(idx):
				continue
			var newly: PackedInt32Array = game.reveal(idx)
			if not newly.is_empty():
				_register_revealed_restoring_occupied(newly)
				revealed += newly.size()
	if revealed > 0:
		explorer_revealed.emit(unit.unit_id, revealed)


# --- Torres defensivas ------------------------------------------------------
## Nivel: daño +6, alcance +500 y enfriamiento -3 por nivel extra.
func _update_towers() -> void:
	var building_ids: Array[int] = []
	for building: BuildingInstance in buildings:
		building_ids.append(building.instance_id)
	building_ids.sort()
	for building_id: int in building_ids:
		var building: BuildingInstance = get_building(building_id)
		if building == null \
				or building.building_id != &"defensive_tower" \
				or not building.is_built():
			continue
		var cooldown: int = int(tower_cooldowns.get(building_id, 0))
		if cooldown > 0:
			cooldown -= 1
			tower_cooldowns[building_id] = cooldown
		if cooldown > 0:
			continue
		var bx: int = (building.cell_idx % world.width) * 1000 + 500
		var by: int = (building.cell_idx / world.width) * 1000 + 500
		var range_milli: int = CombatSystem.TOWER_RANGE_MILLI \
				+ 500 * (building.level - 1) \
				+ (1000 if has_relic(&"campana_de_vigia") else 0)
		var best: EnemyUnit = null
		var best_dist: int = -1
		for enemy: EnemyUnit in alive_enemies():
			var dist: int = CombatSystem.dist2_milli(bx, by,
					enemy.pos_milli_x, enemy.pos_milli_y)
			if dist > range_milli * range_milli:
				continue
			if best == null or dist < best_dist or (dist == best_dist
					and (enemy.hp < best.hp or (enemy.hp == best.hp
					and enemy.enemy_id < best.enemy_id))):
				best = enemy
				best_dist = dist
		if best == null:
			continue
		var damage: int = CombatSystem.TOWER_DAMAGE \
				+ 6 * (building.level - 1)
		_spawn_projectile(&"player", bx, by, &"enemy", best.enemy_id,
				best.pos_milli_x, best.pos_milli_y,
				CombatSystem.TOWER_PROJECTILE_SPEED_MILLI, damage,
				&"physical", 0, &"defensive_tower")
		tower_cooldowns[building_id] = \
				CombatSystem.TOWER_COOLDOWN_TICKS \
				- 3 * (building.level - 1)


# --- Enemigos: IA por estados -----------------------------------------------
# Prioridad documentada: 1) trasgo con poca vida huye; 2) troll/jefe
# unidad en alcance o edificio cercano (asedio); 3) unidad en vista,
# trabajador cercano, campamento patrulla, si no centro de mando;
# 4) sin ruta: asediar el edificio bloqueante alcanzable más barato.

func _nearest_building(enemy: EnemyUnit,
		max_chebyshev: int = -1) -> BuildingInstance:
	var best: BuildingInstance = null
	var best_dist: int = -1
	for building: BuildingInstance in buildings:
		var dist: int = CombatSystem.chebyshev_cells(enemy.cell_idx,
				building.cell_idx, world.width)
		if max_chebyshev >= 0 and dist > max_chebyshev:
			continue
		if best == null or dist < best_dist or (dist == best_dist
				and building.instance_id < best.instance_id):
			best = building
			best_dist = dist
	return best


func _blocking_building(enemy: EnemyUnit) -> BuildingInstance:
	var best: BuildingInstance = null
	var best_cost: int = -1
	for building: BuildingInstance in buildings:
		var route: Dictionary = _find_path(enemy.cell_idx, building.cell_idx, true, &"hostile")
		var cost: int = int(route["cost"])
		if cost < 0:
			continue
		if best == null or cost < best_cost or (cost == best_cost
				and building.instance_id < best.instance_id):
			best = building
			best_cost = cost
	return best


## Devuelve {"kind": unit/worker/building/none, ...} según prioridad.
func _enemy_pick_target(enemy: EnemyUnit) -> Dictionary:
	var entry: Dictionary = enemy.definition()
	if enemy.type_id == &"troll" or enemy.is_boss():
		var close: MilitaryUnit = null
		var close_dist: int = -1
		var limit: int = int(entry["range_milli"]) + 500
		for unit: MilitaryUnit in exterior_units():
			var dist: int = CombatSystem.dist2_milli(
					enemy.pos_milli_x, enemy.pos_milli_y,
					unit.pos_milli_x, unit.pos_milli_y)
			if dist <= limit * limit and (close == null
					or dist < close_dist or (dist == close_dist
					and unit.unit_id < close.unit_id)):
				close = unit
				close_dist = dist
		if close != null:
			return {"kind": &"unit", "unit": close}
		var building: BuildingInstance = _nearest_building(enemy, 6)
		if building != null:
			return {"kind": &"building", "building": building}
	var best_unit: MilitaryUnit = null
	var best_dist: int = -1
	for unit: MilitaryUnit in exterior_units():
		if CombatSystem.chebyshev_cells(enemy.cell_idx, unit.cell_idx,
				world.width) > int(entry["sight_cells"]):
			continue
		var dist: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, unit.pos_milli_x,
				unit.pos_milli_y)
		if best_unit == null or dist < best_dist \
				or (dist == best_dist and (unit.hp < best_unit.hp
				or (unit.hp == best_unit.hp
				and unit.unit_id < best_unit.unit_id))):
			best_unit = unit
			best_dist = dist
	if best_unit != null:
		return {"kind": &"unit", "unit": best_unit}
	var best_worker: Worker = null
	var worker_dist: int = -1
	for worker: Worker in workers:
		if not worker.alive:
			continue
		if CombatSystem.chebyshev_cells(enemy.cell_idx,
				worker.cell_idx, world.width) > 3:
			continue
		var dist: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, worker.pos_milli_x,
				worker.pos_milli_y)
		if best_worker == null or dist < worker_dist \
				or (dist == worker_dist
				and (worker.hp < best_worker.hp
				or (worker.hp == best_worker.hp
				and worker.worker_id < best_worker.worker_id))):
			best_worker = worker
			worker_dist = dist
	if best_worker != null:
		return {"kind": &"worker", "worker": best_worker}
	if enemy.objective == &"camp":
		return {"kind": &"none"}
	var center: BuildingInstance = command_center()
	if center != null:
		return {"kind": &"building", "building": center}
	var nearest: BuildingInstance = _nearest_building(enemy)
	if nearest != null:
		return {"kind": &"building", "building": nearest}
	return {"kind": &"none"}


func _enemy_attack_person(enemy: EnemyUnit, entry: Dictionary,
		kind: StringName, target_id: int, tx: int, ty: int) -> void:
	var raw: int = int(entry["damage"])
	if enemy.type_id == &"dragon_ceniza" and enemy.boss_phase >= 3:
		raw += CombatSystem.DRAGON_FURY_DAMAGE_BONUS
	if enemy.type_id == &"bestia" and enemy.charge_counter \
			>= CombatSystem.BEAST_CHARGE_TICKS:
		raw += CombatSystem.BEAST_CHARGE_BONUS
	if int(entry["projectile_speed_milli"]) > 0:
		_spawn_projectile(&"enemy", enemy.pos_milli_x,
				enemy.pos_milli_y, kind, target_id, tx, ty,
				int(entry["projectile_speed_milli"]), raw,
				StringName(entry["damage_type"]), 0, enemy.type_id)
	elif kind == &"unit":
		var unit: MilitaryUnit = get_unit(target_id)
		if unit != null:
			_damage_unit(unit, raw,
					StringName(entry["damage_type"]), enemy.type_id)
	else:
		var worker: Worker = get_worker(target_id)
		if worker != null:
			_damage_worker_combat(worker, raw, enemy.type_id)
	enemy.charge_counter = 0


func _update_enemy(enemy: EnemyUnit) -> void:
	if not enemy.alive:
		return
	var entry: Dictionary = enemy.definition()
	if enemy.cooldown > 0:
		enemy.cooldown -= 1
	if enemy.type_id == &"dragon_ceniza" \
			and _dragon_step(enemy, entry):
		return
	if enemy.type_id == &"vorath" and _boss_slam_step(enemy, entry):
		return
	var speed: int = _enemy_speed(enemy)
	if enemy.type_id == &"trasgo" and enemy.hp * 100 \
			<= int(entry["hp"]) * CombatSystem.FLEE_HP_PERCENT:
		if enemy.cell_idx == enemy.anchor_cell:
			enemy.alive = false
			enemy.escaped = true
			enemy_escaped.emit(enemy.enemy_id, enemy.type_id)
			return
		var route: Dictionary = _find_path(enemy.cell_idx, enemy.anchor_cell, false, &"hostile")
		if int(route["cost"]) >= 0:
			enemy.ai_state = &"flee"
			enemy.target_kind = &""
			enemy.target_id = -1
			_enemy_chase_step(enemy, enemy.anchor_cell, speed,
					false)
			return
		# Acorralado: pelea.
	var pick: Dictionary = _enemy_pick_target(enemy)
	var kind: StringName = StringName(pick.get("kind", &"none"))
	if kind == &"none":
		enemy.target_kind = &""
		enemy.target_id = -1
		if CombatSystem.chebyshev_cells(enemy.cell_idx,
				enemy.anchor_cell, world.width) \
				> CombatSystem.CAMP_LEASH_CELLS:
			enemy.ai_state = &"return"
			_enemy_chase_step(enemy, enemy.anchor_cell, speed,
					false)
			return
		enemy.ai_state = &"patrol"
		enemy.wander_counter += 1
		if enemy.cell_idx == enemy.patrol_target_cell \
				or enemy.wander_counter >= 100:
			enemy.wander_counter = 0
			var candidates: Array[int] = []
			var anchor: Vector2i = world.coords(enemy.anchor_cell)
			for y: int in range(maxi(0, anchor.y - 3),
					mini(world.height, anchor.y + 4)):
				for x: int in range(maxi(0, anchor.x - 3),
						mini(world.width, anchor.x + 4)):
					var idx: int = world.index(x, y)
					if is_transitable_cell(idx, &"hostile"):
						candidates.append(idx)
			if not candidates.is_empty():
				enemy.patrol_target_cell = candidates[
						combat_rng.randbelow(candidates.size())]
				_enemy_path_to(enemy, enemy.patrol_target_cell)
		elif enemy.path.is_empty() \
				and enemy.cell_idx != enemy.patrol_target_cell:
			_enemy_path_to(enemy, enemy.patrol_target_cell)
		_enemy_move_step(enemy, speed)
		return
	if kind == &"unit" or kind == &"worker":
		var target_id: int
		var tx: int
		var ty: int
		var target_cell: int
		if kind == &"unit":
			var unit: MilitaryUnit = pick["unit"]
			target_id = unit.unit_id
			tx = unit.pos_milli_x
			ty = unit.pos_milli_y
			target_cell = unit.cell_idx
		else:
			var worker: Worker = pick["worker"]
			target_id = worker.worker_id
			tx = worker.pos_milli_x
			ty = worker.pos_milli_y
			target_cell = worker.cell_idx
		enemy.target_kind = kind
		enemy.target_id = target_id
		var dist2: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, tx, ty)
		var range_milli: int = int(entry["range_milli"])
		if enemy.type_id == &"esqueleto" \
				and dist2 < int(entry["min_range_milli"]) \
				* int(entry["min_range_milli"]):
			enemy.ai_state = &"chase"
			_skeleton_retreat(enemy, tx, ty, speed)
			return
		if dist2 <= range_milli * range_milli:
			enemy.ai_state = &"attack"
			if enemy.cooldown == 0:
				_enemy_attack_person(enemy, entry, kind, target_id,
						tx, ty)
				enemy.cooldown = int(entry["cooldown_ticks"])
			return
		# Fase 5: persona inalcanzable tras muralla/puerta: en vez de
		# atascarse, asedia el edificio bloqueante.
		var person_route: Dictionary = _find_path(enemy.cell_idx,
				target_cell, true, &"hostile")
		if int(person_route["cost"]) < 0:
			var blocker: BuildingInstance = _blocking_building(enemy)
			if blocker != null:
				enemy.ai_state = &"siege"
				enemy.target_kind = &"building"
				enemy.target_id = blocker.instance_id
				var kx: int = (blocker.cell_idx % world.width) \
						* 1000 + 500
				var ky: int = (blocker.cell_idx / world.width) \
						* 1000 + 500
				if CombatSystem.dist2_milli(enemy.pos_milli_x,
						enemy.pos_milli_y, kx, ky) \
						<= range_milli * range_milli:
					if enemy.cooldown == 0:
						_damage_building_combat(blocker,
								int(entry["damage"]),
								int(entry["siege_bonus"]))
						enemy.cooldown = int(
								entry["cooldown_ticks"])
						enemy.charge_counter = 0
					return
				_enemy_chase_step(enemy, blocker.cell_idx, speed)
				return
		enemy.ai_state = &"chase"
		_enemy_chase_step(enemy, target_cell, speed)
		return
	# Edificio: asedio.
	var building: BuildingInstance = pick["building"]
	enemy.target_kind = &"building"
	enemy.target_id = building.instance_id
	enemy.ai_state = &"siege"
	var bx: int = (building.cell_idx % world.width) * 1000 + 500
	var by: int = (building.cell_idx / world.width) * 1000 + 500
	var range_milli: int = int(entry["range_milli"])
	if CombatSystem.dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
			bx, by) <= range_milli * range_milli:
		if enemy.cooldown == 0:
			if int(entry["projectile_speed_milli"]) > 0:
				_spawn_projectile(&"enemy", enemy.pos_milli_x,
						enemy.pos_milli_y, &"building",
						building.instance_id, bx, by,
						int(entry["projectile_speed_milli"]),
						int(entry["damage"])
						+ int(entry["siege_bonus"]),
						StringName(entry["damage_type"]), 0,
						enemy.type_id)
			else:
				_damage_building_combat(building,
						int(entry["damage"]),
						int(entry["siege_bonus"]))
			enemy.cooldown = int(entry["cooldown_ticks"])
			enemy.charge_counter = 0
		return
	var route: Dictionary = _find_path(enemy.cell_idx, building.cell_idx, true, &"hostile")
	if int(route["cost"]) >= 0:
		_enemy_chase_step(enemy, building.cell_idx, speed)
		return
	var blocker: BuildingInstance = _blocking_building(enemy)
	if blocker == null:
		enemy.ai_state = &"patrol"
		return
	enemy.target_id = blocker.instance_id
	var kx: int = (blocker.cell_idx % world.width) * 1000 + 500
	var ky: int = (blocker.cell_idx / world.width) * 1000 + 500
	if CombatSystem.dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
			kx, ky) <= range_milli * range_milli:
		if enemy.cooldown == 0:
			if int(entry["projectile_speed_milli"]) > 0:
				_spawn_projectile(&"enemy", enemy.pos_milli_x,
						enemy.pos_milli_y, &"building",
						blocker.instance_id, kx, ky,
						int(entry["projectile_speed_milli"]),
						int(entry["damage"])
						+ int(entry["siege_bonus"]),
						StringName(entry["damage_type"]), 0,
						enemy.type_id)
			else:
				_damage_building_combat(blocker,
						int(entry["damage"]),
						int(entry["siege_bonus"]))
			enemy.cooldown = int(entry["cooldown_ticks"])
			enemy.charge_counter = 0
		return
	_enemy_chase_step(enemy, blocker.cell_idx, speed)


## Orden de vecinas N, E, S, O (espejo del adjacent4 de Python).
func _skeleton_retreat(enemy: EnemyUnit, tx: int, ty: int,
		speed: int) -> void:
	var cell: Vector2i = world.coords(enemy.cell_idx)
	var offsets: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, 0)]
	var best_cell: int = -1
	var best_dist: int = -1
	for offset: Vector2i in offsets:
		var x: int = cell.x + offset.x
		var y: int = cell.y + offset.y
		if not world.in_bounds(x, y):
			continue
		var idx: int = world.index(x, y)
		if not is_transitable_cell(idx, &"hostile"):
			continue
		var cx: int = x * 1000 + 500
		var cy: int = y * 1000 + 500
		var dist: int = CombatSystem.dist2_milli(cx, cy, tx, ty)
		if dist > best_dist:
			best_dist = dist
			best_cell = idx
	if best_cell < 0:
		return
	_enemy_path_to(enemy, best_cell)
	_enemy_move_step(enemy, speed)


# --- Jefe: Vorath -----------------------------------------------------------

func _boss_phase_check(enemy: EnemyUnit) -> void:
	var percent: int = enemy.hp * 100 / enemy.hp_max
	var phase: int = 1
	if percent <= CombatSystem.BOSS_PHASE3_PERCENT:
		phase = 3
	elif percent <= CombatSystem.BOSS_PHASE2_PERCENT:
		phase = 2
	if phase <= enemy.boss_phase:
		return
	enemy.boss_phase = phase
	boss_phase_changed.emit(enemy.type_id, phase)
	var composition: Array = []
	if enemy.type_id == &"dragon_ceniza":
		if phase >= 2 and not enemy.boss_called:
			enemy.boss_called = true
			composition = Array(CombatSystem.DRAGON_CALL_PHASE2)
		if phase >= 3 and not enemy.dragon_called_final:
			enemy.dragon_called_final = true
			composition.append_array(
					Array(CombatSystem.DRAGON_CALL_PHASE3))
	elif phase >= 2 and not enemy.boss_called:
		enemy.boss_called = true
		for i: int in range(CombatSystem.BOSS_CALL_COUNT):
			composition.append(&"trasgo")
	if composition.is_empty():
		return
	var spawns: PackedInt32Array = _adjacent_transitable_cells(
			enemy.cell_idx, &"hostile")
	for i: int in range(composition.size()):
		var cell: int = spawns[i] if i < spawns.size() \
				else enemy.cell_idx
		var minion: EnemyUnit = _create_enemy(
				StringName(composition[i]), cell, &"boss_call",
				cell, enemy.wave_index)
		if active_wave_index > 0:
			wave_enemy_ids.append(minion.enemy_id)


## Golpe de área telegrafiado de la fase 3; true si consume el tick.
func _boss_slam_step(enemy: EnemyUnit, entry: Dictionary) -> bool:
	if enemy.boss_phase < 3:
		return false
	if enemy.slam_telegraph_ticks > 0:
		enemy.ai_state = &"attack"
		enemy.slam_telegraph_ticks -= 1
		if enemy.slam_telegraph_ticks == 0:
			var cx: int = (enemy.slam_cell % world.width) * 1000 + 500
			var cy: int = (enemy.slam_cell / world.width) * 1000 + 500
			var radius2: int = CombatSystem.BOSS_SLAM_RADIUS_MILLI \
					* CombatSystem.BOSS_SLAM_RADIUS_MILLI
			for unit: MilitaryUnit in exterior_units():
				if CombatSystem.dist2_milli(unit.pos_milli_x,
						unit.pos_milli_y, cx, cy) <= radius2:
					_damage_unit(unit,
							CombatSystem.BOSS_SLAM_DAMAGE,
							&"physical", enemy.type_id)
			for worker: Worker in workers:
				if worker.alive and CombatSystem.dist2_milli(
						worker.pos_milli_x, worker.pos_milli_y,
						cx, cy) <= radius2:
					_damage_worker(worker,
							CombatSystem.BOSS_SLAM_DAMAGE)
			boss_slam.emit(enemy.slam_cell)
			_record_impact(cx, cy, &"boss_slam")
			enemy.slam_cell = -1
		return true
	enemy.slam_counter += 1
	if enemy.slam_counter < CombatSystem.BOSS_SLAM_PERIOD_TICKS:
		return false
	enemy.slam_counter = 0
	var best_cell: int = -1
	var best_dist: int = -1
	var sight: int = int(entry["sight_cells"]) + 2
	for unit: MilitaryUnit in exterior_units():
		if CombatSystem.chebyshev_cells(enemy.cell_idx, unit.cell_idx,
				world.width) > sight:
			continue
		var dist: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, unit.pos_milli_x,
				unit.pos_milli_y)
		if best_cell < 0 or dist < best_dist:
			best_dist = dist
			best_cell = unit.cell_idx
	for worker: Worker in workers:
		if not worker.alive:
			continue
		if CombatSystem.chebyshev_cells(enemy.cell_idx,
				worker.cell_idx, world.width) > sight:
			continue
		var dist: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, worker.pos_milli_x,
				worker.pos_milli_y)
		if best_cell < 0 or dist < best_dist:
			best_dist = dist
			best_cell = worker.cell_idx
	if best_cell < 0:
		return false
	enemy.slam_cell = best_cell
	enemy.slam_telegraph_ticks = CombatSystem.BOSS_SLAM_TELEGRAPH_TICKS
	enemy.ai_state = &"attack"
	boss_slam_telegraphed.emit(best_cell)
	return true



# --- Dragón: Vharok, la Corona de Ceniza (Fase 8) ---------------------------
## Ciclo tierra (180 ticks) / vuelo (120 ticks). En vuelo se mueve en
## línea recta ignorando murallas y solo lo alcanzan arqueros, magos,
## torres y cartas (el cuerpo a cuerpo no llega, ver _damage_enemy);
## en tierra su armadura baja y los lanceros hacen daño extra.
## Aliento en área telegrafiado, llamada al 60 % y furia al 30 %
## (segunda llamada, aliento más frecuente y +12 de daño).

func _dragon_schedule_step() -> void:
	if dragon_spawned or dragon_defeated or dragon_tick <= 0:
		return
	var due: bool = tick_count >= dragon_tick
	if dragon_reveal_percent > 0 \
			and reveal_percent() >= dragon_reveal_percent:
		due = true
	if not due:
		return
	var candidates: Array[int] = _spawn_candidates(12)
	if candidates.is_empty():
		candidates = _spawn_candidates(6)
	if candidates.is_empty():
		return
	var center: BuildingInstance = command_center()
	var best_cell: int = candidates[0]
	var best_dist: int = -1
	for cell: int in candidates:
		var dist: int = CombatSystem.chebyshev_cells(cell,
				center.cell_idx if center != null else world.start_cell,
				world.width)
		if dist > best_dist:
			best_dist = dist
			best_cell = cell
	dragon_spawned = true
	var dragon: EnemyUnit = _create_enemy(&"dragon_ceniza", best_cell,
			&"dragon", best_cell)
	dragon.dragon_flying = true
	dragon.dragon_state_ticks = 0
	_note_hint(&"dragon_arrived")
	dragon_arrived.emit(best_cell)
	dragon_flight_changed.emit(true)


func _dragon_step(enemy: EnemyUnit, entry: Dictionary) -> bool:
	enemy.dragon_state_ticks += 1
	# Aliento telegrafiado en curso: quieto hasta soltarlo.
	if enemy.breath_telegraph_ticks > 0:
		enemy.ai_state = &"attack"
		enemy.breath_telegraph_ticks -= 1
		if enemy.breath_telegraph_ticks == 0:
			_dragon_breath_impact(enemy)
		return true
	enemy.breath_counter += 1
	var period: int = CombatSystem.DRAGON_BREATH_FURY_PERIOD_TICKS \
			if enemy.boss_phase >= 3 \
			else CombatSystem.DRAGON_BREATH_PERIOD_TICKS
	if enemy.breath_counter >= period:
		var target_cell: int = _dragon_breath_target(enemy, entry)
		if target_cell >= 0:
			enemy.breath_counter = 0
			enemy.breath_cell = target_cell
			enemy.breath_telegraph_ticks = \
					CombatSystem.DRAGON_BREATH_TELEGRAPH_TICKS
			enemy.ai_state = &"attack"
			_note_hint(&"dragon_breath")
			dragon_breath_telegraphed.emit(target_cell)
			return true
	if enemy.dragon_flying:
		if enemy.dragon_state_ticks >= CombatSystem.DRAGON_FLIGHT_TICKS:
			_dragon_land(enemy)
			return true
		_dragon_flight_move(enemy, entry)
		return true
	if enemy.dragon_state_ticks >= CombatSystem.DRAGON_GROUNDED_TICKS:
		enemy.dragon_flying = true
		enemy.dragon_state_ticks = 0
		enemy.path = PackedInt32Array()
		dragon_flight_changed.emit(true)
		return true
	return false


## Casilla con más personas/edificios en el radio de aliento, dentro
## de la vista del dragón; -1 si no hay objetivo.
func _dragon_breath_target(enemy: EnemyUnit,
		entry: Dictionary) -> int:
	var sight: int = int(entry["sight_cells"]) + 2
	var best_cell: int = -1
	var best_score: int = 0
	var cells: Array[int] = []
	for unit: MilitaryUnit in exterior_units():
		cells.append(unit.cell_idx)
	for worker: Worker in workers:
		if worker.alive:
			cells.append(worker.cell_idx)
	var center: BuildingInstance = command_center()
	if center != null:
		cells.append(center.cell_idx)
	for cell: int in cells:
		if CombatSystem.chebyshev_cells(enemy.cell_idx, cell,
				world.width) > sight:
			continue
		var cx: int = (cell % world.width) * 1000 + 500
		var cy: int = (cell / world.width) * 1000 + 500
		var score: int = 0
		for unit: MilitaryUnit in exterior_units():
			if CombatSystem.dist2_milli(unit.pos_milli_x,
					unit.pos_milli_y, cx, cy) \
					<= CombatSystem.DRAGON_BREATH_RADIUS_MILLI \
					* CombatSystem.DRAGON_BREATH_RADIUS_MILLI:
				score += 2
		for worker: Worker in workers:
			if worker.alive and CombatSystem.dist2_milli(
					worker.pos_milli_x, worker.pos_milli_y, cx, cy) \
					<= CombatSystem.DRAGON_BREATH_RADIUS_MILLI \
					* CombatSystem.DRAGON_BREATH_RADIUS_MILLI:
				score += 1
		if score > best_score:
			best_score = score
			best_cell = cell
	return best_cell


func _dragon_breath_impact(enemy: EnemyUnit) -> void:
	var cell: int = enemy.breath_cell
	enemy.breath_cell = -1
	if cell < 0:
		return
	var cx: int = (cell % world.width) * 1000 + 500
	var cy: int = (cell / world.width) * 1000 + 500
	var radius2: int = CombatSystem.DRAGON_BREATH_RADIUS_MILLI \
			* CombatSystem.DRAGON_BREATH_RADIUS_MILLI
	for unit: MilitaryUnit in exterior_units():
		if CombatSystem.dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
				cx, cy) <= radius2:
			_damage_unit(unit, CombatSystem.DRAGON_BREATH_DAMAGE,
					&"magic", enemy.type_id)
	for worker: Worker in workers:
		if worker.alive and CombatSystem.dist2_milli(
				worker.pos_milli_x, worker.pos_milli_y, cx, cy) \
				<= radius2:
			_damage_worker(worker, CombatSystem.DRAGON_BREATH_DAMAGE)
	var building_ids: Array[int] = []
	for building: BuildingInstance in buildings:
		building_ids.append(building.instance_id)
	for building_id: int in building_ids:
		var building: BuildingInstance = get_building(building_id)
		if building == null:
			continue
		var bx: int = (building.cell_idx % world.width) * 1000 + 500
		var by: int = (building.cell_idx / world.width) * 1000 + 500
		if CombatSystem.dist2_milli(bx, by, cx, cy) <= radius2:
			_damage_building_combat(building,
					CombatSystem.DRAGON_BREATH_BUILDING_DAMAGE, 0)
	dragon_breath.emit(cell)
	_record_impact(cx, cy, &"dragon_breath")


## En vuelo: línea recta hacia el centro de mando (ignora murallas
## y terreno) y proyectil mágico si está en alcance.
func _dragon_flight_move(enemy: EnemyUnit, entry: Dictionary) -> void:
	var center: BuildingInstance = command_center()
	if center == null:
		return
	var tx: int = (center.cell_idx % world.width) * 1000 + 500
	var ty: int = (center.cell_idx / world.width) * 1000 + 500
	var range_milli: int = int(entry["range_milli"])
	enemy.ai_state = &"siege"
	enemy.target_kind = &"building"
	enemy.target_id = center.instance_id
	if CombatSystem.dist2_milli(enemy.pos_milli_x, enemy.pos_milli_y,
			tx, ty) <= range_milli * range_milli:
		if enemy.cooldown == 0:
			var raw: int = int(entry["damage"]) \
					+ int(entry["siege_bonus"])
			if enemy.boss_phase >= 3:
				raw += CombatSystem.DRAGON_FURY_DAMAGE_BONUS
			_spawn_projectile(&"enemy", enemy.pos_milli_x,
					enemy.pos_milli_y, &"building",
					center.instance_id, tx, ty,
					int(entry["projectile_speed_milli"]), raw,
					&"magic", 0, enemy.type_id)
			enemy.cooldown = int(entry["cooldown_ticks"])
		return
	var dx: int = tx - enemy.pos_milli_x
	var dy: int = ty - enemy.pos_milli_y
	var dist: int = CombatSystem.isqrt(dx * dx + dy * dy)
	if dist <= 0:
		return
	var speed: int = int(entry["speed_milli"]) * 7 / 4
	enemy.pos_milli_x += dx * speed / dist
	enemy.pos_milli_y += dy * speed / dist
	enemy.pos_milli_x = clampi(enemy.pos_milli_x, 500,
			world.width * 1000 - 500)
	enemy.pos_milli_y = clampi(enemy.pos_milli_y, 500,
			world.height * 1000 - 500)
	enemy.cell_idx = (enemy.pos_milli_y / 1000) * world.width \
			+ enemy.pos_milli_x / 1000


## Aterrizaje: casilla transitable cercana e impacto en área.
func _dragon_land(enemy: EnemyUnit) -> void:
	var landing: int = enemy.cell_idx
	if not is_transitable_cell(landing, &"hostile"):
		landing = -1
		var origin: Vector2i = world.coords(enemy.cell_idx)
		for radius: int in range(1, 5):
			for y: int in range(maxi(0, origin.y - radius),
					mini(world.height, origin.y + radius + 1)):
				for x: int in range(maxi(0, origin.x - radius),
						mini(world.width, origin.x + radius + 1)):
					var idx: int = world.index(x, y)
					if is_transitable_cell(idx, &"hostile"):
						landing = idx
						break
				if landing >= 0:
					break
			if landing >= 0:
				break
	if landing < 0:
		# Sin sitio: sigue volando un ciclo más.
		enemy.dragon_state_ticks = 0
		return
	enemy.cell_idx = landing
	enemy.pos_milli_x = (landing % world.width) * 1000 + 500
	enemy.pos_milli_y = (landing / world.width) * 1000 + 500
	enemy.path = PackedInt32Array()
	enemy.dragon_flying = false
	enemy.dragon_state_ticks = 0
	var radius2: int = CombatSystem.DRAGON_LAND_RADIUS_MILLI \
			* CombatSystem.DRAGON_LAND_RADIUS_MILLI
	for unit: MilitaryUnit in exterior_units():
		if CombatSystem.dist2_milli(unit.pos_milli_x, unit.pos_milli_y,
				enemy.pos_milli_x, enemy.pos_milli_y) <= radius2:
			_damage_unit(unit, CombatSystem.DRAGON_LAND_DAMAGE,
					&"physical", enemy.type_id)
	for worker: Worker in workers:
		if worker.alive and CombatSystem.dist2_milli(
				worker.pos_milli_x, worker.pos_milli_y,
				enemy.pos_milli_x, enemy.pos_milli_y) <= radius2:
			_damage_worker(worker, CombatSystem.DRAGON_LAND_DAMAGE)
	_record_impact(enemy.pos_milli_x, enemy.pos_milli_y,
			&"dragon_land")
	dragon_flight_changed.emit(false)


# --- Proyectiles ------------------------------------------------------------

func _record_impact(x: int, y: int, kind: StringName) -> void:
	impacts.append([tick_count, x, y, kind])
	if impacts.size() > 64:
		impacts.remove_at(0)


func _update_projectiles() -> void:
	for projectile: Projectile in projectiles:
		if not projectile.alive:
			continue
		var target_alive: bool = false
		match projectile.target_kind:
			&"enemy":
				var enemy: EnemyUnit = get_enemy(projectile.target_id)
				if enemy != null and enemy.alive:
					projectile.target_x = enemy.pos_milli_x
					projectile.target_y = enemy.pos_milli_y
					target_alive = true
			&"unit":
				var unit: MilitaryUnit = get_unit(projectile.target_id)
				if unit != null and unit.alive:
					projectile.target_x = unit.pos_milli_x
					projectile.target_y = unit.pos_milli_y
					target_alive = true
			&"worker":
				var worker: Worker = get_worker(projectile.target_id)
				if worker != null and worker.alive:
					projectile.target_x = worker.pos_milli_x
					projectile.target_y = worker.pos_milli_y
					target_alive = true
			&"building":
				target_alive = get_building(
						projectile.target_id) != null
		var dx: int = projectile.target_x - projectile.pos_milli_x
		var dy: int = projectile.target_y - projectile.pos_milli_y
		var dist: int = CombatSystem.isqrt(dx * dx + dy * dy)
		if dist <= projectile.speed_milli:
			projectile.pos_milli_x = projectile.target_x
			projectile.pos_milli_y = projectile.target_y
			projectile.alive = false
			projectile.impacted = true
			_projectile_impact(projectile, target_alive)
		else:
			projectile.pos_milli_x += dx * projectile.speed_milli / dist
			projectile.pos_milli_y += dy * projectile.speed_milli / dist


func _projectile_impact(projectile: Projectile,
		target_alive: bool) -> void:
	_record_impact(projectile.pos_milli_x, projectile.pos_milli_y,
			projectile.source_type)
	if not target_alive:
		return
	match projectile.target_kind:
		&"enemy":
			var enemy: EnemyUnit = get_enemy(projectile.target_id)
			if enemy == null or not enemy.alive:
				return
			_damage_enemy(enemy, projectile.damage,
					projectile.damage_type, projectile.source_type,
					projectile.source_unit_id)
			if projectile.aoe_radius_milli > 0:
				var radius2: int = projectile.aoe_radius_milli \
						* projectile.aoe_radius_milli
				var splash: int = maxi(1, projectile.damage / 2)
				for other: EnemyUnit in alive_enemies():
					if other.enemy_id == enemy.enemy_id:
						continue
					if CombatSystem.dist2_milli(other.pos_milli_x,
							other.pos_milli_y,
							projectile.pos_milli_x,
							projectile.pos_milli_y) <= radius2:
						_damage_enemy(other, splash,
								projectile.damage_type,
								projectile.source_type,
								projectile.source_unit_id)
		&"unit":
			var unit: MilitaryUnit = get_unit(projectile.target_id)
			if unit != null:
				_damage_unit(unit, projectile.damage,
						projectile.damage_type,
						projectile.source_type)
		&"worker":
			var worker: Worker = get_worker(projectile.target_id)
			if worker != null:
				_damage_worker_combat(worker, projectile.damage,
						projectile.source_type)
		&"building":
			var building: BuildingInstance = get_building(
					projectile.target_id)
			if building != null:
				# El bonus de asedio ya va en el daño del proyectil.
				_damage_building_combat(building,
						projectile.damage, 0)


# --- Separación y estados ---------------------------------------------------

func _push_position(x: int, y: int, cell_idx: int, dx: int,
		dy: int, faction: StringName = &"player") -> Array:
	var new_x: int = maxi(0, mini(world.width * 1000 - 1,
			x + dx))
	var new_y: int = maxi(0, mini(world.height * 1000 - 1,
			y + dy))
	var new_cell: int = (new_y / 1000) * world.width + new_x / 1000
	if new_cell != cell_idx \
			and not is_transitable_cell(new_cell, faction):
		return [x, y, cell_idx]
	return [new_x, new_y, new_cell]


func _separation_pair(ax: int, ay: int, bx: int, by: int) -> Array:
	## Devuelve [dx_a, dy_a, dx_b, dy_b] o [] si no se solapan.
	var dx: int = bx - ax
	var dy: int = by - ay
	if dx * dx + dy * dy >= CombatSystem.SEPARATION_MILLI \
			* CombatSystem.SEPARATION_MILLI:
		return []
	var push: int = CombatSystem.SEPARATION_PUSH_MILLI
	if dx == 0 and dy == 0:
		return [-push, 0, push, 0]
	if absi(dx) >= absi(dy):
		var sign_x: int = 1 if dx > 0 else -1
		return [-sign_x * push, 0, sign_x * push, 0]
	var sign_y: int = 1 if dy > 0 else -1
	return [0, -sign_y * push, 0, sign_y * push]


func _separation_step() -> void:
	var alive_u: Array[MilitaryUnit] = exterior_units()
	var alive_e: Array[EnemyUnit] = alive_enemies()
	for i: int in range(alive_u.size()):
		for j: int in range(i + 1, alive_u.size()):
			var a: MilitaryUnit = alive_u[i]
			var b: MilitaryUnit = alive_u[j]
			var push: Array = _separation_pair(a.pos_milli_x,
					a.pos_milli_y, b.pos_milli_x, b.pos_milli_y)
			if push.is_empty():
				continue
			var moved_a: Array = _push_position(a.pos_milli_x,
					a.pos_milli_y, a.cell_idx, int(push[0]),
					int(push[1]))
			a.pos_milli_x = int(moved_a[0])
			a.pos_milli_y = int(moved_a[1])
			a.cell_idx = int(moved_a[2])
			var moved_b: Array = _push_position(b.pos_milli_x,
					b.pos_milli_y, b.cell_idx, int(push[2]),
					int(push[3]))
			b.pos_milli_x = int(moved_b[0])
			b.pos_milli_y = int(moved_b[1])
			b.cell_idx = int(moved_b[2])
	for i: int in range(alive_e.size()):
		for j: int in range(i + 1, alive_e.size()):
			var a: EnemyUnit = alive_e[i]
			var b: EnemyUnit = alive_e[j]
			var push: Array = _separation_pair(a.pos_milli_x,
					a.pos_milli_y, b.pos_milli_x, b.pos_milli_y)
			if push.is_empty():
				continue
			var moved_a: Array = _push_position(a.pos_milli_x,
					a.pos_milli_y, a.cell_idx, int(push[0]),
					int(push[1]), &"hostile")
			a.pos_milli_x = int(moved_a[0])
			a.pos_milli_y = int(moved_a[1])
			a.cell_idx = int(moved_a[2])
			var moved_b: Array = _push_position(b.pos_milli_x,
					b.pos_milli_y, b.cell_idx, int(push[2]),
					int(push[3]), &"hostile")
			b.pos_milli_x = int(moved_b[0])
			b.pos_milli_y = int(moved_b[1])
			b.cell_idx = int(moved_b[2])
	for unit: MilitaryUnit in alive_u:
		for enemy: EnemyUnit in alive_e:
			var push: Array = _separation_pair(unit.pos_milli_x,
					unit.pos_milli_y, enemy.pos_milli_x,
					enemy.pos_milli_y)
			if push.is_empty():
				continue
			var moved_u: Array = _push_position(unit.pos_milli_x,
					unit.pos_milli_y, unit.cell_idx, int(push[0]),
					int(push[1]))
			unit.pos_milli_x = int(moved_u[0])
			unit.pos_milli_y = int(moved_u[1])
			unit.cell_idx = int(moved_u[2])
			var moved_e: Array = _push_position(enemy.pos_milli_x,
					enemy.pos_milli_y, enemy.cell_idx, int(push[2]),
					int(push[3]), &"hostile")
			enemy.pos_milli_x = int(moved_e[0])
			enemy.pos_milli_y = int(moved_e[1])
			enemy.cell_idx = int(moved_e[2])


func _status_effects_step() -> void:
	for unit: MilitaryUnit in exterior_units():
		if unit.slow_ticks > 0:
			unit.slow_ticks -= 1
		if unit.poison_ticks > 0:
			unit.poison_ticks -= 1
			unit.poison_counter += 1
			if unit.poison_counter \
					>= CombatSystem.SPIDER_POISON_PERIOD_TICKS:
				unit.poison_counter = 0
				if not has_relic(&"frasco_antiveneno"):
					unit.hp -= CombatSystem.SPIDER_POISON_DAMAGE
				if unit.hp <= 0:
					unit.hp = 0
					unit.alive = false
					unit.path = PackedInt32Array()
					unit_died.emit(unit.unit_id, unit.type_id,
							unit.cell_idx)
	for enemy: EnemyUnit in alive_enemies():
		if enemy.slow_ticks > 0:
			enemy.slow_ticks -= 1
		if enemy.poison_ticks > 0:
			enemy.poison_ticks -= 1
			enemy.poison_counter += 1
			if enemy.poison_counter \
					>= CombatSystem.SPIDER_POISON_PERIOD_TICKS:
				enemy.poison_counter = 0
				enemy.hp -= CombatSystem.SPIDER_POISON_DAMAGE
				if enemy.hp <= 0:
					_kill_enemy(enemy, enemy.last_attacker_unit_id)
	for worker: Worker in workers:
		if not worker.alive:
			continue
		if worker.slow_ticks > 0:
			worker.slow_ticks -= 1
		if worker.poison_ticks > 0:
			worker.poison_ticks -= 1
			worker.poison_counter += 1
			if worker.poison_counter \
					>= CombatSystem.SPIDER_POISON_PERIOD_TICKS:
				worker.poison_counter = 0
				if not has_relic(&"frasco_antiveneno"):
					_damage_worker(worker,
							CombatSystem.SPIDER_POISON_DAMAGE)


# --- Oleadas y campamentos --------------------------------------------------

func _spawn_candidates(min_distance: int) -> Array[int]:
	# Fase 9 (QA playthrough): solo celdas con camino hostil hasta
	# el centro. Antes bastaba "transitable y lejos": un enemigo
	# podía nacer en una bolsa revelada rodeada de banderas y agua,
	# inalcanzable y sin poder llegar al centro; con el tablero ya
	# ganado las banderas no se revelan y la oleada no se limpia
	# nunca (soft-lock medido, semilla libre 20261223).
	var center: BuildingInstance = command_center()
	var origin: int = center.cell_idx if center != null \
			else world.start_cell
	var reachable: Dictionary = {origin: true}
	var queue: Array[int] = [origin]
	var offsets: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, 0)]
	while not queue.is_empty():
		var idx: int = queue.pop_back()
		var cell: Vector2i = world.coords(idx)
		for offset: Vector2i in offsets:
			var x: int = cell.x + offset.x
			var y: int = cell.y + offset.y
			if not world.in_bounds(x, y):
				continue
			var neighbor: int = world.index(x, y)
			if not reachable.has(neighbor) \
					and is_transitable_cell(neighbor, &"hostile"):
				reachable[neighbor] = true
				queue.append(neighbor)
	var candidates: Array[int] = []
	for idx: int in range(world.cell_count()):
		if reachable.has(idx) \
				and is_transitable_cell(idx, &"hostile") \
				and CombatSystem.chebyshev_cells(idx, origin,
				world.width) >= min_distance:
			candidates.append(idx)
	return candidates


func _wave_schedule_step() -> void:
	if active_wave_index > 0:
		return
	var warning_ticks: int = CombatSystem.WAVE_WARNING_TICKS \
			+ (300 if has_relic(&"campana_de_vigia") else 0)
	if not wave_warning_announced and tick_count \
			>= next_wave_tick - warning_ticks:
		wave_warning_announced = true
		wave_warning.emit(next_wave_index,
				next_wave_tick - tick_count)
	if tick_count < next_wave_tick:
		return
	var candidates: Array[int] = _spawn_candidates(
			CombatSystem.WAVE_MIN_CAMP_DISTANCE)
	if candidates.is_empty():
		next_wave_tick = tick_count + CombatSystem.WAVE_RETRY_TICKS
		wave_delayed.emit(next_wave_index)
		return
	var composition: Array = EnemyCatalog.wave_composition(
			next_wave_index, wave_difficulty_percent)
	wave_enemy_ids = []
	for type_id in composition:
		var cell: int = candidates[combat_rng.randbelow(
				candidates.size())]
		var enemy: EnemyUnit = _create_enemy(StringName(type_id),
				cell, &"wave", cell, next_wave_index)
		wave_enemy_ids.append(enemy.enemy_id)
	active_wave_index = next_wave_index
	wave_started.emit(active_wave_index, wave_enemy_ids.size())


func _wave_cleared_step() -> void:
	if active_wave_index == 0 or wave_enemy_ids.is_empty():
		return
	for enemy_id: int in wave_enemy_ids:
		var enemy: EnemyUnit = get_enemy(enemy_id)
		if enemy != null and enemy.alive:
			return
	var cleared: int = active_wave_index
	active_wave_index = 0
	wave_enemy_ids = []
	next_wave_index = cleared + 1
	var warning_ticks: int = CombatSystem.WAVE_WARNING_TICKS \
			+ (300 if has_relic(&"campana_de_vigia") else 0)
	next_wave_tick = maxi(
			next_wave_tick + wave_interval_ticks,
			tick_count + warning_ticks + 1)
	wave_warning_announced = false
	bank.add(WorldData.ResourceType.GOLD, _gold_loot_amount(
			CombatSystem.WAVE_CLEAR_GOLD_BASE
			+ CombatSystem.WAVE_CLEAR_GOLD_PER_WAVE * cleared))
	waves_cleared_count += 1
	_note_tutorial(&"wave_cleared")
	_add_renown(ProgressionCatalog.RENOWN_WAVE_PER_INDEX * cleared)
	wave_cleared.emit(cleared)
	_queue_draft(&"wave")
	_check_objectives()


func _camp_schedule_step() -> void:
	if tick_count < next_camp_tick:
		return
	for camp: EnemyCamp in camps:
		if not camp.cleared:
			next_camp_tick = tick_count \
					+ CombatSystem.WAVE_RETRY_TICKS
			return
	var candidates: Array[int] = _spawn_candidates(
			CombatSystem.CAMP_MIN_CAMP_DISTANCE)
	if candidates.is_empty():
		next_camp_tick = tick_count + CombatSystem.WAVE_RETRY_TICKS
		return
	camps_spawned += 1
	var cell: int = candidates[combat_rng.randbelow(candidates.size())]
	var spawns: Array[int] = [cell]
	for neighbor: int in Pathfinder.adjacent_cells8(world, cell):
		if is_transitable_cell(neighbor, &"hostile"):
			spawns.append(neighbor)
	var guard_ids: Array[int] = []
	var composition: Array = EnemyCatalog.camp_composition(camps_spawned)
	for i: int in range(composition.size()):
		var spawn_cell: int = spawns[i] if i < spawns.size() else cell
		var enemy: EnemyUnit = _create_enemy(
				StringName(composition[i]), spawn_cell, &"camp",
				cell, 0, _next_camp_id)
		guard_ids.append(enemy.enemy_id)
	var camp: EnemyCamp = EnemyCamp.new(_next_camp_id, cell, guard_ids)
	_next_camp_id += 1
	camps.append(camp)
	next_camp_tick = tick_count + camp_interval_ticks
	camp_spawned.emit(camp.camp_id, cell, guard_ids.size())


func _camp_cleared_step() -> void:
	for camp: EnemyCamp in camps:
		if camp.cleared:
			continue
		var any_alive: bool = false
		for guard_id: int in camp.guard_ids:
			var enemy: EnemyUnit = get_enemy(guard_id)
			if enemy != null and enemy.alive:
				any_alive = true
				break
		if any_alive:
			continue
		camp.cleared = true
		_add_loot(CombatSystem.CAMP_REWARD, true)
		camps_cleared_count += 1
		_add_renown(ProgressionCatalog.RENOWN_CAMP)
		camp_cleared.emit(camp.camp_id)
		_queue_draft(&"camp")
		_check_objectives()


## Paso 9: regeneración. El contador solo avanza si el trabajador
## está vivo, con hp < MAX_HP, sin cazar y sin huir; cazar, huir o
## estar lleno lo reinicia a 0. +1 hp cada WORKER_REGEN_TICKS ticks
## elegibles.
func _regenerate_workers() -> void:
	for worker: Worker in workers:
		var task: WorkerTask = task_queue.get_task(worker.task_id)
		var hunting: bool = task != null \
				and task.type == WorkerTask.Type.HUNT
		if not worker.alive or worker.hp >= Worker.MAX_HP \
				or hunting or worker.fleeing:
			worker.regen_counter = 0
			continue
		worker.regen_counter += 1
		if worker.regen_counter >= FaunaCatalog.WORKER_REGEN_TICKS:
			worker.hp += 1
			worker.regen_counter = 0


# --- Fase 5: mazmorras (entradas e info) --------------------------------
## Entradas deterministas por semilla: 3/5/8 según área. Candidatas
## seguras (sin peligro), sin recurso, no bloqueadas ni agua, lejos
## del inicio y separadas entre sí; relajación determinista por
## etapas si faltan candidatas: (distancia_inicio, separación) =
## (8,8),(6,6),(4,4),(3,2),(2,1),(0,1). Si ni así hay suficientes
## (mapa diminuto), se colocan las que haya. Tipo por bioma y nivel
## por distancia/bioma (DungeonCatalog). Interior perezoso por
## semilla derivada, persistente entre expediciones.
func _place_dungeon_entrances() -> void:
	var count: int = dungeon_count_override \
			if dungeon_count_override >= 0 \
			else DungeonCatalog.count_for_area(
					world.width * world.height)
	var candidates: PackedInt32Array = PackedInt32Array()
	for idx: int in range(world.cell_count()):
		if idx != world.start_cell and world.blocked[idx] == 0 \
				and world.biomes[idx] != WorldData.Biome.WATER \
				and world.resources[idx] \
						== WorldData.ResourceType.NONE \
				and not grid.is_danger(idx) \
				and grid.states[idx] != GridData.TileState.BLOCKED:
			candidates.append(idx)
	var rng: SeededRng = SeededRng.new(
			world.seed_value ^ DungeonCatalog.DUNGEON_RNG_SEED_XOR)
	rng.shuffle_ints(candidates)
	var placed: Array[int] = []
	var stages: Array = [[8, 8], [6, 6], [4, 4], [3, 2], [2, 1], [0, 1]]
	for stage in stages:
		var min_distance: int = int(stage[0])
		var separation: int = int(stage[1])
		for cell: int in candidates:
			if placed.size() >= count:
				break
			if placed.has(cell):
				continue
			var distance: int = CombatSystem.chebyshev_cells(cell,
					world.start_cell, world.width)
			if distance < min_distance:
				continue
			var too_close: bool = false
			for other: int in placed:
				if CombatSystem.chebyshev_cells(cell, other,
						world.width) < separation:
					too_close = true
					break
			if too_close:
				continue
			placed.append(cell)
		if placed.size() >= count:
			break
	for i: int in range(placed.size()):
		var dungeon_id: int = i + 1
		var cell: int = placed[i]
		var biome: int = world.biomes[cell]
		var distance: int = CombatSystem.chebyshev_cells(cell,
				world.start_cell, world.width)
		var seed_value: int = (world.seed_value
				^ (DungeonCatalog.DUNGEON_RNG_SEED_XOR
						+ dungeon_id * 0x9E3779B9)) & 0xFFFFFFFF
		dungeons[dungeon_id] = DungeonInstance.new(dungeon_id, cell,
				DungeonCatalog.type_for_biome(biome),
				DungeonCatalog.level_for(distance, biome), seed_value)


func get_dungeon(dungeon_id: int) -> DungeonInstance:
	return dungeons.get(dungeon_id, null)


## Mazmorra de la expedición activa, o null.
func active_dungeon() -> DungeonInstance:
	if active_expedition == null:
		return null
	return dungeons.get(active_expedition.dungeon_id, null)


## Info de presentación de una entrada: tipo, nombre y peligro
## (nivel) solo visibles si la casilla está descubierta; si no, van
## como &""/""/-1. {} si la mazmorra no existe.
func dungeon_info(dungeon_id: int) -> Dictionary:
	var dungeon: DungeonInstance = get_dungeon(dungeon_id)
	if dungeon == null:
		return {}
	var discovered: bool = registry.is_discovered(dungeon.cell)
	var entry: Dictionary = DungeonCatalog.get_entry(
			dungeon.dungeon_type)
	return {
		"dungeon_id": dungeon.dungeon_id,
		"cell": dungeon.cell,
		"discovered": discovered,
		"dungeon_type": dungeon.dungeon_type if discovered else &"",
		"name": String(entry.get("name", "")) if discovered else "",
		"danger_level": dungeon.level if discovered else -1,
		"cleared": dungeon.cleared,
	}


func dungeons_info() -> Array:
	var result: Array = []
	var ids: Array = dungeons.keys()
	ids.sort()
	for dungeon_id in ids:
		result.append(dungeon_info(int(dungeon_id)))
	return result


# --- Fase 5: modificadores temporales ------------------------------------

## Suma de modificadores temporales activos de un tipo, con el tope
## de apilado de ProgressionCatalog.MODIFIER_CAPS. Activo mientras
## tick_count < expires_tick (jugada en T con duración D: activa en
## las consultas de T..T+D-1; la poda al inicio del tick la retira).
func _modifier(kind: StringName) -> int:
	var total: int = 0
	for modifier in active_modifiers:
		if StringName(modifier["kind"]) == kind \
				and int(modifier["expires_tick"]) > tick_count:
			total += int(modifier["magnitude"])
	return mini(total, int(ProgressionCatalog.MODIFIER_CAPS.get(
			kind, total)))


func _prune_modifiers() -> void:
	var kept: Array = []
	for modifier in active_modifiers:
		if int(modifier["expires_tick"]) > tick_count:
			kept.append(modifier)
	active_modifiers = kept


func has_relic(relic_id: StringName) -> bool:
	return relics_owned.has(relic_id)


## Bonus de daño de reliquia+cartas (tope conjunto +10) + nivel.
func _unit_bonus_damage(unit: MilitaryUnit) -> int:
	var relic: int = 3 if has_relic(&"filo_de_ceniza") else 0
	return mini(10, relic + _modifier(&"unit_damage")) \
			+ ProgressionCatalog.unit_damage_bonus(unit.level)


func _unit_armor_total(unit: MilitaryUnit) -> int:
	var relic: int = 2 if has_relic(&"escudo_del_umbral") else 0
	return int(unit.definition()["armor"]) \
			+ ProgressionCatalog.unit_armor_bonus(unit.level) \
			+ mini(6, relic + _modifier(&"unit_armor"))


func _unit_raw_damage(unit: MilitaryUnit, entry: Dictionary,
		bonus: int = 0) -> int:
	var raw: int = int(entry["damage"]) + bonus \
			+ _unit_bonus_damage(unit)
	if military_starving:
		raw = maxi(1, raw / 2)
	return raw


func _gold_loot_amount(amount: int) -> int:
	if has_relic(&"moneda_del_cuervo"):
		return amount + (amount + 1) / 2
	return amount


## Botín al banco en orden de recurso, con clamp de capacidad.
## dungeon_bonus aplica el Ojo del Explorador a todo el botín de
## mazmorra; gold_bonus aplica la Moneda del Cuervo al oro (después
## del bonus de mazmorra).
func _add_loot(loot: Dictionary, gold_bonus: bool = false,
		dungeon_bonus: bool = false) -> void:
	var resources: Array = loot.keys()
	resources.sort()
	for resource in resources:
		var amount: int = int(loot[resource])
		if dungeon_bonus and has_relic(&"ojo_del_explorador"):
			amount = amount + (amount + 1) / 2
		if gold_bonus \
				and int(resource) == WorldData.ResourceType.GOLD:
			amount = _gold_loot_amount(amount)
		bank.add(int(resource), amount)


# --- Fase 5: reliquias ----------------------------------------------------

## Concede una reliquia concreta. En juego normal solo lo llaman el
## guardián de mazmorra y Vorath vía _grant_next_relic; expuesto como
## API de prueba documentada (como spawn_unit). Sin duplicados.
func grant_relic(relic_id: StringName) -> Array:
	if not RelicCatalog.has_relic(relic_id):
		return [false, &"unknown_relic"]
	if relics_owned.has(relic_id):
		return [false, &"duplicate_relic"]
	relics_owned.append(relic_id)
	_note_hint(&"first_relic")
	if relic_id == &"corazon_de_piedra":
		_recalc_derived()
	relic_acquired.emit(relic_id)
	_check_objectives()
	return [true, &"ok"]


## Siguiente reliquia no poseída en el orden determinista por
## semilla. Si se agotaron las 8, recompensa sustituta exacta:
## 60 de oro y 5 cristales.
func _grant_next_relic(_source: StringName) -> void:
	for relic_id: StringName in relic_order:
		if not relics_owned.has(relic_id):
			grant_relic(relic_id)
			return
	var resources: Array = RelicCatalog.EXHAUSTED_REWARD.keys()
	resources.sort()
	for resource in resources:
		bank.add(int(resource),
				int(RelicCatalog.EXHAUSTED_REWARD[resource]))
	relic_exhausted_reward.emit()


# --- Fase 5: progresión ---------------------------------------------------

func kingdom_level() -> int:
	return ProgressionCatalog.kingdom_level_for_renown(renown)


func _add_renown(amount: int) -> void:
	var old_level: int = kingdom_level()
	renown += amount
	if kingdom_level() > old_level:
		kingdom_level_up.emit(kingdom_level())


func _objective_progress(metric: StringName) -> int:
	if metric == &"waves":
		return waves_cleared_count
	if metric == &"camps":
		return camps_cleared_count
	if metric == &"dungeons":
		return dungeons_cleared_count
	if metric == &"relics":
		return relics_owned.size()
	if metric == &"boss":
		return 1 if vorath_defeated else 0
	return 0


## Objetivos con progreso para presentación.
func objectives_state() -> Array:
	var result: Array = []
	for objective_id: StringName in ProgressionCatalog.OBJECTIVE_ORDER:
		var entry: Dictionary = ProgressionCatalog.objective_entry(
				objective_id)
		result.append({
			"id": objective_id,
			"name": String(entry["name"]),
			"description": String(entry["description"]),
			"progress": mini(_objective_progress(
					StringName(entry["metric"])),
					int(entry["target"])),
			"target": int(entry["target"]),
			"completed": completed_objectives.has(objective_id),
			"renown": int(entry["renown"]),
			"reward": entry["reward"],
			"draft": bool(entry["draft"]),
		})
	return result


func _check_objectives() -> void:
	for objective_id: StringName in ProgressionCatalog.OBJECTIVE_ORDER:
		if completed_objectives.has(objective_id):
			continue
		var entry: Dictionary = ProgressionCatalog.objective_entry(
				objective_id)
		if _objective_progress(StringName(entry["metric"])) \
				< int(entry["target"]):
			continue
		completed_objectives.append(objective_id)
		_add_renown(int(entry["renown"]))
		var reward: Dictionary = entry["reward"]
		var resources: Array = reward.keys()
		resources.sort()
		for resource in resources:
			bank.add(int(resource), int(reward[resource]))
		objective_completed.emit(objective_id)
		if bool(entry["draft"]):
			_queue_draft(StringName("objective:" + String(objective_id)))


# --- Fase 5: experiencia --------------------------------------------------

func _award_xp(unit: MilitaryUnit, amount: int) -> void:
	if not unit.alive or amount <= 0:
		return
	unit.xp += amount
	var new_level: int = ProgressionCatalog.unit_level_for_xp(unit.xp)
	while unit.level < new_level:
		unit.level += 1
		var base_hp: int = int(unit.definition()["hp"])
		var new_hp_max: int = base_hp \
				+ ProgressionCatalog.unit_hp_bonus(base_hp, unit.level)
		unit.hp += new_hp_max - unit.hp_max
		unit.hp_max = new_hp_max
		unit_level_up.emit(unit.unit_id, unit.level)


## XP de muerte en el mapa principal: asesino completo, asistencias
## vivas exteriores en Chebyshev <=5 la mitad (floor). Sin asesino
## (torre/carta) solo asistencias.
func _award_kill_xp_main(enemy: EnemyUnit, killer_unit_id: int) -> void:
	var amount: int = int(ProgressionCatalog.XP_BY_ENEMY.get(
			enemy.type_id, 10))
	for unit: MilitaryUnit in exterior_units():
		if unit.unit_id == killer_unit_id:
			_award_xp(unit, amount)
		elif CombatSystem.chebyshev_cells(unit.cell_idx,
				enemy.cell_idx, world.width) \
				<= ProgressionCatalog.XP_ASSIST_RADIUS:
			_award_xp(unit, amount / 2)


# --- Fase 5: cartas -------------------------------------------------------

## Draft 1 de 3; si ya hay uno activo, la fuente se encola.
func _queue_draft(source: StringName) -> void:
	if active_draft.is_empty() and draft_queue.is_empty():
		_start_draft(source)
	else:
		draft_queue.append(source)


func _reshuffle_discard() -> void:
	if discard_pile.is_empty():
		return
	for card_id: StringName in discard_pile:
		deck.append(card_id)
	discard_pile.clear()
	for i: int in range(deck.size() - 1, 0, -1):
		var j: int = card_rng.randbelow(i + 1)
		var tmp: StringName = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp


func _start_draft(source: StringName) -> void:
	if deck.size() < CardCatalog.DRAFT_OPTIONS:
		_reshuffle_discard()
	var options: Array[StringName] = []
	for i: int in range(mini(CardCatalog.DRAFT_OPTIONS, deck.size())):
		options.append(deck.pop_back())
	active_draft = {"source": source, "options": options}
	draft_started.emit(source, options)


## Elige 1 de 3 del draft activo. Con la mano llena exige
## discard_card_id de la mano (descarte opcional también sin mano
## llena; &"" = sin descarte). Las no elegidas van al descarte.
## Motivos: no_draft, not_in_draft, discard_not_in_hand, hand_full.
func choose_card(card_id: StringName,
		discard_card_id: StringName = &"") -> Array:
	if active_draft.is_empty():
		return [false, &"no_draft"]
	var options: Array = active_draft["options"]
	if not options.has(card_id):
		return [false, &"not_in_draft"]
	if discard_card_id != &"":
		if not hand.has(discard_card_id):
			return [false, &"discard_not_in_hand"]
	elif hand.size() >= CardCatalog.HAND_LIMIT:
		return [false, &"hand_full"]
	if discard_card_id != &"":
		hand.erase(discard_card_id)
		discard_pile.append(discard_card_id)
		card_discarded.emit(discard_card_id)
	for option in options:
		if StringName(option) != card_id:
			discard_pile.append(StringName(option))
	hand.append(card_id)
	active_draft = {}
	card_chosen.emit(card_id)
	if not draft_queue.is_empty():
		_start_draft(draft_queue.pop_front())
	return [true, &"ok"]


func _draw_one() -> bool:
	if hand.size() >= CardCatalog.HAND_LIMIT:
		return false
	if deck.is_empty():
		_reshuffle_discard()
	if deck.is_empty():
		return false
	var card_id: StringName = deck.pop_back()
	hand.append(card_id)
	card_drawn.emit(card_id)
	return true


func draw_card() -> Array:
	if hand.size() >= CardCatalog.HAND_LIMIT:
		return [false, &"hand_full"]
	if deck.is_empty() and discard_pile.is_empty():
		return [false, &"deck_empty"]
	_draw_one()
	return [true, &"ok"]


## Descarta una carta de la mano y roba una de reemplazo.
func discard_card(card_id: StringName) -> Array:
	if not hand.has(card_id):
		return [false, &"not_in_hand"]
	hand.erase(card_id)
	discard_pile.append(card_id)
	card_discarded.emit(card_id)
	_draw_one()
	return [true, &"ok"]


func _card_reveal_cells(target_cell: int, radius: int) -> Array[int]:
	var center: Vector2i = world.coords(target_cell)
	var cells: Array[int] = []
	for y: int in range(maxi(0, center.y - radius),
			mini(world.height, center.y + radius + 1)):
		for x: int in range(maxi(0, center.x - radius),
				mini(world.width, center.x + radius + 1)):
			var idx: int = world.index(x, y)
			if grid.states[idx] == GridData.TileState.HIDDEN \
					and not grid.is_danger(idx):
				cells.append(idx)
	cells.sort()
	return cells


## Juega una carta de la mano. Orden de motivos: unknown_card,
## not_in_hand, game_over, invalid_target, out_of_bounds,
## no_safe_cells/no_valid_target (momento y objetivo),
## cannot_afford. Al jugarla va al descarte y se roba una de
## reemplazo. El revelado solo toca ocultas seguras (nunca peligros
## ni marcadas; el flood fill estándar puede extenderse).
func play_card(card_id: StringName, target_cell: int = -1) -> Array:
	if not CardCatalog.has_card(card_id):
		return [false, &"unknown_card"]
	if not hand.has(card_id):
		return [false, &"not_in_hand"]
	if settlement_defeated:
		return [false, &"game_over"]
	var entry: Dictionary = CardCatalog.get_entry(card_id)
	if StringName(entry["target"]) == &"cell":
		if target_cell < 0:
			return [false, &"invalid_target"]
		if target_cell >= world.cell_count():
			return [false, &"out_of_bounds"]
	var reveal_cells: Array[int] = []
	if int(entry["reveal_radius"]) > 0:
		reveal_cells = _card_reveal_cells(target_cell,
				int(entry["reveal_radius"]))
		if reveal_cells.is_empty() \
				and int(entry["damage_amount"]) == 0:
			return [false, &"no_safe_cells"]
	var damage_targets: Array[EnemyUnit] = []
	if StringName(entry["damage_scope"]) == &"discovered":
		for enemy: EnemyUnit in alive_enemies():
			if registry.is_discovered(enemy.cell_idx):
				damage_targets.append(enemy)
		if damage_targets.is_empty():
			return [false, &"no_valid_target"]
	elif StringName(entry["damage_scope"]) == &"target_radius":
		for enemy: EnemyUnit in alive_enemies():
			if registry.is_discovered(enemy.cell_idx) \
					and CombatSystem.chebyshev_cells(enemy.cell_idx,
							target_cell, world.width) \
							<= int(entry["damage_radius"]):
				damage_targets.append(enemy)
		if damage_targets.is_empty() and reveal_cells.is_empty():
			return [false, &"no_valid_target"]
	var modifiers: Array = entry["modifiers"]
	if int(entry["heal_units"]) > 0 and modifiers.is_empty() \
			and int(entry["repair_buildings"]) == 0:
		var any_damaged: bool = false
		for unit: MilitaryUnit in alive_units():
			if unit.hp < unit.hp_max:
				any_damaged = true
				break
		if not any_damaged:
			return [false, &"no_valid_target"]
	if int(entry["repair_buildings"]) > 0 \
			and int(entry["heal_units"]) == 0 and modifiers.is_empty():
		var any_damaged_building: bool = false
		for building: BuildingInstance in buildings:
			if building.is_built() and building.hp < building.hp_max:
				any_damaged_building = true
				break
		if not any_damaged_building:
			return [false, &"no_valid_target"]
	if not bank.spend(entry["cost"]):
		return [false, &"cannot_afford"]
	hand.erase(card_id)
	discard_pile.append(card_id)
	var gain: Dictionary = entry["gain"]
	var gain_resources: Array = gain.keys()
	gain_resources.sort()
	for resource in gain_resources:
		bank.add(int(resource), int(gain[resource]))
	if int(entry["heal_units"]) > 0:
		for unit: MilitaryUnit in alive_units():
			unit.hp = mini(unit.hp_max,
					unit.hp + int(entry["heal_units"]))
	if int(entry["repair_buildings"]) > 0:
		for building: BuildingInstance in buildings:
			if building.is_built():
				building.hp = mini(building.hp_max,
						building.hp + int(entry["repair_buildings"]))
	for idx: int in reveal_cells:
		if grid.states[idx] != GridData.TileState.HIDDEN \
				or grid.is_danger(idx):
			continue
		var newly: PackedInt32Array = game.reveal(idx)
		if not newly.is_empty():
			_register_revealed_restoring_occupied(newly)
	for enemy: EnemyUnit in damage_targets:
		if enemy.alive:
			_damage_enemy(enemy, int(entry["damage_amount"]),
					StringName(entry["damage_type"]), card_id, -1)
	for modifier in modifiers:
		active_modifiers.append({
			"card_id": card_id,
			"kind": StringName(modifier[0]),
			"magnitude": int(modifier[1]),
			"expires_tick": tick_count + int(entry["duration_ticks"]),
		})
	cards_played_count += 1
	_note_tutorial(&"card_played")
	card_played.emit(card_id)
	_draw_one()
	return [true, &"ok"]


# --- Fase 5: expedición (órdenes) -----------------------------------------

## Entra en una mazmorra con hasta 6 unidades vivas a radio Chebyshev
## <=2 de la entrada. Una sola expedición activa. Motivos:
## unknown_dungeon, expedition_active, dungeon_not_discovered,
## no_units, too_many_units, duplicate_unit, unknown_unit,
## unit_too_far.
func order_enter_dungeon(dungeon_id: int, unit_ids: Array) -> Array:
	var dungeon: DungeonInstance = get_dungeon(dungeon_id)
	if dungeon == null:
		return [false, &"unknown_dungeon"]
	if active_expedition != null:
		return [false, &"expedition_active"]
	if not registry.is_discovered(dungeon.cell):
		return [false, &"dungeon_not_discovered"]
	if unit_ids.is_empty():
		return [false, &"no_units"]
	if unit_ids.size() > DungeonCatalog.EXPEDITION_MAX_UNITS:
		return [false, &"too_many_units"]
	var seen: Dictionary = {}
	for unit_id in unit_ids:
		if seen.has(int(unit_id)):
			return [false, &"duplicate_unit"]
		seen[int(unit_id)] = true
	var selected: Array[MilitaryUnit] = []
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive or unit.in_dungeon:
			return [false, &"unknown_unit"]
		selected.append(unit)
	for unit: MilitaryUnit in selected:
		if CombatSystem.chebyshev_cells(unit.cell_idx, dungeon.cell,
				world.width) > DungeonCatalog.EXPEDITION_ENTER_RADIUS:
			return [false, &"unit_too_far"]
	var interior: DungeonInterior = dungeon.ensure_interior()
	var sorted_ids: Array[int] = []
	for unit_id in unit_ids:
		sorted_ids.append(int(unit_id))
	sorted_ids.sort()
	var expedition: Expedition = Expedition.new(dungeon_id, sorted_ids)
	var candidates: Array = []
	var entrance_at: Vector2i = interior.coords(interior.entrance_cell)
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			var x: int = entrance_at.x + dx
			var y: int = entrance_at.y + dy
			if x >= 0 and x < interior.width \
					and y >= 0 and y < interior.height:
				var cell: int = interior.index(x, y)
				if interior.is_floor(cell):
					candidates.append(
							[maxi(absi(dx), absi(dy)), dy, dx, cell])
	candidates.sort_custom(
			func(a: Array, b: Array) -> bool:
				if int(a[0]) != int(b[0]):
					return int(a[0]) < int(b[0])
				if int(a[1]) != int(b[1]):
					return int(a[1]) < int(b[1])
				return int(a[2]) < int(b[2]))
	for i: int in range(sorted_ids.size()):
		var unit_id: int = sorted_ids[i]
		var cell: int = int(candidates[i][3]) \
				if i < candidates.size() else interior.entrance_cell
		expedition.unit_states[unit_id] = DungeonUnitState.new(
				unit_id, cell, interior.width)
		var unit: MilitaryUnit = get_unit(unit_id)
		unit.in_dungeon = true
		unit.order = &"idle"
		unit.state = &"idle"
		unit.path = PackedInt32Array()
		unit.target_enemy_id = -1
	active_expedition = expedition
	_dungeon_update_visibility()
	dungeons_entered_count += 1
	_note_tutorial(&"dungeon_entered")
	dungeon_entered.emit(dungeon_id, sorted_ids)
	return [true, &"ok"]


## Devuelve [unidades o [], resultado] validando la expedición.
func _valid_dungeon_units(unit_ids: Array) -> Array:
	if active_expedition == null:
		return [[], [false, &"no_expedition"]]
	if unit_ids.is_empty():
		return [[], [false, &"no_units"]]
	var selected: Array[MilitaryUnit] = []
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if not active_expedition.unit_states.has(int(unit_id)) \
				or unit == null or not unit.alive:
			return [[], [false, &"unknown_unit"]]
		selected.append(unit)
	return [selected, [true, &"ok"]]


## A* uniforme sobre suelo interior; PackedInt32Array vacío si ya
## está en el destino, null si no hay ruta. Desempate de cola
## (f, h, índice, g) y vecinos N, E, S, O, como el espejo.
func _dungeon_path(interior: DungeonInterior, start: int, goal: int,
		goal_adjacent_ok: bool = false) -> Variant:
	var width: int = interior.width
	var height: int = interior.height
	var goals: Dictionary = {}
	if interior.is_floor(goal):
		goals[goal] = true
	elif goal_adjacent_ok:
		var gx: int = goal % width
		var gy: int = goal / width
		var offsets: Array[Vector2i] = [Vector2i(0, -1),
				Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for offset: Vector2i in offsets:
			var nx: int = gx + offset.x
			var ny: int = gy + offset.y
			if nx >= 0 and nx < width and ny >= 0 and ny < height \
					and interior.is_floor(ny * width + nx):
				goals[ny * width + nx] = true
		if goals.has(start) or start == goal:
			return PackedInt32Array()
		if goals.is_empty():
			return null
	elif start == goal:
		return PackedInt32Array()
	else:
		return null
	if goals.has(start):
		return PackedInt32Array()
	var best_g: Dictionary = {start: 0}
	var parent: Dictionary = {start: -1}
	# Cola de entradas [f, h, índice, g]; extracción del mínimo por
	# tupla, idéntica a la del heap del espejo.
	var heap: Array = [[0, 0, start, 0]]
	var found: int = -1
	while not heap.is_empty():
		var best_index: int = 0
		for i: int in range(1, heap.size()):
			if _tuple_less(heap[i], heap[best_index]):
				best_index = i
		var entry: Array = heap[best_index]
		heap.remove_at(best_index)
		var idx: int = int(entry[2])
		var g: int = int(entry[3])
		if g > int(best_g.get(idx, -1)):
			continue
		if goals.has(idx):
			found = idx
			break
		var x: int = idx % width
		var y: int = idx / width
		var offsets: Array[Vector2i] = [Vector2i(0, -1),
				Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		for offset: Vector2i in offsets:
			var nx: int = x + offset.x
			var ny: int = y + offset.y
			if nx < 0 or nx >= width or ny < 0 or ny >= height:
				continue
			var neighbor: int = ny * width + nx
			if not interior.is_floor(neighbor):
				continue
			var new_g: int = g + 10
			if best_g.has(neighbor) \
					and new_g >= int(best_g[neighbor]):
				continue
			best_g[neighbor] = new_g
			parent[neighbor] = idx
			var h: int = mini(absi(nx - goal % width)
					+ absi(ny - goal / width), 999) * 10
			heap.append([new_g + h, h, neighbor, new_g])
	if found < 0:
		return null
	var reversed_path: Array[int] = []
	var cursor: int = found
	while cursor != start:
		reversed_path.append(cursor)
		cursor = int(parent[cursor])
	var path: PackedInt32Array = PackedInt32Array()
	for i: int in range(reversed_path.size() - 1, -1, -1):
		path.append(reversed_path[i])
	return path


func _tuple_less(a: Array, b: Array) -> bool:
	for i: int in range(4):
		if int(a[i]) != int(b[i]):
			return int(a[i]) < int(b[i])
	return false


func order_dungeon_move(unit_ids: Array, cell: int) -> Array:
	var validated: Array = _valid_dungeon_units(unit_ids)
	var selected: Array = validated[0]
	if selected.is_empty():
		return validated[1]
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	if cell < 0 or cell >= interior.width * interior.height:
		return [false, &"out_of_bounds"]
	if not interior.is_floor(cell):
		return [false, &"not_floor"]
	var paths: Array = []
	for unit in selected:
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		var path: Variant = _dungeon_path(interior, state.cell_idx,
				cell)
		if path == null:
			return [false, &"no_path"]
		paths.append(path)
	for i: int in range(selected.size()):
		var unit: MilitaryUnit = selected[i]
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		state.order = &"move"
		state.dest_cell = cell
		state.target_enemy_id = -1
		state.path = paths[i]
		state.state = &"moving" if not state.path.is_empty() \
				else &"idle"
	return [true, &"ok"]


func order_dungeon_attack(unit_ids: Array, enemy_id: int) -> Array:
	var validated: Array = _valid_dungeon_units(unit_ids)
	var selected: Array = validated[0]
	if selected.is_empty():
		return validated[1]
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	var enemy: DungeonEnemy = interior.enemies.get(enemy_id, null)
	if enemy == null:
		return [false, &"unknown_enemy"]
	if not enemy.alive:
		return [false, &"enemy_dead"]
	for unit in selected:
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		state.order = &"attack"
		state.target_enemy_id = enemy_id
		state.path = PackedInt32Array()
		state.last_target_cell = -1
		state.repath_counter = 0
		state.state = &"chasing"
	return [true, &"ok"]


func order_dungeon_hold(unit_ids: Array) -> Array:
	var validated: Array = _valid_dungeon_units(unit_ids)
	var selected: Array = validated[0]
	if selected.is_empty():
		return validated[1]
	for unit in selected:
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		state.order = &"hold"
		state.dest_cell = state.cell_idx
		state.target_enemy_id = -1
		state.path = PackedInt32Array()
		state.state = &"holding"
	return [true, &"ok"]


## Retirada: cada unidad va a la entrada interior y sale
## automáticamente al llegar (conservando el botín).
func order_dungeon_retreat(unit_ids: Array) -> Array:
	var validated: Array = _valid_dungeon_units(unit_ids)
	var selected: Array = validated[0]
	if selected.is_empty():
		return validated[1]
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	var paths: Array = []
	for unit in selected:
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		var path: Variant = _dungeon_path(interior, state.cell_idx,
				interior.entrance_cell)
		if path == null:
			return [false, &"no_path"]
		paths.append(path)
	for i: int in range(selected.size()):
		var unit: MilitaryUnit = selected[i]
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		state.order = &"retreat"
		state.dest_cell = interior.entrance_cell
		state.target_enemy_id = -1
		state.path = paths[i]
		state.state = &"moving"
	_dungeon_check_exits()
	return [true, &"ok"]


## Salida inmediata: solo desde la casilla de entrada.
func order_dungeon_exit(unit_ids: Array) -> Array:
	var validated: Array = _valid_dungeon_units(unit_ids)
	var selected: Array = validated[0]
	if selected.is_empty():
		return validated[1]
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	for unit in selected:
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit.unit_id]
		if state.cell_idx != interior.entrance_cell:
			return [false, &"not_at_entrance"]
	for unit in selected:
		_exit_dungeon_unit(unit)
	_dungeon_check_end()
	return [true, &"ok"]


func _exit_dungeon_unit(unit: MilitaryUnit) -> void:
	var expedition: Expedition = active_expedition
	var dungeon: DungeonInstance = active_dungeon()
	unit.in_dungeon = false
	unit.cell_idx = dungeon.cell
	unit.pos_milli_x = (dungeon.cell % world.width) * 1000 + 500
	unit.pos_milli_y = (dungeon.cell / world.width) * 1000 + 500
	unit.anchor_cell = dungeon.cell
	unit.dest_cell = dungeon.cell
	unit.order = &"idle"
	unit.state = &"idle"
	unit.path = PackedInt32Array()
	unit.target_enemy_id = -1
	expedition.unit_states.erase(unit.unit_id)
	expedition.unit_ids.erase(unit.unit_id)
	expedition.exited_count += 1
	dungeon_unit_exited.emit(unit.unit_id)


## Unidades en retirada que ya están en la entrada salen.
func _dungeon_check_exits() -> void:
	if active_expedition == null:
		return
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	var ids: Array[int] = active_expedition.unit_ids.duplicate()
	for unit_id: int in ids:
		var unit: MilitaryUnit = get_unit(unit_id)
		var state: DungeonUnitState = \
				active_expedition.unit_states.get(unit_id, null)
		if unit == null or state == null or not unit.alive:
			continue
		if state.order == &"retreat" \
				and state.cell_idx == interior.entrance_cell \
				and state.path.is_empty():
			_exit_dungeon_unit(unit)
	_dungeon_check_end()


func _dungeon_check_end() -> void:
	if active_expedition == null:
		return
	for unit_id: int in active_expedition.unit_ids:
		var unit: MilitaryUnit = get_unit(unit_id)
		if unit != null and unit.alive:
			return
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	interior.visible = PackedByteArray()
	interior.visible.resize(interior.width * interior.height)
	var reason: StringName = &"wipe" \
			if active_expedition.exited_count == 0 else &"exited"
	active_expedition = null
	dungeon_exited.emit(dungeon.dungeon_id, reason)
	if reason == &"wipe":
		dungeon_wipe.emit(dungeon.dungeon_id)


func _dungeon_update_visibility() -> void:
	if active_expedition == null:
		return
	var interior: DungeonInterior = active_dungeon().ensure_interior()
	interior.visible = PackedByteArray()
	interior.visible.resize(interior.width * interior.height)
	for unit_id in active_expedition.unit_states.keys():
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive:
			continue
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit_id]
		var radius: int = 6 if unit.type_id == &"explorador" \
				else DungeonCatalog.DUNGEON_SIGHT_CELLS
		var center: Vector2i = interior.coords(state.cell_idx)
		for y: int in range(maxi(0, center.y - radius),
				mini(interior.height, center.y + radius + 1)):
			for x: int in range(maxi(0, center.x - radius),
					mini(interior.width, center.x + radius + 1)):
				var idx: int = interior.index(x, y)
				interior.visible[idx] = 1
				interior.explored[idx] = 1


## Estado interior para presentación: suelo, visibilidad/explorado,
## números de trampa en suelo visible, cofres y enemigos visibles,
## trampas reveladas, unidades y guardián. {} sin expedición.
func active_dungeon_info() -> Dictionary:
	if active_expedition == null:
		return {}
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	var trap_numbers: Dictionary = {}
	for idx: int in range(interior.width * interior.height):
		if interior.visible[idx] == 1 and interior.is_floor(idx):
			trap_numbers[idx] = interior.trap_number(idx)
	var chests: Array = []
	var chest_ids: Array = interior.chests.keys()
	chest_ids.sort()
	for chest_id in chest_ids:
		var chest: DungeonChest = interior.chests[chest_id]
		if interior.visible[chest.cell] == 1:
			chests.append({"chest_id": chest.chest_id,
					"cell": chest.cell, "looted": chest.looted})
	var traps: Array = []
	var trap_ids: Array = interior.traps.keys()
	trap_ids.sort()
	for trap_id in trap_ids:
		var trap: DungeonTrap = interior.traps[trap_id]
		if trap.revealed:
			traps.append({"trap_id": trap.trap_id, "cell": trap.cell,
					"trap_type": trap.trap_type,
					"active": trap.active,
					"disabled": trap.disabled,
					"triggered": trap.triggered})
	var enemies_info: Array = []
	for enemy in interior.alive_enemies():
		if interior.visible[enemy.cell_idx] == 1:
			enemies_info.append({"enemy_id": enemy.enemy_id,
					"type_id": enemy.type_id, "cell": enemy.cell_idx,
					"pos_milli_x": enemy.pos_milli_x,
					"pos_milli_y": enemy.pos_milli_y, "hp": enemy.hp,
					"hp_max": enemy.hp_max,
					"ai_state": enemy.ai_state,
					"is_guardian": enemy.is_guardian})
	var units_info: Array = []
	var state_ids: Array = active_expedition.unit_states.keys()
	state_ids.sort()
	for unit_id in state_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive:
			continue
		var state: DungeonUnitState = \
				active_expedition.unit_states[unit_id]
		units_info.append({"unit_id": int(unit_id),
				"cell": state.cell_idx,
				"pos_milli_x": state.pos_milli_x,
				"pos_milli_y": state.pos_milli_y,
				"order": state.order, "state": state.state})
	var guardian: DungeonEnemy = interior.guardian()
	var guardian_info: Dictionary = {}
	if guardian != null:
		guardian_info = {
			"enemy_id": guardian.enemy_id,
			"type_id": guardian.type_id,
			"name": String(guardian.definition().get("name", "")),
			"hp": guardian.hp, "hp_max": guardian.hp_max,
			"phase": guardian.phase, "alive": guardian.alive,
			"cell": guardian.cell_idx,
			"slam_telegraph_ticks": guardian.slam_telegraph_ticks,
			"slam_cell": guardian.slam_cell,
		}
	return {
		"dungeon_id": dungeon.dungeon_id,
		"dungeon_type": dungeon.dungeon_type,
		"level": dungeon.level,
		"cleared": dungeon.cleared,
		"width": interior.width, "height": interior.height,
		"floor": interior.floor_cells,
		"rooms": interior.rooms,
		"entrance_cell": interior.entrance_cell,
		"guardian_cell": interior.guardian_cell,
		"visible": interior.visible,
		"explored": interior.explored,
		"trap_numbers": trap_numbers,
		"chests": chests,
		"traps": traps,
		"enemies": enemies_info,
		"units": units_info,
		"guardian": guardian_info,
	}


# --- Fase 5: expedición (tick) ---------------------------------------------
## Sin separación interior (documentado): las entidades pueden
## compartir casilla. El mundo exterior sigue tickeando (paso 7g).

func _dungeon_move_step(entity, interior: DungeonInterior,
		speed: int) -> bool:
	if entity.path.is_empty():
		return false
	var target: int = entity.path[0]
	var target_x: int = (target % interior.width) * 1000 + 500
	var target_y: int = (target / interior.width) * 1000 + 500
	var budget: int = speed
	var move_x: int = clampi(target_x - entity.pos_milli_x,
			-budget, budget)
	entity.pos_milli_x += move_x
	budget -= absi(move_x)
	var move_y: int = clampi(target_y - entity.pos_milli_y,
			-budget, budget)
	entity.pos_milli_y += move_y
	entity.cell_idx = (entity.pos_milli_y / 1000) * interior.width \
			+ entity.pos_milli_x / 1000
	if entity.pos_milli_x == target_x \
			and entity.pos_milli_y == target_y:
		entity.path.remove_at(0)
		entity.cell_idx = target
	return true


func _dungeon_chase_step(entity, interior: DungeonInterior,
		target_cell: int, speed: int) -> void:
	entity.repath_counter += 1
	if target_cell != entity.last_target_cell \
			or entity.repath_counter >= CombatSystem.REPATH_TICKS \
			or entity.path.is_empty():
		var path: Variant = _dungeon_path(interior, entity.cell_idx,
				target_cell, true)
		entity.path = path if path != null else PackedInt32Array()
		entity.last_target_cell = target_cell
		entity.repath_counter = 0
	_dungeon_move_step(entity, interior, speed)


func _dungeon_trap_and_chest_check(unit: MilitaryUnit,
		state: DungeonUnitState) -> void:
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	var trap: DungeonTrap = interior.trap_at(state.cell_idx)
	if trap != null:
		trap.active = false
		trap.triggered = true
		trap.revealed = true
		var stats: Dictionary = DungeonCatalog.trap_stats(
				trap.trap_type, dungeon.level)
		var damage: int = int(stats["damage"])
		var slow: int = int(stats["slow_ticks"])
		var poison: int = int(stats["poison_ticks"])
		if has_relic(&"ojo_del_explorador"):
			damage = maxi(1, damage / 2)
			slow /= 2
			poison /= 2
		if slow > 0:
			unit.slow_ticks = maxi(unit.slow_ticks, slow)
		if poison > 0:
			if unit.poison_ticks == 0:
				unit.poison_counter = 0
			unit.poison_ticks = maxi(unit.poison_ticks, poison)
		dungeon_trap_triggered.emit(trap.trap_id, trap.trap_type,
				unit.unit_id)
		_damage_unit(unit, damage, &"physical", &"trap")
		if not unit.alive:
			return
	for chest_id in interior.chests.keys():
		var chest: DungeonChest = interior.chests[chest_id]
		if chest.cell == state.cell_idx and not chest.looted:
			chest.looted = true
			var loot: Dictionary = DungeonCatalog.chest_loot(
					dungeon.dungeon_type, dungeon.level)
			_add_loot(loot, true, true)
			dungeon_chest_looted.emit(chest.chest_id, loot)


func _damage_dungeon_enemy(enemy: DungeonEnemy, raw: int,
		damage_type: StringName, source_unit_id: int = -1) -> void:
	if not enemy.alive:
		return
	enemy.aggro = true
	enemy.hp -= CombatSystem.mitigated_damage(raw,
			int(enemy.definition()["armor"]), damage_type)
	if enemy.hp <= 0:
		_kill_dungeon_enemy(enemy, source_unit_id)
		return
	if enemy.is_guardian:
		_guardian_phase_check(enemy)


func _kill_dungeon_enemy(enemy: DungeonEnemy,
		killer_unit_id: int) -> void:
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	enemy.hp = 0
	enemy.alive = false
	var amount: int
	if enemy.is_guardian:
		amount = DungeonCatalog.guardian_xp(dungeon.level)
	else:
		amount = int(ProgressionCatalog.XP_BY_ENEMY.get(
				enemy.type_id, 10))
		_add_loot(EnemyCatalog.get_entry(enemy.type_id).get(
				"loot", {}), true)
	if active_expedition != null:
		var state_ids: Array = active_expedition.unit_states.keys()
		for unit_id in state_ids:
			var unit: MilitaryUnit = get_unit(int(unit_id))
			var state: DungeonUnitState = \
					active_expedition.unit_states[unit_id]
			if unit == null or not unit.alive:
				continue
			if int(unit_id) == killer_unit_id:
				_award_xp(unit, amount)
			elif CombatSystem.chebyshev_cells(state.cell_idx,
					enemy.cell_idx, interior.width) \
					<= ProgressionCatalog.XP_ASSIST_RADIUS:
				_award_xp(unit, amount / 2)
			if state.target_enemy_id == enemy.enemy_id:
				state.target_enemy_id = -1
	dungeon_enemy_died.emit(enemy.enemy_id, enemy.type_id)
	if enemy.is_guardian and not dungeon.cleared:
		dungeon.cleared = true
		dungeons_cleared_count += 1
		_add_loot(DungeonCatalog.guardian_reward(dungeon.level),
				true, true)
		_add_renown(DungeonCatalog.DUNGEON_CLEAR_RENOWN_PER_LEVEL
				* dungeon.level)
		dungeon_cleared.emit(dungeon.dungeon_id)
		_grant_next_relic(&"dungeon")
		_queue_draft(&"dungeon")
		_check_objectives()


func _guardian_phase_check(guardian: DungeonEnemy) -> void:
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	var percent: int = guardian.hp * 100 / guardian.hp_max
	var new_phase: int = 1
	if percent <= DungeonCatalog.GUARDIAN_PHASE3_PERCENT:
		new_phase = 3
	elif percent <= DungeonCatalog.GUARDIAN_PHASE2_PERCENT:
		new_phase = 2
	if new_phase <= guardian.phase:
		return
	guardian.phase = new_phase
	dungeon_guardian_phase.emit(new_phase)
	if new_phase >= 2 and not guardian.called:
		guardian.called = true
		var call_type: StringName = StringName(
				guardian.definition()["call_type"])
		var at: Vector2i = interior.coords(guardian.cell_idx)
		var spawns: Array[int] = []
		for dy: int in range(-1, 2):
			for dx: int in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var x: int = at.x + dx
				var y: int = at.y + dy
				if x >= 0 and x < interior.width \
						and y >= 0 and y < interior.height:
					var cell: int = interior.index(x, y)
					if interior.is_floor(cell):
						spawns.append(cell)
		spawns.sort()
		var called: int = 0
		for i: int in range(mini(
				DungeonCatalog.GUARDIAN_CALL_COUNT, spawns.size())):
			var enemy: DungeonEnemy = DungeonEnemy.new(
					interior.next_enemy_id, call_type, spawns[i],
					interior.width,
					DungeonCatalog.scaled_enemy_stats(
							call_type, dungeon.level),
					false, interior.guardian_cell)
			enemy.aggro = true
			interior.enemies[enemy.enemy_id] = enemy
			interior.next_enemy_id += 1
			called += 1
		dungeon_guardian_called.emit(called)


## Golpe de área telegrafiado en fase 3. True si el guardián está
## plantado telegrafiando/golpeando este tick.
func _guardian_slam_step(guardian: DungeonEnemy) -> bool:
	if guardian.phase < 3:
		return false
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	var expedition: Expedition = active_expedition
	if guardian.slam_telegraph_ticks > 0:
		guardian.slam_telegraph_ticks -= 1
		if guardian.slam_telegraph_ticks == 0:
			var sx: int = (guardian.slam_cell % interior.width) \
					* 1000 + 500
			var sy: int = (guardian.slam_cell / interior.width) \
					* 1000 + 500
			var damage: int = DungeonCatalog.GUARDIAN_SLAM_DAMAGE_BASE \
					+ DungeonCatalog.GUARDIAN_SLAM_DAMAGE_PER_LEVEL \
							* dungeon.level
			var radius2: int = \
					DungeonCatalog.GUARDIAN_SLAM_RADIUS_MILLI \
					* DungeonCatalog.GUARDIAN_SLAM_RADIUS_MILLI
			for unit_id in expedition.unit_states.keys():
				var unit: MilitaryUnit = get_unit(int(unit_id))
				if unit == null or not unit.alive:
					continue
				var state: DungeonUnitState = \
						expedition.unit_states[unit_id]
				if CombatSystem.dist2_milli(state.pos_milli_x,
						state.pos_milli_y, sx, sy) <= radius2:
					_damage_unit(unit, damage, StringName(
							guardian.definition()["damage_type"]),
							guardian.type_id)
			dungeon_guardian_slam.emit(guardian.slam_cell)
			guardian.slam_counter = 0
		return true
	guardian.slam_counter += 1
	if guardian.slam_counter \
			< DungeonCatalog.GUARDIAN_SLAM_PERIOD_TICKS:
		return false
	var best_state: DungeonUnitState = null
	var best_dist: int = -1
	for unit_id in expedition.unit_states.keys():
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive:
			continue
		var state: DungeonUnitState = \
				expedition.unit_states[unit_id]
		if CombatSystem.chebyshev_cells(guardian.cell_idx,
				state.cell_idx, interior.width) \
				> int(guardian.definition()["sight_cells"]) + 2:
			continue
		var dist: int = CombatSystem.dist2_milli(
				guardian.pos_milli_x, guardian.pos_milli_y,
				state.pos_milli_x, state.pos_milli_y)
		if best_state == null or dist < best_dist:
			best_dist = dist
			best_state = state
	if best_state == null:
		guardian.slam_counter = \
				DungeonCatalog.GUARDIAN_SLAM_PERIOD_TICKS - 1
		return false
	guardian.slam_cell = best_state.cell_idx
	guardian.slam_telegraph_ticks = \
			DungeonCatalog.GUARDIAN_SLAM_TELEGRAPH_TICKS
	dungeon_guardian_slam_telegraphed.emit(guardian.slam_cell)
	return true


func _expedition_tick() -> void:
	if active_expedition == null:
		return
	var dungeon: DungeonInstance = active_dungeon()
	var interior: DungeonInterior = dungeon.ensure_interior()
	# Unidades de la expedición.
	var unit_ids: Array = active_expedition.unit_states.keys()
	unit_ids.sort()
	for unit_id in unit_ids:
		var unit: MilitaryUnit = get_unit(int(unit_id))
		var state: DungeonUnitState = \
				active_expedition.unit_states.get(unit_id, null)
		if unit == null or state == null or not unit.alive:
			continue
		var entry: Dictionary = unit.definition()
		if unit.cooldown > 0:
			unit.cooldown -= 1
		var speed: int = _unit_speed(unit)
		var target: DungeonEnemy = interior.enemies.get(
				state.target_enemy_id, null)
		if target != null and not target.alive:
			target = null
			state.target_enemy_id = -1
		if target == null and state.order in [&"idle", &"hold"]:
			var best: DungeonEnemy = null
			var best_dist: int = -1
			for enemy in interior.alive_enemies():
				if CombatSystem.chebyshev_cells(state.cell_idx,
						enemy.cell_idx, interior.width) \
						> int(entry["sight_cells"]):
					continue
				var dist: int = CombatSystem.dist2_milli(
						state.pos_milli_x, state.pos_milli_y,
						enemy.pos_milli_x, enemy.pos_milli_y)
				if best == null or dist < best_dist \
						or (dist == best_dist
								and (enemy.hp < best.hp
										or (enemy.hp == best.hp
												and enemy.enemy_id
														< best.enemy_id))):
					best = enemy
					best_dist = dist
			if best != null:
				target = best
				state.target_enemy_id = best.enemy_id
		if target != null and state.order in [&"idle", &"hold",
				&"attack"]:
			var range_milli: int = int(entry["range_milli"])
			if CombatSystem.dist2_milli(state.pos_milli_x,
					state.pos_milli_y, target.pos_milli_x,
					target.pos_milli_y) <= range_milli * range_milli:
				state.state = &"attacking"
				if unit.cooldown == 0:
					var bonus: int = 0
					var tags: Array = target.definition().get(
							"tags", [])
					if unit.type_id == &"lancero" \
							and (tags.has(&"beast")
									or tags.has(&"mounted")):
						bonus += CombatSystem.LANCER_BONUS
					if unit.type_id == &"caballeria" \
							and unit.charge_counter \
									>= CombatSystem.CHARGE_TICKS:
						bonus += CombatSystem.CHARGE_BONUS
					var raw: int = _unit_raw_damage(unit, entry,
							bonus)
					if int(entry["projectile_speed_milli"]) > 0:
						var aoe: int = \
								CombatSystem.MAGE_AOE_RADIUS_MILLI \
								if unit.type_id == &"mago" else 0
						var projectile: Projectile = Projectile.new(
								_next_projectile_id, &"player",
								state.pos_milli_x, state.pos_milli_y,
								&"dungeon_enemy", target.enemy_id,
								target.pos_milli_x,
								target.pos_milli_y,
								int(entry["projectile_speed_milli"]),
								raw,
								StringName(entry["damage_type"]),
								aoe, unit.type_id, unit.unit_id)
						_next_projectile_id += 1
						active_expedition.projectiles[
								projectile.projectile_id] = projectile
					else:
						_damage_dungeon_enemy(target, raw,
								StringName(entry["damage_type"]),
								unit.unit_id)
					unit.cooldown = int(entry["cooldown_ticks"])
					unit.charge_counter = 0
				continue
			if state.order == &"hold":
				state.state = &"holding"
				state.target_enemy_id = -1
				continue
			state.state = &"chasing"
			var old_cell: int = state.cell_idx
			_dungeon_chase_step(state, interior, target.cell_idx,
					speed)
			unit.charge_counter += 1
			if state.cell_idx != old_cell:
				_dungeon_trap_and_chest_check(unit, state)
			continue
		if state.order == &"attack":
			state.order = &"idle"
			state.state = &"idle"
			continue
		if state.order in [&"move", &"retreat"]:
			if state.path.is_empty():
				if state.order == &"move":
					state.order = &"idle"
				state.state = &"idle"
				continue
			state.state = &"moving"
			var old_cell: int = state.cell_idx
			_dungeon_move_step(state, interior, speed)
			unit.charge_counter += 1
			if state.cell_idx != old_cell:
				_dungeon_trap_and_chest_check(unit, state)
			if state.path.is_empty() and state.order == &"move":
				state.order = &"idle"
				state.state = &"idle"
			continue
		state.state = &"holding" if state.order == &"hold" \
				else &"idle"
	_dungeon_check_exits()
	if active_expedition == null:
		return
	var expedition: Expedition = active_expedition
	# Enemigos interiores: idle/chase/attack/retreat.
	for enemy in interior.alive_enemies():
		if not enemy.alive:
			continue
		var entry: Dictionary = enemy.definition()
		if enemy.cooldown > 0:
			enemy.cooldown -= 1
		if enemy.is_guardian and _guardian_slam_step(enemy):
			continue
		var speed: int = int(entry["speed_milli"])
		if enemy.is_guardian and enemy.phase >= 3:
			speed += 40
		var best_unit: MilitaryUnit = null
		var best_state: DungeonUnitState = null
		var best_dist: int = -1
		for unit_id in expedition.unit_states.keys():
			var unit: MilitaryUnit = get_unit(int(unit_id))
			if unit == null or not unit.alive:
				continue
			var state: DungeonUnitState = \
					expedition.unit_states[unit_id]
			var distance: int = CombatSystem.chebyshev_cells(
					enemy.cell_idx, state.cell_idx, interior.width)
			if not enemy.aggro \
					and distance > int(entry["sight_cells"]):
				continue
			var dist: int = CombatSystem.dist2_milli(
					enemy.pos_milli_x, enemy.pos_milli_y,
					state.pos_milli_x, state.pos_milli_y)
			if best_unit == null or dist < best_dist \
					or (dist == best_dist
							and (unit.hp < best_unit.hp
									or (unit.hp == best_unit.hp
											and unit.unit_id
													< best_unit.unit_id))):
				best_unit = unit
				best_state = state
				best_dist = dist
		if best_unit == null:
			enemy.ai_state = &"idle"
			continue
		enemy.target_unit_id = best_unit.unit_id
		# Huida del trasgo hacia la cámara del guardián.
		if bool(entry.get("flee_low_hp", false)) \
				and enemy.hp * 100 \
						<= enemy.hp_max * CombatSystem.FLEE_HP_PERCENT \
				and enemy.cell_idx != enemy.anchor_cell:
			var flee_path: Variant = _dungeon_path(interior,
					enemy.cell_idx, enemy.anchor_cell)
			if flee_path != null \
					and not (flee_path as PackedInt32Array).is_empty():
				enemy.ai_state = &"retreat"
				enemy.path = flee_path
				_dungeon_move_step(enemy, interior, speed)
				continue
		var dist2: int = CombatSystem.dist2_milli(enemy.pos_milli_x,
				enemy.pos_milli_y, best_state.pos_milli_x,
				best_state.pos_milli_y)
		var min_range: int = int(entry.get("min_range_milli", 0))
		if min_range > 0 and dist2 < min_range * min_range:
			enemy.ai_state = &"retreat"
			var at: Vector2i = interior.coords(enemy.cell_idx)
			var best_cell: int = -1
			var best_cell_dist: int = dist2
			var offsets: Array[Vector2i] = [Vector2i(0, -1),
					Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
			for offset: Vector2i in offsets:
				var nx: int = at.x + offset.x
				var ny: int = at.y + offset.y
				if nx < 0 or nx >= interior.width \
						or ny < 0 or ny >= interior.height:
					continue
				var cell: int = interior.index(nx, ny)
				if not interior.is_floor(cell):
					continue
				var cell_dist: int = CombatSystem.dist2_milli(
						nx * 1000 + 500, ny * 1000 + 500,
						best_state.pos_milli_x,
						best_state.pos_milli_y)
				if cell_dist > best_cell_dist:
					best_cell_dist = cell_dist
					best_cell = cell
			if best_cell >= 0:
				enemy.path = PackedInt32Array([best_cell])
				_dungeon_move_step(enemy, interior, speed)
			continue
		var range_milli: int = int(entry["range_milli"])
		if dist2 <= range_milli * range_milli:
			enemy.ai_state = &"attack"
			if enemy.cooldown == 0:
				var bonus: int = CombatSystem.BEAST_CHARGE_BONUS \
						if enemy.type_id == &"bestia" \
								and enemy.charge_counter \
										>= CombatSystem.BEAST_CHARGE_TICKS \
						else 0
				var raw: int = int(entry["damage"]) + bonus
				if int(entry["projectile_speed_milli"]) > 0:
					var projectile: Projectile = Projectile.new(
							_next_projectile_id, &"enemy",
							enemy.pos_milli_x, enemy.pos_milli_y,
							&"dungeon_unit", best_unit.unit_id,
							best_state.pos_milli_x,
							best_state.pos_milli_y,
							int(entry["projectile_speed_milli"]), raw,
							StringName(entry["damage_type"]), 0,
							enemy.type_id)
					_next_projectile_id += 1
					expedition.projectiles[
							projectile.projectile_id] = projectile
				else:
					_damage_unit(best_unit, raw,
							StringName(entry["damage_type"]),
							enemy.type_id)
				enemy.cooldown = int(entry["cooldown_ticks"])
				enemy.charge_counter = 0
			continue
		enemy.ai_state = &"chase"
		_dungeon_chase_step(enemy, interior, best_state.cell_idx,
				speed)
		enemy.charge_counter += 1
	# Proyectiles interiores.
	var projectile_ids: Array = expedition.projectiles.keys()
	projectile_ids.sort()
	for projectile_id in projectile_ids:
		var projectile: Projectile = \
				expedition.projectiles[projectile_id]
		if not projectile.alive:
			continue
		var target_alive: bool = false
		var target_enemy: DungeonEnemy = null
		var target_unit: MilitaryUnit = null
		if projectile.target_kind == &"dungeon_enemy":
			target_enemy = interior.enemies.get(
					projectile.target_id, null)
			if target_enemy != null and target_enemy.alive:
				target_alive = true
				projectile.target_x = target_enemy.pos_milli_x
				projectile.target_y = target_enemy.pos_milli_y
		else:
			var state: DungeonUnitState = \
					expedition.unit_states.get(
							projectile.target_id, null)
			target_unit = get_unit(projectile.target_id)
			if state != null and target_unit != null \
					and target_unit.alive:
				target_alive = true
				projectile.target_x = state.pos_milli_x
				projectile.target_y = state.pos_milli_y
		var dx: int = projectile.target_x - projectile.pos_milli_x
		var dy: int = projectile.target_y - projectile.pos_milli_y
		var dist: int = CombatSystem.isqrt(dx * dx + dy * dy)
		if dist > projectile.speed_milli:
			projectile.pos_milli_x += dx * projectile.speed_milli / dist
			projectile.pos_milli_y += dy * projectile.speed_milli / dist
			continue
		projectile.pos_milli_x = projectile.target_x
		projectile.pos_milli_y = projectile.target_y
		projectile.alive = false
		projectile.impacted = true
		if target_alive:
			if projectile.target_kind == &"dungeon_enemy":
				_damage_dungeon_enemy(target_enemy,
						projectile.damage, projectile.damage_type,
						projectile.source_unit_id)
			else:
				_damage_unit(target_unit, projectile.damage,
						projectile.damage_type,
						projectile.source_type)
		if projectile.aoe_radius_milli > 0 \
				and projectile.faction == &"player":
			var splash: int = maxi(1, projectile.damage / 2)
			var radius2: int = projectile.aoe_radius_milli \
					* projectile.aoe_radius_milli
			for enemy in interior.alive_enemies():
				if enemy.enemy_id == projectile.target_id:
					continue
				if CombatSystem.dist2_milli(enemy.pos_milli_x,
						enemy.pos_milli_y, projectile.pos_milli_x,
						projectile.pos_milli_y) <= radius2:
					_damage_dungeon_enemy(enemy, splash,
							projectile.damage_type,
							projectile.source_unit_id)
	# Explorador: revela y desactiva trampas adyacentes.
	for unit_id in expedition.unit_states.keys():
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive \
				or unit.type_id != &"explorador":
			continue
		var state: DungeonUnitState = \
				expedition.unit_states[unit_id]
		var adjacent: Array[DungeonTrap] = []
		for trap_id in interior.traps.keys():
			var trap: DungeonTrap = interior.traps[trap_id]
			if trap.active and CombatSystem.chebyshev_cells(
					state.cell_idx, trap.cell, interior.width) <= 1:
				adjacent.append(trap)
		for trap: DungeonTrap in adjacent:
			trap.revealed = true
		if not adjacent.is_empty():
			var trap: DungeonTrap = adjacent[0]
			for candidate: DungeonTrap in adjacent:
				if candidate.trap_id < trap.trap_id:
					trap = candidate
			trap.disarm_progress += 1
			if trap.disarm_progress \
					>= DungeonCatalog.TRAP_DISARM_TICKS:
				trap.active = false
				trap.disabled = true
				dungeon_trap_disabled.emit(trap.trap_id)
	# Estados (ralentización/veneno) de la expedición.
	for unit_id in expedition.unit_states.keys():
		var unit: MilitaryUnit = get_unit(int(unit_id))
		if unit == null or not unit.alive:
			continue
		if unit.slow_ticks > 0:
			unit.slow_ticks -= 1
		if unit.poison_ticks > 0:
			unit.poison_ticks -= 1
			unit.poison_counter += 1
			if unit.poison_counter \
					>= CombatSystem.SPIDER_POISON_PERIOD_TICKS:
				unit.poison_counter = 0
				if not has_relic(&"frasco_antiveneno"):
					_damage_unit(unit,
							CombatSystem.SPIDER_POISON_DAMAGE,
							&"physical", &"poison")
	_dungeon_update_visibility()
	_dungeon_check_end()
