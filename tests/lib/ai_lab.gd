## Helpers for the AI tests.
extends TestCase

const TICK := 1.0 / 120.0

static var _tracks: Dictionary = {}


## One AI car with what is measured on it.
class Run:
	var car: Car
	var driver: AiDriver
	var cars: Array[Car] = []
	var line: RacingLine
	var timer: LapTimer
	var label := ""
	var hint := -1
	var samples := 0
	var off := 0
	var lap_times: Array[float] = []
	## Times the hands changed direction: a sawing driver shows here.
	var reversals := 0
	var turning := 1.0
	var wheel := 0.0
	var usec := 0
	var path: PackedFloat32Array = []
	var braking: PackedFloat32Array = []


func _track(winter: bool, name := "loop") -> Track:
	var key := "%s %s" % [name, winter]
	if not _tracks.has(key):
		_tracks[key] = Track.build(load("res://data/tracks/%s.tres" % name), winter)
	return _tracks[key]


func _spec(drive: int) -> CarSpec:
	var spec: CarSpec = load("res://data/cars/coupe.tres").duplicate()
	spec.drive = drive as CarSpec.Drive
	if drive == CarSpec.Drive.ALL:
		var curve := spec.torque_curve.duplicate()
		for i in curve.size():
			curve[i].y *= 1.8
		spec.torque_curve = curve
	return spec


func _car(t: Track, spec: CarSpec, ghost: bool) -> Car:
	var car := Car.new()
	car.spec = spec
	car.ground = t.ground
	tree.root.add_child(car)
	# Ghosts pass through each other, so many solo laps run at once.
	if ghost:
		car.collision_layer = 0
		car.collision_mask = 0
	car.reset_to(t.grid_pose(0))
	return car


func _run_of(t: Track, line: RacingLine, spec: CarSpec, who: String, level: int, seed_value: int, ghost := true) -> Run:
	var r := Run.new()
	r.car = _car(t, spec, ghost)
	r.line = line
	r.driver = AiDriver.new()
	r.driver.setup(r.car, t, line, load("res://data/drivers/%s.tres" % who), level, seed_value)
	r.cars = [r.car]
	r.timer = LapTimer.new()
	r.timer.setup(t, 1 << 20)
	r.label = "%s L%d drive %d" % [who, level, spec.drive]
	return r


func _step(t: Track, r: Run) -> void:
	var before := Time.get_ticks_usec()
	r.driver.update(TICK, r.cars)
	r.usec += Time.get_ticks_usec() - before
	var at := t.locate(r.car.global_position, r.hint)
	r.hint = int(at.z)
	var last := r.timer.last
	r.timer.update(at.x, TICK)
	if r.timer.last != last:
		r.lap_times.append(r.timer.last)
	r.samples += 1
	r.off += int(absf(at.y) > t.half_width[r.hint] + 0.3)
	var wheel := r.car.input.steer_target
	var rate := (wheel - r.wheel) / TICK
	if absf(rate) > 0.25 and signf(rate) != r.turning:
		r.turning = signf(rate)
		r.reversals += 1
	r.wheel = wheel
	# Where it runs and brakes on the flying lap.
	if r.timer.lap == 2:
		var k := int(at.x / 4.0)
		if r.path.size() == 0:
			r.path.resize(int(t.length / 4.0) + 1)
			r.path.fill(INF)
			r.braking.resize(r.path.size())
		r.path[k] = at.y
		r.braking[k] = maxf(r.braking[k], r.car.input.brake)


func _laps(t: Track, runs: Array, laps: int, limit: float) -> void:
	var time := 0.0
	while time < limit:
		var busy := false
		for r: Run in runs:
			if r.lap_times.size() < laps:
				busy = true
				_step(t, r)
		if not busy:
			return
		await tree.physics_frame
		time += TICK


func _free(runs: Array) -> void:
	for r: Run in runs:
		r.car.queue_free()
	await ticks(2)


func _report(r: Run, winter: bool) -> void:
	var season := "winter" if winter else "summer"
	if r.lap_times.size() < 2:
		check(false, "%s %s did not finish two laps" % [season, r.label])
		return
	var lap := r.lap_times[1]
	var ratio := lap / r.line.lap_time
	var off := 100.0 * r.off / r.samples
	note("%s %s: lap %.1f s (predicted %.1f, +%.0f %%), off road %.1f %%, hands reverse %.1f /s, mistakes %d, %.0f us/tick"
			% [season, r.label, lap, r.line.lap_time, (ratio - 1.0) * 100.0, off, r.reversals / (r.samples * TICK),
			r.driver.mistakes.size(), float(r.usec) / r.samples])
	check(off <= 3.0, "%s %s off road %.1f %%" % [season, r.label, off])
	check(ratio > 0.98 and ratio < 1.2, "%s %s lap %.1f against %.1f" % [season, r.label, lap, r.line.lap_time])
	check(r.driver.recoveries == 0, "%s %s needed recovery" % [season, r.label])
	var sawing := r.reversals / (r.samples * TICK)
	check(sawing < 3.0, "%s %s saws at the wheel: %.1f reversals a second" % [season, r.label, sawing])
