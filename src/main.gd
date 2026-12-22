extends Node3D
## Starts the game, builds the chosen world, and moves between menu, race and results.

const TRACK := "res://data/tracks/loop.tres"
const DRIVERS := "res://data/drivers"
const LAPS := 4

var session := XrSession.new()
var menu := GameMenu.new()
var panel := MessagePanel.new()
var readout := Readout.new()
var sounds := UiSounds.new()

var vr := false
var world: Node3D
var scenery: Node3D
var track: Track
var race: Race
var player: Player
var cars: Array[Car] = []
var bodies: Array[CarBody] = []
## The player's car as others see it, for the chase camera on a flat screen.
var outside: CarBody

## Where the player waits while a world is built: no floor, no car, just the text.
var _lobby := XROrigin3D.new()
var _lobby_camera := XRCamera3D.new()
var _scenery_key := ""
var _built_level := -1
## Ignores the button for a moment after the finish, so a handbrake on A does not skip the results.
var _results_age := 0.0
var _busy := false
var _board: PackedStringArray = ["", "", ""]
var _board_clock := 0.0
var _racing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.load_file()
	add_child(session)
	add_child(sounds)
	vr = session.start()
	session.recenter_needed.connect(func() -> void:
		if player != null:
			player.recenter())
	session.focus_changed.connect(_on_focus)
	menu.chosen.connect(_on_menu)
	_lobby.position.y = -1000.0
	_lobby.add_child(_lobby_camera)
	_apply_settings()
	await _build()
	_open_main()


func _exit_tree() -> void:
	# Outside the tree most of the time, so nobody else frees it.
	if _lobby.get_parent() == null:
		_lobby.free()


func _apply_settings() -> void:
	session.set_image_mode(Settings.image_mode)
	session.set_refresh(Settings.refresh_rate)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.volume, 0.0001)))
	readout.visible = Settings.readout
	if player != null:
		player.apply_settings()


# --- World ---------------------------------------------------------------------------------------

func _build() -> void:
	_busy = true
	_racing = false
	for node: Node in [menu, panel, readout]:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
	add_child(_lobby)
	_lobby.current = true
	_lobby_camera.make_current()
	_lobby.add_child(panel)
	panel.position = Vector3(0.0, 0.0, -0.9)
	panel.show_text("LOADING")
	# Let the text reach the screen before the work starts.
	for i in 3:
		await get_tree().process_frame
	_lobby.remove_child(panel)
	if world != null:
		world.free()
	cars.clear()
	bodies.clear()
	race = null
	player = null
	outside = null
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	Materials.apply_season(Settings.winter)
	_build_scenery()

	var spec: CarSpec = load("%s/%s.tres" % [Settings.CAR_DIR, Settings.car_id])
	var pad := Settings.mode == Settings.Mode.TEST_PAD
	var count := 6 if Settings.mode == Settings.Mode.RACE else 1
	for i in count:
		_add_car(spec, i, pad)

	player = Player.new()
	world.add_child(player)
	player.setup(cars[0], vr)
	player.rig.current = true
	player.rig.camera.make_current()
	remove_child(_lobby)
	if not vr:
		var view := FlatView.new()
		world.add_child(view)
		view.setup(cars[0], player.rig.camera)
		view.chase_changed.connect(_on_view)
		outside = CarBody.new()
		outside.visible = false
		cars[0].add_child(outside)
		outside.setup(cars[0], 0, false)
	player.menu_pressed.connect(_on_menu_button)
	player.confirm_pressed.connect(_on_confirm)
	player.back_pressed.connect(func() -> void: menu.back())
	var seat := cars[0]
	for node: Node3D in [menu, panel, readout]:
		seat.add_child(node)
	var eye := spec.eye
	menu.scale = Vector3.ONE * 0.62
	menu.position = eye + Vector3(0.0, 0.02, -0.74)
	panel.scale = Vector3.ONE * 0.62
	panel.position = eye + Vector3(0.0, 0.12, -0.80)
	readout.scale = Vector3.ONE * 0.8
	readout.position = eye + Vector3(0.52, -0.16, -0.62)
	readout.rotation.y = -0.6

	for i in cars.size():
		var audio := CarAudio.new()
		cars[i].add_child(audio)
		audio.setup(cars[i], player.controls if i == 0 else null, i == 0)
	if not pad:
		_build_race(spec)
	panel.hide_text()
	_busy = false


