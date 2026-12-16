## Draws the simulation: station, ships, shots and pickups, with effects driven
## by the simulation's events. Reads the world; never changes it.
class_name WorldView
extends Node2D

var world: SimWorld
## The local player whose ship the camera follows.
var me: int = 0
var t: float = 0.0
var camera: Camera2D
var fx: FxLayer
var smoke: SmokeLayer
var backdrop: Node2D
## Delayed secondary explosions: [when, pos, size].
var booms: Array = []
var zoom_target := 1.0
var shake: float = 0.0
## 0 turns screen shake off (a setting).
var shake_scale := 1.0
var flashes: Dictionary = {}
var aim_world := Vector2.ZERO
## What the flight computer is doing, for its markers (set by the game each frame).
var helm := {}
## A right-drag in progress (main.gd): {moved, from, vec, target, aim, radius}.
var drag := {}
var font: Font


func _ready() -> void:
	font = ThemeDB.fallback_font
	camera = Camera2D.new()
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	add_child(camera)
	camera.make_current()
	# Dust and nebula banks sit under the smoke; everything else draws over it.
	backdrop = Node2D.new()
	backdrop.show_behind_parent = true
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)
	smoke = SmokeLayer.new()
	smoke.view = self
	smoke.show_behind_parent = true
	add_child(smoke)
	fx = FxLayer.new()
	fx.view = self
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx.material = mat
	add_child(fx)


func set_world(w: SimWorld, player: int) -> void:
	world = w
	me = player
	flashes.clear()
	fx.clear()
	smoke.clear()
	booms.clear()
	rail_trails.clear()
	swallows.clear()
	var s := w.player_ship(player)
	camera.position = s.pos if s != null else Vector2.ZERO
	camera.reset_smoothing()


func _process(delta: float) -> void:
	var pt := Probe.t()
	_process_body(delta)
	Probe.add("proc.view", pt)


func _process_body(delta: float) -> void:
	t += delta
	if world == null:
		return
	var s := world.player_ship(me)
	var target := Vector2(0, 30)
	var pod := pod_pos(me)
	if pod != Vector2.INF:
		target = pod
	if s != null:
		var look := (aim_world - s.pos).limit_length(1300.0) * 0.26
		target = s.pos + s.vel * 0.25 + look
	camera.position = target
	# Bigger ships pull the camera back so the fight stays in view.
	var fit := 1.0
	if s != null:
		fit = clampf(160.0 / (s.radius + 110.0), 0.5, 0.95) / (1.0 + 0.18 * float(s.stats.get("sensor", 0.0)))
		# Keep the Dreadnought in frame while fighting it.
		var boss := world.get_ship(world.boss_id)
		if boss != null:
			var bd := (boss.pos - s.pos).length()
			if bd < 1100.0:
				fit = minf(fit, clampf(330.0 / (bd * 0.5 + boss.radius * 0.6 + 80.0), 0.42, 1.15))
				target = target.lerp((s.pos + boss.pos) * 0.5, 0.35)
	var z := lerpf(camera.zoom.x, zoom_target * fit, minf(1.0, delta * 4.0))
	camera.zoom = Vector2(z, z)
	shake = maxf(0.0, shake - delta * 3.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * shake * 14.0 * shake_scale
	for k in flashes.keys():
		flashes[k] -= delta * 5.0
		if flashes[k] <= 0.0:
			flashes.erase(k)
	for k in rock_flash.keys():
		rock_flash[k] -= delta * 6.0
		if rock_flash[k] <= 0.0:
			rock_flash.erase(k)
	_track_rails(delta)
	queue_redraw()
	_fire_booms()
	fx.step(delta)
	smoke.step(delta)
	smoke.queue_redraw()
	backdrop.queue_redraw()
	fx.queue_redraw()


func zoom_by(factor: float) -> void:
	var s := world.player_ship(me) if world != null else null
	var far := 0.3 / (1.0 + 0.25 * float(s.stats.get("sensor", 0.0))) if s != null else 0.3
	zoom_target = clampf(zoom_target * factor, far, 1.8)


func _fire_booms() -> void:
	var i := booms.size() - 1
	while i >= 0:
		var b: Array = booms[i]
		if t >= float(b[0]):
			fx.explosion(b[1], b[2], 1)
			smoke.explosion(b[1], b[2])
			var my := world.player_ship(me) if world != null else null
			if my != null and (b[1] - my.pos).length() < 900.0:
				shake = minf(1.0, shake + 0.06 * float(b[2]))
				_rumble(0.2 * float(b[2]), 0.12 * float(b[2]), 0.18)
			booms.remove_at(i)
		i -= 1


## A gamepad buzz to go with the screen shake (and off with it).
func _rumble(weak: float, strong: float, secs: float) -> void:
	if shake_scale <= 0.0:
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), secs)


## Turns this tick's simulation events into effects.
func on_events(events: Array) -> void:
	var cam := camera.get_screen_center_position()
	var reach := 1400.0 / maxf(camera.zoom.x, 0.3)
	var my := world.player_ship(me)
	for e in events:
		var p: Vector2 = e.get("pos", Vector2.ZERO)
		var near: bool = (p - cam).length() < reach
		match e.t:
			"hit":
				if near:
					var hs := world.get_ship(int(e.ship))
					if hs != null:
						var nrm := (p - hs.pos).normalized() if p != hs.pos else hs.f
						fx.impact(p, nrm, str(e.get("kind", "")), hs.vel)
					else:
						fx.sparks(p, 3, Color(1.0, 0.8, 0.4))
				flashes[e.ship] = 1.0
				if my != null and e.ship == my.id:
					shake = minf(1.0, shake + 0.15)
					_rumble(0.35, 0.15, 0.1)
			"shield":
				if near:
					fx.sparks(p, 3, Color(0.4, 0.7, 1.0))
				flashes[e.ship] = 0.6
			"gate":
				# A warp: the gate flares where the ship went in and where it came out.
				fx.ring(e.from, 20.0, 260.0, 0.6, Color(0.6, 0.95, 1.0, 0.8))
				fx.ring(p, 260.0, 20.0, 0.5, Color(0.6, 0.95, 1.0, 0.8))
				fx.sparks(p, 14, Color(0.7, 0.95, 1.0))
				if my != null and e.ship == my.id:
					shake = minf(1.0, shake + 0.25)
					_rumble(0.3, 0.5, 0.25)
			"room_clear":
				fx.ring(p, 40.0, 900.0, 1.4, Color(1.0, 0.85, 0.4, 0.6))
			"explode":
				if near and e.get("debris", false):
					var tint := ShipArt.team_tint(e.team, e.kind, e.owner, e.faction)
					_add_debris(p, e.vel, e.f, e.part, tint)
				if near:
					var size: float = e.get("size", 1.0)
					fx.explosion(p, size, e.get("team", 1))
					smoke.explosion(p, size, e.get("vel", Vector2.ZERO))
					if my != null and (p - my.pos).length() < 500.0:
						shake = minf(1.0, shake + 0.08 * size)
			"laser":
				var col := Color(1.0, 0.35, 0.5) if e.team == 1 else Color(0.5, 1.0, 0.9)
				fx.beam(e.from, e.to, col)
				if near:
					fx.impact(e.to, (e.from - e.to).normalized(), "laser")
			"fire":
				if near:
					var fs := world.get_ship(int(e.get("ship", -1)))
					fx.muzzle(p, e.dir, e.kind, e.team, fs.vel if fs != null else Vector2.ZERO)
					if e.kind == "rail" and my != null and fs == my:
						shake = minf(1.0, shake + 0.22)
						_rumble(0.6, 0.3, 0.12)
			"pickup", "stolen":
				if e.t == "pickup" and e.player == me:
					if e.has("part"):
						fx.text(p, "+ " + Parts.display_name(str(e.part)), Color(0.62, 0.85, 1.0))
					elif e.has("fuel"):
						fx.text(p, "+%d fuel" % int(e.fuel), Color(0.7, 0.9, 1.0))
					else:
						fx.text(p, "+%d" % e.value, Color(1.0, 0.85, 0.3))
				if near:
					_add_swallow(e)
					if my != null and e.get("ship", -1) == my.id:
						# A thunk through the deck, heavier for a heavier chunk.
						shake = minf(1.0, shake + clampf(float(e.get("mass", 0.2)) * 0.25, 0.03, 0.2))
					# A puff of grit as it scrapes in.
					fx.sparks(p, 2, Color(0.8, 0.72, 0.6))
			"cut_free":
				if near:
					fx.sparks(p, 10, Color(1.0, 0.8, 0.45))
					smoke.explosion(p, 0.25, Vector2.ZERO)
					if int(e.get("player", -1)) == me:
						fx.text(p, Parts.display_name(str(e.part)) + " free", Color(0.62, 0.85, 1.0))
			"clang":
				if near:
					var hard: bool = e.get("hurt", false)
					fx.sparks(p, 3 + int(float(e.speed) / 80.0), Color(1.0, 0.85, 0.55) if not hard else Color(1.0, 0.55, 0.3))
					if my != null and e.ship == my.id:
						shake = minf(1.0, shake + clampf(float(e.speed) / 1500.0, 0.02, 0.25))
			"blueprint":
				fx.text(p, "BLUEPRINT: " + Parts.display_name(e.part), Color(0.45, 0.92, 0.86), 2.5)
				fx.ring(p, 10.0, 160.0, 0.8, Color(0.45, 0.92, 0.86))
			"rock_hit":
				if near:
					fx.sparks(p, 2, Color(0.75, 0.68, 0.6))
				rock_flash[e.rock] = 1.0
			"rock_break":
				if near:
					fx.debris(p, float(e.radius))
					if my != null and (p - my.pos).length() < 600.0:
						shake = minf(1.0, shake + 0.05 + float(e.radius) * 0.002)
			"bump":
				if my != null and (e.ship == my.id or int(e.get("other", -1)) == my.id):
					shake = minf(1.0, shake + 0.3)
			"kill":
				fx.ring(p, 20.0, 220.0, 0.6, Color(1.0, 0.6, 0.3))
				# Capital ships go up in a chain of secondary blasts, not all at once.
				if e.get("kind", "") in ["boss", "outpost"] and near:
					var big := 3.0 if e.kind == "boss" else 1.8
					for k in int(8 * big):
						booms.append([t + randf_range(0.1, 1.2 * big), p + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 90.0 * big, randf_range(1.2, 2.6)])
					booms.append([t + 1.3 * big, p, 5.0 * big])
			"died":
				pods.append([p, t, int(e.player)])
				if e.player == me:
					shake = 1.0
					_rumble(0.8, 1.0, 0.6)
			"victory":
				fx.ring(p, 30.0, 900.0, 2.0, Color(1.0, 0.8, 0.3))


