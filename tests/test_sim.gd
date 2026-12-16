extends TestCase


func test_rng_is_repeatable() -> void:
	var a := SimRng.new(42)
	var b := SimRng.new(42)
	for i in 100:
		check_eq(a.next_u32(), b.next_u32())
	var c := SimRng.new(0)
	check(c.next_u32() != 0, "zero seed still produces numbers")


func test_rng_values_in_range() -> void:
	var r := SimRng.new(7)
	for i in 1000:
		var f := r.rand_float()
		check(f >= 0.0 and f < 1.0)
		var n := r.range_i(-3, 5)
		check(n >= -3 and n <= 5)


func test_mul32_matches_wrapping_multiply() -> void:
	check_eq(SimRng.mul32(0xFFFFFFFF, 0xFFFFFFFF), 1)
	check_eq(SimRng.mul32(123456789, 987654321), (123456789 * 987654321) & 0xFFFFFFFF)


func test_rotate_matches_trig() -> void:
	var v := VMath.rotate(Vector2(1, 0), 2.0)
	check_near(v.x, cos(2.0), 1e-5)
	check_near(v.y, sin(2.0), 1e-5)


func test_starter_design_is_valid() -> void:
	var d := ShipDesign.starter()
	check_eq(ShipDesign.errors(d, Parts.starting_unlocks()).size(), 0, str(ShipDesign.errors(d)))
	var st := ShipDesign.stats(d)
	check(st.top_speed > 250.0, "starter is quick enough: %s" % st.top_speed)
	check(st.gen > 0.0)


func test_design_errors() -> void:
	var d := ShipDesign.starter()
	d[Vector2i(5, 5)] = "hull"
	check(ShipDesign.errors(d).size() > 0, "disconnected part")
	d = ShipDesign.starter()
	d[Vector2i(1, 3)] = "hull"
	check(ShipDesign.errors(d).size() > 0, "blocked engine")
	d = ShipDesign.starter()
	d[Vector2i(0, -2)] = "laser"
	check(ShipDesign.errors(d, Parts.starting_unlocks()).size() > 0, "locked part")
	check_eq(ShipDesign.errors(d, null).size(), 0)


func test_design_round_trips() -> void:
	var d := ShipDesign.starter()
	var back := ShipDesign.from_array(ShipDesign.to_array(d))
	check_eq(back, d)


func test_enemy_designs_are_valid() -> void:
	for tier in [0.0, 1.0, 2.5, 4.0, 6.0]:
		for i in 25:
			var r := SimRng.new(i * 31 + int(tier * 10))
			for role in ["raider", "hauler"]:
				var budget := int(40 + tier * 45)
				var faction: String = ["", "scrappers", "corsairs", "bastion"][i % 4]
				var d := EnemyDesigner.build(r, budget, tier, role, faction)
				var errs := ShipDesign.errors(d, null, false)
				check(errs.is_empty(), "tier %s %s %s: %s" % [tier, role, faction, errs])
				# The pair of thrusters every ship turns on comes on top of the budget.
				check(ShipDesign.cost(d) <= budget + 30 + 24, "budget kept: %d > %d" % [ShipDesign.cost(d), budget])
	var boss := EnemyDesigner.dreadnought()
	check(ShipDesign.errors(boss, null, false).is_empty())
	check(boss.size() > 40, "boss is big: %d" % boss.size())


func _world() -> SimWorld:
	var w := SimWorld.new(1234)
	w.add_player("Tester")
	return w


## Marks the sectors around a spot as already visited and empty, so nothing spawns there.
func _quiet(w: SimWorld, at: Vector2) -> void:
	var sc := Vector2i(int(floor(at.x / SimWorld.SECTOR)), int(floor(at.y / SimWorld.SECTOR)))
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			w.sectors[sc + Vector2i(dx, dy)] = {"state": "cleared", "visits": 1, "ids": [], "until": 1 << 30, "rocks": true}


func test_launch_and_dock() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(ShipDesign.starter())}])
	check_eq(w.players[0].state, "flying")
	var s := w.player_ship(0)
	check(s != null)
	s.scrap = 30
	s.pos = Vector2(0, 50)
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(w.players[0].state, "docked")
	check_eq(w.bank, 30)


func test_launch_charges_for_upgrades() -> void:
	var w := _world()
	var d := ShipDesign.starter()
	d[Vector2i(0, -2)] = "hull"
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	check_eq(w.players[0].state, "docked", "can't afford")
	w.bank = 10
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	check_eq(w.players[0].state, "flying")
	check_eq(w.bank, 5)


func test_thrust_moves_ship() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var y0 := w.player_ship(0).pos.y
	for i in 60:
		w.step([{"thrust": 1.0}])
	check(w.player_ship(0).pos.y < y0 - 150.0, "moved forward (up)")


func test_shooting_destroys_enemy_and_drops_scrap() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(3000, 0)
	_quiet(w, me.pos)
	var e := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"]]), Vector2(3000, -200), "raider", 1.0, Vector2i(50, 50))
	var killed := false
	var at := e.pos
	for i in 1800:
		e.pos = at
		e.vel = Vector2.ZERO
		w.step([{"aim": e.pos, "fire": true}])
		for ev in w.events:
			if ev.t == "kill":
				killed = true
		if killed:
			break
	check(killed, "enemy destroyed")
	check(w.pickups.size() > 0 or w.totals.scrap > 0, "scrap dropped")


func test_scrap_is_collected() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	_quiet(w, me.pos)
	me.vel = Vector2.ZERO
	# Against the side of the hull it just bounces off.
	w._drop_scrap(me.cell_world(Vector2i(1, 1)), Vector2.ZERO, 5)
	for p in w.pickups:
		p.vel = Vector2.ZERO
	for i in 30:
		w.step([{}])
	check_eq(me.scrap, 0, "no scrap through the hull")
	for p in w.pickups:
		check(not me.cells.has(me.cell_at(p.pos)), "pushed out of the hull")
	# Nothing pulls it in: the ship has to drift onto it, mouth first.
	w.pickups.clear()
	var mouth := me.cell_world(Vector2i(0, -1)) + me.f * Parts.CELL * 0.5
	_chunk(w, mouth + me.f * 40.0, Vector2.ZERO, 12)
	for i in 60:
		w.step([{}])
	check_eq(me.scrap, 0, "a still ship doesn't pull it in")
	me.vel = me.f * 30.0
	for i in 120:
		w.step([{}])
		if me.scrap > 0:
			break
	check_eq(me.scrap, 12, "in through the intake")


func _scoop_world() -> Array:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	_quiet(w, me.pos)
	w.rocks.clear()
	me.vel = Vector2.ZERO
	return [w, me]


func _chunk(w: SimWorld, at: Vector2, vel: Vector2, value: int) -> SimPickup:
	var p := SimPickup.new()
	p.id = w.next_id
	w.next_id += 1
	p.value = value
	p.pos = at
	p.vel = vel
	p.ttl = 60.0
	w.pickups.append(p)
	return p


func test_fast_scrap_is_still_swallowed_but_dents_the_intake() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var mouth := me.cell_world(Vector2i(0, -1)) + me.f * Parts.CELL * 0.5
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	_chunk(w, mouth + me.f * 60.0, -me.f * 400.0, 12)
	var hurt := false
	for i in 30:
		w.step([{}])
		for e in w.events:
			if e.t == "clang" and e.get("intake", false) and e.get("hurt", false):
				hurt = true
	check_eq(me.scrap, 12, "no bounce: it goes in")
	check(hurt, "and it dented the intake")
	check(not me.cells.has(Vector2i(0, -1)) or me.cells[Vector2i(0, -1)].hp < hp0, "the intake took damage")
	check(me.vel.dot(me.f) < -1.0, "the knock pushed the ship back (%s)" % str(me.vel))


func test_slow_scrap_does_no_harm() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var mouth := me.cell_world(Vector2i(0, -1)) + me.f * Parts.CELL * 0.5
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	_chunk(w, mouth + me.f * 30.0, -me.f * (w.CATCH_SPEED - 10.0), 12)
	for i in 30:
		w.step([{}])
	check_eq(me.scrap, 12, "swallowed")
	check_eq(me.cells[Vector2i(0, -1)].hp, hp0, "unharmed")


func test_matched_scrap_is_swallowed_and_its_momentum_kept() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var mouth := me.cell_world(Vector2i(0, -1))
	_chunk(w, mouth + me.f * 40.0, -me.f * 30.0, 12)
	for i in 60:
		w.step([{}])
		if me.scrap > 0:
			break
	check_eq(me.scrap, 12, "swallowed")
	check(me.vel.dot(me.f) < 0.0, "the chunk's momentum carried into the ship")


func test_scrap_only_goes_in_the_front_face() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var cell := me.cell_world(Vector2i(0, -1))
	# Slid in at the side of the intake cell it bounces off like any hull.
	var c := _chunk(w, cell + VMath.right_of(me.f) * 40.0, -VMath.right_of(me.f) * 30.0, 12)
	for i in 90:
		w.step([{}])
	check_eq(me.scrap, 0, "not through the side")
	check(c.vel.dot(VMath.right_of(me.f)) > 0.0, "bounced away (%s)" % str(c.vel))
	# An intake with a part bolted across its face isn't a mouth.
	var d := ShipDesign.from_array([[0, 0, "bridge"], [0, -1, "intake"], [0, -2, "hull"], [0, 1, "engine"]])
	var e := w._spawn_enemy(d, me.pos + Vector2(3000, 0), "raider", 1.0, Vector2i(50, 50))
	check_eq(w.intake_mouths(e).size(), 0, "buried intake has no mouth")


func test_coasting_keeps_pace_with_drifting_scrap() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	# Matched once, ship and chunk drift on together: the same light drag on both.
	me.vel = Vector2(120, 0)
	var c := _chunk(w, me.pos + Vector2(0, 400), Vector2(120, 0), 5)
	for i in 180:
		w.step([{}])
	check(absf((c.vel - me.vel).length()) < 2.0, "still matched after 3 s (%s vs %s)" % [str(c.vel), str(me.vel)])
	check(me.vel.x > 50.0, "and both still drifting (%.0f)" % me.vel.x)
	# Loose scrap keeps drifting a long way.
	var lone := _chunk(w, me.pos + Vector2(2000, 0), Vector2(100, 0), 5)
	for i in 60:
		w.step([{}])
	check(lone.vel.x > 75.0, "still drifting after a second (%.0f)" % lone.vel.x)


func test_no_drag_but_a_hull_speed_limit() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	me.vel = Vector2(200, 0)
	for i in 240:
		w.step([{}])
	check(absf(me.vel.x - 200.0) < 0.01, "coasting keeps every m/s (%.2f)" % me.vel.x)
	me.fuel = 99999.0
	for i in 400:
		w.step([{"thrust": 1.0}])
	check(me.vel.length() <= SimWorld.MAX_SPEED + 0.5, "the drive stops at the hull limit (%.0f)" % me.vel.length())
	check(me.vel.length() > float(me.stats.top_speed), "but well past cruise (%.0f)" % me.vel.length())


func test_braking_costs_what_speeding_up_did() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var f0 := me.fuel
	for i in 60:
		w.step([{"thrust": 1.0}])
	var v := me.vel.length()
	var up := f0 - me.fuel
	check(v > 50.0, "got going (%.0f)" % v)
	check(absf(up - v * float(me.stats.mass) / SimWorld.EXHAUST) < 0.3, "paid by the Δv: %.2f for %.0f m/s" % [up, v])
	check(absf(SimWorld.dv_left(me) - me.fuel * SimWorld.EXHAUST / float(me.stats.mass)) < 1.0, "Δv left reads the tank")
	# Turn round and burn back to a stop: about the same again.
	var f1 := me.fuel
	for i in 400:
		var back := me.vel.dot(me.f) > 0.0 and me.vel.length() > 3.0
		w.step([{"thrust": -0.5 if back else 0.0}])
		if me.vel.length() < 3.0:
			break
	check(me.vel.length() < 5.0, "stopped (%.0f)" % me.vel.length())
	check(absf((f1 - me.fuel) - up) < up * 0.15, "the stop cost what the start did (%.2f vs %.2f)" % [f1 - me.fuel, up])


func test_twin_stick_kills_sideways_drift() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	me.vel = Vector2(150, 0)
	for i in 300:
		w.step([{"move": Vector2(0, -1)}])
	check(absf(me.vel.x) < 15.0, "drift across killed (%s)" % str(me.vel))
	check(me.vel.y < -100.0, "heading where the stick points (%s)" % str(me.vel))


func test_detached_parts_fall_off() -> void:
	var w := _world()
	var e := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [1, 0, "hull"], [2, 0, "cannon"], [0, 1, "engine"]]), Vector2(4000, 0), "raider", 1.0, Vector2i(50, 50))
	w._destroy_cell(e, Vector2i(1, 0), -1)
	w._structure()
	check_eq(e.cells.size(), 2, "cannon fell off with the hull")
	w._destroy_cell(e, Vector2i(0, 0), -1)
	w._structure()
	check(not e.alive, "bridge loss kills")


func test_player_death_and_respawn() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.scrap = 50
	w._destroy_cell(me, me.bridge_cell(), -1)
	w.step([{}])
	check_eq(w.players[0].state, "dead")
	for i in 200:
		w.step([{}])
	check_eq(w.players[0].state, "docked")
	check_eq(w.bank, 0, "carried scrap was lost")


func _bot_input(w: SimWorld) -> Dictionary:
	var me := w.player_ship(0)
	if me == null:
		return {}
	var best: SimShip = null
	for s in w.ships:
		if s.team == 1 and s.kind != "wreck" and s.kind != "mine" and (best == null or (s.pos - me.pos).length() < (best.pos - me.pos).length()):
			best = s
	if best == null or (best.pos - me.pos).length() > 1500.0:
		return {"move": Vector2(1, -0.3).normalized(), "aim": me.pos + me.f * 100.0}
	var to := best.pos - me.pos
	var mv := to.normalized() if to.length() > 350.0 else VMath.right_of(to.normalized())
	return {"move": mv, "aim": best.pos + best.vel * 0.4, "fire": to.length() < 700.0}


func _run_bot(seed_value: int, ticks: int) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.add_player("Bot")
	for i in ticks:
		var actions: Array = []
		if w.players[0].state == "docked":
			actions.append({"type": "launch", "player": 0, "design": []})
		w.step([_bot_input(w)], actions)
	return w


func test_same_inputs_same_world() -> void:
	var a := _run_bot(99, 1800)
	var b := _run_bot(99, 1800)
	check_eq(a.state_hash(), b.state_hash())
	var c := _run_bot(100, 1800)
	check(a.state_hash() != c.state_hash(), "different seed differs")


func test_bot_finds_fights() -> void:
	var w := _run_bot(5, 60 * 180)
	check(w.totals.kills + w.totals.deaths > 0, "something happened in 3 min: %s" % str(w.totals))
	check(w.ships.size() < 40, "world stays small: %d ships" % w.ships.size())


func test_rocks_stop_shots_and_break_into_scrap() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(5000, 5000)
	_quiet(w, me.pos)
	w.rocks.clear()
	var rk := w._add_rock(me.pos + Vector2(0, -260), 60.0, 3, Vector2i(2, 2), 1.0)
	var broke := false
	var hits := 0
	for i in 1200:
		me.pos = Vector2(5000, 5000)
		me.vel = Vector2.ZERO
		w.step([{"aim": rk.pos, "fire": true}])
		for ev in w.events:
			if ev.t == "rock_hit":
				hits += 1
			if ev.t == "rock_break" and ev.rock == rk.id:
				broke = true
		if broke:
			break
	check(hits > 0, "shots hit the rock")
	check(broke, "the rock broke")
	check(w.rocks.size() >= 2, "a big rock splits: %d" % w.rocks.size())


func test_loose_scrap_comes_in_lumps() -> void:
	var w := _world()
	w.pickups.clear()
	# A hundred crumbs of 2: about a third of them come out as lumps, worth the same.
	for i in 100:
		w._drop_scrap(Vector2(9000, 9000), Vector2.ZERO, 2)
	var total := 0
	for p in w.pickups:
		check(p.value >= SimWorld.SCRAP_LUMP, "no crumbs (%d)" % p.value)
		total += p.value
	check(total > 120 and total < 290, "worth about the same on average (%d of 200)" % total)
	check(w.pickups.size() < 50, "in far fewer chunks (%d)" % w.pickups.size())
	# A big drop: a few heavy pieces, every scrap of it.
	w.pickups.clear()
	w._drop_scrap(Vector2(9000, 9000), Vector2.ZERO, 70)
	total = 0
	for p in w.pickups:
		total += p.value
	check_eq(total, 70, "a big drop is all there")
	check(w.pickups.size() <= 3, "in three pieces at most (%d)" % w.pickups.size())


func test_ships_bounce_off_rocks() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(5000, 5000)
	_quiet(w, me.pos)
	w.rocks.clear()
	var rk := w._add_rock(Vector2(5000, 4800), 50.0, 1, Vector2i(2, 2), 1.0)
	for i in 120:
		w.step([{"thrust": 1.0}])
	check(me.pos.distance_to(rk.pos) > rk.radius, "never inside the rock")
	check(me.pos.y > rk.pos.y, "stopped on the near side")


