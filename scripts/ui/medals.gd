## Commendations: milestones read straight off a saved campaign profile (see
## SimWorld.profile()). Nothing is stored for them; a profile earns what it earns.
class_name Medals
extends RefCounted

## [name, what it takes, test over the profile]
static func all(p: Dictionary) -> Array:
	var t := SimWorld._dict(p, "totals")
	var aces := SimWorld._arr(p, "aces_dead")
	var unlocks := SimWorld._arr(p, "unlocks")
	var kills := int(t.get("kills", 0))
	var scrap := int(t.get("scrap", 0))
	var deep := float(t.get("deepest", 0)) / 1000.0
	var tows := int(t.get("tows", 0))
	var jobs := int(p.get("contracts_done", 0))
	var bl := int(p.get("boss_level", 0))
	return [
		["First Blood", "Destroy a ship", kills >= 1],
		["Gunner", "Destroy 25 ships", kills >= 25],
		["Butcher's Bill", "Destroy 100 ships", kills >= 100],
		["Prospector", "Pick up 1,000 scrap", scrap >= 1000],
		["Belt Baron", "Pick up 10,000 scrap", scrap >= 10000],
		["Heavy Hold", "Dock with 400 scrap at once", int(t.get("best_haul", 0)) >= 400],
		["Long Haul", "Fly 5 km from home", deep >= 5.0],
		["Black Water", "Fly 12 km from home", deep >= 12.0],
		["Gate Runner", "Reach a room three gates out", int(t.get("deepest_ring", 0)) >= 3],
		["Edge of the Chart", "Reach a room six gates out", int(t.get("deepest_ring", 0)) >= 6],
		["Sweeper", "Clear every hostile out of 5 rooms", int(t.get("rooms_cleared", 0)) >= 5],
		["Battering Ram", "Finish a ship off by ramming it", int(t.get("rams", 0)) >= 1],
		["Tug Pilot", "Tow a derelict home", tows >= 1],
		["Salvage King", "Tow 10 derelicts home", tows >= 10],
		["Contractor", "Finish 10 station jobs", jobs >= 10],
		["Station Guard", "Drive off a raid on Kestrel-9", int(t.get("raids", 0)) >= 1],
		["Lightning Rod", "Destroy 5 ships inside an ion storm", int(t.get("storm_kills", 0)) >= 5],
		["Wing Commander", "Hire 5 wingmen", int(t.get("wings", 0)) >= 5],
		["Bounty Hunter", "Claim an ace's bounty", aces.size() >= 1],
		["Most Wanted", "Collect every ace", aces.size() >= SimWorld.ACES.size()],
		["Siegebreaker", "Raze a raider outpost", SimWorld._arr(p, "forts_dead").size() >= 1],
		["Dreadnought Killer", "Sink the Dreadnought", bl >= 1],
		["Wrecking Crew", "Sink three dreadnoughts", bl >= 3],
		["Shipwright", "Know every part", unlocks.size() >= Parts.ORDER.size()],
	]


## Names of the commendations a profile has earned.
static func earned(p: Dictionary) -> Array:
	var out: Array = []
	for m in all(p):
		if m[2]:
			out.append(m[0])
	return out
