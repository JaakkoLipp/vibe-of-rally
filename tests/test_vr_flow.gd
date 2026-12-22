extends GameLab
## The whole game as a headset player gets it: VR forced on, and two controllers and a head that feed
## the real rig through XRServer, so menus, hands, sticks, triggers and buttons take the same path.

const L := 0
const R := 1
## Where the head is in the play space: off centre, as it always is.
const HEAD := Vector3(0.12, -0.08, 0.2)
## The eye camera sees about 50 degrees to each side; a panel should need much less.
const COMFORT := 35.0

var _hands: Array[XRControllerTracker] = []
var _head: XRPositionalTracker


# --- Menus -----------------------------------------------------------------------------------------

func test_menus_with_sticks_and_buttons() -> void:
	await _vr_open()
	var menu: GameMenu = game.menu
	check(game.vr and world.player.vr, "the game runs as in VR")
	_check_seat("at the start")
	_check_panel(menu, "main menu")
	for stick: int in [L, R]:
		var before := menu.selected
		await _push(stick, Vector2(0, -1))
		check(menu.selected == before + 1, "%s stick down moves down" % stick)
		await _push(stick, Vector2(0, 1))
		check(menu.selected == before, "%s stick up moves back" % stick)
	for id: StringName in [&"race", &"cup", &"trial", &"pad", &"options"]:
		await _go_to(id, R)
		await _press(R, &"ax_button")
		check(menu.page != GameMenu.Page.MAIN, "A opens %s" % id)
		_check_panel(menu, String(id))
		menu.selected = 0
		var key: StringName = menu.row_ids()[0]
		if key == &"continue_cup":
			await _push(R, Vector2(0, -1))
			key = menu.row_ids()[1]
		var value: Variant = Settings.get_value(key)
		await _push(L, Vector2(1, 0))
		check(Settings.get_value(key) != value, "stick right changes %s" % key)
		await _push(R, Vector2(-1, 0))
		check(Settings.get_value(key) == value, "stick left changes %s back" % key)
		await _press(R, &"by_button")
		check(menu.page == GameMenu.Page.MAIN and menu.row_ids()[menu.selected] == id, "B goes back from %s" % id)
	# A held stick repeats; a trigger or grip in the menu does nothing to the car.
	var start := menu.selected
	_stick(R, Vector2(0, -1))
	await _frames(90)
	_stick(R, Vector2.ZERO)
	await _frames(3)
	check(menu.selected != posmod(start + 1, menu.row_ids().size()), "a held stick keeps going")
	_trigger(R, 1.0)
	_grip(R, 1.0)
	await _hand(R, world.player.controls.layout.rim_point(0.0))
	check(world.cars[0].input.throttle == 0.0 and world.player.controls.holding[R] == CockpitControls.NONE,
			"triggers and grips rest in the menu")
	check(world.player.gloves[R].position.distance_to(_in_car(R)) < 0.01, "the glove follows the hand in the menu")
	_trigger(R, 0.0)
	_grip(R, 0.0)

	# Recentre from the menu after moving in the chair, and a rebuild keeps that seat.
	_move_head(HEAD + Vector3(0.1, -0.05, 0.05), 0.7)
	await _press(L, &"view_button")
	_check_seat("recentred in the menu")
	var seat := world.player.rig.transform
	# The player looks to the side while the world is built.
	_move_head(HEAD + Vector3(0.1, -0.05, 0.05), 1.5)
	Settings.mode = Settings.Mode.TEST_PAD
	_choose(&"start")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	check(world.player.rig.transform.is_equal_approx(seat), "a new world keeps the seat that was chosen")
	await _vr_close()


# --- School ----------------------------------------------------------------------------------------

