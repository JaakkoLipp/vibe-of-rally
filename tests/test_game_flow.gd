extends GameLab
## Messages, ghost, trophy and the way through the menus, in the whole game without a headset.


func test_ghost_is_kept_when_it_beats_the_ghost() -> void:
	await _open()
	# A race set the record: there is no ghost of it.
	Records.submit_lap(&"loop", false, &"coupe", 50.0)
	await _start(Settings.Mode.TIME_TRIAL)
	await _to_green()
	await ticks(30)
	game._on_lap(1, 61.0)
	world.finish_saving()
	var lap := GhostLap.load_from(world.ghost_path())
	check(lap != null, "a lap that is no record still leaves a ghost")
	near(world.ghost_time, 61.0, 0.01, "and its time is known")
	await ticks(30)
	game._on_lap(2, 70.0)
	world.finish_saving()
	near(GhostLap.load_from(world.ghost_path()).time, 61.0, 0.01, "a slower lap does not replace it")
	await ticks(30)
	game._on_lap(3, 60.0)
	world.finish_saving()
	near(GhostLap.load_from(world.ghost_path()).time, 60.0, 0.01, "a faster one does")
	world.finish_saving()
	FileAccess.open(world.ghost_path(), FileAccess.WRITE).store_string("torn")
	world.load_ghost()
	await ticks(30)
	game._on_lap(4, 65.0)
	world.finish_saving()
	check(GhostLap.load_from(world.ghost_path()) != null, "a damaged file is written again")
	await _close()


func test_ghost_is_saved_even_when_it_is_not_shown() -> void:
	await _open()
	Settings.ghost = false
	await _start(Settings.Mode.TIME_TRIAL)
	await _to_green()
	await ticks(30)
	game._on_lap(1, 61.0)
	var path := world.ghost_path()
	# Closing the game right after the line must not lose it.
	await _close(false)
	check(GhostLap.load_from(path) != null, "on disk")
	await _open(Settings.Mode.RACE, false)
	await _close()


func test_every_letter_is_drawn_while_loading() -> void:
	var font := GameMenu.sharp_font() as FontFile
	var glyphs := font.get_glyph_list(0, Vector2i(48, 0))
	for sign in "Aa0:+°‹›":
		check(glyphs.has(font.get_glyph_index(48, sign.unicode_at(0), 0)), "%s is ready" % sign)


func test_recorder_starts_between_two_ticks() -> void:
	var car := Car.new()
	car.spec = load("res://data/cars/coupe.tres")
	tree.root.add_child(car)
	car.freeze = true
	var recorder := GhostRecorder.new()
	recorder.start(0.005)
	# 40 m/s along x; the line was crossed 5 ms before the first sample.
	for i in 121:
		car.global_position = Vector3(40.0 * (0.005 + i / 120.0), 0.0, 0.0)
		car.linear_velocity = Vector3(40.0, 0.0, 0.0)
		recorder.sample(car, 1.0 / 120.0)
	var lap := recorder.finish(1.011)
	near(lap.pose_at(0.0).origin.x, 0.0, 0.01, "starts on the line")
	near(lap.pose_at(0.5).origin.x, 20.0, 0.01, "in step on the way")
	near(lap.pose_at(1.011).origin.x, 40.44, 0.01, "and at the end")
	car.free()


func test_focus_lost_while_loading_pauses() -> void:
	await _open()
	Settings.mode = Settings.Mode.TIME_TRIAL
	_choose(&"start")
	check(game._busy, "the track is being built")
	game._on_focus(false)
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	await ticks(5)
	check(tree.paused and game.menu.is_open and game.menu.page == GameMenu.Page.PAUSE, "waits in the pause menu")
	await _close()


func test_wrong_way_is_still_there_after_a_pause() -> void:
	await _open()
	await _start(Settings.Mode.RACE)
	await _to_green()
	game._on_wrong_way(true)
	game._on_menu_button()
	check(not game.panel.visible, "not over the menu")
	_choose(&"resume")
	check(game.panel.visible and game.panel._title.text == "WRONG WAY", "but back afterwards")
	await _close()


func test_lap_news_is_one_message() -> void:
	await _open()
	await _start(Settings.Mode.RACE)
	await _to_green()
	var timer := world.race.timers[0]
	game.panel.hide_text()
	timer.lap_done.emit(2, 60.0)
	check(game.panel._title.text == "1:00.000" and game.panel._body.text.contains("Fastest lap")
			and game.panel._body.text.contains("New record"), "all of it: %s / %s" % [game.panel._title.text, game.panel._body.text])
	game._on_place(3, 4)
	check(game.panel._title.text == "1:00.000", "a new place does not wipe it")
	game._on_splash(0)
	check(game.panel._title.text == "SPLASH", "the sea does")
	game.panel.hide_text()
	timer.lap_done.emit(3, 59.0)
	check(game.panel._title.text == "FINAL LAP" and game.panel._body.text.contains("Fastest lap"),
			"and on the last lap: %s / %s" % [game.panel._title.text, game.panel._body.text])
	game.panel.hide_text()
	game._on_place(3, 4)
	check(game.panel._title.text == "P3", "places show again once it is gone")
	game._on_over()
	check(game.panel._body.text.contains("New lap record 0:59.000"), "the results say it: %s" % game.panel._body.text)
	check(game.panel._columns[2].text.contains("+"), "gaps for those still out")
	# One press back to the race page, another to race again.
	await _go_on()
	check(game.menu.is_open and game.menu.page == GameMenu.Page.RACE and game.menu.row_ids()[game.menu.selected] == &"start",
			"the race page, on Start")
	game.menu.back()
	check(game.menu.page == GameMenu.Page.MAIN, "and back to the main menu from there")
	await _close()


