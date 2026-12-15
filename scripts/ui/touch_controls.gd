## On-screen twin sticks and buttons for phones and tablets.
## Hidden until the first real touch; after that the left half of the screen is
## a floating move stick, the right half an aim stick that fires while held. After
## HELM, the next touch is a helm gesture instead: tap to point, drag for a velocity.
class_name TouchControls
extends Control

signal pressed_button(id: String)
## The helm gesture (after HELM): "begin", "move" and "end", with the touch's position.
signal helm_gesture(phase: String, at: Vector2)

const STICK_R := 70.0
const DEAD := 0.18

var active := false
var move := Vector2.ZERO
var aim := Vector2.ZERO
var firing := false
var boosting := false
var show_dock := false
## Towing a hulk: offer a button to cut it loose.
var show_cut := false
## A wreck in torch reach: offer a hold-to-cut button.
var show_torch := false
var cutting := false
## HELM was tapped: the next touch on the view is a helm gesture, not a stick.
var helm_armed := false
var _helm_touch := -1

var _move_touch := -1
var _move_center := Vector2.ZERO
var _move_at := Vector2.ZERO
var _aim_touch := -1
var _aim_center := Vector2.ZERO
var _aim_at := Vector2.ZERO
var _button_touch := {}
var _last_touch := -100000


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if active:
		queue_redraw()


func buttons() -> Dictionary:
	var vs := size
	var r := clampf(vs.y * 0.055, 26.0, 40.0)
	var out := {
		"pause": [Vector2(vs.x - r - 14.0, r + 14.0), r * 0.8, "II"],
		"map": [Vector2(vs.x - r * 3.0 - 22.0, r + 14.0), r * 0.8, "MAP"],
		"autopilot": [Vector2(vs.x - r * 5.0 - 30.0, r + 14.0), r * 0.8, "AUTO"],
		"lock": [Vector2(vs.x - r * 7.0 - 38.0, r + 14.0), r * 0.8, "LOCK"],
		"stop": [Vector2(vs.x - r * 9.0 - 46.0, r + 14.0), r * 0.8, "STOP"],
		"helm": [Vector2(vs.x - r * 11.0 - 54.0, r + 14.0), r * 0.8, "HELM"],
		# Above the radar, under the right thumb's reach.
		"boost": [Vector2(vs.x - 100.0, vs.y - 250.0 - r), r, "BOOST"],
	}
	if show_torch:
		out["torch"] = [Vector2(vs.x - 100.0 - r * 2.6, vs.y - 250.0 - r), r * 0.9, "TORCH"]
	if show_cut:
		out["cut_tow"] = [Vector2(vs.x - 100.0, vs.y - 330.0 - r * 2.0), r * 0.8, "CUT"]
	if show_dock:
		out["dock"] = [Vector2(vs.x * 0.5, vs.y * 0.62), r * 1.2, "DOCK"]
	return out


func release_all() -> void:
	_move_touch = -1
	_aim_touch = -1
	_helm_touch = -1
	helm_armed = false
	_button_touch.clear()
	move = Vector2.ZERO
	aim = Vector2.ZERO
	firing = false
	boosting = false
	cutting = false


func _input(e: InputEvent) -> void:
	# A real mouse hands control back to mouse and keyboard.
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		_last_touch = Time.get_ticks_msec()
	# (Browsers send mouse events of their own after taps; those don't count.)
	if active and e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION \
			and Time.get_ticks_msec() - _last_touch > 1500 and (e as InputEventMouseMotion).relative.length() > 2.0:
		active = false
		release_all()
		queue_redraw()
		return
	if not is_visible_in_tree():
		if e is InputEventScreenTouch and e.pressed:
			active = true
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			active = true
			for id in buttons():
				var b: Array = buttons()[id]
				if t.position.distance_to(b[0]) < float(b[1]) * 1.25:
					_button_touch[t.index] = id
					if id == "boost":
						boosting = true
					elif id == "torch":
						cutting = true
					elif id == "helm":
						helm_armed = not helm_armed
					else:
						pressed_button.emit(id)
					get_viewport().set_input_as_handled()
					queue_redraw()
					return
			if helm_armed and _helm_touch == -1:
				_helm_touch = t.index
				helm_gesture.emit("begin", t.position)
			elif t.position.x < size.x * 0.5 and _move_touch == -1:
				_move_touch = t.index
				_move_center = t.position
				_move_at = t.position
			elif _aim_touch == -1:
				_aim_touch = t.index
				_aim_center = t.position
				_aim_at = t.position
				firing = true
			get_viewport().set_input_as_handled()
		else:
			if _button_touch.has(t.index):
				if _button_touch[t.index] == "boost":
					boosting = false
				elif _button_touch[t.index] == "torch":
					cutting = false
				_button_touch.erase(t.index)
			if t.index == _helm_touch:
				_helm_touch = -1
				helm_armed = false
				helm_gesture.emit("end", t.position)
			if t.index == _move_touch:
				_move_touch = -1
				move = Vector2.ZERO
			if t.index == _aim_touch:
				_aim_touch = -1
				firing = false
		queue_redraw()
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _helm_touch:
			helm_gesture.emit("move", d.position)
			get_viewport().set_input_as_handled()
		elif d.index == _move_touch:
			_move_at = d.position
			var v := (_move_at - _move_center) / STICK_R
			# The stick's base follows a thumb that runs past its rim.
			if v.length() > 1.0:
				_move_center = _move_at - v.normalized() * STICK_R
				v = v.normalized()
			move = v if v.length() > DEAD else Vector2.ZERO
			get_viewport().set_input_as_handled()
		elif d.index == _aim_touch:
			_aim_at = d.position
			var v := _aim_at - _aim_center
			if v.length() > STICK_R:
				_aim_center = _aim_at - v.normalized() * STICK_R
			if v.length() > 12.0:
				aim = v.normalized()
			get_viewport().set_input_as_handled()
		queue_redraw()