func test_school_first_steps_by_hand() -> void:
	await _vr_open()
	Settings.school_done = false
	await _go_to(&"school", L)
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and world.school != null, 20.0)
	var school := world.school
	var car := world.cars[0]
	var layout := world.player.controls.layout
	await ticks(5)
	check(school.step == School.Step.WHEEL and game.panel.visible, "the school starts with the wheel")
	check(school.guide.kind == SchoolGuide.WHEEL, "rings show where the hands go")
	_check_panel(game.panel, "school panel")
	await _grab_wheel()
	await _until(func() -> bool: return school.step == School.Step.CLUTCH, 4.0)
	check(school.step == School.Step.CLUTCH, "wheel done")
	_stick(L, Vector2(0, -1))
	await _until(func() -> bool: return school.step == School.Step.FIRST, 4.0)
	check(school.step == School.Step.FIRST, "clutch done")
	await ticks(150)
	check(school.guide.kind == SchoolGuide.LEVER, "an arrow shows the way into first")

	# Pause in the middle, with both grips held on the wheel.
	await _press(L, &"menu_button")
	check(game.menu.is_open and world.player.controls.holding[L] == CockpitControls.NONE, "the pause frees the hands")
	await _press(R, &"by_button")
	await ticks(20)
	check(not game.menu.is_open, "B resumes")
	check(world.player.controls.holding[L] == CockpitControls.WHEEL and world.player.controls.holding[R] == CockpitControls.WHEEL,
			"hands still squeezing on the wheel have it again")
	check(game.panel.visible and school.step == School.Step.FIRST, "the lesson goes on")

	await _shift(1)
	await _until(func() -> bool: return school.step == School.Step.AWAY, 4.0)
	check(school.step == School.Step.AWAY, "first gear done")
	_trigger(R, 0.6)
	await _let_clutch_up()
	await _until(func() -> bool: return school.step >= School.Step.STEER, 6.0)
	check(school.step == School.Step.STEER and car.engine.running, "drove away (step %d)" % school.step)
	await _press(L, &"menu_button")
	await _go_to(&"main_menu", R)
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
	check(game.menu.page == GameMenu.Page.MAIN and world.school == null, "left the school")
	await _vr_close()


# --- Race ------------------------------------------------------------------------------------------

func test_race_by_hand() -> void:
	await _vr_open()
	await _go_to(&"race", R)
	await _press(R, &"ax_button")
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	var car := world.cars[0]
	var player := world.player
	_check_seat("on the grid")
	await _grab_wheel()
	# In neutral on the grid the panel says so.
	await ticks(150)
	_check_panel(game.panel, "countdown")
	_stick(L, Vector2(0, -1))
	await _shift(1)
	check(car.gear == 1, "first gear on the grid (gear %d)" % car.gear)
	await _grab(R, player.controls.layout.rim_point(0.0))
	await _to_green()
	_trigger(R, 0.6)
	await _let_clutch_up()
	_trigger(R, 1.0)
	await ticks(150)
	check(car.speed > 4.0, "started (%.1f m/s)" % car.speed)
	_trigger(R, 0.0)
	_stick(L, Vector2(0, -1))
	await ticks(8)
	await _shift(2)
	check(car.gear == 2, "second gear (gear %d)" % car.gear)
	await _grab(R, player.controls.layout.rim_point(0.0))
	_stick(L, Vector2.ZERO)
	_trigger(R, 0.5)
	await ticks(60)

	# Menu button, B-less resume with A, still on the throttle.
	var speed := car.speed
	await _press(L, &"menu_button")
	check(game.menu.is_open and tree.paused, "Menu pauses")
	check(car.input.throttle == 0.0, "no throttle behind the menu")
	_check_panel(game.menu, "pause menu")
	await ticks(30)
	check(player.haptics.level(L).x <= 1.0 and absf(car.speed - speed) < 0.5, "the car waits")
	await _press(R, &"ax_button")
	await ticks(10)
	check(not game.menu.is_open and car.gear == 2 and car.input.throttle > 0.3, "resume goes on driving")
	check(not car.input.quick_handbrake, "the A that resumed is no handbrake")
	check(player.controls.holding[L] == CockpitControls.WHEEL and player.controls.holding[R] == CockpitControls.WHEEL,
			"both hands are back on the wheel")

	# Headset off and on again.
	game.session.focus_changed.emit(false)
	await ticks(5)
	check(game.menu.is_open and tree.paused, "headset off pauses")
	game.session.focus_changed.emit(true)
	await ticks(5)
	check(game.menu.is_open, "and it waits for the player")

	# Recentre while driving.
	await _press(R, &"by_button")
	_move_head(HEAD + Vector3(-0.1, 0.1, 0.0), -0.4)
	await _press(L, &"view_button")
	_check_seat("recentred while driving")

	await _press(L, &"menu_button")
	await _go_to(&"back_on_road", L)
	await _press(R, &"ax_button")
	await ticks(10)
	check(not game.menu.is_open and car.speed < 1.0, "back on the road")

	# The finish, with A as the handbrake just as the flag falls.
	_trigger(R, 0.0)
	game._on_over()
	check(game.screen == game.Screen.RESULTS and game.panel.visible, "results")
	_check_panel(game.panel, "results")
	await ticks(20)
	await _press(R, &"ax_button")
	check(car.input.quick_handbrake == false, "released")
	check(game.screen == game.Screen.RESULTS and not game.menu.is_open, "the handbrake does not skip the results")
	game.session.focus_changed.emit(false)
	game.session.focus_changed.emit(true)
	await ticks(200)
	check(game.screen == game.Screen.RESULTS and game.panel.visible, "results wait with the headset off")
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)
	check(game.menu.page == GameMenu.Page.RACE, "A goes on to the race page, one press from another race")
	await _vr_close()


