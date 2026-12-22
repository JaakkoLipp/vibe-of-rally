extends SceneTree
## Real CPU time per frame in a six-car race (one physics tick and one frame of scripts). Run it alone, with
## --headless --fixed-fps 120. args: car season [track [rounds]]
## First each new part is timed by itself (calls on the living nodes, best of `rounds`), then whole frames are
## timed with parts switched off one after another to see what is left.

const FRAMES := 600
var game: Node
var world: GameWorld


func _initialize() -> void:
	_go.call_deferred()


func _measure(what: String) -> void:
	var times: PackedFloat32Array = []
	for i in 10:
		await process_frame
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print("%-34s median %.2f ms  95%% %.2f  99%% %.2f  worst %.2f" % [what, times[FRAMES / 2], times[int(FRAMES * 0.95)], times[int(FRAMES * 0.99)], times[-1]])


func _all(type: Variant) -> Array[Node]:
	var out: Array[Node] = []
	for n: Node in game.find_children("*", "", true, false):
		if is_instance_of(n, type):
			out.append(n)
	return out


func _off(type: Variant) -> void:
	for n in _all(type):
		n.set_process(false)
		n.set_physics_process(false)


## Microseconds one call of `part` takes, best mean of several runs.
func _cost(what: String, rounds: int, part: Callable) -> void:
	var best := INF
	for r in rounds:
		var start := Time.get_ticks_usec()
		for i in 200:
			part.call()
		best = minf(best, (Time.get_ticks_usec() - start) / 200.0)
		await process_frame
	print("part %-29s %7.1f us" % [what, best])


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var rounds := int(a[3]) if a.size() > 3 else 5
	Settings.path = "user://bench_%d.cfg" % OS.get_process_id()
	Records.path = "user://bench_%d_records.cfg" % OS.get_process_id()
	Settings.reset()
	Settings.car_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.track_id = StringName(a[2]) if a.size() > 2 else &"loop"
	Settings.school_done = true
	Settings.auto_gears = true
	Settings.save_file()
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	world = game.world
	game.menu.chosen.emit(&"start", null)
	while game._busy or world.race.state == Race.State.GRID:
		await process_frame
	# The player's car has a driver too, or it would stand on the grid and throw nothing.
	var files := Array(ResourceLoader.list_directory(GameWorld.DRIVERS)).filter(
			func(f: String) -> bool: return f.ends_with(".tres"))
	var own := AiDriver.new()
	own.setup(world.cars[0], world.track, world.line, load("%s/%s" % [GameWorld.DRIVERS, files[0]]), 1, 1)
	world.race.drivers[0] = own
	world.player.keyboard.enabled = false
	while world.race.time < 4.0:
		await physics_frame
	# A ghost as in a time trial, made from what another car does for a few seconds.
	var recorder := GhostRecorder.new()
	recorder.start()
	for i in 480:
		await physics_frame
		recorder.sample(world.cars[1], 1.0 / 120.0)
	var ghost := GhostCar.new()
	world._live.add_child(ghost)
	ghost.setup(world.cars[0].spec)
	ghost.play(recorder.finish(4.0))
	print("=== %s %s %s" % [Settings.track_id, "winter" if Settings.winter else "summer", a[0]])
	await _measure("everything")

	var marks: TireMarks = _all(TireMarks)[0]
	var sprays := _all(WheelSpray)
	var audios := _all(CarAudio)
	var bodies := _all(CarBody)
	var ambience := world.ambience
	var dt := 1.0 / 120.0
	await _cost("tire marks (tick)", rounds, func() -> void: marks._physics_process(dt))
	await _cost("wheel spray, 6 cars", rounds, func() -> void:
		for n: WheelSpray in sprays:
			n._process(dt))
	await _cost("pace sign", rounds, func() -> void:
		world.sign.update(world.notes.ahead(fposmod(world.race.timers[0].progress, world.track.length)), world.cars[0].speed))
	await _cost("race feed (tick)", rounds, func() -> void: world.feed._physics_process(dt))
	await _cost("ghost move", rounds, func() -> void: ghost.move_to(2.0))
	await _cost("ambience", rounds, func() -> void: ambience._process(dt))
	await _cost("music", rounds, func() -> void: game.music._process(dt))
	await _cost("automatic gears (tick)", rounds, func() -> void: world.player.auto_shift.update(dt))
	await _cost("car audio, 6 cars", rounds, func() -> void:
		for n: CarAudio in audios:
			n._process(dt))
	await _cost("car bodies, 6 (frame + tick)", rounds, func() -> void:
		for n: CarBody in bodies:
			n._physics_process(dt)
			n._process(dt))

	for step: Array in [["- tire marks", [TireMarks]], ["- spray", [WheelSpray]], ["- pace sign and feed", [RaceFeed]],
			["- ghost, ambience, music", [Ambience, Music]], ["- audio scripts", [CarAudio]], ["- car bodies", [CarBody]],
			["- cockpit", [Cockpit]], ["- player, main, auto gears", [Player, FlatView]],
			["- race control and AI", [Race]], ["- car simulation (engine only left)", [Car]]]:
		for type: Variant in step[1]:
			_off(type)
		if step[0] == "- pace sign and feed":
			world.sign = null
		elif step[0] == "- ghost, ambience, music":
			ghost.stop()
		elif step[0] == "- player, main, auto gears":
			game.set_process(false)
		elif step[0] == "- car simulation (engine only left)":
			for car: Car in world.cars:
				car.freeze = true
		await _measure(step[0])
	game.queue_free()
	# The mixer lets go of stopped sounds in its own time; quitting first would report them as leaked.
	for i in 5:
		OS.delay_msec(40)
		await process_frame
	quit()