## Microseconds the last _draw took (for --perf).
var draw_us := 0


## Off, the world's own layer draws nothing (the frame check, to see what it costs).
var paint_world := true
## Parts of the world layer to leave out (the frame check: station, rocks, ships, debris, flash).
var skip := {}


func _draw() -> void:
	if world == null or not paint_world:
		return
	var t0 := Time.get_ticks_usec()
	ShipArt.screen_scale = camera.zoom.x
	_draw_world()
	ShipArt.screen_scale = 1.0
	draw_us = Time.get_ticks_usec() - t0
	Probe.add("draw.world", t0)


func _draw_world() -> void:
	var vis := _visible_rect()
	if world.rooms_on and not skip.has("rooms"):
		_draw_rooms(vis)
	if not skip.has("station"):
		_draw_station(vis)
	_draw_beacon(vis)
	if not skip.has("rocks"):
		_draw_rocks(vis)
	for p in world.pickups:
		if vis.has_point(p.pos):
			_draw_pickup(p)
	_draw_swallows(get_process_delta_time())
	_tri_flush()
	_draw_catch_marks(vis)
	_draw_arms(vis)
	_draw_helm()
	_draw_drag()
	_draw_gun_arcs()
	for s in world.ships:
		if vis.grow(s.radius).has_point(s.pos) and not skip.has("ships"):
			ShipArt.draw_ship(self, s, t, 0.0 if skip.has("flash") else flashes.get(s.id, 0.0))
			if s.kind == "wreck":
				var has_bp := s.blueprint != ""
				var label := "DERELICT  ?" if has_bp else "DERELICT"
				var mine := world.player_ship(me)
				if s.ai.get("hulk", false):
					label = "HULK  ·  hold %s to cut parts" % Keys.of("salvage") if mine != null and (mine.pos - s.pos).length() < 700.0 else "HULK"
				if world.towed_by(s.id) >= 0:
					label = "IN TOW"
				elif mine != null and float(mine.stats.get("magnet", 0.0)) > 0.0:
					label += "  ·  fly close to tow"
				draw_string(font, s.pos + Vector2(-110, -s.radius - 12), label, HORIZONTAL_ALIGNMENT_CENTER, 220, 12,
					Color(0.45, 0.92, 0.86, 0.7) if has_bp else Color(0.7, 0.7, 0.75, 0.6))
			elif s.kind == "mine" and s.ai.has("ttl"):
				# A laid mine: a faint ring while it arms, a pulsing red one once live.
				var armed: bool = int(s.ai.ttl) - world.tick <= int(38.5 * SimWorld.TICK_RATE)
				var a := (0.35 + 0.25 * sin(t * 8.0)) if armed else 0.12
				draw_arc(s.pos, 34.0, 0.0, TAU, 24, Color(1.0, 0.3, 0.22, a), 1.5)
			elif s.kind == "boss" or s.team == 1:
				_draw_health(s)
				if s.name == "Warlord":
					draw_string(font, s.pos + Vector2(-110, -s.radius - 20), "WARLORD", HORIZONTAL_ALIGNMENT_CENTER, 220, 14, Color(1.0, 0.45, 0.3, 0.6 + 0.3 * sin(t * 4.0)))
				if s.kind == "outpost":
					draw_string(font, s.pos + Vector2(-110, -s.radius - 20), s.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 220, 13, Color(ShipArt.team_tint(1, s.kind, -1, s.faction), 0.85))
				if s.ai.get("charging", false):
					# A rammer coming in: red chevrons ahead of its prow.
					for k in 3:
						var off := s.radius + 18.0 + 14.0 * k + fmod(t * 60.0, 14.0)
						var tip := s.pos + s.f * off
						var side := s.f.orthogonal() * 9.0
						draw_polyline(PackedVector2Array([tip - s.f * 8.0 + side, tip, tip - s.f * 8.0 - side]), Color(1.0, 0.3, 0.2, 0.75 - 0.2 * k), 2.0)
				if s.ace >= 0:
					# Wanted: a gold ring and the captain's name.
					var pulse := 0.55 + 0.25 * sin(t * 3.0)
					draw_arc(s.pos, s.radius + 18.0, 0.0, TAU, 48, Color(1.0, 0.82, 0.3, pulse * 0.6), 2.0)
					draw_string(font, s.pos + Vector2(-90, -s.radius - 26), "WANTED  " + s.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 180, 13, Color(1.0, 0.82, 0.3, 0.9))
			elif s.kind == "civilian" and SimEscort.is_escort(world, s):
				draw_string(font, s.pos + Vector2(-110, -s.radius - 14), "%s  ·  ESCORT" % s.name.to_upper(),
					HORIZONTAL_ALIGNMENT_CENTER, 220, 13, Color(ShipArt.CIVILIAN_TINT, 0.85))
				_draw_health(s)
			elif s.kind == "civilian":
				var saved: bool = world.distress.get("state", "") == "saved"
				draw_string(font, s.pos + Vector2(-110, -s.radius - 14), ("%s  ·  THANK YOU" if saved else "%s  ·  MAYDAY") % s.name.to_upper(),
					HORIZONTAL_ALIGNMENT_CENTER, 220, 13, Color(ShipArt.CIVILIAN_TINT, 0.6 + (0.0 if saved else 0.3 * sin(t * 6.0))))
				_draw_health(s)
			elif s.kind == "wingman":
				draw_string(font, s.pos + Vector2(-80, -s.radius - 12), "%s  ·  WINGMAN" % s.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 160, 12, Color(ShipArt.WINGMAN_TINT, 0.75))
				_draw_health(s)
			elif s.kind == "player" and s.owner >= 0 and s.owner != me:
				var col := ShipArt.team_tint(0, "", s.owner)
				draw_string(font, s.pos + Vector2(-60, -s.radius - 12), s.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, col)
				_draw_health(s)
	_draw_tows()
	_draw_torches(vis)
	_draw_rail_trails(vis)
	for sh in world.shots:
		if vis.has_point(sh.pos):
			_draw_shot(sh)
	_tri_flush()
	_draw_pods()
	if not skip.has("debris"):
		_draw_debris(vis)
	_draw_lock()


## Room walls (a glowing membrane, the void beyond it veiled) and their warp gates.
func _draw_rooms(vis: Rect2) -> void:
	var S := SimRooms.SPACING
	var x0 := int(floor((vis.position.x - SimRooms.HOME_RADIUS) / S + 0.5))
	var x1 := int(floor((vis.end.x + SimRooms.HOME_RADIUS) / S + 0.5))
	var y0 := int(floor((vis.position.y - SimRooms.HOME_RADIUS) / S + 0.5))
	var y1 := int(floor((vis.end.y + SimRooms.HOME_RADIUS) / S + 0.5))
	var px := 1.0 / maxf(camera.zoom.x, 0.05)
	for ry in range(y0, y1 + 1):
		for rx in range(x0, x1 + 1):
			var r := Vector2i(rx, ry)
			if not SimRooms.exists(r):
				continue
			var c := SimRooms.center(r)
			var rad := SimRooms.radius(r)
			if not vis.grow(rad + 500.0).has_point(c) and not Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0).intersects(vis):
				continue
			var danger := clampf(SimRooms.room_tier(r, c) / 6.0, 0.0, 1.0)
			var tint := Color(0.35, 0.85, 0.8).lerp(Color(1.0, 0.35, 0.25), danger)
			# The void outside (a veil that deepens away from the wall) and the
			# membrane's inner glow, as one band of triangles: one draw call.
			_draw_band(c, [rad - 70.0, rad - 2.0, rad + 2.0, rad + 240.0, rad + 600.0],
				[Color(tint, 0.0), Color(tint, 0.38), Color(0.0, 0.0, 0.01, 0.82), Color(0.0, 0.0, 0.01, 0.62), Color(0.0, 0.0, 0.01, 0.0)], 96)
			var segs := 96
			var pts := PackedVector2Array()
			for i in segs + 1:
				var a := TAU * i / segs
				var wob := 6.0 * sin(a * 9.0 + t * 0.7 + float(rx * 3 + ry)) + 4.0 * sin(a * 23.0 - t * 1.1)
				pts.append(c + Vector2(cos(a), sin(a)) * (rad + wob))
			draw_polyline(pts, Color(tint, 0.75), maxf(3.0, 2.0 * px))
			for b in SimRooms.links(world.seed_value, r):
				_draw_gate(r, b, vis, px)


