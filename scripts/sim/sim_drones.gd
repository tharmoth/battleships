## Drone bays: each keeps a small escort drone in the air for its mother ship.
## Captains' drones guard them; raider carriers launch theirs once in a fight.
class_name SimDrones
extends RefCounted


## The little ship each drone bay keeps in the air: a gun, a bridge and an engine.
const DESIGN := {Vector2i(0, -1): "cannon", Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine"}
const REBUILD := 8.0


## Launches drones for ships with bays and retires drones whose mother is gone.
static func step(world: SimWorld) -> void:
	var count := {}
	var orphans: Array[SimShip] = []
	for s in world.ships:
		if s.kind != "drone" or not s.alive:
			continue
		var mom := world.get_ship(s.mother)
		if mom == null or not mom.alive:
			orphans.append(s)
		else:
			count[s.mother] = int(count.get(s.mother, 0)) + 1
	for s in orphans:
		world._remove_ship(s)
	var launch: Array[SimShip] = []
	for s in world.ships:
		if not s.alive or s.kind == "drone" or s.kind == "wreck":
			continue
		var want: int = s.stats.get("drones", 0)
		if want <= 0:
			continue
		# Raider carriers launch only once they are in a fight, and keep two up at most
		# (a carrier Dreadnought keeps up to four).
		if s.team == 1:
			if int(s.ai.get("target", -1)) == -1:
				continue
			want = mini(want, 4 if s.kind == "boss" else 2)
		s.drone_wait -= SimWorld.DT
		if int(count.get(s.id, 0)) < want and s.drone_wait <= 0.0:
			launch.append(s)
	for s in launch:
		s.drone_wait = REBUILD
		var bay := Vector2i.ZERO
		for c in s.cells:
			if s.cells[c].id == "drone_bay":
				bay = c
				break
		var d := world._spawn_ship(DESIGN, s.cell_world(bay), s.f, s.team, "drone")
		d.owner = s.owner
		d.mother = s.id
		d.faction = s.faction
		d.tier = 2.5 if s.team == 0 else s.tier
		d.vel = s.vel
		for c in d.cells:
			d.cells[c].hp = float(d.cells[c].hp) * 0.35
			d.cells[c].max = float(d.cells[c].max) * 0.35
		world.events.append({"t": "drone", "pos": d.pos, "ship": d.id, "mother": s.id})


## Drones go for the enemy nearest their mother, else fly a loose ring around her.
static func think(world: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	var mom := world.get_ship(s.mother)
	if mom == null:
		return
	var best: SimShip = null
	if s.team == 1:
		# A raider's drones go for whoever their carrier is fighting.
		best = world.get_ship(int(mom.ai.get("target", -1)))
		if best != null and not best.alive:
			best = null
	else:
		var bd := 700.0 * 700.0
		for o in world.ships:
			if o.alive and o.team != s.team and o.kind != "wreck":
				var d := (o.pos - mom.pos).length_squared()
				if d < bd:
					bd = d
					best = o
	var want: Vector2
	if best != null:
		s.target_id = best.id
		s.fire = true
		var off := s.pos - best.pos
		var ring := best.radius + 150.0
		want = best.pos + VMath.rotate(off.normalized() if off.length() > 1.0 else Vector2(0, -1), 0.5) * ring
	else:
		s.target_id = -1
		var a := float(world.tick % 3600) * 0.01 + float(s.id % 7)
		want = mom.pos + mom.vel * 0.3 + VMath.rotate(Vector2(0, -1), a) * (mom.radius + 70.0)
	var to := want - s.pos
	var dist := to.length()
	s.face = to / dist if dist > 4.0 else mom.f
	s.thrust = clampf(dist / 120.0, 0.0, 1.0) if s.f.dot(s.face) > 0.2 else 0.1
	s.boost = dist > 500.0
