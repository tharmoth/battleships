## Escort jobs: a freighter leaves the station with the next captain to launch and
## crawls out to a jump point, waiting whenever its escort strays. Raiders jump it
## twice on the way. Get it there and the job is done; lose it and it tries again
## on the next launch. Like a distress call, an escort in progress isn't saved.
class_name SimEscort
extends RefCounted

## Ambushers' own sector tag: not the arena's, so they leave once nobody is near.
const SECTOR := Vector2i(999995, 999995)
## The freighter holds position while no captain is this close.
const WAIT := 750.0
## Ambushes come once it is this far along the route.
const AMBUSH := [0.45, 0.8]
const ARRIVE := 220.0
## Its cruising speed: slow enough to guard, fast enough not to bore.
const CRUISE := 95.0
const NAMES := ["Iron Psalm", "Dutiful Ann", "Red Ledger", "Gannet", "Cold Comfort", "Mother Hubbard", "Tin Lantern", "Low Tide"]


static func job_active(world: SimWorld) -> bool:
	var c: Dictionary = world.contract
	return c.get("kind", "") == "escort" and int(c.have) < int(c.need)


static func destination(world: SimWorld) -> Vector2:
	return Vector2(float(world.contract.get("x", 0.0)), float(world.contract.get("y", 0.0)))


## Called every 30 ticks.
static func step(world: SimWorld) -> void:
	var e: Dictionary = world.escort
	if not job_active(world):
		if not e.is_empty():
			_stand_down(world)
		return
	if e.is_empty():
		_maybe_start(world)
		return
	var civ := world.get_ship(int(e.civ))
	if civ == null or not civ.alive:
		world.events.append({"t": "escort_lost", "name": str(e.name)})
		world.escort = {}
		return
	var anyone := false
	for i in world.players.size():
		if world.player_ship(i) != null:
			anyone = true
	if not anyone:
		# Its escort went home: it turns back and waits for the next launch.
		world.events.append({"t": "escort_recalled", "name": str(e.name)})
		_stand_down(world)
		return
	var dest := destination(world)
	if (dest - civ.pos).length() < ARRIVE:
		world.events.append({"t": "escort_done", "name": str(e.name), "pos": civ.pos})
		world._remove_ship(civ)
		world.escort = {}
		SimContracts.progress(world, 1)
		return
	var stage := int(e.stage)
	var frac := 1.0 - (dest - civ.pos).length() / maxf(dest.length(), 1.0)
	# Raiders strike out in the black, and only once its escort is alongside.
	if stage < AMBUSH.size() and frac > float(AMBUSH[stage]) and civ.pos.length() > SimWorld.SAFE_RADIUS + 400.0 \
			and not SimDistress._far_from_everyone(world, civ.pos, WAIT):
		e.stage = stage + 1
		_ambush(world, civ, dest)


static func _maybe_start(world: SimWorld) -> void:
	# A freighter only sets out with a captain who has just launched.
	if not world.escort_ready:
		return
	# Not into the middle of a raid: the freighter waits until the ring is clear.
	if not world.raid.is_empty():
		return
	var who: SimShip = null
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and s.pos.length() < SimWorld.SAFE_RADIUS:
			who = s
			break
	if who == null:
		return
	var dest := destination(world)
	var at := who.pos + dest.normalized().orthogonal() * 170.0
	var civ := world._spawn_ship(SimDistress.FREIGHTER, at, dest.normalized(), 0, "civilian")
	civ.owner = -1
	civ.name = str(world.rng.pick(NAMES))
	civ.tier = SimWorld.tier_at(dest)
	for c in civ.cells:
		civ.cells[c].hp = float(civ.cells[c].hp) * 2.5
		civ.cells[c].max = float(civ.cells[c].max) * 2.5
	world.escort = {"civ": civ.id, "stage": 0, "name": civ.name}
	world.escort_ready = false
	world.events.append({"t": "escort_start", "name": civ.name, "player": who.owner})


static func _ambush(world: SimWorld, civ: SimShip, dest: Vector2) -> void:
	var rng := world.rng
	var tier := maxf(SimWorld.tier_at(civ.pos), 0.8)
	var sc := Vector2i(int(floor(civ.pos.x / SimWorld.SECTOR)), int(floor(civ.pos.y / SimWorld.SECTOR)))
	var faction := world.faction_at(sc)
	var ahead := (dest - civ.pos).normalized()
	# The second strike closes in from behind.
	if int(world.escort.stage) == 2:
		ahead = -ahead
	var n := 3 if tier < 1.8 else 4
	for k in n:
		var design := EnemyDesigner.build(rng, int(SimWorld.enemy_budget(tier)), tier, "raider", faction)
		var side := VMath.rotate(ahead, (float(k) - float(n - 1) * 0.5) * 0.8)
		var at := civ.pos + side * rng.range_f(560.0, 680.0)
		for tries in 4:
			if world.rock_at(at, 90.0) == null:
				break
			at = civ.pos + VMath.rotate(side, 0.35 * float(tries + 1)) * 620.0
		var r := world._spawn_enemy(design, at, "raider", tier, SECTOR)
		r.faction = faction
		r.ai["target"] = civ.id
		r.ai["hunt"] = true
	world.events.append({"t": "escort_ambush", "name": civ.name, "pos": civ.pos, "faction": faction})


static func _stand_down(world: SimWorld) -> void:
	var civ := world.get_ship(int(world.escort.get("civ", -1)))
	if civ != null:
		world._remove_ship(civ)
	world.escort = {}


static func is_escort(world: SimWorld, s: SimShip) -> bool:
	return s.id == int(world.escort.get("civ", -1))


## Heads for the jump point at a freighter's crawl, holding still while no captain is near.
static func think(world: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	var want := (destination(world) - s.pos).normalized()
	var near := false
	for i in world.players.size():
		var p := world.player_ship(i)
		if p != null and (p.pos - s.pos).length() < WAIT:
			near = true
	# Match a target velocity: cruise toward the jump point, or hold still.
	var goal := want * CRUISE if near else Vector2.ZERO
	var dv := goal - s.vel
	if dv.length() < 8.0:
		s.face = want
		return
	# Steer round rocks here, not after, so the thrust check sees the real heading.
	s.face = world.steer_around_rocks(s.pos, s.radius, dv.normalized())
	if s.f.dot(s.face) > 0.75:
		s.thrust = clampf(dv.length() / 60.0, 0.15, 0.6)
	elif near:
		s.thrust = 0.12
