## A computer captain that plays the whole loop: refit, launch, hunt, salvage, go home.
## Used by the headless playtest tool, the tests and the game's --bot flag.
## It reads the world like a player would and returns inputs and actions; it never
## changes the world itself.
class_name BotPilot
extends RefCounted

var player: int = 0
## Hire a wingman for a sortie when flush (off by default, so balance runs compare).
## Never head home, and relaunch the same ship (the frame check wants a fight, not
## a dock and a refit).
var stay_out := false
var wingmen := false
var idle_since := 0
var mode := "hunt"
var chase_id := -1
var chase_since := 0
var ignored := {}
var explore_dir := Vector2(1, -0.4).normalized()
var last_refit := ""
## How bold the bot is: the cargo it carries before heading home.
var cargo_goal := 60
## Rooms: the room it is making for next.
var goal_room := Vector2i(999, 999)


func _init(p: int = 0) -> void:
	player = p


## Returns [input Dictionary, actions Array] for this tick.
func think(w: SimWorld) -> Array:
	var pl: Dictionary = w.players[player]
	var actions: Array = []
	if pl.state == "docked":
		if not w.perk_offer.is_empty():
			return [{}, [{"type": "pick_perk", "player": player, "id": w.perk_offer[0]}]]
		if w.license < SimWorld.LICENSE_CELLS.size() - 1 and pl.design.size() >= w.max_cells() - 2 \
				and w.bank >= int(SimWorld.LICENSE_COST[w.license + 1]) + 150:
			actions.append({"type": "buy_license", "player": player})
		for uid in SimWorld.UPGRADE_ORDER:
			if not w.arena and not (uid in w.upgrades) and w.bank >= int(SimWorld.UPGRADES[uid].cost) + 250:
				# Refit next tick, against the bank as it is after paying.
				return [{}, [{"type": "buy_upgrade", "player": player, "id": uid}]]
		if wingmen and not w.arena and int(pl.get("wing", 0)) == 0 and int(w.totals.kills) >= 5 \
				and w.bank >= SimWingman.fee(w, player) + 400:
			return [{}, [{"type": "hire_wingman", "player": player}]]
		var d: Dictionary = pl.design if stay_out else refit(w)
		actions.append({"type": "launch", "player": player, "design": ShipDesign.to_array(d)})
		mode = "hunt"
		explore_dir = VMath.rotate(explore_dir, 0.9)
		return [{}, actions]
	var s := w.player_ship(player)
	if s == null:
		return [{}, actions]
	var full: Dictionary = pl.design
	var worth := ShipDesign.cost(full)
	cargo_goal = 40 + int(worth * 0.4)
	# Against the Dreadnought, commit to the fight; otherwise limp home early.
	var boss_near := w.get_ship(w.boss_id) != null and (w.get_ship(w.boss_id).pos - s.pos).length() < 1400.0
	if s.cells.size() < full.size() * (0.4 if boss_near else 0.7):
		mode = "home"
	if ShipDesign.count(s.design(), "engine") == 0 and s.pos.length() > 2500.0:
		actions.append({"type": "eject", "player": player})
		return [{}, actions]
	var hold := int(s.stats.get("hold", 0))
	if (s.hp_fraction() < 0.45 and not boss_near) or SimWorld.hold_used(s) >= mini(cargo_goal, hold - 2):
		mode = "home"
	# Keep enough reaction mass to get home and stop there, with a margin.
	# (Against what a full tank holds: a heavy ship never has much.)
	var full_dv := float(s.stats.get("fuel", 0.0)) * SimWorld.EXHAUST / maxf(float(s.stats.mass), 0.5)
	if float(s.stats.get("burn", 0.0)) > 0.0 and SimWorld.dv_left(s) < minf(3.0 * float(s.stats.top_speed) + 600.0, full_dv * 0.3):
		mode = "home"
	if stay_out and mode == "home":
		mode = "hunt"
	var inp := {"aim": s.pos + s.f * 200.0}
	if mode == "home":
		var to := SimRooms.nav_point(w, s.pos, Vector2.ZERO) - s.pos
		inp["move"] = to.normalized()
		inp["boost"] = s.energy > s.stats.cap * 0.5 and s.fuel > float(s.stats.get("fuel", 0.0)) * 0.3
		var threat := _nearest_enemy(w, s, 700.0)
		if threat != null:
			inp["aim"] = threat.pos + threat.vel * 0.3
			inp["fire"] = true
		inp["move"] = w.steer_around_rocks(s.pos, s.radius, inp["move"])
		if threat != null and (threat.pos - s.pos).length() < 600.0:
			# Chased: a fighting retreat, guns turned on the pursuer while the jets and
			# the reverse carry it on home.
			var tdir := (threat.pos - s.pos).normalized()
			var out := FlightComputer.hold(w, s, (inp["move"] as Vector2) * 150.0, SimWorld.gun_face(s, tdir), 260.0)
			inp.erase("move")
			inp["thrust"] = out.thrust
			inp["strafe"] = out.strafe
			inp["face"] = out.face
			inp["boost"] = false
		_unstick(w, s, inp)
		if s.pos.length() < SimWorld.DOCK_RADIUS * 0.8:
			actions.append({"type": "dock", "player": player})
		return [inp, actions]
	var e := _nearest_enemy(w, s, 1600.0)
	# Don't chase into water deeper than the ship can handle.
	var max_tier := float(worth) / 70.0
	if e != null and w.danger_at(e.pos) > max_tier and (e.pos - s.pos).length() > 500.0:
		e = null
	# On an escort job, stay with the freighter: fight what threatens it, nothing else.
	var civ := w.get_ship(int(w.escort.get("civ", -1)))
	if civ != null and e != null and (e.pos - civ.pos).length() > 900.0:
		e = null
	var boss := w.get_ship(w.boss_id)
	if boss != null and (boss.pos - s.pos).length() < 1400.0:
		e = boss
	var pick := _nearest_pickup(w, s, 600.0)
	# Give up on scrap it can't seem to reach.
	if pick != null:
		if pick.id != chase_id:
			chase_id = pick.id
			chase_since = w.tick
		elif w.tick - chase_since > 15 * SimWorld.TICK_RATE:
			ignored[pick.id] = true
	if pick != null and ignored.has(pick.id):
		pick = null
	if pick != null and civ != null and (pick.pos - civ.pos).length() > 450.0:
		pick = null
	if e != null or pick != null:
		idle_since = w.tick
	if e != null and (pick == null or (e.pos - s.pos).length() < 650.0):
		var to := e.pos - s.pos
		var d := to.length()
		var dir := to / maxf(d, 1.0)
		var keep := 520.0 if e.kind == "boss" else 380.0
		# In vacuum every m/s has to be taken off again: close in hard only from far
		# off, and fight at a pace it can turn round.
		var pace := 1.0 if d > keep + 500.0 else 0.6
		if d > keep + 500.0:
			inp["move"] = dir * pace
		else:
			# Fixed guns: hold them on the target and slide round it, the way a captain
			# does with the flight computer (a heading and a velocity against it).
			var want := VMath.right_of(dir) * 110.0 + dir * clampf(d - keep, -160.0, 200.0) * 0.7
			var out := FlightComputer.hold(w, s, e.vel + want, SimWorld.gun_face(s, dir), 260.0)
			inp["thrust"] = out.thrust
			inp["strafe"] = out.strafe
			inp["face"] = out.face
		inp["aim"] = e.pos + (e.vel - s.vel) * (d / 1400.0)
		inp["fire"] = d < 950.0
	elif pick != null:
		# The flight computer flies the intake onto the chunk at a safe speed, as it
		# would for a captain who locks it and holds W.
		var t := {"pos": pick.pos, "vel": pick.vel, "radius": 8.0, "chunk": pick}
		var fc: Dictionary = FlightComputer.approach(w, s, t, 1.0, 0.0, -1.0)[0]
		for k in fc:
			inp[k] = fc[k]
	elif civ != null:
		var spot := civ.pos + civ.vel * 1.5 + VMath.right_of(civ.f) * 220.0
		var to_spot := spot - s.pos
		inp["move"] = to_spot.normalized() if to_spot.length() > 60.0 else Vector2.ZERO
		if to_spot.length() < 200.0 and s.vel.length() > civ.vel.length() + 40.0:
			inp["move"] = -(s.vel - civ.vel).normalized()
	elif w.rooms_on:
		inp["move"] = _roam(w, s, max_tier)
	else:
		# Explore outward, but only as far as the ship is strong. Nothing around for a
		# while: try another heading.
		if w.tick - idle_since > 20 * SimWorld.TICK_RATE:
			explore_dir = VMath.rotate(explore_dir, 1.3)
			idle_since = w.tick
		var reach := SimWorld.SAFE_RADIUS + max_tier * SimWorld.TIER_DIST
		var here := s.pos.length()
		var out := explore_dir
		if s.value() >= 700 and not w.boss_defeated:
			out = (w.boss_pos - s.pos).normalized()
			reach = 99999.0
		if here > reach:
			out = (-s.pos.normalized() + VMath.right_of(s.pos.normalized())).normalized()
		inp["move"] = (out + VMath.right_of(s.pos.normalized()) * 0.3).normalized()
	if inp.has("move"):
		inp["move"] = w.steer_around_rocks(s.pos, s.radius, inp["move"])
	_unstick(w, s, inp)
	return [inp, actions]


