## Smoke test for online play over a real relay: two clients in one process.
##   godot --headless --script res://tools/relay/relay.gd -- --port=8765 &
##   godot --headless --script res://tools/net_smoke.gd -- ws://127.0.0.1:8765
extends SceneTree

var a: NetSession
var b: NetSession
var stage := 0
var frames := 0
var url := "ws://127.0.0.1:8765"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		url = args[0]
	a = NetSession.new(WebSocketTransport.new(url))
	b = NetSession.new(WebSocketTransport.new(url))
	a.host()


func _process(_d: float) -> bool:
	frames += 1
	a.poll()
	b.poll()
	if stage == 0 and a.state == "lobby":
		b.join(a.code)
		stage = 1
	elif stage == 1 and b.state == "lobby" and a.seats.size() == 2:
		a.start(4242, {})
		stage = 2
	elif stage == 2:
		for s: NetSession in [a, b]:
			if s.state != "playing":
				continue
			var p := s.player_index()
			var acts: Array = []
			if s.world.players[p].state == "docked":
				acts.append({"type": "launch", "design": []})
			s.push_local({"move": Vector2(1, -1).normalized(), "aim": Vector2(0, -2000), "fire": true}, acts)
			var n := 0
			while s.can_step() and n < 4:
				s.step()
				n += 1
		if a.state == "playing" and b.state == "playing" and a.world.tick >= 600 and b.world.tick >= 600:
			var same := a.world.tick == b.world.tick and a.world.state_hash() == b.world.state_hash()
			print("net smoke: tick a=%d b=%d same=%s desync=%d/%d frames=%d" % [a.world.tick, b.world.tick, same, a.desync_tick, b.desync_tick, frames])
			if a.world.tick != b.world.tick:
				# One may be a tick ahead; compare at equal ticks via the hash logs.
				var common: Array = []
				var match_all := true
				for t in a.local_hashes:
					if b.local_hashes.has(t):
						common.append(t)
						match_all = match_all and a.local_hashes[t] == b.local_hashes[t]
				print("hashes at ticks %s: %s" % [common.slice(-4), "all match" if match_all else "MISMATCH"])
				if not match_all:
					quit(1)
					return true
			quit(0 if a.desync_tick < 0 and b.desync_tick < 0 else 1)
	if frames > 6000 or a.state == "error" or b.state == "error":
		print("net smoke failed: stage %d states %s/%s errors '%s' '%s'" % [stage, a.state, b.state, a.error, b.error])
		quit(1)
	return false
