extends TestCase


func _bot_input(w: SimWorld, p: int, frame: int) -> Dictionary:
	var me := w.player_ship(p)
	if me == null:
		return {}
	var best: SimShip = null
	for s in w.ships:
		if s.team == 1 and (best == null or (s.pos - me.pos).length() < (best.pos - me.pos).length()):
			best = s
	if best == null or (best.pos - me.pos).length() > 1500.0:
		return {"move": VMath.rotate(Vector2(1, -0.3).normalized(), float(p)), "aim": me.pos + me.f * 100.0}
	var to := best.pos - me.pos
	var mv := to.normalized() if to.length() > 350.0 else VMath.right_of(to.normalized())
	return {"move": mv, "aim": best.pos + best.vel * 0.4, "fire": (frame / 30) % 3 != 0}


func test_input_codec_round_trips() -> void:
	var inp := {"move": Vector2(0.6, -0.8), "aim": Vector2(123.4, -56.7), "fire": true, "boost": false, "thrust": 0.5}
	var once := NetSession.decode_input(NetTransport.decode(NetTransport.encode(NetSession.encode_input(inp))))
	var twice := NetSession.decode_input(NetTransport.decode(NetTransport.encode(NetSession.encode_input(once))))
	check_eq(once, twice, "stable after one trip")
	check_eq(once.aim, Vector2(123, -57))


func test_relay_rooms() -> void:
	var r := RelayRooms.new(5)
	r.handle(1, {"t": "host"})
	var out := r.take_outbox()
	check_eq(out[0][1].t, "hosted")
	var code: String = out[0][1].code
	r.handle(2, {"t": "join", "code": code.to_lower()})
	out = r.take_outbox()
	check_eq(out.size(), 2)
	r.handle(2, {"t": "msg", "k": "hello"})
	out = r.take_outbox()
	check_eq(out[0][0], 1)
	check_eq(out[0][1].from, 1)
	r.handle(3, {"t": "join", "code": "ZZZZ"})
	check_eq(r.take_outbox()[0][1].t, "error")


## Two peers with lag play through the in-process relay and stay identical.
func _run_pair(lag_a: int, lag_b: int, ticks: int) -> Array:
	var hub := LoopbackTransport.Hub.new()
	var a := NetSession.new(LoopbackTransport.new(hub, lag_a))
	var b := NetSession.new(LoopbackTransport.new(hub, lag_b))
	a.host()
	for i in 5:
		a.poll()
	b.join(a.code)
	for i in 5:
		a.poll()
		b.poll()
	check_eq(a.state, "lobby")
	check_eq(b.state, "lobby")
	a.start(777, {})
	var frame := 0
	var guard := 0
	while (a.state != "playing" or b.state != "playing" or a.world.tick < ticks or b.world.tick < ticks) and guard < ticks * 20:
		guard += 1
		frame += 1
		for s: NetSession in [a, b]:
			s.poll()
			if s.state != "playing":
				continue
			var p: int = s.player_index()
			var acts: Array = []
			if s.world.players[p].state == "docked":
				acts.append({"type": "launch", "design": ShipDesign.to_array(ShipDesign.starter())})
			s.push_local(_bot_input(s.world, p, frame), acts)
			var n := 0
			while s.can_step() and n < 3 and s.world.tick < ticks:
				s.step()
				n += 1
	return [a, b]


func test_lockstep_peers_stay_identical() -> void:
	var pair := _run_pair(2, 4, 900)
	var a: NetSession = pair[0]
	var b: NetSession = pair[1]
	check_eq(a.world.tick, 900)
	check_eq(b.world.tick, 900)
	check_eq(a.world.state_hash(), b.world.state_hash())
	check_eq(a.desync_tick, -1)
	check_eq(b.desync_tick, -1)
	check(a.world.players[0].state != "docked" and a.world.players[1].state != "docked", "both launched")


func test_peer_leaving_does_not_stall() -> void:
	var hub := LoopbackTransport.Hub.new()
	var a := NetSession.new(LoopbackTransport.new(hub, 1))
	var b := NetSession.new(LoopbackTransport.new(hub, 1))
	a.host()
	for i in 3:
		a.poll()
	b.join(a.code)
	for i in 3:
		a.poll()
		b.poll()
	a.start(5, {})
	for f in 60:
		for s: NetSession in [a, b]:
			s.poll()
			if s.state == "playing":
				s.push_local({}, [])
				while s.can_step():
					s.step()
	b.close()
	var t0 := a.world.tick
	for f in 120:
		a.poll()
		a.push_local({}, [])
		while a.can_step():
			a.step()
	check(a.world.tick > t0 + 100, "kept going alone: %d -> %d" % [t0, a.world.tick])
