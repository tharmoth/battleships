## Raids on Kestrel-9: every so often, once a captain has made a name for themselves,
## a raiding party comes for the station while a captain is flying nearby. Unlike
## other raiders they'll cross the ring, so the station's guns join the fight. Drive
## them all off (or kill them) while someone is near home and the station pays a
## bounty into the bank. If nobody stays to fight, they simply move on. Nothing here
## is saved: a raid in progress ends with the session.
class_name SimRaid
extends RefCounted

const SECTOR := Vector2i(999993, 999993)
## First raid this long into a session (once the crew has kills), then one every so often.
const FIRST := 420.0
const GAP_MIN := 540.0
const GAP_MAX := 840.0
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
	var left := 0
	for id in r.ids:
		var s := world.get_ship(int(id))
		if s != null and s.alive:
			left += 1
	if left > 0:
		return
	# All gone: killed, or drifted off because nobody was near.
	if _defender(world) != null:
		var bounty := int(r.bounty)
		world.bank += bounty
		world.events.append({"t": "raid_over", "bounty": bounty, "n": r.ids.size()})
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
	var sc := Vector2i(int(floor(center.x / SimWorld.SECTOR)), int(floor(center.y / SimWorld.SECTOR)))
	var faction := world.faction_at(sc)
	var ids: Array = []
	for k in n:
		var p := center + VMath.rotate(Vector2(0, -1), a0 + 1.3 * float(k)) * rng.range_f(150.0, 320.0)
		if world.rock_at(p, 60.0) != null:
			p = center + VMath.rotate(Vector2(0, -1), a0) * float(k + 1) * 140.0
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
	var bounty := int(50.0 + float(n) * (25.0 + 20.0 * tier))
	world.raid = {"ids": ids, "bounty": bounty}
	world.events.append({"t": "raid", "pos": center, "n": n, "faction": faction, "bounty": bounty})
