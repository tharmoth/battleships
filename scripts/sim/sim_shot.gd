## A projectile: cannon round, flak pellet, point-defence round or missile.
class_name SimShot
extends RefCounted

var id: int = 0
var team: int = 0
var owner_id: int = -1
## "cannon", "flak", "pdc", "missile", "rail".
var kind: String = "cannon"
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var ttl: float = 1.0
var damage: float = 1.0
## Fire control from the ship that fired it: multiplies hits on ships only.
var gunnery: float = 1.0
var splash: float = 0.0
## Missiles home on this ship id.
var target_id: int = -1
var speed: float = 0.0
var alive: bool = true
## Parts a slug can still pass through (railguns), and the cells it has already hit.
var pierce: int = 0
## Seconds since it was fired.
var age: float = 0.0
## Damage as fired, and the share of it lost by the end of its flight (lighter rounds
## lose punch with distance).
var base_damage: float = 1.0
var falloff: float = 0.0
## Small rounds wander off line in flight: this turn rate (rad/s), applied to the round's
## own speed (not the gun ship's), so the spread widens the farther it goes.
var drift: float = 0.0
var carry := Vector2.ZERO
## How hard a rocket steers toward its lock (rad/s); 0 for none.
var homing: float = 0.0
var hit: Dictionary = {}
## A rocket motor's push, px/s per second, up to `speed`.
var accel: float = 0.0
