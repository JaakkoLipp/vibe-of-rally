extends Figures
## Automatic gearbox: launch times, shift spacing, braking to a stop, reverse, and no hunting on gravel.


## One tick with the pedals as the player holds them.
func _step(lab: CarLab, shift: AutoShift, throttle: float, brake: float) -> void:
	var input := lab.car.input
	input.steer_held = true
	input.steer_target = 0.0
	input.throttle = brake if shift.swapped else throttle
	input.brake = throttle if shift.swapped else brake
	shift.update(CarLab.TICK)
	await lab.tick()


## Gear changes of the car, with the time each one happened, in seconds since the test started.
func _record(car: Car, changes: Array, clock: Array) -> void:
	car.gear_changed.connect(func(_g: int) -> void: changes.append([clock[0], car.gear]))


func test_sprint_to_100() -> void:
	for c in SPRINT:
		var lab := CarLab.new(self, c)
		var shift := AutoShift.new()
		shift.setup(lab.car)
		var changes: Array = []
		var clock := [0.0]
		_record(lab.car, changes, clock)
		var time := 0.0
		while lab.car.kmh < 100.0 and time < 30.0:
			# The same careful foot as in the sprint test, so only the gearbox makes a difference.
			await _step(lab, shift, lab.traction_throttle(), 0.0)
			time += CarLab.TICK
			clock[0] = time
		note("%s 0-100 km/h in %.2f s, %d gear changes" % [c, time, changes.size()])
		check(time <= SPRINT[c] * 1.06, "%s 0-100 km/h in %.2f s, more than 6%% slower than %.1f s" % [c, time, SPRINT[c]])
		check(changes.size() >= 2, "%s changed up through the gears: %d changes" % [c, changes.size()])
		for i in range(1, changes.size()):
			var gap: float = changes[i][0] - changes[i - 1][0]
			check(gap >= 0.34, "%s shifts %.2f s apart" % [c, gap])
		lab.free_car()


## Half throttle shifts up at a lower road speed than full throttle.
func test_light_throttle_shifts_up_earlier() -> void:
	var speeds := {}
	for throttle in [0.5, 1.0]:
		var lab := CarLab.new(self, "coupe")
		var shift := AutoShift.new()
		shift.setup(lab.car)
		var first := [-1.0]
		lab.car.gear_changed.connect(func(g: int) -> void:
			if g == 2 and first[0] < 0.0:
				first[0] = lab.car.rpm)
		var time := 0.0
		while first[0] < 0.0 and time < 30.0:
			await _step(lab, shift, throttle, 0.0)
			time += CarLab.TICK
		speeds[throttle] = first[0]
		note("coupe 1-2 at %.0f%% throttle: %.0f rpm, %.1f km/h" % [throttle * 100.0, first[0], lab.car.kmh])
		lab.free_car()
	check(speeds[0.5] > 0.0 and speeds[1.0] > 0.0, "both reached second gear")
	check(speeds[0.5] < speeds[1.0], "half throttle shifts at %.0f rpm, not above full throttle's %.0f rpm" % [speeds[0.5], speeds[1.0]])


## From 120 km/h to a standstill with the brake only: revs never pass the redline, the car ends in first.
func test_brakes_to_stop_in_first() -> void:
	for c in ["coupe", "turbo"]:
		var lab := CarLab.new(self, c)
		await lab.reach(120.0)
		var shift := AutoShift.new()
		shift.setup(lab.car)
		var peak := 0.0
		var time := 0.0
		while absf(lab.car.speed) > 0.5 and time < 40.0:
			await _step(lab, shift, 0.0, 1.0)
			peak = maxf(peak, lab.car.rpm)
			time += CarLab.TICK
		for i in 60:
			await _step(lab, shift, 0.0, 0.0)
		note("%s 120 to 0 km/h in %.2f s, peak %.0f rpm, gear %d" % [c, time, peak, lab.car.gear])
		check(time < 40.0, "%s stopped in time" % c)
		check(peak < lab.car.spec.redline * 1.02, "%s overrevved: %.0f rpm" % [c, peak])
		check(lab.car.gear == 1, "%s ends in first, got gear %d" % [c, lab.car.gear])
		check(not shift.swapped, "%s did not go into reverse without brake held" % c)
		lab.free_car()


