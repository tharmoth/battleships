## NetTransport over a WebSocket to the relay (tools/relay/relay.gd).
## A page served over https may only open wss://, so ws:// is upgraded there.
class_name WebSocketTransport
extends NetTransport

var url := ""
var _socket: WebSocketPeer = null


func _init(relay_url: String) -> void:
	url = relay_url.strip_edges()
	if OS.has_feature("web") and url.begins_with("ws://"):
		var proto = JavaScriptBridge.eval("window.location.protocol", true)
		if str(proto) == "https:":
			url = "wss://" + url.substr(5)


func open() -> void:
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 1 << 20
	_socket.outbound_buffer_size = 1 << 20
	if _socket.connect_to_url(url) != OK:
		_socket = null


func send(msg: Dictionary) -> void:
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(NetTransport.encode(msg))


func poll() -> Array:
	var out: Array = []
	if _socket == null:
		return out
	_socket.poll()
	while _socket.get_available_packet_count() > 0:
		var msg := NetTransport.decode(_socket.get_packet().get_string_from_utf8())
		if not msg.is_empty():
			out.append(msg)
	if _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_socket = null
	return out


func status() -> NetTransport.Status:
	if _socket == null:
		return NetTransport.Status.CLOSED
	match _socket.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			return NetTransport.Status.OPEN
		WebSocketPeer.STATE_CONNECTING:
			return NetTransport.Status.CONNECTING
	return NetTransport.Status.CLOSED


func close() -> void:
	if _socket != null:
		_socket.close()
		_socket = null
