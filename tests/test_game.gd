extends TestCase
## The whole game without a headset: menu, race, pause, restart, test pad, both seasons.

var game: Node


func test_race_from_menu_to_racing() -> void:
	await _open(Settings.Mode.RACE)
	check(game.menu.is_open and tree.paused, "starts in the main menu, paused")
	check(game.cars.size() == 6, "six cars on the grid")
	check(game.race.position_of(0) == 6, "the player starts sixth, not %d" % game.race.position_of(0))
	# The skill chosen in the menu must reach the drivers.
	Settings.level = 2
	Settings.readout = true
	game.menu.chosen.emit(&"start", null)
	await _until(func() -> bool: return not game._busy and game.race.state == Race.State.COUNTDOWN, 20.0)
	check(game.race.drivers[1].level == 2, "opponents drive at the chosen skill")
	game.menu.chosen.emit(&"readout", true)
	check(game.readout.is_processing(), "the readout still runs after a rebuild")
	# Pausing during the countdown shows the menu alone.
	await _until(func() -> bool: return game.panel.visible, 5.0)
	game._on_menu_button()
	check(not game.panel.visible, "no countdown text over the menu")
	game.menu.chosen.emit(&"resume", null)
	await _until(func() -> bool: return game.race.state == Race.State.RACING, 12.0)
	check(game.race.state == Race.State.RACING, "the lights go green")
	check(game.player.driving, "the player has the controls")
	await ticks(120 * 6)
	for i in range(1, 6):
		check(game.cars[i].speed > 3.0, "opponent %d is moving (%.1f m/s)" % [i, game.cars[i].speed])
	# Pause freezes the cars, resume lets them go on.
	game._on_menu_button()
	var before: Vector3 = game.cars[1].global_position
	await ticks(30)
	check(tree.paused and game.menu.is_open, "Menu pauses")
	near(game.cars[1].global_position.distance_to(before), 0.0, 0.001, "cars stand still while paused")
	game.menu.chosen.emit(&"resume", null)
	await ticks(30)
	check(not tree.paused and not game.menu.is_open, "Resume goes on")
	game.menu.chosen.emit(&"back_on_road", null)
	await ticks(60)
	check(game.cars[0].global_basis.y.y > 0.9, "back on the road, on four wheels")
	# A straight after the finish is the handbrake, not "continue".
	game._on_over()
	game._on_confirm()
	await ticks(5)
	check(not game._busy and game.panel.visible, "the results stay up")
	game._racing = true
	game.panel.hide_text()
	game.menu.chosen.emit(&"main_menu", null)
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
	check(tree.paused and game.race.state == Race.State.GRID, "back in the menu with a fresh grid")
	await _close()


func test_restart_and_time_trial() -> void:
	await _open(Settings.Mode.TIME_TRIAL)
	check(game.cars.size() == 1, "alone on the track")
	game.menu.chosen.emit(&"start", null)
	await _until(func() -> bool: return game.race.state == Race.State.RACING, 12.0)
	game.menu.chosen.emit(&"restart", null)
	await _until(func() -> bool: return not game._busy and game.race.state == Race.State.COUNTDOWN, 20.0)
	check(game.race.state == Race.State.COUNTDOWN and not tree.paused, "restart counts down again")
	await _close()


func test_pad_and_every_car() -> void:
	await _open(Settings.Mode.TEST_PAD)
	check(game.race == null and game.cars.size() == 1, "the pad has no race")
	for id: StringName in [&"hatch", &"turbo"]:
		Settings.car_id = id
		Settings.winter = not Settings.winter
		game.menu.open(GameMenu.Kind.MAIN)
		game.menu.chosen.emit(&"start", null)
		await _until(func() -> bool: return not game._busy and game.cars[0].spec.id == id, 20.0)
		check(game.cars[0].spec.id == id, "%s is on the pad" % id)
		var car: Car = game.cars[0]
		game.player.keyboard.enabled = false
		car.input.gear_request = 1
		car.input.throttle = 0.6
		# Long enough for a soft launch: the turbo is off boost here and the hatch is on snow.
		await ticks(360)
		check(car.speed > 3.0, "%s drives (%.1f m/s)" % [id, car.speed])
	await _close()


func _open(mode: Settings.Mode) -> void:
	Settings.path = "user://test_game_settings.cfg"
	Settings.reset()
	Settings.mode = mode
	Settings.save_file()
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(game)
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)


func _close() -> void:
	tree.paused = false
	game.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	await ticks(3)


## Waits on game time, so a slow machine does not change the result.
func _until(done: Callable, seconds: float) -> void:
	for i in int(seconds * 120.0):
		if done.call():
			return
		await tree.physics_frame