## In rooms: sweep this room, and once it has gone quiet move on through a gate, to a
## room it hasn't seen if it can, deeper if the ship is strong enough.
func _roam(w: SimWorld, s: SimShip, max_tier: float) -> Vector2:
	var here := SimRooms.room_of(s.pos)
	if s.value() >= 700 and not w.boss_defeated:
		goal_room = w.boss_room
	elif w.tick - idle_since > 12 * SimWorld.TICK_RATE or not SimRooms.exists(goal_room):
		idle_since = w.tick
		var best := Vector2i(999, 999)
		var best_score := -1.0e9
		for n in SimRooms.links(w.seed_value, here):
			var t := SimRooms.room_tier(n)
			if t > max_tier:
				continue
			var sc := float(SimRng.hash3(w.tick / 600, n.x, n.y) % 100) * 0.01
			if SimRooms.charted(w, n) < 2:
				sc += 2.0
			if SimRooms.ring(n) > SimRooms.ring(here):
				sc += 1.0
			if sc > best_score:
				best_score = sc
				best = n
		goal_room = best if best.x != 999 else SimRooms.next_hop(w, here, SimRooms.HOME)
	var target: Vector2
	if goal_room == here:
		# Sweep the room: points round its middle.
		target = SimRooms.center(here) + explore_dir * SimRooms.radius(here) * 0.55
		if (target - s.pos).length() < 250.0:
			explore_dir = VMath.rotate(explore_dir, 1.3)
	else:
		target = SimRooms.nav_point(w, s.pos, SimRooms.center(goal_room))
	var to := target - s.pos
	return to.normalized() * clampf(to.length() / 700.0, 0.35, 1.0)


