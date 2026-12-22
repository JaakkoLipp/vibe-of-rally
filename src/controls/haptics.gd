class_name Haptics
extends RefCounted
## What each hand feels, as one vibration. The rig plays it; this never talks to OpenXR.

const MIN_HZ := 40.0
const MAX_HZ := 250.0
const CLICK_TIME := 0.025
const CLICK_HZ := 170.0
const GRIND := 0.9
const GRIND_HZ := 90.0
## Steering torque that feels as heavy as it gets, Nm.
const FULL_TORQUE := 40.0

var car: Car
var controls: CockpitControls

var _level: Array[Vector2] = [Vector2(0.0, MIN_HZ), Vector2(0.0, MIN_HZ)]
var _click: PackedFloat32Array = [0.0, 0.0]
var _fade: PackedFloat32Array = [0.0, 0.0]
## A click not yet through one update keeps its full strength, or a long frame would eat it.
var _fresh: Array[bool] = [false, false]
## Held peak of the last hit, so a spike between two frames is still felt.
var _hit := 0.0
# The mix being built: summed amplitude, and amplitude-weighted frequency.
var _amp := 0.0
var _hz := 0.0


func setup(for_car: Car, hands: CockpitControls) -> void:
	car = for_car
	controls = hands


func click(hand: int, strength: float) -> void:
	if hand < 0 or hand > 1:
		return
	var s := clampf(strength, 0.0, 1.0)
	if s <= _click[hand]:
		return
	_click[hand] = s
	_fade[hand] = s / CLICK_TIME
	_fresh[hand] = true


func level(hand: int) -> Vector2:
	var base := _level[hand]
	var tick := _click[hand]
	if tick <= 0.0:
		return base
	var sum := base.x + tick
	return Vector2(minf(sum, 1.0), (base.x * base.y + tick * CLICK_HZ) / sum)


func update(dt: float) -> void:
	var bump := 0.0
	for w in car.wheels:
		if w.grounded:
			bump = maxf(bump, w.bump_speed)
	_hit = maxf(_hit * exp(-dt / 0.05), smoothstep(0.15, 1.2, bump))
	if _hit < 0.01:
		_hit = 0.0

	for h in 2:
		if _fresh[h]:
			_fresh[h] = false
		else:
			_click[h] = move_toward(_click[h], 0.0, _fade[h] * dt)

		_amp = 0.0
		_hz = 0.0
		match controls.holding[h]:
			CockpitControls.WHEEL:
				_engine(1.0)
				_road()
				_add(0.6 * _hit, 55.0)
			CockpitControls.SHIFTER:
				_engine(1.5)
				_add(0.2 * _hit, 55.0)
				if controls.grinding or car.grinding:
					# Nothing else matters while the teeth clash.
					_amp = GRIND
					_hz = GRIND * GRIND_HZ
			CockpitControls.HANDBRAKE:
				_engine(1.0)
				_add(0.2 * _hit, 55.0)
		if _amp > 0.0:
			_level[h] = Vector2(minf(_amp, 1.0), clampf(_hz / _amp, MIN_HZ, MAX_HZ))
		else:
			_level[h] = Vector2(0.0, MIN_HZ)


func _add(amp: float, hz: float) -> void:
	_amp += amp
	_hz += amp * clampf(hz, MIN_HZ, MAX_HZ)


## Faint buzz at the firing frequency.
func _engine(gain: float) -> void:
	if not car.engine.running:
		return
	var spec := car.spec
	var amp := 0.012 + 0.03 * car.input.throttle + 0.02 * clampf(car.rpm / spec.redline, 0.0, 1.0)
	_add(amp * gain, car.rpm * spec.cylinders / 120.0)


## The front tires and the steering rack, felt through the wheel.
func _road() -> void:
	var speed := car.local_velocity.length()
	var rolling := clampf(speed / 8.0, 0.0, 1.0)
	var rest := car.spec.mass * Car.GRAVITY * 0.25
	for i in 2:
		var w := car.wheels[i]
		if not w.grounded:
			continue
		var load := clampf(w.load_n / rest, 0.0, 1.5)
		var scrub := smoothstep(0.7, 2.2, w.slip_norm) * clampf(w.slide / 2.0, 0.0, 1.0)
		_add(0.22 * scrub * load, 80.0 + 12.0 * w.slide)
		_add(clampf(w.surface.roughness * 6.0, 0.0, 0.15) * rolling * load, 65.0)
		if w.surface.id == &"curb":
			# Ridges about a quarter of a metre apart.
			_add(0.2 * rolling, speed * 4.0)
	_add(0.15 * clampf(absf(car.steer_torque) / FULL_TORQUE, 0.0, 1.0) * clampf(speed / 3.0, 0.0, 1.0), 45.0)
