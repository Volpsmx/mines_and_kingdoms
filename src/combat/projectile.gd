class_name Projectile
extends RefCounted
## Proyectil simulado en lógica (módulo combat, datos puros).
## Persigue la posición actual del objetivo (o su última posición si
## muere) y al impactar aplica daño; con aoe_radius_milli > 0
## salpica la mitad (floor) a los demás enemigos dentro del radio.
## Espejo de tests/reference/combat_reference.py (Projectile).

var projectile_id: int
var faction: StringName
var pos_milli_x: int
var pos_milli_y: int
var target_kind: StringName
var target_id: int
var target_x: int
var target_y: int
var speed_milli: int
var damage: int
var damage_type: StringName
var aoe_radius_milli: int
var source_type: StringName
var source_unit_id: int = -1
var alive: bool = true
var impacted: bool = false


func _init(projectile_id_in: int, faction_in: StringName, x_in: int,
		y_in: int, target_kind_in: StringName, target_id_in: int,
		target_x_in: int, target_y_in: int, speed_in: int,
		damage_in: int, damage_type_in: StringName, aoe_in: int,
		source_type_in: StringName,
		source_unit_id_in: int = -1) -> void:
	projectile_id = projectile_id_in
	faction = faction_in
	pos_milli_x = x_in
	pos_milli_y = y_in
	target_kind = target_kind_in
	target_id = target_id_in
	target_x = target_x_in
	target_y = target_y_in
	speed_milli = speed_in
	damage = damage_in
	damage_type = damage_type_in
	aoe_radius_milli = aoe_in
	source_type = source_type_in
	source_unit_id = source_unit_id_in