func test_rock_fields_are_repeatable() -> void:
	var a := SimWorld.new(77)
	var b := SimWorld.new(77)
	for sc in [Vector2i(2, 0), Vector2i(-3, 1), Vector2i(1, 4), Vector2i(-2, -2)]:
		a._spawn_rocks(sc, (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR)
		b._spawn_rocks(sc, (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR)
	check(a.rocks.size() > 0, "some sectors have fields")
	check_eq(a.rocks.size(), b.rocks.size())
	for i in a.rocks.size():
		check_eq(a.rocks[i].pos, b.rocks[i].pos)
	for rk in a.rocks:
		check(rk.pos.length() > SimWorld.SAFE_RADIUS, "no rocks in the safe zone")


func test_rock_fields_never_stack_on_revisit() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var ship := w.player_ship(0)
	# Wander out and back along a line a few times; every field must exist once.
	for dir in [Vector2(1, 0.3), Vector2(-0.4, 1), Vector2(-1, -0.6), Vector2(0.2, -1)]:
		for step in range(-50, 51):
			ship.pos = dir.normalized() * (5000.0 - absf(float(step)) * 100.0) + Vector2(1200, 900)
			w._manage_sectors()
	var seen := {}
	for rk in w.rocks:
		var key := "%d,%d,%d" % [rk.pos.x, rk.pos.y, rk.radius]
		check(not seen.has(key), "rock %s exists once" % key)
		seen[key] = true


func test_each_dreadnought_sends_a_bigger_one() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var first_pos := w.boss_pos
	w._spawn_boss()
	var boss := w.get_ship(w.boss_id)
	var hp1: float = boss.cells.values()[0].max
	w._kill(boss)
	w._remove_ship(boss)
	check(w.boss_defeated, "the first one is down")
	check_eq(w.boss_level, 1)
	check(w.boss_return > w.tick, "the next one is on its way")
	# A save taken now keeps the countdown and the tally.
	var again := SimWorld.new(1234)
	again.add_player("Tester")
	again.load_profile(w.profile())
	check_eq(again.boss_level, 1)
	check(again.boss_return > 0, "the countdown survives a save")
	w.tick = w.boss_return
	w._manage_sectors()
	check(not w.boss_defeated, "a new Dreadnought is out there")
	check(w.boss_pos.length() > first_pos.length() + 1000.0, "farther out: %.0f" % w.boss_pos.length())
	w._spawn_boss()
	var mk2 := w.get_ship(w.boss_id)
	check_eq(mk2.name, "Carrier Mk II")
	check(mk2.stats.get("drones", 0) > 0, "Mk II is a carrier")
	check(float(mk2.cells.values()[0].max) > hp1 * 1.2, "with thicker plating")
	var escorts := 0
	for o in w.ships:
		if o.kind == "escort" and o.home == w.boss_pos:
			escorts += 1
	check_eq(escorts, 3, "and more escorts: %d" % escorts)


func test_wanted_aces_wait_in_their_lairs() -> void:
	var w := _world()
	check_eq(w.ace_pos.size(), SimWorld.ACES.size())
	for i in w.ace_pos.size():
		check(w.ace_pos[i].length() > SimWorld.SAFE_RADIUS + 1500.0, "lair %d is out in the dark" % i)
		check((w.ace_pos[i] - w.boss_pos).length() > 3000.0, "lair %d is clear of the Dreadnought" % i)
	# Visiting the first lair's sector brings out the ace, bigger than the locals.
	var p := w.ace_pos[0]
	w._ensure_sector(Vector2i(int(floor(p.x / SimWorld.SECTOR)), int(floor(p.y / SimWorld.SECTOR))))
	var ace: SimShip = null
	for o in w.ships:
		if o.ace == 0:
			ace = o
	check(ace != null, "the ace is home")
	if ace == null:
		return
	check_eq(ace.name, "Rusty Kell")
	check(ace.blueprint != "", "it carries plans")
	check(ShipDesign.cost(ace.design()) > int(SimWorld.enemy_budget(1.2) * 1.4), "it flies a big ship")
	w._kill(ace)
	var claimed := false
	for e in w.events:
		if e.t == "ace_kill" and e.ace == 0:
			claimed = true
	check(claimed, "killing it claims the bounty")
	check(0 in w.aces_dead)
	var again := SimWorld.new(1234)
	again.load_profile(w.profile())
	check(0 in again.aces_dead, "the kill is saved")


func test_railgun_slugs_pass_through_parts() -> void:
	var w := _world()
	_quiet(w, Vector2(5000, 5000))
	w.rocks.clear()
	# A tall column of hull with the bridge at the far end.
	var design := EnemyDesigner.from_rows([".H.", ".H.", ".H.", ".H.", ".B.", ".E.", "..."])
	var target := w._spawn_ship(design, Vector2(5000, 5000), Vector2(0, -1), 1, "raider")
	target.ai = {"spin": 0.0}
	target.kind = "wreck"
	var sh := SimShot.new()
	sh.id = w.next_id
	w.next_id += 1
	sh.team = 0
	sh.kind = "rail"
	sh.pos = target.pos + Vector2(0, -260)
	sh.vel = Vector2(0, 2300)
	sh.speed = 2300.0
	sh.ttl = 0.46
	sh.damage = 30.0
	sh.pierce = 3
	w.shots.append(sh)
	var hits := 0
	for i in 20:
		w.step([])
		for e in w.events:
			if e.t == "hit" and e.kind == "rail":
				hits += 1
	check_eq(hits, 3, "a slug hits three parts in a line")
	# Behind a shield bubble, the same slug stops at the first part.
	var shielded := w._spawn_ship(design, Vector2(5600, 5000), Vector2(0, -1), 1, "raider")
	shielded.ai = {"spin": 0.0}
	shielded.kind = "wreck"
	shielded.shield = 40.0
	var sh2 := SimShot.new()
	sh2.id = w.next_id
	w.next_id += 1
	sh2.team = 0
	sh2.kind = "rail"
	sh2.pos = shielded.pos + Vector2(0, -260)
	sh2.vel = Vector2(0, 2300)
	sh2.speed = 2300.0
	sh2.ttl = 0.46
	sh2.damage = 30.0
	sh2.pierce = 3
	w.shots.append(sh2)
	var stopped := 0
	for i in 20:
		w.step([])
		for e in w.events:
			if (e.t == "hit" or e.t == "shield") and e.ship == shielded.id:
				stopped += 1
	check_eq(stopped, 1, "shields stop slugs")


func test_trackers_and_antennas_stack_to_a_cap() -> void:
	var d := ShipDesign.starter()
	var st0 := ShipDesign.stats(d)
	check_eq(st0.track, 0.0)
	var x := 3
	for i in 5:
		d[Vector2i(x + i, 0)] = "tracker"
		d[Vector2i(x + i, -1)] = "antenna"
	var st := ShipDesign.stats(d)
	check_near(st.track, 1.2, 0.001, "three trackers' worth at most")
	check_near(st.sensor, 3.0, 0.001, "three antennas at most")


func test_rich_fields_pay_more() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var rich: SimRock = null
	for y in range(-8, 9):
		for x in range(-8, 9):
			w._spawn_rocks(Vector2i(x, y), (Vector2(x, y) + Vector2(0.5, 0.5)) * SimWorld.SECTOR)
	for rk in w.rocks:
		if rk.rich and rk.radius >= 45.0:
			rich = rk
			break
	check(rich != null, "some fields are rich")
	if rich == null:
		return
	var scrap_before := 0
	for p in w.pickups:
		scrap_before += p.value
	w._damage_rock(rich, 99999.0, rich.pos, w.player_ship(0).id)
	w._flush_rocks()
	var dropped := -scrap_before
	for p in w.pickups:
		dropped += p.value
	check(dropped >= maxi(1, int(rich.radius / SimWorld.ROCK_SCRAP_R * (1.0 + rich.tier * 0.15))) * 2, "more scrap: %d" % dropped)
	var kids := 0
	for rk in w.rocks:
		if rk.alive and rk.rich and (rk.pos - rich.pos).length() < rich.radius:
			kids += 1
	check(kids >= 2, "its pieces stay rich")


func test_fat_holds_draw_hunters() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(0, -4800)
	for i in 30:
		w._cargo_hunters()
	var hunters := 0
	for o in w.ships:
		if o.sector == SimWorld.HUNTER_SECTOR:
			hunters += 1
	check_eq(hunters, 0, "an empty hold draws nobody")
	me.scrap = 400
	for i in 30:
		w._cargo_hunters()
	for o in w.ships:
		if o.sector == SimWorld.HUNTER_SECTOR:
			hunters += 1
			check_eq(o.ai.get("target", -1), me.id, "hunters come for the cargo")
	check(hunters >= 1 and hunters <= 3, "a few hunters: %d" % hunters)


func test_lost_cargo_waits_for_its_captain() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(3000, 0)
	me.scrap = 50
	w._kill(me)
	var total := 0
	for p in w.pickups:
		check(p.lost, "marked as lost cargo")
		check(p.ttl > 120.0, "and lasts minutes: %.0f" % p.ttl)
		total += p.value
	check_eq(total, 50, "all of the hold")


func test_drone_bays_launch_escorts_that_fight() -> void:
	var w := _world()
	w.unlocks = Parts.ORDER.duplicate()
	w.bank = 999
	var d := ShipDesign.starter()
	d[Vector2i(0, -2)] = "drone_bay"
	check(ShipDesign.errors(d, w.unlocks).is_empty(), "a valid design: %s" % [ShipDesign.errors(d, w.unlocks)])
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	var me := w.player_ship(0)
	me.pos = Vector2(5000, 5000)
	_quiet(w, me.pos)
	w.rocks.clear()
	for i in 10:
		w.step([{}])
	var drones: Array = []
	for o in w.ships:
		if o.kind == "drone":
			drones.append(o)
	check_eq(drones.size(), 1, "one bay, one drone")
	if drones.is_empty():
		return
	var drone: SimShip = drones[0]
	check_eq(drone.mother, me.id)
	drone.pos = me.pos + Vector2(0, -90)
	# An enemy turns up: the drone goes for it.
	var foe := w._spawn_enemy(EnemyDesigner.build(SimRng.new(3), 60, 1.0, "raider"), me.pos + Vector2(400, 0), "raider", 1.0, Vector2i(2, 2))
	var shot_at := false
	for i in 240:
		w.step([{}])
		for e in w.events:
			if e.t == "fire" and e.ship == drone.id:
				shot_at = true
	check(shot_at, "the drone fires on the enemy")
	# Killing the drone neither kills the captain nor ends the drones.
	if drone.alive:
		w._kill(drone)
	check_eq(w.players[0].state, "flying", "losing a drone is not losing the ship")
	for i in int(SimDrones.REBUILD * 60.0) + 30:
		w.step([{}])
	var again := 0
	for o in w.ships:
		if o.kind == "drone":
			again += 1
	check_eq(again, 1, "the bay builds another")
	# Docking takes the drones home too.
	me.pos = Vector2.ZERO
	w.step([{}], [{"type": "dock", "player": 0}])
	w.step([{}])
	for o in w.ships:
		check(o.kind != "drone", "no drones left behind")


func test_derelicts_drift_harmlessly() -> void:
	var w := _world()
	var found: SimShip = null
	for y in range(-6, 7):
		for x in range(-6, 7):
			w._ensure_sector(Vector2i(x, y))
	for s in w.ships:
		if s.kind == "wreck":
			found = s
			break
	check(found != null, "some sector holds a derelict")
	if found == null:
		return
	var e0 := found.energy
	for i in 120:
		w._step_ship(found)
	check_eq(w.shots.size(), 0, "derelicts never fire")
	check_eq(found.energy, e0, "nothing aboard works")


func test_difficulty_scales_damage_to_captains() -> void:
	var hp := []
	for diff in [0, 1, 2]:
		var w := _world()
		w.difficulty = diff
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		var me := w.player_ship(0)
		var c := Vector2i(0, -1)
		var before: float = me.cells[c].hp
		w._damage_cell(me, c, 10.0, "laser", -1, me.pos)
		hp.append(before - float(me.cells[c].hp))
	check(hp[0] < hp[1] and hp[1] < hp[2], "relaxed < normal < hard: %s" % [hp])


func test_contracts_pay_on_docking_and_post_the_next() -> void:
	var w := _world()
	check_eq(str(w.contract.kind), "rocks", "the first job is mining")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	# Break enough rocks (each break counts, splits too).
	for i in int(w.contract.need):
		var rk := w._add_rock(Vector2(4000 + i * 300, 4000), 30.0, i, Vector2i(2, 2), 1.0)
		w._damage_rock(rk, 999.0, rk.pos, me.id)
	check_eq(int(w.contract.have), int(w.contract.need), "job done")
	var reward := int(w.contract.reward)
	check(reward > 0, "it pays")
	me.pos = Vector2.ZERO
	me.scrap = 0
	var before := w.bank
	w.step([{}], [{"type": "dock", "player": 0}])
	check_eq(w.bank, before + reward, "paid on docking")
	check_eq(w.contracts_done, 1)
	check_eq(str(w.contract.kind), "beacon", "the second job is a survey run")
	check_eq(int(w.contract.have), 0, "a fresh job")


func test_beacon_job_completes_when_a_captain_arrives() -> void:
	var w := _world()
	w.contracts_done = 1
	SimContracts.post(w)
	check_eq(str(w.contract.kind), "beacon")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(float(w.contract.x), float(w.contract.y)) + Vector2(100, 0)
	for i in 31:
		w.step([{}])
	check_eq(int(w.contract.have), 1, "beacon reached")


func test_kill_jobs_count_player_kills_and_survive_a_save() -> void:
	var w := _world()
	w.contract = {"kind": "kills", "need": 2, "have": 0, "reward": 80, "x": 0.0, "y": 0.0, "ace": -1}
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var foe := w._spawn_enemy(EnemyDesigner.build(SimRng.new(3), 40, 1.0, "raider"), Vector2(5000, 0), "raider", 1.0, Vector2i(2, 2))
	foe.last_hit_by = me.id
	w._kill(foe)
	check_eq(int(w.contract.have), 1, "one down")
	var w2 := SimWorld.new(w.seed_value)
	w2.add_player()
	w2.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(str(w2.contract.kind), "kills", "the job survives a save")
	check_eq(int(w2.contract.have), 1)
	check_eq(int(w2.contract.reward), 80)


func test_skipping_a_job_posts_a_different_one() -> void:
	var w := _world()
	var seen := {}
	for i in 12:
		seen[SimWorld.contract_text(w.contract)] = true
		w.step([], [{"type": "skip_contract", "player": 0}])
	check(seen.size() >= 3, "a varied board: %s" % [seen.keys()])
	# Not once the job is under way.
	w.contract.have = 1
	var t := SimWorld.contract_text(w.contract)
	w.step([], [{"type": "skip_contract", "player": 0}])
	check_eq(SimWorld.contract_text(w.contract), t, "can't skip a job in progress")


func test_shooting_one_raider_wakes_its_wingmates() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(6000, 0)
	_quiet(w, me.pos)
	var a := w._spawn_enemy(EnemyDesigner.build(SimRng.new(3), 40, 1.0, "raider"), Vector2(6900, 0), "raider", 1.0, Vector2i(3, 0))
	var b := w._spawn_enemy(EnemyDesigner.build(SimRng.new(4), 40, 1.0, "raider"), Vector2(7400, 0), "raider", 1.0, Vector2i(3, 0))
	var far := w._spawn_enemy(EnemyDesigner.build(SimRng.new(5), 40, 1.0, "raider"), Vector2(9900, 0), "raider", 1.0, Vector2i(3, 0))
	var c: Vector2i = a.cells.keys()[0]
	w._damage_cell(a, c, 1.0, "cannon", me.id, a.pos)
	check_eq(int(a.ai.get("target", -1)), me.id, "the one shot turns on you")
	check_eq(int(b.ai.get("target", -1)), me.id, "its wingmate joins in")
	check_eq(int(far.ai.get("target", -1)), -1, "ships far off don't hear it")


func test_outposts_hold_their_ground_and_stay_dead() -> void:
	var w := _world()
	# Find a sector with an outpost.
	var sc := Vector2i(999, 999)
	for x in range(-8, 9):
		for y in range(-8, 9):
			if sc.x == 999 and w.has_fort(Vector2i(x, y)):
				sc = Vector2i(x, y)
	check(sc.x != 999, "some sector has an outpost")
	if sc.x == 999:
		return
	for t in [1.0, 3.0, 4.5]:
		var fd := EnemyDesigner.fort(SimRng.new(5), t, "bastion" if t > 3.0 else "scrappers")
		check_eq(ShipDesign.connected(fd, Vector2i.ZERO).size(), fd.size(), "fort at tier %.1f is one piece" % t)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	me.pos = center + Vector2(0, 700)
	w._ensure_sector(sc)
	var fort: SimShip = null
	for o in w.ships:
		if o.kind == "outpost":
			fort = o
	check(fort != null, "the outpost spawned")
	if fort == null:
		return
	var at := fort.pos
	var shots := 0
	for i in 240:
		w.step([{}])
		for e in w.events:
			if e.t == "fire" and e.ship == fort.id:
				shots += 1
	check((fort.pos - at).length() < 5.0, "it doesn't move")
	check(shots > 0, "it opens fire on a captain in range")
	fort.last_hit_by = me.id
	w._kill(fort)
	check(not w.has_fort(sc), "destroyed for good")
	var w2 := SimWorld.new(w.seed_value)
	w2.add_player()
	w2.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check(not w2.has_fort(sc), "and it stays destroyed after a save")


func test_hull_licenses_raise_the_part_limit() -> void:
	var w := _world()
	w.unlocks = Parts.ORDER.duplicate()
	var d := ShipDesign.starter()
	var y := 2
	var x := -3
	while d.size() < 70:
		var c := Vector2i(x, y)
		if not d.has(c):
			d[c] = "hull"
		x += 1
		if x > 3:
			x = -3
			y += 1
	# Hull everywhere below the engines would block them: build upward instead if needed.
	w.bank = 5000
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	check_eq(str(w.players[0].state), "docked", "70 parts is over the starting limit")
	w.step([], [{"type": "buy_license", "player": 0}])
	check_eq(w.license, 1)
	check_eq(w.max_cells(), 80)
	check_eq(w.bank, 5000 - 300, "paid for it")
	var errs := ShipDesign.errors(d, w.unlocks, true, w.max_cells())
	check(not ("Too many" in str(errs)), "no longer too big: %s" % [errs])
	var w2 := SimWorld.new(w.seed_value)
	w2.add_player()
	w2.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(w2.max_cells(), 80, "the license survives a save")
	w.bank = 10
	w.step([], [{"type": "buy_license", "player": 0}])
	check_eq(w.license, 1, "can't buy without the scrap")


func test_a_wounded_dreadnought_launches_fighters() -> void:
	var w := _world()
	w._spawn_boss()
	var b := w.get_ship(w.boss_id)
	var before := w.ships.size()
	for c in b.cells:
		b.cells[c].hp = float(b.cells[c].max) * 0.5
	w._boss_phases()
	check_eq(w.ships.size(), before + 1, "a fighter at half plating")
	w._boss_phases()
	check_eq(w.ships.size(), before + 1, "only once per phase")
	for c in b.cells:
		b.cells[c].hp = float(b.cells[c].max) * 0.2
	w._boss_phases()
	check_eq(w.ships.size(), before + 2, "another when it is breaking up")


func test_raider_carriers_launch_drones_in_a_fight() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(6000, 6000)
	_quiet(w, me.pos)
	w.rocks.clear()
	var d := EnemyDesigner.build(SimRng.new(8), 120, 3.0, "raider")
	d[Vector2i(0, -3)] = "drone_bay"
	d[Vector2i(0, -2)] = "hull"
	var carrier := w._spawn_enemy(d, me.pos + Vector2(900, 0), "raider", 3.0, Vector2i(3, 3))
	for i in 5:
		w.step([{}])
	var drones := 0
	for o in w.ships:
		if o.kind == "drone":
			drones += 1
	check_eq(drones, 0, "no drones while it is calm")
	carrier.ai["target"] = me.id
	for i in 5:
		w.step([{}])
	var foe: SimShip = null
	for o in w.ships:
		if o.kind == "drone":
			foe = o
	check(foe != null, "drones launch once it is fighting")
	if foe != null:
		check_eq(foe.team, 1, "on the raiders' side")
		check_eq(foe.target_id, me.id, "going for the captain")


func test_ion_bolts_strip_shields_and_drain_energy() -> void:
	var w := _world()
	var d := EnemyDesigner.build(SimRng.new(3), 60, 1.0, "raider")
	var foe := w._spawn_enemy(d, Vector2(5000, 0), "raider", 1.0, Vector2i(2, 0))
	foe.shield = 40.0
	foe.energy = 30.0
	var c: Vector2i = foe.cells.keys()[0]
	var hp0 := float(foe.cells[c].hp)
	w._damage_cell(foe, c, 7.0, "ion", -1, foe.pos)
	check_near(foe.shield, 12.0, 0.01, "four times the damage to shields")
	check(foe.energy < 30.0, "drains energy")
	check_near(float(foe.cells[c].hp), hp0, 0.01, "the shield took it all")
	foe.shield = 10.0
	w._damage_cell(foe, c, 7.0, "ion", -1, foe.pos)
	check_near(foe.shield, 0.0, 0.01)
	check(float(foe.cells[c].hp) < hp0, "the rest gets through")


func test_deep_parts_are_valid_and_found_deep() -> void:
	for id in ["plate", "fusion", "ion"]:
		check(Parts.DEFS.has(id) and id in Parts.ORDER, id)
		check(id in EnemyDesigner.parts_for_tier(5.0), "%s shows up on deep raiders" % id)
		check(not (id in EnemyDesigner.parts_for_tier(2.0)), "but not near home")
	var st := ShipDesign.stats({Vector2i(0, 0): "bridge", Vector2i(0, 1): "fusion"})
	check(float(st.gen) > 25.0, "a fusion core makes a lot of energy")


func test_design_codes_round_trip() -> void:
	var d := ShipDesign.starter()
	d[Vector2i(0, -2)] = "drone_bay"
	d[Vector2i(-2, 0)] = "plate"
	var code := ShipDesign.to_code(d)
	check(code.begins_with("BS1:"), code)
	var back := ShipDesign.from_code(code)
	check_eq(back.size(), d.size(), "same number of parts")
	for c in d:
		check_eq(str(back.get(c, "")), str(d[c]), "part at %s" % [c])
	check(ShipDesign.from_code("hello").is_empty(), "junk is rejected")
	check(ShipDesign.from_code("BS1:HHH").is_empty(), "no bridge, no ship")
	# Every part the shipyard offers has a letter.
	var letters := {}
	for ch in EnemyDesigner.GLYPHS:
		letters[EnemyDesigner.GLYPHS[ch]] = true
	for id in Parts.ORDER:
		check(letters.has(id), "%s has a code letter" % id)


func test_hurt_veterans_break_off_then_return() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(7000, 0)
	_quiet(w, me.pos)
	w.rocks.clear()
	var foe := w._spawn_enemy(EnemyDesigner.build(SimRng.new(9), 160, 2.5, "raider"), me.pos + Vector2(500, 0), "raider", 2.5, Vector2i(3, 0))
	foe.ai["target"] = me.id
	# Knock off over half its parts (never the bridge).
	var keys := foe.cells.keys()
	var cut := 0
	for c in keys:
		if foe.cells.size() <= int(foe.ai.n0) / 2 - 1:
			break
		if foe.cells[c].id != "bridge":
			foe.cells.erase(c)
			cut += 1
	foe.dirty = true
	var fled := false
	for i in 30:
		w.step([{}])
		for e in w.events:
			if e.t == "flee" and e.ship == foe.id:
				fled = true
	check(fled, "it breaks off")
	if foe.alive:
		check(foe.face.dot((me.pos - foe.pos).normalized()) < 0.0, "heading away")


func test_pings_reach_every_captain_and_change_nothing() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var h := w.state_hash()
	var w2 := _world()
	w2.step([], [{"type": "launch", "player": 0, "design": []}])
	w.step([{}], [{"type": "ping", "player": 0, "x": 400, "y": -300}])
	w2.step([{}], [])
	var got := false
	for e in w.events:
		if e.t == "ping":
			got = true
			check_eq(e.pos, Vector2(400, -300))
	check(got, "a ping event")
	check_eq(w.state_hash(), w2.state_hash(), "the world is untouched")


func test_mines_lunge_and_blow_up_on_contact() -> void:
	var w := _world()
	var sc := Vector2i(999, 999)
	for x in range(-8, 9):
		for y in range(-8, 9):
			if sc.x == 999 and w.has_minefield(Vector2i(x, y)):
				sc = Vector2i(x, y)
	check(sc.x != 999, "some sector is mined")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(20000, 20000)
	_quiet(w, me.pos)
	w.rocks.clear()
	var m := w._spawn_ship({Vector2i(0, 0): "mine"}, me.pos + Vector2(150, 0), Vector2(0, -1), 1, "mine")
	m.home = m.pos
	m.ai = {"target": -1}
	var hp0 := me.hp_fraction()
	var cells0 := me.cells.size()
	var boom := false
	for i in 120:
		w.step([{}])
		for e in w.events:
			if e.t == "explode" and e.get("part", "") == "mine":
				boom = true
	check(boom, "it went off")
	check(not m.alive or m.cells.is_empty(), "and is gone")
	check(me.cells.size() < cells0 or me.hp_fraction() < hp0, "it hurt")
	var kills := int(w.totals.kills)
	check_eq(kills, 0, "a mine is not a kill")


func test_records_track_depth_flight_and_best_haul_through_a_save() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(4200, 0)
	for i in 61:
		w.step([], [])
	check(int(w.totals.deepest) >= 4000, "deepest trip recorded: %d" % int(w.totals.deepest))
	check(int(w.totals.flight_ticks) >= 60, "flight time counted")
	me = w.player_ship(0)
	me.pos = Vector2.ZERO
	me.vel = Vector2.ZERO
	me.scrap = 90
	var docked := []
	w.step([], [{"type": "dock", "player": 0}])
	for e in w.events:
		if e.t == "dock":
			docked.append(e)
	check_eq(docked.size(), 1, "docked")
	check_eq(int(w.totals.best_haul), 90)
	check(not docked[0].best, "the first haul isn't announced as a record")
	var w2 := SimWorld.new(w.seed_value)
	w2.add_player()
	w2.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(int(w2.totals.best_haul), 90, "records survive a save")
	var page := HelpPanel.records_page(w2.profile())
	check("Best single haul" in page and "90 scrap" in page, "the records page shows it")


func _start_distress(w: SimWorld) -> SimShip:
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(0, -3200)
	_quiet(w, me.pos)
	w.distress_next = w.tick + 5
	for i in 40:
		w.step([], [])
		if not w.distress.is_empty():
			break
	return me


func test_a_distress_call_brings_raiders_after_a_freighter() -> void:
	var w := _world()
	_start_distress(w)
	check(not w.distress.is_empty(), "a call came in")
	var civ := w.get_ship(int(w.distress.civ))
	check(civ != null and civ.kind == "civilian" and civ.team == 0, "a friendly freighter")
	check(w.distress.raiders.size() >= 2, "raiders jump it")
	for id in w.distress.raiders:
		check_eq(int(w.get_ship(int(id)).ai.target), civ.id, "raiders go for the freighter")


func test_driving_off_the_raiders_pays_and_losing_the_freighter_does_not() -> void:
	var w := _world()
	var me := _start_distress(w)
	var civ := w.get_ship(int(w.distress.civ))
	me.pos = civ.pos + Vector2(300, 0)
	var scrap_before := w.pickups.size()
	for id in w.distress.raiders.duplicate():
		var r := w.get_ship(int(id))
		r.last_hit_by = me.id
		w._kill(r)
	var saved := false
	for i in 31:
		w.step([], [])
		for e in w.events:
			if e.t == "distress_saved":
				saved = true
	check(saved, "the crew thanks you")
	check(w.pickups.size() > scrap_before, "and pays in scrap")
	check_eq(str(w.distress.get("state", "")), "saved")
	# A second call, this time the freighter dies.
	var w2 := _world()
	_start_distress(w2)
	var lost := false
	w2._kill(w2.get_ship(int(w2.distress.civ)))
	check_eq(int(w2.totals.deaths), 0, "a freighter isn't one of your losses")
	for i in 31:
		w2.step([], [])
		for e in w2.events:
			if e.t == "distress_lost":
				lost = true
	check(lost, "the signal goes dead")
	check(w2.distress.is_empty(), "the call is over")


func test_paint_is_a_per_captain_cosmetic_action() -> void:
	var w := _world()
	w.add_player("Second")
	var h := w.state_hash()
	w.step([], [{"type": "paint", "player": 1, "paint": 5}])
	check_eq(int(w.players[1].paint), 5)
	check_eq(int(w.players[0].paint), -1, "the other captain keeps their colour")
	w.step([], [{"type": "paint", "player": 0, "paint": 999}])
	check_eq(int(w.players[0].paint), SimWorld.PAINT_COUNT - 1, "clamped")
	check_eq(SimWorld.PAINT_COUNT, ShipArt.PAINTS.size(), "the sim knows how many paints there are")
	check(h != "", "hash still computes")


func test_arena_waves_come_for_captains_past_the_ring_and_pay_when_cleared() -> void:
	var w := SimWorld.new(77)
	w.add_player("A")
	SimArena.setup(w)
	check_eq(w.unlocks.size(), Parts.ORDER.size(), "every part unlocked")
	check(w.contract.is_empty(), "no station jobs")
	check_eq(w.bank, SimArena.START_BANK)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 600:
		w.step([], [])
	check_eq(w.wave, 0, "no wave while the captain sits by the station")
	var me := w.player_ship(0)
	me.pos = Vector2(0, -2000)
	for i in 120:
		w.step([], [])
		if w.wave > 0:
			break
	check_eq(w.wave, 1, "wave one arrives")
	check_eq(SimArena.left(w), SimArena.count(1))
	var bank := w.bank
	for s in w.ships.duplicate():
		if s.team == 1 and s.sector == SimArena.SECTOR:
			w._kill(s)
	var cleared := false
	for i in 31:
		w.step([], [])
		for e in w.events:
			if e.t == "wave_clear":
				cleared = true
	check(cleared, "wave cleared")
	check_eq(w.bank, bank + SimArena.bonus(1), "the bonus is banked")


func test_arena_run_ends_after_three_ships() -> void:
	var w := SimWorld.new(78)
	w.add_player("A")
	SimArena.setup(w)
	var over := false
	for k in SimArena.LIVES:
		while w.players[0].state != "docked":
			w.step([], [])
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		var me := w.player_ship(0)
		check(me != null, "launch %d" % k)
		w._kill(me)
		for e in w.events:
			if e.t == "arena_over":
				over = true
	check(over, "the run ends")
	check_eq(w.lives, 0)
	while w.players[0].state != "docked":
		w.step([], [])
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	check(w.player_ship(0) == null, "no more launches")


func test_distress_raiders_turn_on_a_captain_who_shoots_them() -> void:
	var w := _world()
	var me := _start_distress(w)
	var r := w.get_ship(int(w.distress.raiders[0]))
	me.pos = r.pos + Vector2(400, 0)
	r.last_hit_by = me.id
	for i in 21:
		w.step([], [])
	check_eq(int(r.ai.target), me.id, "the raider comes for you")


func test_every_arena_raider_is_armed_even_in_swarms() -> void:
	for sd in [3, 11, 19, 27]:
		var w := SimWorld.new(sd)
		w.add_player("A")
		SimArena.setup(w)
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		var me := w.player_ship(0)
		me.pos = Vector2(0, -2000)
		w.wave = 3
		SimArena._spawn_wave(w, me)
		for s in w.ships:
			if s.team == 1 and s.sector == SimArena.SECTOR:
				check(int(s.stats.get("weapons", 0)) > 0, "armed (seed %d)" % sd)


func test_arena_lives_stop_at_zero_and_the_run_ends_once() -> void:
	var w := SimWorld.new(79)
	w.add_player("A")
	w.add_player("B")
	SimArena.setup(w)
	w.lives = 1
	SimArena.on_death(w)
	SimArena.on_death(w)
	SimArena.on_death(w)
	var overs := 0
	for e in w.events:
		if e.t == "arena_over":
			overs += 1
	check_eq(w.lives, 0, "never negative")
	check_eq(overs, 1, "one end of run")


func test_nebulae_lie_out_past_the_calm_band_and_blind_sensors() -> void:
	var w := SimWorld.new(11)
	var found := 0
	for y in range(-7, 8):
		for x in range(-7, 8):
			var sc := Vector2i(x, y)
			if w.nebula_at(sc):
				found += 1
				check(SimWorld.tier_at((Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR) >= 1.2, "never in the calm band")
	check(found > 0, "there are some")
	check(not w.nebula_at(Vector2i(0, 0)), "not at home")
	check_eq(SimWorld.new(11).nebula_at(Vector2i(-2, -4)), w.nebula_at(Vector2i(-2, -4)), "fixed by the seed")
	# A raider that would spot you in clear space misses you in the murk.
	var spotted := {}
	for neb in [false, true]:
		var v := _world()
		v.step([], [{"type": "launch", "player": 0, "design": []}])
		var me := v.player_ship(0)
		v.totals.kills = SimWorld.GREEN_KILLS  # a seasoned crew: no near-home grace
		var at := Vector2.ZERO
		for y in range(-7, 8):
			for x in range(-7, 8):
				var c := (Vector2(x, y) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
				if at == Vector2.ZERO and v.nebula_at(Vector2i(x, y)) == neb and SimWorld.tier_at(c) > 1.5 and SimWorld.tier_at(c) < 3.0:
					at = c
		check(at != Vector2.ZERO, "found a test spot (nebula %s)" % neb)
		me.pos = at
		_quiet(v, at)
		var e := v._spawn_enemy(EnemyDesigner.build(v.rng, 120, 1.5, "raider"), at + Vector2(600, 0), "raider", 1.5, Vector2i(999, 999))
		e.home = e.pos
		for i in 41:
			v.step([], [])
			me.pos = at
			me.vel = Vector2.ZERO
		spotted[neb] = int(e.ai.get("target", -1)) == me.id
	check(spotted[false], "seen in clear space")
	check(not spotted[true], "unseen in a nebula")


func test_an_arm_tows_a_derelict_home_for_salvage() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(0, -1500)
	_quiet(w, me.pos)
	var wd := EnemyDesigner.build(w.rng, 160, 1.0, "raider")
	var wr := w._spawn_enemy(wd, me.pos + Vector2(0, -(me.radius + 60.0)), "wreck", 1.0, Vector2i(999, 999))
	wr.ai = {"spin": 0.0}
	wr.scrap = 20
	for i in 5:
		w.step([], [])
	check_eq(me.tow, -1, "no arm, no tow line")
	me.stats.magnet = 170.0
	wr.pos = me.pos + Vector2(0, -(me.radius + wr.radius + 30.0))
	var latched := false
	for i in 3:
		w.step([], [])
		for e in w.events:
			if e.t == "tow":
				latched = true
	check(latched and me.tow == wr.id, "the line latches")
	w.step([], [{"type": "cut_tow", "player": 0}])
	for i in 3:
		w.step([], [])
	check_eq(me.tow, -1, "cut loose, and it doesn't latch again right away")
	me.tow_ignore = -1
	w.step([], [])
	check_eq(me.tow, wr.id, "latched again")
	# Haul it home: the hulk follows.
	for i in 400:
		w.step([{"move": Vector2(0, 1)}], [])
	check(me.pos.length() < 900.0, "the tug made it home (%.0f)" % me.pos.length())
	check((wr.pos - me.pos).length() < me.radius + wr.radius + SimWorld.TOW_SLACK + 5.0, "the hulk came along")
	me.pos = Vector2.ZERO
	var expect := SimWorld.salvage_value(wr)
	check(expect > 20, "worth more than its loose scrap")
	var bank := w.bank
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(w.bank, bank + expect, "the yard pays for it")
	check(w.get_ship(wr.id) == null, "and strips it")


func test_a_salvage_job_counts_hulks_towed_home() -> void:
	var w := _world()
	w.contracts_done = 4
	check_eq(ShipDesign.count(w.players[0].design, "arm"), 0, "the starter has no arm")
	for i in 40:
		w.contract_skips = i
		SimContracts.post(w)
		check(str(w.contract.kind) != "tow", "no salvage jobs without an arm")
	var armed := ShipDesign.starter()
	armed[Vector2i(-2, -1)] = "arm"
	w.players[0].design = armed
	var found := false
	for i in 40:
		w.contract_skips = i
		SimContracts.post(w)
		if str(w.contract.kind) == "tow":
			found = true
			break
	check(found, "salvage jobs get posted once the captain flies with an arm")
	check(SimContracts.text(w.contract).begins_with("Tow 1 derelict"), SimContracts.text(w.contract))
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var wd := EnemyDesigner.build(w.rng, 160, 1.0, "raider")
	var wr := w._spawn_enemy(wd, Vector2(0, 50), "wreck", 1.0, Vector2i(999, 999))
	wr.ai = {"spin": 0.0}
	me.tow = wr.id
	me.pos = Vector2.ZERO
	var reward := int(w.contract.reward)
	var bank := w.bank
	var value := SimWorld.salvage_value(wr)
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(w.contracts_done, 5, "the job is paid")
	check_eq(w.bank, bank + value + reward, "hulk and job both pay")
	var laid := false
	for e in w.events:
		if e.t == "salvage":
			laid = (e.design as Array).size() == wr.cells.size()
	check(laid, "the salvage report carries the hulk's layout")


func test_commendations_come_from_the_profile() -> void:
	var w := _world()
	check(Medals.earned(w.profile()).is_empty(), "a fresh campaign has none")
	w.totals.kills = 1
	w.totals.tows = 1
	var got := Medals.earned(w.profile())
	check("First Blood" in got and "Tug Pilot" in got, str(got))
	check(not ("Gunner" in got), "not yet")
	var names := {}
	for m in Medals.all(w.profile()):
		check(not names.has(m[0]), "unique name %s" % m[0])
		names[m[0]] = true


func test_an_escort_job_brings_a_freighter_to_its_jump_point() -> void:
	var w := _world()
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 0.0, "y": -2400.0, "ace": -1}
	for y in [0, -1200, -2400]:
		_quiet(w, Vector2(0, y))
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	for i in 31:
		w.step([], [])
	check(not w.escort.is_empty(), "the freighter leaves with the first captain out")
	var civ := w.get_ship(int(w.escort.civ))
	check(civ != null and civ.kind == "civilian")
	# Left alone, it waits.
	me.pos = Vector2(2000, 0)
	for i in 300:
		w.step([], [])
	check(civ.vel.length() < 25.0, "it holds position with no escort (%.0f)" % civ.vel.length())
	var ambushes := 0
	var done := false
	for i in 60 * 150:
		me.pos = civ.pos + Vector2(250, 0)
		me.vel = civ.vel
		w.step([], [])
		for e in w.events:
			if e.t == "escort_ambush":
				ambushes += 1
			if e.t == "escort_done":
				done = true
		# The escort sees off each ambush at once.
		for o in w.ships.duplicate():
			if o.team == 1:
				w._remove_ship(o)
		if done:
			break
	check(done, "it reached the jump point (%.0f out)" % civ.pos.length())
	check_eq(ambushes, 2, "jumped twice on the way")
	check_eq(int(w.contract.have), 1, "job done")
	check(w.escort.is_empty() and w.get_ship(civ.id) == null, "and it jumped away")


func test_a_lost_escort_tries_again_on_the_next_launch() -> void:
	var w := _world()
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 2400.0, "y": 0.0, "ace": -1}
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 31:
		w.step([], [])
	var civ := w.get_ship(int(w.escort.civ))
	w._kill(civ)
	var lost := false
	for i in 31:
		w.step([], [])
		for e in w.events:
			lost = lost or e.t == "escort_lost"
	check(lost and w.escort.is_empty(), "the loss is noticed")
	check_eq(int(w.contract.have), 0, "the job stands")
	w.player_ship(0).pos = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 31:
		w.step([], [])
	check(not w.escort.is_empty(), "a new freighter on the next launch")


func test_station_upgrades_cost_scrap_pay_off_and_save() -> void:
	var w := _world()
	w.bank = 200
	w.step([], [{"type": "buy_upgrade", "player": 0, "id": "refinery"}])
	check(w.upgrades.is_empty(), "can't buy what the bank can't pay for")
	w.bank = 1000
	w.step([], [{"type": "buy_upgrade", "player": 0, "id": "refinery"}])
	check_eq(w.upgrades, ["refinery"])
	check_eq(w.bank, 1000 - int(SimWorld.UPGRADES.refinery.cost))
	w.step([], [{"type": "buy_upgrade", "player": 0, "id": "refinery"}])
	check_eq(w.bank, 1000 - int(SimWorld.UPGRADES.refinery.cost), "bought once")
	w.step([], [{"type": "buy_upgrade", "player": 0, "id": "nonsense"}])
	check_eq(w.upgrades.size(), 1)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.scrap = 100
	me.pos = Vector2.ZERO
	var bank := w.bank
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(w.bank, bank + 120, "the refinery adds a fifth")
	var wd := EnemyDesigner.build(w.rng, 160, 1.0, "raider")
	var wr := w._spawn_enemy(wd, Vector2(5000, 5000), "wreck", 1.0, Vector2i(999, 999))
	check(SimWorld.salvage_value(wr, true) > SimWorld.salvage_value(wr), "the crane gets more from a hulk")
	var w2 := _world()
	w2.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(w2.upgrades, ["refinery"], "upgrades are saved")
	check_eq(w2.state_hash(), w2.state_hash())


func _run_escort_bot(seed_value: int, ticks: int) -> SimWorld:
	var w := SimWorld.new(seed_value)
	w.add_player("Bot")
	w.bank = 900
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 1800.0, "y": -1600.0, "ace": -1}
	w.step([], [{"type": "buy_upgrade", "player": 0, "id": "refinery"}])
	for i in ticks:
		var actions: Array = []
		if w.players[0].state == "docked":
			actions.append({"type": "launch", "player": 0, "design": []})
		w.step([_bot_input(w)], actions)
		for e in w.events:
			if e.t == "escort_start":
				w.totals["escorts_started"] = int(w.totals.get("escorts_started", 0)) + 1
	return w


func test_escorts_and_upgrades_stay_deterministic() -> void:
	var a := _run_escort_bot(5, 1200)
	var b := _run_escort_bot(5, 1200)
	check_eq(a.state_hash(), b.state_hash())
	check(int(a.totals.get("escorts_started", 0)) > 0, "the escort got under way")


func test_an_escort_freighter_steers_round_a_rock() -> void:
	var w := _world()
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 0.0, "y": -3000.0, "ace": -1}
	for y in [0, -1500, -3000]:
		_quiet(w, Vector2(0, y))
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 31:
		w.step([], [])
	var civ := w.get_ship(int(w.escort.civ))
	w._add_rock(Vector2(civ.pos.x + 60.0, -1800), 80.0, 1, Vector2i(0, -2), 1.0)
	var me := w.player_ship(0)
	var done := false
	for i in 60 * 120:
		me.pos = civ.pos + Vector2(250, 0)
		me.vel = civ.vel
		w.step([], [])
		for e in w.events:
			done = done or e.t == "escort_done"
		for o in w.ships.duplicate():
			if o.team == 1:
				w._remove_ship(o)
		if done:
			break
	check(done, "it got past the rock (stuck at %s)" % civ.pos)


