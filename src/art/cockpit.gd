class_name Cockpit
extends Node3D
## The player's cockpit, a child of the car: one static mesh for the cabin plus the few parts that move.
## It sits in car space, so `CockpitLayout` positions are used directly.

const BODY_SCRIPT := "res://src/art/car_body.gd"
## Where the wheel is, seen from the driver's eye.
const WHEEL_FROM_EYE := Vector3(0.0, -0.33, -0.46)
## Needle sweep in degrees, counter-clockwise from the right: zero is bottom left.
const SWEEP := Vector2(225.0, -45.0)

## 0 = full sun, 1 = shadow. The lead sets it every frame from the scenery.
var shade := 0.0

var car: Car
var controls: CockpitControls
var layout: CockpitLayout
var shape := {}

var body: MeshInstance3D
var wheel_node: MeshInstance3D
var lever_node: MeshInstance3D
var brake_node: MeshInstance3D
## Throttle, brake, clutch.
var pedals: Array[Node3D] = []
var board: Label3D
## Where the pace sign stands: on the dash, facing the driver.
var sign_frame := Transform3D.IDENTITY
var gear_label: Label3D

var _needles := {}
var _lamps := {}
var _board_lines := PackedStringArray()
var _gear_shown := 99
var _fuel := 0.78
var _temp := 0.2


static func layout_for(spec: CarSpec) -> CockpitLayout:
	var l := CockpitLayout.new()
	var eye := spec.eye
	l.wheel_centre = eye + WHEEL_FROM_EYE
	l.wheel_lean = [24.0, 22.0, 22.0][clampi(spec.cockpit, 0, 2)]
	l.wheel_radius = [0.175, 0.182, 0.170][clampi(spec.cockpit, 0, 2)]
	l.rim_thickness = [0.015, 0.019, 0.017][clampi(spec.cockpit, 0, 2)]
	var w := l.wheel_centre
	if spec.lever == CarSpec.Lever.SEQUENTIAL:
		# A tall lever right beside the wheel.
		l.shifter_base = Vector3(w.x + 0.31, eye.y - 0.86, w.z + 0.10)
		l.shifter_height = 0.38
		l.shifter_throw = Vector2(0.03, 0.065)
		l.brake_base = Vector3(l.shifter_base.x + 0.135, eye.y - 0.70, w.z + 0.13)
	else:
		l.shifter_base = Vector3(w.x + 0.33, eye.y - 0.78, w.z + 0.16)
		l.shifter_height = 0.28
		l.shifter_throw = Vector2(0.045, 0.055)
		l.brake_base = Vector3(l.shifter_base.x + 0.13, eye.y - 0.70, w.z + 0.19)
	# A tall hydraulic handbrake: its grip stands well above the gear knob, so a hand can tell them apart.
	l.brake_length = 0.40
	l.brake_angles = Vector2(78.0, 102.0)
	return l


## The inside of the body, same keys as CarBody.cabin_shape. The body's own numbers win when it has them.
static func cabin(spec: CarSpec) -> Dictionary:
	var size := spec.body_size
	var half := size.x * 0.5 - 0.17
	var screen := -spec.wheelbase / 3.0
	var hatch := spec.cockpit == 1
	var out := {
		glass_half_width = half,
		sill_y = minf(size.y * 0.67, spec.eye.y - 0.235),
		roof_y = size.y - 0.07,
		pillar_z = spec.eye.z + 0.24,
		screen_base_z = screen,
		screen_top_z = screen + 0.58,
		rear_top_z = spec.wheelbase * (0.55 if hatch else 0.354),
		rear_base_z = spec.wheelbase * (0.68 if hatch else 0.5625),
		screen_half_width_base = half - 0.02,
		screen_half_width_top = half - 0.09,
		floor_y = 0.22,
		dash_z = screen + 0.40,
	}
	if ResourceLoader.exists(BODY_SCRIPT):
		var script := load(BODY_SCRIPT) as GDScript
		if script != null and script.can_instantiate() and _has_static(script, "cabin_shape"):
			var theirs: Variant = script.call("cabin_shape", spec)
			if theirs is Dictionary:
				out.merge(theirs, true)
	return out


static func _has_static(script: GDScript, method: String) -> bool:
	for m in script.get_script_method_list():
		if m.name == method and m.flags & METHOD_FLAG_STATIC:
			return true
	return false


## Needle angle in degrees for a value on a dial from 0 to `full`.
static func dial_angle(value: float, full: float) -> float:
	return lerpf(SWEEP.x, SWEEP.y, clampf(value / full, -0.02, 1.03))


