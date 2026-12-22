## Other cars on the road, getting out of trouble, and the cost. The helpers live in test_ai.gd.
extends "res://tests/lib/ai_lab.gd"


func _place(t: Track, car: Car, s: float, d: float) -> void:
	car.reset_to(t.pose(s, d))


func _touching(a: Car, b: Car) -> bool:
	return b in a.get_colliding_bodies()


## A quick driver comes up behind a car doing about 60 km/h.
func test_passes_a_slow_car() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var passed := 0
	var clean := 0
	const SEEDS := 4
	var who: Array[String] = ["holt", "brzeg", "salmela", "pellow"]
	for seed_value in SEEDS:
		var fast := _run_of(t, line, spec, who[seed_value], 2, seed_value + 1, false)
		var slow := _run_of(t, line, spec, "caldeira", 1, seed_value + 50, false)
		var start := 30.0 + seed_value * 190.0
		_place(t, fast.car, start, fast.driver.own_offset(start))
		_place(t, slow.car, start + 25.0, slow.driver.own_offset(start + 25.0))
		slow.driver.cool_down = true
		fast.cars.append(slow.car)
		slow.cars.append(fast.car)
		fast.car.contact_monitor = true
		fast.car.max_contacts_reported = 4
		var hits := 0
		var touching := false
		var time := 0.0
		var done := false
		while time < 60.0 and not done:
			_step(t, fast)
			_step(t, slow)
			await tree.physics_frame
			time += TICK
			var now := _touching(fast.car, slow.car)
			hits += int(now and not touching)
			touching = now
			var ahead := wrapf(t.locate(fast.car.global_position).x - t.locate(slow.car.global_position).x,
					-t.length * 0.5, t.length * 0.5)
			done = ahead > 8.0
		passed += int(done)
		clean += int(done and hits == 0)
		note("%s: %s after %.1f s, contacts %d" % [who[seed_value], "past" if done else "stuck", time, hits])
		await _free([fast, slow])
	check(passed >= SEEDS - 1, "passed %d of %d" % [passed, SEEDS])
	check(clean >= SEEDS - 1, "clean %d of %d" % [clean, SEEDS])


func test_avoids_a_parked_car() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	# On a straight, in a braking zone and in the middle of the gravel.
	for s: float in [60.0, 370.0, 640.0]:
		var r := _run_of(t, line, spec, "holt", 2, 5, false)
		var parked := _car(t, spec, false)
		_place(t, r.car, s - 120.0, r.driver.own_offset(s - 120.0))
		_place(t, parked, s, r.driver.own_offset(s))
		parked.frozen = true
		r.cars.append(parked)
		var from := parked.global_position
		var time := 0.0
		var closest := INF
		while time < 30.0 and r.timer.progress < 1e9:
			_step(t, r)
			await tree.physics_frame
			time += TICK
			closest = minf(closest, r.car.global_position.distance_to(parked.global_position))
			if wrapf(t.locate(r.car.global_position).x - s, -t.length * 0.5, t.length * 0.5) > 15.0:
				break
		check(time < 30.0, "got past the car at s %.0f" % s)
		check(parked.global_position.distance_to(from) < 0.3, "hit the car at s %.0f" % s)
		note("parked at s %.0f: past after %.1f s, closest %.1f m" % [s, time, closest])
		await _free([r])
		parked.queue_free()


func test_turns_round_and_backs_out() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var r := _run_of(t, line, spec, "holt", 2, 5)
	var back := t.pose(60.0, 0.0)
	back.basis = back.basis.rotated(back.basis.y, PI)
	r.car.reset_to(back)
	var time := 0.0
	while time < 30.0 and not (-r.car.global_basis.z.dot(t.dir[maxi(r.hint, 0)]) > 0.9 and r.car.speed > 10.0):
		_step(t, r)
		await tree.physics_frame
		time += TICK
	check(time < 30.0, "turned round")
	check(r.driver.recoveries > 0, "counted as a recovery")
	note("turned round in %.1f s" % time)
	await _free([r])


func test_cost() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var runs: Array = []
	var cars: Array[Car] = []
	var names: Array[String] = ["salmela", "holt", "brzeg", "caldeira", "pellow"]
	for i in 5:
		var r := _run_of(t, line, spec, names[i], 2, i)
		r.car.reset_to(t.grid_pose(i))
		cars.append(r.car)
		runs.append(r)
	var costs: Array[int] = []
	const COUNT := 1800
	for k in COUNT:
		var before := Time.get_ticks_usec()
		for r: Run in runs:
			r.driver.update(TICK, cars)
		costs.append(Time.get_ticks_usec() - before)
		await tree.physics_frame
	# The middle one: a busy machine takes the core away now and then, which says nothing about the work.
	costs.sort()
	@warning_ignore("integer_division")
	var each := costs[COUNT / 2] / 5.0
	note("%.1f us per driver per tick, five in a pack" % each)
	check(each < 80.0, "too dear: %.1f us" % each)
	await _free(runs)