func test_no_skipping_a_job_while_a_freighter_is_out() -> void:
	var w := SimWorld.new(3)
	w.add_player("A")
	w.add_player("B")
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 0.0, "y": -2400.0, "ace": -1}
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 31:
		w.step([], [])
	check(not w.escort.is_empty())
	w.step([], [{"type": "skip_contract", "player": 1}])
	check_eq(str(w.contract.kind), "escort", "the docked captain can't pull the job")
	check(not w.escort.is_empty(), "the freighter flies on")


func test_late_upgrades_discount_refits_and_raise_job_pay() -> void:
	var w := _world()
	var big := ShipDesign.starter()
	big[Vector2i(0, -2)] = "hull"
	big[Vector2i(0, -3)] = "hull"
	var plain := w.refit_cost(ShipDesign.starter(), big)
	w.upgrades.append("drydock")
	check(absi(w.refit_cost(ShipDesign.starter(), big) - int(plain * 0.85)) <= 1, "drydock discount")
	check_eq(w.refit_cost(big, ShipDesign.starter()), -w.refit_cost(ShipDesign.starter(), big), "and refunds match")
	# Many small refits can't beat one big one: the price depends only on the designs.
	var path := [ShipDesign.starter(), big.duplicate(), big.duplicate(), big.duplicate()]
	path[2][Vector2i(0, -4)] = "battery"
	path[3][Vector2i(0, -4)] = "cannon"
	var total := 0
	for k in path.size() - 1:
		total += w.refit_cost(path[k], path[k + 1])
	total += w.refit_cost(path[path.size() - 1], path[0])
	check_eq(total, 0, "a round trip through many refits costs nothing and pays nothing")
	w.contract.have = w.contract.need
	var base := int(w.contract.reward)
	w.upgrades.append("bounty")
	check_eq(SimContracts.payout(w), base * 3 / 2)
	var bank := w.bank
	SimContracts.pay(w, 0)
	check_eq(w.bank, bank + base * 3 / 2, "the bounty office pays out")


