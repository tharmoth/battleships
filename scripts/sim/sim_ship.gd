## One ship in the simulation: a grid of parts moving as a rigid body.
## Pure data plus geometry helpers; SimWorld does all the stepping.
class_name SimShip
extends RefCounted

const CELL := Parts.CELL

var id: int = 0
## 0 = players, 1 = enemies.
var team: int = 0
## "player", "raider", "hauler", "boss", "escort".
var kind: String = "raider"
## Player index for player ships, otherwise -1.
var owner: int = -1
var name: String = ""
## Enemy faction (see EnemyDesigner.FACTIONS); empty for players.
var faction: String = ""
## Which wanted ace this is (index into SimWorld.ACES), or -1.
var ace: int = -1
## Drones: the ship that launched this one. Mother ships: time until the next drone.
var mother: int = -1
var drone_wait: float = 0.0

var pos := Vector2.ZERO
var vel := Vector2.ZERO
## Heading as a unit vector (the bow points this way).
var f := Vector2(0, -1)
## How fast the heading changed last tick (for the view's engine glow and AI).
var turning: float = 0.0
## A captain's ship turns with momentum: how fast it is spinning now (rad/s, + clockwise).
var spin: float = 0.0

## Vector2i -> {id, hp, max, cd (weapon cooldown), aim (world unit vector)}
var cells: Dictionary = {}
## Centre of mass in grid units; local positions are measured from here.
var com := Vector2.ZERO
var radius: float = CELL
var stats: Dictionary = {}
## Weapons with boosts on them, by cell (the rest fire stock).
var _weapons: Dictionary = {}

var energy: float = 0.0
## Reaction mass left for the engines (captains only; others never run dry).
var fuel: float = 0.0
var shield: float = 0.0
## Seconds until the shield starts recharging after a hit.
var shield_wait: float = 0.0
## Seconds since this ship was last hit.
var calm: float = 0.0

## Control for this tick: set by the player's input or the AI.
var thrust: float = 0.0
var strafe: float = 0.0
## A captain's thrusters pushing along the bow (+) or back (-), as W and S do.
var fwd: float = 0.0
## What the thrusters did this tick, for the view: push (x across to starboard, y
## along the bow, each -1..1) and turn (-1..1, + clockwise).
var rcs := Vector2.ZERO
var rcs_turn: float = 0.0
var turn: float = 0.0
## When not zero, turn toward this heading instead of using `turn`.
var face := Vector2.ZERO
var aim := Vector2.ZERO
var fire: bool = false
var boost: bool = false
var target_id: int = -1
## Which way most of its fixed guns face (quarter turns from the bow): the AI and a
## captain's fire assist turn this side onto a target.
var main_mount: int = 0
## Rooms: no gate jumps before this tick (just out of one).
var gate_until: int = 0
## Manipulator arms at work: arm cell -> id of the chunk it holds.
var arm := {}
## Chunks this ship's haul drones are pushing in (pickup ids).
var haul_ids: Array = []
## The derelict this ship has in tow (players with an arm), or -1.
var tow: int = -1
## A hulk just cut loose: don't latch it again until we've pulled away.
var tow_ignore: int = -1
## True while the engines are firing (the view draws flames).
var burning: bool = false

## Scrap carried home (players) or dropped on death (enemies carry some as loot).
var scrap: int = 0
## Parts cut from wrecks riding in the hold (part ids), sold to the yard's store on docking.
var salvage: Array = []
## The cutting torch is held on (captains).
var cutting: bool = false
## What the torch is working on: {ship, cell, t, total}, or empty.
var cut: Dictionary = {}
## Part id this ship drops as a blueprint when destroyed, or "".
var blueprint: String = ""
## Which of its sector's crew this ship is (SimWorld.crews): -1 for anything else.
var slot: int = -1
## Structure changed this tick: check what is still attached to the bridge.
var dirty: bool = false
var alive: bool = true
## Last ship that hurt us (for kill credit and AI retaliation).
var last_hit_by: int = -1
## The kind of the last hit it took ("ram", "cannon", ...).
var last_hit_kind := ""

## AI memory.
var ai: Dictionary = {}
## Thrust multiplier: hired mercs get a tuned drive so they can keep up with their captain.
var drive := 1.0
## Sector that spawned this ship (enemies), for cleanup.
var sector := Vector2i.ZERO
var home := Vector2.ZERO
var tier: float = 0.0


