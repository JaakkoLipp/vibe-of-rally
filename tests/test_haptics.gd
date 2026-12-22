extends TestCase
## The vibration mix, on a real car with its state set by hand where a situation is hard to drive.

const DT := 1.0 / 90.0
const L := CockpitControls.LEFT
const R := CockpitControls.RIGHT

var lab: CarLab
var car: Car
var controls := CockpitControls.new()
var haptics := Haptics.new()


func _start() -> void:
	lab = CarLab.new(self, "coupe")
	car = lab.car
	controls.setup(car, CockpitLayout.new())
	haptics.setup(car, controls)
	await ticks(120)


func _hold(left: int, right: int) -> void:
	controls.holding[L] = left
	controls.holding[R] = right


func _feel(hand: int, frames := 1) -> Vector2:
	for i in frames:
		haptics.update(DT)
	var v := haptics.level(hand)
	check(v.x >= 0.0 and v.x <= 1.0, "amplitude %.3f" % v.x)
	check(v.y >= 40.0 and v.y <= 250.0, "frequency %.1f" % v.y)
	return v


func test_parked_engine_off_is_silent() -> void:
	await _start()
	car.engine.running = false
	for what in [CockpitControls.WHEEL, CockpitControls.SHIFTER, CockpitControls.HANDBRAKE]:
		_hold(what, CockpitControls.NONE)
		near(_feel(L, 20).x, 0.0, 0.0001, "silent holding %d" % what)
	lab.free_car()


func test_engine_is_faint_and_only_in_holding_hands() -> void:
	await _start()
	_hold(CockpitControls.WHEEL, CockpitControls.NONE)
	var idle := _feel(L)
	check(idle.x > 0.0 and idle.x < 0.08, "faint idle %.3f" % idle.x)
	near(_feel(R).x, 0.0, 0.0001, "empty hand")
	car.input.throttle = 1.0
	car.engine_omega = 6000.0 / Car.RPM
	var loud := _feel(L)
	check(loud.x > idle.x and loud.x < 0.12 and loud.y > idle.y, "load and revs %s" % loud)
	lab.free_car()


func test_front_tire_slip_reaches_the_wheel_only() -> void:
	await _start()
	_hold(CockpitControls.WHEEL, CockpitControls.HANDBRAKE)
	var calm := _feel(L)
	var calm_other := _feel(R)
	for i in 2:
		car.wheels[i].slip_norm = 2.5
		car.wheels[i].slide = 4.0
	check(_feel(L).x > calm.x + 0.2, "scrub in the wheel")
	near(_feel(R).x, calm_other.x, 0.001, "not in the lever")
	for i in 2:
		car.wheels[i].load_n = 0.0
	near(_feel(L).x, calm.x, 0.001, "an unloaded tire says nothing")
	lab.free_car()


func test_hits_curbs_roughness_and_steering_torque() -> void:
	await _start()
	_hold(CockpitControls.WHEEL, CockpitControls.NONE)
	var calm := _feel(L).x
	car.wheels[2].bump_speed = 1.5
	check(_feel(L).x > calm + 0.4, "a hit")
	car.wheels[2].bump_speed = 0.0
	check(_feel(L).x > calm + 0.2, "still felt the next frame")
	near(_feel(L, 40).x, calm, 0.001, "then gone")

	car.local_velocity = Vector3(0.0, 0.0, -20.0)
	var rolling := _feel(L).x
	car.wheels[0].surface = load("res://data/surfaces/curb.tres")
	check(_feel(L).x > rolling + 0.1, "curb")
	car.wheels[0].surface = load("res://data/surfaces/gravel.tres")
	if car.wheels[0].surface.roughness > 0.0:
		check(_feel(L).x > rolling + 0.01, "rough ground")
	car.wheels[0].surface = load("res://data/surfaces/tarmac.tres")
	car.steer_torque = -40.0
	check(_feel(L).x > rolling + 0.1, "steering torque")
	lab.free_car()


func test_grind_is_strong_and_only_in_the_lever_hand() -> void:
	await _start()
	_hold(CockpitControls.WHEEL, CockpitControls.SHIFTER)
	var wheel := _feel(L)
	controls.grinding = true
	check(_feel(R).x > 0.8, "strong in the lever")
	near(_feel(L).x, wheel.x, 0.001, "not in the wheel")
	controls.grinding = false
	check(_feel(R).x < 0.1, "stops")
	car.grinding = true
	check(_feel(R).x > 0.8, "the gearbox itself grinding is felt too")
	_hold(CockpitControls.WHEEL, CockpitControls.NONE)
	near(_feel(R).x, 0.0, 0.0001, "not once the hand is off")
	lab.free_car()


func test_click_decays_quickly() -> void:
	await _start()
	car.engine.running = false
	haptics.click(R, 0.8)
	near(haptics.level(R).x, 0.8, 0.001, "at once")
	near(_feel(R).x, 0.8, 0.001, "full on the first frame, holding nothing")
	var next := _feel(R).x
	check(next > 0.0 and next < 0.8, "decaying %.2f" % next)
	near(_feel(R, 2).x, 0.0, 0.0001, "over within about 25 ms")
	near(haptics.level(L).x, 0.0, 0.0001, "other hand untouched")
	haptics.click(L, 5.0)
	near(haptics.level(L).x, 1.0, 0.001, "clamped")
	haptics.click(-1, 1.0)
	lab.free_car()


func test_stays_in_range_when_everything_happens() -> void:
	await _start()
	_hold(CockpitControls.WHEEL, CockpitControls.SHIFTER)
	car.local_velocity = Vector3(20.0, 0.0, -50.0)
	car.steer_torque = 500.0
	car.engine_omega = 9000.0 / Car.RPM
	car.input.throttle = 1.0
	car.grinding = true
	for w in car.wheels:
		w.slip_norm = 12.0
		w.slide = 60.0
		w.load_n = 40000.0
		w.bump_speed = 20.0
		w.surface = load("res://data/surfaces/curb.tres")
	haptics.click(L, 1.0)
	haptics.click(R, 1.0)
	_feel(L)
	_feel(R)
	lab.free_car()