func _ram(bow: String) -> float:
	var w := _world()
	_quiet(w, Vector2(3000, 3000))
	var a := w._spawn_ship({Vector2i(0, -1): bow, Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine"}, Vector2(3000, 3000), Vector2(0, -1), 0, "player")
	var b := w._spawn_ship({Vector2i(0, -1): "hull", Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine"}, Vector2(3000, 2930), Vector2(0, 1), 1, "raider")
	b.ai = {"spin": 0.0}
	var hp0 := 0.0
	for c in b.cells:
		hp0 += float(b.cells[c].hp)
	a.vel = Vector2(0, -140)
	for i in 40:
		w._separate_ships()
		a.pos += a.vel * SimWorld.DT
		b.pos += b.vel * SimWorld.DT
	var hp1 := 0.0
	for c in b.cells:
		hp1 += float(b.cells[c].hp)
	return hp0 - hp1


func test_a_ram_prow_bites_where_a_plain_bow_bounces() -> void:
	check_eq(_ram("hull"), 0.0, "a plain bow just bounces at this speed")
	check(_ram("prow") > 5.0, "a prow bites (%.1f)" % _ram("prow"))


func test_a_prow_meets_a_big_ship_prow_first() -> void:
	var w := _world()
	var a := w._spawn_ship({Vector2i(0, -1): "prow", Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine"}, Vector2(3000, 3000), Vector2(0, -1), 0, "player")
	var big := {}
	for x in range(-3, 4):
		for y in range(-4, 5):
			big[Vector2i(x, y)] = "hull"
	big[Vector2i.ZERO] = "bridge"
	var b := w._spawn_ship(big, Vector2(3000, 2800), Vector2(0, 1), 1, "raider")
	check_eq(w._contact_cell(a, b.pos), Vector2i(0, -1), "the prow faces the target")
	check_eq(b.cells[w._contact_cell(b, a.pos)].id, "hull", "the target's near side, not its middle")


func test_graveyards_hold_a_handful_of_derelicts() -> void:
	var w := _world()
	var found := Vector2i(9999, 9999)
	for r in range(2, 9):
		for x in range(-r, r + 1):
			for y in [-r, r]:
				if found.x == 9999 and w.has_graveyard(Vector2i(x, y)):
					found = Vector2i(x, y)
	check(found.x != 9999, "there are graveyards out there")
	w._ensure_sector(found)
	var wrecks := 0
	var crews := 0
	for s in w.ships:
		if s.sector == found:
			if s.kind == "wreck":
				wrecks += 1
			elif s.team == 1:
				crews += 1
	check(wrecks >= 2, "several hulks drift there (%d)" % wrecks)
	check(crews <= 2, "only a scavenger or two")
	check(not w.has_graveyard(Vector2i(0, 0)), "not at home")


func test_daily_challenge_rules() -> void:
	# The same day gives the same seed and rule; struck-off parts are gone from the
	# yard, the starter ship and the raiders' plans.
	check_eq(SimArena.daily_seed(20000), SimArena.daily_seed(20000), "daily seed is stable")
	check(SimArena.daily_seed(20000) != SimArena.daily_seed(20001), "days differ")
	for day in SimArena.DAILY_RULES.size():
		var w := SimWorld.new(SimArena.daily_seed(day))
		w.add_player("A")
		SimArena.setup_daily(w, day)
		var rule := SimArena.daily_rule(day)
		for id in rule.get("ban", []):
			check(not id in w.unlocks, "%s banned on day %d" % [id, day])
			check(not id in w.players[0].design.values(), "starter has no %s" % id)
		check(ShipDesign.errors(w.players[0].design, w.unlocks, true, w.max_cells()).is_empty(), "starter is legal on day %d" % day)
		check_eq(w.bank, int(rule.get("bank", SimArena.START_BANK)), "bank on day %d" % day)
	# Raiders in a ban-heavy run never carry plans for banned parts.
	var w2 := SimWorld.new(1)
	w2.add_player("A")
	SimArena.setup_daily(w2, 2)
	var rng := SimRng.new(5)
	for i in 200:
		var bp := w2._pick_blueprint(rng, {Vector2i(0, 0): "shield", Vector2i(1, 0): "armor"}, 3.0, "hauler")
		check(not bp in w2.banned, "no banned plans")


func test_point_defence_leaves_derelicts_alone_and_wrecks_are_not_kills() -> void:
	var w := SimWorld.new(1234)
	w.add_player("T")
	w.unlocks = Parts.ORDER.duplicate()
	w.bank = 1000
	var d := ShipDesign.starter()
	d[Vector2i(0, -2)] = "pdc"
	w.contract = {"kind": "kills", "need": 3, "have": 0, "reward": 10, "x": 0.0, "y": 0.0, "ace": -1}
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	var me := w.player_ship(0)
	me.pos = Vector2(0, -1500)
	_quiet(w, me.pos)
	var wr := w._spawn_enemy(EnemyDesigner.build(w.rng, 160, 1.0, "raider"), me.pos + Vector2(0, -(me.radius + 60.0)), "wreck", 1.0, Vector2i(999, 999))
	wr.ai = {"spin": 0.0}
	var v0 := SimWorld.salvage_value(wr)
	for i in 600:
		w.step([{"aim": me.pos + Vector2(300, 300)}], [])
	check(wr.alive, "the PDC left the derelict alone")
	check_eq(SimWorld.salvage_value(wr), v0, "no salvage shot away")
	# Breaking one up by hand gives no kill credit.
	wr.last_hit_by = me.id
	w._kill(wr)
	check_eq(int(w.totals.kills), 0, "a wreck isn't a kill")
	check_eq(int(w.contract.have), 0, "nor job progress")


func test_escort_ambushers_leave_once_nobody_is_near() -> void:
	var w := SimWorld.new(1234)
	w.add_player("T")
	w.contracts_done = 4
	w.contract = {"kind": "escort", "need": 1, "have": 0, "reward": 150, "x": 0.0, "y": -3000.0, "ace": -1}
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	for i in 40:
		w.step([], [])
	var civ := w.get_ship(int(w.escort.get("civ", -1)))
	check(civ != null, "freighter out")
	civ.pos = Vector2(0, -2500)
	me.pos = Vector2(200, -2500)
	for i in 40:
		w.step([], [])
	var amb := []
	for s in w.ships:
		if s.sector == SimEscort.SECTOR:
			amb.append(s.id)
	check(amb.size() > 0, "an ambush came")
	for i in 1200:
		me.pos = Vector2(0, 9000).rotated(1.0)
		me.vel = Vector2.ZERO
		w.step([], [])
	var left := 0
	for id in amb:
		if w.get_ship(id) != null:
			left += 1
	check_eq(left, 0, "ambushers despawn far from everyone")


func test_a_departed_captain_takes_their_ship_home() -> void:
	var w := SimWorld.new(9)
	w.add_player("A")
	w.add_player("B")
	w.step([], [{"type": "launch", "player": 0, "design": []}, {"type": "launch", "player": 1, "design": []}])
	check(w.player_ship(1) != null, "B flying")
	w.step([], [{"type": "leave", "player": 1}])
	check(w.player_ship(1) == null, "B's ship is gone")
	check_eq(str(w.players[1].state), "docked")
	check(w.player_ship(0) != null, "A flies on")


func test_a_damaged_save_loads_what_it_can() -> void:
	var w := SimWorld.new(3)
	w.add_player("A")
	w.load_profile({"bank": 77, "unlocks": null, "aces_dead": "x", "upgrades": 5, "designs": [7],
		"totals": [], "contract": {"kind": "ace", "need": 1, "ace": 99}, "forts_dead": {}})
	check_eq(w.bank, 77)
	check_eq(w.unlocks, Parts.starting_unlocks(), "starting unlocks")
	check(str(w.contract.get("kind", "")) != "ace", "a bad ace job is replaced")
	check(ShipDesign.errors(w.players[0].design, w.unlocks).is_empty(), "the starter ship")


func test_a_hired_wingman_flies_fights_and_goes_home() -> void:
	var w := SimWorld.new(21)
	w.add_player("A")
	w.bank = 500
	w.step([], [{"type": "hire_wingman", "player": 0}])
	var fee := SimWingman.fee(w, 0)
	check_eq(w.bank, 500 - fee, "fee paid")
	check(int(w.players[0].wing) > 0, "hired")
	w.step([], [{"type": "hire_wingman", "player": 0}])
	check_eq(w.bank, 500 - fee, "no double hire")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	check_eq(int(w.players[0].wing), 0, "used up on launch")
	var wing: SimShip = null
	for s in w.ships:
		if s.kind == "wingman":
			wing = s
	check(wing != null, "the merc launched")
	if wing == null:
		return
	check(int(ShipDesign.stats(wing.design()).weapons) > 0, "armed")
	var me := w.player_ship(0)
	# Fly out together: the merc keeps up.
	_quiet(w, Vector2(0, -2000))
	for i in 600:
		w.step([{"move": Vector2(0, -1), "aim": me.pos + Vector2(0, -300)}], [])
	check((wing.pos - me.pos).length() < 500.0, "kept formation (%.0f)" % (wing.pos - me.pos).length())
	# A raider turns up: the merc engages and does damage.
	var r := w._spawn_enemy(EnemyDesigner.build(w.rng, 120, 1.0, "raider"), me.pos + Vector2(500, 0), "raider", 1.0, Vector2i(999, 999))
	var hp0 := 0.0
	for c in r.cells:
		hp0 += float(r.cells[c].hp)
	for i in 600:
		w.step([{"aim": me.pos + Vector2(0, -300)}], [])
	var hp1 := 0.0
	if r.alive:
		for c in r.cells:
			hp1 += float(r.cells[c].hp)
	check(hp1 < hp0, "the merc shot the raider")
	# Home: dock, and the merc stands down.
	me.pos = Vector2(0, -100)
	me.vel = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	var gone := false
	for i in 60:
		w.step([], [])
		for e in w.events:
			if e.t == "wing_home":
				gone = true
	check(gone, "the merc went home")
	for s in w.ships:
		check(s.kind != "wingman", "no merc left")
	# A wingman's loss isn't a captain's death.
	w.step([], [{"type": "hire_wingman", "player": 0}])
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for s in w.ships:
		if s.kind == "wingman":
			w._kill(s)
	check_eq(int(w.totals.deaths), 0, "no death counted")
	check_eq(str(w.players[0].state), "flying")


func test_minelayers_sow_a_few_mines_that_run_down() -> void:
	var w := SimWorld.new(31)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(0, -3000)
	_quiet(w, me.pos)
	var ml := w._spawn_enemy(EnemyDesigner.build(w.rng, 220, 2.4, "raider", "bastion"), me.pos + Vector2(500, 0), "raider", 2.4, Vector2i(999, 999))
	ml.faction = "bastion"
	ml.ai["layer"] = true
	ml.ai["target"] = me.id
	ml.ai["hunt"] = true
	var most := 0
	for i in 1200:
		me.pos = Vector2(0, -3000)
		me.vel = Vector2.ZERO
		w.step([], [])
		var n := 0
		for s in w.ships:
			if s.kind == "mine" and s.sector == SimWorld.LAID_SECTOR:
				n += 1
		most = maxi(most, n)
		if not ml.alive:
			break
	check(most > 0, "mines laid")
	check(most <= 5, "five at most (%d)" % most)
	# Left alone, they run down and go off.
	w._remove_ship(ml)
	me.pos = Vector2(0, 3000)
	for i in int(41.0 * SimWorld.TICK_RATE):
		me.pos = Vector2(0, 3000)
		w.step([], [])
	for s in w.ships:
		check(not (s.kind == "mine" and s.sector == SimWorld.LAID_SECTOR), "laid mines expire")
	# Ordinary raiders near home never lay.
	var r := w._spawn_enemy(EnemyDesigner.build(w.rng, 120, 1.0, "raider"), Vector2(0, 2600), "raider", 1.0, Vector2i(999, 999))
	r.faction = "scrappers"
	r.ai["target"] = me.id
	for i in 300:
		w.step([], [])
	check(not r.ai.get("layer", false), "low-tier raiders aren't minelayers")


func test_arena_waves_are_the_same_however_the_last_went() -> void:
	# Two runs of the same seed: one fights messily (scrap rolls use world.rng), one
	# doesn't. Wave 2 must be built the same either way.
	var designs := []
	for run in 2:
		var w := SimWorld.new(SimArena.daily_seed(5))
		w.add_player("A")
		SimArena.setup_daily(w, 5)
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		var me := w.player_ship(0)
		var got := []
		for i in 6000:
			me.pos = Vector2(0, -(SimWorld.SAFE_RADIUS + 400.0))
			me.vel = Vector2.ZERO
			var before := w.wave
			w.step([], [])
			if run == 1:
				w.rng.rand_float()
			# Clear each wave by hand once it arrives.
			if w.wave != before:
				var sizes := []
				for s in w.ships:
					if s.team == 1 and s.sector == SimArena.SECTOR:
						sizes.append(s.cells.size())
				got.append(sizes)
				for s in w.ships.duplicate():
					if s.team == 1 and s.sector == SimArena.SECTOR:
						w._kill(s)
			if got.size() >= 3:
				break
		designs.append(got)
	check(designs[0].size() >= 3, "three waves came")
	check_eq(designs[0], designs[1], "same waves")


func test_a_merc_hired_by_a_departing_captain_is_refunded() -> void:
	var w := SimWorld.new(9)
	w.add_player("A")
	w.add_player("B")
	w.bank = 400
	w.step([], [{"type": "hire_wingman", "player": 1}])
	check(w.bank < 400, "paid")
	w.step([], [{"type": "leave", "player": 1}])
	check_eq(w.bank, 400, "refunded")
	check_eq(int(w.players[1].wing), 0)


func test_a_raid_comes_for_the_station_and_pays_when_driven_off() -> void:
	var w := SimWorld.new(17)
	w.add_player("A")
	w.totals.kills = 10
	w.boss_pos = Vector2(0, -9000)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	w.raid_next = w.tick + 1
	var started := false
	for i in 120:
		me.pos = Vector2(0, -1400)
		me.vel = Vector2.ZERO
		w.step([], [])
		for e in w.events:
			if e.t == "raid":
				started = true
	check(started, "a raid started")
	check(not w.raid.is_empty(), "raid tracked")
	var ids: Array = w.raid.get("ids", [])
	check(ids.size() >= 3, "a party of three or more")
	# Raiders cross the ring: let them come in under the station guns.
	var inside := false
	var bank0 := w.bank
	var paid := false
	# Long enough for the raid to time out: raiders that stand off past the guns limp away.
	for i in 60 * 240:
		me.pos = Vector2(0, -400)
		me.vel = Vector2.ZERO
		# The test ship can't lose: every part (its guns too) stays whole.
		for c in me.cells:
			me.cells[c].hp = me.cells[c].max
		# Shoot at the nearest raider: the station only pays for raiders the crew has hit.
		var aim := me.pos + Vector2(0, -300)
		var best := 1.0e9
		for id in ids:
			var t := w.get_ship(int(id))
			if t != null and (t.pos - me.pos).length() < best:
				best = (t.pos - me.pos).length()
				aim = t.pos
		# A raider standing off past cannon range: close in on it, as a captain would.
		w.step([{"aim": aim, "fire": best < 900.0}], [])
		for id in ids:
			var r := w.get_ship(int(id))
			if r != null and r.pos.length() < SimWorld.SAFE_RADIUS:
				inside = true
		for e in w.events:
			if e.t == "raid_over":
				paid = true
		if paid:
			break
	check(inside, "raiders came inside the ring")
	check(paid, "the raid was driven off")
	check(w.bank > bank0, "bounty paid")
	check(w.raid.is_empty(), "raid over")


func _raid_world(seed_v: int) -> SimWorld:
	var w := SimWorld.new(seed_v)
	w.add_player("A")
	w.totals.kills = 10
	w.boss_pos = Vector2(0, -9000)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	w.raid_next = w.tick + 1
	return w


func test_raiders_that_never_fought_pay_no_bounty() -> void:
	# Parked on the far side of home: the raiders must not vanish and pay out.
	for seed_v in [3, 9, 21]:
		var w := _raid_world(seed_v)
		var me := w.player_ship(0)
		var bank0 := w.bank
		var paid := false
		for i in 60 * 70:
			me.pos = Vector2(0, 3000) if w.raid.is_empty() else -(w.get_ship(int(w.raid.ids[0])).pos if w.get_ship(int(w.raid.ids[0])) != null else Vector2(0, -3000)).normalized() * 3000.0
			me.vel = Vector2.ZERO
			me.cells[Vector2i.ZERO].hp = 999.0
			w.step([], [])
			for e in w.events:
				if e.t == "raid_over":
					paid = true
		check(not paid, "no free bounty (seed %d)" % seed_v)
		check_eq(w.bank, bank0, "bank untouched (seed %d)" % seed_v)


func test_docking_mid_raid_sends_the_raiders_away() -> void:
	var w := _raid_world(17)
	var me := w.player_ship(0)
	for i in 120:
		me.pos = Vector2(0, -1400)
		w.step([], [])
	check(not w.raid.is_empty(), "raid on")
	var ids: Array = w.raid.ids.duplicate()
	var kills0 := int(w.totals.kills)
	me.pos = Vector2(0, -100)
	me.vel = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	var gone := false
	for i in 120:
		w.step([], [])
		for e in w.events:
			if e.t == "raid_gone":
				gone = true
	check(gone, "raid called off")
	check(w.raid.is_empty(), "no raid left")
	for id in ids:
		check(w.get_ship(int(id)) == null, "raider left")
	check_eq(int(w.totals.kills), kills0, "the station didn't rack up kills meanwhile")


func test_ion_storms_knock_out_shields_and_sap_reactors() -> void:
	var w := SimWorld.new(4)
	w.add_player("A")
	var storm := Vector2i(999, 999)
	var count := 0
	for x in range(-14, 15):
		for y in range(-14, 15):
			var sc := Vector2i(x, y)
			if w.storm_at(sc):
				count += 1
				check(not w.nebula_at(sc), "never inside a nebula")
				check(SimWorld.tier_at((Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR) >= 2.0, "only in the deep")
				if storm.x == 999:
					storm = sc
	check(count > 0, "storms exist")
	var design := {Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "shield", Vector2i(-1, 0): "reactor"}
	var calm_at := Vector2(0, -2600)
	check(not w.storm_at_pos(calm_at))
	var a := w._spawn_ship(design, calm_at, Vector2(0, -1), 1, "raider")
	var b := w._spawn_ship(design, (Vector2(storm) + Vector2(0.5, 0.5)) * SimWorld.SECTOR, Vector2(0, -1), 1, "raider")
	for s in [a, b]:
		s.shield = float(s.stats.shield)
		s.energy = 0.0
		s.ai["frozen"] = true
	for i in 60:
		w._step_ship(a)
		w._step_ship(b)
	check(b.shield < float(b.stats.shield) * 0.6, "storm bleeds the bubble")
	check_eq(a.shield, float(a.stats.shield), "calm space keeps it")
	check(b.energy < a.energy * 0.75, "reactor sapped")
	var arena := SimWorld.new(4)
	arena.arena = true
	check(not arena.storm_at(storm), "no storms in the arena")


func test_a_raid_that_drags_on_ends() -> void:
	var w := _raid_world(17)
	var me := w.player_ship(0)
	for i in 120:
		me.pos = Vector2(0, -1400)
		w.step([], [])
	check(not w.raid.is_empty(), "raid on")
	var ids: Array = w.raid.ids.duplicate()
	w.raid.until = w.tick + 30
	var gone := false
	for i in 120:
		me.pos = Vector2(0, -1400)
		me.cells[Vector2i.ZERO].hp = 999.0
		w.step([], [])
		for e in w.events:
			if e.t == "raid_gone":
				gone = true
	check(gone, "stragglers pulled out")
	check(w.raid.is_empty(), "raid over")
	for id in ids:
		check(w.get_ship(int(id)) == null, "raider gone")


func test_sinking_a_dreadnought_offers_a_prize_the_crew_keeps() -> void:
	var w := SimWorld.new(5)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	w._spawn_boss()
	check(w.boss_id >= 0, "boss spawned")
	w._kill(w.get_ship(w.boss_id))
	check_eq(w.perk_offer.size(), 3, "three on offer")
	var pick: String = w.perk_offer[1]
	w.step([], [{"type": "pick_perk", "player": 0, "id": "nonsense"}])
	check(w.perks.is_empty(), "only an offered prize can be taken")
	w.step([], [{"type": "pick_perk", "player": 0, "id": pick}])
	check_eq(w.perks, [pick], "kept")
	check(w.perk_offer.is_empty(), "offer closed")
	# Saved and loaded with the campaign.
	var v := SimWorld.new(5)
	v.add_player("A")
	v.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(v.perks, [pick], "survives a save")
	# Never offered twice; the arena starts clean.
	SimPerks.offer(w)
	check(not (pick in w.perk_offer), "not offered again")
	var a := SimWorld.new(5)
	a.add_player("A")
	a.perks = ["gunnery"]
	SimArena.setup(a)
	check(a.perks.is_empty(), "arena has no prizes")


func test_prizes_change_the_numbers() -> void:
	var base := {}
	for perk in ["", "salvage", "gunnery", "plating"]:
		var w := SimWorld.new(6)
		w.add_player("A")
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		if perk != "":
			w.perks = [perk]
		var me := w.player_ship(0)
		var p := SimPickup.new()
		p.id = w.next_id
		w.next_id += 1
		p.kind = "scrap"
		p.value = 20
		p.pos = me.pos
		p.ttl = 30.0
		w.pickups.append(p)
		var foe := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [1, 0, "armor"], [0, 1, "engine"]]), me.pos + Vector2(3000, 0), "raider", 1.0, Vector2i(999, 999))
		var c := Vector2i(1, 0)
		var hp0: float = foe.cells[c].hp
		w._damage_cell(foe, c, 5.0, "kinetic", me.id, foe.pos)
		var mhp0: float = me.cells[Vector2i.ZERO].hp
		w._damage_cell(me, Vector2i.ZERO, 5.0, "kinetic", foe.id, me.pos)
		w.step([], [])
		base[perk] = [me.scrap, hp0 - float(foe.cells[c].hp), mhp0 - float(me.cells[Vector2i.ZERO].hp)]
	check_eq(int(base["salvage"][0]), int(round(int(base[""][0]) * SimPerks.SALVAGE)), "salvage pays more")
	# Fire control rides on the shell itself.
	var g := {}
	for perk in ["", "gunnery"]:
		var w := SimWorld.new(6)
		w.add_player("A")
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		if perk != "":
			w.perks = [perk]
		var me := w.player_ship(0)
		w.shots.clear()
		w._fire(me, me.pos, Vector2(0, -1), Parts.weapon("cannon"), null)
		g[perk] = w.shots[-1].damage * w.shots[-1].gunnery
		check_eq(float(w.shots[-1].damage), float(Parts.weapon("cannon").damage), "rocks take plain shell damage")
	check(float(g["gunnery"]) > float(g[""]), "gunnery hits ships harder")
	check(float(base["plating"][2]) < float(base[""][2]), "plating takes less")


func test_a_save_code_round_trips_a_campaign() -> void:
	var w := SimWorld.new(31)
	w.add_player("A")
	w.bank = 777
	w.perks = ["salvage"]
	var code := SaveCode.encode(JSON.stringify(w.profile()))
	check(code.begins_with(SaveCode.TAG), "tagged")
	var back := SaveCode.decode("  " + code + "\n")
	check_eq(int(back.bank), 777)
	check_eq(int(back.seed), 31)
	check(SaveCode.decode("BS1:abc").is_empty(), "a ship code isn't a save")
	check(SaveCode.decode(SaveCode.TAG + "not base64!!").is_empty(), "junk refused")
	check(SaveCode.decode(SaveCode.encode("[1, 2]")).is_empty(), "not a campaign")


func test_two_dreadnoughts_before_choosing_owe_two_prizes() -> void:
	var w := SimWorld.new(8)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	for k in 2:
		w._spawn_boss()
		w._kill(w.get_ship(w.boss_id))
	check_eq(w.perk_credits, 2, "two owed")
	var first: Array = w.perk_offer.duplicate()
	w.step([], [{"type": "pick_perk", "player": 0, "id": first[0]}])
	check_eq(w.perks.size(), 1)
	check_eq(w.perk_offer.size(), 3, "the second prize is on offer")
	check(not (first[0] in w.perk_offer), "without the one just taken")
	var v := SimWorld.new(8)
	v.add_player("A")
	v.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	check_eq(v.perk_credits, 1, "owed prize survives a save")
	check_eq(v.perk_offer, w.perk_offer)
	w.step([], [{"type": "pick_perk", "player": 0, "id": w.perk_offer[0]}])
	check_eq(w.perk_credits, 0)
	check(w.perk_offer.is_empty(), "all paid")


func test_salvage_bonus_skips_a_recovered_lost_hold() -> void:
	var w := SimWorld.new(6)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	w.perks = ["salvage"]
	var me := w.player_ship(0)
	var p := SimPickup.new()
	p.id = w.next_id
	w.next_id += 1
	p.kind = "scrap"
	p.value = 20
	p.lost = true
	p.pos = me.cell_world(Vector2i(0, -1)) + me.f * (Parts.CELL * 0.5 + 2.0)
	p.vel = me.vel
	p.ttl = 30.0
	w.pickups.append(p)
	w.step([], [])
	check_eq(me.scrap, 20, "no second bonus")


func test_docking_right_after_the_last_raider_dies_still_pays() -> void:
	var w := _raid_world(17)
	var me := w.player_ship(0)
	for i in 120:
		me.pos = Vector2(0, -1400)
		w.step([], [])
	check(not w.raid.is_empty(), "raid on")
	var bank0 := w.bank
	for id in w.raid.ids:
		var r := w.get_ship(int(id))
		if r != null:
			r.ai["tagged"] = true
			w._kill(r)
	me.pos = Vector2(0, -100)
	me.vel = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	var paid := false
	for i in 60:
		w.step([], [])
		for e in w.events:
			if e.t == "raid_over":
				paid = true
	check(paid, "bounty paid though the captain docked at once")
	check(w.bank > bank0, "bank grew")
	check_eq(int(w.totals.raids), 1, "counts as a raid driven off")


func test_arena_clamps_lock_until_the_wave_is_clear() -> void:
	var w := SimWorld.new(SimArena.daily_seed(3))
	w.add_player("A")
	SimArena.setup(w)
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	for i in 1200:
		me.pos = Vector2(0, -(SimWorld.SAFE_RADIUS + 400.0))
		me.vel = Vector2.ZERO
		w.step([], [])
		if SimArena.left(w) > 0:
			break
	check(SimArena.left(w) > 0, "a wave came")
	me.pos = Vector2(0, -50)
	me.vel = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(str(w.players[0].state), "flying", "no docking mid-wave")
	for s in w.ships.duplicate():
		if s.team == 1 and s.sector == SimArena.SECTOR:
			w._kill(s)
	me = w.player_ship(0)
	me.pos = Vector2(0, -50)
	me.vel = Vector2.ZERO
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(str(w.players[0].state), "docked", "docks once the wave is down")


func test_a_seat_keeps_its_ship_when_the_host_flies_alone() -> void:
	var w := SimWorld.new(31)
	w.add_player("A")
	w.add_player("B")
	var big := ShipDesign.starter()
	big[Vector2i(0, -2)] = "cannon"
	w.players[1].design = big
	var solo := SimWorld.new(31)
	solo.add_player("A")
	solo.load_profile(w.profile())
	var saved := solo.profile()
	check_eq(saved.designs.size(), 2, "the absent seat's ship stays in the save")
	var again := SimWorld.new(31)
	again.add_player("A")
	again.load_profile(saved)
	var b := again.add_player("B")
	check_eq(again.players[b].design.get(Vector2i(0, -2), ""), "cannon", "the guest gets their own ship back, not a free starter")


func test_the_next_dreadnought_keeps_clear_of_living_aces() -> void:
	var bad := 0
	for sd in range(1, 300):
		var w := SimWorld.new(sd)
		w.boss_level = 1
		w._next_boss()
		for i in w.ace_pos.size():
			if (w.ace_pos[i] - w.boss_pos).length() < 4300.0:
				bad += 1
	check(bad <= 3, "lairs clear of the new Dreadnought (%d close)" % bad)


func test_the_crew_patches_to_sixty_percent_and_a_bay_goes_all_the_way() -> void:
	for bay in [false, true]:
		var w := SimWorld.new(12)
		w.add_player("A")
		var d := ShipDesign.starter()
		if bay:
			d[Vector2i(0, -2)] = "repair"
			w.unlocks.append("repair")
			w.bank = 1000
		w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
		var me := w.player_ship(0)
		check(me != null, "launched")
		var c: Vector2i = Vector2i(0, 1) if me.cells.has(Vector2i(0, 1)) else me.cells.keys()[0]
		me.cells[c].hp = me.cells[c].max * 0.1
		for i in 60 * 120:
			me.pos = Vector2(0, -300)
			me.vel = Vector2.ZERO
			me.energy = 30.0
			w.step([], [])
		var r: float = me.cells[c].hp / me.cells[c].max
		if bay:
			check(r > 0.95, "a repair bay mends fully (%.2f)" % r)
		else:
			check(r > 0.55 and r <= 0.601, "the crew patches to 60%% (%.2f)" % r)


func test_a_cleared_rock_field_stays_gone_across_a_save() -> void:
	var w := SimWorld.new(21)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	# Find a sector with rocks and break them all (and their splinters).
	var sc = null
	for i in 60:
		w.step([], [])
	for rk in w.rocks:
		sc = rk.sector
		break
	check(sc != null, "some rocks near home")
	for round in 8:
		for rk in w.rocks.duplicate():
			if rk.sector == sc:
				w._damage_rock(rk, 99999.0, rk.pos, me.id)
		w.step([], [])
	var key := "%d,%d" % [sc.x, sc.y]
	check(w.mined.has(key), "the field is marked as mined")
	var again := SimWorld.new(21)
	again.add_player("A")
	again.load_profile(w.profile())
	check(again.mined.has(key), "the save remembers it")
	again.step([], [{"type": "launch", "player": 0, "design": []}])
	for i in 120:
		again.step([], [])
	var back := 0
	for rk in again.rocks:
		if rk.sector == sc:
			back += 1
	check_eq(back, 0, "no fresh rocks after a reload")


func test_a_green_crew_meets_lone_small_ships_near_home() -> void:
	var counts := {}
	for green in [true, false]:
		var total := 0
		for sd in range(1, 25):
			var w := SimWorld.new(sd)
			w.add_player("A")
			if not green:
				w.totals.kills = SimWorld.GREEN_KILLS
			for x in range(-2, 3):
				for y in range(-2, 3):
					w._ensure_sector(Vector2i(x, y))
			for s in w.ships:
				if s.team == 1 and s.kind != "wreck" and s.kind != "mine" and SimWorld.tier_at(s.pos) < 2.0:
					total += 1
			for sc in w.sectors:
				var per := 0
				for id in w.sectors[sc].ids:
					var e := w.get_ship(int(id))
					if e != null and e.kind != "wreck" and e.ace < 0 and e.kind != "outpost" and e.kind != "cache" and e.kind != "scavenger":
						per += 1
				if green and SimWorld.tier_at((Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR) < 2.0:
					check(per <= 1, "one ship at most per sector near home for a green crew")
		counts[green] = total
	check(counts[true] < counts[false], "fewer ships for a green crew (%d vs %d)" % [counts[true], counts[false]])


func test_aim_assist_picks_the_enemy_under_the_cursor() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(3000, 0)
	_quiet(w, me.pos)
	var e := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"]]), Vector2(3000, -400), "raider", 1.0, Vector2i(50, 50))
	me.aim = e.pos + Vector2(40, 0)
	check(w._assist_target(me) == e, "aim near an enemy locks it")
	me.aim = me.pos + (e.pos - me.pos).normalized() * 150.0
	check(w._assist_target(me) == e, "aiming along the line to an enemy locks it")
	me.aim = me.pos + Vector2(0, 400)
	check(w._assist_target(me) == null, "aiming away locks nothing")


func test_a_raider_with_no_guns_or_engines_gives_up() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(3000, 0)
	_quiet(w, me.pos)
	var e := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [1, 0, "hull"], [0, 1, "engine"]]), Vector2(3000, -300), "raider", 1.0, Vector2i(50, 50))
	var kills := int(w.totals.kills)
	w._damage_cell(e, Vector2i(0, 1), 9999.0, "cannon", me.id, e.pos)
	for i in 3:
		w.step([])
	check(not e.alive, "a bare hulk is abandoned")
	check(int(w.totals.kills) == kills + 1, "the abandon counts as your kill")


func test_a_lost_ship_is_gone_until_bought_back() -> void:
	var w := _world()
	w.bank = 400
	var big := ShipDesign.starter()
	big[Vector2i(-2, 0)] = "battery"
	big[Vector2i(-1, -1)] = "cannon"
	big[Vector2i(1, -1)] = "cannon"
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(big)}])
	var me := w.player_ship(0)
	check(me != null, "launched")
	if me == null:
		return
	var spent := 400 - w.bank
	check_eq(spent, ShipDesign.cost(big) - ShipDesign.cost(ShipDesign.starter()), "paid for the new parts")
	w._destroy_cell(me, me.bridge_cell(), -1)
	w._structure()
	var pl: Dictionary = w.players[0]
	check_eq(str(pl.state), "dead")
	check(ShipDesign.same(pl.design, ShipDesign.starter()), "back in a starter")
	check(ShipDesign.same(pl.lost, big), "the old ship is up for buyback")
	check_eq(w.buyback_price(0), spent, "buying it back costs what it cost")
	for i in 400:
		w.step([], [])
	check_eq(str(pl.state), "docked")
	var bank := w.bank
	w.bank = spent - 1
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(big)}])
	check(w.player_ship(0) == null, "not without the scrap")
	w.bank = bank
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(big)}])
	check(w.player_ship(0) != null, "bought back")
	check_eq(w.bank, bank - spent)
	check(pl.lost.is_empty(), "nothing left to buy back")