func _draw() -> void:
	if not active:
		return
	var font := ThemeDB.fallback_font
	if size.y > size.x * 1.15:
		# Portrait: the sticks crowd the view. Suggest landscape.
		var msg := "Turn your phone sideways for a better view"
		draw_rect(Rect2(0, size.y * 0.3 - 34, size.x, 52), Color(0.02, 0.04, 0.08, 0.75))
		draw_string(font, Vector2(0, size.y * 0.3), msg, HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Color(0.88, 0.86, 0.8, 0.9))
	var line := Color(0.45, 0.8, 0.78, 0.35)
	var fill := Color(0.45, 0.8, 0.78, 0.08)
	if _move_touch != -1:
		draw_circle(_move_center, STICK_R, fill)
		draw_arc(_move_center, STICK_R, 0.0, TAU, 40, line, 2.0)
		draw_circle(_move_center + move * STICK_R, 26.0, Color(0.45, 0.8, 0.78, 0.3))
	else:
		var hint := Vector2(size.x * 0.16, size.y * 0.78)
		draw_arc(hint, STICK_R, 0.0, TAU, 40, Color(0.45, 0.8, 0.78, 0.12), 2.0)
		draw_string(font, hint + Vector2(-40, 5), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color(0.45, 0.8, 0.78, 0.25))
	if _aim_touch != -1:
		draw_circle(_aim_center, STICK_R, Color(1.0, 0.5, 0.3, 0.08))
		draw_arc(_aim_center, STICK_R, 0.0, TAU, 40, Color(1.0, 0.5, 0.3, 0.4), 2.0)
		draw_circle(_aim_center + aim * minf(STICK_R, _aim_at.distance_to(_aim_center)), 26.0, Color(1.0, 0.5, 0.3, 0.35))
	else:
		var hint := Vector2(size.x * 0.8, size.y * 0.78)
		draw_arc(hint, STICK_R, 0.0, TAU, 40, Color(1.0, 0.5, 0.3, 0.12), 2.0)
		draw_string(font, hint + Vector2(-40, 5), "AIM + FIRE", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color(1.0, 0.5, 0.3, 0.3))
	var held := _button_touch.values()
	if helm_armed:
		held.append("helm")
		if _helm_touch == -1:
			var msg := "Tap to point the ship  ·  drag to set your velocity (start on something to match it)"
			draw_rect(Rect2(0, size.y * 0.2 - 22, size.x, 32), Color(0.02, 0.04, 0.08, 0.6))
			draw_string(font, Vector2(0, size.y * 0.2), msg, HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, Color(0.55, 1.0, 0.75, 0.85))
	for id in buttons():
		var b: Array = buttons()[id]
		var on: bool = id in held
		draw_circle(b[0], b[1], Color(0.45, 0.8, 0.78, 0.25 if on else 0.08))
		draw_arc(b[0], b[1], 0.0, TAU, 32, line, 2.0)
		var fs := 13 if String(b[2]).length() > 2 else 18
		draw_string(font, b[0] + Vector2(-b[1], fs * 0.35), b[2], HORIZONTAL_ALIGNMENT_CENTER, b[1] * 2.0, fs, Color(0.88, 0.86, 0.8, 0.7))
