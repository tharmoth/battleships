## A connection to the relay as the session sees it: send and receive Dictionaries.
## Poll-driven. WebSocketTransport for real games, LoopbackTransport for tests.
class_name NetTransport
extends RefCounted

enum Status { CLOSED, CONNECTING, OPEN }


func open() -> void:
	pass


func send(_msg: Dictionary) -> void:
	pass


## Messages that arrived since the last poll, in order.
func poll() -> Array:
	return []


func status() -> Status:
	return Status.CLOSED


func close() -> void:
	pass


static func encode(msg: Dictionary) -> String:
	return JSON.stringify(msg)


static func decode(text: String) -> Dictionary:
	var v: Variant = JSON.parse_string(text)
	return v if v is Dictionary else {}