func test_the_starter_is_a_loaner() -> void:
	var w := _world()
	var bare := ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"], [1, 1, "tank"], [-1, 1, "rcs"], [2, 1, "rcs"]])
	check_eq(w.refit_price(0, bare), 0, "stripping the starter pays nothing")
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(bare)}])
	check_eq(w.bank, 0)
	w.step([], [{"type": "dock", "player": 0}])
	check(w.refit_price(0, ShipDesign.starter()) > 0, "and its parts are bought again once sold")


func test_a_full_hold_takes_nothing_more_and_a_lost_hold_spills() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	_quiet(w, me.pos)
	me.vel = Vector2.ZERO
	check_eq(int(me.stats.hold), 60, "two holds")
	me.scrap = 60
	w._drop_scrap(me.cell_world(Vector2i(0, -1)), Vector2.ZERO, 5, 12.0, 55.0, true)
	for i in 30:
		w.step([{}])
	check_eq(me.scrap, 60, "full")
	var left := 0
	for p in w.pickups:
		left += p.value
	check_eq(left, 5, "the scrap stays outside")
	w.pickups.clear()
	w._destroy_cell(me, Vector2i(-1, -1), -1)
	w._structure()
	check_eq(me.scrap, 30, "one hold left")
	var spilled := 0
	for p in w.pickups:
		spilled += p.value
	check_eq(spilled, 30, "the rest spills out")


