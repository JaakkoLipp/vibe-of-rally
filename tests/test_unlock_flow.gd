extends GameLab
## Unlockable cars in the whole game without a headset: locked in the menu, opened by driving, named when they open.

const NAME := "Lanza Cuneo"


## Moves the menu to the car row and along it until `id` is chosen.
func _browse_to(id: StringName) -> void:
	game.menu.selected = game.menu.row_ids().find(&"car_id")
	for i in Settings.car_ids().size():
		if Settings.car_id == id:
			return
		game.menu.navigate(Vector2i(1, 0))


func _row_text(id: StringName) -> String:
	return game.menu._values[game.menu.row_ids().find(id)].text


## Puts the player first and ends the race.
func _win() -> void:
	world.race.timers[0].progress = 1e6
	world.race._sort()
	game._on_over()


func test_a_locked_car_is_shown_but_does_not_start() -> void:
	await _open()
	game.menu.open_page(GameMenu.Page.RACE)
	_browse_to(&"wedge")
	check(Settings.car_id == &"wedge", "it can be looked at")
	check(_row_text(&"car_id").contains("locked"), "marked: %s" % _row_text(&"car_id"))
	check(game.menu._help.text.contains(Unlocks.how(&"wedge")), "says how: %s" % game.menu._help.text)
	game.menu.selected = game.menu.row_ids().find(&"start")
	game.menu._refresh()
	check(game.menu._help.text.contains(Unlocks.how(&"wedge")), "Start says why too: %s" % game.menu._help.text)
	game.menu.activate()
	await ticks(5)
	check(game.screen == game.Screen.MENU and game.menu.is_open and not game._busy, "no start")
	game.menu.back()
	check(Settings.car_id == &"coupe", "leaving the page goes back to an open car, got %s" % Settings.car_id)
	await _close()


func test_a_saved_car_that_is_locked_gives_way() -> void:
	_files()
	Settings.reset()
	Settings.school_done = true
	Settings.car_id = &"vierwerk"
	Settings.save_file()
	await _open(Settings.Mode.RACE, false)
	check(Settings.car_id == &"coupe" and world.cars[0].spec.id == &"coupe", "the starter car")
	await _close()


func test_a_podium_opens_a_car_and_says_so() -> void:
	await _open()
	await _start(Settings.Mode.RACE)
	await _to_green()
	_win()
	check(game.panel._body.text.contains("New car: " + NAME), "named: %s" % game.panel._body.text)
	await _go_on()
	_browse_to(&"wedge")
	check(not _row_text(&"car_id").contains("locked"), "open now")
	game.menu.selected = game.menu.row_ids().find(&"start")
	game.menu.activate()
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	check(world.cars.all(func(c: Car) -> bool: return c.spec.id == &"wedge"), "everyone drives it")
	await _to_green()
	_win()
	check(not game.panel._body.text.contains("New car"), "told once: %s" % game.panel._body.text)
	await _close()


func test_the_third_medal_opens_a_car_in_the_time_trial() -> void:
	await _open()
	Records.submit_medal(&"coast", Records.Medal.BRONZE)
	Records.submit_medal(&"canyon", Records.Medal.SILVER)
	await _start(Settings.Mode.TIME_TRIAL)
	await _to_green()
	await ticks(30)
	game._on_lap(1, 3000.0)
	check(not game.panel._body.text.contains("New car"), "a slow lap opens nothing")
	await ticks(30)
	game._on_lap(2, game._medal_times[2])
	check(Records.medal(&"loop") == Records.Medal.BRONZE, "medal kept")
	check(game.panel._body.text.contains("New car: Lionne 502"), "named at once: %s" % game.panel._body.text)
	await ticks(30)
	game._on_lap(3, game._medal_times[2])
	check(not game.panel._body.text.contains("New car"), "only once")
	await _close()


func test_an_old_best_lap_earns_its_medal() -> void:
	_files()
	Settings.reset()
	Settings.school_done = true
	Settings.save_file()
	Records.submit_lap(&"loop", false, &"coupe", 40.0)
	await _open(Settings.Mode.RACE, false)
	check(Records.medal(&"loop") == Records.Medal.GOLD, "from the time that was there")
	await _close()