## Wedged against rocks and barely moving: shoot the way clear.
func _unstick(w: SimWorld, s: SimShip, inp: Dictionary) -> void:
	if s.vel.length() > 40.0:
		return
	var near := w.rocks_near(s.pos, s.radius + 30.0)
	if near.is_empty():
		return
	var want: Vector2 = inp.get("move", Vector2.ZERO)
	var best: SimRock = near[0]
	for rk in near:
		if (rk.pos - s.pos).normalized().dot(want) > (best.pos - s.pos).normalized().dot(want):
			best = rk
	inp["aim"] = best.pos
	inp["fire"] = true


func _nearest_enemy(w: SimWorld, s: SimShip, r: float) -> SimShip:
	var best: SimShip = null
	var bd := r * r
	for o in w.ships:
		if o.team == 1 and o.alive and o.kind != "wreck" and o.kind != "cache":
			var d := (o.pos - s.pos).length_squared()
			# Scavengers bolt: only worth a shot when they come close.
			if o.kind == "scavenger" and d > (650.0 * 650.0 if int(o.stats.get("weapons", 0)) > 0 else 400.0 * 400.0):
				continue
			if d < bd:
				bd = d
				best = o
	return best


func _nearest_pickup(w: SimWorld, s: SimShip, r: float) -> SimPickup:
	var best: SimPickup = null
	var bd := INF
	var room := int(s.stats.get("hold", 0)) - SimWorld.hold_used(s)
	for p in w.pickups:
		if (room <= 0 and p.kind == "scrap") or (room < SimWorld.PART_SPACE and p.kind == "part"):
			continue
		var d := (p.pos - s.pos).length_squared()
		if d > r * r:
			continue
		# Slow drifters first: a chunk racing away costs more to run down.
		var score := sqrt(d) + (p.vel - s.vel).length() * 2.5
		if score < bd:
			bd = score
			best = p
	return best


