extends TestCase
## The whole driving school played through: simulated hands in VR, plain key values on the flat screen.

const L := 0
const R := 1

var car: Car
var player: Player
var rig: PlayerRig
var school: School
var panel: MessagePanel
var world: Node3D
var ended := 0
var typist: Typist
## Every different text the panel has shown.
var said: PackedStringArray = []


## Holds keys down, at the point in the frame where the game reads them.
class Typist extends Node:
	var keyboard: KeyboardDriver
	## throttle, brake, steer, handbrake
	var held: Array = [false, false, 0.0, false]

	func _init() -> void:
		process_priority = 100

	func _process(dt: float) -> void:
		keyboard.drive(dt, held[0], held[1], held[2], held[3], false)


func test_vr_coupe_whole_school() -> void:
	await _play_vr(&"coupe")


func test_vr_turbo_whole_school() -> void:
	await _play_vr(&"turbo")


func test_keyboard_hatch_whole_school() -> void:
	await _sit_in(&"hatch", false)
	check(car.input.auto_clutch and school.lesson_count() == 7, "seven lessons on keys, got %d" % school.lesson_count())
	await _lesson(School.Step.FIRST)
	player.keyboard.shift(1)
	await _lesson(School.Step.AWAY)
	await _keys(2.5, true)
	await _lesson(School.Step.STEER)
	await _keys(4.0, true, false, 1.0)
	await _lesson(School.Step.SECOND)
	player.keyboard.shift(1)
	await _keys(1.0, true)
	await _lesson(School.Step.STOP)
	await _keys(1.5, true)
	await _keys(5.0, false, true)
	await _lesson(School.Step.HANDBRAKE)
	player.keyboard.shift(-1)
	await _keys(3.0, true)
	await _keys(0.7, false, false, 1.0, true)
	await _lesson(School.Step.REVERSE)
	await _keys(4.0, false, true)
	player.keyboard.shift(-1)
	player.keyboard.shift(-1)
	await _keys(2.5, true)
	await _finish("hatch keys")


func test_stall_goes_back() -> void:
	await _sit_in(&"coupe", true)
	await _take_wheel()
	await _lesson(School.Step.CLUTCH)
	rig.clutch = 1.0
	await _seconds(1.5)
	await _lesson(School.Step.FIRST)
	await _shift(1)
	await _seconds(1.2)
	await _lesson(School.Step.AWAY)
	# Dumps the clutch without throttle.
	rig.clutch = 0.0
	var seen := false
	for i in 240:
		await _frames(1)
		seen = seen or school.text.begins_with("Stalled")
	check(seen, "the stall is explained")
	rig.clutch = 1.0
	await _seconds(2.5)
	check(car.engine.running, "engine restarts")
	await _lesson(School.Step.AWAY)
	check(school.text.contains("3 / 9") == false and school.text.contains("4 / 9"), "back to pulling away: " + school.text)
	await _leave()


func test_let_go_hint_and_put_back() -> void:
	await _sit_in(&"coupe", true)
	await _lesson(School.Step.WHEEL)
	check(school.guide.visible and school.guide.mesh.get_surface_count() == 1, "rings on the wheel, one surface")
	await _seconds(21.0)
	check(school.text.contains("glowing rings"), "a fuller hint after 20 s: " + school.text)
	await _take_wheel()
	await _lesson(School.Step.CLUTCH)
	rig.left.grip = 0.0
	rig.right.grip = 0.0
	await _seconds(1.2)
	await _lesson(School.Step.WHEEL)
	await _take_wheel()
	await _lesson(School.Step.CLUTCH)
	rig.clutch = 1.0
	await _seconds(1.5)
	await _lesson(School.Step.FIRST)
	check(school.guide.kind == SchoolGuide.LEVER, "arrow at the lever")
	rig.clutch = 0.0
	await _seconds(1.2)
	await _lesson(School.Step.CLUTCH)

	# Paused: hands off, nothing moves on. The panel comes back afterwards.
	tree.paused = true
	player.driving = false
	panel.hide_text()
	await _seconds(2.0)
	check(school.step == School.Step.CLUTCH and not panel.visible, "quiet behind the menu")
	tree.paused = false
	player.driving = true
	rig.left.grip = 0.0
	rig.right.grip = 0.0
	await _seconds(1.5)
	check(panel.visible and school.is_running(), "panel back after the pause")
	car.reset_to(Transform3D(Basis(Vector3.UP, 2.5), Vector3(30.0, 0.0, 5.0)))
	await _seconds(1.0)
	check(school.is_running() and school.step == School.Step.WHEEL, "survives being put back")
	await _leave()


