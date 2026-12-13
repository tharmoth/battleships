## The relay's rooms, as pure logic: who is in which room, and where each message goes.
## tools/relay/relay.gd feeds it real WebSocket peers; the tests feed it loopback ones.
##
## Protocol (JSON objects, field "t" is the type):
##   client -> relay  {t: "host"}                 open a room; reply {t: "hosted", code, seat: 0}
##   client -> relay  {t: "join", code}           reply {t: "joined", code, seat, seats}; others get {t: "peer_joined", seat}
##   client -> relay  {t: "msg", ...}             forwarded to everyone else in the room with "from": seat
##   relay  -> client {t: "peer_left", seat}      someone disconnected (sent after all their messages)
##   relay  -> client {t: "error", reason}
class_name RelayRooms
extends RefCounted

const MAX_SEATS := 4
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

## code -> {seats: {seat: peer_id}, started: bool}
var rooms: Dictionary = {}
## peer_id -> [code, seat]
var seat_of: Dictionary = {}
var outbox: Array = []
var rng := RandomNumberGenerator.new()


func _init(seed_value: int = 0) -> void:
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func take_outbox() -> Array:
	var out := outbox
	outbox = []
	return out


func _send(peer: int, msg: Dictionary) -> void:
	outbox.append([peer, msg])


func _new_code() -> String:
	for attempt in 100:
		var code := ""
		for i in 4:
			code += CODE_CHARS[rng.randi_range(0, CODE_CHARS.length() - 1)]
		if not rooms.has(code):
			return code
	return str(rng.randi())


func handle(peer: int, msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"host":
			disconnected(peer)
			var code := _new_code()
			rooms[code] = {"seats": {0: peer}, "started": false}
			seat_of[peer] = [code, 0]
			_send(peer, {"t": "hosted", "code": code, "seat": 0})
		"join":
			disconnected(peer)
			var code := str(msg.get("code", "")).strip_edges().to_upper()
			if not rooms.has(code):
				_send(peer, {"t": "error", "reason": "No room with code %s." % code})
				return
			var room: Dictionary = rooms[code]
			if room.started:
				_send(peer, {"t": "error", "reason": "That game has already started."})
				return
			var seat := -1
			for s in MAX_SEATS:
				if not room.seats.has(s):
					seat = s
					break
			if seat < 0:
				_send(peer, {"t": "error", "reason": "That room is full."})
				return
			room.seats[seat] = peer
			seat_of[peer] = [code, seat]
			var taken: Array = room.seats.keys()
			taken.sort()
			_send(peer, {"t": "joined", "code": code, "seat": seat, "seats": taken})
			for s in room.seats:
				if s != seat:
					_send(room.seats[s], {"t": "peer_joined", "seat": seat})
		"msg":
			if not seat_of.has(peer):
				return
			var at: Array = seat_of[peer]
			var room: Dictionary = rooms.get(at[0], {})
			if room.is_empty():
				return
			if str(msg.get("k", "")) == "start":
				room.started = true
			var out := msg.duplicate()
			out["from"] = at[1]
			for s in room.seats:
				if s != at[1]:
					_send(room.seats[s], out)


func disconnected(peer: int) -> void:
	if not seat_of.has(peer):
		return
	var at: Array = seat_of[peer]
	seat_of.erase(peer)
	var room: Dictionary = rooms.get(at[0], {})
	if room.is_empty():
		return
	room.seats.erase(at[1])
	for s in room.seats:
		_send(room.seats[s], {"t": "peer_left", "seat": at[1]})
	if room.seats.is_empty():
		rooms.erase(at[0])
