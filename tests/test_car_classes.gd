extends TestCase
## What makes the three cars different: lift-off line, gravel traction, boost, gearing, parking.


func _yaw_radius(car: Car) -> float:
	return car.speed / maxf(absf(car.angular_velocity.y), 0.0001)


func _kinematic_radius(car: Car) -> float:
	var steer := (car.wheels[Car.FL].steer + car.wheels[Car.FR].steer) * 0.5
	return car.spec.wheelbase / tan(absf(steer))


func test_hatch_tightens_line_on_lift() -> void:
	var lab := CarLab.new(self, "hatch")
	var car := lab.car
	await lab.reach(60.0)
	car.input.steer_held = true
	car.input.steer_target = 0.85
	car.input.throttle = 0.2
	await ticks(240)
	var before := 0.0
	for i in 60:
		await lab.tick()
		before += _yaw_radius(car) / 60.0
	car.input.throttle = 0.0
	await ticks(180)
	var after := 0.0
	for i in 60:
		await lab.tick()
		after += _yaw_radius(car) / 60.0
	note("hatch radius %.1f m on throttle, %.1f m after lift" % [before, after])
	check(after < before, "lifting mid-corner tightens the line: %.1f m to %.1f m" % [before, after])
	check(before > _kinematic_radius(car) * 1.02, "hatch understeers: %.1f m against %.1f m kinematic" % [before, _kinematic_radius(car)])
	lab.free_car()


func test_turbo_beats_coupe_on_gravel() -> void:
	var turbo := CarLab.new(self, "turbo", "gravel")
	var t_turbo: float = await turbo.sprint(60.0)
	turbo.free_car()
	var coupe := CarLab.new(self, "coupe", "gravel")
	var t_coupe: float = await coupe.sprint(60.0)
	coupe.free_car()
	note("gravel 0-60 km/h: turbo %.2f s, coupe %.2f s" % [t_turbo, t_coupe])
	check(t_turbo < t_coupe, "turbo is quicker on gravel: %.2f s against %.2f s" % [t_turbo, t_coupe])


func test_turbo_boost_falls_off() -> void:
	var lab := CarLab.new(self, "turbo")
	var car := lab.car
	await lab.reach(90.0)
	car.input.throttle = 1.0
	await ticks(90)
	var full := car.engine.boost
	car.input.throttle = 0.0
	await ticks(30)
	var closed := car.engine.boost
	note("turbo boost %.2f on throttle, %.2f a quarter second after lift" % [full, closed])
	check(full > 0.7, "boost builds under throttle: %.2f" % full)
	check(closed < full * 0.5, "boost falls off when the throttle closes: %.2f to %.2f" % [full, closed])
	lab.free_car()


func test_cars_differ_in_redline_and_gears() -> void:
	var cars := ["coupe", "hatch", "turbo"]
	var specs := {}
	for c in cars:
		if ResourceLoader.exists("res://data/cars/%s.tres" % c):
			specs[c] = load("res://data/cars/%s.tres" % c)
	check(specs.has("hatch") and specs.has("turbo"), "hatch and turbo data files load")
	for a in specs:
		for b in specs:
			if a >= b:
				continue
			check(not is_equal_approx(specs[a].redline, specs[b].redline), "%s and %s share a redline" % [a, b])
			check(specs[a].gears != specs[b].gears, "%s and %s share gear ratios" % [a, b])
	note("redlines: " + ", ".join(specs.keys().map(func(k: String) -> String: return "%s %d" % [k, specs[k].redline])))


func test_parked_hatch_and_turbo_stay_put() -> void:
	for c in ["hatch", "turbo"]:
		var lab := CarLab.new(self, c)
		lab.car.input.handbrake = 1.0
		lab.car.input.brake = 1.0
		await ticks(60)
		var from := lab.car.global_position
		await ticks(600)
		var moved := (lab.car.global_position - from).length()
		check(moved < 0.02, "%s moved %.3f m in 5 s parked" % [c, moved])
		lab.free_car()
