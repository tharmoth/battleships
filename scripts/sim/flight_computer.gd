## The flight computer: turns "stop", "hold on that chunk" or "close in" into the
## same thrust, strafe and facing inputs a captain could give by hand. It reads the
## world and never changes it, so it is as safe online as a pair of hands: the
## game's helm, the autopilot, the bot and the playtest tools all fly with it.
##
## Like ΔV's autopilot, it handles turning and translating separately: it points
## the ship one way and pushes it another, with the main engine (ahead only) and
## the thrusters (every way, and the only thing that turns a ship).
class_name FlightComputer
extends RefCounted

## Seconds the computer gives itself to null a velocity error (shorter is twitchier).
const TAU := 0.3
## Velocity errors smaller than this (m/s) are left alone: no fuel spent on noise.
const DEADBAND := 1.5
## Stopping from faster than this flips the ship and burns; slower, it trims on jets.
const FLIP_SPEED := 70.0
## A chunk is met at this share of its safe catch speed.
const MEET := 0.5
## The share of its reverse thrust it plans to brake with (the rest is margin).
const BRAKE_SHARE := 0.5
## How far short of a chunk it means to be down to its arriving speed (px).
const ARRIVE_EARLY := 30.0
## The fastest it closes on a chunk, and on anything else, in m/s.
const CHUNK_CLOSE := 150.0
const OTHER_CLOSE := 260.0
## Backing off and circling speeds, m/s.
const BACK_SPEED := 70.0
const ORBIT_SPEED := 70.0
## How close it parks by a rock or a hull: their skins this far apart.
const STANDOFF := 70.0
## While the mouth is still turning onto a chunk the ship keeps this far (beyond its
## own radius, from its centre) so the swinging bow does not swat the chunk.
const TURN_CLEAR := 25.0
## Rocks: look this many seconds ahead along the way it wants to fly.
const LOOK_AHEAD := 2.5
const ROCK_CLEAR := 50.0


## Main-engine, reverse and jet accelerations (m/s^2) of a captain's ship right now.
## The main engines only push ahead; the thrusters push every way (the reverse is
## them backing off), so dry, everything is cold gas.
static func accels(w: SimWorld, s: SimShip) -> Dictionary:
	var st := s.stats
	var mass := maxf(float(st.get("mass", 1.0)), 0.5) + float(s.scrap) * SimWorld.CARGO_MASS
	var main := (float(st.get("thrust", 0.0)) - float(st.get("dry_thrust", 0.0))) * SimWorld.PLAYER_ACCEL
	var jets := float(st.get("strafe", 0.0)) * SimWorld.PLAYER_ACCEL
	if float(st.get("burn", 0.0)) <= 0.0 or s.fuel <= 0.0:
		jets = jets * SimWorld.DRY_STRAFE + float(st.get("dry_thrust", 0.0)) * SimWorld.PLAYER_ACCEL * 0.5
		main = jets
	main *= s.drive
	jets *= s.drive
	return {"fwd": maxf(main / mass, 0.01), "rev": maxf(jets / mass, 0.01), "side": maxf(jets / mass, 0.01)}


## Thrust and strafe that push the ship's velocity toward `want`, while it turns to
## face `face` (or holds its heading, if face is zero).
static func translate(w: SimWorld, s: SimShip, want: Vector2, face: Vector2) -> Dictionary:
	var a := accels(w, s)
	var err := want - s.vel
	var r := VMath.right_of(s.f)
	var ef := err.dot(s.f)
	var er := err.dot(r)
	var inp := {"thrust": 0.0, "strafe": 0.0, "face": face if face != Vector2.ZERO else s.f}
	if ef > DEADBAND:
		inp.thrust = clampf(ef / (a.fwd * TAU), 0.0, 1.0)
	elif ef < -DEADBAND:
		# Backing off is the thrusters' job: -0.5 is all of them.
		inp.thrust = -0.5 * clampf(-ef / (a.rev * TAU), 0.0, 1.0)
	if absf(er) > DEADBAND:
		inp.strafe = clampf(er / (a.side * TAU), -1.0, 1.0)
	return inp


