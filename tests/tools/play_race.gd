extends SceneTree
## Plays a whole race in the real game with an AI at the player's wheel, then reads the results screen.
## Prints where time goes. args: car season [track [skill of the player 0-2 [skill of the others]]]

func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.path = "user://play_%d.cfg" % OS.get_process_id()
	Settings.reset()
	Records.path = "user://play_records_%d.cfg" % OS.get_process_id()
	Settings.car_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.track_id = StringName(a[2]) if a.size() > 2 else &"loop"
	var skill := int(a[3]) if a.size() > 3 else 2
	Settings.level = int(a[4]) if a.size() > 4 else 1
	Settings.save_file()
	var game: Node = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	game.menu.chosen.emit(&"start", null)
	await process_frame
	var race: Race = game.world.race
	# Level 2 for the "player", so there is some overtaking from the back.
	var pilot := AiDriver.new()
	pilot.setup(game.world.cars[0], game.world.track, RacingLine.build(game.world.track, game.world.cars[0].spec), load("res://data/drivers/holt.tres"), skill, 5)
	game.world.player.keyboard.enabled = false
	var hits := [0]
	for car: Car in game.world.cars:
		car.contact_monitor = true
		car.max_contacts_reported = 4
		car.body_entered.connect(func(_b: Node) -> void: hits[0] += 1)
	var physics: PackedFloat32Array = []
	var frame: PackedFloat32Array = []
	var places := {}
	while race.state != Race.State.FINISHED and race.time < 900.0:
		await physics_frame
		game.world.player.keyboard.enabled = false
		if race.state != Race.State.GRID:
			pilot.update(1.0 / 120.0, game.world.cars)
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		frame.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		places[race.position_of(0)] = true
	physics.sort()
	frame.sort()
	print("%s %s on %s: finished after %.1f s, contacts %d, rescues %s, player places seen %s" % [a[0], a[1], Settings.track_id, race.time, hits[0], race.rescues, places.keys()])
	for r in race.results():
		print("  %d %s  total %.1f  best %.1f" % [r["position"], r["name"], r["total"], r["best"]])
	print("  physics ms: median %.2f  95%% %.2f  99.9%% %.2f | scripts per frame ms: median %.2f  95%% %.2f" % [
			physics[physics.size() / 2], physics[int(physics.size() * 0.95)], physics[int(physics.size() * 0.999)],
			frame[frame.size() / 2], frame[int(frame.size() * 0.95)]])
	print("  results panel: ", game.panel.visible, " ", game.panel._title.text)
	print("  table: ", game.panel._columns[1].text.replace("\n", ", "), " | ", game.panel._columns[2].text.replace("\n", ", "))
	for i in 240:
		await process_frame
	game._on_confirm()
	for i in 600:
		await process_frame
		if not game._busy and game.menu.is_open:
			break
	print("  back in the menu: ", game.menu.is_open)
	quit()
