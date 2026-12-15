## Procedural drawing for ships and parts: neon outlines, no image assets.
## Used by the world view and the shipyard alike.
class_name ShipArt
extends RefCounted

const CELL := Parts.CELL
const PLAYER_TINT := Color(0.3, 0.9, 1.0)
const ENEMY_TINT := Color(1.0, 0.32, 0.36)
const BOSS_TINT := Color(1.0, 0.55, 0.15)


## Each captain in co-op flies their own colour.
const CAPTAIN_TINTS := [Color(0.3, 0.9, 1.0), Color(0.55, 1.0, 0.4), Color(1.0, 0.5, 0.95), Color(1.0, 0.85, 0.3)]


## Paint a captain can choose in the shipyard (players[i].paint indexes this; -1 means
## the default colour for their seat).
const PAINTS := [Color(0.3, 0.9, 1.0), Color(0.55, 1.0, 0.4), Color(1.0, 0.5, 0.95), Color(1.0, 0.85, 0.3),
	Color(1.0, 0.62, 0.25), Color(0.68, 0.55, 1.0), Color(0.5, 0.7, 1.0), Color(0.4, 1.0, 0.75), Color(0.82, 0.86, 0.92)]
const PAINT_NAMES := ["Cyan", "Green", "Pink", "Gold", "Orange", "Violet", "Sky", "Mint", "Silver"]
## Each captain's chosen paint, copied from the world by the game every frame.
static var paints: Array = []
## Which captain this screen belongs to (for the shipyard).
static var local_player := 0


## Hired mercs: a drab olive, friendly but not one of the captains' paints.
const WINGMAN_TINT := Color(0.62, 0.78, 0.45)


static func captain_tint(owner: int) -> Color:
	if owner >= 0 and owner < paints.size() and int(paints[owner]) >= 0:
		return PAINTS[clampi(int(paints[owner]), 0, PAINTS.size() - 1)]
	return CAPTAIN_TINTS[clampi(owner, 0, CAPTAIN_TINTS.size() - 1)]


## Plating and seams for every part.
const METAL := Color(0.19, 0.195, 0.2)
## Each faction builds in its own metal: rusty scrap, black corsair hulls,
## pale Bastion steel.
const FACTION_METAL := {"scrappers": Color(0.23, 0.18, 0.14), "corsairs": Color(0.13, 0.115, 0.125),
	"bastion": Color(0.27, 0.28, 0.3)}
## The metal draw_part plates with; draw_ship sets it per ship.
static var hull_metal := METAL
const SEAM := Color(0.07, 0.07, 0.075)


## Drawing budget. A browser pays for every draw call, and Godot batches only runs of
## filled rects (lines, text and transforms between them are fine, but each outline
## rect, polyline, polygon, circle and arc is a call of its own). So plating, outlines,
## seams, barrels and small lights are all drawn as filled rects (frame, bar, dot),
## and a ship seen from far off (a cell under SIMPLE_PX on screen, where the detail is
## lost anyway) is drawn in rects alone.
const SIMPLE_PX := 11.0
## How many screen px a world px is, set by the world view each frame (1 elsewhere).
static var screen_scale := 1.0
## The transform the part is drawn under (draw_ship's), which bar() composes with.
static var xf := Transform2D.IDENTITY


## Everything a ship is drawn with comes from this one small texture (a white square,
## a disc and two rings), as textured rects, so Godot batches a whole fleet into a few
## draw calls. Built on first use.
static var _atlas: ImageTexture = null
const _A := 64.0
const _WHITE := Rect2(2, 2, 4, 4)
const _DISC := Rect2(64, 0, 64, 64)
const _RING_THIN := Rect2(128, 0, 64, 64)
const _RING_THICK := Rect2(192, 0, 64, 64)


static func atlas() -> ImageTexture:
	if _atlas == null:
		var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(1, 1, 1, 0))
		img.fill_rect(Rect2i(0, 0, 8, 8), Color.WHITE)
		for y in 64:
			for x in 64:
				var d := Vector2(x + 0.5 - 32.0, y + 0.5 - 32.0).length()
				img.set_pixel(64 + x, y, Color(1, 1, 1, clampf(31.5 - d, 0.0, 1.0)))
				# Rings: stroke a sixth and a third of the radius wide, centred on 0.9 of it.
				img.set_pixel(128 + x, y, Color(1, 1, 1, clampf(2.7 - absf(d - 28.5), 0.0, 1.0)))
				img.set_pixel(192 + x, y, Color(1, 1, 1, clampf(5.3 - absf(d - 26.0), 0.0, 1.0)))
		_atlas = ImageTexture.create_from_image(img)
	return _atlas


## A filled rect (draw_rect, batched with the rest).
static func fill(ci: CanvasItem, r: Rect2, col: Color) -> void:
	ci.draw_texture_rect_region(atlas(), r, _WHITE, col)


