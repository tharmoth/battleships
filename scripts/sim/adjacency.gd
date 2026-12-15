## Where a part sits matters. Worked out from a design (a Dictionary of
## Vector2i -> part id), used by the stats, the simulation and the shipyard.
##
## Networks:
##   cargo  a Cargo Hold only holds scrap if it is linked to an Intake, through other
##          holds or Conduits (the scrap has to get there); a Manipulator Arm only
##          feeds the intake when it is linked the same way.
##   fuel   a Fuel Tank only feeds the engines if it is linked to an Engine, through
##          other tanks or Conduits, and an Engine only fires if a tank feeds it.
## Boosters: a part with a "boost" block improves the parts touching it (4-neighbours)
##   that its "boosts" filter accepts. Bonuses from several boosters add up, to a cap.
## Synergies, no special part needed:
##   reactors (and fusion cores) packed together run hotter: +10% output per
##   neighbouring core, up to three; armour (and heavy plate) interlocks: +10% hit
##   points per neighbouring plate, up to three.
class_name Adjacency
extends RefCounted

const N4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Parts each network runs through.
const CARGO_NET := {"intake": true, "cargo": true, "conduit": true, "arm": true}
const FUEL_NET := {"engine": true, "tank": true, "conduit": true}

## The most each bonus can add up to (as a share: 0.75 = +75%).
const CAPS := {"dmg": 0.75, "range": 0.6, "rate": 0.6, "turn": 0.8, "hp": 0.8, "thrust": 0.5,
	"gen": 0.3, "cap": 0.6, "shield": 0.6, "energy": 1.0}
## Energy is the one bonus that can go down (a cheaper shot): never below this share off.
const ENERGY_FLOOR := -0.5

const CORES := {"reactor": true, "fusion": true}
const PLATES := {"armor": true, "plate": true}


## Cells of `net` (CARGO_NET or FUEL_NET) linked to a cell of part `root`.
static func linked(cells: Dictionary, net: Dictionary, root: String) -> Dictionary:
	var seen := {}
	var stack: Array[Vector2i] = []
	for c in cells:
		if cells[c] == root:
			seen[c] = true
			stack.append(c)
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for n in N4:
			var m: Vector2i = c + n
			if not seen.has(m) and net.has(cells.get(m, "")):
				seen[m] = true
				stack.append(m)
	return seen


## Cargo holds linked to an intake (only these hold scrap).
static func holds_linked(cells: Dictionary) -> Dictionary:
	return linked(cells, CARGO_NET, "intake")


## Fuel tanks linked to an engine (only these feed it).
static func tanks_linked(cells: Dictionary) -> Dictionary:
	return linked(cells, FUEL_NET, "engine")


## Holds, tanks and engines that are not linked, for the shipyard to flag.
static func unlinked(cells: Dictionary) -> Dictionary:
	var out := {}
	var holds := holds_linked(cells)
	var tanks := tanks_linked(cells)
	for c in cells:
		if ((cells[c] == "cargo" or cells[c] == "arm") and not holds.has(c)) or (cells[c] == "tank" and not tanks.has(c)):
			out[c] = true
	var fed := ShipDesign.fed_engines(cells)
	for c in cells:
		if cells[c] == "engine" and not fed.has(c):
			out[c] = true
	return out


## Whether booster part `booster` can lift part `id`.
static func accepts(booster: String, id: String) -> bool:
	var what: String = Parts.get_def(booster).get("boosts", "")
	match what:
		"weapon":
			# A manipulator arm takes a Rangefinder (reach) and a Coolant Loop (speed).
			return Parts.is_weapon(id) or (id == "arm" and booster in ["rangefinder", "coolant"])
		"engine":
			return id == "engine"
		"power":
			return Parts.is_weapon(id) or id == "shield" or id == "battery"
		"any":
			return id != booster and id != "mine"
	return false


