## Additive effects drawn over the world: sparks, explosions, beams, rings,
## floating text and engine glow. Purely visual; uses Godot's own randomness.
class_name FxLayer
extends Node2D

const MAX_PARTICLES := 1600

var view: WorldView
## Each particle: [pos, vel, life, max_life, color, size]
var particles: Array = []
## [from, to, life, color]
var beams: Array = []
## [pos, r0, r1, life, max_life, color]
var rings: Array = []
## [pos, text, life, max_life, color]
var texts: Array = []
var glow: Texture2D
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.35))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	glow = tex


func clear() -> void:
	particles.clear()
	beams.clear()
	rings.clear()
	texts.clear()


func _add(pos: Vector2, vel: Vector2, life: float, col: Color, size: float) -> void:
	if particles.size() >= MAX_PARTICLES:
		particles.pop_front()
	particles.append([pos, vel, life, life, col, size])


func sparks(pos: Vector2, n: int, col: Color) -> void:
	for i in n:
		var a := randf() * TAU
		_add(pos, Vector2(cos(a), sin(a)) * randf_range(60, 220), randf_range(0.15, 0.35), col, 2.0)


func explosion(pos: Vector2, size: float, team: int) -> void:
	var col := Color(1.0, 0.55, 0.2) if team != 0 else Color(0.4, 0.8, 1.0)
	var n := int(clampf(8.0 * size, 4.0, 40.0))
	for i in n:
		var a := randf() * TAU
		var sp := randf_range(40, 160) * sqrt(size)
		_add(pos, Vector2(cos(a), sin(a)) * sp, randf_range(0.3, 0.8), col.lerp(Color(1, 0.95, 0.7), randf() * 0.5), randf_range(2.0, 4.0))
	for i in int(n / 3):
		var a := randf() * TAU
		_add(pos, Vector2(cos(a), sin(a)) * randf_range(10, 60), randf_range(0.6, 1.2), Color(0.5, 0.5, 0.55, 0.6), randf_range(3.0, 6.0))
	rings.append([pos, 4.0, 26.0 * size + 10.0, 0.35, 0.35, col])
	_add(pos, Vector2.ZERO, 0.25, Color(1, 0.9, 0.7), -18.0 * size - 12.0)


## Rock fragments and dust when an asteroid breaks.
func debris(pos: Vector2, radius: float) -> void:
	var n := int(clampf(radius / 3.0, 6.0, 30.0))
	for i in n:
		var a := randf() * TAU
		_add(pos + Vector2(cos(a), sin(a)) * randf() * radius * 0.6, Vector2(cos(a), sin(a)) * randf_range(30, 140),
			randf_range(0.5, 1.4), Color(0.7, 0.62, 0.55).lerp(Color(1.0, 0.75, 0.4), randf() * 0.4), randf_range(2.0, 5.0))
	rings.append([pos, radius * 0.5, radius * 1.6, 0.4, 0.4, Color(0.8, 0.7, 0.6, 0.6)])


func beam(from: Vector2, to: Vector2, col: Color) -> void:
	beams.append([from, to, 0.18, col])


func ring(pos: Vector2, r0: float, r1: float, life: float, col: Color) -> void:
	rings.append([pos, r0, r1, life, life, col])


func text(pos: Vector2, s: String, col: Color, life := 1.0) -> void:
	texts.append([pos, s, life, life, col])


func muzzle(pos: Vector2, dir: Vector2, kind: String, team: int) -> void:
	var col := Color(1.0, 0.9, 0.5) if team == 0 else Color(1.0, 0.5, 0.3)
	if kind == "missile":
		col = Color(0.9, 0.5, 1.0)
	_add(pos + dir * 8.0, dir * 60.0, 0.08, col, -10.0)


