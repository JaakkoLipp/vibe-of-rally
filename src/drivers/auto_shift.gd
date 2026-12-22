class_name AutoShift
extends RefCounted
## Automatic gearbox for one car: picks the gear, the car works its own clutch (`auto_clutch`).
##
## Call update(dt) once per physics tick. Holding the brake at a standstill selects reverse, and then the pedals
## trade places: while `swapped` is true, whoever writes `car.input` puts the brake pedal on `throttle` and the
## throttle pedal on `brake`, so the brake pedal drives backwards.

## Least time between two shifts, and after an upshift before a kick-down.
const SHIFT_GAP := 0.35
const KICK_DOWN_GAP := 1.0
const REVERSE_AFTER := 0.4
const FORWARD_AFTER := 0.2
const STILL := 0.5
## Seconds on the limiter before going up although the wheels spin.
const LIMITER_TIME := 0.35
## No shifts when the car is further sideways than this, radians.
const SLIDE_LIMIT := 0.436
## Driven wheels turn a little faster than the road when they pull. More than this is wheelspin.
const PULL_SLIP := 1.2
## Shift point with no throttle, as a share of the redline.
const LAZY := 0.42
## The gear below is taken when it would turn slower than this share of its own shift point. Well under 1,
## or the gearbox would hunt.
const DOWN_SHARE := 0.68
## Slowing down: keep the engine above the first share of the redline, but never bring it over the second.
const BRAKE_KEEP := 0.5
const BRAKE_MOST := 0.82

## True in reverse, see above.
var swapped := false

var _car: Car
## Per gear from 1: engine rpm where the next gear starts to pull harder.
var _best: PackedFloat32Array = []
var _since_shift := 10.0
var _since_up := 10.0
var _brake_time := 0.0
var _throttle_time := 0.0
var _limiter_time := 0.0


func setup(car: Car) -> void:
	_car = car
	swapped = false
	_since_shift = 10.0
	_since_up = 10.0
	_brake_time = 0.0
	_throttle_time = 0.0
	_limiter_time = 0.0
	var spec := car.spec
	_best.resize(spec.top_gear() + 1)
	for g in range(1, spec.top_gear()):
		var drop := spec.ratio(g + 1) / spec.ratio(g)
		var rpm := spec.redline * 0.6
		# Torque at the wheels: what the engine gives times the gear ratio.
		while rpm < spec.redline - 200.0 and car.engine.full_torque(rpm * drop) * drop < car.engine.full_torque(rpm):
			rpm += 50.0
		_best[g] = minf(rpm, spec.redline - 200.0)


func update(dt: float) -> void:
	var input := _car.input
	input.auto_clutch = true
	var throttle := input.brake if swapped else input.throttle
	var brake := input.throttle if swapped else input.brake
	_since_shift += dt
	_since_up += dt
	_limiter_time = _limiter_time + dt if _car.rpm > _car.spec.redline - 150.0 else 0.0
	# On the grid the brake is only the brake.
	var still := absf(_car.speed) < STILL and not _car.frozen
	_brake_time = _brake_time + dt if still and brake > 0.5 and throttle < 0.1 else 0.0
	_throttle_time = _throttle_time + dt if still and throttle > 0.1 else 0.0
	if _car.frozen or swapped and _throttle_time >= FORWARD_AFTER:
		swapped = false
	elif _brake_time >= REVERSE_AFTER:
		swapped = true
	if swapped:
		_ask(-1)
	elif _car.frozen or still or _car.speed < 0.0:
		_ask(1)
	else:
		_ask(_forward_gear(throttle, brake))


func _forward_gear(throttle: float, brake: float) -> int:
	var spec := _car.spec
	var g := clampi(_car.input.gear_request, 1, spec.top_gear())
	if _since_shift < SHIFT_GAP or absf(atan2(_car.local_velocity.x, _car.speed)) > SLIDE_LIMIT:
		return g
	var road := _rpm(g)
	var spinning := _car.gearbox_rpm(g) > road * PULL_SLIP + 200.0
	var now := maxf(road, minf(_car.gearbox_rpm(g), road * PULL_SLIP))
	if g < spec.top_gear() and brake < 0.1:
		if not spinning and now >= _shift_point(g, throttle) or _limiter_time > LIMITER_TIME:
			return g + 1
	if g > 1:
		var below := _rpm(g - 1)
		if brake > 0.1 and road < spec.redline * BRAKE_KEEP and below < spec.redline * BRAKE_MOST:
			return g - 1
		# Rolling to a stop without the brake as well: the shift point for no throttle is low.
		if _since_up > KICK_DOWN_GAP and below < _shift_point(g - 1, throttle) * DOWN_SHARE:
			return g - 1
	return g


func _shift_point(g: int, throttle: float) -> float:
	return lerpf(_car.spec.redline * LAZY, _best[g], clampf(throttle * 1.1, 0.0, 1.0))


func _ask(g: int) -> void:
	var input := _car.input
	if g != input.gear_request:
		_since_shift = 0.0
		if g > input.gear_request:
			_since_up = 0.0
		input.gear_request = g


## Engine rpm that road speed gives in gear g.
func _rpm(g: int) -> float:
	return absf(_car.speed) / _car.spec.wheel_radius * absf(_car.spec.ratio(g)) * Car.RPM