## Bring the ship to rest against `ref_vel` (still space, unless given a target's
## drift). Fast, it flips round and burns; slow, it trims on its jets without turning.
static func stop(w: SimWorld, s: SimShip, ref_vel := Vector2.ZERO) -> Dictionary:
	return hold(w, s, ref_vel)


## Fly at `want` and hold it. Far off it, the ship turns to burn on its main engine
## (its jets taking off the drift across the bow on the way round); near it, it
## trims on the jets and the reverse, facing `heading` (or wherever it faces now).
## `flip`: how far off it must be before it turns away to burn (in a gunfight, far).
static func hold(w: SimWorld, s: SimShip, want: Vector2, heading := Vector2.ZERO, flip := FLIP_SPEED) -> Dictionary:
	var err := want - s.vel
	var sp := err.length()
	if sp > flip:
		var dir := err / sp
		var inp := {"face": dir, "strafe": 0.0, "thrust": 0.0}
		var a := accels(w, s)
		if s.f.dot(dir) > 0.92:
			inp.thrust = clampf(sp / (a.fwd * TAU), 0.0, 1.0)
		inp.strafe = clampf(err.dot(VMath.right_of(s.f)) / (a.side * TAU), -1.0, 1.0)
		return inp
	return translate(w, s, want, heading)


## A velocity against a target (`rel`), eased off so that it never closes on the
## target faster than the ship can brake: it stops a standoff short of a rock or a
## ship, and meets a chunk at a gentle speed. What it does across the line is kept.
static func keep_clear(w: SimWorld, s: SimShip, t: Dictionary, rel: Vector2) -> Vector2:
	var to: Vector2 = t.pos - s.pos
	var d := to.length()
	if d < 0.01:
		return rel
	var line := to / d
	var closing := rel.dot(line)
	if closing <= 0.0:
		return rel
	var chunk: SimPickup = t.get("chunk", null)
	var stop_at := s.radius if chunk != null else float(t.radius) + s.radius + STANDOFF * 0.5
	var arrive := SimWorld.catch_speed(chunk) * MEET if chunk != null else 0.0
	var a := accels(w, s)
	var most := sqrt(arrive * arrive + 2.0 * a.rev * BRAKE_SHARE * maxf(d - stop_at, 0.0))
	return rel - line * maxf(closing - most, 0.0)


## Where a captain catches things: the open intake mouth nearest to `toward`, as
## [point, the way it opens]. With no open intake, the bow.
static func mouth(s: SimShip, toward: Vector2) -> Array:
	var best: Array = []
	var bd := INF
	for m in SimWorld.intake_mouths(s):
		var d := (toward - (m[0] as Vector2)).length_squared()
		if d < bd:
			bd = d
			best = [m[0], m[1]]
	if best.is_empty():
		return [s.pos + s.f * s.radius, s.f]
	return best


## What a lock can hold: {pos, vel, radius, chunk (a pickup it should swallow)},
## or empty if it is gone.
static func target_state(w: SimWorld, kind: String, id: int) -> Dictionary:
	match kind:
		"pickup":
			for p in w.pickups:
				if p.id == id and p.alive:
					return {"pos": p.pos, "vel": p.vel, "radius": 8.0, "chunk": p}
		"rock":
			for rk in w.rocks:
				if rk.id == id and rk.alive:
					return {"pos": rk.pos, "vel": Vector2.ZERO, "radius": rk.radius, "rock_id": rk.id}
		"ship":
			var sh := w.get_ship(id)
			if sh != null and sh.alive:
				return {"pos": sh.pos, "vel": sh.vel, "radius": sh.radius}
	return {}