## Brake held at a standstill goes into reverse, throttle held there comes out again, then forward works.
## The clutch takes about a second to bite from rest, so each stage waits for its condition, with a time limit.
func test_reverse_and_forward_again() -> void:
	var lab := CarLab.new(self, "hatch")
	var shift := AutoShift.new()
	shift.setup(lab.car)
	var time := 0.0
	while not (shift.swapped and lab.car.gear == -1) and time < 3.0:
		await _step(lab, shift, 0.0, 1.0)
		time += CarLab.TICK
	check(shift.swapped and lab.car.gear == -1, "brake at standstill selects reverse, gear %d" % lab.car.gear)
	time = 0.0
	while lab.car.speed > -2.0 and time < 6.0:
		await _step(lab, shift, 0.0, 1.0)
		time += CarLab.TICK
	check(lab.car.speed <= -2.0, "car rolls backwards, speed %.2f m/s" % lab.car.speed)
	time = 0.0
	while shift.swapped and time < 6.0:
		await _step(lab, shift, 1.0, 0.0)
		time += CarLab.TICK
	check(not shift.swapped, "throttle at standstill brings the car out of reverse")
	time = 0.0
	while lab.car.speed < 3.0 and time < 6.0:
		await _step(lab, shift, 1.0, 0.0)
		time += CarLab.TICK
	check(lab.car.gear == 1, "back in first after reverse, got %d" % lab.car.gear)
	check(lab.car.speed >= 3.0, "drives forward again, speed %.2f m/s" % lab.car.speed)
	lab.free_car()


## Steady 60 % throttle on gravel for 20 s: a few shifts, all in one direction.
func test_no_hunting_on_gravel() -> void:
	var lab := CarLab.new(self, "coupe", "gravel")
	var shift := AutoShift.new()
	shift.setup(lab.car)
	var changes: Array = []
	var clock := [0.0]
	_record(lab.car, changes, clock)
	var time := 0.0
	while time < 20.0:
		await _step(lab, shift, 0.6, 0.0)
		time += CarLab.TICK
		clock[0] = time
	note("gravel 60%% throttle for 20 s: %d gear changes, top speed %.0f km/h" % [changes.size(), lab.car.kmh])
	check(changes.size() <= 5, "%d gear changes in 20 s" % changes.size())
	for i in range(1, changes.size()):
		var reversed: bool = changes[i][1] < changes[i - 1][1] and changes[i][0] - changes[i - 1][0] < 3.0
		check(not reversed, "shifted back down %.1f s after a shift up" % (changes[i][0] - changes[i - 1][0]))
	lab.free_car()


## Holding the brake on the grid must not end in reverse when the lights go green.
func test_brake_on_the_grid() -> void:
	var lab := CarLab.new(self, "coupe")
	var shift := AutoShift.new()
	shift.setup(lab.car)
	lab.car.frozen = true
	for i in 240:
		await _step(lab, shift, 0.0, 1.0)
	check(not shift.swapped and lab.car.input.gear_request == 1, "first gear while waiting")
	lab.car.frozen = false
	lab.car.input.handbrake = 0.0
	for i in 120:
		await _step(lab, shift, 1.0, 0.0)
	check(lab.car.speed > 1.0 and lab.car.gear == 1, "and away (%.1f m/s)" % lab.car.speed)
	lab.free_car()


## Out of a slow corner the engine must be where it pulls.
func test_right_gear_after_a_corner() -> void:
	for c in SPRINT:
		var lab := CarLab.new(self, c)
		await lab.reach(110.0)
		var shift := AutoShift.new()
		shift.setup(lab.car)
		while lab.car.kmh > 45.0:
			await _step(lab, shift, 0.0, 0.7)
		for i in 60:
			await _step(lab, shift, 1.0, 0.0)
		note("%s at %.0f km/h out of the corner: gear %d, %.0f rpm" % [c, lab.car.kmh, lab.car.gear, lab.car.rpm])
		check(lab.car.rpm > lab.car.spec.redline * 0.5, "%s pulls at %.0f rpm" % [c, lab.car.rpm])
		lab.free_car()
