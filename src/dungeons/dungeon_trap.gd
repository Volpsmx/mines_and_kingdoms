class_name DungeonTrap
extends RefCounted
## Trampa interior de mazmorra (Fase 5, datos puros). El número de
## una casilla de suelo cuenta exactamente las trampas activas en sus
## 8 adyacentes; al pisarla se dispara una vez y deja de contar. Un
## explorador adyacente la revela y la desactiva tras
## DungeonCatalog.TRAP_DISARM_TICKS ticks acumulados. Espejo de
## progression_reference.DungeonTrap.

var trap_id: int
var cell: int
var trap_type: StringName
var active: bool = true
var revealed: bool = false
var triggered: bool = false
var disabled: bool = false
var disarm_progress: int = 0


func _init(p_trap_id: int, p_cell: int, p_trap_type: StringName) -> void:
	trap_id = p_trap_id
	cell = p_cell
	trap_type = p_trap_type
