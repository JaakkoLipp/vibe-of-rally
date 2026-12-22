## An AI driver laps the two newer tracks, and a car is driven flat out over the canyon's crests.
extends "res://tests/lib/ai_lab.gd"

## Lap position of the two jumps on the canyon, found from the road itself: where it falls away hardest.
func _crests(t: Track) -> Array[float]:
	var found: Array[float] = []
	var bend := func(i: int) -> float:
		return (t.pos[posmod(i + 3, t.count)].y - 2.0 * t.pos[posmod(i, t.count)].y
				+ t.pos[posmod(i - 3, t.count)].y) / (9.0 * t.step * t.step)
	for i in t.count:
		var here: float = bend.call(i)
		if here > -0.008:
			continue
		var peak := true
		for k in range(-10, 11):
			peak = peak and here <= float(bend.call(i + k))
		if peak and (found.is_empty() or i * t.step - found[-1] > 30.0):
			found.append(i * t.step)
	return found


## Laps the car and returns every time it was off the ground: {s, air, room, speed} where it landed.
func _fly(t: Track, r: Run, laps: int, limit: float) -> Array[Dictionary]:
	var flights: Array[Dictionary] = []
	var air := 0.0
	var time := 0.0
	while time < limit and r.lap_times.size() < laps:
		_step(t, r)
		await tree.physics_frame
		time += TICK
		var up := 0
		for w in r.car.wheels:
			up += int(not w.grounded)
		if up >= 3:
			air += TICK
			continue
		if air > 0.1:
			var at := t.locate(r.car.global_position, r.hint)
			var room := t.half_width[int(at.z)] - absf(at.y)
			flights.append({"s": at.x, "air": air, "room": room, "speed": r.car.speed})
		air = 0.0
	return flights


## The land under each track as its scenery leaves it. The seasons share it, so it is built once.
static var _land := {}


## The scenery shapes the ground the wheels stand on (the coast carves it down to the sea).
func _shape(t: Track, name: String) -> void:
	if not _land.has(name):
		var woods := TrackScenery.new()
		tree.root.add_child(woods)
		woods.setup(t)
		woods.free()
		_land[name] = t.ground.heights
	t.ground.heights = _land[name]


## Two laps in one season on one track: no rescues, on the road, close to the predicted time.
func _drive(name: String, winter: bool) -> void:
	var t := _track(winter, name)
	_shape(t, name)
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var r := _run_of(t, line, spec, "holt", 2, 7)
	var flights := await _fly(t, r, 2, 260.0)
	var season := "%s %s" % [name, "winter" if winter else "summer"]
	if r.lap_times.size() < 2:
		check(false, season + " did not finish two laps")
	else:
		var lap := r.lap_times[1]
		var off := 100.0 * r.off / r.samples
		note("%s: predicted %.1f s, driven %.1f s and %.1f s, off road %.1f %%, rescues %d"
				% [season, line.lap_time, r.lap_times[0], lap, off, r.driver.recoveries])
		check(off < 2.0, "%s off road %.1f %%" % [season, off])
		check(absf(lap / line.lap_time - 1.0) < 0.15, "%s lap %.1f against %.1f" % [season, lap, line.lap_time])
		check(r.driver.recoveries == 0, season + " needed a rescue")
		var longest := 0.0
		for f in flights:
			longest = maxf(longest, f["air"])
		if name == "canyon":
			note("%s: driving its own way it leaves the ground %d times, longest %.2f s" % [season, flights.size(), longest])
	await _free([r])


func test_coast_summer() -> void:
	await _drive("coast", false)


func test_coast_winter() -> void:
	await _drive("coast", true)


func test_canyon_summer() -> void:
	await _drive("canyon", false)


func test_canyon_winter() -> void:
	await _drive("canyon", true)


## The AI slows a little for a crest, so here the planned speed limit of the crests is lifted: the driver
## arrives as a player does who keeps the foot in, and still brakes for the corner after.
func test_canyon_jumps() -> void:
	var t := _track(false, "canyon")
	var spec := _spec(0)
	var line := RacingLine.build(t, spec)
	var crests := _crests(t)
	check(crests.size() == 2, "crests found at %s" % [crests])
	for s in crests:
		for k in range(-20, 21):
			line.corner[posmod(int(s / t.step) + k, t.count)] = 60.0
		# Straight road where it lands.
		for k in range(-5, 18):
			check(absf(t.curvature[posmod(int(s / t.step) + k, t.count)]) < 0.01, "crest at %.0f bends" % s)
	var r := _run_of(t, line, spec, "holt", 2, 7)
	var flights := await _fly(t, r, 2, 160.0)
	for f in flights:
		note("landed at s %.0f after %.2f s in the air, %.1f m inside the edge, %.0f km/h"
				% [f["s"], f["air"], f["room"], float(f["speed"]) * 3.6])
		check(float(f["air"]) > 0.25 and float(f["air"]) < 0.8, "air time %.2f" % f["air"])
		check(float(f["room"]) > 0.9, "landed at the edge, %.1f m in" % f["room"])
		var near := false
		for s in crests:
			near = near or absf(float(f["s"]) - s) < 35.0
		check(near, "flew away from a crest at %.0f" % f["s"])
	check(flights.size() >= 4, "%d jumps in two laps" % flights.size())
	check(r.lap_times.size() == 2 and r.driver.recoveries == 0, "laps with jumps")
	await _free([r])
