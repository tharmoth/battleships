## Hired guns: the station's merc board lends a captain a wingman for one sortie.
## Hiring is a docked action paid from the bank; the merc launches beside the captain
## next time they fly, holds formation off their wing, joins any fight near them
## (the raider their missiles are locked on first), and goes home when they dock or
## die. The merc's ship is built like a raider's, from parts the station has on hand,
## so it grows as the captain's own ship does.
class_name SimWingman
extends RefCounted

const NAMES := ["Okafor", "Brandt", "Siu", "Varga", "Ilyin", "Mbeki", "Duarte", "Kaur", "Halloran", "Teo"]
## How far from the captain the merc will pick a fight.
const ENGAGE := 850.0
## Beyond this from the captain, the merc breaks off and comes back.
const TETHER := 1400.0


## The merc's build budget: a bit over half the captain's own ship, never tiny.
static func budget(world: SimWorld, p: int) -> int:
	return maxi(int(ShipDesign.cost(world.players[p].design) * 0.6), 150)


## What the board charges for one sortie.
static func fee(world: SimWorld, p: int) -> int:
	return fee_for(budget(world, p))


static func fee_for(b: int) -> int:
	return 40 + b / 4


static func hire(world: SimWorld, p: int) -> void:
	var pl: Dictionary = world.players[p]
	if world.arena or pl.state != "docked" or int(pl.get("wing", 0)) > 0:
		return
	# The merc is sized (and priced) to the ship the captain has now; "wing" keeps
	# that budget until launch.
	var b := budget(world, p)
	var f := fee_for(b)
	if world.bank < f:
		return
	world.bank -= f
	pl["wing"] = b
	world.totals.wings = int(world.totals.get("wings", 0)) + 1
	world.events.append({"t": "wing_hired", "player": p, "fee": f})


## Called when captain p launches: their hired merc launches with them.
static func on_launch(world: SimWorld, p: int, lead: SimShip) -> void:
	var pl: Dictionary = world.players[p]
	if int(pl.get("wing", 0)) <= 0:
		return
	var b := maxi(int(pl.wing), 150)
	pl["wing"] = 0
	var tier := clampf(float(b) / 200.0, 1.2, 4.0)
	# The board sends its best-armed merc of a few: corsair-built, quick and gun-heavy.
	var design := {}
	var best := -1.0
	for k in 5:
		var d := EnemyDesigner.build(world.rng, b, tier, "raider", "corsairs")
		var st := ShipDesign.stats(d)
		if int(st.weapons) > 0 and float(st.dps) > best:
			best = float(st.dps)
			design = d
	if design.is_empty():
		design = ShipDesign.starter()
	var side := VMath.right_of(lead.f)
	var s := world._spawn_ship(design, lead.pos + side * (lead.radius + 90.0) - lead.f * 40.0, lead.f, 0, "wingman")
	s.tier = 3.0
	# A tuned drive: always a little faster than the captain they fly with.
	var mine := float(lead.stats.get("top_speed", 400.0))
	var theirs := maxf(float(s.stats.get("top_speed", 400.0)), 1.0)
	s.drive = maxf(1.0, mine * 1.15 / theirs)
	s.vel = lead.vel
	s.name = NAMES[world.rng.range_i(0, NAMES.size() - 1)]
	var lo := 10000.0
	var hi := 0.0
	for c in s.cells:
		var w := Parts.weapon(s.cells[c].id)
		if w.is_empty() or w.get("auto", false):
			continue
		lo = minf(lo, float(w.get("reach", w.range)))
		hi = maxf(hi, float(w.range))
	if hi == 0.0:
		lo = 300.0
		hi = 300.0
	s.ai = {"leader": p, "target": -1, "pref": lo * 0.7, "range": hi, "orbit": 1.0 if world.rng.chance(0.5) else -1.0}
	world.events.append({"t": "wing_launch", "player": p, "ship": s.id, "name": s.name})