func test_pace_sign_reads_from_where_the_car_is() -> void:
	await _open()
	await _start(Settings.Mode.TIME_TRIAL)
	await _to_green()
	world.player.keyboard.enabled = false
	world.race.timers[0].progress = 400.0
	# Or the race takes the jump for a short cut and puts the car back.
	world.race._s[0] = 200.0
	world.cars[0].reset_to(world.track.pose(200.0, 0.0))
	await ticks(5)
	await tree.process_frame
	near(world.sign_at, 200.0, 3.0, "not the furthest it has been")
	await _close()


func test_cup_trophy_and_stopping_at_the_standings() -> void:
	await _open()
	Settings.mode = Settings.Mode.CUP
	_choose(&"start")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	await _to_green()
	game._on_over()
	await _go_on()
	check(game.screen == game.Screen.STANDINGS and game.panel._columns[2].text.contains("+"), "the points this race gave")
	check(game.panel._body.text.contains("Next: Skerry Coast"), "what comes next: %s" % game.panel._body.text)
	game._screen_age = 5.0
	game._on_menu_button()
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
	check(game.menu.cup_saved and game.cup.event_index == 1, "stopped with the cup kept")
	await tree.process_frame
	check(not world.sign.visible, "no pace sign through the menu")
	check(game.menu.row_ids()[game.menu.selected] == &"cup", "the main menu remembers the cup")
	game.menu.activate()
	check(game._menu_info(GameMenu.Page.CUP).contains("race 2"), "says which race is waiting")
	for i in 2:
		game.cup.finish_event(PackedStringArray(["You"]))
	_choose(&"continue_cup")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	await _to_green()
	game._on_over()
	check(Records.trophies() == 1, "the trophy is won at the flag")
	# Leaving right here must not lose it, nor win it twice.
	await _close(false)
	await _open(Settings.Mode.RACE, false)
	check(Records.trophies() == 1 and not game.menu.cup_saved, "one trophy, no cup left")
	await _close()


func test_first_start_on_a_flat_screen() -> void:
	_files()
	await _open(Settings.Mode.RACE, false)
	check(Settings.auto_gears and Settings.auto_clutch, "the easy way, clutch included")
	Settings.auto_clutch = false
	game.menu.open(GameMenu.Kind.MAIN)
	game.menu.selected = game.menu._row_index(&"options")
	game.menu.activate()
	var row: int = game.menu._row_index(&"auto_clutch")
	check(game.menu._values[row].text.contains("Manual"), "the row shows the setting")
	game.menu.selected = row
	game.menu._refresh()
	check(game.menu._help.text.contains("Shift"), "keys, not sticks: %s" % game.menu._help.text)
	await _close()


func test_twenty_switches() -> void:
	await _open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var nodes := 0
	for i in 20:
		var mode: Settings.Mode = [Settings.Mode.RACE, Settings.Mode.CUP, Settings.Mode.TIME_TRIAL,
				Settings.Mode.TEST_PAD, Settings.Mode.SCHOOL][rng.randi() % 5]
		Settings.track_id = Settings.track_ids()[rng.randi() % 3]
		Settings.winter = rng.randi() % 2 == 1
		Settings.car_id = Settings.car_ids()[rng.randi() % 3]
		Settings.mode = mode
		_choose(&"school" if mode == Settings.Mode.SCHOOL else &"start")
		await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
		await ticks(20)
		check(not tree.paused and world.player.driving and not game.menu.is_open, "%d: mode %d drives" % [i, mode])
		game._on_menu_button()
		check(tree.paused and game.menu.is_open, "%d: and pauses" % i)
		_choose(&"main_menu")
		await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
		check(game.screen == game.Screen.MENU and tree.paused and not world.on_pad(), "%d: back in the menu" % i)
		if i == 4:
			nodes = game.get_child_count() + world.get_child_count()
	check(game.get_child_count() + world.get_child_count() == nodes, "nothing piles up")
	await _close()


func test_message_plate() -> void:
	var panel := MessagePanel.new()
	tree.root.add_child(panel)
	panel.show_text("", "Clutch down, first gear", 0.0, GameMenu.TEXT, MessagePanel.TOP_LOW)
	var size: Vector2 = (panel._back.mesh as QuadMesh).size
	check(panel._back.visible and size.x > 0.3 and size.y < 0.09, "a plate the size of the line: %s" % size)
	near(panel._back.position.y + size.y * 0.5, MessagePanel.TOP_LOW, 0.001, "its top stays put, under the lights")
	panel.show_text("P3")
	check((panel._back.mesh as QuadMesh).size.x < 0.2, "a short message is small")
	panel.show_text("")
	check(not panel._back.visible, "no text, no plate")
	panel.free()
