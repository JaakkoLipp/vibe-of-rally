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
var _medal_times: PackedFloat32Array = []
var _board: PackedStringArray = ["", "", ""]
var _board_clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var first_time := not FileAccess.file_exists(Settings.path)
	Settings.load_file()
	for node: Node in [session, sounds, music, world]:
		add_child(node)
	vr = session.start()
	if first_time and not vr:
		# Keys have no gate to feel, so a flat screen starts with the easy way.
		Settings.auto_gears = true
	session.recenter_needed.connect(func() -> void:
		if world.player != null:
			world.player.recenter())
	session.focus_changed.connect(_on_focus)
	menu.chosen.connect(_on_menu)
	menu.info = _menu_info
	_lobby.position.y = -1000.0
	_lobby.add_child(_lobby_camera)
	cup = Cup.load_saved()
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
	menu.scale = Vector3.ONE * 0.62
	menu.position = eye + Vector3(0.0, 0.02, -0.74)
	panel.scale = Vector3.ONE * 0.62
	panel.position = eye + Vector3(0.0, 0.12, -0.80)
	readout.scale = Vector3.ONE * 0.8
	readout.position = eye + Vector3(0.52, -0.16, -0.62)
	readout.rotation.y = -0.6
	if world.race != null:
		_connect_race()
	panel.hide_text()
	_wrong_way = false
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
	world.feed.final_lap.connect(func() -> void: _say("FINAL LAP", "", 2.0))
	world.feed.fastest_lap.connect(_on_fastest)
	_medal_times = Records.medal_times(world.line)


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


func _leave() -> void:
	menu.close()
	if world.on_pad():
		Settings.mode = Settings.Mode.RACE
	elif Settings.mode == Settings.Mode.CUP:
		# Back to a normal grid behind the menu.
		Settings.mode = Settings.Mode.RACE
	await _build()
	_open_main()


func _on_menu(action: StringName, _value: Variant) -> void:
	if _busy:
		return
	sounds.tick()
	match action:
		&"start", &"school":
			sounds.confirm()
			if Settings.mode == Settings.Mode.CUP:
				cup = Cup.new()
				cup.start(Settings.car_id, Settings.level)
				cup.save()
			_start()
		&"continue_cup":
			sounds.confirm()
			_start()
		&"resume":
			menu.close()
			_pause(false)
		&"back_on_road":
			menu.close()
			_pause(false)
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
	elif screen == Screen.RESULTS or screen == Screen.STANDINGS:
		_on_confirm()
	else:
		_open_pause()


func _open_pause() -> void:
	_pause(true)
	# The countdown or a lap time would shine through the menu.
	panel.hide_text()
	menu.open(GameMenu.Kind.PAUSE)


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
		_leave()


func _on_focus(on: bool) -> void:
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

func _say(title: String, body := "", seconds := 1.6, colour := GameMenu.TEXT) -> void:
	# Going the wrong way matters more than anything else.
	if screen == Screen.DRIVE and not _wrong_way:
		panel.show_text(title, body, seconds, colour)


func _on_light(count: int) -> void:
	sounds.beep(false)
	world.scenery.set_lights(count, false)
	# The gantry shows the lights. The dash may be too far below to notice that the car is in neutral.
	var car := world.cars[0]
	if car.gear == 0 and not Settings.auto_gears:
		panel.show_text("", "First gear" if car.input.auto_clutch else "Clutch down, first gear")
	else:
		panel.hide_text()


func _on_go() -> void:
	sounds.beep(true)
	world.scenery.set_lights(0, true)
	_say("GO", "", 1.2)
	if world.recorder != null:
		world.recorder.start()


func _on_place(now: int, before: int) -> void:
	if world.has_opponents():
		_say("P%d" % now, "", 1.4, GOOD if now < before else BAD)
		if now < before:
			world.ambience.cheer(0.35)


func _on_split(delta: float) -> void:
	if world.mode == Settings.Mode.TIME_TRIAL:
		_say("%+.2f" % delta, "", 1.6, GOOD if delta < 0.0 else BAD)


func _on_fastest(who: String, time: float) -> void:
	if who == "You":
		_say("FASTEST LAP", clock(time), 2.2, GOOD)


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
		_say("SHORT CUT", "Back to where you left the road", 2.5, BAD)


func _on_splash(i: int) -> void:
	if i == 0:
		_say("SPLASH", "The marshals have fished you out", 2.5)


func _on_lap(number: int, time: float) -> void:
	var best := Records.submit_lap(world.track_id, world.winter, world.car_id, time)
	if world.mode != Settings.Mode.TIME_TRIAL:
		if number < GameWorld.LAPS - 1:
			_say(clock(time), "New record" if best else "Lap %d" % number, 2.2, GOOD if best else GameMenu.TEXT)
		return
	var lap := world.recorder.finish(time)
	world.recorder.start()
	var medal := Records.medal_for(time, _medal_times)
	var text: String = MEDAL_NAMES[medal] if medal != Records.Medal.NONE else "Bronze at %s" % clock(_medal_times[2])
	if best:
		_say(clock(time), "New best. " + text, 3.0, GOOD)
		sounds.confirm()
		world.ambience.cheer(0.5)
		world.keep_ghost(lap)
	else:
		_say(clock(time), text, 3.0)


func _on_over() -> void:
	var race := world.race
	var place := race.position_of(0)
	_wrong_way = false
	_show(Screen.RESULTS)
	var rows: Array[PackedStringArray] = []
	var names: PackedStringArray = []
	for r in race.results():
		names.append(r["name"])
		rows.append(PackedStringArray([str(r["position"]), r["name"], clock(r["total"]) if r["finished"] else "still racing"]))
	var record := Records.submit_place(world.track_id, world.winter, world.level, place)
	if world.mode == Settings.Mode.CUP:
		cup.finish_event(names)
		cup.save()
	if place <= 3:
		_celebrate(1.0 if place == 1 else 0.7)
	else:
		world.ambience.cheer(0.4)
	var title: String = "You win!" if place == 1 else "P%d" % place
	panel.show_table(title, rows, ("Your best here. " if record and place > 1 else "") + _continue_text())


func _show_standings() -> void:
	_show(Screen.STANDINGS)
	var rows: Array[PackedStringArray] = []
	var place := 0
	for r in cup.standings():
		rows.append(PackedStringArray([str(r["position"]), r["name"], "%d" % r["points"]]))
		if r["name"] == "You":
			place = r["position"]
	if not cup.is_over():
		panel.show_table("After %d of %d" % [cup.event_index, Cup.EVENTS.size()], rows, _continue_text())
		return
	if place <= 3:
		Records.add_trophy(place)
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
			return "Best lap %s" % clock(best) if best > 0.0 else ""
		GameMenu.Page.CUP:
			return "Trophies: %d" % Records.trophies() if Records.trophies() > 0 else ""
	return ""


func _process(dt: float) -> void:
	if _busy or world.player == null:
		return
	_screen_age += dt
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
