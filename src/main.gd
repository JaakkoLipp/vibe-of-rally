extends Node3D
## The flow of the game: menu, countdown, driving, results, cup standings. GameWorld builds what is seen.

enum Screen { MENU, DRIVE, RESULTS, STANDINGS }

const GOOD := Color(0.45, 0.92, 0.55)
const BAD := Color(1.0, 0.50, 0.40)
const MEDAL_NAMES := ["No medal yet", "Bronze", "Silver", "Gold"]

var session := XrSession.new()
var menu := GameMenu.new()
var panel := MessagePanel.new()
var readout := Readout.new()
var sounds := UiSounds.new()
var music := Music.new()
var world := GameWorld.new()
var cup: Cup
var screen := Screen.MENU
var vr := false

## Where the player waits while a world is built: no floor, no car, just the text.
var _lobby := XROrigin3D.new()
var _lobby_camera := XRCamera3D.new()
var _busy := false
## Time on this screen. A handbrake on A right after the finish must not skip the results.
var _screen_age := 0.0
var _wrong_way := false
## How much the message on the road matters, while it is up: a lesser one waits for nothing and is dropped.
var _rank := 0
## False while the headset is off or the system menu is up.
var _focused := true
## What the lap timers said about the lap just done, for one message instead of three.
var _lap_delta := NAN
var _lap_fastest := false
## A lap record fell in this race, for the results.
var _record := 0.0
## Finishing order of the last cup race, for the points it gave.
var _last_order: PackedStringArray = []
var _medal_times: PackedFloat32Array = []
## Cars whose opening has not been told yet: the locked ones, and any opened since that no message could show.
var _untold: Array[StringName] = []
## Cars locked when this event started, for the results to name all that it opened.
var _event_locked: Array[StringName] = []
var _board: PackedStringArray = ["", "", ""]
var _board_clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var first_time := not FileAccess.file_exists(Settings.path)
	Settings.load_file()
	# A car the records no longer open, after they were lost or changed by hand.
	if not Unlocks.is_open(Settings.car_id):
		Settings.car_id = &"coupe"
	_untold = Unlocks.locked()
	for node: Node in [session, sounds, music, world]:
		add_child(node)
	vr = session.start()
	if first_time and not vr:
		# Keys have no gate to feel, so a flat screen starts with the easy way.
		Settings.auto_gears = true
		Settings.auto_clutch = true
	session.recenter_needed.connect(func() -> void:
		if world.player != null:
			world.player.recenter())
	session.focus_changed.connect(_on_focus)
	menu.chosen.connect(_on_menu)
	menu.info = _menu_info
	menu.vr = vr
	_lobby.position.y = -1000.0
	_lobby.add_child(_lobby_camera)
	cup = Cup.load_saved()
	if cup != null and not Unlocks.is_open(cup.car_id):
		cup.car_id = &"coupe"
	_apply_settings()
	# The menu opens in a car on the grid of the last track.
	if Settings.mode == Settings.Mode.SCHOOL or Settings.mode == Settings.Mode.CUP:
		Settings.mode = Settings.Mode.RACE
	await _build()
	_open_main()


func _exit_tree() -> void:
	# Outside the tree most of the time, so nobody else frees them.
	for node: Node in [_lobby, menu, panel, readout]:
		if node.get_parent() == null:
			node.free()


func _apply_settings() -> void:
	session.set_image_mode(Settings.image_mode)
	session.set_refresh(Settings.refresh_rate)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.volume, 0.0001)))
	music.volume = Settings.music
	readout.visible = Settings.readout
	if world.player != null:
		world.player.apply_settings()


# --- World ---------------------------------------------------------------------------------------

