## Dreadnought prizes: each time the crew sinks a Dreadnought, Kestrel-9's yard offers
## three refits for every captain's ship, and the crew picks one to keep for the rest
## of the campaign. Each can be taken once. The offer is rolled from the world's rng
## when the Dreadnought dies, so every peer online sees the same three.
class_name SimPerks
extends RefCounted

const ALL := {
	"gunnery": {"name": "Fire control", "desc": "Every captain's guns hit 12% harder."},
	"plating": {"name": "Spaced armour", "desc": "Captains' ships take 12% less damage."},
	"thrusters": {"name": "Overdriven drives", "desc": "12% more thrust: faster off the mark, and a higher cruise speed."},
	"reactors": {"name": "Reactor tuning", "desc": "Reactors and the bridge make 20% more energy."},
	"salvage": {"name": "Salvage crews", "desc": "15% more scrap from every pickup."},
	"magnet": {"name": "Wide intakes", "desc": "Your intakes' mouths are half a cell wider: easier to catch scrap."},
}
const ORDER := ["gunnery", "plating", "thrusters", "reactors", "salvage", "magnet"]

const GUNNERY := 1.12
const PLATING := 0.88
const THRUST := 1.12
const GEN := 1.2
const SALVAGE := 1.15
## Wide intakes: px added to each side of an intake's mouth.
const MOUTH := 6.0


## A Dreadnought died: one more prize to pick. Rolls an offer unless one is waiting.
static func earn(world: SimWorld) -> void:
	world.perk_credits += 1
	if world.perk_offer.is_empty():
		offer(world)


## Rolls three perks the crew doesn't have yet (fewer if fewer are left).
static func offer(world: SimWorld) -> void:
	var left: Array = []
	for id in ORDER:
		if not (id in world.perks):
			left.append(id)
	var out: Array = []
	while out.size() < 3 and not left.is_empty():
		var i := world.rng.range_i(0, left.size() - 1)
		out.append(left[i])
		left.remove_at(i)
	world.perk_offer = out


## The "pick_perk" action: keeps one of the offer.
static func pick(world: SimWorld, id: String) -> bool:
	if not (id in world.perk_offer) or id in world.perks:
		return false
	world.perks.append(id)
	world.perk_offer = []
	world.perk_credits = maxi(world.perk_credits - 1, 0)
	# Another prize still owed (two kills before choosing): roll the next offer.
	if world.perk_credits > 0:
		offer(world)
	if world.perk_offer.is_empty():
		world.perk_credits = 0
	world.events.append({"t": "perk", "id": id})
	return true


static func has(world: SimWorld, id: String) -> bool:
	return id in world.perks


## Whether a ship gets the crew's perks: captains' own ships only.
static func applies(s: SimShip) -> bool:
	return s != null and s.kind == "player"


static func name_of(id: String) -> String:
	return str(ALL.get(id, {}).get("name", id))
