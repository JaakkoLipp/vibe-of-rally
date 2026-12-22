extends TestCase
## Sound is generated, so it is checked by numbers: seams, levels, pitch and spectrum.


func _spec() -> CarSpec:
	return load("res://data/cars/coupe.tres")


func _other_spec() -> CarSpec:
	var s: CarSpec = _spec().duplicate()
	s.id = &"test_six"
	s.cylinders = 6
	s.sound_growl = 0.95
	s.sound_pitch = 1.25
	return s


## Magnitude of one frequency (Goertzel).
func _tone(buf: PackedFloat32Array, hz: float) -> float:
	var turn := 2.0 * cos(TAU * hz / Synth.RATE)
	var a := 0.0
	var b := 0.0
	for x in buf:
		var s := x + turn * a - b
		b = a
		a = s
	return sqrt(maxf(0.0, a * a + b * b - turn * a * b)) * 2.0 / buf.size()


func _loops(spec: CarSpec) -> Array[AudioStreamWAV]:
	var all: Array[AudioStreamWAV] = []
	var set_ := Synth.engine_set(spec)
	all.append_array(set_["on"])
	all.append_array(set_["off"])
	return all


func test_generation_time() -> void:
	Synth.clear_cache()
	var start := Time.get_ticks_usec()
	Synth.engine_set(_spec())
	for n: StringName in [&"turbo", &"squeal", &"gravel", &"snow", &"wind", &"grind", &"starter", &"click",
			&"thump", &"beep_low", &"beep_high", &"tick", &"confirm", &"dump"]:
		Synth.sound(n)
	var ms := (Time.get_ticks_usec() - start) / 1000.0
	note("generating one car and all effects: %.0f ms" % ms)
	# Test files run side by side, so allow for a busy machine.
	check(ms < 1200.0, "generation took %.0f ms" % ms)
	check(Synth.engine_set(_spec())["on"][0] == Synth.engine_set(_spec())["on"][0], "streams are not cached")


func test_loops_are_clean() -> void:
	var streams := _loops(_spec())
	for n: StringName in [&"turbo", &"squeal", &"gravel", &"snow", &"wind", &"grind", &"starter"]:
		streams.append(Synth.sound(n))
	for i in streams.size():
		var s := streams[i]
		check(s.loop_mode == AudioStreamWAV.LOOP_FORWARD and s.loop_end == s.data.size() / 2, "loop %d points" % i)
		var x := Synth.samples(s)
		var steps := PackedFloat32Array()
		var mean := 0.0
		var top := 0.0
		for j in x.size():
			mean += x[j]
			top = maxf(top, absf(x[j]))
			if j > 0:
				steps.append(absf(x[j] - x[j - 1]))
		steps.sort()
		# A click would stand out above nearly every step the waveform itself makes.
		var usual := steps[int(steps.size() * 0.995)]
		var seam := absf(x[0] - x[x.size() - 1])
		check(seam <= usual, "loop %d seam %.3f, usual step %.3f" % [i, seam, usual])
		check(absf(mean / x.size()) < 0.002, "loop %d DC %.4f" % [i, mean / x.size()])
		check(top < 0.73, "loop %d peak %.3f" % [i, top])
		if i < 6:
			check(top > 0.55, "engine loop %d peak only %.3f" % [i, top])


func test_fundamental_and_pitch() -> void:
	var spec := _spec()
	var on: Array[AudioStreamWAV] = Synth.engine_set(spec)["on"]
	for band in 3:
		near(Synth.band_rpm(band), Synth.BANDS[band], 10.0, "band rpm")
		var x := Synth.samples(on[band])
		var firing := Synth.band_rpm(band) / 60.0 * spec.cylinders / 2.0
		var at := _tone(x, firing)
		var strongest := 0.0
		# Every line of the cycle below 1 kHz.
		for k in range(1, int(1000.0 / (Synth.band_rpm(band) / 120.0))):
			strongest = maxf(strongest, _tone(x, k * Synth.band_rpm(band) / 120.0))
		check(at > strongest * 0.5, "band %d firing line %.3f, strongest %.3f" % [band, at, strongest])
		check(at > 6.0 * _tone(x, firing * 1.13), "band %d has no clear line at %.1f Hz" % [band, firing])
		near(EngineMix.pitch(Synth.band_rpm(band), band), 1.0, 0.0001, "pitch at reference")
		near(EngineMix.pitch(3000.0, band), 3000.0 / Synth.band_rpm(band), 0.0001, "pitch at 3000")
	var rpm := spec.idle_rpm
	while rpm <= spec.redline:
		var power := 0.0
		for band in 3:
			var w := EngineMix.band_weight(rpm, band)
			power += w * w
			if w > 0.15:
				var p := EngineMix.pitch(rpm, band)
				check(p > 0.52 and p < 1.55, "band %d stretched to %.2f at %.0f" % [band, p, rpm])
		near(power, 1.0, 0.001, "band power at %.0f" % rpm)
		rpm += 100.0


