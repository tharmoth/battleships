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
	var size := get_viewport_rect().size
	var cam := Vector2.ZERO
	var zoom := 1.0
	if view != null and view.camera != null:
		cam = view.camera.get_screen_center_position()
		zoom = view.camera.zoom.x
	var center := size * 0.5
	# Nebula colour shifts with danger.
	var tier := cam.length() / SimWorld.TIER_DIST
	var calm := Color(0.1, 0.25, 0.5)
	var danger := Color(0.5, 0.08, 0.2)
	var neb := calm.lerp(danger, clampf(tier / 6.0, 0.0, 1.0))
	if view != null and view.world != null and cam.length() > SimWorld.SAFE_RADIUS + 400.0:
		var sc := Vector2i(int(floor(cam.x / SimWorld.SECTOR)), int(floor(cam.y / SimWorld.SECTOR)))
		var tint: Color = EnemyDesigner.FACTIONS[view.world.faction_at(sc)].tint
		neb = neb.lerp(tint * Color(0.6, 0.6, 0.6), 0.4)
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
			var col := neb.lerp(Color(0.3, 0.1, 0.5), float((h >> 4) & 15) / 30.0)
			var sp := p - noff + center
			draw_texture_rect(glow, Rect2(sp - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, 0.16))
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
					var col := Color(0.8, 0.9, 1.0, b * tw)
					if (h >> 25) & 7 == 0:
						col = Color(1.0, 0.8, 0.6, b * tw)
					draw_rect(Rect2(sp, Vector2(star_size, star_size)), col)

	_draw_planets(cam, center)


# ---------------------------------------------------------------- planets

const PLANET_PARALLAX := 0.06
const LIGHT := Vector2(-0.6, -0.8)


## A few huge, distant bodies: a ringed world over home, a moon, and a red giant
## that grows on the horizon the closer you get to the Dreadnought.
func _planets() -> Array:
	var boss := Vector2(0, -9000)
	if view != null and view.world != null:
		boss = view.world.boss_pos
	return [
		# [parallax-space position, radius, dark colour, lit colour, rings]
		[Vector2(380, -190), 105.0, Color(0.02, 0.05, 0.09), Color(0.16, 0.36, 0.45), true],
		[Vector2(-440, 280), 30.0, Color(0.04, 0.04, 0.05), Color(0.3, 0.29, 0.28), false],
		[boss * PLANET_PARALLAX * 1.08 + VMath.right_of(boss.normalized()) * 160.0, 240.0, Color(0.07, 0.015, 0.02), Color(0.45, 0.16, 0.1), false],
	]


func _draw_planets(cam: Vector2, center: Vector2) -> void:
	var off := cam * PLANET_PARALLAX
	var size := get_viewport_rect().size
	for pl in _planets():
		var sp: Vector2 = pl[0] - off + center
		var r: float = pl[1]
		if sp.x < -r * 2.5 or sp.y < -r * 2.5 or sp.x > size.x + r * 2.5 or sp.y > size.y + r * 2.5:
			continue
		var dark: Color = pl[2]
		var lit: Color = pl[3]
		draw_texture_rect(glow, Rect2(sp - Vector2(r, r) * 1.45, Vector2(r, r) * 2.9), false, Color(lit, 0.1))
		if pl[4]:
			_ring(sp, r, lit, true)
		draw_circle(sp, r, dark)
		draw_colored_polygon(_lens(sp, r, sp + LIGHT * r * 0.55, r), dark.lerp(lit, 0.45))
		draw_colored_polygon(_lens(sp, r, sp + LIGHT * r * 1.0, r * 0.9), dark.lerp(lit, 0.8))
		draw_arc(sp, r, 0.0, TAU, 64, Color(lit, 0.25), 1.5, true)
		if pl[4]:
			_ring(sp, r, lit, false)


## The overlap of two discs, as a polygon (it is convex, so cast rays from inside it).
func _lens(ca: Vector2, ra: float, cb: Vector2, rb: float) -> PackedVector2Array:
	var o := (ca + cb) * 0.5
	var pts := PackedVector2Array()
	for i in 48:
		var d := Vector2.from_angle(TAU * float(i) / 48.0)
		pts.append(o + d * minf(_exit(o, d, ca, ra), _exit(o, d, cb, rb)))
	return pts


static func _exit(o: Vector2, d: Vector2, c: Vector2, r: float) -> float:
	var b := d.dot(c - o)
	var q := (o - c).length_squared() - r * r
	return b + sqrt(maxf(0.0, b * b - q))


## Half of a tilted ring: the back half behind the planet, the front half over it.
func _ring(c: Vector2, r: float, col: Color, back: bool) -> void:
	for k in 3:
		var rr := r * (1.45 + 0.13 * k)
		var pts := PackedVector2Array()
		for i in 33:
			var a := PI * float(i) / 32.0 + (PI if back else 0.0)
			var e := Vector2(cos(a) * rr, sin(a) * rr * 0.28)
			pts.append(c + e.rotated(-0.35))
		draw_polyline(pts, Color(col, 0.22 - 0.05 * k), 3.0 - k, true)
