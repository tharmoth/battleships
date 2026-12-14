## Distress calls: now and then a freighter out in the dark is jumped by raiders.
## Drive them off while it still flies and the grateful crew pays in scrap (and
## sometimes a blueprint). Lose it and the call goes quiet. Nothing here is saved:
## a call in progress simply ends with the session.
class_name SimDistress
extends RefCounted

## The freighter: a fat hold between two engines, with a little reactor.
const FREIGHTER := {
	Vector2i(0, -2): "hull", Vector2i(-1, -1): "hull", Vector2i(0, -1): "battery", Vector2i(1, -1): "hull",
	Vector2i(-1, 0): "hull", Vector2i(0, 0): "bridge", Vector2i(1, 0): "hull",
	Vector2i(-1, 1): "hull", Vector2i(0, 1): "reactor", Vector2i(1, 1): "hull",
	Vector2i(-1, 2): "engine", Vector2i(1, 2): "engine",
}
const SECTOR := Vector2i(999997, 999997)
## First call this long into a session, then one every few minutes.
const FIRST := 150.0
const GAP_MIN := 170.0
const GAP_MAX := 300.0
## The call ends if nobody comes within this long.
const TIMEOUT := 110.0


static func _ticks(seconds: float) -> int:
	return int(seconds * SimWorld.TICK_RATE)


## Called every 30 ticks.
static func step(world: SimWorld) -> void:
	var d: Dictionary = world.distress
	if d.is_empty():
		_maybe_start(world)
		return
	var civ := world.get_ship(int(d.civ))
	if d.state == "saved":
		# The freighter limps home; forget it once it is there or out of sight.
		if civ == null or civ.pos.length() < SimWorld.DOCK_RADIUS + 200.0 or _far_from_everyone(world, civ.pos, SimWorld.DESPAWN_DIST):
			if civ != null:
				world._remove_ship(civ)
			_finish(world)
		return
	if civ == null:
		world.events.append({"t": "distress_lost", "pos": Vector2(d.x, d.y)})
		_finish(world)
		return
	var left := 0
	for id in d.raiders:
		var r := world.get_ship(int(id))
		if r != null and r.alive:
			left += 1
	if civ.pos.length() < SimWorld.SAFE_RADIUS:
		# It made it under the station's guns on its own.
		world._remove_ship(civ)
		world.events.append({"t": "distress_lost", "pos": civ.pos, "quiet": true})
		_finish(world)
		return
	if left == 0:
		if _far_from_everyone(world, civ.pos, 2000.0):
			# The raiders drifted off (nobody was near); so does the freighter.
			world._remove_ship(civ)
			_finish(world)
		else:
			_reward(world, civ)
		return
	if world.tick >= int(d.until) and _far_from_everyone(world, civ.pos, 1600.0):
		# Nobody came. The raiders finish the job off-screen.
		for id in d.raiders:
			var r := world.get_ship(int(id))
			if r != null:
				world._remove_ship(r)
		world._remove_ship(civ)
		world.events.append({"t": "distress_lost", "pos": Vector2(d.x, d.y), "quiet": true})
		_finish(world)


