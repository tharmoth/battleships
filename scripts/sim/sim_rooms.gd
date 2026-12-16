## Rooms: the campaign's space is a lattice of bubbles adrift in the dark, linked by
## warp gates. Home (the station's bubble) sits at the middle; every gate out leads one
## ring deeper, and the deeper the ring the harsher the room. You can't cross the void
## between bubbles: a room's wall throws you back, and the only way on is a gate.
##
## The layout (where each bubble is, how big, how dangerous) is fixed for all games,
## so `tier` can be asked of any point. Which gates exist, what each room is called and
## what it holds come from the seed. Stateless helpers; the world keeps what has been
## charted (SimWorld.charted).
class_name SimRooms
extends RefCounted

## Bubble centres sit on a square lattice this far apart.
const SPACING := 6000.0
## Rooms out to this many gates from home (counted along the lattice, |x| + |y|).
const MAX_RING := 7
const HOME := Vector2i.ZERO
const HOME_RADIUS := 2600.0
## A gate sits this far in from its room's wall, facing the room it leads to.
const GATE_INSET := 320.0
## Fly inside this radius of a gate and it throws you through.
const GATE_RADIUS := 110.0
## You come out this far past the gate on the far side, moving the way you went in.
const ARRIVE := 240.0
## Ships can't use a gate again for this long after a jump (no bouncing straight back).
const GATE_COOLDOWN := 1.5
## Spare gates (besides the one every room has toward home): the chance a pair of
## neighbouring rooms is also linked, in percent.
const EXTRA_LINK := 34
## Hitting the wall gives back this share of the speed into it.
const WALL_BOUNCE := 0.45
## The fastest anything leaves a gate.
const EXIT_SPEED := 420.0

const THEMES := {
	"home": {"name": "Home", "blurb": "The station's bubble. Its guns cover the middle.", "cache": 1.0},
	"drift": {"name": "Drift", "blurb": "Ordinary space: rocks, raiders and whatever they leave.", "cache": 1.0},
	"belt": {"name": "Belt", "blurb": "Thick with rock. Slow going, rich pickings.", "cache": 1.0},
	"ice": {"name": "Ice field", "blurb": "Dirty ice: reaction mass for anyone who breaks it.", "cache": 1.0},
	"graveyard": {"name": "Graveyard", "blurb": "Derelicts from an old battle, worth salvage.", "cache": 1.0},
	"nest": {"name": "Raider nest", "blurb": "Crowded with raiders around an outpost. Clear it for a fat cache.", "cache": 2.0},
	"mines": {"name": "Minefield", "blurb": "Sown with proximity mines. Sweep it for hazard pay.", "cache": 1.5},
	"nebula": {"name": "Nebula", "blurb": "Dust and gas: sensors are half-blind, for them and for you.", "cache": 1.25},
	"storm": {"name": "Ion storm", "blurb": "Shields bleed away and reactors run at 60%. Sweep it for hazard pay.", "cache": 1.5},
	"quiet": {"name": "Still water", "blurb": "Almost nothing here. A place to catch your breath.", "cache": 0.6},
	"lair": {"name": "Lair", "blurb": "A wanted ace holds this room.", "cache": 1.5},
	"dread": {"name": "Dreadnought", "blurb": "The Dreadnought waits here with its escort.", "cache": 2.0},
}

const NAME_A := ["Kessler", "Hadley", "Vesta", "Ceres", "Tycho", "Halcyon", "Morrow", "Gant", "Pallas", "Juno",
	"Corvid", "Ashen", "Lantern", "Cold", "Rook", "Sable", "Wren", "Thule", "Ember", "Harrow", "Iris",
	"Mercy", "Garnet", "Pike", "Orrin", "Vigil", "Hollis", "Tamsin", "Bray", "Cinder"]
const NAME_B := ["Drift", "Reach", "Shoal", "Gulf", "Narrows", "Hollow", "Verge", "Deep", "Sound", "Run",
	"Basin", "Straits", "Rest", "Crossing", "Expanse", "Pocket", "Eddy", "Shelf", "Lee", "Bight"]

## What deep launch charges, by ring (index = ring).
const LAUNCH_FEE := [0, 30, 90, 180, 300, 450, 630, 840]


