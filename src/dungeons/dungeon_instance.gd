class_name DungeonInstance
extends RefCounted
## Entrada de mazmorra en el mapa principal (Fase 5) con su interior
## persistente generado perezosamente por semilla derivada. La
## primera limpieza (matar al guardián) da recompensa, reliquia y
## draft una sola vez; reentrar conserva enemigos/cofres/trampas y
## explorado. Espejo de progression_reference.DungeonEntrance.

var dungeon_id: int
var cell: int
var dungeon_type: StringName
var level: int
var seed_value: int
var cleared: bool = false
var interior: DungeonInterior = null


func _init(p_dungeon_id: int, p_cell: int,
		p_dungeon_type: StringName, p_level: int,
		p_seed: int) -> void:
	dungeon_id = p_dungeon_id
	cell = p_cell
	dungeon_type = p_dungeon_type
	level = p_level
	seed_value = p_seed


func ensure_interior() -> DungeonInterior:
	if interior == null:
		interior = DungeonGenerator.generate(seed_value,
				dungeon_type, level)
	return interior
