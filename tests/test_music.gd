extends TestCase
## The tunes are rendered offline, so the files are checked by numbers, and the player by its voices.

const FILES := {&"menu": [60.0, 90.0, true], &"podium": [12.0, 20.0, false]}


## The 16 bit samples of the source file, before compression.
func _wav(name: String) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes("res://data/audio/%s.wav" % name)
	var out := PackedFloat32Array()
	out.resize((bytes.size() - 44) / 2)
	for i in out.size():
		out[i] = bytes.decode_s16(44 + i * 2) / 32767.0
	return out


func test_files() -> void:
	var total := 0
	for name: StringName in FILES:
		var stream: AudioStreamWAV = load(Music.TUNES[name])
		check(stream != null, "%s does not load" % name)
		var want: Array = FILES[name]
		var seconds := stream.get_length()
		check(seconds >= want[0] - 0.01 and seconds <= want[1], "%s is %.1f s long" % [name, seconds])
		check(stream.format == AudioStreamWAV.FORMAT_QOA, "%s is not compressed" % name)
		check(stream.mix_rate == 22050 or stream.mix_rate == 32000, "%s rate %d" % [name, stream.mix_rate])
		if want[2]:
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "%s does not loop" % name)
			check(stream.loop_begin == 0, "%s loop begins at %d" % [name, stream.loop_begin])
			near(stream.loop_end, seconds * stream.mix_rate, 1.0, "%s loop end" % name)
		else:
			check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s loops" % name)
		# The exported tests have no source files to look at.
		if not FileAccess.file_exists("res://data/audio/%s.wav" % name):
			continue
		var x := _wav(name)
		total += x.size() * 2
		var top := 0.0
		var sum := 0.0
		var steps := PackedFloat32Array()
		steps.resize(x.size() - 1)
		for i in x.size():
			top = maxf(top, absf(x[i]))
			sum += x[i] * x[i]
			if i > 0:
				steps[i - 1] = absf(x[i] - x[i - 1])
		var rms := 10.0 * log(sum / x.size()) / log(10.0)
		note("%s: %.1f s, peak %.1f dBFS, rms %.1f dBFS" % [name, seconds, linear_to_db(top), rms])
		check(top < 0.71, "%s peaks at %.3f" % [name, top])
		check(rms > -22.0 and rms < -18.0, "%s level %.1f dBFS" % [name, rms])
		steps.sort()
		var usual := steps[int(steps.size() * 0.995)]
		if want[2]:
			var seam := absf(x[0] - x[x.size() - 1])
			check(seam <= usual, "%s seam %.4f, usual step %.4f" % [name, seam, usual])
		else:
			check(absf(x[0]) < 0.01 and absf(x[x.size() - 1]) < 0.01, "%s does not start and end at rest" % name)
	check(total < 3_600_000, "music takes %d bytes" % total)


func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await tree.process_frame
		left -= tree.root.get_process_delta_time()


func test_cross_fade() -> void:
	var music := Music.new()
	tree.root.add_child(music)
	music.play(&"menu")
	check(music.active_voices() == 1 and music.current() == &"menu", "menu did not start")
	await _wait(1.0)
	var first: AudioStreamPlayer = music.get_child(music._front)
	near(first.volume_db, 0.0, 0.1, "full volume")
	var before := first.get_playback_position()
	music.play(&"menu")
	check(music.active_voices() == 1 and first.get_playback_position() >= before, "same tune restarted")

	music.play(&"podium")
	await _wait(0.4)
	check(music.active_voices() == 2, "no overlap in the middle of the cross-fade")
	await _wait(0.6)
	check(music.active_voices() == 1, "%d voices after the cross-fade" % music.active_voices())
	check(music.current() == &"podium", "podium is not current")

	# There and back inside one fade keeps both voices, and one of them wins.
	music.play(&"menu")
	await _wait(0.2)
	music.play(&"podium")
	await _wait(1.0)
	check(music.active_voices() == 1 and music.current() == &"podium", "quick change back went wrong")

	music.volume = 0.5
	var voice: AudioStreamPlayer = music.get_child(music._front)
	near(voice.volume_db, linear_to_db(0.5), 0.1, "half volume")
	music.volume = 3.0
	check(music.volume == 1.0, "volume is not clamped")

	tree.paused = true
	music.stop(0.3)
	await _wait(0.6)
	check(music.active_voices() == 0 and music.current() == &"", "did not stop while paused")
	music.play(&"menu")
	check(music.active_voices() == 1, "did not start while paused")
	tree.paused = false
	music.stop(0.0)
	check(music.active_voices() == 0, "stop(0) is not immediate")

	var early := Music.new()
	early.play(&"menu")
	tree.root.add_child(early)
	check(early.active_voices() == 1, "play before entering the tree is lost")
	early.free()
	music.free()
	# Give the audio thread real time to let go of the stopped voices.
	OS.delay_msec(200)
	await ticks(3)