func _build() -> void:
	_busy = true
	get_tree().paused = true
	for node: Node in [menu, panel, readout]:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
	add_child(_lobby)
	_lobby.current = true
	_lobby_camera.make_current()
	_lobby.add_child(panel)
	panel.position = Vector3(0.0, 0.0, -0.9)
	world.configure(cup)
	panel.show_text("LOADING", _event_name())
	# Let the text reach the screen before the work starts.
	for i in 3:
		await get_tree().process_frame
	_lobby.remove_child(panel)
	world.build(vr)
	remove_child(_lobby)
	var player := world.player
	player.rig.current = true
	player.rig.camera.make_current()
	player.menu_pressed.connect(_on_menu_button)
	player.confirm_pressed.connect(_on_confirm)
	player.back_pressed.connect(func() -> void: menu.back())
	var seat := world.cars[0]
	for node: Node3D in [menu, panel, readout]:
		seat.add_child(node)
	var eye := seat.spec.eye
	# Small and high enough that the tallest page clears the wheel rim in all three cars.
	menu.scale = Vector3.ONE * 0.56
	menu.position = eye + Vector3(0.0, 0.07, -0.74)
	panel.scale = Vector3.ONE * 0.62
	panel.position = eye + Vector3(0.0, 0.12, -0.80)
	readout.scale = Vector3.ONE * 0.8
	readout.position = eye + Vector3(0.52, -0.16, -0.62)
	readout.rotation.y = -0.6
	if world.race != null:
		_connect_race()
	panel.hide_text()
	_wrong_way = false
	_lap_delta = NAN
	_lap_fastest = false
	_record = 0.0
	_busy = false


func _connect_race() -> void:
	var race := world.race
	race.light.connect(_on_light)
	race.go.connect(_on_go)
	race.over.connect(_on_over)
	race.cut.connect(_on_cut)
	race.splash.connect(_on_splash)
	race.timers[0].lap_done.connect(_on_lap)
	world.feed.place_changed.connect(_on_place)
	world.feed.split.connect(_on_split)
	world.feed.wrong_way.connect(_on_wrong_way)
	world.feed.fastest_lap.connect(_on_fastest)
	_medal_times = Records.medal_times(world.line)
	_award_old_medals()


## Best laps from before medals were kept count too, in whichever car they were driven. Only while the track
## has no medal, since each car needs a racing line of its own to say what its times are worth.
func _award_old_medals() -> void:
	for id in Settings.car_ids():
		if Records.medal(world.track_id) != Records.Medal.NONE:
			return
		var best := Records.best_lap(world.track_id, world.winter, id)
		if best <= 0.0:
			continue
		var times := _medal_times
		if id != world.car_id:
			times = Records.medal_times(RacingLine.build(world.track, load("%s/%s.tres" % [Settings.CAR_DIR, id])))
		Records.submit_medal(world.track_id, Records.medal_for(best, times))


func _event_name() -> String:
	if world.on_pad():
		return "Driving school" if world.mode == Settings.Mode.SCHOOL else "Test pad"
	var def: TrackDef = load("%s/%s.tres" % [Settings.TRACK_DIR, world.track_id])
	var name := "%s, %s" % [def.title, "winter" if world.winter else "summer"]
	if world.mode == Settings.Mode.CUP and cup != null:
		name = "Race %d of %d: %s" % [cup.event_index + 1, Cup.EVENTS.size(), name]
	return name


# --- Flow ----------------------------------------------------------------------------------------

func _show(what: Screen) -> void:
	screen = what
	_screen_age = 0.0


func _open_main() -> void:
	_pause(true)
	_show(Screen.MENU)
	menu.cup_saved = cup != null and not cup.is_over()
	menu.open(GameMenu.Kind.MAIN)
	music.play(&"menu")


func _pause(on: bool) -> void:
	get_tree().paused = on
	if world.player != null:
		world.player.driving = not on


## Builds the event if needed and puts the player on the grid.
func _start() -> void:
	menu.close()
	panel.hide_text()
	music.stop(1.2)
	world.configure(cup)
	if world.is_stale():
		await _build()
	# The menu may have switched the ghost on or off since the world was built.
	world.load_ghost()
	_event_locked = _untold.duplicate()
	_show(Screen.DRIVE)
	_pause(false)
	if world.race != null:
		world.race.start_countdown()
	elif world.mode == Settings.Mode.SCHOOL:
		world.school = School.new()
		world.player.add_child(world.school)
		world.school.setup(world.player, panel, sounds)
		world.school.finished.connect(_on_school_done)
		world.school.start()
	# The headset came off while the world was building: do not race without the player.
	if not _focused:
		_open_pause()