func test_later_thing_first_and_stop_in_the_middle() -> void:
	await _sit_in(&"hatch", false)
	await _lesson(School.Step.FIRST)
	# Straight off in first and round a bend: several lessons at once.
	player.keyboard.shift(1)
	await _keys(6.0, true, false, 1.0)
	await _seconds(1.5)
	await _lesson(School.Step.SECOND)
	# A handbrake turn before second gear counts, and second gear is still taught.
	await _keys(0.8, false, false, 1.0, true)
	await _seconds(1.5)
	await _lesson(School.Step.SECOND)
	player.keyboard.shift(1)
	await _keys(1.0, true)
	await _seconds(1.0)
	await _lesson(School.Step.STOP)
	await _keys(1.0, true)
	await _keys(5.0, false, true)
	await _seconds(1.5)
	await _lesson(School.Step.REVERSE)
	school.stop()
	check(not school.is_running() and not panel.visible, "stop takes the panel down")
	await _seconds(5.0)
	check(ended == 0 and not panel.visible, "stopped school stays quiet")
	school.stop()
	school.start()
	await _seconds(0.5)
	await _lesson(School.Step.FIRST)
	await _leave()


func test_auto_clutch_leaves_the_clutch_out() -> void:
	await _sit_in(&"turbo", true)
	car.input.auto_clutch = true
	check(school.lesson_count() == 8, "eight lessons with auto clutch, got %d" % school.lesson_count())
	await _take_wheel()
	await _lesson(School.Step.FIRST)
	check(not school.text.to_lower().contains("clutch"), "no clutch: " + school.text)
	await _leave()


func test_every_text_is_short() -> void:
	for vr: bool in [true, false]:
		for id: StringName in [&"coupe", &"turbo"]:
			await _sit_in(id, vr)
			for auto: bool in [false, true]:
				car.input.auto_clutch = auto
				for s in School.Step.DONE:
					school.step = s as School.Step
					for hint: bool in [false, true]:
						for moving: float in [0.0, 8.0]:
							car.local_velocity.z = -moving
							for gear: int in [-1, 0, 2]:
								car.gear = gear
								school._on_step = 25.0 if hint else 0.0
								for line in school._instruction().split("\n"):
									check(line.length() <= 45, "%d chars: %s" % [line.length(), line])
			await _leave()


# --- Playing -------------------------------------------------------------------------------------

func _play_vr(id: StringName) -> void:
	await _sit_in(id, true)
	var sequential := car.spec.lever == CarSpec.Lever.SEQUENTIAL
	var layout := player.controls.layout
	check(school.lesson_count() == 9, "nine lessons with a clutch")
	await _lesson(School.Step.WHEEL)
	await _take_wheel()
	await _lesson(School.Step.CLUTCH)
	rig.clutch = 1.0
	await _seconds(1.5)
	await _lesson(School.Step.FIRST)
	rig.right.grip = 0.0
	await _frames(10)
	await _shift(1)
	await _seconds(1.2)
	await _lesson(School.Step.AWAY)
	rig.throttle = 0.6
	await _clutch_up()
	await _seconds(1.5)
	rig.right.grip = 0.0
	await _lesson(School.Step.STEER)
	rig.throttle = 0.35
	for i in 480:
		_hand(L, layout.rim_point(PI + minf(i * 0.012, 1.6)), 1.0)
		await _frames(1)
	for i in 120:
		_hand(L, layout.rim_point(PI + 1.6 - i * 1.6 / 119.0), 1.0)
		await _frames(1)
	await _lesson(School.Step.SECOND)
	rig.throttle = 0.0
	rig.clutch = 1.0
	await _frames(10)
	await _shift(2)
	await _seconds(0.5)
	rig.throttle = 0.5
	await _clutch_up()
	await _seconds(1.0)
	await _lesson(School.Step.STOP)
	rig.throttle = 0.0
	rig.clutch = 1.0
	rig.brake = 1.0
	await _seconds(5.0)
	rig.brake = 0.0
	await _lesson(School.Step.HANDBRAKE)
	rig.right.grip = 0.0
	await _frames(10)
	await _shift(1)
	rig.throttle = 0.7
	await _clutch_up()
	await _seconds(3.0)
	rig.throttle = 0.0
	rig.clutch = 1.0
	player._on_button(PlayerRig.Btn.A, true)
	await _seconds(0.5)
	player._on_button(PlayerRig.Btn.A, false)
	await _seconds(1.2)
	await _lesson(School.Step.REVERSE)
	rig.brake = 1.0
	await _seconds(4.0)
	rig.brake = 0.0
	rig.right.grip = 0.0
	await _frames(10)
	if sequential:
		for i in 4:
			if car.gear >= 0:
				await _shift(car.gear - 1)
				rig.right.grip = 0.0
				await _frames(20)
	else:
		await _shift(-1)
	check(car.gear == -1, "reverse selected (%d)" % car.gear)
	rig.throttle = 0.4
	await _clutch_up()
	await _seconds(2.0)
	rig.throttle = 0.0
	await _finish("%s VR" % id)


