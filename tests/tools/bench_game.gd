extends SceneTree
## Real CPU time per frame in a six-car race (one physics tick and one frame of scripts), with parts switched
## off one after another to see what each costs. Run it alone. args: car season

const FRAMES := 900
var game: Node


func _initialize() -> void:
	_go.call_deferred()


func _measure(what: String) -> float:
	var times: PackedFloat32Array = []
	for i in 20:
		await process_frame
	var last := Time.get_ticks_usec()
	for i in FRAMES:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	print("%-34s median %.2f ms  95%% %.2f  99%% %.2f  worst %.2f" % [what, times[FRAMES / 2], times[int(FRAMES * 0.95)], times[int(FRAMES * 0.99)], times[-1]])
	return times[FRAMES / 2]


func _off(type: Variant) -> void:
	for n: Node in game.find_children("*", "", true, false):
		if is_instance_of(n, type):
			n.set_process(false)
			n.set_physics_process(false)


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.path = "user://bench_%d.cfg" % OS.get_process_id()
	Settings.reset()
	Settings.car_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.save_file()
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	game.menu.chosen.emit(&"start", null)
	while game.world.race.time < 12.0:
		await physics_frame
	await _measure("everything")
	_off(CarAudio)
	await _measure("- audio scripts")
	_off(WheelSpray)
	await _measure("- spray")
	_off(CarBody)
	await _measure("- car bodies")
	_off(Cockpit)
	await _measure("- cockpit")
	_off(Player)
	_off(FlatView)
	game.set_process(false)
	await _measure("- player and main")
	_off(Race)
	await _measure("- race control and AI")
	_off(Car)
	for car: Car in game.world.cars:
		car.freeze = true
	await _measure("- car simulation (engine only left)")
	quit()
