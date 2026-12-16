## Builds enemy ships from the same parts the player uses, on a scrap budget.
## Designs are mirror-symmetric and always valid (connected, engines can vent).
class_name EnemyDesigner
extends RefCounted

## Parts that become available to enemies as the danger tier rises.
const TIER_PARTS := [
	["hull", "engine", "cannon", "reactor", "battery"],
	["armor", "gyro", "rocket", "prow", "bulkhead"],
	["flak", "laser", "antenna", "rangefinder", "injector"],
	["missile", "arm", "tracker", "drone_bay", "coolant", "haul"],
	["pdc", "shield", "ion", "plate", "coupling"],
	["repair", "railgun", "fusion", "overcharger"],
]


## The Dreadnought, drawn by hand: bow at the top, one character per cell.
const DREADNOUGHT := [
	".....ALA.....",
	"....AAHAA....",
	"...AHHPHHA...",
	"..AHMHHHMHA..",
	".AHCHSRSHCHA.",
	"AHAHRTGTRHAHA",
	"AHHQRGRGRQHHA",
	"AHAHHSTSHHAHA",
	"PHHRHHAHHRHHP",
	".AHHHABAHHHA.",
	"..HEHHHHHEH..",
	"..F.HEHEH.F..",
	"....E.E.E....",
]
## Later Dreadnoughts come in other patterns: a carrier that fills the sky with
## drones, and a lancer bristling with lasers.
const DREADNOUGHT_CARRIER := [
	".....AFA.....",
	"....AAHAA....",
	"...AHDPDHA...",
	"..AHHHHHHHA..",
	".AHDHSRSHDHA.",
	"AHAHRTGTRHAHA",
	"AHHQRGRGRQHHA",
	"AHAHHSTSHHAHA",
	"PHHRHHAHHRHHP",
	".AHFHABAHFHA.",
	"..HEHHHHHEH..",
	"..L.HEHEH.L..",
	"....E.E.E....",
]
const DREADNOUGHT_LANCER := [
	"......L......",
	".....AHA.....",
	"....AHPHA....",
	"...AHHSHHA...",
	"..AHLHRHLHA..",
	".AHAHTGTHAHA.",
	"AHHHRGRGRHHHA",
	"AHAHHHTHHHAHA",
	"PHHRHHAHHRHHP",
	".AHCHABAHCHA.",
	"..HEHHHHHEH..",
	"..F.HEHEH.F..",
	"....E.E.E....",
]
## Balance tools only (tools/boss_duel.gd --layout=N): forces one Dreadnought pattern.
static var force_layout := -1
const DREADNOUGHT_NAMES := ["Dreadnought", "Carrier", "Lancer"]
const GLYPHS := {"A": "armor", "B": "bridge", "H": "hull", "E": "engine", "G": "gyro",
	"R": "reactor", "T": "battery", "C": "cannon", "L": "laser", "M": "missile",
	"F": "flak", "P": "pdc", "S": "shield", "X": "arm", "Q": "repair", "W": "railgun", "K": "rocket", "N": "antenna", "Y": "tracker", "I": "ion", "Z": "plate", "U": "fusion", "D": "drone_bay", "V": "prow", "J": "intake", "O": "cargo", "r": "rcs", "f": "tank",
	"c": "conduit", "b": "bulkhead", "a": "rangefinder", "o": "coolant", "x": "overcharger", "p": "coupling", "i": "injector", "h": "haul"}


## Who flies out here. Each sector belongs to one faction; each builds and fights its own way.
const FACTIONS := {
	"scrappers": {"name": "Scrappers", "weapons": ["cannon", "flak", "rocket"], "speed": 280.0, "armor": 0.3,
		"tint": Color(1.0, 0.4, 0.3), "pref": 0.9, "tiers": [0.0, 2.6]},
	"corsairs": {"name": "Corsairs", "weapons": ["laser", "cannon", "missile", "ion"], "speed": 390.0, "armor": 0.15,
		"tint": Color(1.0, 0.3, 0.62), "pref": 1.25, "tiers": [0.8, 99.0]},
	"bastion": {"name": "Bastion", "weapons": ["missile", "laser", "flak", "railgun"], "speed": 230.0, "armor": 0.75,
		"tint": Color(0.62, 0.45, 1.0), "pref": 1.0, "tiers": [2.4, 99.0]},
}


static func factions_at(tier: float) -> Array:
	var out: Array = []
	for f in ["scrappers", "corsairs", "bastion"]:
		var r: Array = FACTIONS[f].tiers
		if tier >= float(r[0]) and tier < float(r[1]):
			out.append(f)
	return out


