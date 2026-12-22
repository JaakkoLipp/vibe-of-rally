extends TestCase
## XR session, rig maths, keyboard, settings and menu, all without a headset.

const PATH := "user://test_shell_settings.cfg"


func _fresh() -> void:
	Settings.path = PATH
	DirAccess.remove_absolute(PATH)
	Settings.reset()


func _write(text: String) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _all_defaults(what: String) -> void:
	check(not Settings.grip_toggle and not Settings.auto_clutch and Settings.steering_range == 540
			and Settings.refresh_rate == 120 and Settings.image_mode == XrSession.ImageMode.MSAA_4X
			and not Settings.readout and Settings.car_id == &"coupe" and not Settings.winter
			and Settings.level == 1 and Settings.mode == Settings.Mode.RACE, what + " gives defaults")


func test_settings_round_trip() -> void:
	_fresh()
	Settings.load_file()
	_all_defaults("a missing file")
	var wanted := {&"grip_toggle": true, &"auto_clutch": true, &"steering_range": 900, &"refresh_rate": 90,
			&"image_mode": 3, &"readout": true, &"volume": 0.3, &"car_id": &"coupe", &"winter": true,
			&"level": 2, &"mode": 2}
	for key in wanted:
		Settings.set_value(key, wanted[key])
	Settings.save_file()
	Settings.reset()
	Settings.load_file()
	for key in wanted:
		check(Settings.get_value(key) == wanted[key], "%s survives save and load" % key)


func test_settings_broken_files() -> void:
	_fresh()
	_write("[settings\nlevel=((( nonsense")
	Settings.load_file()
	_all_defaults("a broken file")
	_write("[settings]\ngrip_toggle=\"yes\"\nsteering_range=100000\nrefresh_rate=\"fast\"\nimage_mode=-4\n"
			+ "level=7\nmode=99\ncar_id=\"../../etc\"\nwinter=3\nvolume=12.0\nunknown=1\n")
	Settings.load_file()
	_all_defaults("out of range values")
	near(Settings.volume, 1.0, 0.001, "volume is clamped")


