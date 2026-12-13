## In-process stand-in for the relay and its sockets, for tests: a hub owns the
## RelayRooms; each LoopbackTransport is one client. Messages go through JSON
## exactly as they would over the wire, optionally held back for a few polls.
class_name LoopbackTransport
extends NetTransport


class Hub:
	extends RefCounted
	var rooms := RelayRooms.new(1234)
	var clients: Dictionary = {}
	var next_id := 1

	func pump() -> void:
		for out in rooms.take_outbox():
			var c: LoopbackTransport = clients.get(out[0], null)
			if c != null:
				c._inbox.append([c._clock + c.latency, NetTransport.encode(out[1])])


var hub: Hub
var peer_id := 0
## Polls before a message arrives (simulated lag).
var latency := 0
var _inbox: Array = []
var _clock := 0
var _open := false


func _init(h: Hub, lag: int = 0) -> void:
	hub = h
	latency = lag


func open() -> void:
	peer_id = hub.next_id
	hub.next_id += 1
	hub.clients[peer_id] = self
	_open = true


func send(msg: Dictionary) -> void:
	if _open:
		hub.rooms.handle(peer_id, NetTransport.decode(NetTransport.encode(msg)))
		hub.pump()


func poll() -> Array:
	_clock += 1
	var out: Array = []
	while not _inbox.is_empty() and int(_inbox[0][0]) <= _clock:
		out.append(NetTransport.decode(_inbox.pop_front()[1]))
	return out


func status() -> NetTransport.Status:
	return NetTransport.Status.OPEN if _open else NetTransport.Status.CLOSED


func close() -> void:
	if _open:
		_open = false
		hub.clients.erase(peer_id)
		hub.rooms.disconnected(peer_id)
		hub.pump()
