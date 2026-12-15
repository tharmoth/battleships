## The shipyard's build grid: left click places the selected part, right click removes
## (as does clicking a cell that already holds the selected part). R turns a gun's
## mount (the one under the pointer, or the next one placed).
class_name GridEditor
extends Control

signal changed
signal hovered(cell: Vector2i)
signal cycle_part(dir: int)

const HALF := ShipDesign.HALF

var design: Dictionary = {}
## Turned gun mounts: cell -> quarter turns clockwise from the bow.
var mounts: Dictionary = {}
## The way the next gun placed will face.
var rot: int = 0
var selected: String = "hull"
var mirror: bool = true
var hover := Vector2i(999, 999)
var painting: int = 0
var t: float = 0.0
var undo: Array = []
var bad_cells: Dictionary = {}
## Adjacency overlay: [from, to, kind] links and holds/tanks nothing feeds.
var link_lines: Array = []
var unlinked_cells: Dictionary = {}
# Gamepad painting: the right stick walks a cursor, RT places, LT removes,
# LB and RB pick the part.
var pad_cell := Vector2i(999, 999)
var pad_wait := 0.0
var pad_paint := 0
var pad_shoulder := 0
## Off while a menu sits over the shipyard (main sets it).
var pad_enabled := true
var pad_dev := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(320, 320)


func _process(delta: float) -> void:
	t += delta
	var pads := Input.get_connected_joypads()
	if is_visible_in_tree() and pad_enabled and not pads.is_empty():
		pad_dev = pads[0]
		_pad(delta)
	queue_redraw()


func _pad(delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(pad_dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad_dev, JOY_AXIS_RIGHT_Y))
	pad_wait -= delta
	if stick.length() > 0.5 and pad_wait <= 0.0:
		if not in_bounds(pad_cell):
			pad_cell = Vector2i(0, 0)
		var step := Vector2i(0, 0)
		if absf(stick.x) > 0.45:
			step.x = 1 if stick.x > 0 else -1
		if absf(stick.y) > 0.45:
			step.y = 1 if stick.y > 0 else -1
		var nxt := pad_cell + step
		if in_bounds(nxt):
			pad_cell = nxt
		pad_wait = 0.11 if stick.length() > 0.9 else 0.2
		hover = pad_cell
		hovered.emit(pad_cell)
		if pad_paint != 0:
			painting = pad_paint
			_paint(pad_cell)
	elif stick.length() <= 0.5:
		pad_wait = 0.0
	var want := 0
	if Input.get_joy_axis(pad_dev, JOY_AXIS_TRIGGER_RIGHT) > 0.5:
		want = 1
	elif Input.get_joy_axis(pad_dev, JOY_AXIS_TRIGGER_LEFT) > 0.5:
		want = -1
	if want != pad_paint:
		pad_paint = want
		if want != 0:
			if not in_bounds(pad_cell):
				pad_cell = Vector2i(0, 0)
			hover = pad_cell
			push_undo()
			painting = want
			_paint(pad_cell)
		painting = 0
	var sh := 0
	if Input.is_joy_button_pressed(pad_dev, JOY_BUTTON_RIGHT_SHOULDER):
		sh = 1
	elif Input.is_joy_button_pressed(pad_dev, JOY_BUTTON_LEFT_SHOULDER):
		sh = -1
	if sh != pad_shoulder:
		pad_shoulder = sh
		if sh != 0:
			cycle_part.emit(sh)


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
	undo.append([design.duplicate(), mounts.duplicate()])
	if undo.size() > 60:
		undo.pop_front()


func undo_last() -> void:
	if undo.is_empty():
		return
	var u: Array = undo.pop_back()
	design = u[0]
	mounts = u[1]
	_update_bad()
	changed.emit()


func set_design(d: Dictionary, m := {}) -> void:
	design = d.duplicate()
	mounts = m.duplicate()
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
		var r := (rot if k == c else ShipDesign.mirror_mount(rot)) if Parts.rotatable(selected) else 0
		if design.get(k, "") != selected or int(mounts.get(k, 0)) != r:
			design[k] = selected
			if r != 0:
				mounts[k] = r
			else:
				mounts.erase(k)
			any = true
	if any:
		_update_bad()
		changed.emit()


func remove(c: Vector2i) -> void:
	var any := false
	for k in _targets(c):
		if design.has(k):
			design.erase(k)
			mounts.erase(k)
			any = true
	if any:
		_update_bad()
		changed.emit()