static func _maybe_start(world: SimWorld) -> void:
	if world.distress_next < 0:
		world.distress_next = world.tick + _ticks(FIRST)
		return
	if world.tick < world.distress_next:
		return
	# Pick a captain out in the black to hear it.
	var who: SimShip = null
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and world.danger_at(s.pos) >= 0.8:
			who = s
			break
	if who == null:
		world.distress_next = world.tick + _ticks(20.0)
		return
	var rng := world.rng
	var out := who.pos.normalized()
	var dir := VMath.rotate(out, rng.range_f(-1.4, 1.4))
	var at := who.pos + dir * rng.range_f(1000.0, 1400.0)
	if world.rooms_on:
		at = SimRooms.fit(at, 450.0)
	if at.length() < SimWorld.SAFE_RADIUS + 900.0 or world.rock_at(at, 120.0) != null:
		world.distress_next = world.tick + _ticks(15.0)
		return
	world.distress_next = world.tick + _ticks(rng.range_f(GAP_MIN, GAP_MAX))
	var tier := world.danger_at(at)
	var civ := world._spawn_ship(FREIGHTER, at, VMath.rotate(Vector2(0, -1), rng.range_f(0.0, 6.28)), 0, "civilian")
	civ.owner = -1
	civ.name = rng.pick(["Patient Mule", "Kettle Run", "Old Margarite", "Saltwater Sue", "Brass Hen", "Long Tuesday", "Second Chance", "Quiet Ox"])
	civ.tier = tier
	for c in civ.cells:
		civ.cells[c].hp = float(civ.cells[c].hp) * 3.5
		civ.cells[c].max = float(civ.cells[c].max) * 3.5
	var faction := world.faction_at(Vector2i(int(floor(at.x / SimWorld.SECTOR)), int(floor(at.y / SimWorld.SECTOR))))
	var n := 2 if tier < 1.8 else 3
	var raiders: Array = []
	var a0 := rng.range_f(0.0, 6.28)
	for k in n:
		var design := EnemyDesigner.build(rng, int(SimWorld.enemy_budget(tier) * 0.8), tier, "raider", faction)
		var p := at + VMath.rotate(Vector2(0, -1), a0 + 2.1 * float(k)) * rng.range_f(420.0, 560.0)
		var r := world._spawn_enemy(design, p, "raider", tier, SECTOR)
		r.faction = faction
		r.ai["target"] = civ.id
		r.ai["hunt"] = true
		raiders.append(r.id)
	world.distress = {"civ": civ.id, "raiders": raiders, "until": world.tick + _ticks(TIMEOUT),
		"x": at.x, "y": at.y, "state": "active", "name": civ.name}
	world.events.append({"t": "distress", "pos": at, "name": civ.name, "player": who.owner})


static func _reward(world: SimWorld, civ: SimShip) -> void:
	var d: Dictionary = world.distress
	var tier := civ.tier
	var value := int(70.0 + 45.0 * tier)
	world._drop_scrap(civ.pos, civ.vel, value)
	var part := ""
	if world.rng.chance(0.45):
		var options: Array = []
		for id in EnemyDesigner.parts_for_tier(tier + 0.5):
			if id in Parts.ORDER and not (id in world.unlocks):
				options.append(id)
		if not options.is_empty():
			part = world.rng.pick(options)
			var bp := SimPickup.new()
			bp.id = world.next_id
			world.next_id += 1
			bp.kind = "blueprint"
			bp.part = part
			bp.pos = civ.pos
			bp.vel = civ.vel * 0.5
			bp.ttl = 120.0
			world.pickups.append(bp)
	d.state = "saved"
	world.events.append({"t": "distress_saved", "pos": civ.pos, "name": civ.name, "scrap": value, "part": part})


static func _finish(world: SimWorld) -> void:
	world.distress = {}


static func _far_from_everyone(world: SimWorld, p: Vector2, dist: float) -> bool:
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and (s.pos - p).length() < dist:
			return false
	return true


## The freighter runs from the nearest raider, edging toward home; once saved it heads straight in.
static func think(world: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	var home := -s.pos.normalized() if s.pos.length() > 1.0 else Vector2(0, -1)
	var want := home
	if world.distress.get("state", "") != "saved":
		var nearest: SimShip = null
		var bd := 900.0 * 900.0
		for o in world.ships:
			if o.alive and o.team == 1:
				var dd := (o.pos - s.pos).length_squared()
				if dd < bd:
					bd = dd
					nearest = o
		if nearest != null:
			want = ((s.pos - nearest.pos).normalized() + home * 0.6).normalized()
		s.thrust = 0.3 if s.f.dot(want) > 0.3 else 0.1
	else:
		s.thrust = 0.8 if s.f.dot(want) > 0.5 else 0.15
	s.face = want
