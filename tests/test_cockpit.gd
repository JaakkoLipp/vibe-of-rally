extends TestCase
## The cockpits: where things are for the hands and eyes, how much they cost, and that the live parts
## show what the car and the controls say.

const NAMES: PackedStringArray = ["coupe", "hatch", "turbo"]

var car: Car
var controls: CockpitControls
var cockpit: Cockpit


static func _spec(variant: int) -> CarSpec:
	var spec: CarSpec = load("res://data/cars/coupe.tres").duplicate()
	spec.cockpit = variant
	if variant == 1:
		spec.body_size = Vector3(1.58, 1.34, 3.55)
		spec.wheelbase = 2.28
	elif variant == 2:
		spec.body_size = Vector3(1.76, 1.36, 4.15)
		spec.wheelbase = 2.52
		spec.lever = CarSpec.Lever.SEQUENTIAL
		spec.redline = 7000.0
	return spec


func _start(variant: int) -> void:
	car = Car.new()
	car.spec = _spec(variant)
	car.ground = Ground.new(load("res://data/surfaces/tarmac.tres"), 0.0)
	tree.root.add_child(car)
	car.input.auto_clutch = true
	car.reset_to(Transform3D.IDENTITY)
	controls = CockpitControls.new()
	controls.setup(car, Cockpit.layout_for(car.spec))
	cockpit = Cockpit.new()
	car.add_child(cockpit)
	cockpit.setup(car, controls, variant)


func _stop() -> void:
	car.free()


func test_layout_fits_a_driver() -> void:
	for v in 3:
		var spec := _spec(v)
		var l := Cockpit.layout_for(spec)
		var what := NAMES[v]
		var from_eye := l.wheel_centre - spec.eye
		check(-from_eye.z >= 0.42 and -from_eye.z <= 0.50, what + ": wheel distance")
		check(-from_eye.y >= 0.30 and -from_eye.y <= 0.36, what + ": wheel height")
		check(l.wheel_radius >= 0.165 and l.wheel_radius <= 0.185, what + ": rim radius")
		check(l.wheel_lean >= 20.0 and l.wheel_lean <= 28.0, what + ": wheel lean")
		var knob := l.knob_point(Vector2.ZERO)
		var right := knob.x - l.wheel_centre.x
		check(right >= 0.30 and right <= 0.36, what + ": lever right of the wheel, %.3f" % right)
		var under: float = knob.y - l.rim_point(-PI / 2.0).y
		check(under <= 0.02 and under >= -0.08, what + ": knob near the lower rim, %.3f" % under)
		var apart := Vector2(l.brake_base.x - l.shifter_base.x, l.brake_base.z - l.shifter_base.z).length()
		check(apart >= 0.10 and apart <= 0.14, what + ": levers side by side, %.3f" % apart)
		var shoulder := spec.eye + Vector3(0.18, -0.22, 0.05)
		check(knob.distance_to(shoulder) < 0.62, what + ": knob in reach")
		check(l.brake_point(0.0).distance_to(shoulder) < 0.62, what + ": handbrake in reach")
		var shape := Cockpit.cabin(spec)
		check(shape.sill_y < spec.eye.y, what + ": sill below the eye")
		var road: float = spec.eye.y * (spec.eye.z - shape.screen_base_z) / (spec.eye.y - shape.sill_y)
		check(road <= 6.0, what + ": road seen from %.1f m" % road)


## The same for every car as it ships, with its own eye point and body.
func test_every_car_fits_a_driver() -> void:
	for id in Settings.car_ids():
		var spec: CarSpec = load("res://data/cars/%s.tres" % id)
		var l := Cockpit.layout_for(spec)
		var shoulder := spec.eye + Vector3(0.18, -0.22, 0.05)
		check(l.knob_point(Vector2.ZERO).distance_to(shoulder) < 0.62, "%s: knob in reach" % id)
		check(l.brake_point(0.0).distance_to(shoulder) < 0.62, "%s: handbrake in reach" % id)
		var shape := Cockpit.cabin(spec)
		check(shape.sill_y < spec.eye.y, "%s: sill below the eye" % id)
		# The H gate lies 15 cm up the lever; the tunnel under it is 16 cm high.
		if spec.lever == CarSpec.Lever.H_PATTERN:
			check(l.shifter_base.y + 0.15 > shape.floor_y + 0.164, "%s: gate plate clear of the tunnel" % id)
		check(l.shifter_base.y > shape.floor_y - 0.01, "%s: lever stands on the floor, %.2f" % [id, l.shifter_base.y])
		var road: float = spec.eye.y * (spec.eye.z - shape.screen_base_z) / (spec.eye.y - shape.sill_y)
		check(road <= 6.0, "%s: road seen from %.1f m" % [id, road])


