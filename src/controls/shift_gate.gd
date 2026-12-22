class_name ShiftGate
extends RefCounted
## Where the gear lever may go. Positions are -1..1: x left to right, y back to front.
## H-pattern:  1 3 5
##             2 4 R
## Sequential: forward shifts down, back shifts up, then the lever springs back.

signal clicked
signal blocked

const NEUTRAL_BAND := 0.22
const ENGAGE := 0.72
const DISENGAGE := 0.5
const TEETH := 0.62
const COLUMN_REACH := 0.42

var sequential := false
var top_gear := 5
var knob := Vector2.ZERO
var gear := 0
var held := false

var _column := 0
var _armed := true


static func slot(g: int) -> Vector2:
	if g == 0:
		return Vector2.ZERO
	if g < 0:
		return Vector2(1.0, -1.0)
	return Vector2(floorf((g - 1) / 2.0) - 1.0, 1.0 if g % 2 == 1 else -1.0)


static func gear_at(column: int, forward: bool) -> int:
	if column == 1 and not forward:
		return -1
	return (column + 1) * 2 + (1 if forward else 2)


## Moves the lever towards the hand. `allowed` says whether a gear slides in right now.
func update(want: Vector2, allowed: Callable, dt: float) -> void:
	if sequential:
		_update_sequential(want, allowed, dt)
	else:
		_update_h(want, allowed, dt)


func _update_h(want: Vector2, allowed: Callable, dt: float) -> void:
	if not held:
		# Spring back to the gate it is in, or to the middle of neutral, along the slots.
		_spring_home(9.0 * dt)
		return
	want = want.clamp(Vector2(-1.0, -1.0), Vector2.ONE)
	if absf(knob.y) <= NEUTRAL_BAND:
		_column = clampi(roundi(want.x), -1, 1)
		var in_line := absf(want.x - _column) < COLUMN_REACH
		if absf(want.y) <= NEUTRAL_BAND or not in_line:
			knob = Vector2(want.x, clampf(want.y, -NEUTRAL_BAND, NEUTRAL_BAND))
			_set_gear(0)
			return
	# In a slot. The lever only moves along it, and has to pass neutral to change slots.
	var side := signf(want.y) if absf(knob.y) <= NEUTRAL_BAND else signf(knob.y)
	var y := want.y * side
	if y <= NEUTRAL_BAND:
		knob = Vector2(_column, NEUTRAL_BAND * 0.99 * side)
		_set_gear(0)
		return
	var target := gear_at(_column, side > 0.0)
	if target > top_gear:
		# No such gate: a wall, not a grind.
		knob = Vector2(_column, NEUTRAL_BAND * 0.99 * side)
		_set_gear(0)
		return
	if gear != target and y > TEETH:
		if not allowed.call(target):
			y = TEETH
			blocked.emit()
	knob = Vector2(_column, y * side)
	if y > ENGAGE:
		_set_gear(target)
	elif y < DISENGAGE:
		_set_gear(0)


func _spring_home(step: float) -> void:
	var home := slot(gear)
	if not is_equal_approx(knob.x, home.x):
		if not is_zero_approx(knob.y):
			knob.y = move_toward(knob.y, 0.0, step)
		else:
			knob.x = move_toward(knob.x, home.x, step)
	else:
		knob.y = move_toward(knob.y, home.y, step)
	# The car may have changed gear, so the column follows the lever, not the last hand.
	_column = clampi(roundi(knob.x), -1, 1)


func _update_sequential(want: Vector2, allowed: Callable, dt: float) -> void:
	if not held:
		knob = knob.move_toward(Vector2.ZERO, 12.0 * dt)
		_armed = _armed or absf(knob.y) < 0.4
		return
	knob = Vector2(0.0, clampf(want.y, -1.0, 1.0))
	if absf(knob.y) < 0.4:
		_armed = true
	elif absf(knob.y) > 0.8 and _armed:
		var target := clampi(gear + (1 if knob.y < 0.0 else -1), -1, top_gear)
		if target == gear:
			return
		if allowed.call(target):
			_armed = false
			_set_gear(target)
		else:
			blocked.emit()


func _set_gear(g: int) -> void:
	if g == gear:
		return
	gear = g
	clicked.emit()