## Holding on a locked target, or closing on it.
##   close  1 closes in (all the way into the intake, for a chunk), 0 holds the range
##          it has, -1 backs off
##   orbit  -1..1 circles the target to the left or right
##   hold   the range to keep when close is 0 (negative: the range it has now)
## Returns [inputs, info]; info has rel (the ship's velocity against the target), want
## (the velocity against it the computer is after), range, and safe (a chunk's catch
## speed, or 0).
static func approach(w: SimWorld, s: SimShip, t: Dictionary, close: float, orbit: float, hold: float) -> Array:
	var tpos: Vector2 = t.pos
	var tvel: Vector2 = t.vel
	var chunk: SimPickup = t.get("chunk", null)
	var from: Vector2 = s.pos
	var face := Vector2.ZERO
	# How squarely the mouth faces the chunk: 1 lined up, below about 0.5 still turning.
	var squared := 1.0
	if chunk != null:
		var m := mouth(s, tpos)
		from = m[0]
		squared = clampf(((m[1] as Vector2).dot((tpos - from).normalized()) - 0.3) / 0.5, 0.0, 1.0)
	var to := tpos - from
	var d := to.length()
	var line := to / maxf(d, 0.01)
	face = line if chunk != null or d > s.radius else Vector2.ZERO
	var a := accels(w, s)
	var safe := SimWorld.catch_speed(chunk) if chunk != null else 0.0
	# How far it can still close: into a chunk's mouth, or up to a standoff.
	var stop_at := 0.0 if chunk != null else float(t.radius) + s.radius + STANDOFF
	var room := maxf(d - stop_at, 0.0)
	var closing := 0.0
	if close > 0.0:
		# The fastest approach it can still brake out of (on the reverse thrust, as
		# it faces the target), arriving at a gentle speed.
		var arrive := safe * MEET if chunk != null else 0.0
		var cap := CHUNK_CLOSE if chunk != null else OTHER_CLOSE
		var brake: float = a.rev * BRAKE_SHARE
		# Down to the arriving speed a little short of the mouth: the last stretch is
		# where the braking curve is steepest and hardest to follow.
		var early := maxf(room - (ARRIVE_EARLY if chunk != null else 0.0), 0.0)
		closing = minf(sqrt(arrive * arrive + 2.0 * brake * early), cap) * clampf(close, 0.0, 1.0)
		# On the braking curve the computer leads the slowing by its own lag.
		var now_closing := (s.vel - tvel).dot(line)
		if now_closing > closing and closing < cap:
			closing -= brake * TAU
	elif close < 0.0:
		closing = -BACK_SPEED * clampf(-close, 0.0, 1.0)
	else:
		var keep := maxf(hold if hold >= 0.0 else d, stop_at)
		closing = clampf((d - keep) * 0.8, -BACK_SPEED, BACK_SPEED)
	if d < stop_at and close <= 0.0:
		closing = minf(closing, -(stop_at - d) * 0.8)
	var want_rel := line * closing
	if chunk != null and d < 260.0:
		# Line the mouth up: slide sideways until the chunk sits on its axis.
		var off := VMath.side(s.f, tpos - from)
		want_rel += VMath.right_of(s.f) * clampf(off * 2.0, -60.0, 60.0) * squared
	if chunk != null and squared < 1.0 and close > 0.0:
		# Still turning: come no nearer than the bow can swing clear of, and back off
		# if already inside that.
		var dc := maxf((tpos - s.pos).length(), 0.01)
		var lc := (tpos - s.pos) / dc
		var gap := dc - s.radius - TURN_CLEAR
		var hold_v := minf(sqrt(2.0 * a.rev * BRAKE_SHARE * maxf(gap, 0.0)), closing) if gap > 0.0 else gap * 0.8
		want_rel = want_rel.lerp(lc * hold_v, 1.0 - squared)
	if orbit != 0.0:
		want_rel += VMath.right_of(line) * ORBIT_SPEED * clampf(orbit, -1.0, 1.0)
	var want := tvel + want_rel
	# Steer round rocks on the way, but not round the rock it is parking by.
	if chunk == null or d > 200.0:
		want = tvel + clear_path(w, s, want - tvel, t.get("rock_id", -1)) if want_rel.length() > 20.0 else want
	var inp := translate(w, s, want, face)
	return [inp, {"rel": s.vel - tvel, "want": want - tvel, "range": d, "safe": safe}]


