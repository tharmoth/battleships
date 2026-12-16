## Ship designs: a grid of parts. A design is a Dictionary of Vector2i -> part id.
## Grid y grows towards the back of the ship; the bow points to -y.
## Saved and sent over the network as an Array of [x, y, id].
class_name ShipDesign
extends RefCounted

## Linear drag: top speed = thrust / mass / DRAG. Bandits fly with it (assisted
## flight); for captains, who have no drag, the same figure is the cruise speed.
const DRAG := 1.5
## Turn rate = clamp(torque / mass * TURN_K, TURN_MIN, TURN_MAX) radians per second.
const TURN_K := 6.0
const TURN_MIN := 0.6
const TURN_MAX := 4.0
## Players build within this square around the bridge.
const HALF := 6
const MAX_CELLS := 64

const NEIGHBOURS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## As an array of [x, y, id], with a fourth element (quarter turns clockwise) for a
## gun whose mount is turned away from the bow.
static func to_array(cells: Dictionary, mounts := {}) -> Array:
	var out: Array = []
	for c in cells:
		var r := mount_of(cells, mounts, c)
		out.append([c.x, c.y, cells[c], r] if r != 0 else [c.x, c.y, cells[c]])
	return out


## The way a gun's mount faces: quarter turns clockwise from the bow (0 bow,
## 1 starboard, 2 stern, 3 port). Parts that can't turn face the bow.
static func mount_of(cells: Dictionary, mounts: Dictionary, c: Vector2i) -> int:
	if not cells.has(c) or not Parts.rotatable(str(cells[c])):
		return 0
	return posmod(int(mounts.get(c, 0)), 4)


## The turned mounts in an array (from to_array), by cell.
static func mounts_from_array(arr: Array) -> Dictionary:
	var out := {}
	for e in arr:
		if e is Array and e.size() >= 4 and Parts.rotatable(Parts.canon(str(e[2]))) and posmod(int(e[3]), 4) != 0:
			out[Vector2i(int(e[0]), int(e[1]))] = posmod(int(e[3]), 4)
	return out


## Only the mounts that still hold a turnable gun.
static func clean_mounts(cells: Dictionary, mounts: Dictionary) -> Dictionary:
	var out := {}
	for c in mounts:
		var r := mount_of(cells, mounts, c)
		if r != 0:
			out[c] = r
	return out


## A mount's facing seen in the mirror (port and starboard swap).
static func mirror_mount(r: int) -> int:
	return (4 - r) % 4 if r % 2 == 1 else r


## Unit vector a mount faces, for a ship whose bow points along `bow`.
static func mount_dir(bow: Vector2, r: int) -> Vector2:
	return VMath.rotate(bow, float(r) * PI * 0.5)


## A short text code for sharing a design: "BS1:" then rows of one letter per part
## ("." for empty), split by "/". Bow at the top, as in the shipyard.
static func to_code(cells: Dictionary, mounts := {}) -> String:
	if cells.is_empty():
		return ""
	# Turned gun mounts follow a ";": one digit per turnable gun, row by row.
	var turns := ""
	for c in _turnable_in_order(cells):
		turns += str(mount_of(cells, mounts, c))
	if turns.replace("0", "") == "":
		turns = ""
	var letter := {}
	for ch in EnemyDesigner.GLYPHS:
		letter[EnemyDesigner.GLYPHS[ch]] = ch
	var lo := Vector2i(999, 999)
	var hi := Vector2i(-999, -999)
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	var rows := PackedStringArray()
	for y in range(lo.y, hi.y + 1):
		var row := ""
		for x in range(lo.x, hi.x + 1):
			var id: String = cells.get(Vector2i(x, y), "")
			row += str(letter.get(id, ".")) if id != "" else "."
		rows.append(row)
	return "BS1:" + "/".join(rows) + ((";" + turns) if turns != "" else "")


static func _turnable_in_order(cells: Dictionary) -> Array:
	var out: Array = []
	for c in cells:
		if Parts.rotatable(str(cells[c])):
			out.append(c)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


