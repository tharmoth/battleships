## The part catalogue: every part a ship can be built from, as data.
## The simulation, the shipyard and the enemy designer all read this one table.
##
## Fields (all optional except name/cost/mass/hp):
##   cost      scrap to build it; destroyed parts drop a share of it
##   mass      slows acceleration and turning
##   hp        health of the cell
##   gen       energy generated per second
##   cap       energy storage
##   thrust    forward force (engines)
##   strafe    sideways force (manoeuvring thrusters)
##   torque    turning force
##   lever     torque grows with the part's distance from the centre of mass (thrusters)
##   steer     share more torque the thrusters give (gyros, up to three)
##   drain     energy per second while thrusting (engines) or working (repair, shield regen)
##   weapon    a weapon block (see WEAPON fields below)
##   shield    shield capacity added to the ship's bubble
##   magnet    lets the ship tow derelicts, and pulls blueprints in from farther off
##   arm       a manipulator arm: grabs nearby chunks and feeds the intake (see SimWorld)
##   haul      haul drones the part sends out to push chunks to the intake
##   hold      scrap the part can carry (cargo holds)
##   fuel      reaction mass the part holds (engines only fire when a tank feeds them)
##   repair    hit points repaired per second to nearby parts
##   armor     kinetic damage is multiplied by (1 - armor), lasers and blasts by (1 - armor/2)
##   explode   [radius, damage] when destroyed
##   sensor    longer radar and a wider view (antennas)
##   track     faster turret turning (trackers)
##   drones    escort drones the part keeps in the air (drone bays)
##   start     unlocked at the start of a campaign (others are blueprints found on enemies)
##   boost     bonuses this part gives the parts touching it (see Adjacency): dmg, range,
##             rate, turn, energy, hp, thrust, gen, cap, shield (shares: 0.3 = +30%)
##   boosts    which neighbours take the boost: weapon, engine, power, any
##
## WEAPON fields: kind (cannon, laser, missile, rocket, pdc, flak, rail), cooldown (s), damage,
##   speed (shot speed), ttl (s), spread (rad), energy (per shot), range, turn (turret rad/s),
##   splash (radius), auto (fires on its own at nearby threats), pierce (parts a shot passes through),
##   drift (rad/s a round wanders in flight), falloff (share of damage lost by the end of its flight),
##   homing (rad/s a rocket steers toward the locked target), reach (where it still hits
##   hard: raiders close to this rather than its full range), arc (degrees either side of
##   the way the mount faces that the gun can swing to fire; 180 = all round).
class_name Parts
extends RefCounted

## World units per grid cell.
const CELL := 24.0

