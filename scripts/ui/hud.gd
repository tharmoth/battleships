## The in-flight display: bars, scrap, radar, markers at the screen edge and messages.
class_name Hud
extends Control

const RADAR_RANGE := 3200.0

var world: SimWorld
var view: WorldView
var me: int = 0
var font: Font
var messages: Array = []
var t: float = 0.0
var help_time: float = 14.0
var _dock_ship := -1
var _left_ring := false
## Docking would do something now (been out, or carrying scrap or a tow).
var dock_worth := false
var victory_time: float = -1.0
var hint := ""
## The autopilot's status line, or "".
var autopilot := ""
var goals: Goals = null
var goal_flash: float = 0.0
## Red at the screen edges when your ship is hit; fades fast.
var hurt := 0.0
var map: MapView = null
## Marks captains have pinged: [pos, who, colour, seconds left].
var pings: Array = []
## Where the top-left panels end, so edge markers keep clear of them.
var panels_bottom := 215.0
## Touch controls are in use: hints talk about thumbs, not keys.
var touch := false
## The ΔV layout (WASD thrusters, Q/E turn) rather than twin-stick: the hint says so.
var classic := true
## Radio chatter, bottom left: [callsign, text, colour, age in seconds].
var comms: Array = []
## A room's name across the middle of the screen as you arrive: [title, line, age].
var _banner: Array = []


func _ready() -> void:
	font = ThemeDB.fallback_font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func banner(title: String, line: String) -> void:
	_banner = [title, line, 0.0]


## The last fuel alarm (SimWorld.fuel_state level) and when it went off: the big
## banner shows for a while after each new level, then a smaller line stays.
var _fuel_level := 0
var _fuel_t := -100.0
const FUEL_BANNER_TIME := 8.0


func fuel_alert(level: int) -> void:
	_fuel_level = level
	_fuel_t = t


func message(text: String, col := Color(0.88, 0.86, 0.8), life := 4.0) -> void:
	messages.append([text, col, life])
	if messages.size() > 6:
		messages.pop_front()


## A line on the comms feed. It types itself out, then fades.
func comm(callsign: String, text: String, col: Color) -> void:
	comms.append([callsign, text, col, 0.0])
	if comms.size() > 4:
		comms.pop_front()


func _process(delta: float) -> void:
	var pt := Probe.t()
	_process_body(delta)
	Probe.add("proc.hud", pt)


func _process_body(delta: float) -> void:
	t += delta
	for c in comms:
		c[3] += delta
	comms = comms.filter(func(c): return c[3] < 11.0)
	# The controls hint waits for the first launch: it doesn't run out behind the shipyard.
	if visible and world != null and world.player_ship(me) != null:
		help_time -= delta
	# Fresh off the clamps the ship sits inside the ring: no "dock" nag until it has
	# been out, or has something to bring in. Tracked here so it runs under the map too.
	var ds: SimShip = world.player_ship(me) if world != null else null
	if ds != null:
		if ds.id != _dock_ship:
			_dock_ship = ds.id
			_left_ring = false
		if ds.pos.length() > SimWorld.DOCK_RADIUS + 120.0:
			_left_ring = true
		dock_worth = (_left_ring or ds.scrap > 0 or ds.tow >= 0 or not ds.salvage.is_empty()) and not (world.arena and SimArena.left(world) > 0)
	goal_flash -= delta
	if not _banner.is_empty():
		_banner[2] += delta
		if _banner[2] > 6.0:
			_banner = []
	hurt = maxf(0.0, hurt - delta * 2.5)
	for pg in pings:
		pg[3] -= delta
	pings = pings.filter(func(pg): return pg[3] > 0.0)
	var i := messages.size() - 1
	while i >= 0:
		messages[i][2] -= delta
		if messages[i][2] <= 0.0:
			messages.remove_at(i)
		i -= 1
	queue_redraw()


func _bar(pos: Vector2, w: float, frac: float, col: Color, label: String) -> void:
	# A segmented gauge, like an old instrument panel.
	var segs := 20
	var sw := w / segs
	var lit := clampf(frac, 0.0, 1.0) * segs
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(w + 3, 16)), Color(0, 0, 0, 0.55))
	for i in segs:
		var a := clampf(lit - i, 0.0, 1.0)
		var r := Rect2(pos + Vector2(i * sw, 0), Vector2(sw - 2, 12))
		draw_rect(r, Color(col, 0.12))
		if a > 0.0:
			draw_rect(r, Color(col, 0.3 + 0.7 * a))
	draw_string(font, pos + Vector2(w + 8, 11), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.88, 0.86, 0.8))


