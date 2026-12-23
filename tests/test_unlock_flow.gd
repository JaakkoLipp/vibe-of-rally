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