## Mixes the engine at a steady rpm the way the loops play in step, and returns its level in dB.
func _level_at(loops: Dictionary, rpm: float, throttle: float) -> float:
	var spec := _spec()
	var sum := 0.0
	var count := 8000
	var data: Array = []
	var gains := PackedFloat32Array()
	var lengths := PackedInt32Array()
	for band in 3:
		var w := EngineMix.band_weight(rpm, band) * EngineMix.level(rpm, spec.redline)
		for state in 2:
			var g := w * (EngineMix.on_weight(throttle) if state == 0 else EngineMix.off_weight(throttle))
			if g > 0.001:
				data.append(Synth.samples(loops["on" if state == 0 else "off"][band]))
				gains.append(g)
				lengths.append(Synth.cycle_length(band))
	for i in count:
		var cycle := i * rpm / 120.0 / Synth.RATE
		var y := 0.0
		for v in data.size():
			var buf: PackedFloat32Array = data[v]
			y += buf[int(cycle * lengths[v]) % buf.size()] * gains[v]
		sum += y * y
	return 10.0 * log(sum / count) / log(10.0)


func test_loudness_along_sweep() -> void:
	var loops := Synth.engine_set(_spec())
	for throttle: float in [0.0, 0.5, 1.0]:
		var worst := 0.0
		var before := _level_at(loops, 1000.0, throttle)
		var rpm := 1100.0
		while rpm <= 7200.0:
			var now := _level_at(loops, rpm, throttle)
			worst = maxf(worst, absf(now - before))
			before = now
			rpm += 100.0
		note("throttle %.1f: biggest step %.2f dB per 100 rpm" % [throttle, worst])
		check(worst < 2.0, "loudness jumps %.2f dB at throttle %.1f" % [worst, throttle])


func test_cars_sound_different() -> void:
	var a := Synth.samples(Synth.engine_set(_spec())["on"][1])
	var b := Synth.samples(Synth.engine_set(_other_spec())["on"][1])
	var dot := 0.0
	var aa := 0.0
	var bb := 0.0
	var f := 30.0
	while f < 3000.0:
		var x := _tone(a, f)
		var y := _tone(b, f)
		dot += x * y
		aa += x * x
		bb += y * y
		f += Synth.band_rpm(1) / 120.0
	var alike := dot / sqrt(aa * bb)
	note("spectrum similarity of a four and a six: %.2f" % alike)
	check(alike < 0.7, "spectra too alike: %.2f" % alike)


func test_car_audio_drives_and_falls_silent() -> void:
	var lab := CarLab.new(self, "coupe", "gravel")
	# A turbo version, so the whistle and dump valve paths run too.
	var turbo: CarSpec = lab.car.spec.duplicate()
	turbo.off_boost = 0.6
	lab.car.spec = turbo
	lab.car.engine.spec = turbo
	var player := CarAudio.new()
	var rival := CarAudio.new()
	tree.root.add_child(player)
	tree.root.add_child(rival)
	player.setup(lab.car, null, true)
	rival.setup(lab.car, null, false)
	lab.car.input.gear_request = 1
	var most := 0
	var most_rival := 0
	for i in 200:
		lab.car.input.throttle = 1.0 if i < 150 else 0.0
		lab.auto_gear()
		await lab.tick()
		most = maxi(most, player.active_voices())
		most_rival = maxi(most_rival, rival.active_voices())
	await tree.process_frame
	check(most >= 3, "player car had only %d voices" % most)
	check(most_rival >= 1 and most_rival <= 3, "opponent used %d voices" % most_rival)

	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.current = true
	camera.global_position = lab.car.global_position + Vector3(200.0, 0.0, 0.0)
	await ticks(3)
	await tree.process_frame
	check(rival.active_voices() == 0, "distant opponent still has %d voices" % rival.active_voices())
	camera.free()

	# Stall it and leave it parked in gear with the clutch closed, so it does not restart.
	lab.car.input.auto_clutch = false
	lab.car.reset_to(Transform3D.IDENTITY)
	lab.car.input.throttle = 0.0
	lab.car.input.clutch = 0.0
	lab.car.input.brake = 1.0
	lab.car.gear = 1
	lab.car.input.gear_request = 1
	lab.car.engine.running = false
	lab.car.engine_omega = 0.0
	await ticks(180)
	await tree.process_frame
	check(not lab.car.engine.running, "car restarted by itself")
	check(player.active_voices() == 0, "parked car still has %d voices" % player.active_voices())
	check(rival.active_voices() == 0, "parked opponent still has %d voices" % rival.active_voices())

	# Cranking plays the starter.
	lab.car.input.clutch = 1.0
	await ticks(20)
	await tree.process_frame
	check(player.active_voices() > 0, "no starter sound")
	player.queue_free()
	rival.queue_free()
	lab.free_car()

	var ui := UiSounds.new()
	tree.root.add_child(ui)
	ui.beep(false)
	ui.beep(true)
	ui.tick()
	ui.confirm()
	ui.queue_free()
	await ticks(2)
