## Arena: a quick-play mode beside the campaign. Every part is unlocked, the bank
## starts with enough for a real ship, and raiders come in ever-harder waves for
## whoever is out past the station ring. Clearing a wave pays a bonus into the bank,
## so you can dock and refit between waves. Three ships per run; then it's over.
class_name SimArena
extends RefCounted

const SECTOR := Vector2i(999996, 999996)
const START_BANK := 450
const LIVES := 3
## Seconds between one wave dying and the next jumping in.
const BREAK := 7.0
const FACTION_ORDER := ["scrappers", "corsairs", "bastion"]
## Daily challenge rules: one a day, in turn. "ban" parts are struck off the yard's
## list (and raiders never drop their plans); "bank" replaces the starting bank.
const DAILY_RULES := [
	{"name": "Standard issue", "text": "Every part on the list, the usual bank."},
	{"name": "Gunline", "text": "No missiles, rockets or drone bays.", "ban": ["missile", "rocket", "drone_bay"]},
	{"name": "Paper hulls", "text": "No armor, plating or shields.", "ban": ["armor", "plate", "shield"]},
	{"name": "Lean times", "text": "Half the usual bank to start.", "bank": 225},
	{"name": "Knife fight", "text": "No railguns, lasers or missiles. Get close.", "ban": ["railgun", "laser", "missile"]},
	{"name": "War chest", "text": "Twice the bank, but no repair bays.", "bank": 900, "ban": ["repair"]},
	{"name": "Ballistics", "text": "No lasers, ion cannons or shields.", "ban": ["laser", "ion", "shield"]},
]


static func setup(world: SimWorld) -> void:
	world.arena = true
	world.perks.clear()
	world.perk_offer.clear()
	world.unlocks = Parts.ORDER.duplicate()
	world.bank = START_BANK
	world.contract = {}
	world.ace_pos.clear()
	world.boss_defeated = true
	world.boss_return = -1
	world.wave = 0
	world.wave_next = -1
	# Three ships, and two more for each extra captain.
	world.lives = LIVES + 2 * maxi(world.players.size() - 1, 0)


## The rule for a day number (days since the Unix epoch).
static func daily_rule(day: int) -> Dictionary:
	return DAILY_RULES[posmod(day, DAILY_RULES.size())]


## The seed everyone gets on a given day.
static func daily_seed(day: int) -> int:
	return int((day * 2654435761 + 977) & 0x7FFFFFFF)


## An arena run with the day's rule applied.
## label names the day for people (a date); it defaults to the day number.
static func setup_daily(world: SimWorld, day: int, label := "") -> void:
	setup(world)
	var rule := daily_rule(day)
	world.banned = (rule.get("ban", []) as Array).duplicate()
	world.rule_text = "DAILY CHALLENGE · %s\n%s: %s" % [label if label != "" else "#%d" % day, rule.name, rule.text]
	for id in world.banned:
		world.unlocks.erase(id)
	world.bank = int(rule.get("bank", START_BANK))
	# Starter ships lose any struck-off parts: plain hull in their place.
	for pl in world.players:
		var d: Dictionary = pl.design
		for c in d.keys():
			if d[c] in world.banned:
				d[c] = "hull"


static func tier(wave: int) -> float:
	return minf(0.6 + 0.32 * float(wave), 6.0)


static func count(wave: int) -> int:
	return mini(2 + wave / 2, 7)


static func bonus(wave: int) -> int:
	return 40 + 25 * wave


## Enemies still alive in the current wave.
static func left(world: SimWorld) -> int:
	var n := 0
	for s in world.ships:
		if s.alive and s.team == 1 and s.sector == SECTOR:
			n += 1
	return n


## Called every 30 ticks.
static func step(world: SimWorld) -> void:
	if world.lives <= 0:
		return
	if left(world) > 0:
		_keep_hunting(world)
		return
	if world.wave_next < 0:
		if world.wave > 0:
			var b := bonus(world.wave)
			world.bank += b
			world.events.append({"t": "wave_clear", "wave": world.wave, "bonus": b})
		world.wave_next = world.tick + int(BREAK * SimWorld.TICK_RATE)
		return
	if world.tick < world.wave_next:
		return
	# The next wave waits for someone to fly out past the ring.
	var who: SimShip = null
	for i in world.players.size():
		var s := world.player_ship(i)
		if s != null and s.pos.length() > SimWorld.SAFE_RADIUS + 250.0:
			who = s
			break
	if who == null:
		return
	world.wave += 1
	world.wave_next = -1
	_spawn_wave(world, who)


