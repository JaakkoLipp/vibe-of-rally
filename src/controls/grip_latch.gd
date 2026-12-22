class_name GripLatch
extends RefCounted
## Turns the analog grip button into "holding" or "not holding", as hold or as toggle.

const PRESS := 0.6
const RELEASE := 0.35

var toggle := false
var holding := false
var just_pressed := false

var _down := false


func update(value: float) -> bool:
	var was_down := _down
	_down = value > (RELEASE if _down else PRESS)
	just_pressed = _down and not was_down
	if toggle:
		if just_pressed:
			holding = not holding
	else:
		holding = _down
	return holding


## A toggle that grabbed nothing must not stay latched.
func drop() -> void:
	holding = false