## A velocity (relative to still space or a target) bent round any rock in the
## way: it looks a couple of seconds ahead and turns aside just enough to clear the
## nearest rock it would hit, and slows when it can't find a way past.
static func clear_path(w: SimWorld, s: SimShip, want: Vector2, ignore := -1) -> Vector2:
	var sp := want.length()
	if sp < 20.0 or w.rocks.is_empty():
		return want
	var dir := want / sp
	var look := sp * LOOK_AHEAD + 200.0
	var near := w.rocks_near(s.pos + dir * look * 0.5, look * 0.5 + 150.0)
	for pass_i in 2:
		var best: SimRock = null
		var best_along := INF
		for rk in near:
			if rk.id == ignore or not rk.alive:
				continue
			var rel := rk.pos - s.pos
			var along := rel.dot(dir)
			var clear := rk.radius + s.radius + ROCK_CLEAR
			if along < -clear * 0.5 or along > look:
				continue
			if absf(VMath.side(dir, rel)) < clear and along < best_along:
				best_along = along
				best = rk
		if best == null:
			break
		var rel := best.pos - s.pos
		var dist := maxf(rel.length(), 1.0)
		var clear := best.radius + s.radius + ROCK_CLEAR
		# Turn the way that is already the shorter way round.
		var sgn := -1.0 if VMath.side(dir, rel) > 0.0 else 1.0
		var need := asin(clampf(clear / dist, 0.0, 1.0)) - asin(clampf(absf(VMath.side(dir, rel)) / dist, 0.0, 1.0))
		if need > 1.2 or dist < clear:
			# No sensible way past at this speed: ease off and slide aside.
			dir = VMath.rotate(dir, sgn * 1.2)
			sp = minf(sp, 60.0)
		else:
			dir = VMath.rotate(dir, sgn * (need + 0.05))
	return dir * sp


## The thing a lock would take near a point: the nearest chunk (scrap, ice or a cut
## part), else a rock, else a wreck, within `reach` of `at`.
## Returns [kind, id] or empty.
static func pick(w: SimWorld, at: Vector2, reach: float, me: SimShip = null, any_ship := false) -> Array:
	var best: Array = []
	var bd := reach * reach
	for p in w.pickups:
		if p.alive and p.kind != "blueprint":
			var d := (p.pos - at).length_squared()
			if d < bd:
				bd = d
				best = ["pickup", p.id]
	if not best.is_empty():
		return best
	bd = reach * reach
	for rk in w.rocks_near(at, reach):
		var d := maxf((rk.pos - at).length() - rk.radius, 0.0)
		if d * d < bd:
			bd = d * d
			best = ["rock", rk.id]
	if not best.is_empty():
		return best
	for sh in w.ships:
		if sh.alive and sh != me and (sh.kind == "wreck" or any_ship):
			var d := maxf((sh.pos - at).length() - sh.radius, 0.0)
			if d * d < bd:
				bd = d * d
				best = ["ship", sh.id]
	return best


## The next chunk to go for after one is swallowed: the nearest with room for it.
static func next_chunk(w: SimWorld, s: SimShip, reach: float) -> int:
	var room := int(s.stats.get("hold", 0)) - SimWorld.hold_used(s)
	var tanks_full := s.fuel >= float(s.stats.get("fuel", 0.0)) - 1.0
	var best := -1
	var bd := reach * reach
	for p in w.pickups:
		if not p.alive or p.kind == "blueprint":
			continue
		if p.kind == "ice" and tanks_full:
			continue
		if p.kind != "ice" and room < (SimWorld.PART_SPACE if p.kind == "part" else 1):
			continue
		var d := (p.pos - s.pos).length_squared()
		if d < bd:
			bd = d
			best = p.id
	return best
