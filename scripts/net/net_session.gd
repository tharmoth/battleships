## Online co-op by lockstep: every peer runs the same SimWorld and steps it only
## when it holds every player's input for that tick. Inputs travel through the
## relay a few ticks ahead (DELAY), so on a decent connection nobody waits.
## The world is deterministic, so the peers stay identical; a state hash every
## second proves it (a mismatch shows as a desync warning).
##
## Lifecycle: host() or join(code) -> "lobby" -> host calls start() -> "playing".
## While playing, call push_local() once per physics tick, then step while can_step().
class_name NetSession
extends RefCounted

const DELAY := 5
const HASH_EVERY := 60

var transport: NetTransport
var state := "idle"
var error := ""
var code := ""
var seat := -1
## Seats present in the lobby, sorted.
var seats: Array = []
var world: SimWorld
## Seat order fixed at the start: player index = position in this list.
var order: Array = []
var start_info: Dictionary = {}
## tick -> {seat: {"i": encoded input, "a": actions}}
var inputs: Dictionary = {}
var sent_upto := 0
var last_recv: Dictionary = {}
## seat -> first tick with no more input from them (they left).
var dropped: Dictionary = {}
var local_hashes: Dictionary = {}
var remote_hashes: Dictionary = {}
var desync_tick := -1
var pending_actions: Array = []
var _queued: Array = []
var messages: Array = []


func _init(t: NetTransport) -> void:
	transport = t


func host() -> void:
	state = "connecting"
	transport.open()
	_queued.append({"t": "host"})


func join(room_code: String) -> void:
	state = "connecting"
	transport.open()
	_queued.append({"t": "join", "code": room_code.strip_edges().to_upper()})


func is_host() -> bool:
	return seat == 0


## Host only: begin the game for everyone in the lobby.
func start(world_seed: int, profile: Dictionary) -> void:
	if state != "lobby" or not is_host():
		return
	var msg := {"t": "msg", "k": "start", "seed": world_seed, "profile": profile, "order": seats.duplicate()}
	transport.send(msg)
	_begin(msg)


func close() -> void:
	transport.close()
	state = "closed"


func player_index() -> int:
	return order.find(seat)


func poll() -> void:
	var st := transport.status()
	if st == NetTransport.Status.OPEN and not _queued.is_empty():
		for m in _queued:
			transport.send(m)
		_queued.clear()
	for msg in transport.poll():
		_handle(msg)
	if transport.status() == NetTransport.Status.CLOSED and state in ["connecting", "lobby", "playing"]:
		if state == "connecting":
			error = "Could not reach the relay server."
		else:
			error = "Lost connection to the relay server."
		state = "error"