## A warp gate: a slowly turning ring with a bright eye, and where it leads.
func _draw_gate(a: Vector2i, b: Vector2i, vis: Rect2, px: float) -> void:
	var g := SimRooms.gate_pos(a, b)
	if not vis.grow(300.0).has_point(g):
		return
	var known := SimRooms.charted(world, b)
	var danger := clampf(SimRooms.room_tier(b, SimRooms.center(b)) / 6.0, 0.0, 1.0)
	var col := Color(0.45, 0.9, 1.0).lerp(Color(1.0, 0.45, 0.3), danger) if known >= 1 else Color(0.7, 0.72, 0.8)
	var shut := SimRooms.sealed(world, a, b)
	if shut:
		col = Color(0.62, 0.5, 0.5)
	var rr := SimRooms.GATE_RADIUS
	backdrop_glow(g, rr * 2.2, Color(col, 0.25 + 0.08 * sin(t * 2.0)))
	# Turning ring segments and the chevrons out through the wall in one call,
	# the eye's rings in another.
	var lp := PackedVector2Array()
	var lc := PackedColorArray()
	for k in 6:
		var a0 := TAU * k / 6.0 + t * (0.6 if k % 2 == 0 else -0.4)
		_arc_lines(lp, lc, g, rr, a0, a0 + 0.7, 6, Color(col, 0.85))
	var out := Vector2(b - a)
	var side := out.orthogonal()
	for k in 2:
		var tip := g + out * (rr + 26.0 + 16.0 * k + fmod(t * 20.0, 16.0))
		var cc := Color(col, 0.6 - 0.25 * k)
		lp.append_array([tip - out * 10.0 + side * 12.0, tip, tip, tip - out * 10.0 - side * 12.0])
		lc.append_array([cc, cc])
	draw_multiline_colors(lp, lc, 4.0)
	lp.clear()
	lc.clear()
	_arc_lines(lp, lc, g, rr * 0.62, 0.0, TAU, 32, Color(col, 0.3 + 0.2 * sin(t * 3.0 + g.x)))
	var swirl := fmod(t * 0.5, 1.0)
	_arc_lines(lp, lc, g, rr * (0.9 - 0.7 * swirl), 0.0, TAU, 24, Color(col, 0.5 * swirl))
	draw_multiline_colors(lp, lc, 2.0)
	if shut:
		# Sealed: bars across the eye instead of the light.
		for k in 3:
			var y := (float(k) - 1.0) * rr * 0.3
			var hw := sqrt(maxf(rr * rr * 0.36 - y * y, 0.0))
			draw_line(g + Vector2(-hw, y), g + Vector2(hw, y), Color(1.0, 0.4, 0.35, 0.75), 5.0)
	else:
		draw_circle(g, 8.0, Color(1, 1, 1, 0.6 + 0.3 * sin(t * 5.0)))
	var title := SimRooms.name(world.seed_value, b) if known >= 1 else "UNCHARTED"
	var dn: String = SimWorld.DANGER[mini(int(SimRooms.room_tier(b, SimRooms.center(b))), SimWorld.DANGER.size() - 1)]
	var sub := ("%s  ·  %s" % [dn, SimRooms.THEMES[SimRooms.theme(world, b)].name]) if known >= 1 else "Danger: %s" % dn
	if b == SimRooms.next_hop(world, a, SimRooms.HOME) and a != SimRooms.HOME:
		sub += "  ·  HOMEWARD"
	if shut:
		var left := SimRooms.hostiles(world, a)
		sub = "SEALED  ·  %d raider%s left in this room" % [left, "" if left == 1 else "s"]
	var fs := int(clampf(13.0 * px, 13.0, 40.0))
	draw_string(font, g + Vector2(-150, -rr - 18.0 - fs), title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 300, fs, Color(col, 0.95))
	draw_string(font, g + Vector2(-150, -rr - 14.0), sub, HORIZONTAL_ALIGNMENT_CENTER, 300, int(fs * 0.85), Color(col, 0.7))


