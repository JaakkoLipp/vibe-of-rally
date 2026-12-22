extends GameLab
## The race in the whole game without a headset: menu, countdown, pause, results and back.


func test_race_from_menu_to_racing() -> void:
	await _open()
	check(game.menu.is_open and tree.paused, "starts in the main menu, paused")
	check(world.cars.size() == 6, "six cars on the grid")
	check(world.race.position_of(0) == 6, "the player starts sixth, not %d" % world.race.position_of(0))
	# The skill chosen in the menu must reach the drivers.
	Settings.level = 2
	Settings.readout = true
	_choose(&"start")
	await _until(func() -> bool: return not game._busy and world.race.state == Race.State.COUNTDOWN, 20.0)
	check(world.race.drivers[1].level == 2, "opponents drive at the chosen skill")
	game.menu.chosen.emit(&"readout", true)
	check(game.readout.is_processing(), "the readout still runs after a rebuild")
	# Pausing during the countdown shows the menu alone.
	await _until(func() -> bool: return game.panel.visible, 5.0)
	game._on_menu_button()
	check(not game.panel.visible, "no countdown text over the menu")
	_choose(&"resume")
	await _to_green()
	check(world.race.state == Race.State.RACING, "the lights go green")
	check(world.player.driving, "the player has the controls")
	await ticks(120 * 6)
	for i in range(1, 6):
		check(world.cars[i].speed > 3.0, "opponent %d is moving (%.1f m/s)" % [i, world.cars[i].speed])
	# Pause freezes the cars, resume lets them go on.
	game._on_menu_button()
	var before: Vector3 = world.cars[1].global_position
	await ticks(30)
	check(tree.paused and game.menu.is_open, "Menu pauses")
	near(world.cars[1].global_position.distance_to(before), 0.0, 0.001, "cars stand still while paused")
	_choose(&"resume")
	await ticks(30)
	check(not tree.paused and not game.menu.is_open, "Resume goes on")
	_choose(&"back_on_road")
	await ticks(60)
	check(world.cars[0].global_basis.y.y > 0.9, "back on the road, on four wheels")
	# A straight after the finish is the handbrake, not "continue".
	game._on_over()
	game._on_confirm()
	await ticks(5)
	check(not game._busy and game.panel.visible, "the results stay up")
	check(Records.best_place(&"loop", false, 2) > 0, "the finish is recorded")
	await _go_on()
	check(game.menu.is_open and tree.paused and world.race.state == Race.State.GRID, "back in the menu with a fresh grid")
	await _close()


func test_restart() -> void:
	await _open()
	await _start(Settings.Mode.RACE)
	await _to_green()
	_choose(&"restart")
	await _until(func() -> bool: return not game._busy and world.race.state == Race.State.COUNTDOWN, 20.0)
	check(world.race.state == Race.State.COUNTDOWN and not tree.paused, "restart counts down again")
	await _close()


func test_wrong_way_beats_other_messages() -> void:
	await _open()
	await _start(Settings.Mode.RACE)
	await _to_green()
	game._on_wrong_way(true)
	game._on_place(4, 5)
	check(game.panel._title.text == "WRONG WAY", "stays up, not %s" % game.panel._title.text)
	game._on_wrong_way(false)
	check(not game.panel.visible, "and goes when the car is turned round")
	game._on_place(4, 5)
	check(game.panel._title.text == "P4", "then places show again")
	await _close()