## again: go to the race page, so one more race is one press away.
func _leave(again := false) -> void:
	menu.close()
	if world.on_pad():
		Settings.mode = Settings.Mode.RACE
	elif Settings.mode == Settings.Mode.CUP:
		# Back to a normal grid behind the menu.
		Settings.mode = Settings.Mode.RACE
	await _build()
	_open_main()
	if again:
		menu.open_page(GameMenu.Page.RACE)


func _on_menu(action: StringName, _value: Variant) -> void:
	if _busy:
		return
	sounds.tick()
	match action:
		&"start", &"school":
			sounds.confirm()
			Settings.last_mode = Settings.mode
			if Settings.mode == Settings.Mode.CUP:
				cup = Cup.new()
				cup.start(Settings.car_id, Settings.level)
				cup.save()
			_start()
		&"continue_cup":
			sounds.confirm()
			Settings.last_mode = Settings.Mode.CUP
			_start()
		&"resume":
			_resume()
		&"back_on_road":
			_resume()
			if world.race != null:
				world.race.rescue(0)
			else:
				world.cars[0].reset_to(PadScenery.start_pose())
		&"restart":
			world.wear_out()
			_start()
		&"main_menu":
			if screen == Screen.DRIVE and world.mode == Settings.Mode.SCHOOL:
				# Seen it, had enough: do not insist.
				Settings.school_done = true
			_leave()
		&"quit":
			Settings.save_file()
			get_tree().quit()
		_:
			_apply_settings()


func _on_menu_button() -> void:
	if _busy:
		return
	if menu.is_open:
		menu.back()
	elif screen == Screen.STANDINGS and not cup.is_over():
		# Enough for today. The cup is saved.
		if _screen_age >= 1.5:
			_leave()
	elif screen == Screen.RESULTS or screen == Screen.STANDINGS:
		_on_confirm()
	else:
		_open_pause()


func _open_pause() -> void:
	_pause(true)
	# The countdown or a lap time would shine through the menu.
	panel.hide_text()
	menu.open(GameMenu.Kind.PAUSE)


func _resume() -> void:
	menu.close()
	_pause(false)
	# Pausing took the warning down, and nothing else may show while it is meant to be up.
	if _wrong_way:
		panel.show_text("WRONG WAY", "", 0.0, BAD)


func _on_confirm() -> void:
	if _busy:
		return
	if menu.is_open:
		menu.activate()
	elif _screen_age < 1.5:
		return
	elif screen == Screen.RESULTS and world.mode == Settings.Mode.CUP:
		_show_standings()
	elif screen == Screen.STANDINGS and not cup.is_over():
		_start()
	elif screen == Screen.RESULTS or screen == Screen.STANDINGS:
		if screen == Screen.STANDINGS:
			cup.clear_saved()
			cup = null
		_leave(screen == Screen.RESULTS and world.mode == Settings.Mode.RACE)


func _on_focus(on: bool) -> void:
	_focused = on
	# Headset off or the system menu up: pause.
	if not on and not _busy and not menu.is_open and screen == Screen.DRIVE:
		_open_pause()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or menu.is_open:
		return
	match key.physical_keycode:
		KEY_ESCAPE, KEY_P:
			_on_menu_button()
			get_viewport().set_input_as_handled()
		KEY_ENTER, KEY_KP_ENTER:
			_on_confirm()
		KEY_R:
			if screen == Screen.DRIVE and not _busy:
				_on_menu(&"back_on_road", null)


# --- What happens on the road ---------------------------------------------------------------------