## Turns rows of glyphs into a design, centred on the bridge.
static func from_rows(rows: Array) -> Dictionary:
	var cells := {}
	var bridge := Vector2i.ZERO
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if GLYPHS.has(ch):
				cells[Vector2i(x, y)] = GLYPHS[ch]
				if ch == "B":
					bridge = Vector2i(x, y)
	var out := {}
	for c in cells:
		out[c - bridge] = cells[c]
	return out


## Outposts: fixed gun platforms. "1" and "2" are the faction's guns, P/S/Q only where
## the tier allows them (plain hull otherwise).
const FORTS := [
	[
		"..1..",
		".AHA.",
		"1RBR1",
		".ATA.",
		"..1..",
	],
	[
		"1.A1A.1",
		"AHHHHHA",
		".HRTRH.",
		"1HPBSH1",
		".HRTRH.",
		"AHHHHHA",
		"1.A1A.1",
	],
	[
		".1.A1A.1.",
		".AAHHHAA.",
		".AHRTRHA.",
		"AHR2Q2RHA",
		"1HTSBSTH1",
		"AHR2P2RHA",
		".AHRTRHA.",
		".AAHHHAA.",
		".1.A2A.1.",
	],
]


static func fort(rng: SimRng, tier: float, faction: String) -> Dictionary:
	var size := 0 if tier < 2.4 else (1 if tier < 4.0 else 2)
	var allowed := parts_for_tier(tier)
	var guns: Array = []
	for w in FACTIONS.get(faction, FACTIONS.scrappers).weapons:
		if w in allowed:
			guns.append(w)
	if guns.is_empty():
		guns = ["cannon"]
	var g1: String = rng.pick(guns)
	var g2: String = rng.pick(guns)
	var d := from_rows(FORTS[size])
	for c in d:
		match d[c]:
			"pdc", "shield", "repair":
				if not (d[c] in allowed):
					d[c] = "hull"
	# The glyph table has no "1"/"2": place guns by the template's characters.
	var rows: Array = FORTS[size]
	var bridge := Vector2i.ZERO
	for y in rows.size():
		var x: int = str(rows[y]).find("B")
		if x >= 0:
			bridge = Vector2i(x, y)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] == "1":
				d[Vector2i(x, y) - bridge] = g1
			elif row[x] == "2":
				d[Vector2i(x, y) - bridge] = g2
	return d


## The Dreadnought for a given level: the classic first, then carrier, lancer, classic...
static func dreadnought(level := 0) -> Dictionary:
	if force_layout >= 0:
		level = force_layout
	var rows: Array = DREADNOUGHT
	match level % 3:
		1:
			rows = DREADNOUGHT_CARRIER
		2:
			rows = DREADNOUGHT_LANCER
	var d := from_rows(rows)
	_feed_engines(d)
	_fit_thrusters(d)
	return d


## Swaps the outermost pair of plain hull or armour cells for thrusters, if the
## drawing has none: only thrusters turn a ship.
static func _fit_thrusters(d: Dictionary) -> void:
	if ShipDesign.count(d, "rcs") > 0:
		return
	var best := Vector2i(0, 0)
	for c in d:
		if c.x > best.x and d[c] in ["hull", "armor"] and d.get(ShipDesign.mirrored(c), "") == d[c]:
			best = c
	if best.x > 0:
		d[best] = "rcs"
		d[ShipDesign.mirrored(best)] = "rcs"


static func parts_for_tier(tier: float) -> Array:
	var out: Array = []
	for i in TIER_PARTS.size():
		if tier + 0.001 >= float(i):
			out.append_array(TIER_PARTS[i])
	return out


