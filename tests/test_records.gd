extends TestCase

const PATH := "user://test_records/records.cfg"


func _fresh() -> void:
	DirAccess.make_dir_recursive_absolute("user://test_records")
	for f in DirAccess.get_files_at("user://test_records"):
		DirAccess.remove_absolute("user://test_records/" + f)
	Records.path = PATH


func _write(text: PackedByteArray) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_buffer(text)
	f.close()
	Records.path = PATH


func test_laps_kept_apart_and_saved_at_once() -> void:
	_fresh()
	check(Records.best_lap(&"loop", false, &"coupe") == 0.0, "no file, no time")
	check(Records.submit_lap(&"loop", false, &"coupe", 90.0), "first lap is a best")
	check(not Records.submit_lap(&"loop", false, &"coupe", 91.0), "slower is not")
	check(not Records.submit_lap(&"loop", false, &"coupe", 90.0), "equal is not")
	check(Records.submit_lap(&"loop", false, &"coupe", 88.123456), "faster is")
	# Read from the file again.
	Records.path = PATH
	near(Records.best_lap(&"loop", false, &"coupe"), 88.123456, 1e-6, "kept")
	check(Records.best_lap(&"loop", true, &"coupe") == 0.0, "winter apart")
	check(Records.best_lap(&"coast", false, &"coupe") == 0.0, "track apart")
	check(Records.best_lap(&"loop", false, &"hatch") == 0.0, "car apart")
	check(not FileAccess.file_exists(PATH + ".tmp"), "no temporary file left")


func test_impossible_values_ignored() -> void:
	_fresh()
	for t: float in [NAN, INF, -INF, -1.0, 0.0, 19.99, 3600.1]:
		check(not Records.submit_lap(&"loop", false, &"coupe", t), "lap %s refused" % t)
	check(Records.best_lap(&"loop", false, &"coupe") == 0.0, "nothing stored")
	for p: int in [0, -1, 100]:
		check(not Records.submit_place(&"loop", false, 1, p), "place %d refused" % p)
	check(not Records.submit_place(&"loop", false, 3, 1), "no such level")


func test_places_and_trophies() -> void:
	_fresh()
	check(Records.best_place(&"loop", false, 1) == 0, "none yet")
	check(Records.submit_place(&"loop", false, 1, 4), "first")
	check(not Records.submit_place(&"loop", false, 1, 5), "worse")
	check(Records.submit_place(&"loop", false, 1, 2), "better")
	check(Records.best_place(&"loop", false, 2) == 0, "level apart")
	Records.add_trophy(1)
	Records.add_trophy(3)
	Records.add_trophy(4)
	Records.path = PATH
	check(Records.best_place(&"loop", false, 1) == 2, "kept")
	check(Records.trophies() == 2, "podiums only, got %d" % Records.trophies())


func test_bad_files() -> void:
	_fresh()
	Records.submit_lap(&"loop", false, &"coupe", 90.0)
	var good := FileAccess.get_file_as_bytes(PATH)
	var bad: Array[PackedByteArray] = [PackedByteArray(), good.slice(0, good.size() / 2),
			"[1, 2, 3]".to_utf8_buffer(), "{{{{".to_utf8_buffer(), PackedByteArray([0, 255, 0, 254, 1]),
			"[x]\na=Object(Node,\"name\":\"x\")".to_utf8_buffer(), "[".repeat(5000).to_utf8_buffer(),
			("{\"a\":\"%s\"}" % "x".repeat(100000)).to_utf8_buffer()]
	for text in bad:
		_write(text)
		check(Records.best_lap(&"loop", false, &"coupe") == 0.0, "nothing from a bad file")
		check(Records.trophies() == 0, "no trophies from a bad file")
		check(Records.submit_lap(&"loop", false, &"coupe", 95.0), "can still save over it")
		Records.path = PATH
		near(Records.best_lap(&"loop", false, &"coupe"), 95.0, 1e-6, "saved over")
	_write('{"lap/loop/0/coupe": "fast", "place/loop/0/1": -3, "trophies": 1e400}'.to_utf8_buffer())
	check(Records.best_lap(&"loop", false, &"coupe") == 0.0, "a string is no time")
	check(Records.best_place(&"loop", false, 1) == 0, "a negative place")
	check(Records.trophies() == 0, "endless trophies")
	_write('{"lap/loop/0/coupe": 3.0}'.to_utf8_buffer())
	check(Records.best_lap(&"loop", false, &"coupe") == 0.0, "an impossible time in the file")
	check(Records.submit_lap(&"loop", false, &"coupe", 99.0), "and it does not block a real one")


## A write that dies half way leaves the temporary file, never a damaged record.
func test_stale_temporary_file() -> void:
	_fresh()
	Records.submit_lap(&"loop", false, &"coupe", 90.0)
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	f.store_string('{"lap/lo')
	f.close()
	Records.path = PATH
	near(Records.best_lap(&"loop", false, &"coupe"), 90.0, 1e-6, "old one stands")
	check(Records.submit_lap(&"loop", false, &"coupe", 80.0), "saves over the leftover")
	Records.path = PATH
	near(Records.best_lap(&"loop", false, &"coupe"), 80.0, 1e-6, "new one")


func test_medals() -> void:
	var times := PackedFloat32Array([83.4, 88.1, 96.7])
	check(Records.medal_for(83.4, times) == Records.Medal.GOLD, "equal to gold is gold")
	check(Records.medal_for(83.41, times) == Records.Medal.SILVER, "just over")
	check(Records.medal_for(96.7, times) == Records.Medal.BRONZE, "equal to bronze")
	check(Records.medal_for(96.8, times) == Records.Medal.NONE, "too slow")
	for t: float in [0.0, -5.0, NAN, INF]:
		check(Records.medal_for(t, times) == Records.Medal.NONE, "no medal for %s" % t)
	check(Records.medal_for(50.0, PackedFloat32Array()) == Records.Medal.NONE, "no times")


func test_medal_times_from_the_line() -> void:
	for winter: bool in [false, true]:
		var track := Track.build(load("res://data/tracks/loop.tres"), winter)
		for car: String in ["coupe", "hatch", "turbo"]:
			var line := RacingLine.build(track, load("res://data/cars/%s.tres" % car))
			var sum := 0.0
			for i in track.count:
				var gap := track.point(i * track.step, line.offset[i]).distance_to(
						track.point((i + 1) * track.step, line.offset[(i + 1) % track.count]))
				sum += 2.0 * gap / (line.speed[i] + line.speed[(i + 1) % track.count])
			near(line.lap_time, sum, sum * 0.02, "%s: predicted lap is the sum of the segments" % car)
			var t := Records.medal_times(line)
			var drive: float = {"coupe": 0.0, "hatch": -0.018, "turbo": 0.024}[car]
			check(t.size() == 3 and t[0] < t[1] and t[1] < t[2], "%s ordered" % car)
			near(t[0] / line.lap_time - drive, 1.05, 0.002, "gold")
			near(t[1] / line.lap_time - drive, 1.085, 0.002, "silver")
			near(t[2] / line.lap_time - drive, 1.22, 0.002, "bronze")
			near(t[0] * 10.0, roundf(t[0] * 10.0), 0.001, "tenths")
			note("%s %s: predicted %.2f, gold %.1f, silver %.1f, bronze %.1f"
					% ["winter" if winter else "summer", car, line.lap_time, t[0], t[1], t[2]])
