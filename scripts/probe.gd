class_name Probe
## Frame-check timing (--frame-check, tools/frame_check.py). Sections add their
## microseconds here while it is on; off, each call is one branch. It only reads the
## clock, so the simulation stays deterministic with it on.

static var on := false
static var acc := {}


## The clock to pass back to add() (0 while off).
static func t() -> int:
	return Time.get_ticks_usec() if on else 0


static func add(key: String, since: int) -> void:
	if on:
		acc[key] = int(acc.get(key, 0)) + Time.get_ticks_usec() - since


static func take() -> Dictionary:
	var out := acc
	acc = {}
	return out