func setup(for_car: Car, with_controls: CockpitControls, livery: int) -> void:
	car = for_car
	controls = with_controls
	layout = controls.layout if controls.layout != null else layout_for(car.spec)
	shape = cabin(car.spec)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# The light on the cockpit follows the car, also when the car is put on the grid behind the menu.
	process_mode = Node.PROCESS_MODE_ALWAYS

	var parts := CockpitParts.new(car.spec, layout, shape, livery)
	body = _part(parts.build())
	body.name = "Cabin"
	wheel_node = _part(parts.wheel_mesh())
	lever_node = _part(parts.lever_mesh())
	brake_node = _part(parts.brake_mesh())
	for k in 3:
		var pedal := _part(parts.pedal_mesh(k))
		pedal.position = parts.pedal_pivot(k)
		pedals.append(pedal)
	for name: StringName in parts.dials:
		var dial: Dictionary = parts.dials[name]
		var node := _part(parts.needle_mesh(dial.radius))
		_needles[name] = {node = node, frame = dial.frame, full = dial.full, value = 0.0}
		_set_needle(name, 0.0)
	for name: StringName in parts.lamps:
		var lamp: Dictionary = parts.lamps[name]
		var node := _part(parts.lamp_mesh(lamp.size, lamp.colour))
		node.transform = lamp.frame
		node.visible = false
		_lamps[name] = node

	sign_frame = parts.sign_frame
	board = _label(parts.board_frame, 0.0165, Palette.colour("screen_ink", 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	board.line_spacing = 2.0
	if not _board_lines.is_empty():
		board.text = "\n".join(_board_lines)
	if car.spec.cockpit == 2:
		gear_label = _label(parts.gear_frame, 0.034, Palette.colour("switch_amber", 1.0), HORIZONTAL_ALIGNMENT_CENTER)

	var material := Materials.cockpit()
	material.set_shader_parameter("cabin", Vector4(shape.glass_half_width, shape.sill_y, shape.roof_y, shape.pillar_z))
	material.set_shader_parameter("glass",
			Vector4(shape.screen_base_z, shape.screen_top_z, shape.rear_top_z, shape.rear_base_z))
	_process(0.0)


## Lap, position and time.
func set_board(lines: PackedStringArray) -> void:
	if lines == _board_lines:
		return
	_board_lines = lines.duplicate()
	if board != null:
		board.text = "\n".join(_board_lines)


## Where a needle stands now, degrees. Names: tach, speed, fuel, temp, oil, boost.
func needle_angle(name: StringName) -> float:
	return dial_angle(_needles[name].value, _needles[name].full)


func has_needle(name: StringName) -> bool:
	return _needles.has(name)


func dial_full(name: StringName) -> float:
	return _needles[name].full


## Names: shift, oil, battery, handbrake.
func lamp_on(name: StringName) -> bool:
	return _lamps.has(name) and _lamps[name].visible


func _process(dt: float) -> void:
	if car == null:
		return
	var running := car.engine.running
	var rpm := car.rpm
	if running:
		var goal := 0.5 + 0.22 * clampf(rpm / car.spec.redline - 0.5, 0.0, 0.5)
		_temp = move_toward(_temp, goal, dt * 0.006)
		_fuel = maxf(0.04, _fuel - dt * (0.00002 + 0.00008 * car.input.throttle))
	var smooth := 1.0 - exp(-dt * 22.0)
	_move_needle(&"tach", rpm, smooth)
	_move_needle(&"speed", car.kmh, smooth)
	var slow := 1.0 - exp(-dt * 3.0)
	_move_needle(&"fuel", _fuel, slow)
	_move_needle(&"temp", _temp, slow)
	_move_needle(&"oil", 0.3 + 0.5 * clampf(rpm / car.spec.redline, 0.0, 1.0) if running else 0.0, slow)
	_move_needle(&"boost", car.engine.boost, smooth)

	_lamp(&"shift", running and rpm > car.spec.redline - 450.0)
	_lamp(&"oil", not running)
	_lamp(&"battery", not running)
	_lamp(&"handbrake", controls.handbrake > 0.04 or car.input.handbrake > 0.04)

	# No smoothing: the rim has to stay under the hands.
	wheel_node.transform = Transform3D(layout.wheel_basis() * Basis(Vector3.BACK, controls.wheel.angle),
			layout.wheel_centre)
	var up := (layout.knob_point(controls.gate.knob) - layout.shifter_base).normalized()
	lever_node.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), layout.shifter_base)
	up = layout.brake_direction(controls.handbrake)
	brake_node.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), layout.brake_base)
	pedals[0].rotation.x = 0.30 * car.input.throttle
	pedals[1].rotation.x = 0.22 * car.input.brake
	pedals[2].rotation.x = 0.34 * car.input.clutch

	if gear_label != null and car.gear != _gear_shown:
		_gear_shown = car.gear
		gear_label.text = "R" if car.gear < 0 else ("N" if car.gear == 0 else str(car.gear))

	var material := Materials.cockpit()
	var at := car.get_global_transform_interpolated() if car.is_inside_tree() else car.transform
	material.set_shader_parameter("to_car", Projection(at.affine_inverse()))
	material.set_shader_parameter("sun_in_car", at.basis.inverse() * Materials.sun_direction())
	material.set_shader_parameter("shade", shade)


func _move_needle(name: StringName, target: float, weight: float) -> void:
	if _needles.has(name):
		_set_needle(name, lerpf(_needles[name].value, target, weight))


func _set_needle(name: StringName, value: float) -> void:
	var n: Dictionary = _needles[name]
	n.value = value
	var frame: Transform3D = n.frame
	n.node.transform = Transform3D(frame.basis * Basis(Vector3.BACK, deg_to_rad(dial_angle(value, n.full))),
			frame.origin)


func _lamp(name: StringName, on: bool) -> void:
	if _lamps.has(name):
		_lamps[name].visible = on


func _part(mesh: ArrayMesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Materials.cockpit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


func _label(frame: Transform3D, height: float, colour: Color, align: HorizontalAlignment) -> Label3D:
	var label := GameMenu.panel_label(height, colour, align)
	label.transform = frame
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(label)
	return label