func _to_screen(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * p


func _draw() -> void:
	var pt := Probe.t()
	_paint()
	Probe.add("draw.hud", pt)


func _paint() -> void:
	if world == null:
		return
	var size := get_viewport_rect().size
	if hurt > 0.01:
		for i in 8:
			var a := hurt * 0.22 * (1.0 - i / 8.0)
			ShipArt.frame(self, Rect2(Vector2(i * 6, i * 6), size - Vector2(i * 12, i * 12)), Color(1.0, 0.1, 0.05, a), 6.0)
	var s := world.player_ship(me)
	var pl: Dictionary = world.players[me]
	# Status panel.
	var x := 16.0
	var y := 16.0
	draw_rect(Rect2(x - 8, y - 8, 300, 138), Color(0.02, 0.04, 0.08, 0.7))
	ShipArt.frame(self, Rect2(x - 8, y - 8, 300, 138), Color(0.45, 0.8, 0.78, 0.35), 1.0)
	if s != null:
		_bar(Vector2(x, y), 160, s.hp_fraction(), Color(0.55, 0.85, 0.55).lerp(Color(1.0, 0.35, 0.3), clampf(1.0 - s.hp_fraction() * 2.0, 0.0, 1.0)), "HULL %d%%" % int(s.hp_fraction() * 100))
		var cap: float = maxf(1.0, s.stats.cap)
		_bar(Vector2(x, y + 20), 160, s.energy / cap, Color(0.96, 0.72, 0.3), "ENERGY %d" % int(s.energy))
		var sm: float = s.stats.shield
		if sm > 0.0:
			var stormy := world.storm_at_pos(s.pos)
			_bar(Vector2(x, y + 40), 160, s.shield / sm, Color(0.6, 0.55, 1.0) if stormy else Color(0.45, 0.8, 0.85), "SHIELD DOWN: STORM" if stormy and s.shield < sm * 0.5 else "SHIELD %d" % int(s.shield))
		else:
			draw_string(font, Vector2(x, y + 51), "no shield", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.5, 0.55, 0.65))
		# Reaction mass, as the velocity change it still buys at this mass.
		var fcap := float(s.stats.get("fuel", 0.0))
		var burn := float(s.stats.get("burn", 0.0))
		if fcap > 0.0 and burn > 0.0:
			var ff := s.fuel / fcap
			var fcol := Color(0.55, 0.8, 0.85)
			var flabel := "FUEL  Δv %.1f km/s" % (SimWorld.dv_left(s) / 1000.0)
			if s.fuel <= 0.0:
				fcol = Color(1.0, 0.35, 0.3, 0.6 + 0.4 * sin(t * 6.0))
				flabel = "FUEL DRY: bridge jets only"
			elif world.fuel_state(s) > 0:
				var bingo := world.fuel_state(s) == 2
				fcol = Color(1.0, 0.35 if bingo else 0.55, 0.3, 0.7 + 0.3 * sin(t * (8.0 if bingo else 5.0)))
				flabel += "  BINGO" if bingo else "  LOW"
			_bar(Vector2(x, y + 60), 160, ff, fcol, flabel)
		elif burn <= 0.0:
			var why := "no fuel line to the engines: bridge jets only" if int(s.stats.get("unfed_engines", 0)) > 0 else "no engines"
			draw_string(font, Vector2(x, y + 71), why, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.55, 0.4) if int(s.stats.get("unfed_engines", 0)) > 0 else Color(0.5, 0.55, 0.65))
		var hold := int(s.stats.get("hold", 0))
		var used := SimWorld.hold_used(s)
		var cargo_text := "CARGO  %d / %d" % [used, hold]
		if not s.salvage.is_empty():
			cargo_text += "  (%s)" % _count(s.salvage.size(), "part")
		if hold > 0 and used >= hold:
			cargo_text += "  FULL"
		var tw := world.get_ship(s.tow) if s.tow >= 0 else null
		if tw != null:
			cargo_text += "  + TOW ~%d" % SimWorld.salvage_value(tw, "crane" in world.upgrades)
		var full := hold > 0 and used >= hold
		draw_string(font, Vector2(x, y + 96), cargo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			Color(1.0, 0.55, 0.3, 0.7 + 0.3 * sin(t * 5.0)) if full else Color(1.0, 0.85, 0.35))
	draw_string(font, Vector2(x, y + 118), "BANKED %d scrap" % world.bank, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.8, 0.85, 0.9))
	if goals != null and goals.text(world) != "":
		var gy := y + 140.0
		var gt := goals.text(world)
		var lines := _wrap(gt, 270.0, 13)
		var h := 26.0 + lines.size() * 17.0
		var glow := clampf(goal_flash, 0.0, 1.0)
		draw_rect(Rect2(x - 8, gy, 300, h), Color(0.02, 0.04, 0.08, 0.7).lerp(Color(0.3, 0.25, 0.05, 0.8), glow))
		ShipArt.frame(self, Rect2(x - 8, gy, 300, h), Color(1.0, 0.85, 0.35, 0.35 + 0.5 * glow), 1.0)
		var head := "GOAL  %d / %d" % [goals.step + 1, Goals.STEPS.size()] if goals.step < Goals.STEPS.size() else "HUNT  ·  %d DREADNOUGHT%s DOWN" % [world.boss_level, "" if world.boss_level == 1 else "S"]
		if world.arena:
			head = "ARENA  ·  WAVE %d  ·  %d SHIP%s LEFT" % [world.wave, world.lives, "" if world.lives == 1 else "S"]
		draw_string(font, Vector2(x, gy + 17), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.35, 0.8))
		for i in lines.size():
			draw_string(font, Vector2(x, gy + 35 + i * 17), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.9, 0.88, 0.82))
		panels_bottom = gy + h
	else:
		panels_bottom = y + 132.0
	_draw_job(x, panels_bottom + 6.0)
	# Location.
	var pos := s.pos if s != null else Vector2.ZERO
	var tier := world.danger_at(pos)
	var dname: String = SimWorld.DANGER[mini(int(tier), SimWorld.DANGER.size() - 1)]
	var loc := "%.1f km from home   ·   Danger: %s" % [pos.length() / 1000.0, dname]
	if world.rooms_on:
		var rr := SimRooms.room_of(pos)
		if rr == SimRooms.HOME:
			loc = "Home   ·   Danger: %s" % dname
		else:
			loc = "%s   ·   %s   ·   Danger: %s" % [SimRooms.name(world.seed_value, rr), SimRooms.THEMES[SimRooms.theme(world, rr)].name, dname]
		if SimRooms.can_jump_home(world, me):
			loc += "   ·   JUMP BEACON READY (autopilot)"
	if world.arena:
		loc = "Arena   ·   wave %d" % world.wave
		tier = SimArena.tier(maxi(world.wave, 1))
	if s == null:
		loc = "Escape pod   ·   heading home"
	elif pos.length() < SimWorld.SAFE_RADIUS:
		loc = "Station space   ·   RAID IN PROGRESS" if not world.raid.is_empty() else "Station space   ·   Safe"
	elif pos.length() > SimWorld.SAFE_RADIUS + 600.0 and not world.arena:
		var sc := Vector2i(int(floor(pos.x / SimWorld.SECTOR)), int(floor(pos.y / SimWorld.SECTOR)))
		loc += "   ·   %s space" % EnemyDesigner.FACTIONS[world.faction_at(sc)].name
		if world.nebula_at(sc):
			loc += "   ·   NEBULA: sensors degraded"
		elif world.storm_at(sc):
			loc += "   ·   ION STORM: shields fail"
		elif world.has_graveyard(sc):
			loc += "   ·   Ship graveyard"
	# Centred, but never under the status panel: slide right, then shrink if need be.
	var fs := 15
	var lw := font.get_string_size(loc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var lx := maxf(size.x * 0.5 - lw * 0.5, 324.0)
	if lx + lw > size.x - 12.0:
		fs = 13
		lw = font.get_string_size(loc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		lx = maxf(324.0, size.x - 12.0 - lw)
	var dcol := Color(0.6, 1.0, 0.8).lerp(Color(1.0, 0.35, 0.3), clampf(tier / 5.0, 0.0, 1.0))
	draw_string(font, Vector2(lx, 26), loc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, dcol)
	# Messages.
	for i in messages.size():
		var m: Array = messages[i]
		var a := clampf(m[2], 0.0, 1.0)
		var w := font.get_string_size(m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(font, Vector2(size.x * 0.5 - w * 0.5, 120 + i * 26), m[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(m[1], a))
	if s != null:
		_draw_markers(s, size)
		_draw_radar(s, size)
		_draw_boss_bar(s, size)
		if world.arena and s.pos.length() < SimWorld.DOCK_RADIUS * 2.2 and SimArena.left(world) > 0:
			_center_text(size.y * 0.68, "Clamps locked until the wave is clear", 16, Color(1.0, 0.8, 0.4, 0.65))
		elif s.pos.length() < SimWorld.DOCK_RADIUS and not touch and dock_worth:
			_center_text(size.y * 0.68, "Press %s to dock" % Keys.of("dock"), 22, Color(0.45, 0.92, 0.86, 0.7 + 0.3 * sin(t * 5.0)))
		elif s.pos.length() < SimWorld.DOCK_RADIUS * 2.2 and s.scrap > 0:
			_center_text(size.y * 0.68, "Fly into the ring to dock and bank your scrap", 16, Color(0.45, 0.92, 0.86, 0.6))
	if s != null:
		var danger_k := danger_level(s)
		if danger_k > 0.0:
			var pulse := 0.55 + 0.45 * sin(t * 7.0)
			for i in 10:
				var inset := float(i) * 5.0
				ShipArt.frame(self, Rect2(inset, inset, size.x - inset * 2.0, size.y - inset * 2.0),
					Color(1.0, 0.1, 0.08, 0.22 * danger_k * pulse * (1.0 - float(i) / 10.0)), 5.0)
			if danger_k > 0.5:
				_center_text(size.y * 0.3, "HULL CRITICAL: get out of there", 18, Color(1.0, 0.4, 0.35, 0.6 + 0.4 * pulse))
		_draw_fuel_warning(s, size)
	if pl.state == "dead":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0, 0, 0.35))
		_center_text(size.y * 0.42, "SHIP LOST", 44, Color(1.0, 0.4, 0.35))
		if world.arena:
			_center_text(size.y * 0.42 + 44, "Your escape pod is heading home. The cargo you carried is floating where you fell.", 16, Color(1, 0.85, 0.8))
		else:
			_center_text(size.y * 0.42 + 44, "Your escape pod is heading home. The yard will hand you a starter ship,", 16, Color(1, 0.85, 0.8))
			_center_text(size.y * 0.42 + 66, "or buy your old one back with banked scrap. Your cargo floats where you fell.", 16, Color(1, 0.85, 0.8))
	if help_time > 0.0 and s != null:
		var a := clampf(help_time, 0.0, 1.0) * 0.85
		var lines := ["Left thumb fly   ·   Right thumb aim and fire   ·   Hold BOOST to sprint" if touch else
			("WASD thrusters   ·   Q/E turn   ·   Shift main engine   ·   Space fire at the mouse" if classic else
			"WASD fly   ·   Mouse aim   ·   Left click fire   ·   Shift boost"),
			("LOCK the nearest chunk and push forward: it comes into your intake.  HELM, then tap to point or drag a velocity.  STOP stops." if touch else
			("Click a chunk to lock it, hold W: it flies into your intake.  Left-drag sets your velocity, right button points the ship.  X stops." if classic else
			"R locks a chunk, hold W: it flies into your intake.  Right click points the ship, right-drag sets your velocity.  X stops."))]
		# A dark band behind the hint so station labels and wreckage don't show through.
		var bw := 0.0
		for l in lines:
			bw = maxf(bw, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x)
		draw_rect(Rect2(Vector2(size.x * 0.5 - bw * 0.5 - 16.0, size.y - 140.0), Vector2(bw + 32.0, 52.0)), Color(0.01, 0.015, 0.03, a * 0.7))
		for i in lines.size():
			_center_text(size.y - 120 + i * 22, lines[i], 15, Color(0.88, 0.86, 0.8, a))
	if hint != "":
		_center_text(size.y - 40, hint, 14, Color(0.7, 0.8, 0.9, 0.8))
	if autopilot != "":
		_center_text(size.y - 62, autopilot, 14, Color(0.6, 1.0, 0.75, 0.6 + 0.25 * sin(Time.get_ticks_msec() * 0.004)))
	_draw_comms(size)
	if not _banner.is_empty() and s != null:
		var age: float = _banner[2]
		var alpha := clampf(age * 2.5, 0.0, 1.0) * clampf((6.0 - age) / 1.2, 0.0, 1.0)
		var by := size.y * 0.24
		draw_rect(Rect2(0, by - 34, size.x, 62), Color(0.0, 0.02, 0.04, 0.45 * alpha))
		_center_text(by, str(_banner[0]).to_upper(), 24, Color(0.75, 0.95, 1.0, alpha))
		_center_text(by + 22, str(_banner[1]), 14, Color(0.75, 0.85, 0.9, 0.85 * alpha))
	if victory_time >= 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.08, 0, 0.3))
		_center_text(size.y * 0.35, SimWorld.boss_name(world.boss_level - 1).to_upper() + " DESTROYED", 46, Color(1.0, 0.85, 0.35))
		_center_text(size.y * 0.35 + 46, "The sector is yours, Captain, for now. Something bigger heard that. Bank your scrap and refit.", 17, Color(1, 0.95, 0.8))
		var tt: Dictionary = world.totals
		var mins := int(tt.get("flight_ticks", world.tick)) / 3600
		var stats := "%s destroyed   ·   %d scrap salvaged   ·   %s   ·   %s lost   ·   %dh %02dm in flight" % [
			_count(int(tt.kills), "ship"), tt.scrap, _count(int(tt.blueprints), "blueprint"), _count(int(tt.deaths), "ship"), mins / 60, mins % 60]
		_center_text(size.y * 0.35 + 82, stats, 15, Color(1, 0.85, 0.5, 0.9))


