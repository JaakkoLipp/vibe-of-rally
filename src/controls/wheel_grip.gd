class_name WheelGrip
extends RefCounted
## Steering wheel held by up to two hands. Each hand locks to a point on the rim.
## Angles are radians in the wheel plane, left (counter-clockwise for the driver) is positive.

## Wheel angle. The owner sets it while nobody holds the wheel.
var angle := 0.0
var limit := deg_to_rad(270.0)

var _held: Array[bool] = [false, false]
## Rim point each hand holds, relative to the wheel.
var _rim: PackedFloat32Array = [0.0, 0.0]
## The hand must take a new rim point before it steers again, so the wheel cannot jump to it.
var _stale: Array[bool] = [false, false]


func grab(hand: int, hand_angle: float) -> void:
	_held[hand] = true
	_stale[hand] = false
	_rim[hand] = wrapf(hand_angle - angle, -PI, PI)


func release(hand: int) -> void:
	_held[hand] = false


func is_held(hand := -1) -> bool:
	return _held[0] or _held[1] if hand < 0 else _held[hand]


## Re-grips at the hand's next direction, without moving the wheel.
func reanchor(hand: int) -> void:
	_stale[hand] = true


## Rim angle of a holding hand, for drawing the glove.
func rim_angle(hand: int) -> float:
	return _rim[hand] + angle


## Turns the wheel to follow the hands. A NAN angle means the hand gives no direction right now.
func update(left: float, right: float) -> float:
	var error := 0.0
	var count := 0
	for hand in 2:
		var a := left if hand == 0 else right
		if not _held[hand]:
			continue
		if is_nan(a):
			_stale[hand] = true
		else:
			if _stale[hand]:
				grab(hand, a)
			error += wrapf(a - _rim[hand] - angle, -PI, PI)
			count += 1
	if count > 0:
		angle = clampf(angle + error / count, -limit, limit)
	return angle
