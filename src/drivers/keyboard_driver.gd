class_name KeyboardDriver
extends Node
## Drives from the keyboard on a flat screen. Keys are read by their place on the board, so AZERTY works.
## WASD or arrows, Space handbrake, Shift clutch, E/Q gear up/down, F1 auto clutch.

signal auto_clutch_toggled(on: bool)

## Full lock units per second: turning in, and coming back to centre.
const STEER_IN := 2.6
const STEER_BACK := 4.5

var car: Car
## Off while a menu is open, and in VR: it writes every input each frame.
var enabled := true:
	set(value):
		if enabled and not value:
			_let_go()
		enabled = value

## The automatic gearbox is in reverse: the brake key drives backwards and the throttle key brakes.
var swapped := false

## -1..1, left positive.
var _steer := 0.0


func _init() -> void:
	# After the cockpit controls, so their empty hands do not cancel the keys.
	process_priority = 100


func setup(for_car: Car) -> void:
	car = for_car
	_steer = 0.0


func _process(dt: float) -> void:
	if not enabled or car == null:
		return
	var steer := float(_down(KEY_A, KEY_LEFT)) - float(_down(KEY_D, KEY_RIGHT))
	drive(dt, _down(KEY_W, KEY_UP), _down(KEY_S, KEY_DOWN), steer,
			Input.is_physical_key_pressed(KEY_SPACE), Input.is_physical_key_pressed(KEY_SHIFT))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not enabled or car == null or key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_E: shift(1)
		KEY_Q: shift(-1)
		KEY_F1:
			# The same setting as "Clutch" in the menu.
			Settings.auto_clutch = not Settings.auto_clutch
			Settings.save_file()
			car.input.auto_clutch = Settings.auto_clutch or Settings.auto_gears
			auto_clutch_toggled.emit(car.input.auto_clutch)


## One step with the keys given as plain values. `steer` is -1..1, left positive.
func drive(dt: float, throttle: bool, brake: bool, steer: float, handbrake: bool, clutch: bool) -> void:
	var input := car.input
	input.throttle = move_toward(input.throttle, float(brake if swapped else throttle), dt * 6.0)
	input.brake = move_toward(input.brake, float(throttle if swapped else brake), dt * 6.0)
	# Down fast, up slowly, so letting go of Shift does not dump the clutch.
	input.clutch = move_toward(input.clutch, float(clutch), dt * (12.0 if clutch else 2.5))
	input.handbrake = float(handbrake)
	var back := is_zero_approx(steer) or signf(steer) != signf(_steer)
	_steer = move_toward(_steer, clampf(steer, -1.0, 1.0), dt * (STEER_BACK if back else STEER_IN))
	input.steer_held = true
	input.steer_target = _steer * steer_lock(car.speed, car.steer_range)


func shift(delta: int) -> void:
	car.input.gear_request = clampi(car.input.gear_request + delta, -1, car.spec.top_gear())


## Wheel angle a held key reaches: less at speed, where full lock would only spin the car.
static func steer_lock(speed: float, steer_range: float) -> float:
	return steer_range * 0.5 * clampf(1.0 / (1.0 + absf(speed) / 20.0), 0.3, 1.0)


func _down(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)


func _let_go() -> void:
	_steer = 0.0
	if car == null:
		return
	car.input.throttle = 0.0
	car.input.brake = 0.0
	car.input.clutch = 0.0
	car.input.handbrake = 0.0
	car.input.steer_held = false
