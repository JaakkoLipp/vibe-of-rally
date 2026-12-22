class_name CarLab
extends RefCounted
## Puts one car on a flat plane and drives it like a careful test driver.

const TICK := 1.0 / 120.0

var case: TestCase
var car: Car
var _foot := 1.0


func _init(test: TestCase, car_name: String, surface := "tarmac", slope := 0.0, lane := 0.0) -> void:
	case = test
	car = Car.new()
	car.spec = load("res://data/cars/%s.tres" % car_name)
	car.ground = Ground.new(load("res://data/surfaces/%s.tres" % surface), slope)
	test.tree.root.add_child(car)
	car.input.auto_clutch = true
	var up := Vector3(0.0, 1.0, tan(deg_to_rad(slope))).normalized()
	var side := Vector3.RIGHT
	car.reset_to(Transform3D(Basis(side, up, side.cross(up)), Vector3(lane, 0.0, 0.0)))


func free_car() -> void:
	car.queue_free()


func tick() -> void:
	await case.tree.physics_frame


## Throttle that keeps driven wheels near their grip peak.
func traction_throttle() -> float:
	var worst := 0.0
	for w in car.wheels:
		if w.driven_share > 0.0:
			worst = maxf(worst, w.slip_norm)
	_foot = move_toward(_foot, clampf(1.0 - (worst - 0.95) * 0.6, 0.35, 1.0), TICK * 6.0)
	return _foot


func auto_gear() -> void:
	if car.gear < 1:
		car.input.gear_request = 1
	elif car.rpm > car.spec.redline - 250.0 and car.input.gear_request == car.gear and car.gear < car.spec.top_gear():
		car.input.gear_request = car.gear + 1


## Seconds from standstill to a speed in km/h.
func sprint(target_kmh: float) -> float:
	car.input.steer_held = true
	car.input.brake = 1.0
	car.input.gear_request = 1
	for i in 60:
		car.input.throttle = 0.6
		await tick()
	car.input.brake = 0.0
	var time := 0.0
	while car.kmh < target_kmh and time < 40.0:
		car.input.throttle = traction_throttle()
		auto_gear()
		await tick()
		time += TICK
	return time


func reach(target_kmh: float) -> void:
	car.input.steer_held = true
	car.input.steer_target = 0.0
	car.input.brake = 0.0
	car.linear_velocity = -car.global_basis.z * target_kmh / 3.6
	for w in car.wheels:
		w.omega = target_kmh / 3.6 / car.spec.wheel_radius
	var g := 1
	while g < car.spec.top_gear() and absf(car.gearbox_rpm(g)) > car.spec.redline * 0.75:
		g += 1
	car.gear = g
	car.input.gear_request = g
	car.engine_omega = absf(car.gearbox_rpm(g)) / Car.RPM
	car.engagement = 1.0
	for i in 60:
		car.input.throttle = clampf((target_kmh - car.kmh) * 0.3 + 0.15, 0.0, 1.0)
		await tick()


## Average braking in g from 100 to 15 km/h with a steady pedal.
func brake_g(pedal: float) -> float:
	await reach(100.0)
	car.input.throttle = 0.0
	car.input.brake = pedal
	var from := car.linear_velocity.length()
	var time := 0.0
	while car.kmh > 15.0 and time < 30.0:
		await tick()
		time += TICK
	return (from - car.linear_velocity.length()) / time / 9.81


## Best steady cornering in g at one speed, winding the wheel on slowly.
func corner_g(at_kmh: float) -> float:
	await reach(at_kmh)
	var best := 0.0
	var smooth := 0.0
	for i in 1500:
		car.input.steer_target = minf(i * 0.0028, 3.6)
		car.input.throttle = clampf((at_kmh - car.kmh) * 0.25 + 0.12, 0.0, 0.8)
		await tick()
		smooth = lerpf(smooth, absf(car.angular_velocity.y) * car.linear_velocity.length(), 0.03)
		var lat := absf(car.acceleration.x)
		best = maxf(best, minf(smooth, lat))
		if absf(rad_to_deg(atan2(car.local_velocity.x, car.speed))) > 35.0:
			break
	return best / 9.81
