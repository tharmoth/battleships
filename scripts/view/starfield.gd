## Parallax stars and nebulae behind the world, drawn in screen space.
## Space gets redder and busier the farther you are from home.
class_name Starfield
extends Node2D

const TILE := 512.0
const LAYERS := [[0.08, 18, 1.0], [0.2, 14, 1.5], [0.45, 8, 2.0]]

var view: WorldView
var glow: Texture2D
## The nebula drifts toward the colours of whoever holds this region of space.
var region_col := Color(0.1, 0.25, 0.5)
var _storm := 0.0
var _murk := 1.0


func _ready() -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 128
	glow = tex


func _process(_d: float) -> void:
	queue_redraw()


static func _h(a: int, b: int, c: int) -> int:
	return SimRng.hash3(a, b, c)


func _draw() -> void:
	var pt := Probe.t()
	_paint()
	Probe.add("draw.stars", pt)


func _paint() -> void:
	var size := get_viewport_rect().size
	var cam := Vector2.ZERO
	var zoom := 1.0
	if view != null and view.camera != null:
		cam = view.camera.get_screen_center_position()
		zoom = view.camera.zoom.x
	var center := size * 0.5
	# Nebula colour shifts with danger.
	var tier := cam.length() / SimWorld.TIER_DIST
	var calm := Color(0.13, 0.19, 0.24)
	var danger := Color(0.4, 0.12, 0.07)
	var neb := calm.lerp(danger, clampf(tier / 6.0, 0.0, 1.0))
	if view != null and view.world != null and cam.length() > SimWorld.SAFE_RADIUS + 400.0:
		var sc := Vector2i(int(floor(cam.x / SimWorld.SECTOR)), int(floor(cam.y / SimWorld.SECTOR)))
		var tint: Color = EnemyDesigner.FACTIONS[view.world.faction_at(sc)].tint
		neb = neb.lerp(tint * Color(0.6, 0.6, 0.6), 0.4)
	# Inside a nebula the stars fade behind the murk.
	var murk := 1.0
	if view != null and view.world != null and view.world.nebula_at_pos(cam):
		murk = 0.45
	_murk = lerpf(_murk, murk, 0.03)
	# An ion storm washes the whole sky a cold, flickering violet.
	var storm := 0.0
	if view != null and view.world != null and view.world.storm_at_pos(cam):
		storm = 1.0
	_storm = lerpf(_storm, storm, 0.03)
	if _storm > 0.01:
		var flick := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.0021) * sin(Time.get_ticks_msec() * 0.0057)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.14, 0.42, 0.32 * _storm * flick))
		neb = neb.lerp(Color(0.35, 0.3, 0.8), 0.6 * _storm)
	region_col = region_col.lerp(neb, 0.02)
	neb = region_col
	var ntile := 1400.0
	var noff := cam * 0.05
	var nx0 := int(floor((noff.x - size.x) / ntile))
	var ny0 := int(floor((noff.y - size.y) / ntile))
	for ny in range(ny0, ny0 + int(size.y * 2.0 / ntile) + 3):
		for nx in range(nx0, nx0 + int(size.x * 2.0 / ntile) + 3):
			var h := _h(nx, ny, 99)
			var p := Vector2(nx * ntile + float(h & 1023) / 1023.0 * ntile, ny * ntile + float((h >> 10) & 1023) / 1023.0 * ntile)
			var r := 400.0 + float((h >> 20) & 511)
			var col := neb.lerp(Color(0.3, 0.22, 0.16), float((h >> 4) & 15) / 30.0)
			var sp := p - noff + center
			draw_texture_rect(glow, Rect2(sp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, 0.13))
	for li in LAYERS.size():
		var factor: float = LAYERS[li][0]
		var count: int = LAYERS[li][1]
		var star_size: float = LAYERS[li][2]
		var z := lerpf(1.0, zoom, factor)
		var off := cam * factor
		var half := center / z
		var x0 := int(floor((off.x - half.x) / TILE))
		var x1 := int(floor((off.x + half.x) / TILE))
		var y0 := int(floor((off.y - half.y) / TILE))
		var y1 := int(floor((off.y + half.y) / TILE))
		for ty in range(y0, y1 + 1):
			for tx in range(x0, x1 + 1):
				var h := _h(tx, ty, li + 1)
				for i in count:
					h = SimRng.mix(h + i)
					var p := Vector2(tx * TILE + float(h & 511), ty * TILE + float((h >> 9) & 511))
					var sp := (p - off) * z + center
					var b := 0.35 + float((h >> 18) & 63) / 100.0
					var tw := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.002 + float(h & 63))
					var col := Color(0.82, 0.85, 0.88, b * tw * 0.85 * _murk)
					if (h >> 25) & 7 == 0:
						col = Color(1.0, 0.8, 0.6, b * tw * _murk)
					draw_rect(Rect2(sp, Vector2(star_size, star_size)), col)

	_draw_planets(cam, center)
	_draw_traffic(cam, center, size)


# ---------------------------------------------------------------- planets

const PLANET_PARALLAX := 0.06
const LIGHT := Vector2(-0.6, -0.8)


