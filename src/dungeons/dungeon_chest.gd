class_name DungeonChest
extends RefCounted
## Cofre interior de mazmorra (Fase 5, datos puros). El botín exacto
## lo define DungeonCatalog.chest_loot y lo otorga SettlementSim al
## pisar la casilla. Espejo de progression_reference.DungeonChest.

var chest_id: int
var cell: int
var looted: bool = false


func _init(p_chest_id: int, p_cell: int) -> void:
	chest_id = p_chest_id
	cell = p_cell