## rank: 1 places and splits, 2 laps, 3 what happened to the car.
## False if a message that matters more kept it off the road.
func _say(title: String, body := "", seconds := 1.6, colour := GameMenu.TEXT, rank := 1) -> bool:
	# Going the wrong way matters more than anything else.
	if screen != Screen.DRIVE or _wrong_way or panel.visible and rank < _rank:
		return false
	_rank = rank
	panel.show_text(title, body, seconds, colour)
	return true


func _on_light(count: int) -> void:
	sounds.beep(false)
	world.scenery.set_lights(count, false)
	# The gantry shows the lights. The dash may be too far below to notice that the car is in neutral.
	var car := world.cars[0]
	var lines: PackedStringArray = []
	if world.mode == Settings.Mode.TIME_TRIAL:
		lines.append("Gold %s   Silver %s   Bronze %s" % [clock(_medal_times[0]), clock(_medal_times[1]), clock(_medal_times[2])])
	if car.gear == 0 and not Settings.auto_gears:
		lines.append("First gear" if car.input.auto_clutch else "Clutch down, first gear")
	# Opened while the track was built, from a lap driven before medals were kept.
	var news := Unlocks.news(_untold)
	if news != "":
		lines.append(news)
	if lines.is_empty():
		panel.hide_text()
	else:
		panel.show_text("", "\n".join(lines), 0.0, GameMenu.TEXT, MessagePanel.TOP_LOW)


func _on_go() -> void:
	# It stood on the road all through the lights.
	_untold = Unlocks.locked()
	sounds.beep(true)
	world.scenery.set_lights(0, true)
	_rank = 0
	_say("GO", "", 1.2)
	if world.recorder != null:
		world.recorder.start()


func _on_place(now: int, before: int) -> void:
	if world.has_opponents():
		_say("P%d" % now, "", 1.4, GOOD if now < before else BAD)
		if now < before:
			world.ambience.cheer(0.35)


func _on_split(delta: float) -> void:
	_lap_delta = delta
	if world.mode == Settings.Mode.TIME_TRIAL:
		_say("%+.2f" % delta, "", 1.6, GOOD if delta < 0.0 else BAD)


func _on_fastest(who: String, _time: float) -> void:
	# The timer tells the feed first, so _on_lap follows at once and says it.
	if who == "You":
		_lap_fastest = true


func _on_wrong_way(on: bool) -> void:
	_wrong_way = false
	if on:
		_say("WRONG WAY", "", 0.0, BAD)
	else:
		panel.hide_text()
	_wrong_way = on


func _on_cut(i: int) -> void:
	if i == 0:
		sounds.beep(false)
		_say("SHORT CUT", "Back to where you left the road", 2.5, BAD, 3)


func _on_splash(i: int) -> void:
	if i == 0:
		_say("SPLASH", "The marshals have fished you out", 2.5, GameMenu.TEXT, 3)


