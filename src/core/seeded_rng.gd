class_name SeededRng
extends RefCounted
## RNG determinista xorshift32. Misma semilla = misma secuencia, en
## cualquier plataforma. Espejo exacto de tests/reference (SeededRng).
## Toda aleatoriedad de partida sale de aquí (docs/02-arquitectura.md).

const MASK32: int = 0xFFFFFFFF
const FALLBACK_STATE: int = 0x9E3779B9

var _state: int


func _init(seed_value: int) -> void:
	var initial: int = seed_value & MASK32
	_state = initial if initial != 0 else FALLBACK_STATE


func next_u32() -> int:
	var x: int = _state
	x ^= (x << 13) & MASK32
	x &= MASK32
	x ^= x >> 17
	x ^= (x << 5) & MASK32
	x &= MASK32
	_state = x
	return x


## Entero en [0, bound). Rechazo para evitar sesgo de módulo.
func randbelow(bound: int) -> int:
	assert(bound > 0)
	var limit: int = (1 << 32) - ((1 << 32) % bound)
	while true:
		var value: int = next_u32()
		if value < limit:
			return value % bound
	return 0


## Fisher-Yates determinista sobre un arreglo de enteros.
func shuffle_ints(items: PackedInt32Array) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = randbelow(i + 1)
		var tmp: int = items[i]
		items[i] = items[j]
		items[j] = tmp


static func derive_attempt_seed(seed_value: int, attempt: int) -> int:
	return (seed_value + attempt * 0x9E3779B9) & MASK32
