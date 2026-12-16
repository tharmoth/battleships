## Scavengers: little scrap thieves that work the space nearest the station.
## They don't fight (the ones a band farther out carry one gun); they race captains to
## floating scrap, follow a captain who is breaking rocks, and run full loads back to a
## cache in their sector. Shoot one and everything it stole spills out; break open the
## cache and you get the lot.
class_name SimScavengers
extends RefCounted

## Below this danger tier only scavengers fly; below ARMED_BAND, packs of armed
## scavengers share the space with lone raiders.
const BAND := 0.75
const ARMED_BAND := 1.5
## A room one gate from home holds one den: a cache and this many scavengers.
const DEN_CREW := 4
## Most a cache holds.
const CACHE_CAP := 240
## How far a scavenger looks for scrap, and how close a captain gets before it bolts.
const SNIFF := 900.0
const SHY := 240.0
## How far a scavenger trails a captain, waiting for something to fall out of a rock.
const TRAIL := 420.0
## How close a captain comes before an armed scavenger opens fire.
const SNAP := 380.0
## Seconds of cutting per piece of scrap chipped off a rock.
const MINE_EVERY := 1.6
## How far from its cache a scavenger goes to work a rock.
const WORK_REACH := 1100.0
## The speed a scavenger flies at on the way somewhere (m/s).
const CRUISE := 220.0

const UNARMED := [[0, -1, "intake"], [-1, -1, "cargo"], [0, 0, "bridge"], [1, 0, "hull"], [0, 1, "engine"]]
const ARMED := [[0, -1, "intake"], [-1, -1, "cargo"], [0, 0, "bridge"], [1, 0, "cannon"], [0, 1, "engine"]]
const CACHE := [[0, 0, "bridge"], [-1, 0, "cargo"], [1, 0, "cargo"], [0, -1, "cargo"], [0, 1, "cargo"],
	[-1, -1, "hull"], [1, -1, "hull"], [-1, 1, "hull"], [1, 1, "hull"]]


## Where the dens are, one gate out from home: 1 in the sector at a room's middle,
## 0 in the rest of such a room, -1 anywhere else (packs come as they come).
static func den(w: SimWorld, sc: Vector2i) -> int:
	if not w.rooms_on:
		return -1
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	var room := SimRooms.room_of(center)
	if SimRooms.ring(room) != 1:
		return -1
	var mid := SimRooms.center(room)
	var at := Vector2i(int(floor(mid.x / SimWorld.SECTOR)), int(floor(mid.y / SimWorld.SECTOR)))
	return 1 if sc == at else 0


## Fills a sector with a scavenger pack and its cache. Returns the ids it made.
static func spawn_pack(w: SimWorld, sc: Vector2i, srng: SimRng, tier: float, armed: bool, count: int) -> Array:
	var ids: Array = []
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	var spot := center + Vector2(srng.range_f(-500.0, 500.0), srng.range_f(-500.0, 500.0))
	for k in 12:
		if w.rock_at(spot, 90.0) == null and spot.length() > SimWorld.SAFE_RADIUS + 400.0:
			break
		spot = center + Vector2(srng.range_f(-500.0, 500.0), srng.range_f(-500.0, 500.0))
	var cache := w._spawn_enemy(ShipDesign.from_array(CACHE), spot, "cache", tier, sc)
	cache.ai = {}
	cache.vel = Vector2.ZERO
	cache.energy = 0.0
	cache.scrap = int(12.0 + tier * 18.0)
	cache.name = "Scavenger cache"
	ids.append(cache.id)
	for i in count:
		var d := ShipDesign.from_array(ARMED if armed and i == 0 else UNARMED)
		var at := spot + VMath.rotate(Vector2(0, -1), srng.range_f(0.0, 6.28)) * srng.range_f(120.0, 380.0)
		var s := w._spawn_enemy(d, at, "scavenger", tier, sc)
		s.faction = "scrappers"
		s.ai["cache"] = cache.id
		s.ai["mode"] = "forage"
		s.scrap = srng.range_i(2, 8)
		ids.append(s.id)
	return ids


