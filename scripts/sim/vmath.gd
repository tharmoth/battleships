## Vector helpers the simulation uses instead of sin, cos and atan2.
## Those functions come from each platform's maths library and can differ in the
## last bit between desktop and web, which would break lockstep online play.
## Here headings are unit vectors and rotations use short polynomials built from
## + and * only, which IEEE arithmetic computes identically everywhere.
class_name VMath
extends RefCounted


## sin(a) for small |a| (accurate to ~1e-7 below 0.5 rad).
static func small_sin(a: float) -> float:
	var a2 := a * a
	return a * (1.0 - a2 / 6.0 * (1.0 - a2 / 20.0 * (1.0 - a2 / 42.0)))


## cos(a) for small |a|.
static func small_cos(a: float) -> float:
	var a2 := a * a
	return 1.0 - a2 / 2.0 * (1.0 - a2 / 12.0 * (1.0 - a2 / 30.0 * (1.0 - a2 / 56.0)))


## Rotates v by a small angle a (radians, |a| below about 0.5).
static func rotate_small(v: Vector2, a: float) -> Vector2:
	var c := small_cos(a)
	var s := small_sin(a)
	return Vector2(v.x * c - v.y * s, v.x * s + v.y * c)


## Rotates v by any angle, in steps small enough for the polynomials.
static func rotate(v: Vector2, a: float) -> Vector2:
	var steps := int(absf(a) / 0.4) + 1
	var step := a / steps
	var out := v
	for i in steps:
		out = rotate_small(out, step)
	return out


## Turns unit vector `from` toward unit vector `to` by at most max_step radians.
## Returns the new unit vector.
static func turn_toward(from: Vector2, to: Vector2, max_step: float) -> Vector2:
	var cross := from.x * to.y - from.y * to.x
	var dot := from.dot(to)
	# Close enough (within max_step) and in front: snap.
	if dot > small_cos(minf(max_step, 0.5)) and dot > 0.0:
		return to
	var dir := 1.0 if cross >= 0.0 else -1.0
	return rotate_small(from, dir * minf(max_step, 0.5)).normalized()


## The signed angle-ish measure from a to b: cross product of unit vectors
## (sin of the angle). Used to pick a turning direction.
static func side(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


## The signed angle from a to b (radians, + clockwise on screen), from plain arithmetic
## (a polynomial atan2, good to about 1e-5), so every machine gets the same answer.
static func angle_to(a: Vector2, b: Vector2) -> float:
	var y := side(a, b)
	var x := a.dot(b)
	var ax := absf(x)
	var ay := absf(y)
	if ax < 1e-9 and ay < 1e-9:
		return 0.0
	var t := minf(ax, ay) / maxf(ax, ay)
	var t2 := t * t
	var r := ((-0.0464964749 * t2 + 0.15931422) * t2 - 0.327622764) * t2 * t + t
	if ay > ax:
		r = 1.5707963 - r
	if x < 0.0:
		r = 3.1415927 - r
	return r if y >= 0.0 else -r


## The right-hand vector of a heading (forward up on screen gives right = +x).
static func right_of(f: Vector2) -> Vector2:
	return Vector2(-f.y, f.x)


## Squared distance from point p to the segment a-b.
static func seg_dist2(a: Vector2, b: Vector2, p: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return (p - a).length_squared()
	var k := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * k - p).length_squared()


## Ship-local point to world: local x is to the right, local +y is backwards.
static func to_world(pos: Vector2, f: Vector2, local: Vector2) -> Vector2:
	var r := right_of(f)
	return pos + r * local.x - f * local.y


## World point to ship-local.
static func to_local(pos: Vector2, f: Vector2, world: Vector2) -> Vector2:
	var d := world - pos
	return Vector2(d.dot(right_of(f)), -d.dot(f))


## Ship-local direction to world (no translation).
static func dir_to_world(f: Vector2, local_dir: Vector2) -> Vector2:
	return right_of(f) * local_dir.x - f * local_dir.y


## Where to aim to hit a target moving at constant velocity with a shot of speed s.
static func lead(shooter: Vector2, target: Vector2, target_vel: Vector2, s: float) -> Vector2:
	var d := target - shooter
	var t := d.length() / maxf(s, 1.0)
	# Two refinement passes are plenty for a game.
	for i in 2:
		var p := target + target_vel * t
		t = (p - shooter).length() / maxf(s, 1.0)
	return target + target_vel * t
