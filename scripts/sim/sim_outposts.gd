## Outposts: fixed gun platforms in some deeper sectors, each with a vault of scrap
## and plans for a new part. Destroyed ones are remembered in SimWorld.forts_dead.
class_name SimOutposts
extends RefCounted


## Some deeper sectors hold an outpost: a fixed gun platform with a vault of scrap.
static func exists(world: SimWorld, sc: Vector2i) -> bool:
	if world.rooms_on:
		# A raider nest's outpost sits in the sector at the room's middle.
		var rr := SimRooms.room_of((Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR)
		var mid := SimRooms.center(rr)
		return SimRooms.theme(world, rr) == "nest" and sc == Vector2i(int(floor(mid.x / SimWorld.SECTOR)), int(floor(mid.y / SimWorld.SECTOR))) \
			and not (("%d,%d" % [sc.x, sc.y]) in world.forts_dead)
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	if world.danger_at(center) < 1.3 or (center - world.boss_pos).length() < 3600.0:
		return false
	if ("%d,%d" % [sc.x, sc.y]) in world.forts_dead:
		return false
	for p in world.ace_pos:
		if (p - center).length() < SimWorld.SECTOR * 1.2:
			return false
	return SimRng.hash3(world.seed_value ^ 0xF0F7, sc.x, sc.y) % 12 == 0


static func alive(world: SimWorld, sc: Vector2i) -> bool:
	for o in world.ships:
		if o.alive and o.kind == "outpost" and o.sector == sc:
			return true
	return false


static func spawn(world: SimWorld, sc: Vector2i, srng: SimRng, faction: String) -> SimShip:
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	var tier := world.danger_at(center)
	var design := EnemyDesigner.fort(srng, tier, faction)
	var s := world._spawn_ship(design, center, Vector2(0, -1), 1, "outpost")
	s.tier = tier + 0.5
	s.sector = sc
	s.home = center
	s.faction = faction
	s.name = "%s outpost" % EnemyDesigner.FACTIONS[faction].name
	s.ai = {"target": -1, "pref": 0.0, "range": 0.0, "orbit": 1.0}
	for c in s.cells:
		var w := s.weapon(c)
		if not w.is_empty():
			s.ai.range = maxf(float(s.ai.range), float(w.get("range", 500.0)))
		s.cells[c].hp = float(s.cells[c].hp) * 1.6
		s.cells[c].max = float(s.cells[c].max) * 1.6
	s.scrap = int(70.0 + 55.0 * tier)
	var options: Array = []
	for id in EnemyDesigner.parts_for_tier(tier + 0.7):
		if id in Parts.ORDER and not (id in world.unlocks):
			options.append(id)
	if options.is_empty():
		s.scrap = int(s.scrap * 1.4)
	else:
		s.blueprint = srng.pick(options)
	# Clear the rocks it sits on.
	for rk in world.rocks_near(center, s.radius + 120.0):
		rk.alive = false
		world._rocks_dirty = true
	return s


## An outpost can't move: it turns its guns on whoever comes in range.
static func think(world: SimWorld, s: SimShip) -> void:
	s.clear_controls()
	s.vel = Vector2.ZERO
	s.turning = 0.0
	var tgt := world.get_ship(s.ai.get("target", -1))
	var reach := float(s.ai.get("range", 600.0)) + 150.0
	if tgt != null and (not tgt.alive or (tgt.pos - s.pos).length() > reach + 400.0):
		tgt = null
		s.ai["target"] = -1
	if tgt == null and (world.tick + s.id) % 20 == 0:
		var id := world._nearest_enemy_to(s.pos, 0, reach)
		if id >= 0:
			s.ai["target"] = id
			tgt = world.get_ship(id)
			world.events.append({"t": "alert", "ship": s.id, "pos": s.pos})
	s.target_id = tgt.id if tgt != null else -1
	s.fire = tgt != null and (tgt.pos - s.pos).length() < reach + tgt.radius