## A few huge, distant bodies: a ringed gas giant over home, a grey moon, and a
## rust-red giant that grows on the horizon the closer you get to the Dreadnought.
const PLANET_SHADER := preload("res://assets/shaders/planet.gdshader")
const BODIES := [
	{"pos": Vector2(430, -170), "r": 150.0, "glow": Color(0.75, 0.62, 0.45), "rings": 1.0, "tilt": -0.38,
		"col_a": Color(0.6, 0.5, 0.37), "col_b": Color(0.36, 0.28, 0.2), "col_c": Color(0.8, 0.72, 0.56),
		"ring_col": Color(0.7, 0.63, 0.5), "bands": 9.0, "seed": 1.3},
	{"pos": Vector2(-460, 300), "r": 34.0, "glow": Color(0.5, 0.5, 0.5), "rocky": 1.0,
		"col_a": Color(0.42, 0.41, 0.39), "col_b": Color(0.2, 0.2, 0.2), "col_c": Color(0.55, 0.54, 0.5), "seed": 4.1},
	{"pos": Vector2.ZERO, "r": 215.0, "glow": Color(0.7, 0.3, 0.18), "storm": 1.0, "tilt": 0.2,
		"col_a": Color(0.4, 0.17, 0.1), "col_b": Color(0.19, 0.07, 0.05), "col_c": Color(0.58, 0.35, 0.22),
		"bands": 7.0, "seed": 7.7, "brightness": 0.65},
]
var _sprites: Array[Sprite2D] = []


## Each planet is drawn once into its own texture, so the shader's noise costs
## nothing per frame (it matters on the web and on phones).
func _make_planets() -> void:
	for body in BODIES:
		var half: float = body.r * (2.4 if body.get("rings", 0.0) > 0.5 else 1.1)
		var px := int(ceil(half * 2.0))
		var vp := SubViewport.new()
		vp.size = Vector2i(px, px)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var rect := ColorRect.new()
		rect.size = Vector2(px, px)
		var m := ShaderMaterial.new()
		m.shader = PLANET_SHADER
		m.set_shader_parameter("planet_frac", body.r / half)
		for k in body:
			if k in ["pos", "r", "glow"]:
				continue
			m.set_shader_parameter(k, body[k])
		var l := LIGHT.normalized()
		m.set_shader_parameter("light", Vector3(l.x, l.y, 0.55).normalized())
		rect.material = m
		vp.add_child(rect)
		add_child(vp)
		var sp := Sprite2D.new()
		sp.texture = vp.get_texture()
		var pm := CanvasItemMaterial.new()
		pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		sp.material = pm
		# The ringed giant is the nearest body: it passes in front of the others.
		sp.z_index = 1 if body.get("rings", 0.0) > 0.5 else 0
		add_child(sp)
		_sprites.append(sp)


func _planet_pos(i: int) -> Vector2:
	if i == 2:
		var boss := Vector2(0, -9000)
		if view != null and view.world != null:
			boss = view.world.boss_pos
		return boss * PLANET_PARALLAX * 1.08 + VMath.right_of(boss.normalized()) * 160.0
	return BODIES[i].pos


func _draw_planets(cam: Vector2, center: Vector2) -> void:
	if _sprites.is_empty():
		_make_planets()
	var off := cam * PLANET_PARALLAX
	var size := get_viewport_rect().size
	for i in BODIES.size():
		var body: Dictionary = BODIES[i]
		var sp: Vector2 = _planet_pos(i) - off + center
		var r: float = body.r
		var on := not (sp.x < -r * 2.5 or sp.y < -r * 2.5 or sp.x > size.x + r * 2.5 or sp.y > size.y + r * 2.5)
		_sprites[i].visible = on
		_sprites[i].position = sp
		if on:
			draw_texture_rect(glow, Rect2(sp - Vector2(r, r) * 1.5, Vector2(r, r) * 3.0), false, Color(body.glow, 0.07))


## Far-off traffic: haulers crawling across the background on long burns, each a
## pair of running lights and a faint drive plume. Deterministic from the clock.
func _draw_traffic(cam: Vector2, center: Vector2, size: Vector2) -> void:
	var secs := Time.get_ticks_msec() / 1000.0
	var off := cam * 0.03
	for i in 5:
		var h := _h(i, 7, 31)
		var period := 70.0 + float(h & 63)
		var phase := fmod(secs / period + float((h >> 6) & 255) / 255.0, 1.0)
		var ang := float((h >> 14) & 1023) / 1023.0 * TAU
		var dir := Vector2.from_angle(ang)
		var span := size.length() * 0.75
		var lane := dir.orthogonal() * (float((h >> 24) & 127) - 64.0) / 64.0 * size.y * 0.45
		var p := center + lane + dir * lerpf(-span, span, phase) - off
		if not Rect2(Vector2.ZERO, size).grow(40).has_point(p):
			continue
		draw_texture_rect(glow, Rect2(p - dir * 26.0 - Vector2(10, 10), Vector2(20, 20)), false, Color(0.55, 0.7, 1.0, 0.18))
		draw_line(p - dir * 22.0, p - dir * 6.0, Color(0.6, 0.75, 1.0, 0.18), 1.5)
		draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color(0.8, 0.8, 0.75, 0.6))
		var blink := 0.9 if fmod(secs * 0.7 + float(i) * 0.37, 1.0) < 0.1 else 0.15
		draw_rect(Rect2(p + dir * 3.0 - Vector2(1, 1), Vector2(2, 2)), Color(1.0, 0.3, 0.25, blink))