# ---------------------------------------------------------------- refitting

const CANDIDATES := ["cannon", "reactor", "engine", "armor", "hull", "laser", "missile", "railgun", "rocket", "tracker",
	"shield", "flak", "pdc", "battery", "gyro", "rcs", "repair", "ion", "plate", "fusion", "tank",
	"bulkhead", "rangefinder", "coolant", "overcharger", "coupling", "injector"]


## A rough number for how good a design is in a fight.
static func score(d: Dictionary) -> float:
	var st := ShipDesign.stats(d)
	var use: float = st.upkeep + st.engine_drain * 0.6
	var eff := 1.0 if use <= 0.0 else sqrt(clampf((st.gen * 1.25 + st.cap * 0.02) / use, 0.0, 1.0))
	var hp: float = st.hp + st.shield * 1.5
	var mob := clampf(st.top_speed / 260.0, 0.25, 1.0) * clampf(st.turn / 1.6, 0.5, 1.0)
	# In vacuum a ship is only as mobile as its reaction mass lets it be.
	if st.burn > 0.0:
		mob *= clampf(float(st.fuel) * SimWorld.EXHAUST / maxf(float(st.mass), 0.5) / 6000.0, 0.35, 1.0)
	# Reactors and the bridge on the outside of the hull get shot first.
	var exposed := 0.0
	for c in d:
		var id: String = d[c]
		if id == "reactor" or id == "bridge":
			for n in ShipDesign.NEIGHBOURS:
				if not d.has(c + n):
					exposed += 1.0 if id == "reactor" else 2.0
	# Firepower that actually lands: short-ranged guns and spread pellets count for less.
	var dps := 0.0
	for c in d:
		var wpn := Adjacency.boosted_weapon(Parts.weapon(d[c]), st.mods.get(c, {}))
		if wpn.is_empty() or wpn.get("auto", false):
			continue
		var raw: float = float(wpn.get("damage", 0.0)) * float(wpn.get("pellets", 1)) / float(wpn.get("cooldown", 1.0))
		if int(wpn.get("pellets", 1)) > 1:
			raw *= 0.5
		if int(wpn.get("pierce", 0)) > 1:
			raw *= 2.0
		dps += raw * clampf(float(wpn.get("reach", wpn.range)) / 620.0, 0.3, 1.0)
	return dps * eff * sqrt(hp) * mob * maxf(0.3, 1.0 - exposed * 0.03)