## Cars that share one of the three interiors still look different from the seat.
func test_every_car_is_trimmed_its_own_way() -> void:
	var looks := {}
	var badges := {}
	for id in Settings.car_ids():
		var spec: CarSpec = load("res://data/cars/%s.tres" % id)
		var parts := CockpitParts.new(spec, Cockpit.layout_for(spec), Cockpit.cabin(spec), 0)
		var still := parts.build().surface_get_arrays(0)
		var wheel := parts.wheel_mesh().surface_get_arrays(0)
		check((still[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 < 26000, "%s: cost" % id)
		# The palette points used, whatever shape the cabin is.
		var colours := {}
		for uv: Vector2 in still[Mesh.ARRAY_TEX_UV]:
			colours[uv] = true
		var used := colours.keys()
		used.sort()
		looks[hash(used)] = id
		badges[hash(wheel[Mesh.ARRAY_VERTEX])] = id
	check(looks.size() == Settings.car_ids().size(), "%d colour schemes for %d cars" % [looks.size(), Settings.car_ids().size()])
	check(badges.size() == Settings.car_ids().size(), "%d wheels for %d cars" % [badges.size(), Settings.car_ids().size()])


## The name on the race wheel's hub is in front of everything that stays put.
func test_the_badge_can_be_read() -> void:
	for id in Settings.car_ids():
		var spec: CarSpec = load("res://data/cars/%s.tres" % id)
		if spec.cockpit != CockpitParts.RACE:
			continue
		var l := Cockpit.layout_for(spec)
		var arrays := CockpitParts.new(spec, l, Cockpit.cabin(spec), 0).build().surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var hidden := 0
		for x: float in [-0.012, 0.0, 0.012]:
			var badge := l.wheel_centre + l.wheel_basis() * Vector3(x, 0.0, -0.0515)
			for i in range(0, index.size(), 3):
				if Geometry3D.segment_intersects_triangle(spec.eye, badge, points[index[i]], points[index[i + 1]],
						points[index[i + 2]]) != null:
					hidden += 1
					break
		check(hidden == 0, "%s: badge hidden at %d of 3 points" % [id, hidden])


func test_cabin_has_every_key() -> void:
	var shape := Cockpit.cabin(_spec(0))
	for key: String in ["glass_half_width", "sill_y", "roof_y", "pillar_z", "screen_base_z", "screen_top_z",
			"rear_top_z", "rear_base_z", "screen_half_width_base", "screen_half_width_top", "floor_y", "dash_z"]:
		check(shape.has(key), "cabin lacks " + key)


func test_knob_and_handbrake_stay_apart() -> void:
	for v in 3:
		var l := Cockpit.layout_for(_spec(v))
		var closest := INF
		for x in 9:
			for y in 9:
				for pull in 9:
					var knob := l.knob_point(Vector2(x / 4.0 - 1.0, y / 4.0 - 1.0))
					closest = minf(closest, knob.distance_to(l.brake_point(pull / 8.0)))
		check(closest >= 0.17, "%s: knob to grip %.3f" % [NAMES[v], closest])


func test_cost() -> void:
	for v in 3:
		_start(v)
		var still: ArrayMesh = cockpit.body.mesh
		check(still.get_surface_count() == 1, NAMES[v] + ": one surface")
		var count: int = still.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		check(count < 26000, "%s: %d static triangles" % [NAMES[v], count])
		var total := 0
		var meshes := 0
		for child in cockpit.get_children():
			if child is MeshInstance3D and child.visible:
				meshes += 1
				total += child.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		note("%s: %d static, %d in all, %d visible meshes" % [NAMES[v], count, total, meshes])
		check(meshes <= 16, NAMES[v] + ": draw calls")
		_stop()


func test_dials_show_through_the_wheel() -> void:
	for v in 3:
		_start(v)
		var l := controls.layout
		var normal := l.wheel_basis().z
		for name: StringName in [&"tach", &"speed"]:
			var dial: Vector3 = cockpit._needles[name].frame.origin
			var ray := dial - car.spec.eye
			var t := (l.wheel_centre - car.spec.eye).dot(normal) / ray.dot(normal)
			var hit := l.wheel_basis().inverse() * (car.spec.eye + ray * t - l.wheel_centre)
			check(Vector2(hit.x, hit.y).length() < l.wheel_radius - l.rim_thickness and hit.y > 0.0,
					"%s: %s hidden by the wheel, %s" % [NAMES[v], name, hit])
		_stop()


func test_needles_follow_the_car() -> void:
	for v in 3:
		_start(v)
		car.engine_omega = 4000.0 / Car.RPM
		car.local_velocity = Vector3(0.0, 0.0, -100.0 / 3.6)
		cockpit._process(5.0)
		near(cockpit.needle_angle(&"tach"), Cockpit.dial_angle(4000.0, cockpit.dial_full(&"tach")), 0.5,
				NAMES[v] + " tach")
		near(cockpit.needle_angle(&"speed"), Cockpit.dial_angle(100.0, cockpit.dial_full(&"speed")), 0.5,
				NAMES[v] + " speed")
		check(cockpit.dial_full(&"tach") > car.spec.redline, NAMES[v] + ": dial reaches past the redline")
		check(cockpit.has_needle(&"boost") == (v == 2), NAMES[v] + ": boost gauge")
		if v == 2:
			car.engine.boost = 0.5
			cockpit._process(5.0)
			near(cockpit.needle_angle(&"boost"), 90.0, 0.5, "half boost points up")
		_stop()
	near(Cockpit.dial_angle(0.0, 8000.0), 225.0, 0.001, "zero")
	near(Cockpit.dial_angle(8000.0, 8000.0), -45.0, 0.001, "full")


func test_lamps() -> void:
	_start(2)
	car.engine_omega = 3000.0 / Car.RPM
	cockpit._process(0.01)
	check(not cockpit.lamp_on(&"oil") and not cockpit.lamp_on(&"shift") and not cockpit.lamp_on(&"handbrake"),
			"all dark while driving")
	car.engine_omega = (car.spec.redline - 100.0) / Car.RPM
	controls.handbrake = 1.0
	cockpit._process(0.01)
	check(cockpit.lamp_on(&"shift"), "shift light near the redline")
	check(cockpit.lamp_on(&"handbrake"), "handbrake lamp")
	car.engine.running = false
	cockpit._process(0.01)
	check(cockpit.lamp_on(&"oil") and cockpit.lamp_on(&"battery"), "stalled")
	car.gear = 3
	cockpit._process(0.01)
	check(cockpit.gear_label.text == "3", "gear display")
	_stop()


func test_controls_move_the_parts() -> void:
	for v in 3:
		_start(v)
		var l := controls.layout
		for angle: float in [-4.0, -1.0, 0.0, 0.7, 3.5]:
			controls.wheel.angle = angle
			cockpit._process(0.001)
			var spoke := cockpit.wheel_node.transform * Vector3(l.wheel_radius, 0.0, 0.0)
			near(spoke.distance_to(l.rim_point(angle)), 0.0, 0.0001, NAMES[v] + " wheel")
		for knob: Vector2 in [Vector2.ZERO, Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(0.0, 0.6)]:
			controls.gate.knob = knob
			cockpit._process(0.001)
			var top := cockpit.lever_node.transform * Vector3(0.0, l.shifter_height, 0.0)
			near(top.distance_to(l.knob_point(knob)), 0.0, 0.0001, NAMES[v] + " lever")
		for pull: float in [0.0, 0.4, 1.0]:
			controls.handbrake = pull
			cockpit._process(0.001)
			var grip := cockpit.brake_node.transform * Vector3(0.0, l.brake_length * 0.9, 0.0)
			near(grip.distance_to(l.brake_point(pull)), 0.0, 0.0001, NAMES[v] + " handbrake")
		car.input.brake = 1.0
		cockpit._process(0.001)
		check(cockpit.pedals[1].rotation.x > 0.1 and is_zero_approx(cockpit.pedals[0].rotation.x), NAMES[v] + " pedals")
		_stop()


func test_every_gear_is_reachable_by_hand() -> void:
	for v in 3:
		_start(v)
		var l := controls.layout
		var idle := HandState.new()
		var hand := HandState.new()
		hand.tracked = true
		hand.position = l.knob_point(Vector2.ZERO)
		var move := func(knob: Vector2) -> void:
			hand.position = l.knob_point(knob)
			controls.update(idle, hand, 0.01)
		check(controls.reachable(hand.position) == CockpitControls.SHIFTER, NAMES[v] + ": knob grabs the lever")
		check(controls.reachable(l.brake_point(0.0)) == CockpitControls.HANDBRAKE, NAMES[v] + ": grip grabs the brake")
		controls.update(idle, hand, 0.01)
		hand.grip = 1.0
		controls.update(idle, hand, 0.01)
		if car.spec.lever == CarSpec.Lever.SEQUENTIAL:
			for g in car.spec.top_gear():
				move.call(Vector2(0.0, -1.0))
				check(controls.gate.gear == g + 1, "%s: up to %d" % [NAMES[v], g + 1])
				move.call(Vector2.ZERO)
			for g in car.spec.top_gear() + 1:
				move.call(Vector2(0.0, 1.0))
				move.call(Vector2.ZERO)
			check(controls.gate.gear == -1, NAMES[v] + ": down to reverse")
		else:
			for g: int in [1, 2, 3, 4, 5, -1]:
				var slot := ShiftGate.slot(g)
				move.call(Vector2(controls.gate.knob.x, 0.0))
				move.call(Vector2(slot.x, 0.0))
				move.call(slot)
				check(controls.gate.gear == g, "%s: gear %d, got %d" % [NAMES[v], g, controls.gate.gear])
				check(hand.position.distance_to(controls.hold_point(CockpitControls.RIGHT)) < 0.01, NAMES[v] + ": hand stays on")
		_stop()


func test_board_updates() -> void:
	_start(0)
	cockpit.set_board(PackedStringArray(["LAP 1/3", "POS 2/6", "0:12.34"]))
	check(cockpit.board.text == "LAP 1/3\nPOS 2/6\n0:12.34", "board shows three lines")
	cockpit.set_board(PackedStringArray(["LAP 2/3", "POS 1/6", "1:02.00"]))
	check(cockpit.board.text.begins_with("LAP 2/3"), "board changes")
	_stop()
