## The shipyard's build grid: left click places the selected part, right click removes
## (as does clicking a cell that already holds the selected part).
class_name GridEditor
extends Control

signal changed
signal hovered(cell: Vector2i)

const HALF := ShipDesign.HALF

var design: Dictionary = {}
var selected: String = "hull"
var mirror: bool = true
var hover := Vector2i(999, 999)
var painting: int = 0
var t: float = 0.0
var undo: Array = []
var bad_cells: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(420, 420)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func cell_px() -> float:
	return floorf(minf(size.x, size.y) / float(HALF * 2 + 1))


func origin() -> Vector2:
	var n := float(HALF * 2 + 1)
	return size * 0.5 - Vector2(n, n) * cell_px() * 0.5


func cell_at(p: Vector2) -> Vector2i:
	var q := (p - origin()) / cell_px()
	return Vector2i(int(floor(q.x)) - HALF, int(floor(q.y)) - HALF)


func cell_center(c: Vector2i) -> Vector2:
	return origin() + (Vector2(c + Vector2i(HALF, HALF)) + Vector2(0.5, 0.5)) * cell_px()


func in_bounds(c: Vector2i) -> bool:
	return absi(c.x) <= HALF and absi(c.y) <= HALF


func push_undo() -> void:
	undo.append(design.duplicate())
	if undo.size() > 60:
		undo.pop_front()


func undo_last() -> void:
	if undo.is_empty():
		return
	design = undo.pop_back()
	_update_bad()
	changed.emit()


func set_design(d: Dictionary) -> void:
	design = d.duplicate()
	undo.clear()
	_update_bad()


func _targets(c: Vector2i) -> Array:
	var out := [c]
	if mirror and c.x != 0:
		out.append(ShipDesign.mirrored(c))
	return out


func place(c: Vector2i) -> void:
	if not in_bounds(c):
		return
	var cells := _targets(c)
	if selected == "bridge":
		cells = [c]
		for k in design.keys():
			if design[k] == "bridge":
				design.erase(k)
	var any := false
	for k in cells:
		if design.get(k, "") != selected:
			design[k] = selected
			any = true
	if any:
		_update_bad()
		changed.emit()


func remove(c: Vector2i) -> void:
	var any := false
	for k in _targets(c):
		if design.has(k):
			design.erase(k)
			any = true
	if any:
		_update_bad()
		changed.emit()


func _update_bad() -> void:
	bad_cells.clear()
	for c in ShipDesign.blocked_engines(design):
		bad_cells[c] = true
	var b = ShipDesign.find_bridge(design)
	if b != null:
		var conn := ShipDesign.connected(design, b)
		for c in design:
			if not conn.has(c):
				bad_cells[c] = true


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			push_undo()
			painting = 1 if mb.button_index == MOUSE_BUTTON_LEFT else -1
			# Pressing on the very part you hold rubs it out (the only eraser a thumb has).
			var c0 := cell_at(mb.position)
			if painting > 0 and design.get(c0, "") == selected and c0 != Vector2i.ZERO:
				painting = -1
			_paint(cell_at(mb.position))
			accept_event()
		elif not mb.pressed:
			painting = 0
	elif e is InputEventMouseMotion:
		var c := cell_at((e as InputEventMouseMotion).position)
		if c != hover:
			hover = c
			hovered.emit(c)
		if painting != 0:
			_paint(c)


func _paint(c: Vector2i) -> void:
	if painting > 0:
		place(c)
	elif painting < 0:
		remove(c)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover = Vector2i(999, 999)
		painting = 0


func _draw() -> void:
	var px := cell_px()
	var o := origin()
	var n := HALF * 2 + 1
	draw_rect(Rect2(o, Vector2(n, n) * px), Color(0.045, 0.045, 0.05, 0.92))
	for i in n + 1:
		draw_line(o + Vector2(i * px, 0), o + Vector2(i * px, n * px), Color(0.45, 0.8, 0.78, 0.12), 1.0)
		draw_line(o + Vector2(0, i * px), o + Vector2(n * px, i * px), Color(0.45, 0.8, 0.78, 0.12), 1.0)
	if mirror:
		var x := o.x + (HALF + 0.5) * px
		draw_line(Vector2(x, o.y), Vector2(x, o.y + n * px), Color(0.45, 0.8, 0.78, 0.25), 1.0)
	# Bow marker.
	var top := Vector2(o.x + (HALF + 0.5) * px, o.y + 12)
	draw_colored_polygon(PackedVector2Array([top + Vector2(0, -7), top + Vector2(7, 5), top + Vector2(-7, 5)]), Color(0.45, 0.8, 0.78, 0.35))
	draw_string(ThemeDB.fallback_font, top + Vector2(12, 5), "BOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.45, 0.8, 0.78, 0.4))
	for c in design:
		var cc := cell_center(c)
		ShipArt.draw_part(self, design[c], cc, ShipArt.captain_tint(ShipArt.local_player), t, Vector2(0, -1), 0.0, 1.0, px)
		if bad_cells.has(c):
			draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(1, 0.2, 0.2, 0.3 + 0.2 * sin(t * 6.0)))
			if design[c] == "engine":
				draw_rect(Rect2(cc + Vector2(-px * 0.5, px * 0.5), Vector2(px, px)), Color(1, 0.2, 0.2, 0.5), false, 2.0)
	if in_bounds(hover):
		for k in _targets(hover):
			var cc := cell_center(k)
			if not design.has(k) and selected != "":
				var col := Color(1, 1, 1, 0.35)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				ShipArt.draw_part(self, selected, cc, ShipArt.captain_tint(ShipArt.local_player), t, Vector2(0, -1), 0.0, 1.0, px)
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(0, 0, 0, 0.45))
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), col, false, 1.5)
			else:
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(1, 1, 1, 0.6), false, 2.0)