## Greedily adds the part that improves the score most per scrap, until the bank runs dry.
func refit(w: SimWorld) -> Dictionary:
	var d: Dictionary = w.players[player].design.duplicate()
	var budget: int = w.bank
	# Rebuild a lost ship when the bank can stand it.
	var lost: Dictionary = w.players[player].get("lost", {})
	if not lost.is_empty() and w.buyback_price(player) <= budget:
		budget -= w.buyback_price(player)
		d = lost.duplicate()
	# Room in the hold for a good haul: a pair of holds at a time, near the middle.
	var guard := 0
	while ShipDesign.stats(d).hold < clampi(40 + int(ShipDesign.cost(d) * 0.3), 60, 240) and budget >= 16 and guard < 6:
		guard += 1
		var spot := Vector2i(999, 999)
		for c in _frontier(d):
			if c.x == 0 or (spot.x != 999 and Vector2(c).length() >= Vector2(spot).length()):
				continue
			var nd := d.duplicate()
			nd[c] = "cargo"
			nd[ShipDesign.mirrored(c)] = "cargo"
			# Only where a line runs back to the intake.
			if Adjacency.unlinked(nd).size() > Adjacency.unlinked(d).size():
				continue
			if nd.size() <= w.max_cells() and ShipDesign.errors(nd, w.unlocks, true, w.max_cells()).is_empty() \
					and (ShipDesign.open_intakes(nd) > 0 or ShipDesign.open_intakes(d) == 0):
				spot = c
		if spot.x == 999:
			break
		d[spot] = "cargo"
		d[ShipDesign.mirrored(spot)] = "cargo"
		budget -= 16
	# Collecting gear: a manipulator arm on the cargo line, haul drones once known.
	for kit in ["arm", "haul"]:
		if not (kit in w.unlocks) or ShipDesign.count(d, kit) > 0:
			continue
		var kit_cost := int(Parts.get_def(kit).cost)
		var spot := Vector2i(999, 999)
		for c in _frontier(d):
			var n := 1 if c.x == 0 else 2
			if kit_cost * n > budget or (spot.x != 999 and Vector2(c).length() >= Vector2(spot).length()):
				continue
			var nd := d.duplicate()
			nd[c] = kit
			nd[ShipDesign.mirrored(c)] = kit
			if kit == "arm" and Adjacency.unlinked(nd).size() > Adjacency.unlinked(d).size():
				continue
			if nd.size() <= w.max_cells() and ShipDesign.errors(nd, w.unlocks, true, w.max_cells()).is_empty() \
					and (ShipDesign.open_intakes(nd) > 0 or ShipDesign.open_intakes(d) == 0):
				spot = c
		if spot.x != 999:
			d[spot] = kit
			d[ShipDesign.mirrored(spot)] = kit
			budget -= kit_cost * (1 if spot.x == 0 else 2)
	guard = 0
	while guard < 40:
		guard += 1
		var base := score(d)
		var best_gain := 0.0
		var best: Dictionary = {}
		var best_cost := 0
		for part in CANDIDATES:
			if not (part in w.unlocks):
				continue
			var cost := int(Parts.get_def(part).cost)
			for c in _frontier(d):
				var n := 1 if c.x == 0 else 2
				if cost * n > budget:
					continue
				var nd := d.duplicate()
				nd[c] = part
				if c.x != 0:
					nd[ShipDesign.mirrored(c)] = part
				if nd.size() > w.max_cells() or not ShipDesign.errors(nd, w.unlocks, true, w.max_cells()).is_empty():
					continue
				# Never wall in the intake.
				if ShipDesign.open_intakes(nd) == 0 and ShipDesign.open_intakes(d) > 0:
					continue
				# Compact ships hold together better than long spines.
				var gain := (score(nd) - base) / float(cost * n) / (1.0 + 0.25 * Vector2(c).length())
				if gain > best_gain:
					best_gain = gain
					best = nd
					best_cost = cost * n
		if best.is_empty():
			break
		d = best
		budget -= best_cost
	# Out of room (or ideas): swap parts for better ones while the bank lasts.
	guard = 0
	while guard < 30:
		guard += 1
		var base := score(d)
		var best_gain := 0.0
		var best: Dictionary = {}
		var best_cost := 0
		for c in d:
			if c.x < 0 or d[c] in ["bridge", "intake", "cargo", "arm", "haul", "conduit"]:
				continue
			var n := 1 if c.x == 0 else 2
			var old_cost := int(Parts.get_def(d[c]).cost)
			for part in CANDIDATES:
				if part == d[c] or not (part in w.unlocks):
					continue
				var delta := (int(Parts.get_def(part).cost) - old_cost) * n
				if delta <= 0 or delta > budget:
					continue
				var nd := d.duplicate()
				nd[c] = part
				if c.x != 0:
					nd[ShipDesign.mirrored(c)] = part
				if not ShipDesign.errors(nd, w.unlocks, true, w.max_cells()).is_empty():
					continue
				var gain := (score(nd) - base) / float(delta)
				if gain > best_gain:
					best_gain = gain
					best = nd
					best_cost = delta
		if best.is_empty():
			break
		d = best
		budget -= best_cost
	last_refit = "%d parts, %d spent" % [d.size(), w.bank - budget]
	return d


func _frontier(d: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for c in d:
		for n in ShipDesign.NEIGHBOURS:
			var m: Vector2i = c + n
			if m.x < 0 or seen.has(m) or d.has(m):
				continue
			if absi(m.x) > ShipDesign.HALF or absi(m.y) > ShipDesign.HALF:
				continue
			seen[m] = true
			out.append(m)
	return out