func _on_lap(number: int, time: float) -> void:
	var record := Records.submit_lap(world.track_id, world.winter, world.car_id, time)
	var medal := Records.medal_for(time, _medal_times)
	Records.submit_medal(world.track_id, medal)
	var unlocked := Unlocks.news(_untold)
	var fastest := _lap_fastest
	var delta := _lap_delta
	_lap_fastest = false
	_lap_delta = NAN
	if world.mode != Settings.Mode.TIME_TRIAL:
		if record:
			_record = time
		# The flag has its own screen.
		if number >= GameWorld.LAPS:
			return
		var news: PackedStringArray = []
		if fastest:
			news.append("Fastest lap")
		if record:
			news.append("New record")
		if unlocked != "":
			news.append(unlocked)
		var good := not news.is_empty()
		var shown: bool
		if number == GameWorld.LAPS - 1:
			news.insert(0, clock(time))
			shown = _say("FINAL LAP", "\n".join(news), 2.2, GOOD if good else GameMenu.TEXT, 2)
		else:
			shown = _say(clock(time), ", ".join(news) if good else "Lap %d" % number, 2.2, GOOD if good else GameMenu.TEXT, 2)
		if shown:
			_untold = Unlocks.locked()
		return
	var lap := world.recorder.finish(time)
	world.recorder.start(world.race.timers[0].lap_time)
	var lines: PackedStringArray = []
	var first := "New best" if record else ""
	if is_finite(delta):
		first = ("%s  %+.2f" % [first, delta]).strip_edges()
	if first != "":
		lines.append(first)
	var text: String = MEDAL_NAMES[medal] + ". " if medal != Records.Medal.NONE else ""
	if medal != Records.Medal.GOLD:
		# The next one up, so there is always something to drive for.
		var next := int(medal) + 1
		text += "%s needs %s" % [MEDAL_NAMES[next], clock(_medal_times[3 - next])]
	lines.append(text.trim_suffix(". "))
	if unlocked != "":
		lines.append(unlocked)
	# Told once it has been seen: the next lap is just a lap again.
	if _say(clock(time), "\n".join(lines), 3.0, GOOD if record or unlocked != "" else GameMenu.TEXT, 2):
		_untold = Unlocks.locked()
	if record:
		sounds.confirm()
		world.ambience.cheer(0.5)
	# The ghost has its own time: a race can set the record without leaving one, and files get lost.
	if time < world.ghost_time:
		world.keep_ghost(lap)


func _on_over() -> void:
	var race := world.race
	var place := race.position_of(0)
	_wrong_way = false
	_show(Screen.RESULTS)
	var rows: Array[PackedStringArray] = []
	var names: PackedStringArray = []
	var fastest := INF
	for r in race.results():
		names.append(r["name"])
		var time: String = clock(r["total"]) if r["finished"] else "+%.1f s" % r["gap"]
		rows.append(PackedStringArray([str(r["position"]), r["name"], time]))
		if r["best"] > 0.0:
			fastest = minf(fastest, r["best"])
	var best_place := Records.submit_place(world.track_id, world.winter, world.level, place)
	if world.mode == Settings.Mode.CUP and not cup.is_over():
		_last_order = names
		cup.finish_event(names)
		cup.save()
		# Awarded with the flag, so leaving now cannot lose it.
		if cup.is_over():
			Records.add_trophy(_cup_place())
			if _cup_place() == 1:
				Records.submit_cup_win(cup.level)
	if place <= 3:
		_celebrate(1.0 if place == 1 else 0.7)
	else:
		world.ambience.cheer(0.4)
	var news := ""
	if _record > 0.0:
		news = "New lap record %s" % clock(_record)
	elif race.timers[0].best > 0.0 and race.timers[0].best <= fastest:
		news = "Fastest lap was yours: %s" % clock(fastest)
	elif best_place and place > 1:
		news = "Your best finish here"
	var title: String = "You win!" if place == 1 else "P%d" % place
	var foot: PackedStringArray = []
	for line: String in [news, Unlocks.news(_event_locked), _continue_text()]:
		if line != "":
			foot.append(line)
	_untold = Unlocks.locked()
	panel.show_table(title, rows, "\n".join(foot))


func _cup_place() -> int:
	for r in cup.standings():
		if r["name"] == Cup.PLAYER:
			return r["position"]
	return 0


func _show_standings() -> void:
	_show(Screen.STANDINGS)
	var rows: Array[PackedStringArray] = []
	for r in cup.standings():
		var at := _last_order.find(r["name"])
		var gained: String = "+%d    " % Cup.POINTS[at] if at >= 0 and at < Cup.POINTS.size() else ""
		rows.append(PackedStringArray([str(r["position"]), r["name"], "%s%d" % [gained, r["points"]]]))
	if not cup.is_over():
		var event := cup.event()
		var def: TrackDef = load("%s/%s.tres" % [Settings.TRACK_DIR, event["track"]])
		var keys := "A: next race    Menu: stop here" if vr else "Enter: next race    Esc: stop here"
		panel.show_table("After %d of %d" % [cup.event_index, Cup.EVENTS.size()], rows,
				"Next: %s, %s\n%s" % [def.title, "winter" if event["winter"] else "summer", keys])
		return
	var place := _cup_place()
	if place <= 3:
		_celebrate(1.0)
	panel.show_table("Cup winner!" if place == 1 else "Cup: P%d" % place, rows, _continue_text())