func test_menu_reaches_every_row_and_reports() -> void:
	_fresh()
	var menu := GameMenu.new()
	tree.root.add_child(menu)
	var got: Array = []
	menu.chosen.connect(func(a: StringName, v: Variant) -> void: got.append([a, v]))
	menu.open(GameMenu.Kind.MAIN)
	check(menu.row_ids()[menu.selected] == &"school", "a new player is offered the school")
	menu.activate()
	check(got.back() == [&"school", null] and Settings.mode == Settings.Mode.SCHOOL, "school is reported")
	Settings.school_done = true
	menu.open(GameMenu.Kind.MAIN)
	check(menu.row_ids()[menu.selected] == &"race", "later the race comes first")
	var seen := _walk(menu)
	for id in [&"race", &"cup", &"trial", &"school", &"pad", &"options", &"quit"]:
		check(seen.has(id), "main row %s reachable" % id)

	# Every kind of drive has its page, starts in its mode, and B leads back to its row.
	for id: StringName in GameMenu.SETUP:
		_select(menu, id)
		menu.activate()
		check(menu.page == GameMenu.SETUP[id][0], "%s has a page" % id)
		check(menu.row_ids()[menu.selected] == &"start", "%s page starts on Start" % id)
		menu.activate()
		check(got.back() == [&"start", null] and Settings.mode == GameMenu.SETUP[id][1], "%s starts" % id)
		check(_walk(menu).has(&"back"), "%s has a way back" % id)
		menu.back()
		check(menu.page == GameMenu.Page.MAIN and menu.row_ids()[menu.selected] == id, "B goes back to %s" % id)

	_select(menu, &"race")
	menu.activate()
	_select(menu, &"winter")
	menu.navigate(Vector2i(1, 0))
	check(got.back() == [&"winter", true] and Settings.winter, "right changes the season")
	menu.navigate(Vector2i(-1, 0))
	check(got.back() == [&"winter", false], "left changes it back")
	_select(menu, &"level")
	menu.activate()
	check(got.back() == [&"level", 2], "A steps a value")
	menu.activate()
	check(got.back() == [&"level", 0], "values wrap")
	_select(menu, &"track_id")
	menu.navigate(Vector2i(1, 0))
	check(got.back()[0] == &"track_id" and Settings.track_ids().has(got.back()[1]), "the track changes")
	menu.back()

	menu.cup_saved = true
	_select(menu, &"cup")
	menu.activate()
	check(menu.row_ids()[menu.selected] == &"continue_cup", "a saved cup can go on")
	menu.back()

	_select(menu, &"options")
	menu.activate()
	check(menu.page == GameMenu.Page.OPTIONS, "options opens")
	var wanted := {&"grip_toggle": true, &"auto_gears": true, &"auto_clutch": true, &"steering_range": 720,
			&"refresh_rate": 90, &"image_mode": 1, &"readout": true, &"volume": 0.9, &"music": 0.7}
	for id in wanted:
		_select(menu, id)
		menu.navigate(Vector2i(1, 0))
		check(got.back() == [id, wanted[id]], "%s reports %s, got %s" % [id, wanted[id], got.back()])
	check(_walk(menu).has(&"back"), "back reachable")
	_select(menu, &"back")
	menu.activate()
	check(menu.page == GameMenu.Page.MAIN and menu.row_ids()[menu.selected] == &"options", "back returns")

	Settings.mode = Settings.Mode.RACE
	menu.open(GameMenu.Kind.PAUSE)
	for id in [&"resume", &"back_on_road", &"restart", &"main_menu", &"quit"]:
		_select(menu, id)
		menu.activate()
		check(got.back() == [id, null], "pause row %s reported" % id)
	got.clear()
	menu.back()
	check(got == [[&"resume", null]], "B on the pause page resumes")
	menu.close()
	check(not menu.visible and FileAccess.file_exists(PATH), "close hides and saves")
	got.clear()
	menu.activate()
	check(got.is_empty(), "a closed menu does nothing")
	menu.free()


func test_menu_stick_and_keys() -> void:
	_fresh()
	var menu := GameMenu.new()
	menu.open(GameMenu.Kind.PAUSE)
	menu.stick(Vector2(0, -1), 0.1)
	check(menu.selected == 0, "a stick held on opening is ignored")
	menu.stick(Vector2.ZERO, 0.1)
	menu.stick(Vector2(0, -1), 0.01)
	check(menu.selected == 1, "stick down moves down once")
	menu.stick(Vector2(0, -1), 0.3)
	check(menu.selected == 1, "waits before repeating")
	menu.stick(Vector2(0, -1), 0.2)
	check(menu.selected == 2, "then repeats")
	menu.stick(Vector2.ZERO, 0.1)
	menu.stick(Vector2(0, 1), 0.01)
	check(menu.selected == 1, "stick up moves up")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_DOWN
	menu._unhandled_input(key)
	check(menu.selected == 2, "arrow keys move")
	menu.free()


func _walk(menu: GameMenu) -> Array[StringName]:
	var seen: Array[StringName] = []
	for i in menu.row_ids().size():
		seen.append(menu.row_ids()[menu.selected])
		menu.navigate(Vector2i(0, 1))
	return seen


func _select(menu: GameMenu, id: StringName) -> void:
	for i in menu.row_ids().size():
		if menu.row_ids()[menu.selected] == id:
			return
		menu.navigate(Vector2i(0, 1))
	check(false, "row %s not found" % id)


func test_image_modes() -> void:
	var vp := SubViewport.new()
	var expected := [
		[Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.VRS_DISABLED, 0],
		[Viewport.MSAA_2X, Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.VRS_DISABLED, 0],
		[Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.VRS_XR, 1],
		[Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.VRS_XR, 3],
	]
	# Twice round, so every mode is also entered from a different one.
	for i in 8:
		var mode := i % 4
		var level := XrSession.apply_image_mode(vp, mode)
		var want: Array = expected[mode]
		check(vp.msaa_3d == want[0] and vp.screen_space_aa == want[1] and vp.vrs_mode == want[2]
				and level == want[3], "image mode %d" % mode)
	vp.free()


