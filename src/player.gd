class_name Player
extends Node
## The person in the car: hands, pedals, gloves, cockpit and haptics. On a flat screen the keyboard takes over
## and the hands stay away.

signal menu_pressed
signal confirm_pressed
signal back_pressed

const NO_HAND := Transform3D(Basis.IDENTITY, Vector3(0.0, -50.0, 0.0))

var car: Car
var rig: PlayerRig
var cockpit: Cockpit
var controls := CockpitControls.new()
var haptics := Haptics.new()
var keyboard := KeyboardDriver.new()
var auto_shift := AutoShift.new()
var gloves: Array[Glove] = []
var vr := false
## Off while a menu is open: hands rest, pedals are up.
var driving := false:
	set(value):
		driving = value
		keyboard.enabled = value and not vr
		if not value and car != null:
			controls.suspend()
			car.input.throttle = 0.0
			car.input.brake = 0.0
			car.input.clutch = 0.0
			car.input.quick_handbrake = false

var _empty := HandState.new()
var _auto_gears := false
var _levels: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(for_car: Car, in_vr: bool) -> void:
	car = for_car
	vr = in_vr
	controls.setup(car, Cockpit.layout_for(car.spec))
	cockpit = Cockpit.new()
	cockpit.process_priority = 10
	car.add_child(cockpit)
	cockpit.setup(car, controls, 0)
	haptics.setup(car, controls)
	rig = PlayerRig.new()
	car.add_child(rig)
	rig.button_down.connect(_on_button.bind(true))
	rig.button_up.connect(_on_button.bind(false))
	add_child(keyboard)
	keyboard.setup(car)
	auto_shift.setup(car)
	keyboard.enabled = false
	if vr:
		for h in 2:
			var glove := Glove.new(h == 0)
			car.add_child(glove)
			gloves.append(glove)
	controls.gear_clicked.connect(func(h: int) -> void: haptics.click(h, 1.0))
	controls.grabbed.connect(func(h: int, _what: int) -> void: haptics.click(h, 0.45))
	_auto_gears = Settings.auto_gears
	apply_settings()
	rig.sit(car.spec.eye)


func apply_settings() -> void:
	controls.set_toggle_grip(Settings.grip_toggle)
	# A gearbox switched off while backing up must not keep the pedals swapped for later.
	if _auto_gears != Settings.auto_gears:
		_auto_gears = Settings.auto_gears
		auto_shift.setup(car)
	car.input.auto_clutch = Settings.auto_clutch or Settings.auto_gears
	car.steer_range = deg_to_rad(Settings.steering_range)


func recenter() -> void:
	rig.recenter(car.spec.eye)


func _process(dt: float) -> void:
	if car == null:
		return
	var left := rig.left if vr else _empty
	var right := rig.right if vr else _empty
	if driving and not get_tree().paused:
		controls.update(left, right, dt)
		if vr:
			var swap := Settings.auto_gears and auto_shift.swapped
			car.input.throttle = rig.brake if swap else rig.throttle
			car.input.brake = rig.throttle if swap else rig.brake
			car.input.clutch = rig.clutch
			haptics.update(dt)
			_levels[0] = haptics.level(0)
			_levels[1] = haptics.level(1)
			rig.play_haptics(_levels)
	if vr:
		_move_glove(0, left, dt)
		_move_glove(1, right, dt)


func _physics_process(dt: float) -> void:
	keyboard.swapped = Settings.auto_gears and auto_shift.swapped
	if driving and Settings.auto_gears and not get_tree().paused and car != null:
		auto_shift.update(dt)


func _move_glove(h: int, hand: HandState, dt: float) -> void:
	var glove := gloves[h]
	var what := controls.holding[h]
	var at := NO_HAND
	match what:
		CockpitControls.WHEEL:
			at = Glove.rim_transform(controls.layout, controls.wheel.rim_angle(h), h)
		CockpitControls.SHIFTER:
			# Palm on the knob, from above and behind.
			at = Transform3D(hand.basis, controls.hold_point(h))
		CockpitControls.HANDBRAKE:
			var up := controls.layout.brake_direction(controls.handbrake)
			at = Glove.hold_transform(controls.hold_point(h), up, Vector3(0.0, -0.2, 1.0))
		_:
			if hand.tracked:
				at = Transform3D(hand.basis, hand.position)
	glove.follow(at)
	glove.closed = move_toward(glove.closed, 1.0 if what != CockpitControls.NONE else hand.grip * 0.7, dt * 12.0)


func _on_button(button: PlayerRig.Btn, down: bool) -> void:
	match button:
		PlayerRig.Btn.A:
			car.input.quick_handbrake = down and driving
			if down:
				confirm_pressed.emit()
		PlayerRig.Btn.B:
			if down:
				back_pressed.emit()
		PlayerRig.Btn.VIEW:
			if down:
				recenter()
		PlayerRig.Btn.MENU:
			if down:
				menu_pressed.emit()
