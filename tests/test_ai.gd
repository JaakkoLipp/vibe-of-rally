## Solo driving. The helpers live in lib/ai_lab.gd.
extends "res://tests/lib/ai_lab.gd"


## A clean lap for each level, then each drive type, changing nothing on the car but its inputs.
func _solo(winter: bool) -> void:
	var t := _track(winter)
	var runs: Array = []
	for drive: int in [0, 1, 2]:
		var spec := _spec(drive)
		var line := RacingLine.build(t, spec)
		for level: int in ([0, 1, 2] if drive == 0 else [2]):
			runs.append(_run_of(t, line, spec, "holt", level, 7))
	var specs: Array[String] = []
	for r: Run in runs:
		specs.append(_frozen_facts(r.car))
	await _laps(t, runs, 2, 320.0)
	for i in runs.size():
		var r: Run = runs[i]
		_report(r, winter)
		check(_frozen_facts(r.car) == specs[i], "%s touched the car or the grip" % r.label)
		check(r.car.input.auto_clutch, "uses the player's clutch assist")
	if runs[2].lap_times.size() > 1 and runs[1].lap_times.size() > 1 and runs[0].lap_times.size() > 1:
		check(runs[2].lap_times[1] < runs[1].lap_times[1] - 0.3, "hard beats medium")
		check(runs[1].lap_times[1] < runs[0].lap_times[1] - 0.3, "medium beats easy")
	await _free(runs)


func _frozen_facts(car: Car) -> String:
	var out := ""
	for resource: Resource in [car.spec, load("res://data/surfaces/tarmac.tres"), load("res://data/surfaces/gravel.tres"),
			load("res://data/surfaces/snow.tres")]:
		for p in resource.get_property_list():
			if p["usage"] & PROPERTY_USAGE_STORAGE:
				out += str(resource.get(p["name"]))
	return out + str(car.mass, car.center_of_mass, car.inertia, car.gravity_scale, car.linear_damp)


func test_solo_summer() -> void:
	await _solo(false)


func test_solo_winter() -> void:
	await _solo(true)


func test_styles_differ() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var runs: Array = [_run_of(t, line, spec, "salmela", 2, 3), _run_of(t, line, spec, "caldeira", 2, 3)]
	await _laps(t, runs, 2, 200.0)
	var late: Run = runs[0]
	var guard: Run = runs[1]
	_report(late, false)
	_report(guard, false)
	var apart := 0.0
	var brake_points := 0
	var later := 0.0
	var was := [false, false]
	var from := [-1, -1]
	var count := 0
	for k in mini(late.path.size(), guard.path.size()):
		if late.path[k] != INF and guard.path[k] != INF:
			apart += absf(late.path[k] - guard.path[k])
			count += 1
		for j in 2:
			var on: bool = (runs[j] as Run).braking[k] > 0.15
			if on and not was[j]:
				from[j] = k
			was[j] = on
		if from[0] >= 0 and from[1] >= 0 and absi(from[0] - from[1]) < 15:
			later += (from[0] - from[1]) * 4.0
			brake_points += 1
			from = [-1, -1]
	apart /= maxi(count, 1)
	later /= maxi(brake_points, 1)
	note("late braker brakes %.1f m later over %d points, lines %.2f m apart" % [later, brake_points, apart])
	check(later > 2.0 or apart > 0.3, "styles look the same")
	await _free(runs)


func test_mistakes_repeat_with_a_seed() -> void:
	var t := _track(false)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var logs: Array = []
	for attempt in 2:
		var runs: Array = [_run_of(t, line, spec, "pellow", 0, 21)]
		await _laps(t, runs, 2, 200.0)
		var r: Run = runs[0]
		var text := ""
		for m in r.driver.mistakes:
			text += "%d@%.0f " % [m["kind"], m["s"]]
		logs.append(text)
		if attempt == 0:
			note("mistakes %s, laps %s, recoveries %d" % [text, r.lap_times, r.driver.recoveries])
			check(r.driver.mistakes.size() > 0, "no mistakes in two laps")
			check(r.lap_times.size() == 2, "recovers and carries on")
		await _free(runs)
	check(logs[0] == logs[1], "same seed, same mistakes: %s / %s" % [logs[0], logs[1]])