## R: turn the gun under the pointer (and its mirror twin) a quarter turn clockwise,
## or, over anything else, the way the next gun placed will face.
func rotate_mount() -> void:
	var c := hover if in_bounds(hover) else pad_cell
	if design.has(c) and Parts.rotatable(str(design[c])):
		push_undo()
		var r := (int(mounts.get(c, 0)) + 1) % 4
		for k in _targets(c):
			if design.has(k) and design[k] == design[c]:
				var rk := r if k == c else ShipDesign.mirror_mount(r)
				if rk != 0:
					mounts[k] = rk
				else:
					mounts.erase(k)
		rot = r
		changed.emit()
	else:
		rot = (rot + 1) % 4
	queue_redraw()


func _update_bad() -> void:
	bad_cells.clear()
	link_lines = Adjacency.links(design)
	unlinked_cells.clear()
	for c in Adjacency.unlinked(design):
		unlinked_cells[c] = true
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
		var r := ShipDesign.mount_of(design, mounts, c)
		ShipArt.draw_part(self, design[c], cc, ShipArt.captain_tint(ShipArt.local_player), t, ShipDesign.mount_dir(Vector2(0, -1), r), 0.0, 1.0, px, 0.0, r)
		if bad_cells.has(c):
			draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(1, 0.2, 0.2, 0.3 + 0.2 * sin(t * 6.0)))
			if design[c] == "engine":
				draw_rect(Rect2(cc + Vector2(-px * 0.5, px * 0.5), Vector2(px, px)), Color(1, 0.2, 0.2, 0.5), false, 2.0)
		elif unlinked_cells.has(c):
			var a := 0.45 + 0.3 * sin(t * 5.0)
			draw_rect(Rect2(cc - Vector2(px, px) * 0.42, Vector2(px, px) * 0.84), Color(1, 0.75, 0.2, a), false, 2.0)
	_draw_links(px)
	_draw_arcs(px)
	if in_bounds(hover):
		for k in _targets(hover):
			var cc := cell_center(k)
			if not design.has(k) and selected != "":
				var col := Color(1, 1, 1, 0.35)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var pr := (rot if k == hover else ShipDesign.mirror_mount(rot)) if Parts.rotatable(selected) else 0
				ShipArt.draw_part(self, selected, cc, ShipArt.captain_tint(ShipArt.local_player), t, ShipDesign.mount_dir(Vector2(0, -1), pr), 0.0, 1.0, px, 0.0, pr)
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(0, 0, 0, 0.45))
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), col, false, 1.5)
			else:
				draw_rect(Rect2(cc - Vector2(px, px) * 0.5, Vector2(px, px)), Color(1, 1, 1, 0.6), false, 2.0)


## The firing arc of the gun under the pointer (or the one about to be placed): a
## faint wedge out from the cell, as wide as the gun can swing.
func _draw_arcs(px: float) -> void:
	if not in_bounds(hover):
		return
	var id: String = design.get(hover, selected)
	var w := Parts.weapon(id)
	if w.is_empty():
		return
	var arc := deg_to_rad(float(w.get("arc", 180.0)))
	var r := ShipDesign.mount_of(design, mounts, hover) if design.has(hover) else (rot if Parts.rotatable(id) else 0)
	var dir := ShipDesign.mount_dir(Vector2(0, -1), r)
	var cc := cell_center(hover)
	var reach := px * 4.5
	var pts := PackedVector2Array([cc])
	var n := 24
	for i in n + 1:
		pts.append(cc + VMath.rotate(dir, -arc + 2.0 * arc * float(i) / float(n)) * reach)
	draw_colored_polygon(pts, Color(1.0, 0.6, 0.3, 0.1))
	pts.append(cc)
	draw_polyline(pts, Color(1.0, 0.6, 0.3, 0.45), 1.5)


## Small marks across shared edges: gold for the cargo line, blue for the
## fuel line, green chevrons where a booster lifts a neighbour.
func _draw_links(px: float) -> void:
	var w := maxf(2.0, px * 0.09)
	for l in link_lines:
		var a: Vector2 = cell_center(l[0])
		var b: Vector2 = cell_center(l[1])
		var mid := (a + b) * 0.5
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		match str(l[2]):
			"cargo":
				var p := mid + side * px * 0.18
				draw_line(p - dir * px * 0.22, p + dir * px * 0.22, Color(1, 0.8, 0.3, 0.8), w)
			"fuel":
				var p := mid - side * px * 0.18
				draw_line(p - dir * px * 0.22, p + dir * px * 0.22, Color(0.4, 0.8, 1, 0.8), w)
			"boost":
				var tip := mid + dir * px * 0.12
				var pulse := 0.55 + 0.35 * sin(t * 4.0)
				draw_polyline(PackedVector2Array([tip - dir * px * 0.12 + side * px * 0.12, tip, tip - dir * px * 0.12 - side * px * 0.12]), Color(0.5, 1, 0.55, pulse), w)
