## An asteroid: a static, round obstacle that stops shots and ships.
## Shooting it apart yields a little scrap; big rocks split into smaller ones.
class_name SimRock
extends RefCounted

var id: int = 0
var pos := Vector2.ZERO
var radius: float = 40.0
var hp: float = 50.0
var max_hp: float = 50.0
## Shapes the outline and spin when drawn; no effect on the simulation.
var look: int = 0
var sector := Vector2i.ZERO
var tier: float = 0.0
var alive: bool = true
## Veined with metal: worth four times the scrap.
var rich: bool = false
## Dirty ice: breaks into chunks an intake scoops up as reaction mass.
var ice: bool = false


static func hp_for(r: float) -> float:
	return r * r * 0.035
