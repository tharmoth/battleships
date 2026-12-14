## Raids on Kestrel-9: every so often, once a captain has made a name for themselves,
## a raiding party comes for the station while a captain is flying nearby. Unlike
## other raiders they'll cross the ring, so the station's guns join the fight. Drive
## them off while someone is near home and the station pays a bounty into the bank,
## a share for each raider actually killed. If every captain docks or dies, the raiders
## loot what they can and pull out. Nothing here is saved: a raid in progress ends
## with the session.
class_name SimRaid
extends RefCounted

const SECTOR := Vector2i(999993, 999993)
## First raid this long into a session (once the crew has kills), then one every so often.
const FIRST := 420.0
const GAP_MIN := 540.0
const GAP_MAX := 840.0
## A raid that drags on this long ends: whoever is left pulls out.
const LIMIT := 210.0
## Captains this close to home are "defending".
const NEAR := 3200.0


static func _ticks(seconds: float) -> int:
	return int(seconds * SimWorld.TICK_RATE)


## Called every 30 ticks.
static func step(world: SimWorld) -> void:
	if world.arena:
		return
	var r: Dictionary = world.raid
	if r.is_empty():
		_maybe_start(world)
		return
	var flying := false
	for i in world.players.size():
		if world.player_ship(i) != null:
			flying = true
	var left := 0
	for id in r.ids:
		var s := world.get_ship(int(id))
		if s != null and s.alive:
			left += 1
	# Every raider down: pay out even if the captain docked the moment the last one died
	# (but not for raiders simply forgotten while everyone was far away).
	if left == 0:
		if _defender(world) != null or world.tick - int(r.get("last_kill", -100000)) < 120:
			_pay(world, r)
		else:
			world.events.append({"t": "raid_gone"})
			world.raid = {}
		return
	if not flying:
		# Nobody out to stop them: they strip the docking ring and jump away.
		for id in r.ids:
			var s := world.get_ship(int(id))
			if s != null and s.alive:
				world._remove_ship(s)
		world.raid = {}
		world.events.append({"t": "raid_gone"})
		return
	if left > 0 and world.tick < int(r.get("until", 0)):
		return
	# Time's up for stragglers (a crippled raider adrift out of the guns' reach): they limp off.
	if left > 0:
		for id in r.ids:
			var s := world.get_ship(int(id))
			if s != null and s.alive:
				world._remove_ship(s)
	if _defender(world) != null:
		_pay(world, r)
	else:
		world.events.append({"t": "raid_gone"})
		world.raid = {}


## The raid is over: only kills earn the bounty; raiders that drifted off pay nothing.
static func _pay(world: SimWorld, r: Dictionary) -> void:
	var killed := int(r.get("killed", 0))
	if killed > 0:
		var bounty := int(r.bounty) * killed / maxi(r.ids.size(), 1)
		world.bank += bounty
		world.totals.raids = int(world.totals.get("raids", 0)) + 1
		world.events.append({"t": "raid_over", "bounty": bounty, "n": killed})
	else:
		world.events.append({"t": "raid_gone"})
	world.raid = {}


## A captain flying near home, or null.
static func _defender(world: SimWorld) -> SimShip:
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and s.pos.length() < NEAR:
			return s
	return null


static func _maybe_start(world: SimWorld) -> void:
	if world.raid_next < 0:
		world.raid_next = world.tick + _ticks(FIRST)
		return
	if world.tick < world.raid_next:
		return
	var who := _defender(world)
	if who == null or int(world.totals.kills) < 8 or world.boss_pos.length() < NEAR + 2000.0 or not world.escort.is_empty():
		world.raid_next = world.tick + _ticks(25.0)
		return
	var rng := world.rng
	world.raid_next = world.tick + _ticks(rng.range_f(GAP_MIN, GAP_MAX))
	# Sized to the captain's ship: a raid is a fight, not a slaughter either way.
	var fit := SimWorld.fit_tier(ShipDesign.cost(world.players[maxi(who.owner, 0)].design))
	var tier := clampf(0.8 + float(fit) * 0.45, 0.8, 3.4)
	var n := 3 + mini(world.boss_level, 2)
	var a0 := rng.range_f(0.0, 6.28)
	var center := VMath.rotate(Vector2(0, -1), a0) * 2500.0
	if world.rooms_on:
		# They come in through one of home's gates.
		center = SimRooms.entry(world, SimRooms.HOME, rng)[0]
	var sc := Vector2i(int(floor(center.x / SimWorld.SECTOR)), int(floor(center.y / SimWorld.SECTOR)))
	var faction := world.faction_at(sc)
	var ids: Array = []
	for k in n:
		var p := center + VMath.rotate(Vector2(0, -1), a0 + 1.3 * float(k)) * rng.range_f(150.0, 320.0)
		for attempt in 6:
			if world.rock_at(p, 60.0) == null:
				break
			p = center + VMath.rotate(Vector2(0, -1), a0 + 1.3 * float(k) + 0.9 * float(attempt + 1)) * (220.0 + 90.0 * float(attempt))
		if world.rock_at(p, 60.0) != null:
			continue
		var design := EnemyDesigner.build(rng, int(SimWorld.enemy_budget(tier) * 0.8), tier, "raider", faction)
		var tries := 0
		while int(ShipDesign.stats(design).weapons) == 0 and tries < 6:
			tries += 1
			design = EnemyDesigner.build(rng, int(SimWorld.enemy_budget(tier) * 0.8) + 12 * tries, tier, "raider", faction)
		var s := world._spawn_enemy(design, p, "raider", tier, SECTOR)
		s.faction = faction
		s.ai["target"] = who.id
		s.ai["hunt"] = true
		s.ai["raid"] = true
		s.home = Vector2.ZERO
		ids.append(s.id)
	if ids.is_empty():
		return
	var bounty := int(50.0 + float(ids.size()) * (25.0 + 20.0 * tier))
	world.raid = {"ids": ids, "bounty": bounty, "until": world.tick + _ticks(LIMIT)}
	world.events.append({"t": "raid", "pos": center, "n": ids.size(), "faction": faction, "bounty": bounty})
