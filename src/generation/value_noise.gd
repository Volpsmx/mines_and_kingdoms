class_name ValueNoise
extends RefCounted
## Ruido de valor fractal con semilla (módulo generation, lógica pura).
## Sin ruido global del motor: hash entero de red + interpolación
## bilineal con smoothstep. Espejo exacto de tests/reference
## (world_reference.hash32 / value_noise / fbm): misma semilla y
## mismas coordenadas dan el mismo valor en GDScript y en Python.

const MASK32: int = 0xFFFFFFFF


## Multiplicación módulo 2^32 por mitades de 16 bits: ningún
## producto parcial desborda int64, así el resultado no depende de
## cómo el motor trate el desbordamiento de enteros con signo.
static func _mul32(a: int, b: int) -> int:
	var a_low: int = a & 0xFFFF
	var a_high: int = (a >> 16) & 0xFFFF
	var b_low: int = b & 0xFFFF
	var b_high: int = (b >> 16) & 0xFFFF
	var low: int = a_low * b_low
	var mid: int = (a_low * b_high + a_high * b_low) & 0xFFFF
	return (low + (mid << 16)) & MASK32


## Hash entero de un punto de red, idéntico al cálculo exacto de la
## referencia Python. Vector de prueba: hash32(3, 7, 4) = 2518074431.
static func hash32(x: int, y: int, seed_value: int) -> int:
	var h: int = (seed_value ^ _mul32(x & MASK32, 0x27D4EB2D) \
			^ _mul32(y & MASK32, 0x165667B1)) & MASK32
	h ^= h >> 15
	h = _mul32(h, 0x85EBCA6B)
	h ^= h >> 13
	h = _mul32(h, 0xC2B2AE35)
	h ^= h >> 16
	return h


static func _lattice(ix: int, iy: int, seed_value: int) -> float:
	return float(hash32(ix, iy, seed_value)) / 4294967296.0


static func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## Ruido de valor bilineal con smoothstep, en [0, 1).
static func value_noise(x: float, y: float, seed_value: int) -> float:
	var ix: int = floori(x)
	var iy: int = floori(y)
	var fx: float = x - float(ix)
	var fy: float = y - float(iy)
	var sx: float = _smooth(fx)
	var sy: float = _smooth(fy)
	var v00: float = _lattice(ix, iy, seed_value)
	var v10: float = _lattice(ix + 1, iy, seed_value)
	var v01: float = _lattice(ix, iy + 1, seed_value)
	var v11: float = _lattice(ix + 1, iy + 1, seed_value)
	var top: float = v00 + (v10 - v00) * sx
	var bottom: float = v01 + (v11 - v01) * sx
	return top + (bottom - top) * sy


## Suma fractal de ruido de valor, normalizada a [0, 1).
static func fbm(x: float, y: float, seed_value: int,
		octaves: int = 4) -> float:
	var total: float = 0.0
	var amplitude: float = 1.0
	var norm: float = 0.0
	var fx: float = x
	var fy: float = y
	for octave: int in range(octaves):
		total += amplitude * value_noise(fx, fy,
				(seed_value + octave * 0x9E3779B9) & MASK32)
		norm += amplitude
		amplitude *= 0.5
		fx *= 2.0
		fy *= 2.0
	return total / norm