func step(delta: float) -> void:
	var keep: Array = []
	for p in particles:
		p[2] -= delta
		if p[2] > 0.0:
			p[0] += p[1] * delta
			p[1] *= 1.0 - 2.5 * delta
			keep.append(p)
	particles = keep
	if view != null and view.world != null:
		# Missile trails and engine glow come from the live world.
		for sh in view.world.shots:
			if sh.kind == "rocket" and randf() < 0.6:
				_add(sh.pos - sh.vel.normalized() * 10.0, -sh.vel * 0.15, 0.25, Color(1.0, 0.7, 0.4, 0.7), 2.0)
			if sh.kind == "missile" and randf() < 0.8:
				_add(sh.pos - sh.vel.normalized() * 6.0, -sh.vel * 0.1, 0.35, Color(1.0, 0.7, 0.4, 0.6), 2.5)
		# Exhaust: a short smoky wake behind every burning engine on screen.
		var vis: Rect2 = view._visible_rect().grow(200.0)
		for s in view.world.ships:
			if not s.burning or not vis.has_point(s.pos):
				continue
			var heat := clampf(s.thrust, 0.0, 1.0) * (1.8 if s.boost else 1.0)
			var chance := delta * 22.0 * heat
			var hot := Color(1.0, 0.6, 0.3, 0.5) if s.team != 0 else Color(0.6, 0.85, 1.0, 0.45)
			for c in s.cells:
				if s.cells[c].id != "engine" or randf() > chance:
					continue
				var p := VMath.to_world(s.pos, s.f, (Vector2(c) - s.com + Vector2(0, 0.8)) * Parts.CELL)
				var back: Vector2 = -s.f * randf_range(90.0, 160.0) + Vector2(randf_range(-20, 20), randf_range(-20, 20))
				_add(p, s.vel * 0.6 + back, randf_range(0.35, 0.6), hot, -6.0)
	_decay(beams, 2, delta)
	_decay(rings, 3, delta)
	_decay(texts, 2, delta)


func _decay(arr: Array, k: int, delta: float) -> void:
	var i := arr.size() - 1
	while i >= 0:
		arr[i][k] -= delta
		if arr[i][k] <= 0.0:
			arr.remove_at(i)
		i -= 1


func _draw() -> void:
	var pt := Probe.t()
	_paint()
	Probe.add("draw.fx", pt)


func _paint() -> void:
	if view == null or view.world == null:
		return
	var t := view.t
	# Engine glow behind every burning ship.
	for s in view.world.ships:
		if s.burning:
			var heat := clampf(s.thrust, 0.0, 1.0) * (1.6 if s.boost else 1.0)
			for c in s.cells:
				if s.cells[c].id == "engine":
					var p := VMath.to_world(s.pos, s.f, (Vector2(c) - s.com + Vector2(0, 0.9)) * Parts.CELL)
					var r := 18.0 + 10.0 * heat + 3.0 * sin(t * 30.0 + c.x)
					draw_texture_rect(glow, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1.0, 0.5, 0.2, 0.45 * heat))
		if s.kind == "boss":
			draw_texture_rect(glow, Rect2(s.pos - Vector2.ONE * s.radius * 1.5, Vector2.ONE * s.radius * 3.0), false, Color(1.0, 0.4, 0.1, 0.12))
	for sh in view.world.shots:
		var col := Color(1.0, 0.9, 0.5, 0.35) if sh.team == 0 else Color(1.0, 0.4, 0.3, 0.4)
		var r := 9.0 if sh.kind != "missile" else 16.0
		if sh.kind == "pdc":
			continue
		draw_texture_rect(glow, Rect2(sh.pos - Vector2(r, r), Vector2(r, r) * 2.0), false, col)
	for p in view.world.pickups:
		if p.kind == "blueprint":
			var r := 40.0 + 8.0 * sin(t * 4.0)
			draw_texture_rect(glow, Rect2(p.pos - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(0.3, 1.0, 1.0, 0.5))
		else:
			draw_texture_rect(glow, Rect2(p.pos - Vector2(10, 10), Vector2(20, 20)), false, Color(1.0, 0.75, 0.2, 0.35))
	for p in particles:
		var a: float = p[2] / p[3]
		var col: Color = p[4]
		var size: float = p[5]
		if size < 0.0:
			var r := -size * (1.5 - a * 0.5)
			draw_texture_rect(glow, Rect2(p[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, a))
		else:
			draw_rect(Rect2(p[0] - Vector2(size, size) * 0.5, Vector2(size, size)), Color(col, a * col.a))
	for b in beams:
		var a: float = b[2] / 0.18
		draw_line(b[0], b[1], Color(b[3], a * 0.5), 9.0 * a)
		draw_line(b[0], b[1], Color(1, 1, 1, a), 2.0)
	for rg in rings:
		var k: float = 1.0 - rg[3] / rg[4]
		var r: float = lerpf(rg[1], rg[2], 1.0 - (1.0 - k) * (1.0 - k))
		draw_arc(rg[0], r, 0, TAU, 48, Color(rg[5], (1.0 - k) * 0.8), 3.0)
	for tx in texts:
		var a: float = tx[2] / tx[3]
		var pos: Vector2 = tx[0] + Vector2(0, -30.0 * (1.0 - a))
		var s: String = tx[1]
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(font, pos - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(tx[4], minf(1.0, a * 2.0)))