## The turned mounts in a code from to_code.
static func mounts_from_code(code: String) -> Dictionary:
	var d := from_code(code)
	var parts := code.strip_edges().split(";")
	if d.is_empty() or parts.size() < 2:
		return {}
	var digits := parts[1].strip_edges()
	var out := {}
	var cs := _turnable_in_order(d)
	for i in mini(cs.size(), digits.length()):
		var r := posmod(digits.substr(i, 1).to_int(), 4)
		if r != 0:
			out[cs[i]] = r
	return out


## Reads a code from to_code. Returns an empty design if it isn't one.
static func from_code(code: String) -> Dictionary:
	code = code.strip_edges().split(";")[0]
	if not code.begins_with("BS1:"):
		return {}
	var rows := code.substr(4).split("/")
	if rows.size() > HALF * 2 + 3:
		return {}
	var d := EnemyDesigner.from_rows(Array(rows))
	if count(d, "bridge") != 1 or d.size() > 200:
		return {}
	return d


static func from_array(arr: Array) -> Dictionary:
	var out := {}
	for e in arr:
		if e is Array and e.size() >= 3 and Parts.DEFS.has(Parts.canon(str(e[2]))):
			out[Vector2i(int(e[0]), int(e[1]))] = Parts.canon(str(e[2]))
	return out


static func copy(cells: Dictionary) -> Dictionary:
	return cells.duplicate()


## The design every new captain starts with.
## The holds flank the intake (scrap has to reach them); the tank between the engines
## feeds both, and a thruster either side turns the ship.
static func starter() -> Dictionary:
	return from_array([
		[-1, -1, "cargo"], [0, -1, "intake"], [1, -1, "cargo"],
		[-2, 0, "rcs"], [-1, 0, "cannon"], [0, 0, "bridge"], [1, 0, "cannon"], [2, 0, "rcs"],
		[-1, 1, "engine"], [0, 1, "tank"], [1, 1, "engine"],
		[0, 2, "reactor"],
	])


## Intakes with nothing bolted across their front face (only those can take scrap in).
static func open_intakes(cells: Dictionary) -> int:
	var n := 0
	for c in cells:
		if cells[c] != "intake":
			continue
		# Scrap only goes in through the front face.
		if not cells.has(c + Vector2i(0, -1)):
			n += 1
	return n