## Arena raiders always know where the captains are: each goes for the nearest one
## flying, and its leash moves with it so it never gives up the chase.
static func _keep_hunting(world: SimWorld) -> void:
	var scuttle: Array[SimShip] = []
	for s in world.ships:
		if not s.alive or s.team != 1 or s.sector != SECTOR:
			continue
		# A raider with no guns left can't win and can't leave: its crew scuttles it.
		if int(s.stats.get("weapons", 1)) == 0:
			scuttle.append(s)
			continue
		s.home = s.pos
		var best: SimShip = null
		var bd := INF
		for i in world.players.size():
			var p := world.player_ship(i)
			if p != null and p.pos.length() > SimWorld.SAFE_RADIUS:
				var d := (p.pos - s.pos).length_squared()
				if d < bd:
					bd = d
					best = p
		if best != null:
			s.ai["target"] = best.id
			s.ai["hunt"] = true
	for s in scuttle:
		world._kill(s)


static func _spawn_wave(world: SimWorld, who: SimShip) -> void:
	var n := world.wave
	var t := tier(n)
	# Each wave rolls its own dice from the seed, so a wave is the same however the
	# last one went (what makes a daily challenge the same for everyone).
	var rng := SimRng.new(SimRng.hash3(world.seed_value ^ 0xA2E4, n, 0))
	var faction: String = FACTION_ORDER[(n - 1) % FACTION_ORDER.size()]
	var a0 := rng.range_f(0.0, 6.28)
	var k := count(n)
	var boss_wave := n % 5 == 0
	# Every fifth wave, two after each Warlord, is a swarm: twice the ships, each much smaller.
	var swarm := n % 5 == 3
	var scale := 0.85
	if swarm:
		k = mini(4 + n / 2, 12)
		scale = 0.4
	for i in k:
		var budget := int(SimWorld.enemy_budget(t) * scale)
		if boss_wave and i == 0:
			budget = int(budget * 2.2)
		var design := EnemyDesigner.build(rng, budget, t, "raider", faction)
		# Small budgets can run out before the guns: every arena raider must be armed.
		var tries := 0
		while int(ShipDesign.stats(design).weapons) == 0 and tries < 6:
			tries += 1
			budget = int(budget * 1.25) + 10
			design = EnemyDesigner.build(rng, budget, t, "raider", faction)
		var dir := VMath.rotate(Vector2(0, -1), a0 + TAU * float(i) / float(k))
		var at := who.pos + dir * rng.range_f(1100.0, 1450.0)
		if at.length() < SimWorld.SAFE_RADIUS + 300.0:
			at = at.normalized() * (SimWorld.SAFE_RADIUS + 300.0 + rng.range_f(0.0, 400.0))
		var s := world._spawn_enemy(design, at, "raider", t, SECTOR)
		s.faction = faction
		s.ai["target"] = who.id
		s.ai["hunt"] = true
		if boss_wave and i == 0:
			s.name = "Warlord"
			s.scrap = 60 + 30 * n
			for c in s.cells:
				s.cells[c].hp = float(s.cells[c].hp) * 1.4
				s.cells[c].max = float(s.cells[c].max) * 1.4
	world.events.append({"t": "wave", "wave": n, "count": k, "warlord": boss_wave, "swarm": swarm, "faction": faction})


## A captain's ship was lost: one fewer left for the run.
static func on_death(world: SimWorld) -> void:
	if world.lives <= 0:
		return
	world.lives -= 1
	if world.lives <= 0:
		world.events.append({"t": "arena_over", "wave": world.wave})
		# Clear the field: the run is done.
		for s in world.ships.duplicate():
			if s.team == 1:
				world._remove_ship(s)


static func goal_text(world: SimWorld) -> String:
	if world.lives <= 0:
		return "The run is over: you reached wave %d." % world.wave
	var lf := left(world)
	if lf > 0:
		return "Wave %d: %d raider%s left" % [world.wave, lf, "" if lf == 1 else "s"]
	if world.wave_next >= 0 and world.tick < world.wave_next:
		var secs := int(ceil(float(world.wave_next - world.tick) / SimWorld.TICK_RATE))
		return "Wave %d ready in %d s. Refit now, then fly about 1.2 km out to start it." % [world.wave + 1, secs]
	return "Fly about 1.2 km out, past station space, to start wave %d" % (world.wave + 1)