func test_bandits_pay_far_more_than_rocks() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var e := w._spawn_enemy(EnemyDesigner.build(SimRng.new(4), int(SimWorld.enemy_budget(0.7)), 0.7, "raider"), Vector2(5000, 0), "raider", 0.7, Vector2i(9, 0))
	w._destroy_cell(e, e.bridge_cell(), me.id)
	w._structure()
	var kill := 0
	for p in w.pickups:
		kill += p.value
	w.pickups.clear()
	var rk := w._add_rock(Vector2(8000, 0), SimWorld.ROCK_MAX_R, 1, Vector2i(10, 0), 0.7)
	for k in 5:
		for r in w.rocks.duplicate():
			if r.alive and (r.pos - rk.pos).length() < 300.0:
				w._damage_rock(r, 99999.0, r.pos, me.id)
		w._flush_rocks()
	var rock := 0
	for p in w.pickups:
		if (p.pos - rk.pos).length() < 400.0:
			rock += p.value
	check(kill > rock * 4, "a raider (%d) pays far more than the biggest rock (%d)" % [kill, rock])


func test_a_lost_ship_and_the_loaner_survive_a_save() -> void:
	var w := _world()
	var big := ShipDesign.starter()
	big[Vector2i(-2, 0)] = "battery"
	w.players[0].lost = big
	var p := w.profile()
	var v := _world()
	v.load_profile(JSON.parse_string(JSON.stringify(p)))
	check(ShipDesign.same(v.players[0].lost, big), "lost ship kept")
	check_eq(int(v.players[0].credit), ShipDesign.cost(ShipDesign.starter()), "the starter is still on loan")
	check_eq(v.buyback_price(0), w.buyback_price(0))


func _flying(design: Array) -> Array:
	var w := _world()
	w.unlocks = Parts.ORDER.duplicate()
	w.bank = 2000
	w.step([], [{"type": "launch", "player": 0, "design": design}])
	var me := w.player_ship(0)
	me.pos = Vector2(4000, 4000)
	_quiet(w, me.pos)
	me.vel = Vector2.ZERO
	return [w, me]


func test_a_ship_keeps_spinning_unless_a_gyro_holds_it() -> void:
	var plain := ShipDesign.to_array(ShipDesign.starter())
	var r := _flying(plain)
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	for i in 30:
		w.step([{"turn": 1.0}])
	var spin := me.spin
	check(spin > 0.5, "turning spins it up (%.2f)" % spin)
	for i in 60:
		w.step([{}])
	check(me.spin > spin * 0.9, "let go and it keeps spinning")
	var gd := ShipDesign.starter()
	gd[Vector2i(-1, -1)] = "gyro"
	gd[Vector2i(1, -1)] = "gyro"
	r = _flying(ShipDesign.to_array(gd))
	w = r[0]
	me = r[1]
	for i in 30:
		w.step([{"turn": 1.0}])
	for i in 60:
		w.step([{}])
	check_eq(me.spin, 0.0, "a gyro stops it")
	# A barely-turning ship settles by itself.
	r = _flying(plain)
	w = r[0]
	me = r[1]
	me.spin = 0.2
	for i in 30:
		w.step([{}])
	check_eq(me.spin, 0.0, "a slow drift settles")


func test_thrusters_push_sideways() -> void:
	var bare := ShipDesign.starter()
	bare.erase(Vector2i(-2, 0))
	bare.erase(Vector2i(2, 0))
	check(not ShipDesign.errors(bare).is_empty(), "no thrusters, no launch: they do the turning")
	var limp := ShipDesign.turn_rate(float(ShipDesign.stats(bare).torque), float(ShipDesign.stats(bare).mass))
	check(limp > 0.0 and limp < float(ShipDesign.stats(ShipDesign.starter()).turn) * 0.4, "shot away, the bridge's jets still turn it, slowly (%.2f)" % limp)
	var r := _flying(ShipDesign.to_array(ShipDesign.starter()))
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	for i in 60:
		w.step([{"strafe": 1.0}])
	var side := me.vel.dot(VMath.right_of(me.f))
	check(side > 40.0, "thrusters strafe (%.0f)" % side)
	check(absf(me.vel.dot(me.f)) < side * 0.1, "without pushing it forward")
	check(me.rcs.x > 0.5, "and the view knows they fire to starboard")
	# Thrusters alone push it back, without the main engine.
	r = _flying(ShipDesign.to_array(ShipDesign.starter()))
	w = r[0]
	me = r[1]
	for i in 60:
		w.step([{"fwd": -1.0}])
	check(me.vel.dot(me.f) < -40.0, "thrusters back it up (%.0f)" % me.vel.dot(me.f))
	check(not me.burning, "the main engine stays cold")


func test_a_full_hold_is_heavy() -> void:
	var r := _flying(ShipDesign.to_array(ShipDesign.starter()))
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	for i in 60:
		w.step([{"thrust": 1.0}])
	var empty := me.vel.length()
	r = _flying(ShipDesign.to_array(ShipDesign.starter()))
	w = r[0]
	me = r[1]
	me.scrap = 60
	for i in 60:
		w.step([{"thrust": 1.0}])
	check(me.vel.length() < empty * 0.93, "loaded ships are slower (%.0f vs %.0f)" % [me.vel.length(), empty])


func test_cannon_rounds_wander_and_weaken_far_out() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	_quiet(w, me.pos)
	w._fire(me, me.pos, Vector2(0, -1), Parts.weapon("cannon"), null)
	var sh: SimShot = w.shots[w.shots.size() - 1]
	var dmg0 := sh.base_damage
	var dir0 := (sh.vel - sh.carry).normalized()
	while sh.alive and sh.ttl > 0.1:
		w._step_shots()
	check(sh.damage < dmg0 * 0.6, "weaker at the end of its flight (%.1f of %.1f)" % [sh.damage, dmg0])
	check(absf(sh.drift) < 0.001 or (sh.vel - sh.carry).normalized().dot(dir0) < 0.9999, "it wandered off line")


func test_rockets_lock_on() -> void:
	var w := _world()
	w.unlocks = Parts.ORDER.duplicate()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = Vector2(4000, 4000)
	_quiet(w, me.pos)
	var e := w._spawn_enemy(ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"]]), me.pos + Vector2(250, -500), "raider", 1.0, Vector2i(50, 50))
	w._fire(me, me.pos, Vector2(0, -1), Parts.weapon("rocket"), e)
	var sh: SimShot = w.shots[w.shots.size() - 1]
	var hit := false
	for i in 150:
		e.vel = Vector2.ZERO
		e.pos = me.pos + Vector2(250, -500)
		w._step_shots()
		if not sh.alive:
			hit = true
			break
	w._process_blasts()
	check(hit and (e.cells.size() < 2 or e.hp_fraction() < 1.0), "a rocket fired straight up curves onto a target off to the side")


## Scrap in every scavenger cache.
func _cached(w: SimWorld) -> int:
	var n := 0
	for s in w.ships:
		if s.alive and s.kind == "cache":
			n += s.scrap
	return n


func test_scavengers_steal_scrap_and_stash_it() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var sc := Vector2i(1, 0)
	var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
	me.pos = center + Vector2(0, 1600)
	_quiet(w, center)
	w.rocks.clear()
	var ids := SimScavengers.spawn_pack(w, sc, SimRng.new(3), 0.5, false, 2)
	var cache := w.get_ship(int(ids[0]))
	check_eq(cache.kind, "cache")
	var stash := _cached(w)
	w._drop_scrap(cache.pos + Vector2(300, 150), Vector2.ZERO, 36)
	w._drop_scrap(cache.pos + Vector2(-250, 200), Vector2.ZERO, 36)
	for i in 60 * 80:
		me.pos = center + Vector2(0, 1600)
		me.vel = Vector2.ZERO
		w.step([{}])
	var floating := 0
	for p in w.pickups:
		floating += p.value
	check(floating < 20, "the scavengers took it (%d left)" % floating)
	check(_cached(w) > stash, "and stashed some at their caches")
	var kills := int(w.totals.kills)
	var before := 0
	for p in w.pickups:
		before += p.value
	var load := cache.scrap
	w._destroy_cell(cache, cache.bridge_cell(), me.id)
	w._structure()
	var after := 0
	for p in w.pickups:
		after += p.value
	check(after - before >= load, "a broken cache spills its stash")
	check_eq(int(w.totals.kills), kills, "a cache is not a kill")


func test_scavengers_fly_nearest_home() -> void:
	var near := 0
	var raiders_near := 0
	for sd in range(1, 13):
		var w := SimWorld.new(sd)
		w.add_player("A")
		w.totals.kills = 10
		for x in range(-3, 4):
			for y in range(-3, 4):
				w._ensure_sector(Vector2i(x, y))
		for s in w.ships:
			if SimWorld.tier_at(s.pos) < SimScavengers.BAND - 0.1 and s.team == 1 and s.ace < 0:
				if s.kind == "scavenger":
					near += 1
				elif s.kind == "raider" or s.kind == "hauler":
					raiders_near += 1
	check(near > 0, "scavengers near home (%d)" % near)
	check_eq(raiders_near, 0, "no raiders in the scavengers' band")


func _hulk(w: SimWorld, at: Vector2) -> SimShip:
	var d := ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"], [-1, 0, "hull"], [1, 0, "hull"],
		[-1, -1, "armor"], [1, -1, "armor"], [0, -1, "cannon"], [-2, 0, "hull"], [2, 0, "hull"], [0, 2, "hull"]])
	var e := w._spawn_enemy(d, at, "raider", 1.0, Vector2i(50, 50))
	e.f = Vector2(0.6, -0.8)
	e.spin = 0.0
	var was := {}
	for c in e.cells:
		was[c] = e.cell_world(c)
	w._kill(e)
	for h in w.ships:
		if h.kind == "wreck" and h.ai.get("hulk", false):
			for c in h.cells:
				check((h.cell_world(c) - was[c]).length() < 0.01, "part %s stayed where it was" % str(c))
			return h
	return null


func test_a_dead_raider_leaves_a_hulk_to_cut_parts_from() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var kills0 := int(w.totals.kills)
	var e := _hulk(w, me.pos + Vector2(0, -150))
	check(e != null and e.alive and w.ship_by_id.has(e.id), "the hulk stays")
	if e == null:
		return
	check_eq(e.kind, "wreck")
	check(e.ai.get("hulk", false), "marked as a hulk")
	check(e.cells.size() >= 2, "sound parts kept (%d)" % e.cells.size())
	check_eq(int(w.totals.kills), kills0 + 1, "still counts as a kill")
	var n := e.cells.size()
	for i in 30:
		w.step([{}])
	check(e.alive and e.cells.size() == n, "a hulk without a bridge holds together")


func test_the_torch_cuts_a_part_free_only_while_matched() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var e := _hulk(w, me.pos + Vector2(0, -110))
	if e == null:
		check(false, "a hulk")
		return
	e.vel = Vector2.ZERO
	e.ai.spin = 0.0
	var n := e.cells.size()
	var tg := w.cut_target(me)
	# Nothing in reach without the torch's range.
	check(not tg.is_empty(), "a part in reach")
	if tg.is_empty():
		return
	var at: Vector2 = (tg[0] as SimShip).cell_world(tg[1])
	# Slipping past each other: the torch can't bite.
	e.vel = Vector2(90, 0)
	for i in 20:
		me.vel = Vector2.ZERO
		w.step([{"aim": at, "salvage": true}])
	check(me.cut.is_empty() or float(me.cut.t) == 0.0, "no progress while slipping")
	e.vel = Vector2.ZERO
	e.pos = me.pos + Vector2(0, -110)
	var freed := false
	for i in 60 * 8:
		me.vel = Vector2.ZERO
		e.vel = Vector2.ZERO
		w.step([{"aim": w.cut_target(me)[0].cell_world(w.cut_target(me)[1]) if not w.cut_target(me).is_empty() else at, "salvage": true}])
		for ev in w.events:
			if ev.t == "cut_free":
				freed = true
		if freed:
			break
	check(freed, "a part came free")
	check_eq(e.cells.size(), n - 1, "and left the hulk")
	var parts := 0
	for p in w.pickups:
		if p.kind == "part":
			parts += 1
	check_eq(parts, 1, "floating loose")


func test_a_cut_part_rides_home_and_is_fitted_free() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	# A part with no blueprint yet.
	var id := ""
	for pid in Parts.ORDER:
		if not (pid in w.unlocks) and Parts.weapon(pid).is_empty():
			id = pid
			break
	check(id != "", "some part is still locked")
	var mouth := me.cell_world(Vector2i(0, -1))
	var p := _chunk(w, mouth + me.f * 40.0, -me.f * 20.0, 1)
	p.kind = "part"
	p.part = id
	for i in 90:
		w.step([{}])
		if not me.salvage.is_empty():
			break
	check_eq(me.salvage, [id], "caught whole")
	check_eq(SimWorld.hold_used(me), SimWorld.PART_SPACE, "it takes hold space")
	me.pos = Vector2(0, 50)
	w.step([], [{"type": "dock", "player": 0}])
	check_eq(int(w.stock.get(id, 0)), 1, "into the store")
	var d := ShipDesign.starter()
	d[Vector2i(0, -2)] = id
	if not ShipDesign.errors(d).is_empty():
		d.erase(Vector2i(0, -2))
		d[Vector2i(2, 0)] = id
	check(w.build_errors(0, d).is_empty(), "a stored part fits without its blueprint: %s" % str(w.build_errors(0, d)))
	check_eq(w.refit_price(0, d), 0, "and costs nothing")
	var d2 := d.duplicate()
	d2[Vector2i(-2, 0)] = id
	check(not w.build_errors(0, d2).is_empty(), "but only as many as are in store")
	w.step([], [{"type": "launch", "player": 0, "design": ShipDesign.to_array(d)}])
	check_eq(w.players[0].state, "flying")
	check_eq(int(w.stock.get(id, 0)), 0, "used up")
	w.stock["hull"] = 2
	var w2 := _world()
	w2.load_profile(w.profile())
	check_eq(int(w2.stock.get("hull", 0)), 2, "the store survives a save")


func test_salvage_input_survives_the_wire() -> void:
	var e := NetSession.encode_input({"aim": Vector2(5, 6), "salvage": true})
	check_eq(e.get("c", 0), 1)
	check(NetSession.decode_input(e).salvage, "decoded")
	check(not NetSession.decode_input(NetSession.encode_input({"aim": Vector2(1, 1)})).salvage, "off by default")


