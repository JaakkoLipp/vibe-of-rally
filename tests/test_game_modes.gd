extends GameLab
## Cup, time trial, driving school and test pad in the whole game without a headset.


func test_cup_from_start_to_trophy() -> void:
	await _open()
	Settings.car_id = &"hatch"
	Settings.level = 0
	await _start(Settings.Mode.CUP)
	for i in Cup.EVENTS.size():
		var event: Dictionary = Cup.EVENTS[i]
		check(world.track_id == event["track"] and world.winter == event["winter"], "race %d is on %s" % [i + 1, event])
		check(world.car_id == &"hatch" and world.race.drivers[1].level == 0, "car and skill stay for the whole cup")
		await _to_green()
		# The menu must not change what the cup drives.
		Settings.track_id = &"loop"
		game._on_over()
		check(game.screen == game.Screen.RESULTS, "results after race %d" % (i + 1))
		await _go_on()
		check(game.screen == game.Screen.STANDINGS and game.panel.visible, "standings after race %d" % (i + 1))
		if i == 1:
			# Leaving in the middle and starting the game again goes on with race 3.
			await _close(false)
			await _open(Settings.Mode.RACE, false)
			check(game.menu.cup_saved, "the menu offers to continue")
			Settings.mode = Settings.Mode.CUP
			_choose(&"continue_cup")
			await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
		elif i < Cup.EVENTS.size() - 1:
			await _go_on()
	check(game.cup.is_over(), "four races make a cup")
	await _go_on()
	check(game.menu.is_open and not game.menu.cup_saved and Cup.load_saved() == null, "a finished cup is gone")
	await _close()


func test_time_trial_keeps_the_ghost() -> void:
	await _open()
	Settings.auto_clutch = true
	await _start(Settings.Mode.TIME_TRIAL)
	check(world.cars.size() == 1, "alone on the track")
	await _to_green()
	var car := world.cars[0]
	world.player.keyboard.enabled = false
	car.input.gear_request = 1
	car.input.throttle = 0.5
	await ticks(240)
	game._on_lap(1, 61.0)
	near(Records.best_lap(&"loop", false, &"coupe"), 61.0, 0.01, "the lap is a record")
	world.finish_saving()
	check(FileAccess.file_exists(world.ghost_path()), "its ghost is saved")
	await ticks(60)
	game._on_lap(2, 70.0)
	near(Records.best_lap(&"loop", false, &"coupe"), 61.0, 0.01, "a slower lap is not")
	world.finish_saving()
	var lap := GhostLap.load_from(world.ghost_path())
	near(lap.time, 61.0, 0.01, "and does not replace the ghost")
	_choose(&"restart")
	await _until(func() -> bool: return not game._busy and world.race.state == Race.State.COUNTDOWN, 20.0)
	check(world.has_ghost, "the ghost is there from the start next time")
	# A made-up lap round the middle of the road at a steady speed.
	var times := PackedFloat32Array()
	var places := PackedVector3Array()
	var turns := PackedVector4Array()
	for i in 1001:
		times.append(i * 0.06)
		places.append(world.track.point(i * world.track.length / 1000.0 - 0.5, 0.0))
		turns.append(Vector4(0.0, 0.0, 0.0, 1.0))
	var splits := world.quarter_times(GhostLap.make(60.0, times, places, turns))
	check(splits.size() == 4, "four quarters")
	for i in splits.size():
		near(splits[i], (i + 1) * 15.0, 0.1, "quarter %d" % (i + 1))
	_choose(&"main_menu")
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
	check(game._menu_info(GameMenu.Page.TRIAL).contains("1:01.000"), "the menu shows it: %s" % game._menu_info(GameMenu.Page.TRIAL))
	Settings.car_id = &"turbo"
	check(not game._menu_info(GameMenu.Page.TRIAL).contains("1:01"), "but not for another car")
	await _close()


func test_school_and_leaving_it() -> void:
	await _open()
	Settings.school_done = false
	Settings.mode = Settings.Mode.SCHOOL
	_choose(&"school")
	await _until(func() -> bool: return world.school != null, 20.0)
	await ticks(10)
	check(game.panel.visible, "the school says what to do")
	game._on_menu_button()
	_choose(&"resume")
	await ticks(20)
	check(game.panel.visible, "and still does after a pause")
	world.school.finished.emit()
	check(Settings.school_done, "finishing is remembered")
	await _go_on()
	check(game.menu.is_open and not world.on_pad(), "back on the grid behind the menu")
	await _close()


func test_pad_and_every_car() -> void:
	await _open(Settings.Mode.TEST_PAD)
	check(world.race == null and world.cars.size() == 1, "the pad has no race")
	# This drives with no clutch.
	Settings.auto_clutch = true
	for id: StringName in [&"hatch", &"turbo"]:
		Settings.car_id = id
		Settings.winter = not Settings.winter
		await _start(Settings.Mode.TEST_PAD)
		check(world.cars[0].spec.id == id, "%s is on the pad" % id)
		var car := world.cars[0]
		world.player.keyboard.enabled = false
		car.input.gear_request = 1
		car.input.throttle = 0.6
		# Long enough for a soft launch: the turbo is off boost here and the hatch is on snow.
		await ticks(360)
		check(car.speed > 3.0, "%s drives (%.1f m/s)" % [id, car.speed])
	await _close()