const DEFS := {
	"bridge": {
		"name": "Bridge", "cost": 0, "mass": 3.0, "hp": 100, "armor": 0.4, "gen": 4.0, "cap": 30.0, "thrust": 900.0, "torque": 2.0,
		"color": Color(0.35, 0.85, 1.0), "start": true,
		"desc": "Command, light armour and weak cold-gas jets: enough to limp home on when the fuel is gone, and to turn the ship, slowly, if every thruster is shot away. Exactly one per ship. Lose it and the ship is lost: bury it deep.",
	},
	"hull": {
		"name": "Hull", "cost": 5, "mass": 1.2, "hp": 22,
		"color": Color(0.55, 0.62, 0.72), "start": true,
		"desc": "Cheap structure. Spreads parts out and soaks hits.",
	},
	"armor": {
		"name": "Armor", "cost": 12, "mass": 3.5, "hp": 60, "armor": 0.5,
		"color": Color(0.75, 0.68, 0.5), "start": false,
		"desc": "Heavy plating. Halves cannon and flak damage; lasers and blasts cut through better.",
	},
	"engine": {
		"name": "Engine", "cost": 14, "mass": 2.0, "hp": 18, "thrust": 5200.0, "drain": 1.2,
		"color": Color(1.0, 0.55, 0.2), "start": true,
		"desc": "Main drive: pushes along the bow. Only fires when a Fuel Tank feeds it (touching it, or through other tanks, engines or Conduits). It doesn't turn the ship: thrusters do.",
	},
	"gyro": {
		"name": "Gyro", "cost": 10, "mass": 1.0, "hp": 14, "steer": 0.3,
		"color": Color(0.6, 0.9, 0.5), "start": false,
		"desc": "A gyro-stabilised attitude computer: it fires your thrusters to catch the spin when you let go of a turn, and gets 30% more turn out of them (up to three). It can't turn a ship with no thrusters.",
	},
	"rcs": {
		"name": "Thrusters", "cost": 12, "mass": 0.8, "hp": 22, "armor": 0.2, "torque": 4.0, "lever": true, "strafe": 2700.0,
		"color": Color(0.75, 0.85, 1.0), "start": true,
		"desc": "Manoeuvring thrusters, the only thing that turns a ship: harder the farther from its middle they sit. They also push it every way (W/S/A/D in the ΔV layout); the main engines only push ahead. No fuel line needed: turning is free, pushing draws on the ship's reaction mass. They don't stop a spin by themselves; a gyro does.",
	},
	"reactor": {
		"name": "Reactor", "cost": 24, "mass": 3.0, "hp": 30, "gen": 9.0, "explode": [50.0, 16.0],
		"color": Color(0.4, 1.0, 0.6), "start": true,
		"desc": "Generates energy for guns and engines. Explodes when destroyed.",
	},
	"battery": {
		"name": "Battery", "cost": 14, "mass": 1.5, "hp": 16, "cap": 60.0,
		"color": Color(0.95, 0.9, 0.3), "start": true,
		"desc": "Stores energy so weapons can fire in bursts.",
	},
	"cannon": {
		"name": "Cannon", "cost": 16, "mass": 2.0, "hp": 18,
		"weapon": {"kind": "cannon", "arc": 40, "cooldown": 0.24, "damage": 5.0, "speed": 1500.0, "ttl": 0.95,
			"spread": 0.012, "energy": 1.1, "range": 1150.0, "reach": 650.0, "turn": 6.0, "drift": 0.3, "falloff": 0.5},
		"color": Color(0.95, 0.75, 0.35), "start": true,
		"desc": "A rapid autocannon firing fast tracer rounds: tight and hard-hitting inside 650, wandering and weaker out to 1150. Knocks down rockets and missiles too.",
	},
	"laser": {
		"name": "Laser", "cost": 32, "mass": 2.0, "hp": 14,
		"weapon": {"kind": "laser", "arc": 30, "cooldown": 1.1, "damage": 19.0, "energy": 7.0, "range": 850.0, "turn": 3.5},
		"color": Color(1.0, 0.3, 0.45), "start": false,
		"desc": "Instant beam with long reach. Cuts through armor.",
	},
	"rocket": {
		"name": "Rocket Pod", "cost": 22, "mass": 2.2, "hp": 16,
		"weapon": {"kind": "rocket", "arc": 75, "cooldown": 1.5, "damage": 22.0, "speed": 950.0, "ttl": 1.7, "launch": 0.3, "accel": 620.0,
			"spread": 0.02, "energy": 3.0, "range": 1150.0, "turn": 4.0, "splash": 26.0, "homing": 1.8},
		"color": Color(1.0, 0.6, 0.35), "start": false,
		"desc": "Hard-hitting rockets with a small blast: they kick out slowly, then light their motors and burn hard. They lock onto the enemy nearest your cursor and curve after it, more lazily than missiles. Point defence can shoot them down.",
	},
	"missile": {
		"name": "Missile Rack", "cost": 38, "mass": 2.8, "hp": 16,
		"weapon": {"kind": "missile", "arc": 180, "cooldown": 2.1, "damage": 16.0, "speed": 560.0, "ttl": 3.2,
			"energy": 4.0, "range": 1200.0, "turn": 3.0, "splash": 38.0},
		"color": Color(0.9, 0.45, 1.0), "start": false,
		"desc": "Homing missiles with splash damage. Point defence can shoot them down.",
	},
	"flak": {
		"name": "Flak", "cost": 26, "mass": 2.6, "hp": 20,
		"weapon": {"kind": "flak", "arc": 60, "cooldown": 0.9, "damage": 4.0, "speed": 950.0, "ttl": 0.48,
			"spread": 0.2, "energy": 3.0, "range": 440.0, "turn": 4.0, "pellets": 5, "falloff": 0.4},
		"color": Color(1.0, 0.85, 0.55), "start": false,
		"desc": "A short-range shotgun burst. Shreds hulls up close.",
	},
	"railgun": {
		"name": "Railgun", "cost": 48, "mass": 3.2, "hp": 18,
		"weapon": {"kind": "rail", "arc": 6, "cooldown": 1.8, "damage": 30.0, "speed": 5200.0, "ttl": 0.36,
			"spread": 0.003, "energy": 10.0, "range": 1750.0, "turn": 1.6, "pierce": 3, "recoil": 600.0},
		"color": Color(0.55, 0.85, 1.0), "start": false,
		"desc": "A magnetic slug at 5 km/s that punches through up to three parts in a line, and kicks the ship back when it fires. Longest reach of any gun, but slow to turn and hungry for energy.",
	},
	"pdc": {
		"name": "Point Defence", "cost": 24, "mass": 1.4, "hp": 12,
		"weapon": {"kind": "pdc", "arc": 180, "cooldown": 0.09, "damage": 1.5, "speed": 1600.0, "ttl": 0.27,
			"spread": 0.04, "energy": 0.25, "range": 420.0, "turn": 9.0, "auto": true},
		"color": Color(0.5, 1.0, 1.0), "start": false,
		"desc": "Fires on its own at missiles, then at nearby ships.",
	},
	"shield": {
		"name": "Shield", "cost": 42, "mass": 2.5, "hp": 16, "shield": 45.0, "drain": 3.0,
		"color": Color(0.35, 0.6, 1.0), "start": false,
		"desc": "Adds to a bubble that absorbs shots. Recharges after a pause.",
	},
	"arm": {
		"name": "Manipulator Arm", "cost": 24, "mass": 1.6, "hp": 14, "magnet": 170.0, "arm": 1,
		"color": Color(0.3, 0.95, 0.8), "start": true,
		"desc": "Reaches out for loose chunks (scrap, ice, cut parts) near it, takes up their drift and feeds them into your intake, one at a time. It has to be linked to the intake like a hold: touching it, a hold or a Conduit. Also tows derelicts: fly close to latch on, dock to sell the hulk.",
	},
	"haul": {
		"name": "Haul Drones", "cost": 55, "mass": 2.2, "hp": 14, "haul": 2,
		"color": Color(0.95, 0.85, 0.35), "start": false,
		"desc": "Two small drones fly out to chunks up to 450 m away and push them to the mouth of your intake at a speed it can take. They can't fetch through rock.",
	},
	"repair": {
		"name": "Repair Bay", "cost": 40, "mass": 2.4, "hp": 16, "repair": 4.0, "drain": 2.0,
		"color": Color(0.4, 1.0, 0.4), "start": false,
		"desc": "Slowly repairs parts during a sortie, all the way back. Without one the crew only patches parts to 60%.",
	},
	"drone_bay": {
		"name": "Drone Bay", "cost": 45, "mass": 3.0, "hp": 20, "drones": 1,
		"color": Color(0.5, 0.95, 0.7), "start": false,
		"desc": "Launches an escort drone that guards you and attacks enemies nearby. A lost drone is rebuilt after a few seconds. Up to four.",
	},
	"antenna": {
		"name": "Antenna", "cost": 15, "mass": 0.8, "hp": 8, "sensor": 1.0,
		"color": Color(0.7, 0.85, 1.0), "start": false,
		"desc": "Sensors: each one (up to three) lets you zoom out farther and stretches your radar.",
	},
	"tracker": {
		"name": "Tracker", "cost": 18, "mass": 0.8, "hp": 10, "track": 0.4,
		"color": Color(1.0, 0.95, 0.5), "start": false,
		"desc": "Fire control: every turret on the ship turns 40% faster (up to three trackers).",
	},
	"prow": {
		"name": "Ram Prow", "cost": 20, "mass": 2.5, "hp": 70, "armor": 0.4, "ram": true,
		"color": Color(0.8, 0.72, 0.6), "start": false,
		"desc": "A wedge of hardened steel for ramming. Hit something with it and it deals four times the damage, takes a quarter, and bites at lower speeds. Shrugs off rocks too. Put it at the bow.",
	},
	"plate": {
		"name": "Heavy Plate", "cost": 30, "mass": 7.0, "hp": 120, "armor": 0.7,
		"color": Color(0.85, 0.6, 0.45), "start": false,
		"desc": "Capital-ship armour: twice the hit points of Armor and blunts most of a cannon round. Very heavy. Found deep.",
	},
	"fusion": {
		"name": "Fusion Core", "cost": 70, "mass": 5.5, "hp": 45, "gen": 24.0, "cap": 30.0, "explode": [80.0, 30.0],
		"color": Color(0.6, 1.0, 0.95), "start": false,
		"desc": "Makes as much energy as nearly three reactors. Goes up with a much bigger bang. Found deep.",
	},
	"ion": {
		"name": "Ion Cannon", "cost": 30, "mass": 2.2, "hp": 16,
		"weapon": {"kind": "ion", "arc": 35, "cooldown": 0.7, "damage": 7.0, "speed": 1400.0, "ttl": 0.72,
			"spread": 0.015, "energy": 3.5, "range": 1000.0, "turn": 4.0},
		"color": Color(0.45, 0.75, 1.0), "start": false,
		"desc": "Charged bolts that tear through shields (four times the damage) and drain the target's energy. Weak against bare hull.",
	},
	"mine": {
		"name": "Mine", "cost": 0, "mass": 1.0, "hp": 12, "explode": [85.0, 40.0],
		"color": Color(1.0, 0.3, 0.25), "start": false, "hidden": true,
		"desc": "A proximity mine. Shoot it from a distance; point defence picks them off.",
	},
	"cargo": {
		"name": "Cargo Hold", "cost": 8, "mass": 2.0, "hp": 26, "hold": 30,
		"color": Color(0.6, 0.5, 0.35), "start": true,
		"desc": "Holds 30 scrap, if it is linked to an Intake: touching it, or through other holds or Conduits. An unlinked hold carries nothing. Lose one in a fight and what doesn't fit spills out.",
	},
	"tank": {
		"name": "Fuel Tank", "cost": 6, "mass": 1.5, "hp": 16, "fuel": 240.0, "explode": [60.0, 22.0],
		"color": Color(0.55, 0.8, 0.75), "start": true,
		"desc": "Reaction mass: Δv. Engines only fire when a tank feeds them, and a tank only counts when it is linked to an Engine (touching it, or through other tanks or Conduits). Engines spend it for every m/s they add or take away, and a heavy ship spends more. Shot through, it goes up.",
	},
	"conduit": {
		"name": "Conduit", "cost": 3, "mass": 0.4, "hp": 8,
		"color": Color(0.7, 0.72, 0.6), "start": true,
		"desc": "Pipes and conveyors. Links Cargo Holds to an Intake and Fuel Tanks to an Engine across the ship, so they needn't touch.",
	},
	"bulkhead": {
		"name": "Bulkhead", "cost": 14, "mass": 2.4, "hp": 40, "armor": 0.2,
		"boost": {"hp": 0.35}, "boosts": "any",
		"color": Color(0.7, 0.66, 0.58), "start": false,
		"desc": "A braced frame: every part touching it gets 35% more hit points.",
	},
	"rangefinder": {
		"name": "Rangefinder", "cost": 22, "mass": 0.8, "hp": 10,
		"boost": {"range": 0.3, "turn": 0.25}, "boosts": "weapon",
		"color": Color(0.55, 0.9, 1.0), "start": false,
		"desc": "Fire control for the guns beside it: 30% more range and 25% faster turrets for every weapon it touches.",
	},
	"coolant": {
		"name": "Coolant Loop", "cost": 24, "mass": 1.2, "hp": 12,
		"boost": {"rate": 0.25}, "boosts": "weapon",
		"color": Color(0.45, 0.75, 1.0), "start": false,
		"desc": "Cold lines wrapped round the guns beside it: every weapon it touches fires 25% faster.",
	},
	"overcharger": {
		"name": "Overcharger", "cost": 34, "mass": 1.4, "hp": 12, "explode": [34.0, 10.0],
		"boost": {"dmg": 0.35, "energy": 0.5}, "boosts": "weapon",
		"color": Color(1.0, 0.45, 0.3), "start": false,
		"desc": "Dumps extra power into the guns beside it: 35% more damage, but each shot costs half as much energy again. Shorts out with a bang when hit.",
	},
	"coupling": {
		"name": "Power Coupling", "cost": 20, "mass": 1.0, "hp": 12,
		"boost": {"energy": -0.35, "shield": 0.3, "cap": 0.3}, "boosts": "power",
		"color": Color(0.95, 0.9, 0.45), "start": false,
		"desc": "Short, fat power lines: weapons touching it use 35% less energy a shot, shields and batteries touching it hold 30% more.",
	},
	"injector": {
		"name": "Fuel Injector", "cost": 18, "mass": 1.0, "hp": 12,
		"boost": {"thrust": 0.25}, "boosts": "engine",
		"color": Color(1.0, 0.7, 0.35), "start": false,
		"desc": "Feeds the engines beside it harder: 25% more thrust each (the reaction mass per m/s is the same).",
	},
	"intake": {
		"name": "Intake", "cost": 10, "mass": 1.0, "hp": 14,
		"color": Color(0.95, 0.8, 0.3), "start": true,
		"desc": "The only way scrap gets aboard, through its front face only: keep the cell ahead of it empty. Nothing pulls chunks in; match their drift and fly the mouth onto them. Anything that hits the face too fast still goes in but dents the intake. Scrap that hits anywhere else bounces off the hull.",
	},
}