func test_engines_burn_reaction_mass_and_a_dry_ship_crawls() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var cap := float(me.stats.fuel)
	check(cap > 0.0 and me.fuel == cap, "launched full (%.0f)" % me.fuel)
	for i in 120:
		w.step([{"thrust": 1.0}])
	check(me.fuel < cap - 1.0, "burning uses reaction mass (%.1f)" % (cap - me.fuel))
	var fast := me.vel.length()
	me.fuel = 0.0
	me.vel = Vector2.ZERO
	for i in 120:
		w.step([{"thrust": 1.0}])
	check(me.vel.length() < fast * 0.4, "dry, only the bridge jets push (%.0f vs %.0f)" % [me.vel.length(), fast])
	check(me.vel.length() > 5.0, "but they still push")
	# Heavier ships get less Δv from the same tank.
	var heavy := ShipDesign.stats(ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"], [-1, 0, "armor"], [1, 0, "armor"], [0, -1, "armor"], [-1, 1, "armor"], [1, 1, "armor"]]))
	check(float(heavy.fuel) / float(heavy.mass) < cap / float(me.stats.mass), "armour costs Δv")


func test_ice_scooped_through_the_intake_refuels() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	me.fuel = 50.0
	var mouth := me.cell_world(Vector2i(0, -1))
	var p := _chunk(w, mouth + me.f * 40.0, -me.f * 20.0, 30)
	p.kind = "ice"
	for i in 90:
		w.step([{}])
		if not p.alive:
			break
	check(not p.alive, "swallowed")
	check(absf(me.fuel - 80.0) < 0.5, "into the tanks (%.1f)" % me.fuel)
	check_eq(SimWorld.hold_used(me), 0, "not the hold")


func test_ice_fields_break_into_ice() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var found: SimRock = null
	for y in range(-8, 9):
		for x in range(-8, 9):
			w._ensure_sector(Vector2i(x, y))
	for rk in w.rocks:
		if rk.ice:
			found = rk
			break
	check(found != null, "some field is ice")
	if found == null:
		return
	w._damage_rock(found, 1.0e6, found.pos, w.player_ship(0).id)
	var ice := 0
	for p in w.pickups:
		if p.kind == "ice":
			ice += p.value
	check(ice > 20, "it left reaction mass (%d)" % ice)


func test_holds_only_count_when_linked_to_an_intake() -> void:
	var d := ShipDesign.from_array([[0, -1, "intake"], [0, 0, "bridge"], [0, 1, "engine"], [1, 0, "cargo"], [-1, -1, "cargo"]])
	var st := ShipDesign.stats(d)
	check_eq(int(st.hold), 30, "only the hold touching the intake")
	check_eq(int(st.unlinked_holds), 1)
	# A conduit carries the link across.
	d[Vector2i(1, -1)] = "conduit"
	check_eq(int(ShipDesign.stats(d).hold), 60, "linked through a conduit")
	# And holds pass it along a chain.
	d[Vector2i(2, 0)] = "cargo"
	check_eq(int(ShipDesign.stats(d).hold), 90, "a chain of holds")


func test_tanks_only_feed_when_linked_to_an_engine() -> void:
	var d := ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"], [-1, 0, "tank"], [1, 1, "tank"]])
	var st := ShipDesign.stats(d)
	check_eq(float(st.fuel), 240.0, "only the tank beside the engine")
	check_eq(int(st.unlinked_tanks), 1)
	d[Vector2i(-1, 1)] = "conduit"
	check_eq(float(ShipDesign.stats(d).fuel), 480.0, "piped in")


func test_engines_only_fire_with_a_tank_feeding_them() -> void:
	var dry := ShipDesign.from_array([[0, 0, "bridge"], [-1, 1, "engine"], [0, 1, "hull"], [1, 1, "engine"], [-1, 0, "rcs"], [1, 0, "rcs"]])
	check(not ShipDesign.errors(dry).is_empty(), "no tank, no launch")
	var st := ShipDesign.stats(dry)
	check_eq(int(st.unfed_engines), 2)
	check_eq(float(st.burn), 0.0, "nothing burns")
	check(Adjacency.unlinked(dry).has(Vector2i(-1, 1)), "the yard flags the dry engine")
	var half := dry.duplicate()
	half[Vector2i(-2, 1)] = "tank"
	var hs := ShipDesign.stats(half)
	check_eq(int(hs.unfed_engines), 1, "a tank feeds the engine it touches (and the hull stops the line)")
	check(ShipDesign.errors(half).is_empty(), "one fed engine is enough to fly")
	check(float(hs.thrust) < float(hs.thrust_all), "the dry engine doesn't push")
	# In flight: the fed engine pushes, a dry ship drifts on the bridge's jets.
	var r := _flying(ShipDesign.to_array(half))
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	for i in 60:
		w.step([{"thrust": 1.0}])
	var fed_v := me.vel.length()
	me.fuel = 0.0
	me.vel = Vector2.ZERO
	for i in 60:
		w.step([{"thrust": 1.0}])
	check(me.vel.length() < fed_v * 0.3, "dry, only the thrusters push (%.0f vs %.0f)" % [me.vel.length(), fed_v])


func test_fuel_state_reads_whether_you_can_get_home() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	check_eq(w.fuel_state(me), 0, "a full tank is fine")
	var per := SimWorld.EXHAUST / float(me.stats.mass)
	me.fuel = (w.dv_home(me) * 1.3) / per
	check_eq(w.fuel_state(me), 1, "low: turn back while it still covers the trip")
	me.fuel = (w.dv_home(me) * 0.8) / per
	check_eq(w.fuel_state(me), 2, "bingo: less than it takes to get home")
	me.vel = Vector2(600, 0)
	check(w.dv_home(me) > 600.0, "drift has to be killed first")
	me.fuel = 0.0
	check_eq(w.fuel_state(me), 3, "dry")


func test_thrusters_turn_the_ship_harder_far_out() -> void:
	var base := ShipDesign.from_array([[0, 0, "bridge"], [0, 1, "engine"], [1, 1, "tank"], [-1, 0, "hull"], [1, 0, "hull"], [-2, 0, "hull"], [2, 0, "hull"]])
	var near := base.duplicate()
	near[Vector2i(-1, 0)] = "rcs"
	near[Vector2i(1, 0)] = "rcs"
	var far := base.duplicate()
	far[Vector2i(-2, 0)] = "rcs"
	far[Vector2i(2, 0)] = "rcs"
	var t0 := float(ShipDesign.stats(base).torque)
	var t1 := float(ShipDesign.stats(near).torque)
	var t2 := float(ShipDesign.stats(far).torque)
	check(t1 > t0 * 1.5, "thrusters turn the ship (%.2f vs %.2f)" % [t1, t0])
	check(t2 > t1 * 1.2, "more out on the flanks (%.2f vs %.2f)" % [t2, t1])
	check_eq(float(Parts.get_def("engine").get("torque", 0.0)), 0.0, "engines don't turn it")
	# Turning costs no fuel, even dry.
	var r := _flying(ShipDesign.to_array(far))
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var f0 := me.fuel
	for i in 60:
		w.step([{"turn": 1.0}])
	check_eq(me.fuel, f0, "turning is free")
	me.fuel = 0.0
	var h := me.f
	for i in 30:
		w.step([{"turn": 1.0}])
	check(absf(h.angle_to(me.f)) > 0.3, "and works dry")


func test_boosters_lift_the_parts_they_touch() -> void:
	var gun := {Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "cannon"}
	var base := ShipDesign.stats(gun)
	var boosted := gun.duplicate()
	boosted[Vector2i(2, 0)] = "overcharger"
	var m := Adjacency.mods(boosted)
	check(m.has(Vector2i(1, 0)) and float(m[Vector2i(1, 0)].dmg) > 0.3, "the cannon is overcharged")
	check(not m.has(Vector2i(0, 0)), "boosters only reach what they can lift")
	check(float(ShipDesign.stats(boosted).dps) > float(base.dps) * 1.3, "more damage a second")
	var w := _ship_of(boosted)
	var cw: Dictionary = w.weapon(Vector2i(1, 0))
	check(float(cw.damage) > float(Parts.weapon("cannon").damage) * 1.3, "the ship fires boosted rounds")
	# Range reaches the shell's flight time; a rangefinder and an overcharger stack.
	boosted[Vector2i(1, -1)] = "rangefinder"
	var w2 := _ship_of(boosted)
	check(float(w2.weapon(Vector2i(1, 0)).ttl) > float(Parts.weapon("cannon").ttl) * 1.25, "longer reach")
	check(float(w2.weapon(Vector2i(1, 0)).damage) > float(Parts.weapon("cannon").damage) * 1.3, "still overcharged")
	# Shoot the booster away and the gun goes back to stock.
	var sw := _world()
	var s := sw._spawn_enemy(boosted, Vector2(4000, 0), "raider", 1.0, Vector2i(50, 50))
	sw._destroy_cell(s, Vector2i(2, 0), -1)
	sw._structure()
	check_eq(float(s.weapon(Vector2i(1, 0)).damage), float(Parts.weapon("cannon").damage), "booster gone")


func _ship_of(d: Dictionary) -> SimShip:
	var s := SimShip.new()
	s.setup(d, Vector2.ZERO, Vector2(0, -1))
	return s


func test_bulkheads_and_plates_harden_their_neighbours() -> void:
	var d := {Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "hull", Vector2i(2, 0): "bulkhead"}
	var s := _ship_of(d)
	check(float(s.cells[Vector2i(1, 0)].max) > float(Parts.get_def("hull").hp) * 1.3, "a braced hull")
	var p := _ship_of({Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "armor", Vector2i(2, 0): "armor"})
	check(float(p.cells[Vector2i(1, 0)].max) > float(Parts.get_def("armor").hp) * 1.05, "interlocked plates")


func test_reactors_run_hotter_together() -> void:
	var apart := ShipDesign.stats({Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "reactor", Vector2i(-1, 0): "reactor"})
	var packed := ShipDesign.stats({Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 0): "reactor", Vector2i(2, 0): "reactor"})
	check(float(packed.gen) > float(apart.gen) + 1.0, "%.1f vs %.1f" % [packed.gen, apart.gen])


func test_the_starter_is_fully_linked() -> void:
	var st := ShipDesign.stats(ShipDesign.starter())
	check_eq(int(st.hold), 60, "both holds linked")
	check_eq(int(st.unlinked_holds), 0)
	check(ShipDesign.errors(ShipDesign.starter()).is_empty(), "flies")
	check_eq(ShipDesign.open_intakes(ShipDesign.starter()), 1, "mouth clear")


func test_new_parts_have_glyphs() -> void:
	var have := {}
	for ch in EnemyDesigner.GLYPHS:
		have[EnemyDesigner.GLYPHS[ch]] = true
	for id in Parts.ORDER:
		check(have.has(id), "%s has a code letter" % id)


# ---------------------------------------------------------------- rooms and gates

func _rooms_world(seed_v := 5) -> SimWorld:
	var w := SimWorld.new(seed_v)
	w.add_player("A")
	w.use_rooms()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	return w


func test_every_room_is_as_many_gates_from_home_as_its_ring() -> void:
	var w := SimWorld.new(3)
	w.use_rooms()
	var bad := 0
	for r in SimRooms.all_rooms():
		if SimRooms.hops(w, r, SimRooms.HOME) != SimRooms.ring(r):
			bad += 1
		for n in SimRooms.links(w.seed_value, r):
			check(SimRooms.linked(w.seed_value, n, r), "gates work both ways")
	check(bad == 0, "every room reaches home in ring-many gates (%d don't)" % bad)
	check(SimRooms.links(w.seed_value, SimRooms.HOME).size() == 4, "home has a gate on every side")
	# Bubbles never touch.
	for r in SimRooms.all_rooms():
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			check(SimRooms.radius(r) + SimRooms.radius(r + d) + 800.0 < SimRooms.SPACING, "a gap of void between rooms")


func test_rooms_get_more_dangerous_ring_by_ring() -> void:
	for k in range(1, SimRooms.MAX_RING + 1):
		for r in SimRooms.ring_rooms(k):
			var t := SimRooms.room_tier(r)
			check(t >= float(k - 1) and t < float(k), "ring %d room within its band (%.2f)" % [k, t])
	check(SimRooms.tier(Vector2(0, -500)) == 0.0, "home is safe near the station")
	var w := SimWorld.new(1)
	w.use_rooms()
	check(w.danger_at(SimRooms.center(Vector2i(0, 3))) > 2.0, "the world's danger follows the rooms")


func test_a_rooms_wall_throws_a_ship_back() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	s.pos = Vector2(SimRooms.HOME_RADIUS + 50.0, 0)
	s.vel = Vector2(300, 0)
	w.step([{}], [])
	check(s.pos.length() <= SimRooms.HOME_RADIUS, "back inside the wall")
	check(s.vel.x < 0.0, "bounced back in")


func test_a_gate_carries_a_captain_and_their_tow_to_the_next_room() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var b: Vector2i = SimRooms.links(w.seed_value, SimRooms.HOME)[0]
	s.pos = SimRooms.gate_pos(SimRooms.HOME, b) - Vector2(b) * 30.0
	var wreck := w._spawn_ship(EnemyDesigner.from_rows(["H", "B"]), s.pos - Vector2(b) * 110.0, Vector2(0, -1), 1, "wreck")
	s.tow = wreck.id
	s.vel = Vector2(b) * 120.0
	var jumped := false
	for i in 3:
		w.step([{}], [])
		for e in w.events:
			if e.t == "gate":
				jumped = true
	check(jumped, "a gate event")
	check(SimRooms.room_of(s.pos) == b, "the captain is in the next room")
	check(SimRooms.room_of(wreck.pos) == b, "the tow came too")
	check(SimRooms.charted(w, b) >= 2, "the room is charted")
	check(s.vel.length() <= SimRooms.EXIT_SPEED, "out of the gate no faster than the cap")
	# Straight back is blocked for a moment (no ping-pong).
	s.pos = SimRooms.gate_pos(b, SimRooms.HOME)
	w.step([{}], [])
	check(SimRooms.room_of(s.pos) == b, "no jump while the gate cools")


func test_gates_on_stay_sealed_until_the_room_is_swept() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var a: Vector2i = SimRooms.links(w.seed_value, SimRooms.HOME)[0]
	var b := Vector2i.ZERO
	for n in SimRooms.links(w.seed_value, a):
		if n != SimRooms.HOME:
			b = n
	check(b != Vector2i.ZERO, "room %s has a gate on" % SimRooms.key(a))
	for o in w.ships.duplicate():
		if o.team == 1:
			w._remove_ship(o)
	var e := w._spawn_enemy(EnemyDesigner.build(w.rng, 80, 1.0, "raider"), SimRooms.center(a) + Vector2(300, 300), "raider", 1.0, Vector2i(999, 999))
	e.ai["passive"] = true
	SimRooms._enter(w, 0, a)
	var into := func() -> bool:
		s.pos = SimRooms.gate_pos(a, b) - Vector2(b - a) * 30.0
		s.vel = Vector2(b - a) * 120.0
		s.gate_until = 0
		for i in 3:
			w.step([{}], [])
		return SimRooms.room_of(s.pos) == b
	check(SimRooms.sealed(w, a, b), "sealed with a raider in the room")
	check(not into.call(), "bounced off the sealed gate")
	check(SimRooms.room_of(s.pos) == a, "still in the room")
	check(not SimRooms.sealed(w, a, SimRooms.HOME), "the way home is open")
	w._remove_ship(e)
	check(not SimRooms.sealed(w, a, b), "open once the room is clear")
	check(into.call(), "through it now")


func test_raiders_only_go_for_captains_in_their_own_room() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var b: Vector2i = SimRooms.links(w.seed_value, SimRooms.HOME)[0]
	# A raider just across the void from the captain: close, but another room.
	s.pos = SimRooms.gate_pos(SimRooms.HOME, b) - Vector2(b) * 400.0
	var at := SimRooms.center(b) - Vector2(b) * (SimRooms.radius(b) - 200.0)
	var e := w._spawn_enemy(EnemyDesigner.build(w.rng, 80, 1.0, "raider"), at, "raider", 1.0, Vector2i(999, 999))
	for i in 60:
		s.pos = SimRooms.gate_pos(SimRooms.HOME, b) - Vector2(b) * 400.0
		w.step([{}], [])
	check(int(e.ai.get("target", -1)) != s.id, "no target through the wall")


func test_deep_launch_goes_to_a_charted_room_for_a_fee() -> void:
	var w := SimWorld.new(5)
	w.add_player("A")
	w.use_rooms()
	var r: Vector2i = SimRooms.ring_rooms(2)[0]
	w.bank = 1000
	w.step([], [{"type": "launch", "player": 0, "design": [], "room": SimRooms.key(r)}])
	check(w.player_ship(0) == null, "an uncharted room can't be launched to")
	SimRooms.chart(w, r, 2)
	w.step([], [{"type": "launch", "player": 0, "design": [], "room": SimRooms.key(r)}])
	var s := w.player_ship(0)
	check(s != null, "launched")
	check(SimRooms.room_of(s.pos) == r, "out in the charted room")
	check(w.bank == 1000 - SimRooms.launch_fee(r), "the fee is paid (%d)" % w.bank)
	check(SimRooms.launch_fee(r) > SimRooms.launch_fee(SimRooms.ring_rooms(1)[0]), "deeper costs more")


func test_sweeping_a_room_drops_a_cache_and_scouts_its_gates() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var r: Vector2i = SimRooms.ring_rooms(2)[1]
	s.pos = SimRooms.center(r)
	s.vel = Vector2.ZERO
	var cleared := false
	for i in 400:
		s.pos = SimRooms.center(r)
		s.vel = Vector2.ZERO
		s.cells[Vector2i.ZERO].hp = 999.0
		# The crew sweeps the room: everything hostile in it dies.
		if i == 100:
			for o in w.ships:
				if o.alive and o.team == 1 and SimRooms.room_of(o.pos) == r:
					o.alive = false
		w.step([{}], [])
		for e in w.events:
			if e.t == "room_clear":
				cleared = true
	var had := 0
	check(SimRooms.charted(w, r) >= 2, "visited")
	# Only rooms that held something can be swept.
	if cleared:
		check(SimRooms.charted(w, r) == 3, "cleared on the chart")
		for n in SimRooms.links(w.seed_value, r):
			check(SimRooms.charted(w, n) >= 1, "its gates are scouted")
	else:
		for o in w.ships:
			if o.team == 1 and o.kind in ["raider", "hauler", "outpost", "scavenger"]:
				had += 1
		check(had == 0, "a room with raiders in it got swept")


func test_rooms_and_the_chart_survive_a_save() -> void:
	var w := _rooms_world(9)
	var r: Vector2i = SimRooms.ring_rooms(3)[2]
	SimRooms.chart(w, r, 3)
	var prof := w.profile()
	var w2 := SimWorld.new(9)
	w2.add_player("A")
	w2.load_profile(JSON.parse_string(JSON.stringify(prof)))
	w2.use_rooms(prof)
	check(w2.rooms_on, "rooms on")
	check(SimRooms.charted(w2, r) == 3, "the chart kept")
	check(w2.boss_room == w.boss_room, "the Dreadnought in the same room")
	check(w2.ace_rooms == w.ace_rooms, "aces in the same rooms")


func test_sectors_outside_the_bubbles_stay_empty() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var b: Vector2i = SimRooms.ring_rooms(2)[0]
	s.pos = SimRooms.center(b)
	for i in 120:
		s.pos = SimRooms.center(b)
		s.vel = Vector2.ZERO
		w.step([{}], [])
	for rk in w.rocks:
		check(SimRooms.inside(rk.pos, rk.radius), "rock inside a bubble")
	for o in w.ships:
		check(SimRooms.inside(o.pos), "%s inside a bubble" % o.kind)


func test_routes_go_gate_by_gate() -> void:
	var w := SimWorld.new(2)
	w.use_rooms()
	var far: Vector2i = SimRooms.ring_rooms(3)[4]
	var p := SimRooms.center(far)
	var cur := SimRooms.HOME
	var steps := 0
	while cur != far and steps < 10:
		var nx := SimRooms.next_hop(w, cur, far)
		check(SimRooms.linked(w.seed_value, cur, nx), "each hop is a gate")
		check(SimRooms.nav_point(w, SimRooms.center(cur), p) == SimRooms.gate_pos(cur, nx), "steer for that gate")
		cur = nx
		steps += 1
	check(cur == far and steps == 3, "there in three gates")


func test_the_jump_beacon_brings_a_captain_home_from_a_swept_room() -> void:
	var w := _rooms_world()
	var s := w.player_ship(0)
	var r: Vector2i = SimRooms.ring_rooms(2)[0]
	s.pos = SimRooms.center(r)
	w.step([{}], [])
	for o in w.ships:
		if o.team == 1:
			o.alive = false
	w.step([{}], [{"type": "jump_home", "player": 0}])
	check(SimRooms.room_of(s.pos) == r, "no beacon, no jump")
	w.upgrades.append("beacon")
	check(not SimRooms.can_jump_home(w, 0), "not from a room that isn't swept")
	SimRooms.chart(w, r, 3)
	check(SimRooms.can_jump_home(w, 0), "ready in a swept room")
	w.step([{}], [{"type": "jump_home", "player": 0}])
	check(SimRooms.room_of(s.pos) == SimRooms.HOME, "home")
	check(s.pos.length() < SimWorld.SAFE_RADIUS, "inside the station's guns")
	s.pos = SimRooms.center(r)
	check(not SimRooms.can_jump_home(w, 0), "once a sortie")


func test_the_gate_relay_halves_deep_launch() -> void:
	var w := SimWorld.new(5)
	w.add_player("A")
	w.use_rooms()
	var r: Vector2i = SimRooms.ring_rooms(4)[0]
	var full := SimRooms.deep_fee(w, r)
	w.upgrades.append("relay")
	check(SimRooms.deep_fee(w, r) == full / 2, "half price")
	check(SimRooms.deep_fee(w, SimRooms.HOME) == 0, "home is free")


## A ship sitting still in quiet space, with no rocks or loose scrap about.
func _still(design: Dictionary) -> Array:
	var r := _flying(ShipDesign.to_array(design))
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	w.rocks.clear()
	w.pickups.clear()
	me.vel = Vector2.ZERO
	me.f = Vector2(0, -1)
	return r


