extends TestCase


func test_parked_car_stays_put() -> void:
	for slope in [0.0, 10.0]:
		var lab := CarLab.new(self, "coupe", "tarmac", slope)
		lab.car.input.handbrake = 1.0
		lab.car.input.brake = 1.0
		await ticks(60)
		var from := lab.car.global_position
		await ticks(600)
		var moved := (lab.car.global_position - from).length()
		check(moved < 0.02, "moved %.3f m in 5 s on a %.0f degree slope" % [moved, slope])
		check(absf(lab.car.wheels[0].compression - lab.car.spec.travel * 0.45) < 0.06, "suspension settles mid travel")
		lab.free_car()


func test_clutch_dump_stalls_and_restarts() -> void:
	var lab := CarLab.new(self, "coupe")
	var i := lab.car.input
	i.auto_clutch = false
	i.brake = 1.0
	i.clutch = 1.0
	await ticks(30)
	i.gear_request = 1
	await ticks(10)
	check(lab.car.gear == 1, "first gear goes in with the clutch down")
	i.clutch = 0.0
	await ticks(60)
	check(not lab.car.engine.running, "engine stalls")
	i.clutch = 1.0
	await ticks(90)
	check(lab.car.engine.running, "clutch down restarts the engine")
	lab.free_car()


func test_gentle_clutch_pulls_away() -> void:
	var lab := CarLab.new(self, "coupe")
	var i := lab.car.input
	i.auto_clutch = false
	i.clutch = 1.0
	await ticks(20)
	i.gear_request = 1
	i.throttle = 0.35
	await ticks(30)
	for t in 240:
		i.clutch = maxf(0.0, 1.0 - t / 200.0)
		await lab.tick()
	check(lab.car.engine.running, "engine survives a gentle start")
	check(lab.car.speed > 2.0, "car moves, %.1f m/s" % lab.car.speed)
	lab.free_car()


func test_gear_without_clutch_grinds() -> void:
	var lab := CarLab.new(self, "coupe")
	await lab.reach(70.0)
	var i := lab.car.input
	i.auto_clutch = false
	i.throttle = 0.0
	i.gear_request = 0
	await ticks(5)
	lab.car.engine_omega = 6500.0 / Car.RPM
	i.gear_request = 4
	await ticks(2)
	check(lab.car.gear == 0 and lab.car.grinding, "wrong revs without clutch grinds")
	i.clutch = 1.0
	await ticks(15)
	check(lab.car.gear == 4 and not lab.car.grinding, "clutch lets it in")
	i.gear_request = -1
	await ticks(5)
	check(lab.car.gear == 4, "reverse stays out while rolling forward")
	lab.free_car()


func test_released_wheel_centres() -> void:
	var lab := CarLab.new(self, "coupe")
	await lab.reach(60.0)
	var i := lab.car.input
	i.steer_target = deg_to_rad(80.0)
	await ticks(40)
	var held := lab.car.steer_angle
	i.steer_held = false
	i.throttle = 0.15
	var over := 0.0
	for t in 240:
		await lab.tick()
		over = minf(over, lab.car.steer_angle)
	near(rad_to_deg(held), 80.0, 1.0, "held angle")
	near(rad_to_deg(lab.car.steer_angle), 0.0, 8.0, "wheel comes back to centre")
	check(rad_to_deg(over) > -60.0, "no wild overshoot, %.0f degrees" % rad_to_deg(over))
	lab.free_car()


func test_released_wheel_countersteers_in_a_slide() -> void:
	var lab := CarLab.new(self, "coupe", "gravel")
	await lab.reach(60.0)
	var i := lab.car.input
	i.steer_held = false
	i.throttle = 0.0
	# Throw the tail out to the right: the nose turns left.
	lab.car.angular_velocity = Vector3(0.0, 1.6, 0.0)
	await ticks(35)
	check(lab.car.steer_angle < deg_to_rad(-15.0), "wheel turns right into the slide, %.0f" % rad_to_deg(lab.car.steer_angle))
	lab.free_car()


func test_standing_wheel_does_not_centre() -> void:
	var lab := CarLab.new(self, "coupe")
	var i := lab.car.input
	i.brake = 1.0
	i.steer_held = true
	i.steer_target = 2.0
	await ticks(60)
	i.steer_held = false
	await ticks(240)
	check(lab.car.steer_angle > 1.4, "no forward speed, no centring: %.2f" % lab.car.steer_angle)
	lab.free_car()


func test_handbrake_turns_the_car() -> void:
	var lab := CarLab.new(self, "coupe", "gravel")
	await lab.reach(55.0)
	var i := lab.car.input
	i.throttle = 0.0
	i.steer_target = 2.2
	await ticks(25)
	i.quick_handbrake = true
	await ticks(110)
	var slip := rad_to_deg(atan2(lab.car.local_velocity.x, lab.car.speed))
	check(absf(slip) > 25.0, "tail comes round, slip %.0f degrees" % slip)
	check(lab.car.engine.running, "quick handbrake does not stall")
	lab.free_car()


func test_power_oversteer_and_lift() -> void:
	# Rear drive on gravel: full throttle in second makes the tail step out.
	var lab := CarLab.new(self, "coupe", "gravel")
	await lab.reach(45.0)
	var i := lab.car.input
	i.gear_request = 2
	i.steer_target = 1.6
	i.throttle = 1.0
	await ticks(150)
	check(lab.car.wheels[2].slip_norm > 1.0 or lab.car.wheels[3].slip_norm > 1.0, "rear tires go past the peak")
	lab.free_car()


func test_top_speed_is_sane() -> void:
	var lab := CarLab.new(self, "coupe")
	await lab.reach(150.0)
	for t in 2400:
		lab.car.input.throttle = 1.0
		lab.auto_gear()
		await lab.tick()
	note("top speed %.0f km/h" % lab.car.kmh)
	check(lab.car.kmh > 165.0 and lab.car.kmh < 215.0, "top speed %.0f" % lab.car.kmh)
	lab.free_car()