func _build_scenery() -> void:
	var pad := Settings.mode == Settings.Mode.TEST_PAD
	var key := "%s %s" % ["pad" if pad else "loop", Settings.winter]
	if key == _scenery_key and scenery != null:
		return
	if scenery != null:
		scenery.queue_free()
	_scenery_key = key
	if pad:
		track = null
		var place := PadScenery.new()
		add_child(place)
		place.setup(Settings.winter)
		scenery = place
	else:
		track = Track.build(load(TRACK), Settings.winter)
		var place := TrackScenery.new()
		add_child(place)
		place.setup(track)
		scenery = place


func _add_car(spec: CarSpec, slot: int, pad: bool) -> void:
	var car := Car.new()
	car.spec = spec
	if pad:
		car.ground = Ground.new(load("res://data/surfaces/%s.tres" % ("snow" if Settings.winter else "tarmac")))
	else:
		car.ground = track.ground
	world.add_child(car)
	# In a race, Race.setup puts the cars on the grid.
	car.reset_to(PadScenery.start_pose() if pad else track.grid_pose(slot))
	cars.append(car)
	var body := CarBody.new()
	car.add_child(body)
	body.setup(car, slot, slot == 0)
	bodies.append(body)
	var spray := WheelSpray.new()
	car.add_child(spray)
	spray.setup(car)


func _build_race(spec: CarSpec) -> void:
	_built_level = Settings.level
	var drivers: Array[AiDriver] = [null]
	if cars.size() > 1:
		var line := RacingLine.build(track, spec)
		var files := Array(ResourceLoader.list_directory(DRIVERS)).filter(func(f: String) -> bool: return f.ends_with(".tres"))
		files.sort()
		for i in range(1, cars.size()):
			var driver := AiDriver.new()
			driver.setup(cars[i], track, line, load("%s/%s" % [DRIVERS, files[(i - 1) % files.size()]]), Settings.level, randi())
			drivers.append(driver)
	race = Race.new()
	world.add_child(race)
	# The player starts last and has to fight through. Alone, that is pole.
	var slots: Array[int] = []
	for i in cars.size():
		slots.append(cars.size() - 1 if i == 0 else i - 1)
	race.setup(track, cars, drivers, LAPS if cars.size() > 1 else 0, slots)
	race.light.connect(_on_light)
	race.go.connect(_on_go)
	race.over.connect(_on_over)
	race.cut.connect(_on_cut)
	race.timers[0].lap_done.connect(_on_lap)


# --- Flow ----------------------------------------------------------------------------------------

func _open_main() -> void:
	_pause(true)
	menu.open(GameMenu.Kind.MAIN)


func _pause(on: bool) -> void:
	get_tree().paused = on
	if player != null:
		player.driving = not on


func _start() -> void:
	menu.close()
	if race != null and race.state != Race.State.GRID or _needs_build():
		await _build()
	_racing = true
	_pause(false)
	if race != null:
		race.start_countdown()


func _needs_build() -> bool:
	var key := "%s %s" % ["pad" if Settings.mode == Settings.Mode.TEST_PAD else "loop", Settings.winter]
	var count := 6 if Settings.mode == Settings.Mode.RACE else 1
	return key != _scenery_key or cars.size() != count or cars[0].spec.id != Settings.car_id \
			or count > 1 and _built_level != Settings.level