## Concentric rings of colour joined into one triangle band around c: radii
## from inside out, a colour at each, blended between them.
func _draw_band(c: Vector2, radii: Array, cols: Array, segs: int) -> void:
	var pts := PackedVector2Array()
	var pc := PackedColorArray()
	var idx := PackedInt32Array()
	var n := radii.size()
	for i in segs:
		var d := Vector2.from_angle(TAU * i / segs)
		for j in n:
			pts.append(c + d * float(radii[j]))
			pc.append(cols[j])
	for i in segs:
		var a := i * n
		var b := ((i + 1) % segs) * n
		for j in n - 1:
			idx.append_array([a + j, b + j, a + j + 1, a + j + 1, b + j, b + j + 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, pc)


## Appends an arc as line-segment pairs for draw_multiline_colors.
func _arc_lines(lp: PackedVector2Array, lc: PackedColorArray, c: Vector2, r: float, a0: float, a1: float, segs: int, col: Color) -> void:
	var prev := c + Vector2.from_angle(a0) * r
	for i in range(1, segs + 1):
		var p := c + Vector2.from_angle(lerpf(a0, a1, float(i) / segs)) * r
		lp.append_array([prev, p])
		lc.append(col)
		prev = p


func backdrop_glow(at: Vector2, rad: float, col: Color) -> void:
	draw_texture_rect(smoke.glow, Rect2(at - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, col)


## Corner brackets on the enemy your guns are leading (aim assist).
func _draw_lock() -> void:
	var mine := world.player_ship(me)
	if mine == null:
		return
	var o := world._assist_target(mine)
	if o == null:
		return
	var r := o.radius + 14.0
	var k := r * 0.35
	var col := Color(1.0, 0.8, 0.35, 0.55 + 0.25 * sin(t * 6.0))
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var c := o.pos + Vector2(sx * r, sy * r)
			draw_line(c, c - Vector2(sx * k, 0), col, 2.0)
			draw_line(c, c - Vector2(0, sy * k), col, 2.0)


func _visible_rect() -> Rect2:
	var size := get_viewport_rect().size / camera.zoom
	var c := camera.get_screen_center_position()
	return Rect2(c - size * 0.5, size).grow(120.0)


func _draw_health(s: SimShip) -> void:
	var f := s.hp_fraction()
	if f > 0.995 and not flashes.has(s.id):
		return
	var w := clampf(s.radius * 1.4, 40.0, 220.0)
	var p := s.pos + Vector2(-w * 0.5, s.radius + 10.0)
	ShipArt.fill(self, Rect2(p, Vector2(w, 4)), Color(0, 0, 0, 0.6))
	ShipArt.fill(self, Rect2(p, Vector2(w * f, 4)), ShipArt.team_tint(s.team, s.kind, s.owner, s.faction))


func _draw_station(vis: Rect2) -> void:
	var ring_r := SimWorld.SAFE_RADIUS + 30.0
	if not vis.intersects(Rect2(-ring_r, -ring_r, ring_r * 2.0, ring_r * 2.0)):
		return
	var amber := UiTheme.ACCENT
	var metal := Color(0.2, 0.205, 0.21)
	var dark := Color(0.09, 0.09, 0.095)
	var hi := Color(0.38, 0.38, 0.37)
	# Safe zone and docking ring: faint, like a traffic-control overlay.
	# Station space: the edge of the guns' cover, where the goal list's first step ends.
	draw_arc(Vector2.ZERO, SimWorld.SAFE_RADIUS, 0, TAU, 160, Color(amber, 0.16), 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(-70, -SimWorld.SAFE_RADIUS - 10.0), "STATION SPACE", HORIZONTAL_ALIGNMENT_CENTER, 140, 16, Color(amber, 0.35))
	# The station itself, only when it's on screen (in batched rects: see ShipArt.fill).
	if not vis.intersects(Rect2(-300, -300, 600, 600)):
		return
	var dash := 48
	for i in dash:
		var a0 := TAU * i / dash + t * 0.1
		ShipArt.arc(self, Vector2.ZERO, SimWorld.DOCK_RADIUS, a0, a0 + TAU / dash * 0.35, Color(amber, 0.28), 2.0, 1)
	# Long solar wings on a fixed spine.
	for side in [-1.0, 1.0]:
		for k in 3:
			var x0: float = side * (80.0 + 64.0 * k)
			var r := Rect2(Vector2(minf(x0, x0 + side * 56.0), -262), Vector2(56, 34))
			ShipArt.fill(self, r, Color(0.1, 0.12, 0.15))
			for j in 4:
				ShipArt.bar(self, Vector2(r.position.x, r.position.y + 8.5 * j), Vector2(r.end.x, r.position.y + 8.5 * j), Color(0.2, 0.24, 0.28), 1.0)
			ShipArt.frame(self, r, Color(0.3, 0.32, 0.34), 1.0)
	ShipArt.fill(self, Rect2(-280, -247, 560, 4), metal)
	ShipArt.fill(self, Rect2(-4, -247, 8, 185), metal)
	# Truss arms out to the docking modules, turning slowly.
	for i in 4:
		var a := t * 0.15 + TAU * i / 4.0
		var dir := Vector2(cos(a), sin(a))
		var p := dir.orthogonal()
		var e0 := dir * 66.0
		var e1 := dir * 150.0
		ShipArt.bar(self, e0 + p * 7, e1 + p * 6, hi, 2.0)
		ShipArt.bar(self, e0 - p * 7, e1 - p * 6, hi, 2.0)
		for k in 6:
			var u := float(k) / 6.0
			var u2 := float(k + 1) / 6.0
			var w := lerpf(7.0, 6.0, u)
			ShipArt.bar(self, e0.lerp(e1, u) + p * w, e0.lerp(e1, u2) - p * w, Color(hi, 0.6), 1.0)
		# Docking module: a plated block with a lit bay and nav lights.
		var c := dir * 168.0
		var box := PackedVector2Array([c + dir * 18 + p * 16, c + dir * 18 - p * 16, c - dir * 18 - p * 16, c - dir * 18 + p * 16])
		ShipArt.bar(self, c - dir * 18, c + dir * 18, metal, 32.0)
		box.append(box[0])
		ShipArt.bars(self, box, dark, 2.0)
		ShipArt.bar(self, c - dir * 18 + p * 16, c + dir * 18 + p * 16, hi, 1.0)
		ShipArt.bar(self, c + dir * 8, c + dir * 18, Color(amber, 0.35 + 0.1 * sin(t * 2.0 + i)), 16.0)
		var blink := 1.0 if fmod(t * 0.8 + i * 0.25, 1.0) < 0.12 else 0.15
		ShipArt.disc(self, c + dir * 20 + p * 17, 2.5, Color(1.0, 0.25, 0.2, blink))
		ShipArt.disc(self, c + dir * 20 - p * 17, 2.5, Color(0.3, 1.0, 0.45, blink))
	# The habitat drum: a spinning ring of plated segments with lit windows.
	ShipArt.disc(self, Vector2.ZERO, 66, dark)
	var segs := 16
	for i in segs:
		var a0 := -t * 0.3 + TAU * i / segs
		var a1 := a0 + TAU / segs * 0.9
		ShipArt.arc(self, Vector2.ZERO, 58, a0, a1, metal, 14.0, 3)
		if (i * 7) % 3 != 0:
			ShipArt.arc(self, Vector2.ZERO, 58, a0 + 0.08, a1 - 0.08, Color(1.0, 0.82, 0.5, 0.55), 2.0, 2)
	ShipArt.arc(self, Vector2.ZERO, 66, 0, TAU, hi, 1.5, 32)
	ShipArt.arc(self, Vector2.ZERO, 50, 0, TAU, Color(0.05, 0.05, 0.05), 2.0, 32)
	# Spokes and hub.
	for i in 3:
		var a := -t * 0.3 + TAU * i / 3.0
		ShipArt.bar(self, Vector2.from_angle(a) * 20.0, Vector2.from_angle(a) * 50.0, metal, 5.0)
	ShipArt.disc(self, Vector2.ZERO, 22, metal)
	ShipArt.ring(self, Vector2.ZERO, 22, hi, 1.5)
	ShipArt.disc(self, Vector2.ZERO, 9, Color(amber, 0.55 + 0.15 * sin(t * 2.0)))
	draw_string(font, Vector2(-80, -84), "KESTREL-9 STATION", HORIZONTAL_ALIGNMENT_CENTER, 160, 12, Color(amber, 0.55))


## A survey beacon for the station's job: a blinking buoy with a capture ring.
func _draw_beacon(vis: Rect2) -> void:
	var c: Dictionary = world.contract
	var jump: bool = c.get("kind", "") == "escort"
	if not (c.get("kind", "") == "beacon" or jump) or int(c.have) >= int(c.need):
		return
	var at := Vector2(float(c.x), float(c.y))
	if not vis.grow(300.0).has_point(at):
		return
	var col := Color(0.62, 0.78, 0.8)
	var ring := SimEscort.ARRIVE if jump else 260.0
	var dash := 36
	for i in dash:
		var a0 := TAU * i / dash - t * 0.2
		draw_arc(at, ring, a0, a0 + TAU / dash * 0.45, 4, Color(col, 0.35), 2.0)
	var ping := fmod(t * 0.6, 1.0)
	draw_arc(at, 30.0 + ping * 200.0, 0, TAU, 40, Color(col, 0.4 * (1.0 - ping)), 2.0)
	var pts := PackedVector2Array([at + Vector2(0, -22), at + Vector2(16, 0), at + Vector2(0, 22), at + Vector2(-16, 0)])
	draw_colored_polygon(pts, Color(0.06, 0.1, 0.16))
	pts.append(pts[0])
	draw_polyline(pts, Color(col, 0.9), 2.0)
	draw_circle(at, 5.0, Color(1.0, 1.0, 1.0, 0.5 + 0.5 * sin(t * 6.0)))
	draw_string(font, at + Vector2(-80, 46), "JUMP POINT" if jump else "SURVEY BEACON", HORIZONTAL_ALIGNMENT_CENTER, 160, 13, Color(col, 0.8))


func _draw_pickup(p: SimPickup) -> void:
	# Fades out over its last few seconds, no blinking.
	var fade := clampf(p.ttl / 3.0, 0.0, 1.0)
	if p.kind == "blueprint":
		var r := 11.0 + 2.0 * sin(t * 5.0)
		draw_rect(Rect2(p.pos - Vector2(r, r), Vector2(r, r) * 2), Color(0.05, 0.2, 0.25, 0.8))
		draw_rect(Rect2(p.pos - Vector2(r, r), Vector2(r, r) * 2), Color(0.45, 0.92, 0.86), false, 2.0)
		draw_string(font, p.pos + Vector2(-6, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.6, 1, 1))
		return
	if p.kind == "part":
		_draw_loose_part(p.pos, p.id, p.part, 1.0, fade)
		return
	_draw_chunk(p.pos, p.id, minf(float(p.value) * 0.4, 12.0) if p.kind == "ice" else float(p.value), fade, p.lost, p.kind == "ice")


## A whole part cut from a wreck, tumbling slowly, with its torn edges glowing.
func _draw_loose_part(at: Vector2, id: int, part: String, scale_: float, fade: float) -> void:
	var h := hash(id)
	var rate := (0.15 + float(h % 61) / 61.0 * 0.5) * (1.0 if (h >> 5) & 1 == 0 else -1.0)
	var ang := t * rate + float(h % 628) / 100.0
	_tri_flush()
	ShipArt.xf = Transform2D(ang, Vector2.ONE * scale_, 0.0, at)
	draw_set_transform_matrix(ShipArt.xf)
	ShipArt.draw_part(self, part, Vector2.ZERO, Color(0.55, 0.55, 0.58), t, Vector2(0, -1), 0.0, 0.7)
	var e := Parts.CELL * 0.5
	draw_rect(Rect2(-e, -e, e * 2.0, e * 2.0), Color(1.0, 0.55, 0.25, (0.25 + 0.15 * sin(t * 7.0 + float(h % 9))) * fade), false, 1.2)
	ShipArt.xf = Transform2D.IDENTITY
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


const CHUNK_LIGHT := Vector2(-0.6, -0.8)


## A tumbling, jagged chunk of salvage: a lit fan of facets with a brass core.
func _draw_chunk(at: Vector2, id: int, value: float, fade: float, lost: bool, ice := false) -> void:
	var h := hash(id)
	var size := 4.0 + sqrt(minf(value, 48.0)) * 2.0
	var z := camera.zoom.x if camera != null else 1.0
	size = maxf(size, 2.6 / maxf(z, 0.05))
	var rate := (0.3 + float(h % 97) / 97.0 * 1.4) * (1.0 if (h >> 7) & 1 == 0 else -1.0)
	var ang := t * rate + float(h % 628) / 100.0
	var n := 5 + (h >> 9) % 3
	var pts := PackedVector2Array()
	for k in n:
		var a := ang + TAU * (float(k) + float((h >> (k * 3)) % 5) * 0.08) / float(n)
		var r := size * (0.62 + float((h >> (k * 2 + 4)) % 7) * 0.07)
		pts.append(at + Vector2(cos(a), sin(a)) * r)
	var base := Color(0.66, 0.5, 0.3) if lost else Color(0.46, 0.43, 0.4)
	if ice:
		base = Color(0.62, 0.74, 0.8)
	var b := _tri.size()
	_tri.append(at)
	_tri_col.append(Color(base.r * 1.35, base.g * 1.25, base.b * 1.05, fade))
	for k in n:
		_tri.append(pts[k])
		# Each facet is lit by how it faces the sun.
		var mid := (pts[k] + pts[(k + 1) % n]) * 0.5 - at
		var lit := clampf(0.55 + 0.55 * mid.normalized().dot(CHUNK_LIGHT), 0.25, 1.15)
		_tri_col.append(Color(base.r * lit, base.g * lit, base.b * lit, fade))
	for k in n:
		_tri_idx.append(b)
		_tri_idx.append(b + 1 + k)
		_tri_idx.append(b + 1 + (k + 1) % n)


## Manipulator arms reaching out to the chunks they hold (shoulder, elbow, claw),
## and haul drones nosed in behind the chunks they push.
func _draw_arms(vis: Rect2) -> void:
	var by_id := {}
	for i in world.players.size():
		var s := world.player_ship(i)
		if s == null or (s.arm.is_empty() and s.haul_ids.is_empty()) or not vis.grow(600.0).has_point(s.pos):
			continue
		if by_id.is_empty():
			for p in world.pickups:
				by_id[p.id] = p
		var col := Color(0.35, 0.95, 0.82)
		for c in s.arm:
			var p: SimPickup = by_id.get(s.arm[c], null)
			if p == null or not s.cells.has(c):
				continue
			var base := s.cell_world(c)
			var to := p.pos - base
			var d := to.length()
			var seg := SimWorld.ARM_REACH * 0.55
			var mid := base + to * 0.5
			var bend := sqrt(maxf(seg * seg - d * d * 0.25, 0.0))
			var side := VMath.right_of(to / maxf(d, 0.01))
			if side.dot(base - s.pos) < 0.0:
				side = -side
			var elbow := mid + side * minf(bend, 60.0)
			draw_line(base, elbow, col.darkened(0.25), 4.0)
			draw_line(elbow, p.pos, col, 3.0)
			draw_circle(elbow, 3.0, col.lightened(0.3))
			for k in 3:
				var a := (p.pos - elbow).normalized().rotated(-0.8 + 0.8 * k)
				draw_line(p.pos - a * 3.0, p.pos + a * 7.0, col.lightened(0.4), 1.5)
		for id in s.haul_ids:
			var p: SimPickup = by_id.get(id, null)
			if p == null:
				continue
			var m: Array = FlightComputer.mouth(s, p.pos)
			var dir := ((m[0] as Vector2) - p.pos).normalized()
			var at := p.pos - dir * 13.0
			var r := VMath.right_of(dir)
			draw_colored_polygon(PackedVector2Array([at + dir * 6.0, at - dir * 4.0 + r * 4.0, at - dir * 4.0 - r * 4.0]), Color(0.95, 0.85, 0.4))
			draw_line(at - dir * 4.0, at - dir * (9.0 + 3.0 * sin(t * 40.0 + float(id))), Color(1.0, 0.6, 0.25, 0.8), 2.0)


## The flight computer's markers, after ΔV's: round the ship, a diamond where it is
## drifting (against the locked target, if any) and, while the computer flies, an
## octagon where it wants to drift; brackets on the locked target.
func _draw_helm() -> void:
	var mine := world.player_ship(me)
	if mine == null:
		return
	var z := camera.zoom.x if camera != null else 1.0
	var w := 1.4 / z
	var R := mine.radius + 46.0 / sqrt(maxf(z, 0.2))
	var rel: Vector2 = helm.get("rel", mine.vel)
	var on := not helm.is_empty()
	if on:
		draw_arc(mine.pos, R, 0.0, TAU, 64, Color(0.5, 0.85, 1.0, 0.16), w)
	var sp := rel.length()
	if sp > 4.0:
		var at := mine.pos + rel / sp * R
		var k := 7.0 / sqrt(maxf(z, 0.2))
		var col := Color(0.55, 0.9, 1.0, 0.85 if on else clampf(sp / 300.0, 0.15, 0.45))
		draw_polyline(PackedVector2Array([at + Vector2(0, -k), at + Vector2(k, 0), at + Vector2(0, k), at + Vector2(-k, 0), at + Vector2(0, -k)]), col, w * 1.3)
		if on:
			var fs := int(clampf(11.0 / z, 9.0, 30.0))
			draw_string(font, at + Vector2(k + 3.0, fs * 0.35), "%d" % int(sp), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if not on:
		return
	var heading: Vector2 = helm.get("heading", Vector2.ZERO)
	if heading != Vector2.ZERO:
		# The heading it holds: a chevron outside the ring.
		var k := 9.0 / sqrt(maxf(z, 0.2))
		var hp := mine.pos + heading * (R + k * 0.6)
		var sd := VMath.right_of(heading)
		draw_polyline(PackedVector2Array([hp - heading * k + sd * k, hp, hp - heading * k - sd * k]), Color(0.55, 1.0, 0.75, 0.9), w * 1.6)
	var want: Vector2 = helm.get("want", Vector2.ZERO)
	if want.length() > 4.0:
		var at := mine.pos + want.normalized() * R
		var k := 8.0 / sqrt(maxf(z, 0.2))
		var pts := PackedVector2Array()
		for i in 9:
			pts.append(at + Vector2.from_angle(TAU * (i + 0.5) / 8.0) * k)
		draw_polyline(pts, Color(1.0, 0.75, 0.35, 0.9), w * 1.3)
		if helm.has("set") and ((helm.set as Vector2) - rel).length() > 5.0:
			var fs := int(clampf(11.0 / z, 9.0, 30.0))
			draw_string(font, at + Vector2(k + 3.0, -fs * 0.4), "%d" % int((helm.set as Vector2).length()), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.75, 0.35, 0.9))
	if not helm.has("pos"):
		return
	var tp: Vector2 = helm.pos
	var r := float(helm.get("radius", 10.0)) + 10.0 / sqrt(maxf(z, 0.2))
	var safe := float(helm.get("safe", 0.0))
	var col := catch_tint(sp, safe) if safe > 0.0 else Color(0.5, 0.85, 1.0)
	col.a = 0.6 + 0.25 * sin(t * 5.0)
	for q in 4:
		var a0 := TAU * q / 4.0 + PI / 4.0 - 0.35
		draw_arc(tp, r, a0, a0 + 0.7, 8, col, w * 1.6)
	if safe > 0.0:
		# The line the chunk comes in on, from the mouth.
		var m: Array = FlightComputer.mouth(mine, tp)
		draw_dashed_line(m[0], tp, Color(col, 0.35), w, 8.0 / z)


## Your fixed guns' firing arcs: faint edges out from the ship for each way they
## face, brighter (and a cross on the aim) while you fire with no gun bearing.
func _draw_gun_arcs() -> void:
	var mine := world.player_ship(me)
	if mine == null:
		return
	var seen := {}
	var bears := false
	var to := aim_world - mine.pos
	for c in mine.cells:
		var w := mine.weapon(c)
		if w.is_empty() or w.get("auto", false):
			continue
		var arc := deg_to_rad(float(w.get("arc", 180.0)))
		if arc >= PI:
			bears = true
			continue
		var r := int(mine.cells[c].get("rot", 0))
		if to.length() > 1.0 and absf(mine.mount_dir(c).angle_to(to)) <= arc:
			bears = true
		seen["%d:%d" % [r, int(rad_to_deg(arc))]] = [r, arc]
	if seen.is_empty():
		return
	var z := camera.zoom.x if camera != null else 1.0
	var hot := mine.fire and not bears
	var col := Color(1.0, 0.45, 0.3, 0.55) if hot else Color(0.9, 0.8, 0.55, 0.13)
	var reach := mine.radius + 180.0 / sqrt(maxf(z, 0.2))
	for k in seen:
		var dir := ShipDesign.mount_dir(mine.f, int(seen[k][0]))
		var arc: float = seen[k][1]
		for sgn in [-1.0, 1.0]:
			var e := VMath.rotate(dir, sgn * arc)
			draw_line(mine.pos + e * mine.radius, mine.pos + e * reach, col, 1.3 / z)
		draw_arc(mine.pos, reach, dir.angle() - arc, dir.angle() + arc, 16, Color(col, col.a * 0.6), 1.0 / z)
	if hot:
		var k2 := 7.0 / z
		draw_line(aim_world + Vector2(-k2, -k2), aim_world + Vector2(k2, k2), col, 2.0 / z)
		draw_line(aim_world + Vector2(-k2, k2), aim_world + Vector2(k2, -k2), col, 2.0 / z)


## The right-drag in progress: before it moves, a line to where a click would point
## the ship; once dragging, the velocity it will set, as an arrow one second of
## flight long from the ship (against the thing it started on, which is ringed).
func _draw_drag() -> void:
	if drag.is_empty():
		return
	var mine := world.player_ship(me)
	if mine == null:
		return
	var z := camera.zoom.x if camera != null else 1.0
	var w := 1.5 / z
	var fs := int(clampf(12.0 / z, 9.0, 32.0))
	if not drag.get("moved", false):
		var aim: Vector2 = drag.aim
		var d := aim - mine.pos
		if d.length() > 1.0:
			draw_dashed_line(mine.pos + d.normalized() * mine.radius, aim, Color(0.55, 1.0, 0.75, 0.45), w, 10.0 / z)
		return
	var from := mine.pos
	var vec: Vector2 = drag.vec
	var col := Color(1.0, 0.75, 0.35, 0.95)
	if drag.get("target", false):
		# What the velocity is set against.
		var tp: Vector2 = drag.from
		draw_arc(tp, float(drag.radius) + 12.0 / sqrt(maxf(z, 0.2)), 0.0, TAU, 32, Color(col, 0.6), w)
		draw_dashed_line(tp, from, Color(col, 0.25), w, 8.0 / z)
	if vec == Vector2.ZERO:
		draw_string(font, from + Vector2(14.0 / z, -10.0 / z), "MATCH" if drag.get("target", false) else "STOP", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		return
	var tip := from + vec
	var dir := vec.normalized()
	var k := 12.0 / sqrt(maxf(z, 0.2))
	draw_line(from, tip, col, w * 1.4)
	draw_line(tip, tip - dir * k + VMath.right_of(dir) * k * 0.55, col, w * 1.4)
	draw_line(tip, tip - dir * k - VMath.right_of(dir) * k * 0.55, col, w * 1.4)
	draw_string(font, tip + Vector2(8.0 / z, -8.0 / z), "%d m/s%s" % [int(vec.length()), " rel" if drag.get("target", false) else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Colour for how a chunk would meet an intake: green goes in clean, amber a knock,
## red dents the intake.
static func catch_tint(dv: float, catch: float) -> Color:
	if dv <= catch:
		return Color(0.45, 1.0, 0.55)
	if dv <= catch + 35.0:
		return Color(1.0, 0.78, 0.3)
	return Color(1.0, 0.35, 0.28)


const MARK_RANGE := 520.0


## Corner marks on the scrap near your ship, tinted by its speed against yours, and
## the closing speed of the chunk your intake is pointed at.
func _draw_catch_marks(vis: Rect2) -> void:
	var mine := world.player_ship(me)
	if mine == null or int(mine.stats.get("intakes", 0)) == 0:
		return
	var z := camera.zoom.x if camera != null else 1.0
	if z < 0.22:
		return
	var ms := SimWorld.intake_mouths(mine)
	var room := int(mine.stats.get("hold", 0)) - SimWorld.hold_used(mine)
	var best: SimPickup = null
	var best_score := INF
	var best_mouth := Vector2.ZERO
	var best_out := Vector2.ZERO
	var w := 1.2 / z
	var marks := 0
	var full := room <= 0
	var best_full := false
	for p in world.pickups:
		if p.kind == "blueprint" or not vis.has_point(p.pos):
			continue
		var d2 := (p.pos - mine.pos).length_squared()
		if d2 > MARK_RANGE * MARK_RANGE:
			continue
		full = room < (SimWorld.PART_SPACE if p.kind == "part" else 1)
		if p.kind == "ice":
			full = mine.fuel >= float(mine.stats.get("fuel", 0.0)) - 1.0
		marks += 1
		if marks > 14:
			break
		var catch := SimWorld.catch_speed(p)
		var dv := (p.vel - mine.vel).length()
		var col := Color(0.6, 0.6, 0.6) if full else catch_tint(dv, catch)
		# In an arm's grip or a drone's push: it is coming in safely.
		var handled := p.held >= 0 or p.hauled >= 0
		if handled:
			col = catch_tint(0.0, catch)
		var r := Parts.CELL * 0.85 if p.kind == "part" else 9.0 + sqrt(minf(float(p.value) * (0.4 if p.kind == "ice" else 1.0), 48.0)) * 1.6
		r = maxf(r, 6.0 / z)
		var a := clampf(1.2 - sqrt(d2) / MARK_RANGE, 0.15, 0.6)
		col.a = a
		var l := r * 0.45
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var k: Vector2 = p.pos + c * r
			ShipArt.fill(self, Rect2(minf(k.x, k.x - c.x * l), k.y - w * 0.5, l, w), col)
			ShipArt.fill(self, Rect2(k.x - w * 0.5, minf(k.y, k.y - c.y * l), w, l), col)
		for m in ms:
			var to: Vector2 = p.pos - m[0]
			var dm := to.length()
			if not handled and dm < 600.0 and to.dot(m[1]) > dm * 0.8:
				# Ahead of an intake: score by distance off its axis and range.
				var sc := dm + absf(VMath.side(m[1], to)) * 3.0
				if sc < best_score:
					best_score = sc
					best_full = full
					best = p
					best_mouth = m[0]
					best_out = m[1]
	if best == null or best_full:
		return
	var relv := best.vel - SimWorld.point_vel(mine, best_mouth)
	var rel := relv.length()
	var safe := SimWorld.catch_speed(best)
	var tint := catch_tint(rel, safe)
	var fs := int(clampf(12.0 / z, 10.0, 40.0))
	var label := "Δv %d" % int(round(rel)) + ("  will dent the intake" if rel > safe + 35.0 else "")
	draw_string(font, best.pos + Vector2(22.0, -12.0) / z, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(tint, 0.9))


## Cutting torches at work: a white-hot jet from the hull to the seam, sparks where
## it bites and a ring filling round the part as it comes loose. A torch that can't
## bite (the two ships slipping past each other) only sputters, red. With no torch
## lit, the part it would cut is bracketed, so captains can see what F will do.
func _draw_torches(vis: Rect2) -> void:
	var z := camera.zoom.x if camera != null else 1.0
	# Scavengers cutting chips off a rock: a thin amber beam and a spit of sparks.
	for o in world.ships:
		if o.kind != "scavenger" or not o.ai.has("mine_at") or not vis.has_point(o.pos):
			continue
		var tip: Vector2 = o.ai.mine_at
		var from := o.pos + (tip - o.pos).normalized() * o.radius * 0.6
		var fl := 0.6 + 0.4 * sin(t * 41.0 + float(o.id))
		draw_line(from, tip, Color(1.0, 0.6, 0.25, 0.25 * fl), 4.0 / z)
		draw_line(from, tip, Color(1.0, 0.9, 0.7, 0.7 * fl), 1.2 / z)
		if randf() < 0.35:
			fx.spark_jet(tip, (tip - from).normalized(), Color(1.0, 0.7, 0.35))
	for i in world.players.size():
		var s := world.player_ship(i)
		if s == null or not vis.grow(400.0).has_point(s.pos):
			continue
		if s.cut.is_empty():
			if i == me and not s.cutting:
				var tg := world.cut_target(s)
				if not tg.is_empty():
					var w: SimShip = tg[0]
					_draw_brackets(w.cell_world(tg[1]), w.f, Parts.CELL * 0.62, Color(1.0, 0.7, 0.35, 0.35 + 0.15 * sin(t * 4.0)), 1.4 / z)
			continue
		var w := world.get_ship(int(s.cut.ship))
		if w == null or not w.cells.has(s.cut.cell):
			continue
		var at := w.cell_world(s.cut.cell)
		var from := SimWorld.torch_from(s, at)
		var on: bool = s.cut.get("on", false)
		var k := clampf(float(s.cut.t) / maxf(float(s.cut.total), 0.01), 0.0, 1.0)
		# The seam it is working: the side of the cell facing the torch.
		var seam := at + (from - at).normalized() * Parts.CELL * 0.45
		if on:
			var fl := 0.6 + 0.4 * sin(t * 47.0 + float(i))
			draw_line(from, seam, Color(1.0, 0.55, 0.2, 0.25 * fl), 5.0 / z)
			draw_line(from, seam, Color(0.85, 0.95, 1.0, 0.85 * fl), 1.6 / z)
			draw_circle(seam, (3.0 + 2.0 * fl) / z, Color(1.0, 0.95, 0.8, 0.9))
			if randf() < 0.6:
				var away := (seam - from).normalized()
				fx.spark_jet(seam, away, Color(1.0, 0.75, 0.35))
		else:
			if fmod(t * 9.0, 1.0) < 0.35:
				draw_line(from, seam, Color(1.0, 0.35, 0.25, 0.5), 1.2 / z)
			if i == me:
				var fs := int(clampf(12.0 / z, 10.0, 40.0))
				var why := "slipping  Δv %d" % int(round(float(s.cut.get("slip", 0.0)))) if float(s.cut.get("slip", 0.0)) > SimWorld.CUT_MATCH else "no power"
				draw_string(font, at + Vector2(20.0, 22.0) / z, why, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.5, 0.35, 0.9))
		_draw_brackets(at, w.f, Parts.CELL * 0.62, Color(1.0, 0.7, 0.35, 0.7), 1.4 / z)
		draw_arc(at, Parts.CELL * 0.9, -PI * 0.5, -PI * 0.5 + TAU * k, 32, Color(1.0, 0.8, 0.45, 0.8), 2.0 / z)


## Four corner brackets round a square of half-size r, turned to heading f.
func _draw_brackets(at: Vector2, f: Vector2, r: float, col: Color, width: float) -> void:
	var rt := VMath.right_of(f)
	var l := r * 0.45
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var k: Vector2 = at + rt * (c.x * r) - f * (c.y * r)
		draw_line(k, k - rt * (c.x * l), col, width)
		draw_line(k, k + f * (c.y * l), col, width)


## Chunks being drawn into an intake: [ship id, from and to in the ship's own frame,
## age, chunk id, value].
var swallows: Array = []
const SWALLOW_TIME := 0.32


func _add_swallow(e: Dictionary) -> void:
	var s := world.get_ship(int(e.get("ship", -1)))
	if s == null or not e.has("at"):
		return
	swallows.append([s.id, VMath.to_local(s.pos, s.f, e.pos), VMath.to_local(s.pos, s.f, e.at), 0.0, int(e.get("id", 0)), float(e.get("value", 4)), str(e.get("part", ""))])


func _draw_swallows(delta: float) -> void:
	var keep: Array = []
	for sw in swallows:
		sw[3] += delta
		var s := world.get_ship(int(sw[0]))
		if s == null or sw[3] >= SWALLOW_TIME:
			continue
		keep.append(sw)
		var k: float = sw[3] / SWALLOW_TIME
		k = k * k * (3.0 - 2.0 * k)
		var lp: Vector2 = (sw[1] as Vector2).lerp(sw[2], k)
		if sw[6] != "":
			_draw_loose_part(VMath.to_world(s.pos, s.f, lp), sw[4], sw[6], 1.0 - 0.7 * k, 1.0)
		else:
			_draw_chunk(VMath.to_world(s.pos, s.f, lp), sw[4], sw[5] * (1.0 - 0.75 * k), 1.0, false)
	swallows = keep


## Shots are drawn as they would show on a long exposure: a streak as long as the
## distance the round covers in a 30th of a second, against the ship it left.
const STREAK := 1.0 / 30.0


func _draw_shot(sh: SimShot) -> void:
	var col := Color(1.0, 0.95, 0.6) if sh.team == 0 else Color(1.0, 0.45, 0.3)
	var own := sh.vel - sh.carry
	var spd := own.length()
	var dir := own / maxf(spd, 1.0)
	var tail := spd * STREAK
	match sh.kind:
		"cannon":
			# A tracer: a dim glowing tail and a hot head.
			var tc := Color(1.0, 0.72, 0.4) if sh.team == 0 else Color(1.0, 0.42, 0.28)
			draw_line(sh.pos - dir * tail, sh.pos, Color(tc, 0.28), 3.0)
			draw_line(sh.pos - dir * tail * 0.45, sh.pos, Color(1.0, 0.92, 0.75) if sh.team == 0 else tc.lightened(0.3), 1.6)
		"flak":
			draw_line(sh.pos - dir * tail * 0.6, sh.pos, Color(col, 0.7), 2.0)
		"pdc":
			draw_line(sh.pos - dir * tail, sh.pos, Color(col, 0.75), 1.2)
		"rocket":
			var rcol := Color(0.7, 0.68, 0.64)
			draw_line(sh.pos - dir * 9.0, sh.pos + dir * 5.0, rcol, 3.5)
			# The motor's flame grows as it burns up to speed.
			var burn := 0.0 if sh.age < 0.12 else clampf(spd / maxf(sh.speed, 1.0), 0.3, 1.0)
			if burn > 0.0:
				draw_line(sh.pos - dir * 9.0, sh.pos - dir * (9.0 + 22.0 * burn), Color(1.0, 0.7, 0.35, 0.8), 3.0)
				draw_line(sh.pos - dir * 9.0, sh.pos - dir * (9.0 + 10.0 * burn), Color(1.0, 0.95, 0.8), 1.5)
		"rail":
			# A slug at five kilometres a second: a needle of light.
			var rc := Color(0.7, 0.92, 1.0) if sh.team == 0 else Color(1.0, 0.6, 0.9)
			draw_line(sh.pos - dir * tail, sh.pos, Color(rc, 0.3), 6.0)
			draw_line(sh.pos - dir * tail, sh.pos, Color(1, 1, 1, 0.95), 2.0)
		"ion":
			var ic := Color(0.55, 0.82, 1.0) if sh.team == 0 else Color(0.8, 0.5, 1.0)
			draw_line(sh.pos - dir * tail, sh.pos, Color(ic, 0.35), 4.0)
			_tri_disc(sh.pos, 4.5, Color(ic, 0.35))
			_tri_disc(sh.pos, 2.2, ic.lightened(0.5))
		"missile":
			var p := dir.orthogonal()
			var tri := PackedVector2Array([sh.pos + dir * 8.0, sh.pos - dir * 6.0 + p * 4.0, sh.pos - dir * 6.0 - p * 4.0])
			_tri_poly(tri, Color(0.62, 0.62, 0.6))
			draw_line(sh.pos - dir * 6.0, sh.pos - dir * 24.0, Color(1.0, 0.7, 0.35, 0.75), 3.0)
			draw_line(sh.pos - dir * 6.0, sh.pos - dir * 13.0, Color(1.0, 0.95, 0.8), 1.5)
		_:
			draw_line(sh.pos - dir * tail, sh.pos, Color(col, 0.7), 2.0)


## Rail slugs leave a trail of ionised gas that hangs a moment: [from, to, life].
var rail_trails: Dictionary = {}
const RAIL_TRAIL := 1.4


func _track_rails(delta: float) -> void:
	if world == null:
		return
	var live := {}
	for sh in world.shots:
		if sh.kind == "rail":
			live[sh.id] = true
			if not rail_trails.has(sh.id):
				rail_trails[sh.id] = [sh.pos - (sh.vel - sh.carry) * SimWorld.DT, sh.pos, RAIL_TRAIL, sh.team]
			else:
				rail_trails[sh.id][1] = sh.pos
	for id in rail_trails.keys():
		if not live.has(id):
			rail_trails[id][2] -= delta
			if rail_trails[id][2] <= 0.0:
				rail_trails.erase(id)


func _draw_rail_trails(vis: Rect2) -> void:
	for id in rail_trails:
		var tr: Array = rail_trails[id]
		var a: float = clampf(tr[2] / RAIL_TRAIL, 0.0, 1.0)
		var from: Vector2 = tr[0]
		var to: Vector2 = tr[1]
		if not vis.intersects(Rect2(from, Vector2.ZERO).expand(to)):
			continue
		var tc := Color(0.6, 0.85, 1.0) if tr[3] == 0 else Color(1.0, 0.55, 0.85)
		# It spreads and dims as it cools.
		draw_line(from, to, Color(tc, 0.12 * a), 4.0 + 10.0 * (1.0 - a))
		draw_line(from, to, Color(tc, 0.35 * a * a), 1.5)


## Dust and nebula banks, on their own layer under the smoke.
func _draw_backdrop() -> void:
	if world == null:
		return
	var vis := _visible_rect()
	_draw_dust(vis)
	_draw_nebula(vis)
	_draw_storms(vis)


## Nebula sectors fill with slow banks of dust and gas.
func _draw_nebula(vis: Rect2) -> void:
	var S := SimWorld.SECTOR
	var x0 := int(floor(vis.position.x / S)) - 1
	var y0 := int(floor(vis.position.y / S)) - 1
	var x1 := int(floor(vis.end.x / S)) + 1
	var y1 := int(floor(vis.end.y / S)) + 1
	if (x1 - x0) * (y1 - y0) > 64:
		return
	for sy in range(y0, y1 + 1):
		for sx in range(x0, x1 + 1):
			var sc := Vector2i(sx, sy)
			if not world.nebula_at(sc):
				continue
			var r := SimRng.new(SimRng.hash3(77, sx, sy))
			# One hue per patch of nebula: cold teal gas or warm rust dust.
			var hue := Color(0.16, 0.42, 0.48) if SimRng.hash3(78, int(floor(sx / 2.0)), int(floor(sy / 2.0))) % 2 == 0 else Color(0.55, 0.32, 0.2)
			for i in 8:
				# Draw every random number first, so a bank's look doesn't depend on what's on screen.
				var p := (Vector2(sc) + Vector2(r.range_f(0.0, 1.0), r.range_f(0.0, 1.0))) * S
				var rad := r.range_f(380.0, 760.0)
				var bright := r.range_f(0.7, 1.25)
				var alpha := r.range_f(0.22, 0.4)
				var drift := Vector2(sin(t * 0.05 + i), cos(t * 0.04 + i * 1.7)) * 40.0
				var dark := i >= 6
				if not vis.grow(rad).has_point(p):
					continue
				var col := Color(0.02, 0.02, 0.025, 0.4) if dark else Color(hue * bright, alpha)
				backdrop.draw_texture_rect(smoke.glow, Rect2(p + drift - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, col)


## Ion storm sectors: a cold violet haze, lit now and then by arcs of discharge.
func _draw_storms(vis: Rect2) -> void:
	var S := SimWorld.SECTOR
	var x0 := int(floor(vis.position.x / S)) - 1
	var y0 := int(floor(vis.position.y / S)) - 1
	var x1 := int(floor(vis.end.x / S)) + 1
	var y1 := int(floor(vis.end.y / S)) + 1
	if (x1 - x0) * (y1 - y0) > 64:
		return
	for sy in range(y0, y1 + 1):
		for sx in range(x0, x1 + 1):
			var sc := Vector2i(sx, sy)
			if not world.storm_at(sc):
				continue
			var r := SimRng.new(SimRng.hash3(91, sx, sy))
			for i in 7:
				var p := (Vector2(sc) + Vector2(r.range_f(0.0, 1.0), r.range_f(0.0, 1.0))) * S
				var rad := r.range_f(420.0, 800.0)
				var alpha := r.range_f(0.3, 0.5)
				var phase := r.range_f(0.0, 6.28)
				if not vis.grow(rad).has_point(p):
					continue
				var pulse := 0.8 + 0.2 * sin(t * 0.7 + phase)
				var col := Color(0.32, 0.36, 0.85, alpha * pulse) if i % 3 != 2 else Color(0.5, 0.25, 0.7, alpha * pulse)
				backdrop.draw_texture_rect(smoke.glow, Rect2(p - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, col)
				# Discharge: a jagged arc that flickers for a moment every few seconds.
				var cycle := fmod(t * 0.6 + phase, 2.5)
				if cycle < 0.18:
					var ar := SimRng.new(SimRng.hash3(sx * 31 + i, sy, int(t * 0.6 + phase)))
					var a := p + Vector2(ar.range_f(-rad, rad), ar.range_f(-rad, rad)) * 0.5
					var dir := Vector2.from_angle(ar.range_f(0.0, 6.28))
					var pts := PackedVector2Array([a])
					for k in 9:
						a += dir * ar.range_f(30.0, 70.0) + dir.orthogonal() * ar.range_f(-35.0, 35.0)
						pts.append(a)
					var fl := 1.0 - cycle / 0.18
					backdrop.draw_polyline(pts, Color(0.55, 0.65, 1.0, 0.35 * fl), 7.0)
					backdrop.draw_polyline(pts, Color(0.85, 0.9, 1.0, 0.9 * fl), 2.0)


## Tow cables: a sagging line when slack, a straight one when taut.
func _draw_tows() -> void:
	for i in world.players.size():
		var s := world.player_ship(i)
		if s == null or s.tow < 0:
			continue
		var w := world.get_ship(s.tow)
		if w == null:
			continue
		var a := s.pos - s.f * s.radius * 0.6
		var b := w.pos
		var d := b - a
		var rope := s.radius + w.radius + SimWorld.TOW_SLACK
		var sag := clampf(1.0 - d.length() / rope, 0.0, 1.0) * 40.0
		var pts := PackedVector2Array()
		for k in 13:
			var u := float(k) / 12.0
			pts.append(a + d * u + d.orthogonal().normalized() * sin(u * PI) * sag)
		draw_polyline(pts, Color(0.05, 0.05, 0.05, 0.8), 4.0, true)
		draw_polyline(pts, Color(0.62, 0.6, 0.55, 0.9), 1.6, true)
		draw_circle(b, 4.0, Color(UiTheme.ACCENT, 0.6 + 0.3 * sin(t * 5.0)))


## Faint specks fixed in the world, so speed and drift are easy to feel.
func _draw_dust(vis: Rect2) -> void:
	var tile := 400.0
	var x0 := int(floor(vis.position.x / tile))
	var y0 := int(floor(vis.position.y / tile))
	var x1 := int(floor(vis.end.x / tile))
	var y1 := int(floor(vis.end.y / tile))
	if (x1 - x0) * (y1 - y0) > 200:
		return
	var tier := world.danger_at(camera.get_screen_center_position()) if world != null else 0.0
	var col := Color(0.5, 0.7, 0.9, 0.35).lerp(Color(0.9, 0.5, 0.5, 0.35), clampf(tier / 5.0, 0.0, 1.0))
	for ty in range(y0, y1 + 1):
		for tx in range(x0, x1 + 1):
			var h := SimRng.hash3(tx, ty, 4242)
			for i in 6:
				h = SimRng.mix(h + i)
				var p := Vector2(tx * tile + float(h & 1023) / 1023.0 * tile, ty * tile + float((h >> 10) & 1023) / 1023.0 * tile)
				var sz := 1.0 + float((h >> 20) & 3) * 0.5
				backdrop.draw_rect(Rect2(p, Vector2(sz, sz)), col)


# ---------------------------------------------------------------- asteroids

var rock_shapes: Dictionary = {}
var rock_flash: Dictionary = {}


func _rock_shape(rk: SimRock) -> PackedVector2Array:
	var key := rk.look * 1000 + int(rk.radius)
	if rock_shapes.has(key):
		return rock_shapes[key]
	var r := SimRng.new(rk.look + 1)
	var n := 9 + int(rk.radius / 10.0)
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * (float(i) + r.range_f(-0.3, 0.3)) / float(n)
		var d := rk.radius * r.range_f(0.86, 1.08)
		pts.append(Vector2(cos(a), sin(a)) * d)
	rock_shapes[key] = pts
	return pts


## Every rock on screen in two draw calls: their faces in one triangle array, then
## every edge, rim, crater, crack and vein as lines (Godot batches runs of lines; each
## polygon, polyline or arc would be a call of its own, and a browser pays per call).
func _draw_rocks(vis: Rect2) -> void:
	var shown: Array = []
	# Zoomed right out the slow spin can't be seen: the shapes stand still (and cost
	# no per-frame turning).
	var near := camera.zoom.x > 0.3
	for rk in world.rocks:
		if not vis.grow(rk.radius).has_point(rk.pos):
			continue
		var spin := t * (0.05 + float(rk.look % 7) * 0.012) * (1.0 if rk.look % 2 == 0 else -1.0)
		var pts: PackedVector2Array
		if near:
			var base := _rock_shape(rk)
			var c := cos(spin)
			var sn := sin(spin)
			pts = PackedVector2Array()
			for v in base:
				pts.append(rk.pos + Vector2(v.x * c - v.y * sn, v.x * sn + v.y * c))
		else:
			pts = _rock_still(rk)
		var fl: float = rock_flash.get(rk.id, 0.0)
		var deep := clampf(rk.tier / 5.0, 0.0, 1.0)
		var face := Color(0.1, 0.095, 0.09).lerp(Color(0.13, 0.08, 0.07), deep)
		if rk.ice:
			face = Color(0.15, 0.19, 0.22)
		_tri_fan(rk.pos, pts, face.lerp(Color(0.35, 0.3, 0.28), fl * 0.5))
		shown.append([rk, pts, spin, fl, deep])
	_tri_flush()
	# Seen from far off, the outline is all that shows: every rock's in one call.
	if not near:
		_draw_rock_outlines(shown)
		return
	for e in shown:
		_draw_rock_lines(e[0], e[1], e[2], e[3], e[4], near)


## A rock's outline in the world, unturned (rocks never move), kept per rock.
var _rock_still_pts := {}
func _rock_still(rk: SimRock) -> PackedVector2Array:
	var pts: PackedVector2Array = _rock_still_pts.get(rk.id, PackedVector2Array())
	if pts.is_empty():
		for v in _rock_shape(rk):
			pts.append(rk.pos + v)
		if _rock_still_pts.size() > 2000:
			_rock_still_pts.clear()
		_rock_still_pts[rk.id] = pts
	return pts


## Zoomed out: just the edges of every rock on screen, in one batch of lines.
func _draw_rock_outlines(shown: Array) -> void:
	var segs := PackedVector2Array()
	var cols := PackedColorArray()
	for e in shown:
		var rk: SimRock = e[0]
		var pts: PackedVector2Array = e[1]
		var fl: float = e[3]
		var col := Color(0.45, 0.42, 0.38).lerp(Color(0.55, 0.38, 0.32), e[4]).lerp(Color(1, 0.9, 0.8), fl)
		if rk.ice:
			col = Color(0.55, 0.72, 0.82).lerp(Color(1, 1, 1), fl)
		elif rk.rich:
			col = Color(0.85, 0.7, 0.35)
		var n := pts.size()
		for i in n:
			segs.append(pts[i])
			segs.append(pts[(i + 1) % n])
			cols.append(col)
	if not segs.is_empty():
		draw_multiline_colors(segs, cols, -1.0)


func _draw_rock_lines(rk: SimRock, pts: PackedVector2Array, spin: float, fl: float, deep: float, near: bool) -> void:
	var c := cos(spin)
	var sn := sin(spin)
	var edge := Color(0.3, 0.28, 0.26).lerp(Color(0.4, 0.26, 0.22), deep).lerp(Color(1, 0.9, 0.8), fl)
	var lit := Color(0.62, 0.57, 0.5).lerp(Color(0.7, 0.48, 0.38), deep).lerp(Color(1, 0.9, 0.8), fl)
	if rk.ice:
		edge = Color(0.42, 0.55, 0.62).lerp(Color(1, 1, 1), fl)
		lit = Color(0.8, 0.92, 1.0).lerp(Color(1, 1, 1), fl)
	var n := pts.size()
	var ring := PackedVector2Array()
	for i in n:
		ring.append(pts[i])
		ring.append(pts[(i + 1) % n])
	draw_multiline(ring, edge, 1.5, true)
	# Sunlit rim on the faces turned toward the star (upper left, like the planets).
	for i in n:
		var seg := pts[(i + 1) % n] - pts[i]
		var k := Vector2(seg.y, -seg.x).normalized().dot(Vector2(-0.6, -0.8))
		if k > 0.2:
			draw_line(pts[i], pts[(i + 1) % n], Color(lit, k), 2.0, true)
	if not near:
		return
	# A few craters, then cracks as it takes damage.
	var r := SimRng.new(rk.look + 7)
	for i in 1 + int(rk.radius / 30.0):
		var off := Vector2(r.range_f(-0.5, 0.5), r.range_f(-0.5, 0.5)) * rk.radius
		off = Vector2(off.x * c - off.y * sn, off.x * sn + off.y * c)
		var cr := rk.radius * r.range_f(0.1, 0.2)
		var arc := PackedVector2Array()
		for k in 10:
			arc.append(rk.pos + off + Vector2.from_angle(TAU * k / 10.0) * cr)
			arc.append(rk.pos + off + Vector2.from_angle(TAU * (k + 1) / 10.0) * cr)
		draw_multiline(arc, edge * Color(1, 1, 1, 0.35), 1.5)
	var dmg := 1.0 - rk.hp / rk.max_hp
	if dmg > 0.15:
		var cracks := int(dmg * 5.0)
		for i in cracks:
			var a := spin + r.range_f(0.0, TAU)
			var p0 := rk.pos + Vector2(cos(a), sin(a)) * rk.radius * 0.95
			var p1 := rk.pos + Vector2(cos(a + 0.4), sin(a + 0.4)) * rk.radius * r.range_f(0.2, 0.5)
			draw_line(p0, p1, Color(1.0, 0.75, 0.45, 0.35 + dmg * 0.4), 1.5)
	if rk.rich:
		# Glinting metal veins.
		var vr := SimRng.new(rk.look + 99)
		for i in 2 + int(rk.radius / 25.0):
			var a := spin + vr.range_f(0.0, TAU)
			var p0 := rk.pos + Vector2(cos(a), sin(a)) * rk.radius * vr.range_f(0.1, 0.5)
			var p1 := p0 + Vector2(cos(a + 1.2), sin(a + 1.2)) * rk.radius * vr.range_f(0.25, 0.45)
			var glint := 0.55 + 0.35 * sin(t * 3.0 + float(i) * 1.7 + float(rk.look % 11))
			draw_line(p0, p1, Color(1.0, 0.82, 0.3, glint), 2.5)
		draw_multiline(ring, Color(1.0, 0.8, 0.35, 0.35), 1.0, true)


# ---------------------------------------------------------------- triangle batch

## Filled shapes gathered up and drawn as one triangle array (one draw call) by _tri_flush.
var _tri := PackedVector2Array()
var _tri_col := PackedColorArray()
var _tri_idx := PackedInt32Array()


## A polygon that every point of can see `center` (a rock, a disc), as a fan.
func _tri_fan(center: Vector2, pts: PackedVector2Array, col: Color) -> void:
	var b := _tri.size()
	var n := pts.size()
	_tri.append(center)
	_tri.append_array(pts)
	for i in n + 1:
		_tri_col.append(col)
	for i in n:
		_tri_idx.append(b)
		_tri_idx.append(b + 1 + i)
		_tri_idx.append(b + 1 + (i + 1) % n)


## A convex polygon (a fan from its first point).
func _tri_poly(pts: PackedVector2Array, col: Color) -> void:
	var b := _tri.size()
	_tri.append_array(pts)
	for i in pts.size():
		_tri_col.append(col)
	for i in range(1, pts.size() - 1):
		_tri_idx.append(b)
		_tri_idx.append(b + i)
		_tri_idx.append(b + i + 1)


## A small disc (an octagon).
func _tri_disc(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 8:
		pts.append(c + DISC[k] * r)
	_tri_poly(pts, col)


const DISC := [Vector2(1, 0), Vector2(0.7071, 0.7071), Vector2(0, 1), Vector2(-0.7071, 0.7071),
	Vector2(-1, 0), Vector2(-0.7071, -0.7071), Vector2(0, -1), Vector2(0.7071, -0.7071)]


func _tri_flush() -> void:
	if _tri_idx.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _tri_idx, _tri, _tri_col)
	_tri = PackedVector2Array()
	_tri_col = PackedColorArray()
	_tri_idx = PackedInt32Array()


# ---------------------------------------------------------------- escape pods

## [from, start time, player]: pods racing home after a ship is lost.
var pods: Array = []


func _pod_k(pod: Array) -> float:
	return (t - float(pod[1])) / SimWorld.RESPAWN_TIME


func pod_pos(player: int) -> Vector2:
	for pod in pods:
		if pod[2] == player and _pod_k(pod) < 1.0:
			var k := clampf(_pod_k(pod), 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k)
			return (pod[0] as Vector2).lerp(Vector2(0, 40), e)
	return Vector2.INF


func _draw_pods() -> void:
	var keep: Array = []
	for pod in pods:
		var k := _pod_k(pod)
		if k >= 1.0:
			continue
		keep.append(pod)
		var p := pod_pos(pod[2])
		var dir := (Vector2(0, 40) - (pod[0] as Vector2)).normalized()
		var col := ShipArt.team_tint(0, "", pod[2])
		for i in 8:
			var tp := p - dir * float(i) * 14.0
			draw_circle(tp, 5.0 - i * 0.5, Color(col, 0.5 - i * 0.06))
		draw_circle(p, 6.0, Color(1, 1, 1))
		draw_arc(p, 9.0, 0.0, TAU, 16, col, 2.0)
	pods = keep


# ---------------------------------------------------------------- debris

## Broken-off parts tumbling away: [pos, vel, angle, spin, life, part, tint]
var debris: Array = []
const DEBRIS_LIFE := 3.0


func _add_debris(p: Vector2, vel: Vector2, f: Vector2, part: String, tint: Color) -> void:
	if debris.size() > 160:
		debris.pop_front()
	var kick := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 70.0
	debris.append([p, vel + kick, ShipArt.heading_angle(f), randf_range(-3.0, 3.0), DEBRIS_LIFE, part, tint.darkened(0.35)])


func _draw_debris(vis: Rect2) -> void:
	var dt := get_process_delta_time()
	var keep: Array = []
	for d in debris:
		d[4] -= dt
		if d[4] <= 0.0:
			continue
		d[1] = (d[1] as Vector2) * (1.0 - 0.6 * dt)
		d[0] += d[1] * dt
		d[2] += d[3] * dt
		keep.append(d)
		if not vis.has_point(d[0]):
			continue
		var k: float = clampf(d[4] / 1.2, 0.0, 1.0)
		ShipArt.xf = Transform2D(d[2], Vector2.ONE * (0.4 + 0.6 * k), 0.0, d[0])
		draw_set_transform_matrix(ShipArt.xf)
		ShipArt.draw_part(self, d[5], Vector2.ZERO, d[6], t, Vector2(0, -1), 0.0, 0.25)
	ShipArt.xf = Transform2D.IDENTITY
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	debris = keep