func _celebrate(strength: float) -> void:
	world.ambience.cheer(strength)
	music.play(&"podium")
	var car := world.cars[0]
	world.confetti.burst(car.global_position - car.global_basis.z * 5.0 + Vector3.UP * 1.0)


func _on_school_done() -> void:
	Settings.school_done = true
	Settings.save_file()
	_celebrate_school()


func _celebrate_school() -> void:
	sounds.confirm()
	_show(Screen.RESULTS)
	panel.show_text("WELL DONE", "You can drive. " + _continue_text())


func _continue_text() -> String:
	return "A: continue" if vr else "Enter: continue"


# --- Menu lines and dash --------------------------------------------------------------------------

## The line above the help text: what you have reached with these choices.
func _menu_info(page: GameMenu.Page) -> String:
	match page:
		GameMenu.Page.RACE:
			var place := Records.best_place(Settings.track_id, Settings.winter, Settings.level)
			return "Best finish P%d" % place if place > 0 else ""
		GameMenu.Page.TRIAL:
			var best := Records.best_lap(Settings.track_id, Settings.winter, Settings.car_id)
			return "Best lap %s%s" % [clock(best), _medal_note(best)] if best > 0.0 else ""
		GameMenu.Page.CUP:
			var notes: PackedStringArray = []
			if cup != null and not cup.is_over():
				var spec: CarSpec = load("%s/%s.tres" % [Settings.CAR_DIR, cup.car_id])
				notes.append("Saved: race %d, %s, %s" % [cup.event_index + 1, spec.title, ["Easy", "Medium", "Hard"][cup.level]])
			if Records.trophies() > 0:
				notes.append("Trophies: %d" % Records.trophies())
			return "   ".join(notes)
	return ""


## The medal of a lap, if the world behind the menu is the one that is chosen: its racing line has the times.
func _medal_note(time: float) -> String:
	if world.line == null or world.track_id != Settings.track_id or world.winter != Settings.winter \
			or world.car_id != Settings.car_id:
		return ""
	var medal := Records.medal_for(time, Records.medal_times(world.line))
	return "   " + MEDAL_NAMES[medal] if medal != Records.Medal.NONE else ""


func _process(dt: float) -> void:
	if _busy or world.player == null:
		return
	_screen_age += dt
	# The pace sign would show through the bottom of a menu.
	if world.sign != null:
		world.sign.visible = not menu.is_open
	if menu.is_open and vr:
		var left := world.player.rig.stick(0)
		var right := world.player.rig.stick(1)
		menu.stick(left if left.length() > right.length() else right, dt)
	_board_clock -= dt
	if _board_clock <= 0.0:
		_board_clock = 0.1
		_write_board()


func _write_board() -> void:
	var car := world.cars[0]
	var race := world.race
	if race == null:
		_board[0] = "SCHOOL" if world.mode == Settings.Mode.SCHOOL else "TEST PAD"
		_board[1] = "%.2f g" % (Vector2(car.acceleration.x, car.acceleration.z).length() / Car.GRAVITY)
		_board[2] = "%d km/h" % roundi(car.kmh)
	else:
		var t := race.timers[0]
		if race.timers.size() > 1:
			_board[0] = "LAP %d/%d" % [clampi(t.lap, 1, GameWorld.LAPS), GameWorld.LAPS]
			_board[1] = "P%d/%d" % [race.position_of(0), world.cars.size()]
		else:
			_board[0] = "LAP %d" % maxi(t.lap, 1)
			_board[1] = "BEST %s" % (clock(t.best).left(-2) if t.best > 0.0 else "-")
		_board[2] = clock(t.lap_time).left(-2)
	world.player.cockpit.set_board(_board)


static func clock(seconds: float) -> String:
	return "%d:%06.3f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
