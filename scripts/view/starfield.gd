## Parallax stars and nebulae behind the world, drawn in screen space.
## Space gets redder and busier the farther you are from home.
class_name Starfield
extends Node2D

const TILE := 512.0
const LAYERS := [[0.08, 18, 1.0], [0.2, 14, 1.5], [0.45, 8, 2.0]]

var view: WorldView
var glow: Texture2D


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
