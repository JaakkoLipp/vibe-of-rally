extends SceneTree
## Looks for one-off stalls. Run it with real rendering to count the pipelines compiled while the race runs
## (SHOT_SIZE=320x320 SHOT_FRAMES=100000 tests/tools/shot.sh tests/tools/bench_spikes.gd track season), or
## headless to time what is made on first use (godot --headless -s ... -- cost).

const KINDS := {"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
		"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		"surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		"specialization": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION}

var game: Node
var world: GameWorld
var _seen := {}


func _initialize() -> void:
	_go.call_deferred()


func _ms(what: String, part: Callable) -> void:
	var start := Time.get_ticks_usec()
	part.call()
	print("%-40s %7.2f ms" % [what, (Time.get_ticks_usec() - start) / 1000.0])


## Frames drawn, and what the pipeline counters did meanwhile.
func _frames(what: String, count: int) -> void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw
	var line := ""
	for k: String in KINDS:
		var n := RenderingServer.get_rendering_info(KINDS[k])
		if n != _seen.get(k, 0):
			line += " %s +%d" % [k, n - _seen.get(k, 0)]
		_seen[k] = n
	var marks := _find(TireMarks)
	var sprays := _find(WheelSpray)
	print("%-28s%s%s" % [what, line if line != "" else " -", "" if marks == null else
			"   (marks %d, spray %d)" % [marks.laid, sprays.thrown]])


func _find(type: Variant) -> Node:
	for n: Node in game.find_children("*", "", true, false):
		if is_instance_of(n, type):
			return n
	return null


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	if a[0] == "cost":
		_costs()
		quit()
		return
	Settings.path = "user://spikes_%d.cfg" % OS.get_process_id()
	Records.path = "user://spikes_%d_records.cfg" % OS.get_process_id()
	Settings.reset()
	Settings.track_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.school_done = true
	Settings.auto_gears = true
	Settings.save_file()
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	world = game.world
	await _frames("menu (loading)", 4)
	game.menu.chosen.emit(&"start", null)
	await _frames("countdown begins", 3)
	var files := Array(ResourceLoader.list_directory(GameWorld.DRIVERS)).filter(
			func(f: String) -> bool: return f.ends_with(".tres"))
	var own := AiDriver.new()
	own.setup(world.cars[0], world.track, world.line, load("%s/%s" % [GameWorld.DRIVERS, files[0]]), 1, 1)
	world.race.drivers[0] = own
	world.player.keyboard.enabled = false
	while world.race.state != Race.State.RACING:
		await _frames("countdown", 4)
	for i in 8:
		await _frames("racing %d" % i, 6)
	# Forced, so that they happen whatever the race did so far.
	game._say("P3", "1:02.345", 1.0)
	await _frames("message", 3)
	var recorder := GhostRecorder.new()
	recorder.start()
	for i in 60:
		await physics_frame
		recorder.sample(world.cars[1], 1.0 / 120.0)
	var ghost := GhostCar.new()
	world._live.add_child(ghost)
	ghost.setup(world.cars[0].spec)
	await _frames("ghost made (time trial: loading)", 2)
	ghost.play(recorder.finish(0.5))
	var seat := world.cars[0].global_transform
	ghost.global_transform = seat.translated(-seat.basis.z * 15.0)
	await _frames("ghost on the road", 3)
	game._celebrate(1.0)
	await _frames("confetti, podium music", 4)
	game._open_pause()
	await _frames("pause menu", 4)
	quit()


## What costs on first use if nobody made it before.
func _costs() -> void:
	Synth.clear_cache()
	var spec: CarSpec = load("res://data/cars/coupe.tres")
	_ms("engine loops, one car type", func() -> void: Synth.engine_set(spec))
	for name: StringName in [&"turbo", &"squeal", &"gravel", &"snow", &"wind", &"grind", &"starter", &"click",
			&"thump", &"beep_low", &"beep_high", &"tick", &"confirm", &"dump"]:
		_ms("sound " + name, func() -> void: Synth.sound(name))
	for name in ["menu", "podium", "cheer", "wind", "crowd", "sea", "birds_a"]:
		_ms("load %s.wav" % name, func() -> void:
			ResourceLoader.load("res://data/audio/%s.wav" % name, "", ResourceLoader.CACHE_MODE_IGNORE))
	_ms("confetti, made", func() -> void: Confetti.new().free())
	_ms("pace sign, first", func() -> void: PaceSign.new().free())
	_ms("ghost car, made", func() -> void:
		var g := GhostCar.new()
		g.setup(spec)
		g.free())
