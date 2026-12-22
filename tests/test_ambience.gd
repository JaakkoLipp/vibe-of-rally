extends TestCase
## Ambience: the files, where the sources stand, and how many voices ever sound.

const LOOPS := ["wind", "birds_a", "birds_b", "sea", "crowd"]


func test_files() -> void:
	for name: String in LOOPS + ["cheer"]:
		var stream: AudioStreamWAV = load("res://data/audio/%s.wav" % name)
		check(stream != null, "%s does not load" % name)
		if name == "cheer":
			check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "cheer loops")
		else:
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s does not loop" % name)
			near(stream.loop_end, stream.get_length() * stream.mix_rate, 1.0, "%s loop end" % name)
		var path := "res://data/audio/%s.wav" % name
		if not FileAccess.file_exists(path):
			continue
		var bytes := FileAccess.get_file_as_bytes(path)
		var top := 0.0
		var sum := 0.0
		var steps := PackedFloat32Array()
		var count := (bytes.size() - 44) / 2
		var first := bytes.decode_s16(44) / 32767.0
		var last := first
		for i in count:
			var x := bytes.decode_s16(44 + i * 2) / 32767.0
			top = maxf(top, absf(x))
			sum += x * x
			steps.append(absf(x - last))
			last = x
		var rms := 10.0 * log(sum / count) / log(10.0)
		note("%s: peak %.1f dBFS, rms %.1f dBFS" % [name, linear_to_db(top), rms])
		check(top < 0.71, "%s peaks at %.3f" % [name, top])
		check(rms > -30.0 and rms < -18.0, "%s level %.1f dBFS" % [name, rms])
		steps.sort()
		if name != "cheer":
			check(absf(first - last) <= steps[int(steps.size() * 0.995)], "%s clicks at the seam" % name)


func _frames(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await tree.process_frame
		left -= tree.root.get_process_delta_time()


func _count(ambience: Ambience, kind: StringName) -> int:
	return ambience.spots.filter(func(s: Ambience.Spot) -> bool: return s.kind == kind).size()


func test_places_and_voice_limit() -> void:
	var track := Track.build(load("res://data/tracks/loop.tres"), false)
	var ambience := Ambience.new()
	tree.root.add_child(ambience)
	var start := Time.get_ticks_usec()
	ambience.setup(track, false)
	var ms := (Time.get_ticks_usec() - start) / 1000.0
	note("setup %.0f ms, %d birds, %d crowds" % [ms, _count(ambience, &"birds"), _count(ambience, &"crowd")])
	check(ms < 800.0, "setup took %.0f ms" % ms)
	check(_count(ambience, &"birds") > 0 and _count(ambience, &"crowd") > 1, "sources missing")
	for spot in ambience.spots:
		var p := spot.voice.position
		var where := track.locate(p)
		check(absf(where.y) > track.half_width[int(where.z)], "a %s source stands on the road" % spot.kind)

	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.current = true
	var most := 0
	var crowd_at_start := false
	for i in 24:
		camera.global_position = track.point(i * track.length / 24.0, 0.0) + Vector3.UP
		ambience.cheer(1.0)
		await _frames(0.3)
		most = maxi(most, ambience.active_voices())
		if i == 0:
			crowd_at_start = ambience.spots.any(func(s: Ambience.Spot) -> bool:
				return s.kind == &"crowd" and s.voice.playing)
	note("most voices on a lap: %d" % most)
	check(most >= 3 and most <= Ambience.MAX_VOICES, "%d voices" % most)
	check(crowd_at_start, "no crowd at the start line")

	# Far from everything only the wind is left, once the cheer is over.
	camera.global_position = Vector3(0.0, 2000.0, 0.0)
	await _frames(Ambience.CHEER_SECONDS + 0.5)
	check(ambience.active_voices() == 1, "%d voices far away" % ambience.active_voices())

	# Even with every source in one place the limit holds.
	for spot in ambience.spots:
		spot.voice.position = Vector3.ZERO
	camera.global_position = Vector3.UP
	ambience.cheer(1.0)
	await _frames(0.5)
	check(ambience.active_voices() == Ambience.MAX_VOICES, "%d voices in a heap" % ambience.active_voices())

	ambience.setup(track, true)
	check(_count(ambience, &"birds") == 0, "birds in winter")
	check(_count(ambience, &"sea") == 0, "sea without a coast")
	var sea := Ambience.sea_spots(track)
	check(sea.size() > 0 and sea.size() <= 4, "%d sea places" % sea.size())

	ambience.free()
	camera.free()
	await ticks(2)


func test_cheer_ends_and_free_is_quiet() -> void:
	var ambience := Ambience.new()
	tree.root.add_child(ambience)
	ambience.cheer(1.0)
	check(ambience.active_voices() == 0, "cheer before setup")
	ambience.setup(null, true)
	check(_count(ambience, &"birds") == 0 and ambience.active_voices() == 1, "winter is not just wind")
	ambience.cheer(0.0)
	check(ambience.active_voices() == 1, "a cheer of nothing sounded")
	ambience.cheer(1.0)
	check(ambience.active_voices() == 2, "no cheer")
	var cheer: AudioStreamPlayer = ambience.get_child(1)
	var loud := cheer.volume_db
	ambience.cheer(0.2)
	check(cheer.volume_db == loud, "a small cheer cut off a big one")
	await _frames(Ambience.CHEER_SECONDS + 0.5)
	check(ambience.active_voices() == 1, "cheer did not end")
	ambience.setup(null, false)
	check(_count(ambience, &"birds") == 4, "no birds on the test pad")
	var voices := ambience.get_children()
	ambience.free()
	check(voices.all(func(v: Variant) -> bool: return not is_instance_valid(v)), "voices survive free")
	# Give the audio thread real time to let go of the stopped voices.
	OS.delay_msec(200)
	await ticks(3)
