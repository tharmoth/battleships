## Something floating in space to collect: scrap or a blueprint.
class_name SimPickup
extends RefCounted

var id: int = 0
## "scrap", "blueprint", "part" (a whole part cut from a wreck) or "ice" (reaction mass).
var kind: String = "scrap"
var value: int = 1
## The part a blueprint unlocks, or the part itself.
var part: String = ""
var pos := Vector2.ZERO
var vel := Vector2.ZERO
## Seconds left before it fades away.
var ttl: float = 60.0
var alive: bool = true
## A fallen captain's cargo: lasts much longer and is marked on screen.
var lost: bool = false
## The ship whose manipulator arm has hold of it (-1: none). An arm moves it.
var held: int = -1
## The ship whose haul drone is pushing it in (-1: none).
var hauled: int = -1