## Fires a ship's guns at a point for a while (no fire assist: the helm is held) and
## counts the shots that left it.
func _shots_at(w: SimWorld, me: SimShip, at: Vector2, ticks: int) -> int:
	var n := 0
	for i in ticks:
		me.vel = Vector2.ZERO
		w.step([{"aim": at, "fire": true, "face": Vector2(0, -1)}])
		for e in w.events:
			if e.t == "fire" and int(e.get("ship", -1)) == me.id:
				n += 1
	return n


func test_fixed_guns_only_fire_inside_their_arc() -> void:
	var d := {Vector2i(0, 0): "bridge", Vector2i(0, 1): "engine", Vector2i(1, 1): "tank", Vector2i(1, 0): "reactor", Vector2i(-1, 0): "cannon", Vector2i(-1, 1): "rcs", Vector2i(2, 1): "rcs"}
	var r := _still(d)
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	check(_shots_at(w, me, me.pos + Vector2(0, 400), 90) == 0, "a bow gun won't fire astern")
	check(_shots_at(w, me, me.pos + Vector2(-60, -400), 90) > 0, "but fires ahead")
	check(_shots_at(w, me, me.pos + Vector2(-400, 0), 90) == 0, "and not abeam")
	# Turned to port, the same gun covers the side.
	var r2 := _flying(ShipDesign.to_array(d, {Vector2i(-1, 0): 3}))
	var w2: SimWorld = r2[0]
	var me2: SimShip = r2[1]
	w2.rocks.clear()
	me2.f = Vector2(0, -1)
	check_eq(int(me2.cells[Vector2i(-1, 0)].rot), 3, "the turned mount came through the launch")
	check(_shots_at(w2, me2, me2.pos + Vector2(-400, 0), 90) > 0, "a port mount fires to port")
	check(_shots_at(w2, me2, me2.pos + Vector2(0, -400), 90) == 0, "but not ahead")


func test_gun_mounts_survive_saves_codes_and_the_mirror() -> void:
	var d := ShipDesign.starter()
	var m := {Vector2i(-1, 0): 3, Vector2i(1, 0): 1, Vector2i(0, 0): 2}
	var arr := ShipDesign.to_array(d, m)
	var back := ShipDesign.mounts_from_array(arr)
	check_eq(back.size(), 2, "only guns keep a turn (the bridge can't)")
	check_eq(int(back.get(Vector2i(-1, 0), 0)), 3, "port gun")
	check(ShipDesign.from_array(arr).size() == d.size(), "the design reads back whole")
	var code := ShipDesign.to_code(d, m)
	var cm := ShipDesign.mounts_from_code(code)
	check_eq(int(cm.get(Vector2i(1, 0), 0)), 1, "a share code carries the turns (%s)" % code)
	check(ShipDesign.from_code(code).size() == d.size(), "and the design")
	check_eq(ShipDesign.mirror_mount(1), 3, "starboard mirrors to port")
	check_eq(ShipDesign.mirror_mount(2), 2, "astern stays astern")
	var w := SimWorld.new(3)
	w.add_player("A")
	w.step([], [{"type": "launch", "player": 0, "design": arr}])
	var w2 := SimWorld.new(3)
	w2.add_player("A")
	w2.load_profile(w.profile())
	check_eq(int(w2.players[0].mounts.get(Vector2i(1, 0), 0)), 1, "the mounts outlive a save")


func test_holding_fire_swings_the_guns_onto_the_aim() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var at := me.pos + Vector2(500, 0)
	for i in 180:
		w.step([{"aim": at, "fire": true}])
	check(me.f.dot(Vector2(1, 0)) > 0.95, "the bow came round onto the aim (%.2f)" % me.f.dot(Vector2(1, 0)))
	# A hand on the helm wins.
	for i in 120:
		w.step([{"aim": me.pos + Vector2(0, 500), "fire": true, "turn": -1.0}])
	check(me.f.dot(Vector2(0, 1)) < 0.9, "turning by hand isn't overridden")


func test_the_flight_computer_puts_a_drifting_chunk_in_clean() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var p := _chunk(w, me.pos + Vector2(260, 180), Vector2(-20, 35), 10)
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	var dents := 0
	for i in 60 * 10:
		var t := FlightComputer.target_state(w, "pickup", p.id)
		if t.is_empty():
			break
		w.step([FlightComputer.approach(w, me, t, 1.0, 0.0, -1.0)[0]])
		for e in w.events:
			if e.t == "clang" and e.get("intake", false):
				dents += 1
	check_eq(me.scrap, 10, "in the hold")
	check_eq(dents, 0, "it never came in too fast")
	check_eq(me.cells[Vector2i(0, -1)].hp, hp0, "the intake is unhurt")


func test_the_flight_computer_holds_a_lock_and_stops_a_ship() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	# Hold: match a chunk's drift and keep the range.
	var p := _chunk(w, me.pos + Vector2(0, -300), Vector2(40, 0), 5)
	for i in 60 * 6:
		w.step([FlightComputer.approach(w, me, FlightComputer.target_state(w, "pickup", p.id), 0.0, 0.0, 300.0)[0]])
	check((me.vel - p.vel).length() < 6.0, "drifting with it (%.1f m/s off)" % (me.vel - p.vel).length())
	check(absf((p.pos - me.pos).length() - 300.0) < 60.0, "about the range it was told (%.0f)" % (p.pos - me.pos).length())
	# Stop: from a fast sideways drift, back to rest.
	w.pickups.clear()
	me.vel = Vector2(260, 90)
	for i in 60 * 8:
		w.step([FlightComputer.stop(w, me)])
	check(me.vel.length() < 3.0, "at rest (%.1f m/s)" % me.vel.length())


func test_the_flight_computer_holds_a_set_velocity_and_heading() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	# Against still space: off to the side, facing up the screen once it is there.
	var want := Vector2(150, 40)
	var up := Vector2(0, -1)
	for i in 60 * 10:
		w.step([FlightComputer.hold(w, me, want, up)])
	check((me.vel - want).length() < 4.0, "at the velocity it was set (%.1f off)" % (me.vel - want).length())
	check(me.f.dot(up) > 0.97, "facing the heading it was given (%.2f)" % me.f.dot(up))
	# Against a drifting chunk, set to fly past it: the same relative velocity.
	var p := _chunk(w, me.pos + Vector2(0, -900), Vector2(-30, 20), 5)
	var rel := Vector2(0, 60)
	for i in 60 * 8:
		w.step([FlightComputer.hold(w, me, p.vel + rel)])
	check(((me.vel - p.vel) - rel).length() < 4.0, "holding the velocity against the chunk (%.1f off)" % ((me.vel - p.vel) - rel).length())


func test_a_set_velocity_into_a_rock_stops_short_of_it() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var rat := me.pos + Vector2(0, -700)
	var rk := w._add_rock(rat, 50.0, 1, Vector2i(int(floor(rat.x / SimWorld.SECTOR)), int(floor(rat.y / SimWorld.SECTOR))), 0.0)
	var hp0 := 0.0
	for c in me.cells:
		hp0 += float(me.cells[c].hp)
	var hit := false
	for i in 60 * 14:
		var t := FlightComputer.target_state(w, "rock", rk.id)
		w.step([FlightComputer.hold(w, me, FlightComputer.keep_clear(w, me, t, Vector2(0, -200)))])
		for e in w.events:
			if e.t == "hit" and int(e.get("ship", -1)) == me.id:
				hit = true
	var hp1 := 0.0
	for c in me.cells:
		hp1 += float(me.cells[c].hp)
	check(not hit and hp1 >= hp0, "no ramming")
	check(me.vel.length() < 8.0, "it comes to a stop (%.1f m/s)" % me.vel.length())
	check((rk.pos - me.pos).length() < rk.radius + me.radius + 120.0, "close by the rock (%.0f)" % (rk.pos - me.pos).length())


func test_the_flight_computer_steers_round_a_rock() -> void:
	var r := _still(ShipDesign.starter())
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var rk := w._add_rock(me.pos + Vector2(0, -400), 60.0, 1, Vector2i(999, 999), 0.0)
	var want := FlightComputer.clear_path(w, me, Vector2(0, -200))
	var to := rk.pos - me.pos
	check(absf(VMath.side(want.normalized(), to)) > 0.0, "it bends the course")
	# Along the new course the ship passes clear of the rock.
	var off := absf(VMath.side(want.normalized(), to))
	check(off > rk.radius + me.radius, "and passes clear (%.0f)" % off)
	check(FlightComputer.clear_path(w, me, Vector2(200, 0)) == Vector2(200, 0), "a clear course is left alone")


func test_an_arm_feeds_nearby_chunks_into_the_intake() -> void:
	var d := ShipDesign.starter()
	d[Vector2i(-2, -1)] = "arm"
	check(not Adjacency.unlinked(d).has(Vector2i(-2, -1)), "an arm beside a hold is linked")
	var r := _still(d)
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	check_eq(me.stats.arms.size(), 1, "one working arm")
	# Off to the side and behind the bow: it has to come round the hull.
	_chunk(w, me.cell_world(Vector2i(-2, 0)) + Vector2(-90, 30), Vector2(10, -15), 6)
	_chunk(w, me.cell_world(Vector2i(-2, -1)) + Vector2(-60, -100), Vector2(-8, 0), 4)
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	for i in 60 * 8:
		w.step([{}])
	check_eq(me.scrap, 10, "both chunks fed in")
	check_eq(me.cells[Vector2i(0, -1)].hp, hp0, "gently")
	# An arm off on its own feeds nothing.
	var lone := ShipDesign.starter()
	lone[Vector2i(-1, 2)] = "arm"
	check(Adjacency.unlinked(lone).has(Vector2i(-1, 2)), "an arm out of the cargo line is not linked")
	check_eq(ShipDesign.stats(lone).arms.size(), 0, "and does no work")


func test_an_arm_will_not_grab_what_flies_past_fast() -> void:
	var d := ShipDesign.starter()
	d[Vector2i(-2, -1)] = "arm"
	var r := _still(d)
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var p := _chunk(w, me.cell_world(Vector2i(-2, -1)) + Vector2(-140, -60), Vector2(0, 1) * (SimWorld.ARM_GRAB + 60.0), 6)
	for i in 30:
		w.step([{}])
	check_eq(p.held, -1, "too fast to catch hold of")


func test_haul_drones_fetch_chunks_from_afar() -> void:
	var d := ShipDesign.starter()
	d[Vector2i(2, -1)] = "haul"
	var r := _still(d)
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	_chunk(w, me.pos + Vector2(380, 120), Vector2(0, 12), 5)
	_chunk(w, me.pos + Vector2(-300, 250), Vector2(-10, 0), 5)
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	for i in 60 * 20:
		w.step([{}])
		if me.scrap >= 10:
			break
	check_eq(me.scrap, 10, "both brought in")
	check_eq(me.cells[Vector2i(0, -1)].hp, hp0, "at a speed the intake takes")
	# Not through rock.
	w.pickups.clear()
	var rat := me.pos + Vector2(0, 220)
	w._add_rock(rat, 60.0, 1, Vector2i(int(floor(rat.x / SimWorld.SECTOR)), int(floor(rat.y / SimWorld.SECTOR))), 0.0)
	var hid := _chunk(w, me.pos + Vector2(0, 400), Vector2.ZERO, 5)
	for i in 30:
		w.step([{}])
	check_eq(hid.hauled, -1, "a chunk behind a rock is left")


func test_a_chunk_a_little_too_fast_only_knocks_the_intake() -> void:
	var r := _scoop_world()
	var w: SimWorld = r[0]
	var me: SimShip = r[1]
	var mouth := me.cell_world(Vector2i(0, -1)) + me.f * Parts.CELL * 0.5
	var hp0: float = me.cells[Vector2i(0, -1)].hp
	var p := _chunk(w, mouth + me.f * 40.0, Vector2.ZERO, 6)
	p.vel = -me.f * (SimWorld.catch_speed(p) + SimWorld.KNOCK_BAND * 0.6)
	for i in 30:
		w.step([{}])
	check_eq(me.scrap, 6, "in")
	check_eq(me.cells[Vector2i(0, -1)].hp, hp0, "a knock, no dent")
	# The mouth is wider than the cell: a chunk a little off to one side goes in.
	var q := _chunk(w, mouth + me.f * 40.0 + VMath.right_of(me.f) * Parts.CELL * 0.7, -me.f * 20.0, 4)
	for i in 150:
		w.step([{}])
	check(not q.alive and me.scrap == 10, "the flared lip takes it")


func test_old_tractors_load_as_manipulator_arms() -> void:
	var d := ShipDesign.from_array([[0, 0, "bridge"], [1, 0, "tractor"]])
	check_eq(d.get(Vector2i(1, 0), ""), "arm", "a saved tractor is an arm now")
	var w := _world()
	w.load_profile({"unlocks": ["tractor", "laser"], "stock": {"tractor": 2}})
	check("arm" in w.unlocks and not ("tractor" in w.unlocks), "unlocked as an arm")
	check_eq(int(w.stock.get("arm", 0)), 2, "stock carried over")
	check(ShipDesign.from_code("BS1:X/B").values().has("arm"), "an old share code's X is an arm")


func test_the_heading_input_survives_the_network_codec() -> void:
	var inp := {"thrust": 0.5, "strafe": -0.25, "face": Vector2(0.6, -0.8)}
	var back := NetSession.decode_input(NetSession.encode_input(inp))
	check(back.has("face") and (back.face - Vector2(0.6, -0.8)).length() < 0.002, "heading kept (%s)" % str(back.get("face")))
	check_eq(back.thrust, 0.5, "thrust kept")


func test_sweeping_a_room_two_gates_out_turns_up_haul_drone_plans() -> void:
	var w := _world()
	w.use_rooms({})
	var r: Vector2i = SimRooms.ring_rooms(2)[0]
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	me.pos = SimRooms.center(r)
	SimRooms._cleared(w, r, me)
	var plans := []
	for p in w.pickups:
		if p.kind == "blueprint":
			plans.append(p.part)
	check("haul" in plans, "haul drone plans in the cache (%s)" % str(plans))


## Fills every sector of a room.
func _fill_room(w: SimWorld, r: Vector2i) -> void:
	var c := SimRooms.center(r)
	var rad := SimRooms.radius(r)
	for x in range(int(floor((c.x - rad) / SimWorld.SECTOR)), int(floor((c.x + rad) / SimWorld.SECTOR)) + 1):
		for y in range(int(floor((c.y - rad) / SimWorld.SECTOR)), int(floor((c.y + rad) / SimWorld.SECTOR)) + 1):
			w._ensure_sector(Vector2i(x, y))


func _in_room(w: SimWorld, r: Vector2i, kind: String) -> Array:
	var out: Array = []
	for s in w.ships:
		if s.alive and s.kind == kind and SimRooms.room_of(s.pos) == r:
			out.append(s)
	return out


func test_a_room_one_gate_out_holds_one_scavenger_den() -> void:
	var w := _rooms_world()
	var dens := 0
	for r in SimRooms.ring_rooms(1):
		if SimRooms.theme(w, r) == "dread" or SimRooms.theme(w, r) == "lair":
			continue
		_fill_room(w, r)
		var caches := _in_room(w, r, "cache").size()
		var scavs := _in_room(w, r, "scavenger").size()
		check(caches <= 1, "one cache at most in %s (%d)" % [str(r), caches])
		if caches == 1:
			dens += 1
			check_eq(scavs, SimScavengers.DEN_CREW, "and its crew of four")
	check(dens >= 2, "most first rooms have their den (%d)" % dens)


func test_bandits_stay_dead() -> void:
	var w := _world()
	var me := w.player_ship(0)
	if me == null:
		w.step([], [{"type": "launch", "player": 0, "design": []}])
		me = w.player_ship(0)
	# A sector out where raiders fly, filled until it holds some.
	var sc := Vector2i(0, 0)
	for k in range(3, 40):
		sc = Vector2i(k, 1)
		w._ensure_sector(sc)
		if (w.sectors[sc].ids as Array).size() >= 1:
			break
	var ids: Array = (w.sectors[sc].ids as Array).duplicate()
	check(ids.size() >= 1, "found a crewed sector")
	var victim := w.get_ship(int(ids[0]))
	var what := victim.kind
	w._kill(victim)
	var left := ids.size() - 1
	# Everyone leaves; the sector is forgotten, then refilled when a captain returns.
	for id in ids.slice(1):
		var o := w.get_ship(int(id))
		if o != null:
			w._remove_ship(o)
	w.sectors[sc].ids = []
	w.sectors[sc].state = "idle"
	w._ensure_sector(sc)
	var back: Array = w.sectors[sc].ids
	var crew := 0
	for id in back:
		var o := w.get_ship(int(id))
		if o != null and o.kind != "wreck":
			crew += 1
	check(back.size() <= left, "the dead %s doesn't come back (%d of %d, %d crewed)" % [what, back.size(), ids.size(), crew])
	# Long after, and across a save, it still doesn't.
	w.tick += int(SimWorld.SECTOR_RESPAWN * SimWorld.TICK_RATE) * 3
	var v := SimWorld.new(w.seed_value)
	v.add_player("A")
	v.load_profile(JSON.parse_string(JSON.stringify(w.profile())))
	v._ensure_sector(sc)
	check((v.sectors[sc].ids as Array).size() <= left, "nor after a reload")
	# Kill the lot: the sector stays empty for good.
	for id in back.duplicate():
		var o := w.get_ship(int(id))
		if o != null:
			w._kill(o)
	for s in w.ships.duplicate():
		if s.kind == "wreck" and s.sector == sc:
			w._remove_ship(s)
	w.sectors[sc].ids = []
	w.sectors[sc].state = "cleared"
	w.sectors[sc].until = 0
	w._ensure_sector(sc)
	var crewed := 0
	for id in w.sectors[sc].ids:
		var o := w.get_ship(int(id))
		if o != null and o.kind != "wreck":
			crewed += 1
	check_eq(crewed, 0, "a swept sector stays swept")


func test_scavengers_work_rocks_and_haul_to_their_cache() -> void:
	var w := _world()
	w.step([], [{"type": "launch", "player": 0, "design": []}])
	var me := w.player_ship(0)
	var sc := Vector2i(3, 3)
	w.rocks.clear()
	w._rocks_dirty = true
	var ids := SimScavengers.spawn_pack(w, sc, SimRng.new(9), 0.3, false, 2)
	var cache := w.get_ship(int(ids[0]))
	# A captain nearby (so the sector stays loaded), sitting still, guns cold.
	me.pos = cache.pos + Vector2(1300, 0)
	me.vel = Vector2.ZERO
	_quiet(w, cache.pos)
	for k in 3:
		var rk := SimRock.new()
		rk.id = 90000 + k
		rk.pos = cache.pos + Vector2.from_angle(k * 2.1) * 450.0
		rk.radius = 40.0
		rk.sector = sc
		w.rocks.append(rk)
	w._rocks_dirty = true
	var stash := cache.scrap
	var mined := false
	var fastest := 0.0
	for i in 150 * 60:
		w.step([{}])
		me.vel = Vector2.ZERO
		for id in ids.slice(1):
			var s := w.get_ship(int(id))
			if s != null:
				mined = mined or s.ai.has("mine_at")
				fastest = maxf(fastest, s.vel.length())
		if cache.scrap > stash + 20:
			break
	check(mined, "they cut chips off the rocks")
	check(cache.scrap > stash + 20, "and haul them home (%d -> %d)" % [stash, cache.scrap])
	check(fastest > 60.0, "flying there and back, not parked (%.0f m/s)" % fastest)