## One scavenger's turn. It keeps working: races captains to loose scrap, trails a
## captain who is shooting (something always falls out), and otherwise flies out to
## a rock near its cache and cuts chips off it until the hold is full, then hauls the
## load home and goes back out.
static func think(w: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	var ai := s.ai
	ai.erase("mine_at")
	var hold := int(s.stats.get("hold", 0))
	var cache := w.get_ship(int(ai.get("cache", -1)))
	var armed := int(s.stats.get("weapons", 0)) > 0
	var captain := _nearest_captain(w, s.pos, 1400.0)
	var near := captain != null and (captain.pos - s.pos).length() < (SHY * 1.6 if s.hp_fraction() < 0.6 else SHY)
	if s.scrap >= hold or (near and not armed and s.scrap > hold / 2):
		ai["mode"] = "home"
	if cache == null or s.scrap <= 0:
		ai["mode"] = "forage"
	var goal := Vector2.INF
	var arrive := 0.0
	var look := Vector2.ZERO
	var scoop: SimPickup = null
	if ai.get("mode", "forage") == "home":
		var off := s.pos - cache.pos
		var reach := cache.radius + s.radius
		goal = cache.pos + (off.normalized() if off.length() > 1.0 else Vector2.UP) * (reach + 15.0)
		arrive = 10.0
		look = -off
		if off.length() < reach + 60.0:
			cache.scrap = mini(cache.scrap + s.scrap, CACHE_CAP)
			s.scrap = 0
			ai["mode"] = "forage"
			ai.erase("rock")
			ai.erase("rock_at")
	else:
		var p := _nearest_scrap(w, s, SNIFF) if s.scrap < hold else null
		if near and not armed and (p == null or (p.pos - s.pos).length() > (captain.pos - s.pos).length()):
			# Too close for comfort: off it goes, then circles back.
			goal = s.pos + (s.pos - captain.pos).normalized() * 400.0
			arrive = 200.0
		elif p != null:
			goal = p.pos - _mouth(s)
			arrive = 40.0
			scoop = p
		elif captain != null and captain.fire and (captain.pos - s.pos).length() < 1100.0:
			# A captain shooting: trail at a distance and wait for what falls out.
			var off2 := s.pos - captain.pos
			goal = captain.pos + off2.normalized() * TRAIL
			look = -off2
		else:
			var rk := _work_rock(w, s, cache)
			if rk != null:
				var out := s.pos - rk.pos
				var dir := out.normalized() if out.length() > 1.0 else Vector2.UP
				goal = rk.pos + dir * (rk.radius + s.radius + 22.0)
				look = -dir
				if (goal - s.pos).length() < 45.0 and s.vel.length() < 30.0 and s.scrap < hold:
					# Alongside: the cutter chips scrap off the rock.
					ai["mine_at"] = rk.pos + dir * rk.radius
					ai["mine_t"] = float(ai.get("mine_t", 0.0)) + SimWorld.DT
					if float(ai.mine_t) >= MINE_EVERY:
						ai["mine_t"] = float(ai.mine_t) - MINE_EVERY
						s.scrap = mini(s.scrap + 1, hold)
			else:
				# No rock in reach: drift round the cache, looking.
				var home := cache.pos if cache != null else s.home
				goal = home + VMath.rotate(Vector2(0, -320), float((w.tick / 300 + s.id) % 6)) * 1.0
				arrive = 30.0
	# An armed scavenger snaps at a captain who comes close, or who shot at it lately.
	if armed and captain != null:
		var dc := (captain.pos - s.pos).length()
		var provoked := s.last_hit_by == captain.id and s.calm < 6.0
		if dc < SNAP or (provoked and dc < SNAP * 1.6):
			s.target_id = captain.id
			s.fire = true
	if goal == Vector2.INF:
		return
	# Never into the station's guns.
	var step := (goal - s.pos).limit_length(300.0)
	if (s.pos + step).length() < SimWorld.SAFE_RADIUS + 150.0:
		goal = s.pos + s.pos.normalized() * 300.0 + VMath.right_of(s.pos.normalized()) * 200.0
		arrive = 60.0
	var want := goal - s.pos
	if scoop != null and want.length() < 220.0 and not s.fire:
		# The last stretch: nose on it, null the sideways drift and creep in slowly
		# enough for the intake to take it.
		var dir := want.normalized()
		var rel := s.vel - scoop.vel
		s.face = dir
		var closing := rel.dot(dir)
		var creep := clampf(want.length() * 0.45, 22.0, 90.0) if s.f.dot(dir) > 0.9 else 0.0
		s.thrust = clampf((creep - closing) / 40.0, -1.0, 1.0)
		s.strafe = clampf(-rel.dot(VMath.right_of(s.f)) / 30.0, -1.0, 1.0)
		return
	_fly(s, goal, arrive, look, scoop.vel if scoop != null else Vector2.ZERO)


## Flies to `goal`, arriving at `arrive` m/s (moving with `drift`), braking in time
## and taking off any sideways drift on the way, so it never circles its mark.
## Holding there, it turns to `look` (if given).
static func _fly(s: SimShip, goal: Vector2, arrive: float, look: Vector2, drift := Vector2.ZERO) -> void:
	var to := goal - s.pos
	var d := to.length()
	var mass := maxf(float(s.stats.get("mass", 1.0)), 0.5)
	var acc := maxf(float(s.stats.get("thrust_all", s.stats.get("thrust", 0.0))) / mass, 20.0)
	var speed := minf(CRUISE, sqrt(arrive * arrive + acc * 0.6 * d))
	var want := drift + (to / d * speed if d > 2.0 else Vector2.ZERO)
	var err := want - s.vel
	if err.length() < 6.0:
		if look.length_squared() > 1.0:
			s.face = look.normalized()
		return
	var dir := err.normalized()
	s.face = dir
	s.thrust = clampf((s.f.dot(dir) - 0.6) / 0.3, 0.0, 1.0) * clampf(err.length() / 30.0, 0.2, 1.0)
	s.strafe = clampf(err.dot(VMath.right_of(s.f)) / 30.0, -1.0, 1.0)


## The rock this scavenger works: the one it has, if it is still there and near its
## cache, else one of the rocks round the cache (each scavenger its own).
static func _work_rock(w: SimWorld, s: SimShip, cache: SimShip) -> SimRock:
	var home := cache.pos if cache != null else s.home
	var id := int(s.ai.get("rock", -1))
	if id >= 0:
		for rk in w.rocks_near(s.ai.get("rock_at", home), 4.0):
			if rk.id == id and rk.alive:
				return rk
	var near := w.rocks_near(home, WORK_REACH)
	var opts: Array[SimRock] = []
	for rk in near:
		if rk.alive and rk.radius >= 22.0 and (rk.pos.length() > SimWorld.SAFE_RADIUS + 200.0):
			opts.append(rk)
	if opts.is_empty():
		s.ai.erase("rock")
		s.ai.erase("rock_at")
		return null
	var pick: SimRock = opts[(s.id * 7 + int(w.tick / 1800)) % opts.size()]
	s.ai["rock"] = pick.id
	s.ai["rock_at"] = pick.pos
	s.ai["mine_t"] = 0.0
	return pick


## Where the intake sits, relative to the ship's centre.
static func _mouth(s: SimShip) -> Vector2:
	for c in s.cells:
		if s.cells[c].id == "intake":
			return s.cell_world(c) - s.pos
	return s.f * s.radius


static func _nearest_scrap(w: SimWorld, s: SimShip, r: float) -> SimPickup:
	var best: SimPickup = null
	var bd := r * r
	for p in w.pickups:
		if p.kind != "scrap" or p.pos.length() < SimWorld.SAFE_RADIUS + 100.0:
			continue
		var d := (p.pos - s.pos).length_squared()
		if d < bd:
			bd = d
			best = p
	return best


static func _nearest_captain(w: SimWorld, at: Vector2, r: float) -> SimShip:
	var best: SimShip = null
	var bd := r * r
	for o in w.ships:
		if o.alive and o.team == 0 and (o.kind == "player" or o.kind == "wingman"):
			var d := (o.pos - at).length_squared()
			if d < bd:
				bd = d
				best = o
	return best


## A cache just sits there.
static func hold_still(s: SimShip) -> void:
	s.clear_controls()
	s.vel = Vector2.ZERO