func _on_menu(action: StringName, _value: Variant) -> void:
	if _busy:
		return
	sounds.tick()
	match action:
		&"start":
			sounds.confirm()
			_start()
		&"resume":
			menu.close()
			_pause(false)
		&"back_on_road":
			menu.close()
			_pause(false)
			if race != null:
				race.rescue(0)
			else:
				cars[0].reset_to(PadScenery.start_pose())
		&"restart":
			menu.close()
			await _build()
			_start()
		&"main_menu":
			menu.close()
			await _build()
			_open_main()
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
	elif panel.visible and not _racing:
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
	elif not _racing and panel.visible and _results_age > 1.5:
		# Leaves the results.
		await _build()
		_open_main()


func _on_focus(on: bool) -> void:
	# Headset off or the system menu up: pause a running race.
	if not on and not _busy and not menu.is_open and _racing:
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
			if _racing:
				_on_menu(&"back_on_road", null)


func _on_light(count: int) -> void:
	sounds.beep(false)
	scenery.set_lights(count, false)
	# The gantry shows the lights. The dash may be too far below to notice that the car is in neutral.
	if cars[0].gear == 0:
		panel.show_text("", "First gear" if cars[0].input.auto_clutch else "Clutch down, first gear")
	else:
		panel.hide_text()


func _on_go() -> void:
	sounds.beep(true)
	scenery.set_lights(0, true)
	panel.show_text("GO", "", 1.2)


func _on_lap(number: int, time: float) -> void:
	var best := race.timers[0].best >= time - 0.0005
	panel.show_text(clock(time), "Best lap" if best and number > 1 else "Lap %d" % number, 2.5)


func _on_cut(i: int) -> void:
	if i == 0:
		sounds.beep(false)
		panel.show_text("SHORT CUT", "Back to where you left the road", 2.5)


func _on_over() -> void:
	_racing = false
	_results_age = 0.0
	var rows: Array[PackedStringArray] = []
	for r in race.results():
		rows.append(PackedStringArray([str(r["position"]), r["name"], clock(r["total"]) if r["finished"] else "still racing"]))
	panel.show_table("P%d" % race.position_of(0), rows, "A: continue" if vr else "Enter: continue")


func _on_view(chase: bool) -> void:
	if outside != null:
		outside.visible = chase
		bodies[0].visible = not chase
		player.cockpit.visible = not chase


static func clock(seconds: float) -> String:
	return "%d:%06.3f" % [int(seconds / 60.0), fmod(seconds, 60.0)]


# --- Every frame ---------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if _busy or player == null:
		return
	_results_age += dt
	for i in cars.size():
		bodies[i].shade = scenery.shade_at(cars[i].global_position)
	player.cockpit.shade = bodies[0].shade
	if outside != null:
		outside.shade = bodies[0].shade
	if menu.is_open and vr:
		var left := player.rig.stick(0)
		var right := player.rig.stick(1)
		menu.stick(left if left.length() > right.length() else right, dt)
	_board_clock -= dt
	if _board_clock <= 0.0:
		_board_clock = 0.1
		_write_board()


func _write_board() -> void:
	if race == null:
		_board[0] = "TEST PAD"
		_board[1] = "%.2f g" % (Vector2(cars[0].acceleration.x, cars[0].acceleration.z).length() / Car.GRAVITY)
		_board[2] = "%d km/h" % roundi(cars[0].kmh)
	else:
		var t := race.timers[0]
		if race.timers.size() > 1:
			_board[0] = "LAP %d/%d" % [clampi(t.lap, 1, LAPS), LAPS]
			_board[1] = "P%d/%d" % [race.position_of(0), cars.size()]
		else:
			_board[0] = "LAP %d" % maxi(t.lap, 1)
			_board[1] = "BEST %s" % (clock(t.best) if t.best > 0.0 else "-")
		_board[2] = clock(t.lap_time).left(-2)
	player.cockpit.set_board(_board)