static func key(r: Vector2i) -> String:
	return "%d,%d" % [r.x, r.y]


static func from_key(k: String) -> Vector2i:
	var parts := k.split(",")
	if parts.size() != 2:
		return HOME
	return Vector2i(int(parts[0]), int(parts[1]))


static func ring(r: Vector2i) -> int:
	return absi(r.x) + absi(r.y)


static func exists(r: Vector2i) -> bool:
	return ring(r) <= MAX_RING


static func center(r: Vector2i) -> Vector2:
	return Vector2(r) * SPACING


static func _h01(r: Vector2i, salt: int) -> float:
	return float(SimRng.hash3(salt, r.x, r.y) % 10007) / 10007.0


## How big a bubble is: home is the biggest, the rest vary.
static func radius(r: Vector2i) -> float:
	if r == HOME:
		return HOME_RADIUS
	return 1900.0 + 500.0 * _h01(r, 0x5A1D)


## The lattice room nearest a point (whether or not the point is inside its bubble),
## kept to rooms that exist.
static func room_of(p: Vector2) -> Vector2i:
	var r := Vector2i(roundi(p.x / SPACING), roundi(p.y / SPACING))
	while ring(r) > MAX_RING:
		# Out past the last ring: step back toward home.
		if absi(r.x) >= absi(r.y):
			r.x -= signi(r.x)
		else:
			r.y -= signi(r.y)
	return r


static func inside(p: Vector2, pad := 0.0) -> bool:
	var r := room_of(p)
	return (p - center(r)).length() <= radius(r) - pad


## The nearest point at least `pad` inside a room's wall (the room nearest p).
static func fit(p: Vector2, pad := 150.0) -> Vector2:
	var r := room_of(p)
	var c := center(r)
	var d := p - c
	var lim := radius(r) - pad
	if d.length() <= lim:
		return p
	if d.length_squared() < 1.0:
		return c
	return c + d.normalized() * lim


## Danger in a room: home rises from 0 at the station toward its wall, like the old
## open ring; each ring out is one band tougher, rooms in a ring differing a little.
static func tier(p: Vector2) -> float:
	var r := room_of(p)
	return room_tier(r, p)


static func room_tier(r: Vector2i, p := Vector2.ZERO) -> float:
	if r == HOME:
		return clampf(maxf(0.0, p.length() - SimWorld.SAFE_RADIUS) / SimWorld.TIER_DIST, 0.0, 0.9)
	return float(ring(r) - 1) + 0.15 + 0.7 * _h01(r, 0x7E12)


## The room one ring nearer home that this room's sure gate leads to.
static func inward(seed_v: int, r: Vector2i) -> Vector2i:
	var opts: Array[Vector2i] = []
	if r.x != 0:
		opts.append(Vector2i(r.x - signi(r.x), r.y))
	if r.y != 0:
		opts.append(Vector2i(r.x, r.y - signi(r.y)))
	if opts.is_empty():
		return r
	return opts[SimRng.hash3(seed_v ^ 0x6A7E, r.x, r.y) % opts.size()]


## Whether two neighbouring rooms share a gate.
static func linked(seed_v: int, a: Vector2i, b: Vector2i) -> bool:
	if absi(a.x - b.x) + absi(a.y - b.y) != 1 or not exists(a) or not exists(b):
		return false
	var inner := a if ring(a) < ring(b) else b
	var outer := b if inner == a else a
	if inward(seed_v, outer) == inner:
		return true
	# A spare link, the same whichever end asks.
	return SimRng.hash3(seed_v ^ 0x11E4, inner.x * 64 + outer.x, inner.y * 64 + outer.y) % 100 < EXTRA_LINK