## Every bonus on every cell: cell -> {stat: share}. Cells with none are left out.
static func mods(cells: Dictionary) -> Dictionary:
	var out := {}
	for c in cells:
		var id: String = cells[c]
		var d := Parts.get_def(id)
		if d.has("boost"):
			var b: Dictionary = d.boost
			for n in N4:
				var m: Vector2i = c + n
				if cells.has(m) and accepts(id, cells[m]):
					_add(out, m, b, id, cells[m])
		elif CORES.has(id):
			var k := 0
			for n in N4:
				if CORES.has(cells.get(c + n, "")):
					k += 1
			if k > 0:
				_add(out, c, {"gen": 0.1 * mini(k, 3)})
		elif PLATES.has(id):
			var k := 0
			for n in N4:
				if PLATES.has(cells.get(c + n, "")):
					k += 1
			if k > 0:
				_add(out, c, {"hp": 0.1 * mini(k, 3)})
	for c in out:
		var m: Dictionary = out[c]
		for k in m:
			if k == "energy":
				m[k] = clampf(m[k], ENERGY_FLOOR, CAPS.energy)
			else:
				m[k] = minf(m[k], CAPS.get(k, 1.0))
	return out


static func _add(out: Dictionary, c: Vector2i, b: Dictionary, booster := "", target := "") -> void:
	var m: Dictionary = out.get(c, {})
	for k in b:
		# A Power Coupling feeds shields and batteries (more capacity) and makes
		# guns cheaper to fire; the rest of its block is for weapons alone.
		if booster == "coupling":
			if target == "shield" and k != "shield":
				continue
			if target == "battery" and k != "cap":
				continue
			if Parts.is_weapon(target) and k != "energy":
				continue
		m[k] = float(m.get(k, 0.0)) + float(b[k])
	out[c] = m


## A weapon block with a cell's bonuses applied.
static func boosted_weapon(w: Dictionary, m: Dictionary) -> Dictionary:
	if m.is_empty() or w.is_empty():
		return w
	var o := w.duplicate()
	var dmg := 1.0 + float(m.get("dmg", 0.0))
	var reach := 1.0 + float(m.get("range", 0.0))
	var rate := 1.0 + float(m.get("rate", 0.0))
	o.damage = float(w.get("damage", 0.0)) * dmg
	o.cooldown = float(w.get("cooldown", 1.0)) / rate
	o.energy = float(w.get("energy", 0.0)) * (1.0 + float(m.get("energy", 0.0)))
	o.range = float(w.get("range", 500.0)) * reach
	if w.has("ttl"):
		o.ttl = float(w.ttl) * reach
	if w.has("reach"):
		o.reach = float(w.reach) * reach
	o.turn = float(w.get("turn", 4.0)) * (1.0 + float(m.get("turn", 0.0)))
	return o


## The bonuses on one cell, written out for the shipyard ("+30% range, +25% fire rate").
static func describe(m: Dictionary) -> String:
	var names := {"dmg": "damage", "range": "range", "rate": "fire rate", "turn": "turret speed",
		"hp": "hit points", "thrust": "thrust", "gen": "power", "cap": "capacity", "shield": "shield",
		"energy": "energy per shot"}
	var parts := PackedStringArray()
	for k in ["dmg", "range", "rate", "turn", "energy", "hp", "thrust", "gen", "cap", "shield"]:
		if m.has(k) and absf(float(m[k])) > 0.001:
			parts.append("%+d%% %s" % [int(round(float(m[k]) * 100.0)), names[k]])
	return ", ".join(parts)


## Lines the shipyard draws: [from cell, to cell, kind] for every booster that reaches
## a part, and every link in the cargo and fuel networks.
static func links(cells: Dictionary) -> Array:
	var out: Array = []
	for c in cells:
		var id: String = cells[c]
		var d := Parts.get_def(id)
		for n in [Vector2i(1, 0), Vector2i(0, 1)]:
			var m: Vector2i = c + n
			var other: String = cells.get(m, "")
			if other == "":
				continue
			if CARGO_NET.has(id) and CARGO_NET.has(other) and (id != "intake" or other != "intake"):
				out.append([c, m, "cargo"])
			if FUEL_NET.has(id) and FUEL_NET.has(other) and (id != "engine" or other != "engine"):
				out.append([c, m, "fuel"])
		if d.has("boost"):
			for n in N4:
				var m: Vector2i = c + n
				if cells.has(m) and accepts(id, cells[m]):
					out.append([c, m, "boost"])
	return out