# --- Automatic, sequential, toggle grip ------------------------------------------------------------

func test_automatic_sequential_and_toggle_grip() -> void:
	await _vr_open(func() -> void:
		Settings.auto_gears = true
		Settings.grip_toggle = true
		Settings.car_id = &"turbo")
	Settings.mode = Settings.Mode.TEST_PAD
	_choose(&"start")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	var car := world.cars[0]
	var player := world.player
	var controls := player.controls
	_trigger(R, 0.7)
	await ticks(240)
	check(car.speed > 4.0 and car.gear >= 1, "automatic drives off (%.1f m/s)" % car.speed)
	_trigger(R, 0.0)
	_trigger(L, 0.8)
	await _until(func() -> bool: return player.auto_shift.swapped, 8.0)
	await ticks(150)
	check(car.gear < 0 and car.speed < -0.8, "the brake trigger backs up (gear %d, %.1f m/s)" % [car.gear, car.speed])
	_trigger(L, 0.0)
	_trigger(R, 0.8)
	await _until(func() -> bool: return car.speed > 3.0, 8.0)
	check(car.gear > 0 and car.speed > 3.0, "and forward again (%.1f m/s)" % car.speed)

	# Backing up: a change of volume leaves the pedals as they are, a change of gears does not.
	_trigger(R, 0.0)
	_trigger(L, 0.8)
	await _until(func() -> bool: return player.auto_shift.swapped, 8.0)
	_trigger(L, 0.0)
	await _press(L, &"menu_button")
	await _go_to(&"options", R)
	await _press(R, &"ax_button")
	await _go_to(&"volume", R)
	await _push(R, Vector2(-1, 0))
	check(player.auto_shift.swapped, "the volume does not turn the pedals round")
	await _go_to(&"auto_gears", R)
	await _push(R, Vector2(1, 0))
	check(not Settings.auto_gears and not player.auto_shift.swapped, "manual gears drop the swapped pedals")
	await _press(R, &"by_button")

	# The sequential lever, latched with a press of the grip.
	await _press(R, &"by_button")
	car.reset_to(PadScenery.start_pose())
	# It was left in reverse, and the lever says so.
	car.input.gear_request = 0
	_stick(L, Vector2(0, -1))
	await ticks(20)
	await _shift(1)
	check(car.gear == 1, "pull back for first (gear %d)" % car.gear)
	await _shift(2)
	check(car.gear == 2, "and again for second (gear %d)" % car.gear)
	_stick(L, Vector2.ZERO)
	await _grab(R, controls.layout.rim_point(0.0))
	await _grab(L, controls.layout.rim_point(PI))
	check(controls.holding[L] == CockpitControls.WHEEL and controls.holding[R] == CockpitControls.WHEEL,
			"a press each latches the wheel")

	# Across a pause: still on the wheel. A volume change in the options must not shake them off.
	await _press(L, &"menu_button")
	await _go_to(&"options", R)
	await _press(R, &"ax_button")
	await _go_to(&"volume", R)
	await _push(R, Vector2(-1, 0))
	await _press(R, &"by_button")
	await _press(R, &"by_button")
	await ticks(10)
	check(not game.menu.is_open and controls.holding[L] == CockpitControls.WHEEL
			and controls.holding[R] == CockpitControls.WHEEL, "the latched wheel survives a pause and the options")
	await _squeeze(R)
	check(controls.holding[R] == CockpitControls.NONE, "one press lets go")

	# A hand that moved away during the pause does not snap back.
	await _press(L, &"menu_button")
	await _hand(L, Vector3(-0.9, 0.6, 0.1))
	await _press(R, &"by_button")
	await ticks(10)
	check(controls.holding[L] == CockpitControls.NONE, "a hand in the lap stays there")
	await _squeeze(L)
	check(controls.holding[L] == CockpitControls.NONE, "nothing to grab there")
	await _grab(L, controls.layout.rim_point(PI))
	check(controls.holding[L] == CockpitControls.WHEEL, "one press takes the wheel again")

	# Across a restart: a new car, both hands free, and no gloves or guides left over.
	await _press(L, &"menu_button")
	await _go_to(&"restart", R)
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	controls = world.player.controls
	await ticks(10)
	check(controls.holding[L] == CockpitControls.NONE and controls.holding[R] == CockpitControls.NONE, "free after restart")
	check(world.find_children("*", "Glove", true, false).size() == 2, "two gloves, no more")
	await _grab(L, controls.layout.rim_point(PI))
	check(controls.holding[L] == CockpitControls.WHEEL, "one press grabs after a restart")
	await _vr_close()