## The order parts appear in the shipyard palette.
const ORDER := ["bridge", "hull", "armor", "engine", "rcs", "gyro", "reactor", "battery", "intake", "cargo", "tank", "conduit",
	"cannon", "flak", "laser", "rocket", "ion", "missile", "railgun", "pdc", "shield", "arm", "haul", "repair",
	"drone_bay", "antenna", "tracker", "bulkhead", "rangefinder", "coolant", "overcharger", "coupling", "injector",
	"plate", "prow", "fusion"]

## Parts unlocked at the start of a new campaign.
static func starting_unlocks() -> Array:
	var out: Array = []
	for id in ORDER:
		if DEFS[id].get("start", false):
			out.append(id)
	return out


## Parts renamed since older saves and share codes were written: old id -> new id.
const RENAMED := {"tractor": "arm"}


## A part id as it is now (an old save's "tractor" is an "arm").
static func canon(id: String) -> String:
	return RENAMED.get(id, id)


static func get_def(id: String) -> Dictionary:
	return DEFS.get(id, DEFS["hull"])


## Guns on a fixed mount (less than all round): they can be turned when fitted.
static func rotatable(id: String) -> bool:
	return float(weapon(id).get("arc", 180)) < 180.0


static func weapon(id: String) -> Dictionary:
	return DEFS.get(id, {}).get("weapon", {})


static func is_weapon(id: String) -> bool:
	return DEFS.get(id, {}).has("weapon")


static func display_name(id: String) -> String:
	return get_def(id).get("name", id)
