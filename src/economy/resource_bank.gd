class_name ResourceBank
extends RefCounted
## Banco de recursos del asentamiento (módulo economy, lógica pura).
## Índices = WorldData.ResourceType (NONE 0, WOOD 1, STONE 2, IRON 3,
## GOLD 4, FOOD 5, CRYSTAL 6); el índice 0 no se usa. Todo entero.
##
## La capacidad es la misma para todos los recursos y la fija
## SettlementSim según los edificios en pie (centro de mando + almacenes).
## Si la capacidad baja por debajo de lo almacenado, lo almacenado se
## conserva (nunca se destruyen recursos por perder un almacén), pero
## add() no añade nada hasta bajar de la capacidad.

signal resources_changed

const RESOURCE_COUNT: int = 7
const DEFAULT_CAPACITY: int = 200

var amounts: PackedInt32Array = PackedInt32Array()
var capacity: int = DEFAULT_CAPACITY


## initial: Dictionary recurso -> cantidad. Se conserva tal cual aunque
## supere la capacidad (misma regla que al bajar la capacidad).
func _init(initial: Dictionary = {}, capacity_in: int = DEFAULT_CAPACITY) -> void:
	amounts.resize(RESOURCE_COUNT)
	capacity = capacity_in
	for key in initial.keys():
		var resource: int = int(key)
		if resource >= 0 and resource < RESOURCE_COUNT:
			amounts[resource] = int(initial[key])


func _is_valid_resource(resource: int) -> bool:
	return resource >= WorldData.ResourceType.WOOD \
			and resource <= WorldData.ResourceType.CRYSTAL


func amount(resource: int) -> int:
	if resource < 0 or resource >= RESOURCE_COUNT:
		return 0
	return amounts[resource]


## Hueco hasta la capacidad (0 si lo almacenado ya la supera).
func space(resource: int) -> int:
	return maxi(0, capacity - amount(resource))


## cost: Dictionary recurso -> cantidad.
func can_afford(cost: Dictionary) -> bool:
	for key in cost.keys():
		var resource: int = int(key)
		if resource < 0 or resource >= RESOURCE_COUNT:
			return false
		if amounts[resource] < int(cost[key]):
			return false
	return true


## Gasto atómico: si no alcanza todo, no se gasta nada.
func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	var changed: bool = false
	for key in cost.keys():
		var resource: int = int(key)
		var needed: int = int(cost[key])
		if needed != 0:
			amounts[resource] -= needed
			changed = true
	if changed:
		resources_changed.emit()
	return true


## Gasto de un solo recurso (comida, reparación, insumos).
func spend_resource(resource: int, quantity: int) -> bool:
	if quantity < 0 or not _is_valid_resource(resource):
		return false
	if amounts[resource] < quantity:
		return false
	if quantity > 0:
		amounts[resource] -= quantity
		resources_changed.emit()
	return true


## Añade hasta la capacidad; devuelve lo realmente añadido.
func add(resource: int, quantity: int) -> int:
	if quantity <= 0 or not _is_valid_resource(resource):
		return 0
	var added: int = mini(quantity, space(resource))
	if added <= 0:
		return 0
	amounts[resource] += added
	resources_changed.emit()
	return added


## La fija SettlementSim al recalcular derivados. No recorta lo
## almacenado si la nueva capacidad es menor.
func set_capacity(new_capacity: int) -> void:
	if new_capacity == capacity:
		return
	capacity = new_capacity
	resources_changed.emit()