# --- Flat screen -----------------------------------------------------------------------------------

func test_flat_screen_has_one_clutch_setting() -> void:
	await _open()
	check(not game.vr and not world.player.car.input.auto_clutch, "manual in the settings is manual on keys")
	Settings.auto_clutch = true
	game._apply_settings()
	check(world.player.car.input.auto_clutch, "the menu switches it on")
	world.player.keyboard.enabled = true
	var f1 := InputEventKey.new()
	f1.physical_keycode = KEY_F1
	f1.pressed = true
	world.player.keyboard._unhandled_input(f1)
	check(not Settings.auto_clutch and not world.player.car.input.auto_clutch, "F1 changes the same setting")
	game._apply_settings()
	check(not world.player.car.input.auto_clutch, "another option does not undo it")
	Settings.load_file()
	check(not Settings.auto_clutch, "and it is saved")
	await _close()


# --- Cup -------------------------------------------------------------------------------------------

func test_cup_race_into_the_next() -> void:
	await _vr_open()
	await _go_to(&"cup", R)
	await _press(R, &"ax_button")
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	await _to_green()
	game._on_over()
	await ticks(200)
	await _press(R, &"ax_button")
	check(game.screen == game.Screen.STANDINGS and game.panel.visible, "standings")
	_check_panel(game.panel, "standings")
	await ticks(200)
	await _press(R, &"ax_button")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)
	check(game.cup.event_index == 1 and world.race.state == Race.State.COUNTDOWN, "the second race counts down")
	check(world.find_children("*", "Glove", true, false).size() == 2, "two gloves, no more")
	_check_seat("in the second race")
	await _vr_close()


# --- The player's body -----------------------------------------------------------------------------

func _vr_open(change := Callable()) -> void:
	XrSession.pretend = true
	PlayerRig.forget_seat()
	_head = XRPositionalTracker.new()
	_head.type = XRServer.TRACKER_HEAD
	_head.name = &"head"
	XRServer.add_tracker(_head)
	_hands.clear()
	for h in 2:
		var hand := XRControllerTracker.new()
		hand.name = &"left_hand" if h == L else &"right_hand"
		XRServer.add_tracker(hand)
		_hands.append(hand)
	_move_head(HEAD, 0.0)
	_files()
	Settings.reset()
	Settings.school_done = true
	if change.is_valid():
		change.call()
	Settings.save_file()
	await _open(Settings.Mode.RACE, false)
	# Hands in the lap.
	await _hand(L, Vector3(-0.55, 0.55, 0.1))
	await _hand(R, Vector3(-0.15, 0.55, 0.1))


func _vr_close() -> void:
	await _close()
	for tracker: XRPositionalTracker in [_head] + _hands:
		XRServer.remove_tracker(tracker)
	XrSession.pretend = false
	PlayerRig.forget_seat()


func _move_head(at: Vector3, yaw: float) -> void:
	_head.set_pose(&"default", Transform3D(Basis(Vector3.UP, yaw), at), Vector3.ZERO, Vector3.ZERO,
			XRPose.XR_TRACKING_CONFIDENCE_HIGH)