func test_winning_the_cup_opens_the_last_car() -> void:
	await _open()
	Settings.level = 1
	await _start(Settings.Mode.CUP)
	for i in Cup.EVENTS.size() - 1:
		game.cup.finish_event(PackedStringArray(["You"]))
	await _to_green()
	_win()
	check(Records.cup_won() == 1, "the win and its level are kept")
	check(game.panel._body.text.contains("Vierwerk S5"), "named: %s" % game.panel._body.text)
	await _close()


## Lap times on the loop before medals were kept, and medals already on the two other tracks.
func _old_progress(car: StringName) -> void:
	_files()
	Settings.reset()
	Settings.school_done = true
	Settings.save_file()
	Records.submit_medal(&"coast", Records.Medal.BRONZE)
	Records.submit_medal(&"canyon", Records.Medal.BRONZE)
	Records.submit_lap(&"loop", false, car, 40.0)


func test_a_car_opened_by_an_old_lap_is_named_at_the_lights() -> void:
	_old_progress(&"coupe")
	await _open(Settings.Mode.RACE, false)
	await _start(Settings.Mode.RACE)
	await _until(func() -> bool: return game.panel._body.text.contains("New car"), 4.0)
	check(game.panel._body.text.contains("New car: Lionne 502"), "named: %s" % game.panel._body.text)
	await _to_green()
	await ticks(30)
	game.panel.hide_text()
	game._on_lap(1, 90.0)
	check(not game.panel._body.text.contains("New car"), "told once: %s" % game.panel._body.text)
	await _close()


func test_an_old_lap_in_another_car_counts() -> void:
	_old_progress(&"hatch")
	await _open(Settings.Mode.RACE, false)
	check(Records.medal(&"loop") != Records.Medal.NONE and Unlocks.is_open(&"lionne"), "the Pika's lap counts")
	await _close()


func test_a_message_that_could_not_show_comes_back() -> void:
	await _open()
	Records.submit_medal(&"coast", Records.Medal.BRONZE)
	Records.submit_medal(&"canyon", Records.Medal.BRONZE)
	await _start(Settings.Mode.TIME_TRIAL)
	await _to_green()
	await ticks(30)
	game._on_splash(0)
	game._on_lap(1, game._medal_times[2])
	check(game.panel._title.text == "SPLASH", "the sea is still being told")
	game.panel.hide_text()
	game._on_lap(2, game._medal_times[2])
	check(game.panel._body.text.contains("New car: Lionne 502"), "said on the next lap: %s" % game.panel._body.text)
	await _close()


func test_a_race_names_it_on_one_lap_and_at_the_flag() -> void:
	await _open()
	Records.submit_medal(&"coast", Records.Medal.BRONZE)
	Records.submit_medal(&"canyon", Records.Medal.BRONZE)
	await _start(Settings.Mode.RACE)
	await _to_green()
	await ticks(30)
	game.panel.hide_text()
	game._on_lap(1, game._medal_times[2])
	check(game.panel._body.text.contains("New car"), "on the lap: %s" % game.panel._body.text)
	for lap in [2, 3]:
		game.panel.hide_text()
		game._on_lap(lap, game._medal_times[2])
		check(not game.panel._body.text.contains("New car"), "not again on lap %d: %s" % [lap, game.panel._body.text])
	_win()
	check(game.panel._body.text.contains("Lionne 502"), "and with the results: %s" % game.panel._body.text)
	await _close()


func test_a_saved_cup_in_a_locked_car_gives_way() -> void:
	_files()
	Settings.reset()
	Settings.school_done = true
	Settings.save_file()
	var saved := Cup.new()
	saved.start(&"vierwerk", 1)
	saved.save()
	await _open(Settings.Mode.RACE, false)
	Settings.mode = Settings.Mode.CUP
	_choose(&"continue_cup")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	check(world.cars[0].spec.id == &"coupe", "the starter car, got %s" % world.cars[0].spec.id)
	await _close()


func test_backing_out_never_saves_a_locked_car() -> void:
	await _open()
	game.menu.open_page(GameMenu.Page.RACE)
	_browse_to(&"wedge")
	game.menu.back()
	var file := ConfigFile.new()
	file.load(Settings.path)
	check(StringName(file.get_value(Settings.SECTION, "car_id", "")) == &"coupe", "on disk: %s" % file.get_value(Settings.SECTION, "car_id", ""))
	await _close()