func _draw_comms(size: Vector2) -> void:
	if comms.is_empty():
		return
	var x := 16.0
	var y := size.y - 18.0 - 18.0 * (comms.size() - 1)
	if touch:
		y -= 150.0
	for c in comms:
		var age: float = c[3]
		var a := clampf(11.0 - age, 0.0, 1.0)
		var shown := mini(str(c[1]).length(), int(age * 45.0))
		var head := "[%s] " % c[0]
		var hw := font.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_rect(Rect2(x - 6, y - 13, hw + font.get_string_size(c[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14, 17), Color(0, 0, 0, 0.45 * a))
		draw_string(font, Vector2(x, y), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(c[2], 0.85 * a))
		var body: String = str(c[1]).substr(0, shown) + ("_" if shown < str(c[1]).length() and fmod(t * 6.0, 1.0) < 0.5 else "")
		draw_string(font, Vector2(x + hw, y), body, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.86, 0.84, 0.78, 0.85 * a))
		y += 18.0


static func _count(n: int, noun: String) -> String:
	return "%d %s%s" % [n, noun, "" if n == 1 else "s"]


## Low fuel: a big banner (and a glow round the screen edge) when the level gets
## worse, then a smaller reminder for as long as it lasts. Quiet in the dock ring.
func _draw_fuel_warning(s: SimShip, size: Vector2) -> void:
	var level := world.fuel_state(s)
	if level == 0 or s.pos.length() < SimWorld.DOCK_RADIUS * 1.5:
		return
	var left := SimWorld.dv_left(s) / 1000.0
	var need := world.dv_home(s) / 1000.0
	var big := t - _fuel_t < FUEL_BANNER_TIME and _fuel_level >= level
	var speed := 4.0 if level == 1 else 7.0
	var pulse := 0.6 + 0.4 * sin(t * speed)
	var col := Color(1.0, 0.72, 0.3) if level == 1 else Color(1.0, 0.35, 0.3)
	var title: String = ["", "LOW FUEL: TURN BACK", "BINGO FUEL: NOT ENOUGH TO GET HOME", "OUT OF FUEL"][level]
	var home := "AUTO flies you home" if touch else "H: autopilot home"
	var sub: String = ["",
		"Δv %.1f km/s left, about %.1f km/s to get home  ·  %s" % [left, need, home],
		"Δv %.1f of the %.1f km/s it takes  ·  head home now and coast, or scoop ice (pale blue rocks)" % [left, need],
		"Drifting: only cold-gas jets left  ·  scoop ice, or pause and abandon ship"][level]
	if big or level >= 2:
		# Glow round the edge, like the hull alarm but in the fuel's colour.
		var k := 1.0 if big else 0.5
		for i in 6:
			var inset := float(i) * 6.0
			ShipArt.frame(self, Rect2(inset, inset, size.x - inset * 2.0, size.y - inset * 2.0),
				Color(col.r, col.g * 0.8, col.b * 0.5, 0.16 * k * pulse * (1.0 - float(i) / 6.0)), 6.0)
	if big:
		var y := size.y * 0.75
		var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var w := maxf(tw, sw) + 48.0
		var box := Rect2(size.x * 0.5 - w * 0.5, y - 34.0, w, 66.0)
		draw_rect(box, Color(0.05, 0.02, 0.02, 0.72))
		ShipArt.frame(self, box, Color(col.r, col.g, col.b, 0.5 + 0.5 * pulse), 2.0)
		_center_text(y, title, 28, Color(col.r, col.g, col.b, pulse))
		_center_text(y + 22.0, sub, 15, Color(1.0, 0.9, 0.85, 0.9))
	else:
		_center_text(size.y * 0.79, "%s  ·  Δv %.1f / %.1f km/s home" % [title, left, need], 15, Color(col.r, col.g, col.b, 0.55 + 0.35 * pulse))


func _center_text(y: float, text: String, fs: int, col: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(get_viewport_rect().size.x * 0.5 - w * 0.5 + 1, y + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, col.a * 0.7))
	draw_string(font, Vector2(get_viewport_rect().size.x * 0.5 - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## The station's posted job, under the goal panel.
func add_ping(at: Vector2, who: String, col: Color) -> void:
	pings.append([at, who, col, 8.0])
	if pings.size() > 6:
		pings.pop_front()


func _draw_job(x: float, jy: float) -> void:
	var c: Dictionary = world.contract
	if c.is_empty() or (goals != null and goals.step < 1):
		return
	var done := int(c.have) >= int(c.need)
	var body := SimWorld.contract_text(c)
	if int(c.need) > 1:
		body += "   %d / %d" % [int(c.have), int(c.need)]
	if done:
		body = "Done! Dock at the station to collect."
	var h := 44.0
	var gold := Color(1.0, 0.85, 0.35)
	var edge := Color(0.62, 0.78, 0.8)
	draw_rect(Rect2(x - 8, jy, 300, h), Color(0.02, 0.04, 0.08, 0.7) if not done else Color(0.12, 0.1, 0.02, 0.8))
	ShipArt.frame(self, Rect2(x - 8, jy, 300, h), (gold if done else edge) * Color(1, 1, 1, 0.4), 1.0)
	draw_string(font, Vector2(x, jy + 16), "STATION JOB  ·  PAYS %d SCRAP" % SimContracts.payout(world), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, (gold if done else edge) * Color(1, 1, 1, 0.85))
	draw_string(font, Vector2(x, jy + 34), body, HORIZONTAL_ALIGNMENT_LEFT, 285, 13, gold if done else Color(0.9, 0.88, 0.82))
	panels_bottom = jy + h


var _marker_boxes: Array[Rect2] = []


## Returns false when the target is on screen and needs no marker.
func _edge_marker(target: Vector2, size: Vector2, col: Color, label: String) -> bool:
	var sp := _to_screen(target)
	var rect := Rect2(Vector2(40, 40), size - Vector2(80, 80))
	var radar := Rect2(size - Vector2(230, 230), Vector2(230, 230))
	# On screen (even near the edge): the thing itself is visible, no arrow needed.
	if Rect2(Vector2(8, 8), size - Vector2(16, 16)).has_point(sp):
		return false
	var c := size * 0.5
	var d := sp - c
	var k := minf(absf((rect.size.x * 0.5) / maxf(absf(d.x), 0.001)), absf((rect.size.y * 0.5) / maxf(absf(d.y), 0.001)))
	var p := c + d * k
	if radar.has_point(p):
		p.x = minf(p.x, radar.position.x)
	# Keep clear of the status and goal panels in the top-left corner.
	var panel := Rect2(Vector2.ZERO, Vector2(330, panels_bottom + 12.0))
	if panel.has_point(p):
		if absf(d.x) * panel.size.y > absf(d.y) * panel.size.x:
			p.y = maxf(p.y, panel.end.y)
		else:
			p.x = maxf(p.x, panel.end.x)
	# Clear of the comms log in the bottom-left corner too.
	if not comms.is_empty():
		var log_top := size.y - 32.0 - 18.0 * float(comms.size()) - (150.0 if touch else 0.0)
		if p.x < 580.0 and p.y > log_top:
			p.y = log_top
	var dir := d.normalized()
	var tri := PackedVector2Array([p + dir * 12.0, p - dir * 6.0 + dir.orthogonal() * 8.0, p - dir * 6.0 - dir.orthogonal() * 8.0])
	draw_colored_polygon(tri, col)
	if label == "":
		return true
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	# Set the label in from the arrow by its own half-width on the side edges.
	var at := p - Vector2(dir.x * (w * 0.5 + 22.0), dir.y * 22.0) - Vector2(w * 0.5, -4)
	# Step labels that would land on one another further in from the edge.
	for i in 5:
		var box := Rect2(at - Vector2(2, 12), Vector2(w + 4, 16))
		var hit := false
		for r in _marker_boxes:
			if r.intersects(box):
				hit = true
				break
		if not hit:
			break
		if i == 4:
			break
		at += Vector2(0, 16) if dir.y < 0.0 else Vector2(0, -16)
	_marker_boxes.append(Rect2(at - Vector2(2, 12), Vector2(w + 4, 16)))
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	return true


func _draw_markers(s: SimShip, size: Vector2) -> void:
	_marker_boxes.clear()
	# Velocity vector: where the ship is actually drifting, and how fast.
	var spd := s.vel.length()
	if spd > 40.0:
		var zoom := view.camera.zoom.x if view != null and view.camera != null else 1.0
		var c := _to_screen(s.pos)
		var r := (s.radius + 26.0) * zoom
		var pv := c + s.vel / spd * r
		var col := Color(0.45, 0.8, 0.78, clampf(spd / 300.0, 0.25, 0.7))
		draw_arc(pv, 5.0, 0.0, TAU, 12, col, 1.5)
		for k in 3:
			var d := Vector2.from_angle(s.vel.angle() + PI * 0.5 * (k - 1))
			draw_line(pv + d * 5.0, pv + d * 9.0, col, 1.5)
		draw_string(font, pv + Vector2(10, 4), "%d m/s" % int(spd), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(col, col.a * 0.8))
	if world.rooms_on:
		_draw_room_markers(s, size)
	else:
		_edge_marker(Vector2.ZERO, size, Color(0.45, 0.92, 0.86, 0.85), "HOME %.1fkm" % (s.pos.length() / 1000.0))
	if not world.boss_defeated and not world.rooms_on:
		var d := (world.boss_pos - s.pos).length()
		_edge_marker(world.boss_pos, size, Color(1.0, 0.55, 0.2, 0.7), "??? %.1fkm" % (d / 1000.0))
	for p in world.pickups:
		if p.kind == "blueprint" and (p.pos - s.pos).length() < 2500.0:
			_edge_marker(p.pos, size, Color(0.45, 0.92, 0.86), "BLUEPRINT")
	for pg in pings:
		var pp: Vector2 = pg[0]
		var pc: Color = pg[2]
		var psp := _to_screen(pp)
		if Rect2(Vector2.ZERO, size).has_point(psp):
			var ring := 10.0 + 8.0 * fmod(t * 2.0, 1.0)
			draw_arc(psp, ring, 0.0, TAU, 20, Color(pc, 0.9), 2.0)
			draw_string(font, psp + Vector2(-60, -18), "PING · " + str(pg[1]), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, pc)
		else:
			_edge_marker(pp, size, Color(pc, 0.9), "PING %.1fkm" % ((pp - s.pos).length() / 1000.0))
	if map != null and map.waypoint != Vector2.INF:
		var wd := (map.waypoint - s.pos).length()
		if wd < 160.0:
			map.waypoint = Vector2.INF
			message("Waypoint reached.", Color(0.6, 1.0, 0.6), 2.0)
		else:
			var wr := _route(s, map.waypoint)
			_edge_marker(wr[0], size, Color(0.6, 1.0, 0.6, 0.9), "WAYPOINT %s" % wr[1])
			var wsp := _to_screen(map.waypoint)
			if Rect2(Vector2.ZERO, size).has_point(wsp):
				draw_arc(wsp, 14.0, 0.0, TAU, 20, Color(0.6, 1.0, 0.6, 0.7), 2.0)
	var c: Dictionary = world.contract
	if (c.get("kind", "") == "beacon" or c.get("kind", "") == "escort") and int(c.have) < int(c.need):
		var bp := Vector2(float(c.x), float(c.y))
		var br := _route(s, bp)
		_edge_marker(br[0], size, Color(0.62, 0.78, 0.8, 0.9), "%s %s" % ["BEACON" if c.kind == "beacon" else "JUMP POINT", br[1]])
	var esc := world.get_ship(int(world.escort.get("civ", -1)))
	if esc != null:
		_edge_marker(esc.pos, size, ShipArt.CIVILIAN_TINT, "ESCORT %.1fkm" % ((esc.pos - s.pos).length() / 1000.0))
	# Your hired merc, when they've strayed off screen.
	for o in world.ships:
		if o.kind == "wingman" and int(o.ai.get("leader", -1)) == me:
			_edge_marker(o.pos, size, Color(ShipArt.WINGMAN_TINT, 0.85), "%s %.1fkm" % [o.name.to_upper(), (o.pos - s.pos).length() / 1000.0])
	# Cargo you lost: one marker for the pile.
	for p in world.pickups:
		if p.lost:
			_edge_marker(p.pos, size, Color(1.0, 0.85, 0.35), "LOST CARGO %.1fkm  %d:%02d" % [(p.pos - s.pos).length() / 1000.0, int(p.ttl) / 60, int(p.ttl) % 60])
			break
	# Wanted aces whose lairs are near.
	for i in world.ace_pos.size():
		var ap: Vector2 = world.ace_pos[i]
		for o in world.ships:
			if o.ace == i:
				ap = o.pos
		var ad := (ap - s.pos).length()
		if not (i in world.aces_dead) and ad < 2000.0:
			_edge_marker(ap, size, Color(1.0, 0.82, 0.3, 0.85), "WANTED %.1fkm" % (ad / 1000.0))
	# Enemies hunting us from off screen, and derelicts worth a look.
	var scan := 2.0 if "scanner" in world.upgrades else 1.0
	# A graveyard is a handful of hulks: name only the nearest one, mark the rest.
	var wrecks: Array = []
	for o in world.ships:
		if o.kind == "wreck" and (o.pos - s.pos).length() < 2200.0 * scan:
			wrecks.append(o)
	wrecks.sort_custom(func(a, b): return (a.pos - s.pos).length_squared() < (b.pos - s.pos).length_squared())
	var named := false
	for o in wrecks:
		if _edge_marker(o.pos, size, Color(0.7, 0.7, 0.75, 0.75), "" if named else "DERELICT"):
			named = true
	for o in world.ships:
		if o.kind == "outpost" and (o.pos - s.pos).length() < 2200.0 * scan:
			_edge_marker(o.pos, size, Color(1.0, 0.5, 0.35, 0.8), "OUTPOST")
		if o.team == 1 and o.ai.get("target", -1) == s.id and (o.pos - s.pos).length() < 1600.0:
			_edge_marker(o.pos, size, Color(1.0, 0.35, 0.3, 0.8), "")
	if world.distress.get("state", "") == "active":
		var civ := world.get_ship(int(world.distress.civ))
		if civ != null:
			_edge_marker(civ.pos, size, ShipArt.CIVILIAN_TINT, "MAYDAY %.1fkm" % ((civ.pos - s.pos).length() / 1000.0))


## Where to point for a place, and how far it is: straight at it in this room, else at
## the gate on the way, counted in gates.
func _route(s: SimShip, goal: Vector2) -> Array:
	if not world.rooms_on:
		return [goal, "%.1fkm" % ((goal - s.pos).length() / 1000.0)]
	var a := SimRooms.room_of(s.pos)
	var b := SimRooms.room_of(goal)
	if a == b:
		return [goal, "%.1fkm" % ((goal - s.pos).length() / 1000.0)]
	var n := SimRooms.hops(world, a, b)
	return [SimRooms.nav_point(world, s.pos, goal), "%d gate%s" % [n, "" if n == 1 else "s"]]


## In rooms: home (by way of the gates), the Dreadnought once charted, and this room's
## gates when they are off screen.
func _draw_room_markers(s: SimShip, size: Vector2) -> void:
	var here := SimRooms.room_of(s.pos)
	var hr := _route(s, Vector2.ZERO)
	_edge_marker(hr[0], size, Color(0.45, 0.92, 0.86, 0.85), "HOME %s" % hr[1])
	if not world.boss_defeated and SimRooms.charted(world, world.boss_room) >= 0:
		var br := _route(s, world.boss_pos)
		_edge_marker(br[0], size, Color(1.0, 0.55, 0.2, 0.7), "DREADNOUGHT %s" % br[1])
	var home_next := SimRooms.next_hop(world, here, SimRooms.HOME)
	for b in SimRooms.links(world.seed_value, here):
		if b == home_next:
			continue
		var g := SimRooms.gate_pos(here, b)
		var known := SimRooms.charted(world, b) >= 1
		var shut := SimRooms.sealed(world, here, b)
		_edge_marker(g, size, Color(0.8, 0.55, 0.5, 0.55) if shut else Color(0.6, 0.85, 1.0, 0.55), (("GATE · " + SimRooms.name(world.seed_value, b)) if known else "GATE · ?") + (" · SEALED" if shut else ""))


func _draw_radar(s: SimShip, size: Vector2) -> void:
	var r := 90.0
	var c := Vector2(size.x - r - 20, size.y - r - 20)
	draw_circle(c, r + 4.0, Color(0.01, 0.02, 0.04, 0.95))
	draw_arc(c, r, 0, TAU, 48, Color(0.45, 0.8, 0.78, 0.5), 1.5)
	draw_arc(c, r * 0.5, 0, TAU, 32, Color(0.45, 0.8, 0.78, 0.15), 1.0)
	var sweep := fmod(t * 1.5, TAU)
	draw_line(c, c + Vector2(cos(sweep), sin(sweep)) * r, Color(0.45, 0.8, 0.78, 0.2), 1.0)
	var radar_r := RADAR_RANGE * (1.0 + 0.35 * float(s.stats.get("sensor", 0.0))) * (1.4 if "scanner" in world.upgrades else 1.0)
	if world.nebula_at_pos(s.pos):
		radar_r *= 0.5
	var k := r / radar_r
	var home := (Vector2.ZERO - s.pos) * k
	if home.length() < r:
		ShipArt.dot(self, c + home, 4.0, Color(0.45, 0.92, 0.86))
		draw_arc(c + home, SimWorld.SAFE_RADIUS * k, 0, TAU, 24, Color(0.45, 0.92, 0.86, 0.3), 1.0)
	else:
		ShipArt.dot(self, c + home.normalized() * r, 3.0, Color(0.45, 0.92, 0.86))
	for rk in world.rocks:
		var d := (rk.pos - s.pos) * k
		if d.length() < r:
			ShipArt.dot(self, c + d, maxf(1.2, rk.radius * k), Color(1.0, 0.8, 0.3, 0.6) if rk.rich else (Color(0.65, 0.85, 1.0, 0.55) if rk.ice else Color(0.6, 0.55, 0.5, 0.45)))
	for p in world.pickups:
		var d := (p.pos - s.pos) * k
		if d.length() < r:
			if p.kind == "blueprint":
				draw_rect(Rect2(c + d - Vector2(3, 3), Vector2(6, 6)), Color(0.45, 0.92, 0.86))
			else:
				draw_rect(Rect2(c + d, Vector2(1.5, 1.5)), Color(1.0, 0.8, 0.3, 0.8))
	for o in world.ships:
		var d := (o.pos - s.pos) * k
		if d.length() > r:
			if o.kind == "boss":
				ShipArt.dot(self, c + d.normalized() * r, 4.0, Color(1.0, 0.55, 0.2))
			continue
		if o.kind == "mine":
			ShipArt.dot(self, c + d, 1.4, Color(1.0, 0.3, 0.25, 0.8))
			continue
		var col := ShipArt.team_tint(o.team, o.kind, o.owner, o.faction)
		var dot := 2.5 + clampf(o.radius / 40.0, 0.0, 4.0)
		if o.kind == "hauler":
			col = Color(1.0, 0.85, 0.3)
		ShipArt.dot(self, c + d, dot, col)
		if o.ace >= 0:
			draw_arc(c + d, dot + 3.0, 0.0, TAU, 12, Color(1.0, 0.82, 0.3, 0.9), 1.5)
	var jc: Dictionary = world.contract
	if (jc.get("kind", "") == "beacon" or jc.get("kind", "") == "escort") and int(jc.have) < int(jc.need):
		var bd := ((Vector2(float(jc.x), float(jc.y)) - s.pos) * k).limit_length(r)
		ShipArt.frame(self, Rect2(c + bd - Vector2(3.5, 3.5), Vector2(7, 7)), Color(0.62, 0.78, 0.8, 0.6 + 0.4 * sin(t * 5.0)), 1.5)
	var b := (world.boss_pos - s.pos) * k
	if not world.boss_defeated and world.boss_id == -1:
		draw_arc(c + b.limit_length(r), 5.0, 0, TAU, 10, Color(1.0, 0.55, 0.2, 0.5 + 0.3 * sin(t * 4.0)), 1.5)
	draw_string(font, c + Vector2(-r, r + 14), "RADAR %.1fkm" % (radar_r / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.5, 0.8, 0.9, 0.7))


func _draw_boss_bar(s: SimShip, size: Vector2) -> void:
	var boss := world.get_ship(world.boss_id)
	if boss == null or (boss.pos - s.pos).length() > 2400.0:
		return
	var w := 420.0
	var p := Vector2(size.x * 0.5 - w * 0.5, 44)
	var f := boss.hp_fraction() * float(boss.cells.size()) / float(maxi(117, boss.cells.size()))
	draw_rect(Rect2(p - Vector2(2, 2), Vector2(w + 4, 14)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(p, Vector2(w * f, 10)), Color(1.0, 0.45, 0.15))
	var sm: float = boss.stats.get("shield", 0.0)
	if sm > 0.0:
		draw_rect(Rect2(p + Vector2(0, 11), Vector2(w * boss.shield / sm, 2)), Color(0.4, 0.7, 1.0))
	_center_text(p.y + 30, boss.name.to_upper(), 14, Color(1.0, 0.6, 0.3))


## 0 when safe, rising to 1 as the bridge (or the whole ship) nears destruction.
static func danger_level(s: SimShip) -> float:
	var bridge := 1.0
	for c in s.cells:
		if s.cells[c].id == "bridge":
			bridge = float(s.cells[c].hp) / maxf(1.0, float(s.cells[c].max))
	var k := maxf((0.55 - bridge) / 0.4, (0.35 - s.hp_fraction()) / 0.25)
	return clampf(k, 0.0, 1.0)


func _wrap(text: String, width: float, fs: int) -> Array:
	var out: Array = []
	var line := ""
	for word in text.split(" "):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = trial
	if line != "":
		out.append(line)
	return out