## Puts a controller at a place in the car.
func _hand(h: int, at: Vector3) -> void:
	var pose := world.player.rig.transform.affine_inverse() * Transform3D(Basis.IDENTITY, at)
	_hands[h].set_pose(&"grip", pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await _frames(1)


func _in_car(h: int) -> Vector3:
	var rig := world.player.rig
	return rig.transform * rig.controllers[h].position


func _grip(h: int, value: float) -> void:
	_hands[h].set_input(&"grip", value)


func _trigger(h: int, value: float) -> void:
	_hands[h].set_input(&"trigger", value)


func _stick(h: int, at: Vector2) -> void:
	_hands[h].set_input(&"primary", at)


func _push(h: int, at: Vector2) -> void:
	_stick(h, at)
	await _frames(3)
	_stick(h, Vector2.ZERO)
	await _frames(3)


func _press(h: int, action: StringName) -> void:
	_hands[h].set_input(action, true)
	await _frames(3)
	_hands[h].set_input(action, false)
	await _frames(3)


func _go_to(id: StringName, h: int) -> void:
	for i in GameMenu.ROWS:
		if game.menu.row_ids()[game.menu.selected] == id:
			return
		await _push(h, Vector2(0, -1))
	check(false, "no row %s" % id)


## One squeeze and release of the grip.
func _squeeze(h: int) -> void:
	_grip(h, 1.0)
	await _frames(3)
	_grip(h, 0.0)
	await _frames(3)


## Lets go, moves there and takes hold, as the grip setting wants it.
func _grab(h: int, at: Vector3) -> void:
	var controls := world.player.controls
	_grip(h, 0.0)
	await _frames(3)
	if Settings.grip_toggle and controls.holding[h] != CockpitControls.NONE:
		await _squeeze(h)
	await _hand(h, at)
	_grip(h, 1.0)
	await _frames(4)
	if Settings.grip_toggle:
		_grip(h, 0.0)
		await _frames(3)


func _grab_wheel() -> void:
	var layout := world.player.controls.layout
	await _grab(L, layout.rim_point(PI))
	await _grab(R, layout.rim_point(0.0))
	var holding := world.player.controls.holding
	check(holding[L] == CockpitControls.WHEEL and holding[R] == CockpitControls.WHEEL, "both hands on the wheel")


## The right hand takes the lever and moves it to gear g in small steps.
func _shift(g: int) -> void:
	var layout := world.player.controls.layout
	var gate := world.player.controls.gate
	await _grab(R, layout.knob_point(gate.knob))
	check(world.player.controls.holding[R] == CockpitControls.SHIFTER, "hand on the lever")
	var path: Array[Vector2] = []
	if gate.sequential:
		path = [Vector2(0.0, -1.2), Vector2.ZERO]
	else:
		var slot := gate.slot(g)
		path = [Vector2(gate.knob.x, 0.0), Vector2(slot.x, 0.0), Vector2(slot.x, slot.y * 1.2)]
	for to in path:
		var from := gate.knob
		for i in 14:
			await _hand(R, layout.knob_point(from.lerp(to, (i + 1) / 14.0)))
		await _frames(6)
	# The car takes a moment over it.
	await _frames(30)


func _let_clutch_up() -> void:
	for i in 120:
		_stick(L, Vector2(0, -(1.0 - i / 119.0)))
		await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame


# --- What the player sees --------------------------------------------------------------------------

func _check_seat(when: String) -> void:
	var rig := world.player.rig
	var head := rig.transform * rig.camera.transform
	var eye := world.cars[0].spec.eye
	check(head.origin.distance_to(eye) < 0.02,
			"%s: the head is at the eye, %.2f m off" % [when, head.origin.distance_to(eye)])
	check((-head.basis.z).angle_to(Vector3.FORWARD) < 0.05, "%s: looking ahead" % when)


## Every text on a panel is near enough the middle of the view and at least a degree tall.
func _check_panel(panel: Node3D, what: String) -> void:
	check(panel.visible, "%s is up" % what)
	var eye := world.cars[0].spec.eye
	var car := world.cars[0].global_transform.affine_inverse()
	var smallest := 90.0
	var widest := 0.0
	for label: Label3D in panel.find_children("*", "Label3D", false, false):
		if not label.visible or label.text == "":
			continue
		var at := car * label.global_position - eye
		var height := label.font_size * label.pixel_size * panel.scale.y
		smallest = minf(smallest, rad_to_deg(height / at.length()))
		widest = maxf(widest, rad_to_deg(Vector3.FORWARD.angle_to(at)))
		check(at.length() > 0.5, "%s: %.2f m is too close" % [what, at.length()])
	check(smallest >= 1.0, "%s: text %.2f degrees tall" % [what, smallest])
	check(widest < COMFORT, "%s: text %.0f degrees off centre" % [what, widest])
