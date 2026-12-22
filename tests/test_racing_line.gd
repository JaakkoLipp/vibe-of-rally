extends TestCase

static var _cache: Dictionary = {}


const TRACKS: Array[String] = ["loop", "coast", "canyon"]


func _built(winter := false, name := "loop") -> Array:
	var key := "%s %s" % [name, winter]
	if not _cache.has(key):
		var t := Track.build(load("res://data/tracks/%s.tres" % name), winter)
		var spec: CarSpec = load("res://data/cars/coupe.tres")
		var start := Time.get_ticks_msec()
		var line := RacingLine.build(t, spec)
		_cache[key] = [t, line, Time.get_ticks_msec() - start]
	return _cache[key]


func test_stays_on_road_and_bends_less() -> void:
	for name in TRACKS:
		_stays_on_road(name)


func _stays_on_road(name: String) -> void:
	var t: Track = _built(false, name)[0]
	var line: RacingLine = _built(false, name)[1]
	var ms: int = _built(false, name)[2]
	# The limit is about the work. A busy machine can slow one build down, so the best of three counts.
	for i in 2:
		if ms >= 0.6 * t.length:
			var start := Time.get_ticks_msec()
			RacingLine.build(t, load("res://data/cars/coupe.tres"))
			ms = mini(ms, Time.get_ticks_msec() - start)
	check(ms < 0.6 * t.length, "%s build took %d ms" % [name, ms])
	note("line build %d ms" % ms)
	var centre := 0.0
	var driven := 0.0
	var centre_square := 0.0
	var driven_square := 0.0
	for i in t.count:
		var room := t.half_width[i] - RacingLine.MARGIN
		var curbed := t.curb_left[i] if line.offset[i] < 0.0 else t.curb_right[i]
		check(absf(line.offset[i]) <= room + (RacingLine.CURB_USE if curbed == 1 else 0.0) + 0.001,
				"off the road at %d" % i)
		check(absf(line.offset[(i + 1) % t.count] - line.offset[i]) < 1.2, "jagged at %d" % i)
		centre += absf(t.curvature[i])
		driven += absf(line.curvature[i])
		centre_square += t.curvature[i] ** 2
		driven_square += line.curvature[i] ** 2
	check(driven < centre * 0.97, "curvature %.2f against %.2f" % [driven, centre])
	check(driven_square < centre_square * 0.96, "bending %.3f against %.3f" % [driven_square, centre_square])
	note("curvature sum %.0f %%, squared %.0f %% of the centre line"
			% [100.0 * driven / centre, 100.0 * driven_square / centre_square])
	near(line.offset_at(t.length + 4.0), line.offset_at(4.0), 0.001, "wraps")


func test_speeds() -> void:
	for name in TRACKS:
		_speeds(name)


func _speeds(track: String) -> void:
	for winter: bool in [false, true]:
		var t: Track = _built(winter, track)[0]
		var line: RacingLine = _built(winter, track)[1]
		var slow := INF
		var slow_at := 0
		var fast := 0.0
		for i in t.count:
			if absf(t.curvature[i]) > 1.0 / 25.0:
				if line.speed[i] < slow:
					slow = line.speed[i]
					slow_at = i
			fast = maxf(fast, line.speed[i])
		check(slow < line.speed_at(40.0) * 0.6, "hairpin %.1f against straight %.1f" % [slow, line.speed_at(40.0)])
		check(fast > (20.0 if winter else 30.0) and fast < 60.0, "top speed %.1f" % fast)
		var name := track + (" winter" if winter else " summer")
		note("%s: lap %.1f s, hairpin %.0f km/h at s %.0f, fastest %.0f km/h"
				% [name, line.lap_time, slow * 3.6, slow_at * t.step, fast * 3.6])
		check(line.lap_time > 40.0 and line.lap_time < 120.0, "lap time")
		var mu := 0.3 if winter else 1.0
		for i in t.count:
			var next := (i + 1) % t.count
			var here := mu
			if not winter and t.surface[i] == Track.GRAVEL:
				here = 0.6
			var slowing := (line.speed[i] ** 2 - line.speed[next] ** 2) / (2.0 * t.step)
			# Grip, plus what drag, rolling and a climb add.
			here += tan(absf(t.bank[i]))
			check(slowing < here * 9.81 * 1.05 + 1.6, "%s braking %.1f m/s2 at %d" % [name, slowing, i])
			var lateral := line.speed[i] ** 2 * absf(line.curvature[i])
			check(lateral < here * 9.81 * 1.12, "%s cornering %.1f m/s2 at %d" % [name, lateral, i])