func _handle(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"hosted":
			code = str(msg.code)
			seat = int(msg.seat)
			seats = [seat]
			state = "lobby"
			messages.append("Room %s open. Share the code." % code)
		"joined":
			code = str(msg.code)
			seat = int(msg.seat)
			seats = []
			for s in msg.get("seats", []):
				seats.append(int(s))
			seats.sort()
			state = "lobby"
			messages.append("Joined room %s." % code)
		"peer_joined":
			var s := int(msg.seat)
			if not (s in seats):
				seats.append(s)
				seats.sort()
			messages.append("Captain %d joined." % (s + 1))
		"peer_left":
			var s := int(msg.seat)
			seats.erase(s)
			messages.append("Captain %d left." % (s + 1))
			if state == "playing" and s in order:
				# Every peer has received the same inputs from them (the relay is
				# ordered), so everyone drops them from the same tick.
				dropped[s] = int(last_recv.get(s, 0)) + 1
		"error":
			error = str(msg.get("reason", "Relay error."))
			if state == "connecting":
				state = "error"
			messages.append(error)
		"msg":
			_handle_peer(msg)


func _handle_peer(msg: Dictionary) -> void:
	var from := int(msg.get("from", -1))
	match str(msg.get("k", "")):
		"start":
			if state == "lobby":
				_begin(msg)
		"in":
			var t := int(msg.tick)
			if not inputs.has(t):
				inputs[t] = {}
			inputs[t][from] = {"i": msg.get("i", {}), "a": msg.get("a", [])}
			last_recv[from] = maxi(int(last_recv.get(from, 0)), t)
		"hash":
			var t := int(msg.tick)
			if not remote_hashes.has(t):
				remote_hashes[t] = {}
			remote_hashes[t][from] = str(msg.h)
			_check_hash(t)


func _begin(msg: Dictionary) -> void:
	start_info = msg
	order = []
	for s in msg.get("order", []):
		order.append(int(s))
	world = SimWorld.new(int(msg.seed))
	for i in order.size():
		world.add_player("Captain %d" % (order[i] + 1))
	var prof: Dictionary = msg.get("profile", {})
	if not prof.is_empty():
		world.load_profile(prof)
	if not bool(msg.get("arena", false)) and not world.arena:
		world.use_rooms(prof)
	# Prime the pipeline: the first DELAY ticks carry no input from anyone.
	for t in range(1, DELAY + 1):
		inputs[t] = {}
		for s in order:
			inputs[t][s] = {"i": {}, "a": []}
	sent_upto = DELAY
	state = "playing"
	messages.append("Game started.")


## Sends this peer's input for the next open tick (at most one per call).
func push_local(inp: Dictionary, actions: Array) -> void:
	if state != "playing":
		return
	pending_actions.append_array(actions)
	if sent_upto >= world.tick + 1 + DELAY:
		return
	var t := sent_upto + 1
	sent_upto = t
	var acts: Array = []
	for a in pending_actions:
		var b: Dictionary = a.duplicate()
		b.erase("player")
		acts.append(b)
	pending_actions.clear()
	var enc := encode_input(inp)
	if not inputs.has(t):
		inputs[t] = {}
	var msg := {"t": "msg", "k": "in", "tick": t, "i": enc, "a": acts}
	# Keep our own copy exactly as the others will see it (through JSON).
	var echo := NetTransport.decode(NetTransport.encode(msg))
	inputs[t][seat] = {"i": echo.get("i", {}), "a": echo.get("a", [])}
	transport.send(msg)


func can_step() -> bool:
	if state != "playing":
		return false
	var t := world.tick + 1
	var have: Dictionary = inputs.get(t, {})
	for s in order:
		if dropped.has(s) and t >= int(dropped[s]):
			continue
		if not have.has(s):
			return false
	return true


## Advances the shared world one tick. Call only when can_step().
func step() -> void:
	var t := world.tick + 1
	var have: Dictionary = inputs.get(t, {})
	var ins: Array = []
	var acts: Array = []
	for i in order.size():
		var s: int = order[i]
		var e: Dictionary = have.get(s, {"i": {}, "a": []})
		ins.append(decode_input(e.get("i", {})))
		for a in e.get("a", []):
			var b: Dictionary = (a as Dictionary).duplicate()
			b["player"] = i
			acts.append(b)
		# Everyone drops a departed captain on the same tick, so their ship goes too.
		if dropped.has(s) and int(dropped[s]) == t:
			acts.append({"type": "leave", "player": i})
	inputs.erase(t)
	world.step(ins, acts)
	if world.tick % HASH_EVERY == 0:
		var h := world.state_hash()
		local_hashes[world.tick] = h
		transport.send({"t": "msg", "k": "hash", "tick": world.tick, "h": h})
		_check_hash(world.tick)
		local_hashes.erase(world.tick - HASH_EVERY * 20)


func _check_hash(t: int) -> void:
	if not local_hashes.has(t) or not remote_hashes.has(t):
		return
	for s in remote_hashes[t]:
		if remote_hashes[t][s] != local_hashes[t] and desync_tick < 0:
			desync_tick = t
			messages.append("Desync detected at tick %d." % t)
	remote_hashes.erase(t)


## How many ticks of input we are waiting on (for "waiting for partner" displays).
func behind() -> int:
	var newest := world.tick
	for s in order:
		if s != seat and not dropped.has(s):
			newest = mini(newest, int(last_recv.get(s, 0)))
	return world.tick - newest


# ---------------------------------------------------------------- input codec

## Inputs travel as small integers so every peer decodes exactly the same floats.
static func encode_input(inp: Dictionary) -> Dictionary:
	if inp.is_empty():
		return {}
	var out := {}
	var mv: Vector2 = inp.get("move", Vector2.ZERO)
	if mv != Vector2.ZERO:
		out["m"] = [int(round(mv.x * 100.0)), int(round(mv.y * 100.0))]
	if inp.has("aim"):
		var aim: Vector2 = inp.aim
		out["a"] = [int(round(aim.x)), int(round(aim.y))]
	var face = inp.get("face", null)
	if face is Vector2 and face != Vector2.ZERO:
		out["h"] = [int(round(face.x * 1000.0)), int(round(face.y * 1000.0))]
	for k in [["thrust", "t"], ["turn", "r"], ["strafe", "s"], ["fwd", "w"]]:
		var v := float(inp.get(k[0], 0.0))
		if v != 0.0:
			out[k[1]] = int(round(v * 100.0))
	if inp.get("fire", false):
		out["f"] = 1
	if inp.get("boost", false):
		out["b"] = 1
	if inp.get("salvage", false):
		out["c"] = 1
	return out


static func decode_input(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	var out := {}
	if e.has("m"):
		out["move"] = Vector2(float(int(e.m[0])), float(int(e.m[1]))) / 100.0
	if e.has("a"):
		out["aim"] = Vector2(float(int(e.a[0])), float(int(e.a[1])))
	if e.has("h"):
		out["face"] = Vector2(float(int(e.h[0])), float(int(e.h[1]))) / 1000.0
	if e.has("t"):
		out["thrust"] = float(int(e.t)) / 100.0
	if e.has("r"):
		out["turn"] = float(int(e.r)) / 100.0
	if e.has("s"):
		out["strafe"] = float(int(e.s)) / 100.0
	if e.has("w"):
		out["fwd"] = float(int(e.w)) / 100.0
	out["fire"] = int(e.get("f", 0)) == 1
	out["boost"] = int(e.get("b", 0)) == 1
	out["salvage"] = int(e.get("c", 0)) == 1
	return out