static func think(world: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	var p := int(s.ai.get("leader", -1))
	var lead := world.player_ship(p) if p >= 0 and p < world.players.size() else null
	if lead == null:
		# The captain docked or was lost: fly home and stand down.
		s.target_id = -1
		if s.pos.length() < SimWorld.DOCK_RADIUS + 200.0 or (p >= 0 and p < world.players.size() and world.players[p].state == "docked"):
			s.ai["home"] = true
		_fly_to(s, Vector2.ZERO, Vector2.ZERO)
		return
	var tgt := world.get_ship(int(s.ai.get("target", -1)))
	if tgt != null and (not tgt.alive or (tgt.pos - lead.pos).length() > ENGAGE * 1.5):
		tgt = null
	if (world.tick + s.id) % 15 == 0:
		# Whatever the captain has locked comes first, then the nearest threat to them.
		var lt := world.get_ship(lead.target_id)
		if lt != null and lt.alive and lt.team == 1 and lt.kind != "wreck" and (lt.pos - lead.pos).length() < ENGAGE:
			tgt = lt
		elif tgt == null:
			var bd := ENGAGE * ENGAGE
			for o in world.ships:
				if o.alive and o.team == 1 and o.kind != "wreck" and o.kind != "mine":
					var d := (o.pos - lead.pos).length_squared()
					if d < bd:
						bd = d
						tgt = o
	s.ai["target"] = tgt.id if tgt != null else -1
	if tgt == null or (s.pos - lead.pos).length() > TETHER:
		s.target_id = -1
		# Off the captain's right wing, a little behind.
		var slot := lead.pos + VMath.right_of(lead.f) * (lead.radius + s.radius + 70.0) - lead.f * (s.radius + 30.0)
		_fly_to(s, slot, lead.vel, lead.f)
		return
	s.target_id = tgt.id
	var to := tgt.pos - s.pos
	var dist := to.length()
	var dir := to / maxf(dist, 1.0)
	var pref: float = s.ai.get("pref", 300.0)
	var orbit: float = s.ai.get("orbit", 1.0)
	if dist > pref * 1.3:
		s.face = (tgt.pos + tgt.vel * 0.4 - s.pos).normalized()
		s.thrust = 1.0 if s.f.dot(s.face) > 0.5 else 0.25
	elif dist < pref * 0.65:
		s.face = (-dir + VMath.right_of(dir) * orbit * 0.6).normalized()
		s.thrust = 0.9 if s.f.dot(s.face) > 0.3 else 0.2
	else:
		s.face = (VMath.right_of(dir) * orbit + dir * ((dist - pref) / pref)).normalized()
		s.thrust = 0.75 if s.f.dot(s.face) > 0.4 else 0.2
	if (world.tick + s.id * 7) % 300 == 0:
		s.ai["orbit"] = -orbit
	s.fire = dist < float(s.ai.get("range", 500.0)) + tgt.radius + 60.0


## Every 30 ticks: mercs whose captain is home stand down (not mid-loop, so the
## ship list isn't changed while ships think).
static func step(world: SimWorld) -> void:
	var done: Array[SimShip] = []
	for s in world.ships:
		if s.kind == "wingman" and s.alive and s.ai.get("home", false):
			done.append(s)
	for s in done:
		world.events.append({"t": "wing_home", "player": int(s.ai.get("leader", -1)), "name": s.name, "pos": s.pos})
		world._remove_ship(s)


## Velocity-matching flight to a point that moves at `vel`; settles facing `rest`.
static func _fly_to(s: SimShip, at: Vector2, vel: Vector2, rest := Vector2.ZERO) -> void:
	var off := at - s.pos
	var want := vel + off.limit_length(600.0) * 1.2
	var dv := want - s.vel
	if dv.length() < 25.0 and off.length() < 60.0:
		s.face = rest if rest != Vector2.ZERO else s.f
		s.thrust = 0.0
		return
	s.face = dv.normalized()
	var dot := s.f.dot(s.face)
	s.thrust = clampf(dv.length() / 80.0, 0.0, 1.0) if dot > 0.6 else 0.05
	s.boost = off.length() > 700.0 and dot > 0.9 and s.energy > 10.0
