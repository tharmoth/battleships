## Seeded random numbers for the simulation: xorshift32, integers only, so the
## same seed gives the same numbers on every platform (desktop and web alike).
## The view may use Godot's own randomness; the simulation never does.
class_name SimRng
extends RefCounted

const MASK := 0xFFFFFFFF

var state: int = 1


func _init(seed_value: int = 1) -> void:
	reseed(seed_value)


## Starts the sequence from a seed; a zero seed is replaced, since xorshift sticks at 0.
func reseed(seed_value: int) -> void:
	state = SimRng.mix(seed_value) & MASK
	if state == 0:
		state = 0x9E3779B9


## The next 32-bit unsigned integer.
func next_u32() -> int:
	var x := state
	x ^= (x << 13) & MASK
	x ^= x >> 17
	x ^= (x << 5) & MASK
	state = x & MASK
	return state


## A float in [0, 1).
func rand_float() -> float:
	return float(next_u32()) / 4294967296.0


## A float in [lo, hi).
func range_f(lo: float, hi: float) -> float:
	return lo + (hi - lo) * rand_float()


## An integer in [lo, hi], both ends included.
func range_i(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	return lo + int(next_u32() % (hi - lo + 1))


## True with probability p.
func chance(p: float) -> bool:
	return rand_float() < p


## One element of a non-empty array.
func pick(arr: Array):
	return arr[range_i(0, arr.size() - 1)]


## (a * b) mod 2^32 for 32-bit a and b, without ever passing 2^63 (no overflow).
static func mul32(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	var lo := a * (b & 0xFFFF)
	var hi := ((a * (b >> 16)) & 0xFFFF) << 16
	return (lo + hi) & MASK


## Mixes an integer into a well-spread 32-bit value (a finaliser from MurmurHash3).
static func mix(v: int) -> int:
	var h := (v ^ (v >> 32)) & MASK
	h ^= h >> 16
	h = mul32(h, 0x85EBCA6B)
	h ^= h >> 13
	h = mul32(h, 0xC2B2AE35)
	h ^= h >> 16
	return h


## A seed for a place in the world, from the world seed and two coordinates.
static func hash3(a: int, b: int, c: int) -> int:
	var h := mix(a)
	h = mix(h ^ mul32(b, 73856093))
	h = mix(h ^ mul32(c, 19349663))
	return h