const _DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## The rooms this one has gates to.
static func links(seed_v: int, r: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in _DIRS:
		if linked(seed_v, r, r + d):
			out.append(r + d)
	return out


## Where the gate in room `a` that leads to room `b` sits.
static func gate_pos(a: Vector2i, b: Vector2i) -> Vector2:
	return center(a) + Vector2(b - a) * (radius(a) - GATE_INSET)


## Where a ship comes out in room `b` after jumping from room `a`.
static func arrival(a: Vector2i, b: Vector2i) -> Vector2:
	return gate_pos(b, a) + Vector2(b - a) * ARRIVE


## The next room on the shortest gate route from `from` to `to` (or `from` itself if
## they are the same or not connected). Memoised on the world: the layout never changes.
static func next_hop(w: SimWorld, from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return from
	var k := key(to)
	var table: Dictionary = w.room_routes.get(k, {})
	if table.is_empty():
		# Breadth first out from the destination: each room learns its step toward it.
		table[to] = to
		var queue: Array[Vector2i] = [to]
		var qi := 0
		while qi < queue.size():
			var cur: Vector2i = queue[qi]
			qi += 1
			for n in links(w.seed_value, cur):
				if not table.has(n):
					table[n] = cur
					queue.append(n)
		w.room_routes[k] = table
	return table.get(from, from)


## How many gates lie between two rooms (-1 if no route).
static func hops(w: SimWorld, from: Vector2i, to: Vector2i) -> int:
	var n := 0
	var cur := from
	while cur != to and n < 64:
		var nx := next_hop(w, cur, to)
		if nx == cur:
			return -1
		cur = nx
		n += 1
	return n


## Where to steer to get from p toward goal: straight there inside one room, else the
## gate on the way.
static func nav_point(w: SimWorld, p: Vector2, goal: Vector2) -> Vector2:
	if not w.rooms_on:
		return goal
	var a := room_of(p)
	var b := room_of(goal)
	if a == b:
		return goal
	var nx := next_hop(w, a, b)
	if nx == a:
		return goal
	return gate_pos(a, nx)


static func name(seed_v: int, r: Vector2i) -> String:
	if r == HOME:
		return "Home"
	var h := SimRng.hash3(seed_v ^ 0x4A3E, r.x, r.y)
	return "%s %s" % [NAME_A[h % NAME_A.size()], NAME_B[(h / NAME_A.size()) % NAME_B.size()]]


## What a room holds (THEMES). Home, the Dreadnought's room and aces' lairs are set by
## the world; the rest come from the seed, the rough stuff only farther out.
static func theme(w: SimWorld, r: Vector2i) -> String:
	if r == HOME:
		return "home"
	if r == w.boss_room:
		return "dread"
	if r in w.ace_rooms:
		return "lair"
	var k := ring(r)
	var roll := SimRng.hash3(w.seed_value ^ 0x7E3A, r.x, r.y) % 100
	var table := [["drift", 34], ["belt", 16], ["ice", 14], ["quiet", 10], ["graveyard", 8 if k >= 2 else 0],
		["nest", 9 if k >= 2 else 0], ["nebula", 7 if k >= 2 else 0], ["mines", 8 if k >= 3 else 0],
		["storm", 7 if k >= 3 else 0]]
	var total := 0
	for e in table:
		total += int(e[1])
	roll = roll * total / 100
	for e in table:
		roll -= int(e[1])
		if roll < 0:
			return str(e[0])
	return "drift"


static func launch_fee(r: Vector2i) -> int:
	return int(LAUNCH_FEE[clampi(ring(r), 0, LAUNCH_FEE.size() - 1)])


## What this crew pays to deep launch to room r (the Gate relay halves it).
static func deep_fee(w: SimWorld, r: Vector2i) -> int:
	if r == HOME:
		return 0
	var fee := launch_fee(r)
	return fee / 2 if "relay" in w.upgrades else fee


## Every room out to MAX_RING, home first then ring by ring.
static func all_rooms() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for k in MAX_RING + 1:
		for x in range(-k, k + 1):
			var y := k - absi(x)
			out.append(Vector2i(x, y))
			if y != 0:
				out.append(Vector2i(x, -y))
	return out


## Rooms in ring k, in a fixed order.
static func ring_rooms(k: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r in all_rooms():
		if ring(r) == k:
			out.append(r)
	return out


# ---------------------------------------------------------------- the world in rooms

## Turns rooms on for a campaign: the Dreadnought and the aces move into rooms of
## their own, and the station's bubble is charted.
static func enable(w: SimWorld) -> void:
	w.rooms_on = true
	w.room_routes.clear()
	place_boss(w)
	w.ace_rooms.clear()
	w.ace_pos.clear()
	for i in SimWorld.ACES.size():
		var k := clampi(int(floor(float(SimWorld.ACES[i].tier))) + 1, 1, MAX_RING)
		var r := _pick_room(w, k, 0xACE5 + i)
		w.ace_rooms.append(r)
		w.ace_pos.append(center(r) + Vector2(0, -radius(r) * 0.25))
	chart(w, HOME, 2)
	for n in links(w.seed_value, HOME):
		chart(w, n, 0)
	place_contract(w)


## The Dreadnought's room: five rings out, deeper for each one sunk.
static func place_boss(w: SimWorld) -> void:
	var k := clampi(5 + w.boss_level / 2, 1, MAX_RING)
	w.boss_room = _pick_room(w, k, 0xB055 + w.boss_level * 31)
	w.boss_pos = center(w.boss_room)


## A room in ring k for something to live in, not one already taken.
static func _pick_room(w: SimWorld, k: int, salt: int) -> Vector2i:
	var opts := ring_rooms(k)
	var start := SimRng.hash3(w.seed_value ^ salt, k, 5) % opts.size()
	for i in opts.size():
		var r: Vector2i = opts[(start + i) % opts.size()]
		if r != w.boss_room and not (r in w.ace_rooms):
			return r
	return opts[start]


## Moves a posted job's beacon or jump point into a room (jobs posted before rooms
## were on, or just posted with open-space distances).
static func place_contract(w: SimWorld) -> void:
	var c: Dictionary = w.contract
	if not (str(c.get("kind", "")) in ["beacon", "escort"]):
		return
	var at := Vector2(float(c.get("x", 0.0)), float(c.get("y", 0.0)))
	if str(c.kind) == "escort":
		# The freighter's jump point is a gate out of home.
		var gs := links(w.seed_value, HOME)
		var g: Vector2i = gs[SimRng.hash3(w.seed_value ^ 0xE5C, w.contracts_done, 3) % gs.size()]
		at = gate_pos(HOME, g)
	else:
		# A beacon a ring or two out, in a room on the way somewhere.
		var k := 1 if at.length() < 3200.0 else 2
		var r := _pick_room(w, k, 0xBEAC + w.contracts_done * 7)
		at = center(r) + Vector2(0, radius(r) * 0.3)
	c.x = at.x
	c.y = at.y


## Marks a room on the chart: 0 seen through a gate, 1 scouted (name and danger known),
## 2 visited, 3 cleared. Never lowers what is known.
static func chart(w: SimWorld, r: Vector2i, level: int) -> void:
	var k := key(r)
	if int(w.charted.get(k, -1)) < level:
		w.charted[k] = level


static func charted(w: SimWorld, r: Vector2i) -> int:
	return int(w.charted.get(key(r), -1))


## Every tick: walls throw back what hits them; captains (and whatever they bring)
## go through gates.
static func step(w: SimWorld) -> void:
	for s in w.ships:
		if not s.alive:
			continue
		_wall(s, s.radius * 0.6)
		if w.tick < s.gate_until:
			continue
		if s.kind == "player" or s.ai.get("nav", false):
			var a := room_of(s.pos)
			for b in links(w.seed_value, a):
				if (gate_pos(a, b) - s.pos).length() < GATE_RADIUS + s.radius * 0.4:
					if s.kind == "player" and sealed(w, a, b):
						_bounce_off_gate(w, s, a, b)
					else:
						jump(w, s, a, b)
					break
	for p in w.pickups:
		_wall(p, 6.0)


## A gate into a room nobody has been to stays sealed while raiders hold the room
## it leaves: sweep a room to open the way on. Gates back to known rooms, and out
## of the home bubble, are always open.
static func sealed(w: SimWorld, a: Vector2i, b: Vector2i) -> bool:
	return a != HOME and charted(w, b) < 2 and hostiles(w, a) > 0


## A captain flew into a sealed gate: it throws them back out, and says how many
## raiders are left to deal with.
static func _bounce_off_gate(w: SimWorld, s: SimShip, a: Vector2i, b: Vector2i) -> void:
	var g := gate_pos(a, b)
	var n := (s.pos - g)
	n = n / n.length() if n.length() > 0.01 else -Vector2(b - a)
	s.pos = g + n * (GATE_RADIUS + s.radius * 0.4 + 2.0)
	var vn := s.vel.dot(n)
	if vn < 0.0:
		s.vel -= n * vn * (1.0 + WALL_BOUNCE)
	s.gate_until = w.tick + int(GATE_COOLDOWN * SimWorld.TICK_RATE)
	w.events.append({"t": "gate_sealed", "player": s.owner, "pos": g, "left": hostiles(w, a)})


## Keeps a body (anything with pos and vel) inside its room's wall.
static func _wall(b, pad: float) -> void:
	var r := room_of(b.pos)
	var c := center(r)
	var d: Vector2 = b.pos - c
	var lim := radius(r) - pad
	var dl := d.length()
	if dl <= lim:
		return
	var n := d / maxf(dl, 0.001)
	b.pos = c + n * lim
	var vn: float = b.vel.dot(n)
	if vn > 0.0:
		b.vel -= n * vn * (1.0 + WALL_BOUNCE)


## Throws a ship from room a through the gate to room b, with its tow, drones and wingman.
static func jump(w: SimWorld, s: SimShip, a: Vector2i, b: Vector2i) -> void:
	var from := s.pos
	var to := arrival(a, b)
	var riders: Array[SimShip] = []
	for o in w.ships:
		if o == s or not o.alive:
			continue
		if o.id == s.tow or (o.kind == "drone" and o.mother == s.id) \
				or (o.kind == "wingman" and s.kind == "player" and int(o.ai.get("leader", -1)) == s.owner):
			riders.append(o)
	s.pos = to
	s.vel = s.vel.limit_length(EXIT_SPEED)
	s.gate_until = w.tick + int(GATE_COOLDOWN * SimWorld.TICK_RATE)
	for o in riders:
		o.pos = fit(to + (o.pos - from).limit_length(300.0), o.radius + 40.0)
		o.vel = s.vel
		o.gate_until = s.gate_until
	w.events.append({"t": "gate", "ship": s.id, "player": s.owner if s.kind == "player" else -1,
		"from": from, "pos": to, "room": key(b)})
	if s.kind == "player":
		_enter(w, s.owner, b)


## A captain has come into room r: chart it (and the rooms its gates lead to).
static func _enter(w: SimWorld, p: int, r: Vector2i) -> void:
	var first := charted(w, r) < 2
	chart(w, r, 2)
	for n in links(w.seed_value, r):
		chart(w, n, 0)
	w.room_seen[p] = key(r)
	w.events.append({"t": "room", "player": p, "room": key(r), "first": first})
	w.totals.rooms = int(w.totals.get("rooms", 0)) + (1 if first else 0)
	w.totals.deepest_ring = maxi(int(w.totals.get("deepest_ring", 0)), ring(r))


## Twice a second: notice captains arriving anywhere (a launch, a respawn), and rooms
## swept clean of raiders.
static func tick30(w: SimWorld) -> void:
	var occupied := {}
	for i in w.players.size():
		var s := w.player_ship(i)
		if s == null:
			continue
		var r := room_of(s.pos)
		var k := key(r)
		if str(w.room_seen.get(i, "")) != k:
			_enter(w, i, r)
		if r == HOME:
			continue
		occupied[k] = true
		var v: Dictionary = w.room_visit.get(k, {"had": 0, "done": false})
		w.room_visit[k] = v
		if v.done:
			continue
		var n := hostiles(w, r)
		v.had = maxi(int(v.had), n)
		if n == 0 and int(v.had) >= 1:
			v.done = true
			_cleared(w, r, s)
	# A room nobody is in forgets it was swept (its dead stay dead: SimWorld.crews), so
	# coming back pays no second cache.
	for k in w.room_visit.keys():
		if not occupied.has(k):
			w.room_visit.erase(k)


## Raiders and their kind still alive in a room.
static func hostiles(w: SimWorld, r: Vector2i) -> int:
	var n := 0
	for o in w.ships:
		if o.alive and o.team == 1 and o.kind in ["raider", "hauler", "outpost", "boss", "escort", "scavenger"] and room_of(o.pos) == r:
			n += 1
	return n


## A room swept clean: a cache of scrap breaks loose near whoever did it, and every
## gate out of it is scouted (the chart shows where they lead).
static func _cleared(w: SimWorld, r: Vector2i, s: SimShip) -> void:
	chart(w, r, 3)
	for n in links(w.seed_value, r):
		chart(w, n, 1)
	var t := room_tier(r)
	## The sweep cache: deeper rooms pay more, and so do the nastier themes.
	var worth := int((14.0 + 12.0 * t) * float(THEMES[theme(w, r)].get("cache", 1.0)))
	var at := fit(s.pos + s.f * 260.0, 200.0)
	w._drop_scrap(at, s.vel, worth, 12.0, 55.0, true)
	# Plans in the cache: Haul Drones from two gates out, else (half the time) a part
	# the yard doesn't know yet, of the room's danger.
	var plan := ""
	if ring(r) >= 2 and not ("haul" in w.unlocks):
		plan = "haul"
	elif SimRng.hash3(w.seed_value ^ 0xB1E, r.x, r.y) % 2 == 0:
		var options: Array = []
		for id in EnemyDesigner.parts_for_tier(t + 0.5):
			if id in Parts.ORDER and not (id in w.unlocks) and not (id in w.banned):
				options.append(id)
		if not options.is_empty():
			plan = options[SimRng.hash3(w.seed_value, r.x * 7, r.y * 13) % options.size()]
	if plan != "":
		var bp := SimPickup.new()
		bp.id = w.next_id
		w.next_id += 1
		bp.kind = "blueprint"
		bp.part = plan
		bp.pos = at + s.f * 40.0
		bp.vel = s.vel
		bp.ttl = 120.0
		w.pickups.append(bp)
	w.totals.rooms_cleared = int(w.totals.get("rooms_cleared", 0)) + 1
	w.events.append({"t": "room_clear", "player": s.owner, "room": key(r), "pos": at, "worth": worth, "plan": plan})


## Where raiders arriving from elsewhere (hunters, a raid) come out in room r, and
## the way they face: through one of its gates, picked by the dice given.
static func entry(w: SimWorld, r: Vector2i, rng: SimRng) -> Array:
	var gs := links(w.seed_value, r)
	if gs.is_empty():
		return [center(r), Vector2(0, -1)]
	var g: Vector2i = gs[rng.range_i(0, gs.size() - 1)]
	return [arrival(g, r), Vector2(r - g)]


## The Jump beacon: once a sortie, from a swept room with nothing hostile left in it.
static func can_jump_home(w: SimWorld, p: int) -> bool:
	if not w.rooms_on or not ("beacon" in w.upgrades) or p < 0 or p >= w.players.size():
		return false
	var s := w.player_ship(p)
	if s == null or bool(w.players[p].get("jumped", false)):
		return false
	var r := room_of(s.pos)
	return r != HOME and charted(w, r) >= 3 and hostiles(w, r) == 0


static func jump_home(w: SimWorld, s: SimShip) -> void:
	var a := room_of(s.pos)
	var to := Vector2(0, -520) + Vector2(float(s.owner) * 90.0, 0)
	var from := s.pos
	var riders: Array[SimShip] = []
	for o in w.ships:
		if o != s and o.alive and (o.id == s.tow or (o.kind == "drone" and o.mother == s.id) \
				or (o.kind == "wingman" and int(o.ai.get("leader", -1)) == s.owner)):
			riders.append(o)
	s.pos = to
	s.vel = Vector2.ZERO
	s.gate_until = w.tick + int(GATE_COOLDOWN * SimWorld.TICK_RATE)
	for o in riders:
		o.pos = to + (o.pos - from).limit_length(260.0)
		o.vel = Vector2.ZERO
	w.players[s.owner]["jumped"] = true
	w.events.append({"t": "gate", "ship": s.id, "player": s.owner, "from": from, "pos": to, "room": key(HOME)})
	w.events.append({"t": "jump_home", "player": s.owner, "room": key(a)})
	_enter(w, s.owner, HOME)