func test_session_without_headset() -> void:
	var session := XrSession.new()
	tree.root.add_child(session)
	check(not session.start(), "start is false without a headset")
	session.set_refresh(90.0)
	check(not tree.root.use_xr, "flat screen stays flat")
	session.free()
	near(XrSession.pick_refresh([72.0, 90.0, 120.0, 144.0], 120.0), 120.0, 0.01, "exact rate")
	near(XrSession.pick_refresh([72.0, 90.0, 119.98], 120.0), 119.98, 0.01, "rounding in the list")
	near(XrSession.pick_refresh([72.0, 90.0], 120.0), 90.0, 0.01, "highest below the wish")
	near(XrSession.pick_refresh([144.0, 100.0], 90.0), 100.0, 0.01, "all above: lowest")
	near(XrSession.pick_refresh([], 120.0), 0.0, 0.01, "no list")


func test_recenter() -> void:
	var eye := Vector3(-0.36, 1.1, 0.28)
	var rig := PlayerRig.new()
	for pose in [Vector3(0, 0, 0), Vector3(0, 90, 0), Vector3(-30, 180, 0), Vector3(20, -135, 15),
			Vector3(-85, 60, 0), Vector3(-89.9, 45, 0), Vector3(89.9, -70, 0), Vector3(10, 30, -25)]:
		var head := Transform3D(Basis.from_euler(pose * (PI / 180.0)), Vector3(0.4, 1.6, -0.7))
		rig.camera.transform = head
		rig.recenter(eye)
		var seen := rig.transform * head
		near(seen.origin.distance_to(eye), 0.0, 0.0001, "eye for %s" % pose)
		# Heading = yaw of the head; pitch and roll must be what they were.
		var want := Basis.from_euler(Vector3(pose.x, 0.0, pose.z) * (PI / 180.0))
		for axis in 3:
			near(seen.basis[axis].distance_to(want[axis]), 0.0, 0.002, "axis %d for %s" % [axis, pose])
		near(rig.transform.basis.y.distance_to(Vector3.UP), 0.0, 0.0001, "origin stays level")
	rig.free()


