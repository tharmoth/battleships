## The first-campaign objectives shown under the status panel. Each step checks the
## world, so a veteran (or a co-op guest joining a grown campaign) skips ahead.
class_name Goals
extends RefCounted

const STEPS := [
	"Leave station space: fly about 1 km out, past the faint outer circle",
	"Shoot an asteroid apart and get a chunk into your intake (the striped ring at the bow): point at it, press {lock} to lock, hold W",
	"Fly home and press {dock} inside the dashed docking ring to bank your scrap",
	"Spend scrap in the shipyard: a gun, or a cargo hold to carry more, then launch",
	"Hunt bandits: one pays like a whole rock field, and some carry blueprints (cyan ?)",
	"Grow your ship, then hunt the Dreadnought (???) about 9 km out",
]

var step: int = 0


## Advances past every finished step; returns true if any finished just now.
func update(w: SimWorld, me: int) -> bool:
	if w.arena:
		return false
	var before := step
	while step < STEPS.size() and _done(step, w, me):
		step += 1
	return step != before


## The current goal. Once the list is done, the world (if given) supplies the next hunt.
func text(w: SimWorld = null) -> String:
	if w != null and w.arena:
		return SimArena.goal_text(w)
	if step < STEPS.size():
		return (STEPS[step] as String).format({"lock": Keys.of("helm_lock"), "dock": Keys.of("dock")})
	if w == null:
		return ""
	if w.boss_defeated and w.boss_return >= 0:
		var secs := maxi(int((w.boss_return - w.tick) / SimWorld.TICK_RATE), 0)
		return "A bigger Dreadnought is coming: %d:%02d. Refit while you can." % [secs / 60, secs % 60]
	if not w.boss_defeated:
		return "Hunt the %s (???), %.0f km out" % [SimWorld.boss_name(w.boss_level), w.boss_pos.length() / 1000.0]
	return ""


func _done(i: int, w: SimWorld, me: int) -> bool:
	var pl: Dictionary = w.players[me]
	var s := w.player_ship(me)
	var upgraded := ShipDesign.cost(pl.design) > ShipDesign.cost(ShipDesign.starter())
	match i:
		0:
			return (s != null and s.pos.length() > SimWorld.SAFE_RADIUS) or w.totals.scrap > 0
		1:
			return (s != null and s.scrap > 0) or w.bank > 0 or upgraded
		2:
			return w.bank > 0 or upgraded
		3:
			return upgraded
		4:
			return w.unlocks.size() > Parts.starting_unlocks().size()
		5:
			return w.boss_defeated or w.boss_level > 0
	return true