func test_keyboard_automatic_whole_school() -> void:
	await _sit_in(&"coupe", false, true)
	check(school.lesson_count() == 5, "no gear lessons with automatic gears, got %d" % school.lesson_count())
	await _lesson(School.Step.AWAY)
	await _keys(2.5, true)
	await _lesson(School.Step.STEER)
	await _keys(5.0, true, false, 1.0)
	await _lesson(School.Step.STOP)
	await _keys(1.5, true)
	await _keys(5.0, false, true)
	await _lesson(School.Step.HANDBRAKE)
	await _keys(4.0, true)
	await _keys(0.7, false, false, 1.0, true)
	await _lesson(School.Step.REVERSE)
	# The same key stops the car and then backs it up.
	await _keys(9.0, false, true)
	await _finish("coupe automatic")
	for line in said:
		check(not line.contains("gear") and not line.contains("Tap"), "nothing about gears: %s" % line)


func _finish(who: String) -> void:
	for i in 1200:
		if ended > 0:
			break
		await _frames(1)
	await _seconds(0.5)
	check(ended == 1, "%s: finished once (%d), at step %d: %s" % [who, ended, school.step, school.text])
	check(not school.is_running() and not panel.visible and school.guide == null, "%s: cleaned up" % who)
	note("%s said:\n          %s" % [who, "\n          ".join(said).replace("\n\n", "\n")])
	await _leave()


func _lesson(s: int) -> void:
	# Past the "Good" of the one before.
	for i in 180:
		if school.step == s and school.text != "Good":
			break
		await _frames(1)
	check(school.step == s, "expected lesson %d, at %d: %s" % [s, school.step, school.text])


func _sit_in(id: StringName, vr: bool, automatic := false) -> void:
	Settings.reset()
	Settings.auto_gears = automatic
	# Keys have no analog clutch.
	Settings.auto_clutch = not vr
	ended = 0
	said.clear()
	world = Node3D.new()
	tree.root.add_child(world)
	car = Car.new()
	car.spec = load("res://data/cars/%s.tres" % id)
	car.ground = Ground.new(load("res://data/surfaces/tarmac.tres"))
	world.add_child(car)
	car.reset_to(Transform3D.IDENTITY)
	player = Player.new()
	world.add_child(player)
	player.setup(car, vr)
	rig = player.rig
	# The test plays the part of the headset, or of the keyboard.
	rig.set_process(false)
	rig.set_physics_process(false)
	player.keyboard.set_process(false)
	player.driving = true
	typist = null
	if not vr:
		typist = Typist.new()
		typist.keyboard = player.keyboard
		world.add_child(typist)
	panel = MessagePanel.new()
	car.add_child(panel)
	var sounds := UiSounds.new()
	world.add_child(sounds)
	school = School.new()
	world.add_child(school)
	school.finished.connect(func() -> void: ended += 1)
	school.setup(player, panel, sounds)
	school.start()
	await _frames(3)


func _leave() -> void:
	Settings.reset()
	school.stop()
	world.queue_free()
	await _frames(3)


func _take_wheel() -> void:
	var layout := player.controls.layout
	_hand(L, layout.rim_point(PI), 0.0)
	_hand(R, layout.rim_point(0.0), 0.0)
	await _frames(5)
	rig.left.grip = 1.0
	rig.right.grip = 1.0
	await _seconds(1.5)


func _clutch_up() -> void:
	for i in 180:
		rig.clutch = 1.0 - i / 179.0
		await _frames(1)


## Hand to the knob, squeeze, move it to the slot of gear g in small steps, as an arm would.
func _shift(g: int) -> void:
	var layout := player.controls.layout
	var gate := player.controls.gate
	_hand(R, layout.knob_point(gate.knob), 0.0)
	await _frames(4)
	rig.right.grip = 1.0
	await _frames(4)
	check(player.controls.holding[R] == CockpitControls.SHIFTER, "hand on the lever")
	var path: Array[Vector2] = []
	if car.spec.lever == CarSpec.Lever.SEQUENTIAL:
		path = [Vector2(0.0, -1.2 if g > car.gear else 1.2), Vector2.ZERO]
	else:
		var slot := ShiftGate.slot(g)
		path = [Vector2(gate.knob.x, 0.0), Vector2(slot.x, 0.0), Vector2(slot.x, slot.y * 1.2)]
	for to in path:
		var from := gate.knob
		for i in 14:
			_hand(R, layout.knob_point(from.lerp(to, (i + 1) / 14.0)), 1.0)
			await _frames(1)
		await _frames(6)


func _hand(h: int, at: Vector3, grip: float) -> void:
	var hand := rig.left if h == L else rig.right
	hand.tracked = true
	hand.position = at
	hand.grip = grip


func _keys(seconds: float, throttle := false, brake := false, steer := 0.0, handbrake := false) -> void:
	typist.held = [throttle, brake, steer, handbrake]
	await _seconds(seconds)
	typist.held = [false, false, 0.0, false]
	await _frames(2)


func _seconds(s: float) -> void:
	await _frames(int(s * 120.0))


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame
		_listen()


func _listen() -> void:
	if school != null and is_instance_valid(school) and school.text != "" \
			and (said.is_empty() or said[-1] != school.text):
		said.append(school.text)