## Whether two designs have the same parts in the same places.
static func same(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for c in a:
		if not b.has(c) or b[c] != a[c]:
			return false
	return true


static func cost(cells: Dictionary) -> int:
	var total := 0
	for c in cells:
		total += int(Parts.get_def(cells[c]).get("cost", 0))
	return total


static func count(cells: Dictionary, id: String) -> int:
	var n := 0
	for c in cells:
		if cells[c] == id:
			n += 1
	return n


static func find_bridge(cells: Dictionary) -> Variant:
	for c in cells:
		if cells[c] == "bridge":
			return c
	return null


## Corners count too once a ship is built: damaged hulls hang on by a weld.
const NEIGHBOURS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## Cells reachable from `start` through 4-neighbours (or 8 with `corners`).
static func connected(cells: Dictionary, start: Vector2i, corners := false) -> Dictionary:
	var seen := {start: true}
	var stack: Array[Vector2i] = [start]
	var dirs: Array = NEIGHBOURS8 if corners else NEIGHBOURS
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for n in dirs:
			var m: Vector2i = c + n
			if cells.has(m) and not seen.has(m):
				seen[m] = true
				stack.append(m)
	return seen


## Problems that stop a design from launching. Empty means it can fly.
## `unlocks` limits the parts allowed; pass null to allow every part.
static func errors(cells: Dictionary, unlocks = null, limit_size := true, max_cells := MAX_CELLS) -> Array[String]:
	var out: Array[String] = []
	var bridges := count(cells, "bridge")
	if bridges == 0:
		out.append("Needs a bridge.")
		return out
	if bridges > 1:
		out.append("Only one bridge allowed.")
	if limit_size and cells.size() > max_cells:
		out.append("Too many parts (max %d). A hull license allows more." % max_cells)
	var b: Vector2i = find_bridge(cells)
	if connected(cells, b).size() != cells.size():
		out.append("Every part must connect to the bridge.")
	if count(cells, "engine") == 0:
		out.append("Needs at least one engine.")
	elif fed_engines(cells).is_empty():
		out.append("No engine has fuel: link a Fuel Tank to an engine (touching it, or through Conduits).")
	if count(cells, "rcs") == 0:
		out.append("Needs Thrusters: only thrusters turn a ship. Fit a pair, out on the flanks.")
	for c in cells:
		if cells[c] == "engine" and cells.has(c + Vector2i(0, 1)):
			out.append("Engine exhaust blocked: leave the cell behind each engine empty.")
			break
	if unlocks != null:
		for c in cells:
			if not (cells[c] in unlocks):
				out.append("%s is not unlocked." % Parts.display_name(cells[c]))
				break
	return out


## Engines a Fuel Tank feeds (touching, or through tanks, engines and Conduits):
## only these fire.
static func fed_engines(cells: Dictionary) -> Dictionary:
	var out := {}
	var net := Adjacency.linked(cells, Adjacency.FUEL_NET, "tank")
	for c in net:
		if cells[c] == "engine":
			out[c] = true
	return out


## How hard a thruster at `c` turns the ship: more the farther it sits from the
## centre of mass `com` (grid units), from 0.6 right beside it up to double.
static func lever(c: Vector2i, com: Vector2) -> float:
	return clampf(0.6 + 0.4 * (Vector2(c) - com).length(), 0.6, 2.0)


## Engine cells whose exhaust is blocked (for the shipyard to highlight).
static func blocked_engines(cells: Dictionary) -> Array:
	var out: Array = []
	for c in cells:
		if cells[c] == "engine" and cells.has(c + Vector2i(0, 1)):
			out.append(c)
	return out


## Everything the shipyard shows and the simulation uses, worked out from the parts.
static func stats(cells: Dictionary) -> Dictionary:
	var s := {
		"mass": 0.0, "thrust": 0.0, "torque": 0.0, "gen": 0.0, "cap": 0.0, "shield": 0.0,
		"magnet": 0.0, "repair": 0.0, "engine_drain": 0.0, "upkeep": 0.0, "hp": 0.0,
		"weapons": 0, "dps": 0.0, "cost": 0, "cells": cells.size(), "sensor": 0.0, "track": 0.0, "drones": 0,
		"hold": 0, "intakes": 0, "strafe": 0.0, "fuel": 0.0, "burn": 0.0, "dry_thrust": 0.0,
		"unlinked_holds": 0, "unlinked_tanks": 0, "hold_all": 0, "thrust_all": 0.0, "unfed_engines": 0,
		"arms": [], "unlinked_arms": 0, "haul": 0,
	}
	var mods := Adjacency.mods(cells)
	s["mods"] = mods
	var holds := Adjacency.holds_linked(cells)
	var tanks := Adjacency.tanks_linked(cells)
	var fed := fed_engines(cells)
	var com := center_of_mass(cells)
	for c in cells:
		var d: Dictionary = Parts.get_def(cells[c])
		var m: Dictionary = mods.get(c, {})
		s.mass += float(d.get("mass", 1.0))
		# An engine with no tank feeding it is dead weight to a captain (raiders, who
		# don't count their fuel, fly on all of them: thrust_all).
		var push := float(d.get("thrust", 0.0)) * (1.0 + float(m.get("thrust", 0.0)))
		s.thrust_all += push
		if cells[c] == "engine" and not fed.has(c):
			s.unfed_engines += 1
		else:
			s.thrust += push
		s.torque += float(d.get("torque", 0.0)) * (lever(c, com) if d.get("lever", false) else 1.0)
		s.gen += float(d.get("gen", 0.0)) * (1.0 + float(m.get("gen", 0.0)))
		s.cap += float(d.get("cap", 0.0)) * (1.0 + float(m.get("cap", 0.0)))
		s.shield += float(d.get("shield", 0.0)) * (1.0 + float(m.get("shield", 0.0)))
		s.magnet += float(d.get("magnet", 0.0))
		# Holds and tanks only count when linked (Adjacency). What a hold already has
		# aboard stays put if its link is shot away (hold_all): it just can't take more.
		s.hold_all += int(d.get("hold", 0))
		if cells[c] == "cargo" and not holds.has(c):
			s.unlinked_holds += 1
		else:
			s.hold += int(d.get("hold", 0))
		if cells[c] == "arm":
			# An arm only feeds the intake when it is linked to it, like a hold. Each
			# is [cell, reach, swing speed]: Rangefinders lengthen it, Coolant speeds it.
			if holds.has(c):
				s.arms.append([c, SimWorld.ARM_REACH * (1.0 + float(m.get("range", 0.0))), SimWorld.ARM_SPEED * (1.0 + float(m.get("rate", 0.0)))])
			else:
				s.unlinked_arms += 1
		s.haul += int(d.get("haul", 0))
		if cells[c] == "tank" and not tanks.has(c):
			s.unlinked_tanks += 1
		else:
			s.fuel += float(d.get("fuel", 0.0))
		# Engines burn reaction mass; the bridge's jets are cold gas and run for ever.
		if cells[c] == "engine":
			s.burn += 1.0 if fed.has(c) else 0.0
		else:
			s.dry_thrust += float(d.get("thrust", 0.0))
		s.strafe += float(d.get("strafe", 0.0))
		if cells[c] == "intake":
			s.intakes += 1
		s.repair += float(d.get("repair", 0.0))
		s.sensor = minf(s.sensor + float(d.get("sensor", 0.0)), 3.0)
		s.track = minf(s.track + float(d.get("track", 0.0)), 1.2)
		s.drones = mini(s.drones + int(d.get("drones", 0)), 4)
		s.hp += float(d.get("hp", 10.0)) * (1.0 + float(m.get("hp", 0.0)))
		s.cost += int(d.get("cost", 0))
		if d.has("thrust"):
			s.engine_drain += float(d.get("drain", 0.0))
		elif d.has("drain"):
			s.upkeep += float(d.get("drain", 0.0))
		if d.has("weapon"):
			var w: Dictionary = Adjacency.boosted_weapon(d.weapon, m)
			s.weapons += 1
			var cd: float = w.get("cooldown", 1.0)
			s.upkeep += float(w.get("energy", 0.0)) / cd
			# A spread of pellets rarely all lands: count about half.
			var pellets := float(w.get("pellets", 1))
			# Flak pellets rarely all land; a railgun slug usually goes through two parts.
			var mult := pellets * 0.5 if pellets > 1.0 else 1.0
			if int(w.get("pierce", 0)) > 1:
				mult = 2.0
			s.dps += float(w.get("damage", 0.0)) * mult / cd
	s.top_speed = top_speed(s.thrust, s.mass)
	# Only thrusters turn a ship; gyros get more out of them.
	s.torque *= 1.0 + float(Parts.get_def("gyro").get("steer", 0.0)) * float(mini(count(cells, "gyro"), 3))
	s.turn = turn_rate(s.torque, s.mass)
	s.top_speed_all = top_speed(s.thrust_all, s.mass)
	return s


static func top_speed(thrust: float, mass: float) -> float:
	if mass <= 0.0:
		return 0.0
	return thrust / mass / DRAG


static func turn_rate(torque: float, mass: float) -> float:
	if torque <= 0.0:
		return 0.0
	if mass <= 0.0:
		return TURN_MAX
	return clampf(torque / mass * TURN_K, TURN_MIN, TURN_MAX)


## The centre of mass in grid units.
static func center_of_mass(cells: Dictionary) -> Vector2:
	var total := 0.0
	var acc := Vector2.ZERO
	for c in cells:
		var m: float = Parts.get_def(cells[c]).get("mass", 1.0)
		acc += Vector2(c) * m
		total += m
	if total <= 0.0:
		return Vector2.ZERO
	return acc / total


## Mirror x -> -x (the shipyard's symmetry tool and the enemy designer use it).
static func mirrored(c: Vector2i) -> Vector2i:
	return Vector2i(-c.x, c.y)
