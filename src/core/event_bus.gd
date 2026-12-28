extends Node
## EventBus — bus de eventos global (autoload).
##
## Solo declara señales de dominio (docs/02-arquitectura.md); no contiene
## lógica de juego. Desde Fase 1 la escena principal emite aquí las
## señales del tablero; el resto se activa en su fase.
##
## Regla: la UI emite intenciones; los sistemas deciden y emiten hechos.

# --- Tablero / buscaminas (Fase 1) ---
signal tile_revealed(cell: Vector2i)
signal tile_flagged(cell: Vector2i, flagged: bool)
signal board_won
signal board_lost

# --- Mundo y exploración (Fase 2) ---
signal world_generated(seed_value: int)
signal biome_discovered(biome: int)
signal resource_discovered(resource_type: int, cell: Vector2i)

# --- Construcción y economía (Fase 3) ---
signal building_placed(building_id: StringName, cell: Vector2i)
signal building_completed(building_id: StringName, cell: Vector2i)
signal building_destroyed(building_id: StringName, cell: Vector2i)
signal resources_changed

# --- Trabajadores (Fase 3) ---
signal task_completed(worker_id: int, task_id: StringName)
signal task_failed(worker_id: int, task_id: StringName, reason: StringName)

# --- Ejército y combate (Fase 4) ---
signal unit_recruited(unit_id: StringName)
signal unit_died(unit_id: StringName, cell: Vector2i)
signal structure_under_attack(building_id: StringName, cell: Vector2i)
signal wave_started(wave_index: int)
signal wave_cleared(wave_index: int)
signal wave_warning(wave_index: int, ticks_left: int)
signal enemy_died(enemy_id: StringName, cell: Vector2i)
signal camp_spawned(camp_id: int, cell: Vector2i)
signal camp_cleared(camp_id: int)
signal ambush(cell: Vector2i)

# --- Jefes y mazmorras (Fase 4-5) ---
signal boss_phase_changed(boss_id: StringName, phase: int)
signal boss_defeated(boss_id: StringName)
signal dungeon_entered(dungeon_id: StringName)
signal dungeon_cleared(dungeon_id: StringName)
signal dungeon_exited(dungeon_id: int, reason: StringName)
signal dungeon_wipe(dungeon_id: int)
signal dungeon_unit_exited(unit_id: int)
signal dungeon_enemy_died(enemy_id: int, type_id: StringName)
signal dungeon_chest_looted(chest_id: int)
signal dungeon_trap_triggered(trap_id: int, trap_type: StringName)
signal dungeon_trap_disabled(trap_id: int)
signal dungeon_guardian_phase(phase: int)
signal dungeon_guardian_called(count: int)
signal dungeon_guardian_slam_telegraphed(cell: int)
signal dungeon_guardian_slam(cell: int)

# --- Progresión (Fase 5) ---
signal objective_completed(objective_id: StringName)
signal region_unlocked(region_id: StringName)
signal card_chosen(card_id: StringName)
signal relic_acquired(relic_id: StringName)
signal relic_exhausted_reward
signal draft_started(source: StringName, options: Array)
signal card_played(card_id: StringName)
signal card_discarded(card_id: StringName)
signal card_drawn(card_id: StringName)
signal kingdom_level_up(level: int)
signal unit_level_up(unit_id: int, level: int)

# --- Guardado (Fase 7) ---
signal game_saved(slot: int)
signal game_loaded(slot: int)
signal save_corrupted(slot: int)
