## The unlockable cars driven by the best AI driver: two laps in each season, all of them at once as ghosts.
extends "res://tests/lib/ai_lab.gd"

const CARS: Array[String] = ["wedge", "lionne", "pleiad", "vierwerk"]

## The land under a track as its scenery leaves it, which the coast carves down to the sea.
static var _land := {}


func _drive(name: String, winter: bool) -> void:
	var t := _track(winter, name)
	if not _land.has(name):
		var woods := TrackScenery.new()
		tree.root.add_child(woods)
		woods.setup(t)
		woods.free()
		_land[name] = t.ground.heights
	t.ground.heights = _land[name]
	var runs: Array = []
	for car in CARS:
		var spec: CarSpec = load("res://data/cars/%s.tres" % car)
		var r := _run_of(t, RacingLine.build(t, spec), spec, "holt", 2, 7)
		r.label = car
		runs.append(r)
	await _laps(t, runs, 2, 260.0)
	var season := "%s %s" % [name, "winter" if winter else "summer"]
	for r: Run in runs:
		if r.lap_times.size() < 2:
			check(false, "%s %s did not finish two laps" % [season, r.label])
			continue
		var lap := r.lap_times[1]
		var off := 100.0 * r.off / r.samples
		var medals := Records.medal_times(r.line)
		note("%s %s: predicted %.1f, driven %.1f (gold %.1f, silver %.1f, bronze %.1f), off road %.1f %%, rescues %d"
				% [season, r.label, r.line.lap_time, lap, medals[0], medals[1], medals[2], off, r.driver.recoveries])
		check(off < 2.5, "%s %s off road %.1f %%" % [season, r.label, off])
		check(absf(lap / r.line.lap_time - 1.0) < 0.15, "%s %s lap %.1f against %.1f" % [season, r.label, lap, r.line.lap_time])
		check(r.driver.recoveries == 0, "%s %s needed a rescue" % [season, r.label])
		# As for the first three cars: gold asks about what the best AI does, bronze leaves room. The turbo's AI laps
		# are up to 3.5 % over its gold, so that is as far as any of these may be.
		check(lap > medals[0] * 0.975, "%s %s gold is too easy: %.1f, AI %.1f" % [season, r.label, medals[0], lap])
		check(lap < medals[0] * 1.04, "%s %s gold is too hard: %.1f, AI %.1f" % [season, r.label, medals[0], lap])
		check(lap < medals[2] * 0.93, "%s %s bronze is too hard: %.1f, AI %.1f" % [season, r.label, medals[2], lap])
	await _free(runs)
