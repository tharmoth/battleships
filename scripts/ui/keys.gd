## The key bound to an input action right now, for on-screen hints: the layouts
## (ΔV or twin-stick) bind different keys to the same action.
class_name Keys
extends RefCounted


static func of(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return OS.get_keycode_string((ev as InputEventKey).physical_keycode)
	return "?"
