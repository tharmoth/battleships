## The star map (Tab): every sector you have visited, tinted by the faction that holds
## it, with the danger bands, home, the Dreadnought and everything nearby.
class_name MapView
extends Control

const DANGER := SimWorld.DANGER

var world: SimWorld
var me: int = 0
var font: Font
var t := 0.0
## Where the captain wants to go (Vector2.INF: nowhere). Shown on the HUD.
var waypoint := Vector2.INF
var _c := Vector2.ZERO
var _k := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	font = ThemeDB.fallback_font
	hide()


func _gui_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		waypoint = (mb.position - _c) / _k
		if world != null and world.rooms_on:
			# A room on the chart: head for its middle.
			var r := SimRooms.room_of(waypoint)
			waypoint = SimRooms.center(r) if SimRooms.charted(world, r) >= 0 else Vector2.INF
		accept_event()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		waypoint = Vector2.INF
		accept_event()


func _process(delta: float) -> void:
	t += delta
	if visible:
		queue_redraw()


## The rooms on the chart, at true scale: bubbles, the gates between them, names.
func _draw_rooms(c: Vector2, k: float) -> void:
	var here := SimRooms.room_of(world.player_ship(me).pos) if world.player_ship(me) != null else SimRooms.HOME
	# Gate lines first, under the bubbles: from every room whose gates you have seen.
	for key in world.charted:
		var r := SimRooms.from_key(str(key))
		if int(world.charted[key]) < 2:
			continue
		for b in SimRooms.links(world.seed_value, r):
			var a := c + SimRooms.gate_pos(r, b) * k
			var z := c + SimRooms.gate_pos(b, r) * k
			draw_line(a, z, Color(0.6, 0.85, 1.0, 0.45), 2.0)
	for key in world.charted:
		var r := SimRooms.from_key(str(key))
		var lvl := int(world.charted[key])
		var rc := c + SimRooms.center(r) * k
		var rad := SimRooms.radius(r) * k
		var tier := SimRooms.room_tier(r, SimRooms.center(r))
		var col := Color(0.45, 0.92, 0.86).lerp(Color(1.0, 0.35, 0.25), clampf(tier / 6.0, 0.0, 1.0))
		if lvl <= 0:
			draw_arc(rc, rad, 0.0, TAU, 32, Color(0.6, 0.6, 0.65, 0.4), 1.0)
			draw_string(font, rc + Vector2(-20, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 14, Color(0.7, 0.7, 0.75, 0.6))
			continue
		draw_circle(rc, rad, Color(col, 0.10 if lvl >= 2 else 0.04))
		draw_arc(rc, rad, 0.0, TAU, 40, Color(col, 0.75 if r == here else 0.45), 2.5 if r == here else 1.5)
		var nm := SimRooms.name(world.seed_value, r)
		var dn: String = DANGER[mini(int(tier), DANGER.size() - 1)]
		var th: String = SimRooms.THEMES[SimRooms.theme(world, r)].name
		draw_string(font, rc + Vector2(-80, -rad - 16), nm + ("  ✓" if lvl >= 3 else ""), HORIZONTAL_ALIGNMENT_CENTER, 160, 12, Color(col, 0.9))
		draw_string(font, rc + Vector2(-80, -rad - 4), "%s · %s" % [dn, th], HORIZONTAL_ALIGNMENT_CENTER, 160, 10, Color(col, 0.65))


func _draw() -> void:
	if world == null:
		return
	var size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.015, 0.03, 0.97))
	var s := world.player_ship(me)
	var you := s.pos if s != null else Vector2.ZERO
	# Fit home, the boss and everything explored.
	var reach := maxf(world.boss_pos.length() + 1500.0, you.length() + 1500.0)
	if world.rooms_on:
		reach = you.length() + SimRooms.SPACING
		for key in world.charted:
			reach = maxf(reach, SimRooms.center(SimRooms.from_key(str(key))).length() + SimRooms.SPACING * 0.6)
	if world.arena:
		reach = you.length() + 2500.0
		for e in world.ships:
			if e.team == 1 and e.alive:
				reach = maxf(reach, e.pos.length() + 600.0)
	var c := size * 0.5 + Vector2(0, 10)
	var k := (minf(size.x, size.y) * 0.5 - 50.0) / reach
	_c = c
	_k = k
	if world.rooms_on:
		_draw_rooms(c, k)
	# Visited sectors.
	for sc in (world.sectors if not world.rooms_on else {}):
		var r := Rect2((Vector2(sc) * SimWorld.SECTOR) * k + c, Vector2.ONE * SimWorld.SECTOR * k)
		var center := (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR
		if center.length() < SimWorld.SAFE_RADIUS + 600.0:
			continue
		var col: Color = EnemyDesigner.FACTIONS[world.faction_at(sc)].tint
		draw_rect(r.grow(-1.0), Color(col, 0.13))
		if world.nebula_at(sc):
			# Hatched: a nebula you've been through.
			var n := 6
			for j in n:
				var u := r.position + Vector2(r.size.x * (j + 1.0) / n, 0)
				draw_line(u, u + Vector2(-r.size.x / n, r.size.y), Color(0.6, 0.6, 0.55, 0.25), 1.0)
		elif world.storm_at(sc):
			# Zigzag: an ion storm you've been through.
			var zz := PackedVector2Array()
			for j in 7:
				zz.append(r.position + Vector2(r.size.x * j / 6.0, r.size.y * (0.35 if j % 2 == 0 else 0.65)))
			draw_polyline(zz, Color(0.55, 0.7, 1.0, 0.45), 1.0)
	# Danger bands.
	for i in (DANGER.size() if not world.rooms_on else 0):
		var rr := (SimWorld.SAFE_RADIUS + i * SimWorld.TIER_DIST) * k
		var dc := Color(0.6, 1.0, 0.8).lerp(Color(1.0, 0.35, 0.3), clampf(i / 5.0, 0.0, 1.0))
		draw_arc(c, rr, 0.0, TAU, 96, Color(dc, 0.25), 1.0, true)
		# Labelled up and to the left, out of the way of YOU and the aces' names.
		draw_string(font, c + Vector2(-0.72, -0.69) * rr + Vector2(-60, -2), DANGER[i], HORIZONTAL_ALIGNMENT_RIGHT, 56, 11, Color(dc, 0.6))
	# Home.
	draw_circle(c, SimWorld.SAFE_RADIUS * k, Color(0.45, 0.92, 0.86, 0.08))
	draw_circle(c, 5.0, Color(0.45, 0.92, 0.86))
	draw_string(font, c + Vector2(8, 14), "HOME", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.45, 0.92, 0.86))
	# Rocks, wrecks and enemies near the captains (the only ones anyone can see).
	for rk in world.rocks:
		draw_circle(c + rk.pos * k, maxf(1.0, rk.radius * k), Color(1.0, 0.8, 0.3, 0.7) if rk.rich else (Color(0.65, 0.85, 1.0, 0.65) if rk.ice else Color(0.6, 0.55, 0.5, 0.5)))
	for o in world.ships:
		if o.team == 1 and o.kind != "boss":
			draw_circle(c + o.pos * k, 2.5, ShipArt.team_tint(o.team, o.kind, o.owner, o.faction))
	for p in world.pickups:
		if p.lost:
			draw_circle(c + p.pos * k, 3.5, Color(1.0, 0.85, 0.35))
		if p.kind == "blueprint":
			draw_rect(Rect2(c + p.pos * k - Vector2(3, 3), Vector2(6, 6)), Color(0.45, 0.92, 0.86))
	# Wanted aces' lairs (in rooms, once their room is scouted).
	for i in (0 if world.arena else world.ace_pos.size()):
		if world.rooms_on and SimRooms.charted(world, world.ace_rooms[i]) < 1:
			continue
		var ap: Vector2 = c + world.ace_pos[i] * k
		var nm: String = SimWorld.ACES[i].name
		if i in world.aces_dead:
			draw_line(ap - Vector2(5, 5), ap + Vector2(5, 5), Color(0.6, 0.6, 0.6), 1.5)
			draw_line(ap - Vector2(5, -5), ap + Vector2(5, -5), Color(0.6, 0.6, 0.6), 1.5)
			draw_string(font, ap + Vector2(9, 4), nm + " (bounty claimed)", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.6, 0.6))
		else:
			var star := PackedVector2Array()
			for j in 10:
				var rr := 7.0 if j % 2 == 0 else 3.0
				star.append(ap + VMath.rotate(Vector2(0, -rr), TAU * j / 10.0))
			draw_colored_polygon(star, Color(1.0, 0.82, 0.3))
			draw_string(font, ap + Vector2(10, 4), "WANTED: " + nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.82, 0.3))
	# Outposts in explored space.
	for sc in (world.sectors if not world.rooms_on else {}):
		if world.has_graveyard(sc):
			var gp: Vector2 = c + (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR * k
			draw_line(gp + Vector2(-4, -4), gp + Vector2(4, 4), Color(0.7, 0.7, 0.75, 0.9), 2.0)
			draw_line(gp + Vector2(-4, 4), gp + Vector2(4, -4), Color(0.7, 0.7, 0.75, 0.9), 2.0)
			draw_string(font, gp + Vector2(8, 4), "Graveyard", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.7, 0.7, 0.75, 0.85))
		if world.has_fort(sc):
			var op: Vector2 = c + (Vector2(sc) + Vector2(0.5, 0.5)) * SimWorld.SECTOR * k
			draw_rect(Rect2(op - Vector2(5, 5), Vector2(10, 10)), Color(1.0, 0.5, 0.35), false, 2.0)
			draw_rect(Rect2(op - Vector2(2, 2), Vector2(4, 4)), Color(1.0, 0.5, 0.35))
			draw_string(font, op + Vector2(9, 4), "Outpost", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.5, 0.35, 0.9))
	# A freighter calling for help.
	if world.distress.get("state", "") == "active":
		var civ := world.get_ship(int(world.distress.civ))
		if civ != null:
			var dp := c + civ.pos * k
			draw_arc(dp, 7.0, 0.0, TAU, 16, ShipArt.CIVILIAN_TINT, 2.0)
			draw_string(font, dp + Vector2(10, 4), "MAYDAY: " + civ.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ShipArt.CIVILIAN_TINT)
	var esc := world.get_ship(int(world.escort.get("civ", -1)))
	if esc != null:
		var ep := c + esc.pos * k
		draw_arc(ep, 6.0, 0.0, TAU, 16, ShipArt.CIVILIAN_TINT, 2.0)
		draw_string(font, ep + Vector2(10, 4), "Escort: " + esc.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ShipArt.CIVILIAN_TINT)
	# Hired mercs, and a raid on the station.
	for o in world.ships:
		if o.kind == "wingman":
			var wp := c + o.pos * k
			draw_circle(wp, 3.5, ShipArt.WINGMAN_TINT)
			draw_string(font, wp + Vector2(8, 4), "Wingman " + o.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(ShipArt.WINGMAN_TINT, 0.85))
	if not world.raid.is_empty():
		draw_string(font, c + Vector2(-40, -18), "RAID!", HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Color(1.0, 0.45, 0.3, 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.006)))
	# The station's job.
	var jc: Dictionary = world.contract
	if (jc.get("kind", "") == "beacon" or jc.get("kind", "") == "escort") and int(jc.have) < int(jc.need):
		var jp := c + Vector2(float(jc.x), float(jc.y)) * k
		var dia := PackedVector2Array([jp + Vector2(0, -7), jp + Vector2(5, 0), jp + Vector2(0, 7), jp + Vector2(-5, 0), jp + Vector2(0, -7)])
		draw_polyline(dia, Color(0.62, 0.78, 0.8), 2.0)
		draw_string(font, jp + Vector2(9, 4), "Survey beacon (job)" if jc.kind == "beacon" else "Jump point (escort job)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.78, 0.8))
	# The Dreadnought.
	var bp := c + world.boss_pos * k
	if world.arena or (world.rooms_on and SimRooms.charted(world, world.boss_room) < 1):
		pass
	elif world.boss_defeated:
		draw_arc(bp, 7.0, 0.0, TAU, 16, Color(0.6, 0.6, 0.6), 1.5)
		draw_string(font, bp + Vector2(10, 4), SimWorld.boss_name(world.boss_level - 1) + " (destroyed)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.6, 0.6))
	else:
		var pulse := 0.6 + 0.4 * sin(t * 4.0)
		draw_arc(bp, 8.0 + 3.0 * pulse, 0.0, TAU, 20, Color(1.0, 0.55, 0.2, pulse), 2.0)
		draw_string(font, bp + Vector2(12, 4), "???", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.55, 0.2))
	# Captains.
	for i in world.players.size():
		var ps := world.player_ship(i)
		if ps == null:
			continue
		var col := ShipArt.team_tint(0, "", i)
		var pp := c + ps.pos * k
		draw_circle(pp, 5.0 if i == me else 4.0, col)
		draw_line(pp, pp + ps.f * 14.0, col, 2.0)
		draw_string(font, pp + Vector2(8, -6), "YOU" if i == me else str(world.players[i].name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	# Legend.
	var y := size.y - 24.0
	var x := 24.0
	draw_string(font, Vector2(x, 34), "STAR MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UiTheme.ACCENT)
	draw_string(font, Vector2(x, 54), "Tab to close  ·  click to set a waypoint, right click to clear it", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.MUTED)
	if waypoint != Vector2.INF:
		var wp := c + waypoint * k
		draw_line(wp + Vector2(-7, 0), wp + Vector2(7, 0), Color(0.6, 1.0, 0.6), 2.0)
		draw_line(wp + Vector2(0, -7), wp + Vector2(0, 7), Color(0.6, 1.0, 0.6), 2.0)
		draw_arc(wp, 10.0, 0.0, TAU, 20, Color(0.6, 1.0, 0.6, 0.6 + 0.3 * sin(t * 4.0)), 1.5)
		draw_string(font, wp + Vector2(12, -8), "Waypoint", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 1.0, 0.6))
	var at_large := SimWorld.ACES.size() - world.aces_dead.size()
	var wanted := "Wanted aces at large: %d of %d. Each carries plans and a bounty." % [at_large, SimWorld.ACES.size()] if at_large > 0 else "Every wanted ace is dead."
	if world.arena:
		wanted = "ARENA  ·  wave %d  ·  %d ships left" % [world.wave, world.lives]
	draw_string(font, Vector2(x, 76), wanted, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.82, 0.3, 0.9))
	if not jc.is_empty():
		var jt := "Station job: " + SimWorld.contract_text(jc) + ("  (done: dock to collect %d scrap)" % SimContracts.payout(world) if int(jc.have) >= int(jc.need) else "  (pays %d scrap)" % SimContracts.payout(world))
		draw_string(font, Vector2(x, 96), jt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.62, 0.78, 0.8, 0.9))
	for f in ["scrappers", "corsairs", "bastion"]:
		var fd: Dictionary = EnemyDesigner.FACTIONS[f]
		draw_rect(Rect2(x, y - 10, 12, 12), Color(fd.tint, 0.6))
		draw_string(font, Vector2(x + 18, y), fd.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(fd.tint, 0.9))
		x += 120.0
	var legend := "Shaded squares: space you have explored (hatched: nebula, zigzag: ion storm)"
	if world.rooms_on:
		legend = "Rooms you have charted, linked by their gates. ?: seen through a gate. ✓: swept clean. Click a room to set a waypoint."
		var deep := SimRooms.ring(world.boss_room)
		if SimRooms.charted(world, world.boss_room) < 1 and not world.boss_defeated:
			draw_string(font, Vector2(24, 116), "The Dreadnought is said to lie %d gates out." % deep, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.55, 0.2, 0.85))
	draw_string(font, Vector2(x, y), legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.MUTED)
