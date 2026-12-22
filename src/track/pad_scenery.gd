class_name PadScenery
extends Node3D
## The test pad: a flat 400 m square with a 0-100 strip, a braking zone, a skid circle and a slalom.

const HALF := 220.0
const STRIP_X := -60.0
const CIRCLE := Vector3(60.0, 0.0, -40.0)
const CIRCLE_RADIUS := 30.0
const SLALOM := Vector3(-20.0, 0.0, 40.0)

var _dome: MeshInstance3D


static func start_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(STRIP_X, 0.0, 130.0))


func setup(winter: bool) -> void:
	_floor(winter)
	_marks()
	_edge()
	_cones()
	_dome = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 16
	_dome.mesh = ball
	_dome.material_override = Materials.sky()
	_dome.extra_cull_margin = 16000.0
	add_child(_dome)
	Materials.ground().set_shader_parameter("shadow_map", null)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)


func shade_at(_p: Vector3) -> float:
	return 0.0


func set_lights(_red: int, _green: bool) -> void:
	pass


func _show(b: MeshBuilder, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = b.commit()
	node.material_override = material
	add_child(node)


func _floor(winter: bool) -> void:
	# Slabs with small shade steps: the joints give a sense of speed.
	var b := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cell := 10.0
	var n := int(HALF * 2.0 / cell)
	for ix in n:
		for iz in n:
			var x := -HALF + ix * cell
			var z := -HALF + iz * cell
			b.paint("tarmac" if not winter else "gravel", 0.55 + rng.randf_range(-0.07, 0.07))
			b.quad(Vector3(x, 0.0, z + cell), Vector3(x + cell, 0.0, z + cell), Vector3(x + cell, 0.0, z), Vector3(x, 0.0, z))
			b.paint("tarmac" if not winter else "gravel_rut", 0.28)
			b.quad(Vector3(x, 0.004, z + 0.07), Vector3(x + cell, 0.004, z + 0.07), Vector3(x + cell, 0.004, z), Vector3(x, 0.004, z))
			if ix % 2 == 0:
				b.quad(Vector3(x, 0.004, z + cell), Vector3(x + 0.07, 0.004, z + cell), Vector3(x + 0.07, 0.004, z), Vector3(x, 0.004, z))
	_show(b, Materials.ground())


func _line(b: MeshBuilder, x: float, z: float, w: float, l: float) -> void:
	b.quad(Vector3(x - w * 0.5, 0.009, z + l * 0.5), Vector3(x + w * 0.5, 0.009, z + l * 0.5),
			Vector3(x + w * 0.5, 0.009, z - l * 0.5), Vector3(x - w * 0.5, 0.009, z - l * 0.5))


func _word(b: MeshBuilder, words: String, x: float, z: float, size: float) -> void:
	b.xf = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(x, 0.012, z))
	b.text(words, Vector3.ZERO, size)
	b.xf = Transform3D.IDENTITY


func _marks() -> void:
	var b := MeshBuilder.new()
	b.paint("line_white", 0.6)
	var start := start_pose().origin.z - 2.2
	# 0-100 strip with a mark every 25 m, then the braking zone.
	for side: float in [-5.0, 5.0]:
		_line(b, STRIP_X + side, start - 130.0, 0.18, 280.0)
	_line(b, STRIP_X, start, 10.0, 0.5)
	for m in range(25, 251, 25):
		_line(b, STRIP_X, start - m, 10.0, 0.14)
		_word(b, str(m), STRIP_X + 7.6, start - m, 1.3)
	_word(b, "0-100", STRIP_X - 9.5, start, 2.0)
	b.paint("curb_red", 0.6)
	_line(b, STRIP_X, start - 160.0, 10.0, 0.6)
	_word(b, "BRAKE", STRIP_X, start - 156.0, 1.8)
	# Skid circle.
	b.paint("line_white", 0.6)
	for ring_radius: float in [CIRCLE_RADIUS - 4.0, CIRCLE_RADIUS + 4.0]:
		for s in 96:
			var a0 := TAU * s / 96.0
			var a1 := TAU * (s + 1) / 96.0
			var p0 := Vector3(cos(a0), 0.0, -sin(a0))
			var p1 := Vector3(cos(a1), 0.0, -sin(a1))
			var at := CIRCLE + Vector3.UP * 0.009
			b.quad(at + p0 * ring_radius, at + p0 * (ring_radius + 0.2), at + p1 * (ring_radius + 0.2), at + p1 * ring_radius)
	_word(b, "R 30", CIRCLE.x, CIRCLE.z, 3.0)
	_show(b, Materials.ground())


func _edge() -> void:
	var b := MeshBuilder.new()
	b.smooth = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# Hay bales round the pad, hills behind them.
	for k in 44:
		var t := -HALF + 10.0 + k * 10.0
		for place in [Vector3(t, 0.0, -HALF + 4.0), Vector3(t, 0.0, HALF - 4.0), Vector3(-HALF + 4.0, 0.0, t), Vector3(HALF - 4.0, 0.0, t)]:
			b.paint("hay", rng.randf_range(0.35, 0.7))
			b.place(place, Basis(Vector3.UP, rng.randf_range(-0.2, 0.2) + (PI * 0.5 if absf(place.x) > HALF - 5.0 else 0.0)))
			b.box(Vector3(2.2, 0.9, 1.0), Vector3(0.0, 0.45, 0.0), 0.08)
	b.xf = Transform3D.IDENTITY
	for layer in 2:
		var radius := 330.0 + layer * 170.0
		var row: StringName = &"hill" if layer == 0 else &"hill_far"
		var tops: PackedVector3Array = []
		for s in 60:
			var a := TAU * s / 60.0
			tops.append(Vector3(cos(a) * radius, 16.0 + layer * 26.0 + rng.randf_range(-7.0, 12.0), -sin(a) * radius))
		for s in 60:
			var p := tops[s]
			var q := tops[(s + 1) % 60]
			b.paint(row, rng.randf_range(0.35, 0.65))
			b.quad(Vector3(q.x, -2.0, q.z), Vector3(p.x, -2.0, p.z), p, q)
	_show(b, Materials.world())


func _cones() -> void:
	var b := MeshBuilder.new()
	b.paint("curb_red", 0.7)
	b.box(Vector3(0.36, 0.05, 0.36), Vector3(0.0, 0.025, 0.0), 0.01)
	b.rod(Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.62, 0.0), 0.14, 0.03, 10)
	b.paint("line_white", 0.8)
	b.rod(Vector3(0.0, 0.26, 0.0), Vector3(0.0, 0.40, 0.0), 0.106, 0.079, 10, false, false)
	var mesh := b.commit()
	var shape := CylinderShape3D.new()
	shape.radius = 0.17
	shape.height = 0.6
	for k in 10:
		var cone := RigidBody3D.new()
		cone.mass = 2.5
		cone.collision_layer = 4
		cone.collision_mask = 1 | 2 | 4
		var skin := MeshInstance3D.new()
		skin.mesh = mesh
		skin.material_override = Materials.world()
		skin.position.y = -0.3
		var solid := CollisionShape3D.new()
		solid.shape = shape
		cone.add_child(skin)
		cone.add_child(solid)
		cone.position = SLALOM + Vector3(0.0, 0.3, 70.0 - k * 16.0)
		cone.sleeping = true
		add_child(cone)


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_dome.global_position = camera.global_position