func setup(design: Dictionary, at: Vector2, heading: Vector2, mounts := {}) -> void:
	cells.clear()
	# Bulkheads and interlocking plates: tougher parts from the start.
	var m := Adjacency.mods(design)
	for c in design:
		var d: Dictionary = Parts.get_def(design[c])
		var hp: float = float(d.get("hp", 10)) * (1.0 + float(m.get(c, {}).get("hp", 0.0)))
		var rot := ShipDesign.mount_of(design, mounts, c)
		cells[c] = {"id": design[c], "hp": hp, "max": hp, "cd": 0.0, "aim": ShipDesign.mount_dir(heading.normalized(), rot), "rot": rot}
	com = ShipDesign.center_of_mass(design)
	pos = at
	f = heading.normalized()
	recompute()
	energy = stats.cap
	shield = stats.shield
	fuel = float(stats.get("fuel", 0.0))


## The turned gun mounts (cell -> quarter turns clockwise from the bow).
func mounts() -> Dictionary:
	var out := {}
	for c in cells:
		if int(cells[c].get("rot", 0)) != 0:
			out[c] = int(cells[c].rot)
	return out


## The way a cell's gun mount faces in the world now.
func mount_dir(c: Vector2i) -> Vector2:
	return ShipDesign.mount_dir(f, int(cells[c].get("rot", 0)) if cells.has(c) else 0)


## The current design (part ids only).
func design() -> Dictionary:
	var out := {}
	for c in cells:
		out[c] = cells[c].id
	return out


## Recomputes stats after parts are lost. Keeps the cells where they are in the world.
func recompute() -> void:
	var d := design()
	stats = ShipDesign.stats(d)
	# Boosted guns: lose the booster and the gun goes back to stock.
	_weapons.clear()
	var m := Adjacency.mods(d)
	for c in m:
		if Parts.is_weapon(d[c]):
			_weapons[c] = Adjacency.boosted_weapon(Parts.weapon(d[c]), m[c])
	# The main battery: the way most fixed guns face (the bow, on a tie).
	var votes := [0, 0, 0, 0]
	for c in cells:
		if Parts.rotatable(str(cells[c].id)):
			votes[int(cells[c].get("rot", 0))] += 1
	main_mount = 0
	for r in 4:
		if votes[r] > votes[main_mount]:
			main_mount = r
	var new_com := ShipDesign.center_of_mass(d)
	if new_com != com:
		pos = VMath.to_world(pos, f, (new_com - com) * CELL)
		com = new_com
	var r := 0.0
	for c in cells:
		r = maxf(r, (Vector2(c) - com).length())
	radius = (r + 0.75) * CELL
	energy = minf(energy, stats.cap)
	shield = minf(shield, stats.shield)
	fuel = minf(fuel, float(stats.get("fuel", 0.0)))


## A cell's weapon block, with its neighbours' boosts (empty if it isn't a weapon).
func weapon(c: Vector2i) -> Dictionary:
	var w: Dictionary = _weapons.get(c, {})
	if not w.is_empty():
		return w
	return Parts.weapon(cells[c].id) if cells.has(c) else {}


func has_bridge() -> bool:
	for c in cells:
		if cells[c].id == "bridge":
			return true
	return false


func bridge_cell() -> Variant:
	for c in cells:
		if cells[c].id == "bridge":
			return c
	return null


## Ship-local position of a cell, in world units, centred on the centre of mass.
func cell_local(c: Vector2i) -> Vector2:
	return (Vector2(c) - com) * CELL


func cell_world(c: Vector2i) -> Vector2:
	return VMath.to_world(pos, f, cell_local(c))


## The grid cell under a world point (it may be empty).
func cell_at(world: Vector2) -> Vector2i:
	var l := VMath.to_local(pos, f, world) / CELL + com
	return Vector2i(int(floor(l.x + 0.5)), int(floor(l.y + 0.5)))


func turn_rate() -> float:
	return float(stats.get("turn", 1.0))


func value() -> int:
	return int(stats.get("cost", 0))


func hp_fraction() -> float:
	var hp := 0.0
	var mx := 0.0
	for c in cells:
		hp += float(cells[c].hp)
		mx += float(cells[c].max)
	return hp / maxf(mx, 1.0)


func clear_controls() -> void:
	thrust = 0.0
	strafe = 0.0
	fwd = 0.0
	turn = 0.0
	face = Vector2.ZERO
	fire = false
	boost = false
	cutting = false
