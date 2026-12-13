## Dark smoke drawn with normal blending under the additive effects: it lingers
## after explosions and trails from badly damaged ships. Purely visual.
class_name SmokeLayer
extends Node2D

const MAX_PUFFS := 500

var view: WorldView
## Each puff: [pos, vel, life, max_life, size, shade]
var puffs: Array = []
var glow: Texture2D


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 0.45))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	glow = tex


func clear() -> void:
	puffs.clear()


func puff(pos: Vector2, vel: Vector2, life: float, size: float, shade := 0.1) -> void:
	if puffs.size() >= MAX_PUFFS:
		puffs.pop_front()
	puffs.append([pos, vel, life, life, size, shade])


func explosion(pos: Vector2, size: float, vel := Vector2.ZERO) -> void:
	for i in int(clampf(2.0 + size * 2.5, 2.0, 10.0)):
		var a := randf() * TAU
		puff(pos + Vector2(cos(a), sin(a)) * randf() * 10.0 * size, vel * 0.5 + Vector2(cos(a), sin(a)) * randf_range(8, 40) * sqrt(size),
			randf_range(1.6, 3.2), randf_range(10.0, 18.0) * sqrt(size), randf_range(0.06, 0.16))


func step(delta: float) -> void:
	var keep: Array = []
	for p in puffs:
		p[2] -= delta
		if p[2] > 0.0:
			p[0] += p[1] * delta
			p[1] *= 1.0 - 0.8 * delta
			keep.append(p)
	puffs = keep
	if view == null or view.world == null:
		return
	# Crippled ships bleed smoke from somewhere on the hull.
	var vis: Rect2 = view._visible_rect()
	for s in view.world.ships:
		if s.kind == "wreck" or not vis.has_point(s.pos) or s.cells.is_empty():
			continue
		var f := s.hp_fraction()
		if f > 0.55 or randf() > delta * (1.0 - f) * 14.0:
			continue
		var c: Vector2i = s.cells.keys()[randi() % s.cells.size()]
		var p := VMath.to_world(s.pos, s.f, (Vector2(c) - s.com) * Parts.CELL)
		puff(p, s.vel * 0.7 + Vector2(randf_range(-15, 15), randf_range(-15, 15)), randf_range(0.9, 1.6), randf_range(6.0, 10.0), randf_range(0.08, 0.14))
	for sh in view.world.shots:
		if sh.kind == "missile" and randf() < 0.5:
			puff(sh.pos - sh.vel.normalized() * 8.0, -sh.vel * 0.05, 0.9, 5.0, 0.35)


func _draw() -> void:
	var pt := Probe.t()
	_paint()
	Probe.add("draw.smoke", pt)


func _paint() -> void:
	for p in puffs:
		var k: float = p[2] / p[3]
		var r: float = p[4] * (2.2 - 1.2 * k)
		var sh: float = p[5]
		draw_texture_rect(glow, Rect2(p[0] - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(sh, sh, sh * 1.05, 0.55 * k * minf(1.0, (1.0 - k) * 8.0 + 0.2)))