## A rig made while the headset is on, as after every restart, has to know where the head is at once.
func test_recenter_new_rig_with_headset() -> void:
	var head := XRPositionalTracker.new()
	head.type = XRServer.TRACKER_HEAD
	head.name = &"head"
	var pose := Transform3D(Basis(Vector3.UP, 0.7), Vector3(0.3, 1.2, -0.5))
	head.set_pose(&"default", pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	XRServer.add_tracker(head)
	var eye := Vector3(-0.36, 1.1, 0.28)
	var rig := PlayerRig.new()
	tree.root.add_child(rig)
	rig.recenter(eye)
	near((rig.transform * pose).origin.distance_to(eye), 0.0, 0.001, "eye on the seat")
	near((rig.transform * pose).basis.z.distance_to(Vector3.BACK), 0.0, 0.001, "facing forward")
	rig.queue_free()
	XRServer.remove_tracker(head)


func test_dead_zones_and_haptics() -> void:
	near(PlayerRig.trigger_value(0.0), 0.0, 0.001, "trigger rest")
	near(PlayerRig.trigger_value(0.04), 0.0, 0.001, "trigger dead zone")
	near(PlayerRig.trigger_value(0.5), 0.5, 0.01, "trigger middle")
	near(PlayerRig.trigger_value(0.97), 1.0, 0.001, "trigger full")
	near(PlayerRig.clutch_value(Vector2(0, 1)), 0.0, 0.001, "stick up is no clutch")
	near(PlayerRig.clutch_value(Vector2(0, -0.1)), 0.0, 0.001, "clutch dead zone")
	near(PlayerRig.clutch_value(Vector2(0, -0.51)), 0.5, 0.01, "clutch half")
	near(PlayerRig.clutch_value(Vector2(0, -0.9)), 1.0, 0.001, "full at 90 %")
	check(PlayerRig.pulse_due(100, 75, 0.5), "pulse after 25 ms")
	check(not PlayerRig.pulse_due(100, 80, 0.5), "not sooner")
	check(not PlayerRig.pulse_due(100, 0, 0.02), "not for a whisper")


func test_keyboard_driver() -> void:
	var car := Car.new()
	car.spec = load("res://data/cars/coupe.tres")
	var keys := KeyboardDriver.new()
	keys.setup(car)
	keys.drive(0.05, true, false, 1.0, false, false)
	check(car.input.steer_target > 0.0 and car.input.steer_target < car.steer_range * 0.2, "steering is rate limited")
	for i in 100:
		keys.drive(0.02, true, false, 1.0, false, false)
	near(car.input.steer_target, car.steer_range * 0.5, 0.001, "full lock at rest, left positive")
	near(car.input.throttle, 1.0, 0.001, "throttle")
	check(car.input.steer_held, "keys hold the wheel")
	car.local_velocity = Vector3(0, 0, -30)
	keys.drive(0.02, false, false, 1.0, true, true)
	near(car.input.steer_target, car.steer_range * 0.5 * 0.4, 0.001, "less lock at speed")
	near(car.input.handbrake, 1.0, 0.001, "handbrake")
	for i in 100:
		keys.drive(0.02, false, true, 0.0, false, true)
	near(car.input.steer_target, 0.0, 0.001, "returns to centre")
	near(car.input.clutch, 1.0, 0.001, "clutch")
	near(car.input.brake, 1.0, 0.001, "brake")
	keys.shift(-1)
	keys.shift(-1)
	check(car.input.gear_request == -1, "down stops at reverse")
	keys.shift(1)
	check(car.input.gear_request == 0, "neutral is on the way")
	for i in 20:
		keys.shift(1)
	check(car.input.gear_request == car.spec.top_gear(), "up stops at top gear")
	keys.enabled = false
	check(car.input.brake == 0.0 and not car.input.steer_held, "switching off lets go")
	keys.free()
	car.free()


func test_glove_and_readout() -> void:
	for left in [false, true]:
		var glove := Glove.new(left)
		var mesh: ArrayMesh = (glove.get_child(0) as MeshInstance3D).mesh
		check(mesh.get_blend_shape_count() == 1, "one pose blend")
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var mean := 0.0
		for v in verts:
			mean += v.x / verts.size()
		check(mean < 0.0 if left else mean > 0.0, "the back of the hand faces outwards")
		glove.closed = 2.0
		near(glove.closed, 1.0, 0.001, "closed is clamped")
		glove.free()
	var hold := Glove.hold_transform(Vector3(1, 2, 3), Vector3.UP, Vector3.BACK)
	check(hold.basis.is_equal_approx(hold.basis.orthonormalized()) and hold.basis.determinant() > 0.0,
			"hold transform is a rotation")
	var layout := CockpitLayout.new()
	for hand in 2:
		var on_rim := Glove.rim_transform(layout, PI * (1 - hand), hand)
		near(on_rim.origin.distance_to(layout.rim_point(PI * (1 - hand))), 0.0, 0.0001, "glove on the rim")
		check(on_rim.basis.z.y < 0.0, "thumb points up the rim at 9 and 3 o'clock")
		var back := on_rim.basis.x * (1.0 if hand == 1 else -1.0)
		check(back.dot(on_rim.origin - layout.wheel_centre) > 0.0, "back of hand faces outwards")
	var readout := Readout.new()
	readout.refresh_rate = 100.0
	for i in 99:
		readout.add_frame(10.0)
	readout.add_frame(30.0)
	near(readout.frame_stats().y, 30.0, 0.001, "worst frame")
	near(readout.frame_stats().x, 10.2, 0.3, "average frame")
	check(readout.missed == 2, "a 30 ms frame at 100 Hz misses two")
	readout.free()