## role: "raider", "hauler", "boss", "escort".
static func build(rng: SimRng, budget: int, tier: float, role: String, faction := "") -> Dictionary:
	var fdef: Dictionary = FACTIONS.get(faction, {})
	var allowed := parts_for_tier(tier)
	var cells := {Vector2i(0, 0): "bridge"}
	var half := 4 + int(budget / 220)
	if role == "boss":
		half = 9
	half = mini(half, 9)
	# Kept back for the fuel tanks the engines need. The pair of thrusters every
	# ship turns on comes on top.
	var thrusters := role != "boss"
	var remaining := budget - 12
	var guard := 0
	var want_speed := 300.0 + rng.range_f(-40.0, 60.0)
	if role == "boss":
		want_speed = 150.0
	elif role == "hauler":
		want_speed = 230.0
	elif not fdef.is_empty():
		want_speed = float(fdef.speed) + rng.range_f(-30.0, 30.0)
	# Each ship gets a personality: which weapon it favours.
	var weapons: Array = []
	for w in ["cannon", "flak", "laser", "rocket", "ion", "missile", "railgun"]:
		if w in allowed:
			weapons.append(w)
	var fav: String = rng.pick(weapons)
	if not fdef.is_empty():
		var mine: Array = []
		for w in fdef.weapons:
			if w in allowed:
				mine.append(w)
		if not mine.is_empty():
			fav = rng.pick(mine)
	var armor_k: float = fdef.get("armor", 0.5)
	while remaining > 0 and guard < 400:
		guard += 1
		var st := ShipDesign.stats(cells)
		var part := _choose(rng, st, allowed, role, fav, want_speed, cells, armor_k)
		var c: Variant = _place(rng, cells, part, half)
		if c == null:
			# Nowhere fits this part; try a plain hull to grow the frame.
			part = "hull"
			c = _place(rng, cells, part, half)
			if c == null:
				break
		var cell: Vector2i = c
		var n := 1 if cell.x == 0 else 2
		var cost := int(Parts.get_def(part).cost) * n
		if cost > remaining and ShipDesign.count(cells, "engine") > 0:
			# Try something cheaper once before giving up.
			if remaining >= 10:
				cells[cell] = "hull"
				if n == 2:
					cells[ShipDesign.mirrored(cell)] = "hull"
				remaining -= 5 * n
				continue
			break
		cells[cell] = part
		if n == 2:
			cells[ShipDesign.mirrored(cell)] = part
		remaining -= cost
	if ShipDesign.count(cells, "engine") == 0:
		var c2: Variant = _place(rng, cells, "engine", half + 2)
		if c2 != null:
			cells[c2] = "engine"
			if c2.x != 0:
				cells[ShipDesign.mirrored(c2)] = "engine"
	_feed_engines(cells)
	# A pair of thrusters to turn on, out on the flanks where they have leverage.
	if thrusters:
		var c4: Variant = _place(rng, cells, "rcs", half + 2)
		if c4 != null:
			cells[c4] = "rcs"
			if c4.x != 0:
				cells[ShipDesign.mirrored(c4)] = "rcs"
	# Some seasoned scrapper crews weld a ram prow to the bow and come in hard.
	if faction == "scrappers" and role == "raider" and tier >= 2.0 and rng.chance(0.25):
		var top := 0
		for c3 in cells:
			if c3.x == 0:
				top = mini(top, c3.y)
		cells[Vector2i(0, top - 1)] = "prow"
	return cells


## Puts a Fuel Tank against every engine nothing feeds yet: in a free cell beside or
## ahead of it, else in place of a plain part there (mirrored, like everything else).
static func _feed_engines(cells: Dictionary) -> void:
	for c in cells.keys():
		if cells.get(c, "") != "engine" or ShipDesign.fed_engines(cells).has(c):
			continue
		for n in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var m: Vector2i = c + n
			var here: String = cells.get(m, "")
			if here in ["bridge", "engine", "tank", "prow"]:
				continue
			# Never in an exhaust (the cell behind an engine), nor on the centre line's twin of one.
			if cells.get(m - Vector2i(0, 1), "") == "engine" or cells.get(ShipDesign.mirrored(m) - Vector2i(0, 1), "") == "engine":
				continue
			if here == "" and not _touches(cells, m):
				continue
			cells[m] = "tank"
			if m.x != 0 and not (cells.get(ShipDesign.mirrored(m), "") in ["bridge", "engine", "prow"]):
				cells[ShipDesign.mirrored(m)] = "tank"
			break


static func _touches(cells: Dictionary, m: Vector2i) -> bool:
	for n in ShipDesign.NEIGHBOURS:
		if cells.has(m + n):
			return true
	return false


