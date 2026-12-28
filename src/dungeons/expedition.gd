class_name Expedition
extends RefCounted
## Expedición activa a una mazmorra (Fase 5): máximo una a la vez,
## hasta DungeonCatalog.EXPEDITION_MAX_UNITS unidades. unit_states:
## unit_id -> DungeonUnitState; projectiles: id -> Projectile con
## posiciones en milésimas del interior. Espejo de
## progression_reference.Expedition.

var dungeon_id: int
var unit_ids: Array[int] = []
var unit_states: Dictionary = {}
var projectiles: Dictionary = {}
var exited_count: int = 0


func _init(p_dungeon_id: int, p_unit_ids: Array[int]) -> void:
	dungeon_id = p_dungeon_id
	unit_ids = p_unit_ids.duplicate()
