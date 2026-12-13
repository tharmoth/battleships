## The relay server for online co-op: a headless Godot script serving WebSockets.
## Rooms are joined by a four-letter code; it passes messages between the players
## of a room and knows nothing of the game (rooms: scripts/net/relay_rooms.gd).
##
##   godot --headless --path . --script res://tools/relay/relay.gd -- [--port=8765] [--bind=*]
##       [--cert=fullchain.pem --key=privkey.pem]
##
## With --cert and --key it speaks wss:// itself (needed when the game page is
## served over https); without, ws://, or put it behind a TLS proxy.
extends SceneTree

const DEFAULT_PORT := 8765
const HANDSHAKE_TIMEOUT := 10.0

var rooms := RelayRooms.new()
var server := TCPServer.new()
var tls: TLSOptions = null
## id -> {tcp, tls, ws, since}
var peers: Dictionary = {}
var _next := 1


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var parts := a.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	var port := int(args.get("port", OS.get_environment("PORT") if OS.get_environment("PORT") != "" else str(DEFAULT_PORT)))
	var bind: String = args.get("bind", "*")
	if args.has("cert") and args.has("key"):
		var cert := X509Certificate.new()
		var key := CryptoKey.new()
		if cert.load(args["cert"]) != OK or key.load(args["key"]) != OK:
			printerr("relay: can't read %s or %s" % [args["cert"], args["key"]])
			quit(1)
			return
		tls = TLSOptions.server(key, cert)
	if server.listen(port, bind) != OK:
		printerr("relay: can't listen on port %d" % port)
		quit(1)
		return
	Engine.max_fps = 240
	print("relay: listening on %s://%s:%d" % ["wss" if tls != null else "ws", bind, port])


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _process(_delta: float) -> bool:
	var now := _now()
	while server.is_connection_available():
		peers[_next] = {"tcp": server.take_connection(), "tls": null, "ws": null, "since": now}
		_next += 1
	for id in peers.keys():
		_poll_peer(id, now)
	for out in rooms.take_outbox():
		var p: Dictionary = peers.get(out[0], {})
		if not p.is_empty() and p.ws != null and p.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			p.ws.send_text(NetTransport.encode(out[1]))
	return false


func _poll_peer(id: int, now: float) -> void:
	var p: Dictionary = peers[id]
	if p.ws == null:
		if now - p.since > HANDSHAKE_TIMEOUT:
			peers.erase(id)
			return
		var tcp: StreamPeerTCP = p.tcp
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			if tcp.get_status() in [StreamPeerTCP.STATUS_ERROR, StreamPeerTCP.STATUS_NONE]:
				peers.erase(id)
			return
		var stream: StreamPeer = tcp
		if tls != null:
			if p.tls == null:
				p.tls = StreamPeerTLS.new()
				if (p.tls as StreamPeerTLS).accept_stream(tcp, tls) != OK:
					peers.erase(id)
					return
			var t: StreamPeerTLS = p.tls
			t.poll()
			if t.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
				return
			if t.get_status() != StreamPeerTLS.STATUS_CONNECTED:
				peers.erase(id)
				return
			stream = t
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1 << 20
		ws.outbound_buffer_size = 1 << 22
		ws.max_queued_packets = 8192
		if ws.accept_stream(stream) != OK:
			peers.erase(id)
			return
		p.ws = ws
	var sock: WebSocketPeer = p.ws
	sock.poll()
	match sock.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			if now - p.since > HANDSHAKE_TIMEOUT:
				peers.erase(id)
		WebSocketPeer.STATE_OPEN:
			while sock.get_available_packet_count() > 0:
				var msg := NetTransport.decode(sock.get_packet().get_string_from_utf8())
				if msg.is_empty():
					continue
				var t := str(msg.get("t", ""))
				rooms.handle(id, msg)
				if t in ["host", "join"] and rooms.seat_of.has(id):
					var at: Array = rooms.seat_of[id]
					print("relay: %s room %s seat %d (%d rooms open)" % [t, at[0], at[1], rooms.rooms.size()])
		WebSocketPeer.STATE_CLOSED:
			peers.erase(id)
			rooms.disconnected(id)