static func _choose(rng: SimRng, st: Dictionary, allowed: Array, role: String, fav: String,
		want_speed: float, cells: Dictionary, armor_k := 0.5) -> String:
	var speed: float = ShipDesign.top_speed(st.thrust_all, st.mass + 4.0)
	if speed < want_speed:
		return "engine"
	if role != "hauler" and st.gen < st.upkeep * 0.75 + st.engine_drain * 0.5:
		return "fusion" if ("fusion" in allowed and rng.chance(0.35)) else "reactor"
	if role == "hauler":
		var r := rng.rand_float()
		if r < 0.55:
			return "cargo"
		if r < 0.7 and "armor" in allowed:
			return "armor"
		if r < 0.8 and st.weapons < 2:
			return "cannon"
		return "hull"
	var roll := rng.rand_float()
	if st.weapons == 0 or roll < 0.34:
		if rng.chance(0.7):
			return fav
		var weapons: Array = []
		for w in ["cannon", "flak", "laser", "rocket", "ion", "missile", "railgun", "pdc"]:
			if w in allowed:
				weapons.append(w)
		return rng.pick(weapons)
	if roll < 0.52:
		if "armor" in allowed and rng.chance(armor_k):
			return "plate" if ("plate" in allowed and rng.chance(0.4)) else "armor"
		return "hull"
	if roll < 0.6 and st.cap < 40.0 + st.upkeep * 2.0:
		return "battery"
	if roll < 0.68 and "gyro" in allowed and st.turn < 2.0:
		return "gyro"
	if roll < 0.74 and "shield" in allowed and ShipDesign.count(cells, "shield") < 2:
		return "shield"
	if roll < 0.78 and "repair" in allowed and ShipDesign.count(cells, "repair") < 1:
		return "repair"
	if roll < 0.82 and "pdc" in allowed and ShipDesign.count(cells, "pdc") < 2:
		return "pdc"
	if roll < 0.86 and "arm" in allowed and ShipDesign.count(cells, "arm") < 1:
		return "arm"
	if roll < 0.89 and "tracker" in allowed and st.weapons >= 3 and ShipDesign.count(cells, "tracker") < 1:
		return "tracker"
	if roll < 0.91 and "antenna" in allowed and ShipDesign.count(cells, "antenna") < 1:
		return "antenna"
	if roll < 0.95 and role == "raider" and "drone_bay" in allowed and st.weapons >= 2 and ShipDesign.count(cells, "drone_bay") < 1:
		return "drone_bay"
	# Seasoned crews wire boosters in beside their guns.
	if st.weapons >= 2:
		var boosters: Array = []
		for b in ["rangefinder", "coolant", "overcharger", "coupling"]:
			if b in allowed and ShipDesign.count(cells, b) < 2:
				boosters.append(b)
		if not boosters.is_empty() and rng.chance(0.5):
			return rng.pick(boosters)
	if "bulkhead" in allowed and rng.chance(0.25) and ShipDesign.count(cells, "bulkhead") < 2:
		return "bulkhead"
	if "injector" in allowed and rng.chance(0.15) and ShipDesign.count(cells, "injector") < 2:
		return "injector"
	return "hull"


## Picks a free cell on the right half (x >= 0) of the ship for a part, or null.
static func _place(rng: SimRng, cells: Dictionary, part: String, half: int) -> Variant:
	var options: Array = []
	var scores: Array = []
	var seen := {}
	for c in cells:
		for n in ShipDesign.NEIGHBOURS:
			var m: Vector2i = c + n
			if m.x < 0 or seen.has(m) or cells.has(m):
				continue
			seen[m] = true
			if absi(m.x) > half or absi(m.y) > half:
				continue
			# Never cover an engine's exhaust.
			var above: Vector2i = m - Vector2i(0, 1)
			if cells.get(above, "") == "engine":
				continue
			if cells.get(ShipDesign.mirrored(above), "") == "engine":
				continue
			if part == "engine" and (cells.has(m + Vector2i(0, 1)) or cells.has(ShipDesign.mirrored(m + Vector2i(0, 1)))):
				continue
			# A mirrored pair must not touch across the centre line in a way that
			# blocks the other's exhaust; covered by the checks above.
			var s := rng.rand_float() * 2.0
			# Thrusters want leverage: out on the flanks.
			if part == "rcs":
				s += float(absi(m.x)) * 1.2
			# Boosters want to touch what they lift.
			if Parts.get_def(part).has("boost"):
				for n2 in ShipDesign.NEIGHBOURS:
					var nb: String = cells.get(m + n2, "")
					if nb != "" and Adjacency.accepts(part, nb):
						s += 3.0
			# Reactors like company; plates interlock.
			if Adjacency.CORES.has(part) or Adjacency.PLATES.has(part):
				for n2 in ShipDesign.NEIGHBOURS:
					if cells.get(m + n2, "") == part:
						s += 1.0
			match part:
				"engine":
					s += float(m.y) * 1.5
				"cannon", "laser", "flak", "rocket", "ion", "missile", "railgun", "pdc":
					s += -float(m.y) * 1.0 + float(m.x) * 0.6
				"armor", "plate":
					s += -float(m.y) * 0.8 + float(m.x) * 0.8
				"reactor", "fusion", "battery", "shield", "repair", "gyro", "cargo", "tracker", "antenna", "drone_bay":
					s += -float(m.x) * 1.0 - absf(float(m.y)) * 0.3
				_:
					s += float(m.x) * 0.4
			options.append(m)
			scores.append(s)
	if options.is_empty():
		return null
	var best := 0
	for i in options.size():
		if scores[i] > scores[best]:
			best = i
	return options[best]