## A filled circle.
static func disc(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_texture_rect_region(atlas(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), _DISC, col)


## A circle's outline of width w (draw_arc all the way round).
static func ring(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	if w / maxf(r, 0.1) < 0.1:
		arc(ci, c, r, 0.0, TAU, col, w, clampi(int(r / 5.0), 12, 48))
		return
	var thick := w / maxf(r, 0.1) > 0.22
	# The atlas rings sit at 0.89 (thin) and 0.81 (thick) of their rect's half-width.
	var half := r / (0.81 if thick else 0.89)
	ci.draw_texture_rect_region(atlas(), Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0), _RING_THICK if thick else _RING_THIN, col)


## Part of a circle's outline, from angle a0 to a1, as `segs` short bars.
static func arc(ci: CanvasItem, c: Vector2, r: float, a0: float, a1: float, col: Color, w: float, segs := 6) -> void:
	var prev := c + Vector2(cos(a0), sin(a0)) * r
	for i in segs:
		var a := a0 + (a1 - a0) * float(i + 1) / float(segs)
		var nxt := c + Vector2(cos(a), sin(a)) * r
		bar(ci, prev, nxt, col, w)
		prev = nxt


## A square turned on its corner (half-diagonal r), with an outline.
static func diamond(ci: CanvasItem, c: Vector2, r: float, col: Color, edge: Color, w: float) -> void:
	var k := r * 0.7071
	ci.draw_set_transform_matrix(xf * Transform2D(PI * 0.25, c))
	fill(ci, Rect2(-k, -k, k * 2.0, k * 2.0), col)
	frame(ci, Rect2(-k, -k, k * 2.0, k * 2.0), edge, w)
	ci.draw_set_transform_matrix(xf)


## A closed or open run of bars through `pts`.
static func bars(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	for i in pts.size() - 1:
		bar(ci, pts[i], pts[i + 1], col, w)


## A rect outline of width w, centred on its edge like draw_rect's, in four filled rects.
static func frame(ci: CanvasItem, r: Rect2, col: Color, w: float) -> void:
	var a := r.position - Vector2(w, w) * 0.5
	var size := r.size + Vector2(w, w)
	fill(ci, Rect2(a, Vector2(size.x, w)), col)
	fill(ci, Rect2(a.x, a.y + size.y - w, size.x, w), col)
	fill(ci, Rect2(a.x, a.y + w, w, size.y - w * 2.0), col)
	fill(ci, Rect2(a.x + size.x - w, a.y + w, w, size.y - w * 2.0), col)


## A line of width w from a to b, as a (turned) filled rect.
static func bar(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	var d := b - a
	if absf(d.x) < 0.01:
		fill(ci, Rect2(a.x - w * 0.5, minf(a.y, b.y), w, absf(d.y)), col)
		return
	if absf(d.y) < 0.01:
		fill(ci, Rect2(minf(a.x, b.x), a.y - w * 0.5, absf(d.x), w), col)
		return
	ci.draw_set_transform_matrix(xf * Transform2D(d.angle(), a))
	fill(ci, Rect2(0.0, -w * 0.5, d.length(), w), col)
	ci.draw_set_transform_matrix(xf)


## A small round light.
static func dot(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	disc(ci, c, r, col)


## A bevelled metal plate: light catches the top and left edges, shadow the others.
static func _plate(ci: CanvasItem, rect: Rect2, base: Color, s: float) -> void:
	fill(ci, rect, base)
	var a := rect.position
	var w := 1.0 * s
	var lit := base.lightened(0.22)
	var dark := base.darkened(0.45)
	fill(ci, Rect2(a.x - w * 0.5, a.y - w * 0.5, rect.size.x + w, w), lit)
	fill(ci, Rect2(a.x - w * 0.5, a.y + w * 0.5, w, rect.size.y - w), lit)
	fill(ci, Rect2(a.x - w * 0.5, rect.end.y - w * 0.5, rect.size.x + w, w), dark)
	fill(ci, Rect2(rect.end.x - w * 0.5, a.y + w * 0.5, w, rect.size.y - w), dark)


## Freighters calling for help.
const CIVILIAN_TINT := Color(0.96, 0.94, 0.82)


## Scavengers: grimy sodium yellow, apart from the factions' colours.
const SCAVENGER_TINT := Color(0.85, 0.78, 0.4)


static func team_tint(team: int, kind: String = "", owner: int = 0, faction := "") -> Color:
	if kind == "boss":
		return BOSS_TINT
	if kind == "wreck":
		return Color(0.45, 0.45, 0.5)
	if kind == "civilian":
		return CIVILIAN_TINT
	if kind == "wingman":
		return WINGMAN_TINT
	if kind == "scavenger":
		return SCAVENGER_TINT
	if kind == "cache":
		return Color(0.62, 0.55, 0.38)
	if team == 0:
		return captain_tint(owner)
	if faction != "" and kind != "hauler":
		return EnemyDesigner.FACTIONS[faction].tint
	return ENEMY_TINT


## Draws one part centred at `c` (local px). `aim` is the turret direction in the
## same local frame; `heat` 0..1 lights up engines; `hp` 0..1 shows damage.
static func draw_part(ci: CanvasItem, id: String, c: Vector2, tint: Color, t: float,
		aim := Vector2(0, -1), heat := 0.0, hp := 1.0, size := CELL, fill := 0.0, mount := 0) -> void:
	var d := Parts.get_def(id)
	# Systems read in muted working colours, not neon.
	var col: Color = Color(d.get("color", Color.WHITE)).lerp(Color(0.62, 0.6, 0.55), 0.3)
	var h := size * 0.5 - 1.0
	var rect := Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0)
	var dmg := 1.0 - clampf(hp, 0.0, 1.0)
	# Gunmetal plating that scorches as it takes damage; the crew's colour only
	# shows in the seams.
	var base := hull_metal.lerp(Color(0.13, 0.08, 0.06), dmg * 0.85)
	var edge := SEAM.lerp(tint, 0.5)
	if dmg > 0.5 and fmod(t * 9.0 + c.x * 0.1, 1.0) < dmg * 0.4:
		edge = edge.lerp(Color(1, 0.4, 0.1), 0.7)
	var s := size / CELL
	match id:
		"bridge":
			_plate(ci, rect, base, s)
			diamond(ci, c, h, Color(0.08, 0.09, 0.1), edge, 1.0 * s)
			# Lit command-deck windows and a blinking beacon.
			fill(ci, Rect2(c.x - h * 0.45, c.y - h * 0.2, h * 0.9, h * 0.22), Color(tint.lerp(Color(1, 0.95, 0.8), 0.4), 0.85))
			var blink := 1.0 if fmod(t * 1.3 + c.x * 0.013, 1.0) < 0.12 else 0.25
			dot(ci, c + Vector2(0, h * 0.45), 1.6 * s, Color(tint, blink))
			frame(ci, rect, edge, 1.5 * s)
		"hull":
			_plate(ci, rect, base, s)
			frame(ci, rect, edge.darkened(0.2), 1.0 * s)
			# Panel seams and a stencilled stripe in the crew's colour.
			bar(ci, c + Vector2(-h, 0), c + Vector2(h, 0), Color(0, 0, 0, 0.35), 1.0)
			fill(ci, Rect2(c.x - h * 0.75, c.y - h * 0.62, h * 0.5, h * 0.3), Color(tint, 0.28))
		"armor":
			_plate(ci, rect, base.lerp(col, 0.18).darkened(0.1), s)
			frame(ci, rect, edge.darkened(0.1), 1.5 * s)
			frame(ci, rect.grow(-h * 0.35), Color(0, 0, 0, 0.3), 1.0)
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				fill(ci, Rect2(c + k * h * 0.66 - Vector2(1, 1) * s, Vector2(2, 2) * s), Color(0.55, 0.53, 0.48))
		"prow":
			# A steel wedge pointing at the bow, with a bright cutting edge.
			var wedge := PackedVector2Array([c + Vector2(-h, h), c + Vector2(-h, -h * 0.1), c + Vector2(0, -h * 1.15),
				c + Vector2(h, -h * 0.1), c + Vector2(h, h)])
			ci.draw_colored_polygon(wedge, base.lerp(col, 0.3).darkened(0.1))
			bars(ci, PackedVector2Array([c + Vector2(-h, -h * 0.1), c + Vector2(0, -h * 1.15), c + Vector2(h, -h * 0.1)]), col.lightened(0.35), 2.0 * s)
			bar(ci, c + Vector2(0, -h * 0.9), c + Vector2(0, h), Color(0, 0, 0, 0.35), 1.0 * s)
			wedge.append(wedge[0])
			bars(ci, wedge, edge.darkened(0.1), 1.2 * s)
		"plate":
			_plate(ci, rect, base.lerp(col, 0.25).darkened(0.15), s)
			frame(ci, rect, edge.darkened(0.1), 2.0 * s)
			frame(ci, rect.grow(-h * 0.3), Color(0, 0, 0, 0.35), 1.5 * s)
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				dot(ci, c + k * h * 0.62, 1.4 * s, col.lightened(0.3))
		"fusion":
			_plate(ci, rect, base, s)
			var fp := 0.7 + 0.3 * sin(t * 6.0 + c.x * 0.3)
			disc(ci, c, h * 0.85, Color(col, 0.18 * fp))
			disc(ci, c, h * 0.4, Color(1.0, 1.0, 1.0, 0.85 * fp))
			arc(ci, c, h * 0.7, t * 3.0, t * 3.0 + 2.0, col, 2.0 * s, 5)
			arc(ci, c, h * 0.7, t * 3.0 + PI, t * 3.0 + PI + 2.0, col, 2.0 * s, 5)
			frame(ci, rect, edge, 1.2 * s)
		"mine":
			var spikes := PackedVector2Array()
			for k in 16:
				var rr := h * (0.95 if k % 2 == 0 else 0.55)
				spikes.append(c + Vector2(0, -rr).rotated(TAU * k / 16.0 + t * 0.4))
			ci.draw_colored_polygon(spikes, base.lerp(col, 0.35))
			spikes.append(spikes[0])
			bars(ci, spikes, col, 1.5 * s)
			var blink := 1.0 if fmod(t * 2.0 + c.x * 0.01, 1.0) < 0.2 else 0.25
			disc(ci, c, h * 0.25, Color(1.0, 0.25, 0.2, blink))
		"cargo":
			_plate(ci, rect, base.lerp(col, 0.3), s)
			if fill > 0.0:
				# A heap of scrap that grows up from the bottom of the hold.
				var inner := rect.grow(-h * 0.18)
				var top := inner.end.y - inner.size.y * fill
				fill(ci, Rect2(inner.position.x, top, inner.size.x, inner.end.y - top), Color(0.2, 0.16, 0.1))
				var n := int(ceil(fill * 6.0))
				for k in n:
					var px := inner.position.x + inner.size.x * fmod(0.17 + k * 0.37, 1.0)
					var py := inner.end.y - inner.size.y * fill * (0.25 + 0.6 * fmod(k * 0.53, 1.0))
					fill(ci, Rect2(px - 1.5 * s, py - 1.5 * s, 3.0 * s, 3.0 * s), Color(1.0, 0.8, 0.35, 0.9))
				if fill >= 1.0:
					frame(ci, inner, Color(1.0, 0.75, 0.3, 0.35 + 0.2 * sin(t * 4.0)), 1.0 * s)
			frame(ci, rect, edge, 1.0 * s)
			bar(ci, rect.position, rect.end, Color(col, 0.7 if fill <= 0.0 else 0.3), 1.0)
			bar(ci, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), Color(col, 0.7 if fill <= 0.0 else 0.3), 1.0)
		"tank":
			# A pressure sphere in a cradle, banded with hazard paint.
			_plate(ci, rect, base, s)
			disc(ci, c, h * 0.78, base.lerp(col, 0.45))
			disc(ci, c + Vector2(-h * 0.25, -h * 0.25), h * 0.28, Color(1, 1, 1, 0.12))
			ring(ci, c, h * 0.78, edge, 1.2 * s)
			fill(ci, Rect2(c.x - h * 0.78, c.y - h * 0.1, h * 1.56, h * 0.2), Color(0.95, 0.75, 0.2, 0.55))
			frame(ci, rect, edge, 1.0 * s)
		"intake":
			# A dark maw ringed with hazard stripes; rings slide inward as it draws scrap.
			_plate(ci, rect, base, s)
			disc(ci, c, h * 0.82, Color(0.05, 0.05, 0.06))
			for k in 8:
				var a0 := TAU * k / 8.0
				arc(ci, c, h * 0.82, a0, a0 + TAU / 16.0, Color(0.95, 0.75, 0.2, 0.9) if k % 2 == 0 else Color(0.1, 0.1, 0.1), 2.5 * s, 2)
			for i in 2:
				var r := h * (0.7 - 0.5 * fmod(t * 0.9 + i * 0.5, 1.0))
				ring(ci, c, r, Color(col, 0.25 + 0.5 * (1.0 - r / h)), 1.0 * s)
			frame(ci, rect, edge, 1.2 * s)
		"engine":
			_plate(ci, rect, base, s)
			var nozzle := PackedVector2Array([c + Vector2(-h * 0.6, -h * 0.4), c + Vector2(h * 0.6, -h * 0.4),
				c + Vector2(h * 0.85, h), c + Vector2(-h * 0.85, h)])
			ci.draw_colored_polygon(nozzle, Color(0.1, 0.1, 0.11))
			fill(ci, Rect2(c.x - h * 0.6, c.y + h * 0.65, h * 1.2, h * 0.3), Color(0.55, 0.75, 1.0, 0.15 + 0.6 * minf(heat, 1.0)))
			frame(ci, rect, edge, 1.2 * s)
			if heat > 0.05:
				var flick := 0.75 + 0.25 * sin(t * 40.0 + c.x)
				var len := h * (1.6 + 2.6 * heat) * flick
				var flame := PackedVector2Array([c + Vector2(-h * 0.7, h), c + Vector2(h * 0.7, h), c + Vector2(0, h + len)])
				ci.draw_colored_polygon(flame, Color(0.45, 0.65, 1.0, 0.55))
				var inner := PackedVector2Array([c + Vector2(-h * 0.35, h), c + Vector2(h * 0.35, h), c + Vector2(0, h + len * 0.6)])
				ci.draw_colored_polygon(inner, Color(0.92, 0.96, 1.0, 0.95))
		"rcs":
			# Four little nozzles, one on each face.
			_plate(ci, rect, base, s)
			frame(ci, rect.grow(-h * 0.45), Color(col, 0.5), 1.0 * s)
			for k in 4:
				var a := Vector2(0, -1).rotated(TAU * k / 4.0)
				var p0 := c + a * h * 0.55
				var q := Vector2(-a.y, a.x) * h * 0.22
				bar(ci, p0, p0 + a * h * 0.42, Color(0.1, 0.1, 0.12), q.length() * 2.4)
				dot(ci, p0 + a * h * 0.2, 1.2 * s, Color(col, 0.8))
			frame(ci, rect, edge, 1.2 * s)
		"gyro":
			_plate(ci, rect, base, s)
			arc(ci, c, h * 0.7, t * 4.0, t * 4.0 + 4.5, col, 2.0 * s, 6)
			dot(ci, c, 2.5 * s, col)
			frame(ci, rect, edge, 1.2 * s)
		"reactor":
			_plate(ci, rect, base, s)
			var pulse := 0.6 + 0.4 * sin(t * 4.0 + c.y * 0.2)
			disc(ci, c, h * 0.75, Color(col, 0.25 * pulse))
			disc(ci, c, h * 0.45, Color(col, 0.8 * pulse))
			ring(ci, c, h * 0.75, col, 1.5 * s)
			frame(ci, rect, edge, 1.2 * s)
		"battery":
			_plate(ci, rect, base, s)
			for i in 3:
				var y := c.y - h * 0.55 + i * h * 0.55
				fill(ci, Rect2(c.x - h * 0.55, y - 2.0 * s, h * 1.1, 4.0 * s), Color(col, 0.85))
			frame(ci, rect, edge, 1.2 * s)
		"shield":
			_plate(ci, rect, base, s)
			var hex := PackedVector2Array()
			for i in 7:
				var a := TAU * float(i) / 6.0
				hex.append(c + Vector2(cos(a), sin(a)) * h * 0.75)
			bars(ci, hex, col, 2.0 * s)
			disc(ci, c, h * 0.3, Color(col, 0.5 + 0.3 * sin(t * 2.0)))
			frame(ci, rect, edge, 1.2 * s)
		"drone_bay":
			_plate(ci, rect, base.lerp(col, 0.1), s)
			# Hangar doors and a little ship-shaped chevron.
			frame(ci, Rect2(c.x - h * 0.75, c.y - h * 0.75, h * 1.5, h * 1.5), Color(col, 0.6), 1.5 * s)
			var chev := PackedVector2Array([c + Vector2(0, -h * 0.45), c + Vector2(h * 0.4, h * 0.35), c + Vector2(0, h * 0.1), c + Vector2(-h * 0.4, h * 0.35)])
			ci.draw_colored_polygon(chev, Color(col, 0.55 + 0.35 * sin(t * 2.5 + c.y)))
			frame(ci, rect, edge, 1.2 * s)
		"antenna":
			_plate(ci, rect, base, s)
			# A mast with a slowly sweeping dish.
			bar(ci, c + Vector2(0, h * 0.7), c + Vector2(0, -h * 0.3), col, 1.5 * s)
			var sweep := t * 1.5 + c.x * 0.1
			arc(ci, c + Vector2(0, -h * 0.3), h * 0.55, sweep, sweep + 2.2, col, 2.0 * s, 5)
			dot(ci, c + Vector2(0, -h * 0.3), 2.0 * s, col.lightened(0.3))
			frame(ci, rect, edge, 1.2 * s)
		"tracker":
			_plate(ci, rect, base, s)
			ring(ci, c, h * 0.6, col, 1.5 * s)
			for k in 4:
				var a := Vector2(0, -1).rotated(TAU * k / 4.0 + t * 0.6)
				bar(ci, c + a * h * 0.25, c + a * h * 0.85, col, 1.5 * s)
			dot(ci, c, 2.0 * s, Color(1.0, 0.4, 0.3, 0.6 + 0.4 * sin(t * 6.0)))
			frame(ci, rect, edge, 1.2 * s)
		"arm":
			# A folded arm on a turntable: shoulder, elbow, a three-fingered claw.
			_plate(ci, rect, base, s)
			disc(ci, c + Vector2(0, h * 0.35), h * 0.38, base.lerp(col, 0.25))
			ring(ci, c + Vector2(0, h * 0.35), h * 0.38, col.darkened(0.2), 1.2 * s)
			var elbow := c + Vector2(h * 0.45, -h * 0.15)
			var wrist := c + Vector2(-h * 0.1, -h * 0.6)
			bar(ci, c + Vector2(0, h * 0.35), elbow, col, 2.6 * s)
			bar(ci, elbow, wrist, col.lightened(0.15), 2.0 * s)
			dot(ci, elbow, 2.0 * s, col.lightened(0.4))
			for k in 3:
				var a := Vector2(0, -1).rotated(-0.7 + 0.7 * k)
				bar(ci, wrist, wrist + a * h * 0.28, col.lightened(0.3), 1.3 * s)
			frame(ci, rect, edge, 1.2 * s)
		"haul":
			# A drone rack: two little drones docked nose-out, a hatch between them.
			_plate(ci, rect, base.darkened(0.1), s)
			bar(ci, c + Vector2(0, -h * 0.8), c + Vector2(0, h * 0.8), edge, 1.0 * s)
			for k in [-1.0, 1.0]:
				var dc := c + Vector2(k * h * 0.45, 0)
				disc(ci, dc, h * 0.3, col.darkened(0.15))
				dot(ci, dc + Vector2(0, -h * 0.18), 1.6 * s, Color(1.0, 0.9, 0.5, 0.6 + 0.4 * sin(t * 3.0 + k)))
			frame(ci, rect, edge, 1.2 * s)
		"conduit":
			# A bare junction: a plus of pipe, a gold cargo line and a blue fuel line.
			_plate(ci, rect, base.darkened(0.15), s)
			bar(ci, c + Vector2(-h, -h * 0.18), c + Vector2(h, -h * 0.18), Color(0.95, 0.75, 0.25, 0.75), 2.2 * s)
			bar(ci, c + Vector2(-h * 0.18, -h), c + Vector2(-h * 0.18, h), Color(0.95, 0.75, 0.25, 0.75), 2.2 * s)
			bar(ci, c + Vector2(-h, h * 0.18), c + Vector2(h, h * 0.18), Color(0.4, 0.75, 1.0, 0.7), 2.2 * s)
			bar(ci, c + Vector2(h * 0.18, -h), c + Vector2(h * 0.18, h), Color(0.4, 0.75, 1.0, 0.7), 2.2 * s)
			disc(ci, c, h * 0.3, base.lerp(col, 0.3))
			frame(ci, rect, edge.darkened(0.3), 1.0 * s)
		"bulkhead":
			# Braced girders: an X brace inside a heavy frame.
			_plate(ci, rect, base.lerp(col, 0.2).darkened(0.1), s)
			bar(ci, rect.position + Vector2(h, h) * 0.2, rect.end - Vector2(h, h) * 0.2, col.darkened(0.2), 2.5 * s)
			bar(ci, Vector2(rect.end.x, rect.position.y) + Vector2(-h, h) * 0.2, Vector2(rect.position.x, rect.end.y) + Vector2(h, -h) * 0.2, col.darkened(0.2), 2.5 * s)
			frame(ci, rect, edge, 2.5 * s)
			for k in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
				dot(ci, c + k * h * 0.82, 1.3 * s, col.lightened(0.3))
		"rangefinder":
			# A lens with crosshairs that slowly ranges in and out.
			_plate(ci, rect, base, s)
			var rr := h * (0.45 + 0.15 * sin(t * 1.7 + c.x * 0.05))
			ring(ci, c, rr, col, 1.5 * s)
			bar(ci, c + Vector2(-h * 0.8, 0), c + Vector2(h * 0.8, 0), Color(col, 0.6), 1.0 * s)
			bar(ci, c + Vector2(0, -h * 0.8), c + Vector2(0, h * 0.8), Color(col, 0.6), 1.0 * s)
			dot(ci, c, 1.5 * s, Color(1, 0.4, 0.3, 0.8))
			frame(ci, rect, edge, 1.2 * s)
		"coolant":
			# Radiator fins with coolant flowing through them.
			_plate(ci, rect, base, s)
			for i in 4:
				var x := c.x - h * 0.6 + i * h * 0.4
				bar(ci, Vector2(x, c.y - h * 0.7), Vector2(x, c.y + h * 0.7), Color(col, 0.85), 2.0 * s)
			var fy := c.y + h * 0.7 - fmod(t * 0.7 + c.x * 0.01, 1.0) * h * 1.4
			bar(ci, Vector2(c.x - h * 0.7, fy), Vector2(c.x + h * 0.7, fy), Color(0.8, 1.0, 1.0, 0.5), 1.5 * s)
			frame(ci, rect, edge, 1.2 * s)
		"overcharger":
			# A caged arc, crackling: it bites back when hit.
			_plate(ci, rect, base.darkened(0.1), s)
			frame(ci, rect.grow(-h * 0.25), Color(col, 0.6), 1.5 * s)
			var zig := PackedVector2Array()
			for k in 6:
				var y := c.y - h * 0.6 + k * h * 0.24
				var jx := (1.0 if k % 2 == 0 else -1.0) * h * 0.3 * (0.6 + 0.4 * sin(t * 23.0 + k + c.x))
				zig.append(Vector2(c.x + jx, y))
			bars(ci, zig, Color(1.0, 0.9, 0.6, 0.6 + 0.4 * sin(t * 31.0 + c.y)), 1.5 * s)
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				fill(ci, Rect2(c + k * h * 0.78 - Vector2(2, 2) * s, Vector2(4, 4) * s), Color(0.95, 0.75, 0.2, 0.8))
			frame(ci, rect, edge, 1.2 * s)
		"coupling":
			# Bus bars with power pulses running out to every face.
			_plate(ci, rect, base, s)
			for k in 4:
				var a := Vector2(0, -1).rotated(TAU * k / 4.0)
				bar(ci, c + a * h * 0.3, c + a * h, Color(col, 0.7), 2.0 * s)
				var q := fmod(t * 1.5 + k * 0.25, 1.0)
				dot(ci, c + a * h * (0.3 + 0.7 * q), 1.5 * s, Color(1, 1, 1, 0.8 * (1.0 - q)))
			disc(ci, c, h * 0.32, Color(col, 0.85))
			frame(ci, rect, edge, 1.2 * s)
		"injector":
			# A manifold of fuel lines feeding into a single nozzle.
			_plate(ci, rect, base, s)
			for k in [-0.5, 0.0, 0.5]:
				bar(ci, c + Vector2(h * k, -h * 0.7), c + Vector2(h * k * 0.3, h * 0.35), Color(col, 0.8), 1.8 * s)
			var ip := 0.5 + 0.5 * sin(t * 9.0 + c.x * 0.2)
			disc(ci, c + Vector2(0, h * 0.5), h * 0.28, Color(0.55, 0.75, 1.0, 0.3 + 0.5 * ip))
			frame(ci, rect, edge, 1.2 * s)
		"repair":
			_plate(ci, rect, base, s)
			fill(ci, Rect2(c.x - h * 0.2, c.y - h * 0.65, h * 0.4, h * 1.3), col)
			fill(ci, Rect2(c.x - h * 0.65, c.y - h * 0.2, h * 1.3, h * 0.4), col)
			frame(ci, rect, edge, 1.2 * s)
		_:
			# Turrets: a ring base and a barrel along `aim`.
			_plate(ci, rect, base, s)
			frame(ci, rect, edge.darkened(0.2), 1.2 * s)
			if Parts.rotatable(id):
				# A fixed mount: a bracket on the edge it faces.
				var md := ShipDesign.mount_dir(Vector2(0, -1), mount)
				var mp := Vector2(-md.y, md.x)
				bar(ci, c + md * h * 0.82 - mp * h * 0.55, c + md * h * 0.82 + mp * h * 0.55, edge.lightened(0.15), 2.0 * s)
			disc(ci, c, h * 0.62, base.lerp(col, 0.25))
			ring(ci, c, h * 0.62, col, 1.5 * s)
			var a := aim.normalized() if aim.length_squared() > 0.001 else Vector2(0, -1)
			var p := Vector2(-a.y, a.x)
			match id:
				"cannon":
					bar(ci, c, c + a * h * 1.35, col, 4.0 * s)
				"laser":
					bar(ci, c, c + a * h * 1.6, col, 2.5 * s)
					dot(ci, c + a * h * 1.6, 2.0 * s, Color(1, 0.8, 0.85))
				"flak":
					for k in [-1.0, 0.0, 1.0]:
						bar(ci, c + p * k * 3.5 * s, c + p * k * 3.5 * s + a * h * 1.1, col, 2.5 * s)
				"missile":
					for k in [-1.0, 1.0]:
						var b: Vector2 = c + p * k * 4.0 * s
						var tri := PackedVector2Array([b + a * h * 0.9, b + p * 2.5 * s - a * 3.0 * s, b - p * 2.5 * s - a * 3.0 * s])
						ci.draw_colored_polygon(tri, col)
				"pdc":
					for k in [-1.0, 1.0]:
						bar(ci, c + p * k * 2.0 * s, c + p * k * 2.0 * s + a * h * 1.2, col, 1.5 * s)
				"rocket":
					# A boxy pod of four tubes.
					var bx := PackedVector2Array([c + p * h * 0.55, c + p * h * 0.55 + a * h * 1.1, c - p * h * 0.55 + a * h * 1.1, c - p * h * 0.55])
					bar(ci, c, c + a * h * 1.1, Color(col, 0.35), h * 1.1)
					for k in [-0.3, 0.3]:
						dot(ci, c + p * h * k + a * h * 0.95, 2.0 * s, col)
					bx.append(bx[0])
					bars(ci, bx, col, 1.5 * s)
				"ion":
					# A stubby emitter with a crackling tip.
					bar(ci, c, c + a * h * 1.15, col, 3.5 * s)
					dot(ci, c + a * h * 1.2, 3.0 * s, Color(0.7, 0.9, 1.0, 0.6 + 0.4 * sin(t * 20.0 + c.x)))
				"railgun":
					# Twin rails with a charge coil between them.
					for k in [-1.0, 1.0]:
						bar(ci, c + p * k * 2.6 * s, c + p * k * 2.6 * s + a * h * 1.9, col, 1.8 * s)
					bar(ci, c + a * h * 0.5, c + a * h * 1.2, col.lightened(0.4), 1.2 * s)
				_:
					bar(ci, c, c + a * h, col, 3.0 * s)
			dot(ci, c, 2.5 * s, col.lightened(0.3))
	if dmg > 0.35:
		bar(ci, c + Vector2(-h * 0.7, -h * 0.2), c + Vector2(h * 0.1, h * 0.3), Color(0, 0, 0, 0.7), 1.5)
		bar(ci, c + Vector2(h * 0.1, h * 0.3), c + Vector2(h * 0.5, -h * 0.6), Color(0, 0, 0, 0.7), 1.5)


## A part seen from far off, in filled rects alone (one draw call for the lot):
## its plating, a block of its colour, its outline, and a barrel or a flame.
static func _draw_part_simple(ci: CanvasItem, id: String, c: Vector2, tint: Color, aim: Vector2, heat: float,
		hp: float, fill: float) -> void:
	var h := CELL * 0.5 - 1.0
	var rect := Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0)
	var dmg := 1.0 - clampf(hp, 0.0, 1.0)
	var base := hull_metal.lerp(Color(0.13, 0.08, 0.06), dmg * 0.85)
	var col: Color = Color(Parts.get_def(id).get("color", Color.WHITE)).lerp(Color(0.62, 0.6, 0.55), 0.3)
	fill(ci, rect, base)
	match id:
		"hull", "armor", "plate", "prow", "bulkhead":
			fill(ci, rect.grow(-h * 0.45), base.lerp(col, 0.3).lightened(0.08))
		"tank":
			disc(ci, c, h * 0.7, base.lerp(col, 0.45))
		"cargo":
			var inner := rect.grow(-h * 0.25)
			fill(ci, inner, base.lerp(col, 0.4))
			if fill > 0.0:
				var top := inner.end.y - inner.size.y * fill
				fill(ci, Rect2(inner.position.x, top, inner.size.x, inner.end.y - top), Color(1.0, 0.75, 0.3, 0.8))
		"engine":
			fill(ci, Rect2(c.x - h * 0.6, c.y - h * 0.4, h * 1.2, h * 1.4), Color(0.1, 0.1, 0.11))
			if heat > 0.05:
				fill(ci, Rect2(c.x - h * 0.5, c.y + h, h, h * (1.4 + 2.2 * minf(heat, 1.5))), Color(0.6, 0.78, 1.0, 0.75))
		"bridge":
			fill(ci, rect.grow(-h * 0.35), tint.lerp(Color(1, 0.95, 0.8), 0.4))
		_:
			fill(ci, rect.grow(-h * 0.4), col)
			if Parts.get_def(id).has("weapon"):
				var a := aim.normalized() if aim.length_squared() > 0.001 else Vector2(0, -1)
				bar(ci, c, c + a * h * 1.4, col, 4.0)
	frame(ci, rect, SEAM.lerp(tint, 0.5), 1.5)


## The rotation that maps ship-local px to world for a heading vector f.
static func heading_angle(f: Vector2) -> float:
	return atan2(f.x, -f.y)


## Draws a whole simulated ship in world coordinates.
static func draw_ship(ci: CanvasItem, s: SimShip, t: float, flash: float = 0.0) -> void:
	var tint := team_tint(s.team, s.kind, s.owner, s.faction)
	var ang := heading_angle(s.f)
	xf = Transform2D(ang, s.pos)
	ci.draw_set_transform_matrix(xf)
	var right := VMath.right_of(s.f)
	var heat := clampf(s.thrust, 0.0, 1.0) if s.burning else 0.0
	if s.boost and heat > 0.0:
		heat = 1.5
	hull_metal = METAL
	if s.team != 0 and s.faction != "" and FACTION_METAL.has(s.faction):
		hull_metal = FACTION_METAL[s.faction]
	elif s.kind == "boss":
		hull_metal = Color(0.15, 0.14, 0.14)
	elif s.kind == "civilian":
		hull_metal = Color(0.28, 0.27, 0.24)
	elif s.kind == "wreck":
		hull_metal = Color(0.12, 0.115, 0.11)
	var simple := CELL * screen_scale < SIMPLE_PX
	# A soft glow under the hull.
	for c in s.cells:
		var l := (Vector2(c) - s.com) * CELL
		fill(ci, Rect2(l - Vector2(CELL, CELL) * 0.62, Vector2(CELL, CELL) * 1.24), Color(tint, 0.06))
	# Scrap aboard fills the holds one after another, front to back.
	var fills := {}
	if s.scrap > 0 or not s.salvage.is_empty():
		var holds: Array = []
		for c in s.cells:
			if s.cells[c].id == "cargo":
				holds.append(c)
		holds.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		var left := float(SimWorld.hold_used(s))
		var each := float(Parts.get_def("cargo").get("hold", 30))
		for c in holds:
			fills[c] = clampf(left / each, 0.0, 1.0)
			left -= each
	for c in s.cells:
		var cell: Dictionary = s.cells[c]
		var l := (Vector2(c) - s.com) * CELL
		var aim_w: Vector2 = cell.aim
		var aim_l := Vector2(aim_w.dot(right), -aim_w.dot(s.f))
		if simple:
			_draw_part_simple(ci, cell.id, l, tint, aim_l, heat, float(cell.hp) / float(cell.max), float(fills.get(c, 0.0)))
		else:
			draw_part(ci, cell.id, l, tint, t, aim_l, heat, float(cell.hp) / float(cell.max), CELL, float(fills.get(c, 0.0)), int(cell.get("rot", 0)))
	if flash > 0.0:
		for c in s.cells:
			var l := (Vector2(c) - s.com) * CELL
			fill(ci, Rect2(l - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL)), Color(1, 1, 1, flash * 0.5))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	xf = Transform2D.IDENTITY
	hull_metal = METAL
	var smax: float = s.stats.get("shield", 0.0)
	if smax > 0.0 and s.shield > 0.5:
		var a := 0.08 + 0.25 * s.shield / smax
		ring(ci, s.pos, s.radius + 6.0, Color(0.4, 0.7, 1.0, a + flash * 0.4), 2.0)
		disc(ci, s.pos, s.radius + 6.0, Color(0.4, 0.7, 1.0, a * 0.15))


## Draws a design (no simulation state) centred at `center`, for menus and the shipyard.
static func draw_design(ci: CanvasItem, cells: Dictionary, center: Vector2, scale: float, t: float, team := 0) -> void:
	var com := ShipDesign.center_of_mass(cells)
	var tint := team_tint(team)
	for c in cells:
		var l := center + (Vector2(c) - com) * CELL * scale
		draw_part(ci, cells[c], l, tint, t, Vector2(0, -1), 0.0, 1.0, CELL * scale)
