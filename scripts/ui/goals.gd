## The first-campaign objectives shown under the status panel. Each step checks the
## world, so a veteran (or a co-op guest joining a grown campaign) skips ahead.
class_name Goals
extends RefCounted

const STEPS := [
	"Fly out past the station ring",
	"Shoot an enemy or an asteroid apart, then fly over the scrap",
	"Fly home and press E inside the ring to bank your scrap",
	"Spend scrap in the shipyard: add parts, then launch",
	"Find a blueprint (cyan ?): ships beyond 1.7 km carry them",
	"Grow your ship, then hunt the Dreadnought (???) about 9 km out",
]

var step: int = 0


## Advances past every finished step; returns true if any finished just now.
func update(w: SimWorld, me: int) -> bool:
	var before := step
	while step < STEPS.size() and _done(step, w, me):
		step += 1
	return step != before


func text() -> String:
	return STEPS[step] if step < STEPS.size() else ""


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
			return w.boss_defeated
	return true
