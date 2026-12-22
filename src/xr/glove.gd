class_name Glove
extends Node3D
## A driving glove in one mesh. Open and closed are two poses of the same triangles (a blend shape),
## so a moving hand costs one draw call and allocates nothing.
## Frame = OpenXR grip pose: the held bar lies along Z through the origin, the thumb end is -Z,
## the wrist is towards +Y and the back of a right hand faces +X (left hand: -X).

const BACK := Color(0.82, 0.19, 0.09)
const LEATHER := Color(0.34, 0.25, 0.19)
const TRIM := Color(0.93, 0.89, 0.80)
const LINING := Color(0.09, 0.07, 0.08)
## Fixed light baked into the colours, so the shape reads even on an unlit material.
const LIGHT := Vector3(0.35, 0.85, 0.40)

## 0 = open, 1 = wrapped round a rim or knob.
var closed := 0.0:
	set(value):
		closed = clampf(value, 0.0, 1.0)
		if _mesh_node != null and _mesh_node.mesh != null:
			_mesh_node.set_blend_shape_value(0, closed)
var material: Material:
	set(value):
		material = value
		if _mesh_node != null:
			_mesh_node.material_override = value
var is_left := false

var _mesh_node: MeshInstance3D
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()


func _init(left_hand := false) -> void:
	is_left = left_hand
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mesh_node = MeshInstance3D.new()
	add_child(_mesh_node)
	_mesh_node.mesh = _build_mesh()
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.vertex_color_use_as_albedo = true
	plain.vertex_color_is_srgb = true
	material = plain
	closed = 0.0


## Places the glove. `xform` is in the parent's space, as HandState positions are.
func follow(xform: Transform3D) -> void:
	transform = xform


## Grip transform for a hand holding a bar at `point`: `thumb` runs along the bar towards the
## thumb, `wrist` points from the bar towards the forearm.
static func hold_transform(point: Vector3, thumb: Vector3, wrist: Vector3) -> Transform3D:
	var z := -thumb.normalized()
	var y := (wrist - z * wrist.dot(z)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), point)


## Where a glove sits on the wheel rim at `angle` (WheelGrip.rim_angle). hand: 0 left, 1 right.
## The thumb turns with the rim, so the pose stays continuous however far the wheel goes.
static func rim_transform(layout: CockpitLayout, angle: float, hand: int) -> Transform3D:
	var tangent := layout.wheel_basis() * Vector3(-sin(angle), cos(angle), 0.0)
	var thumb := tangent if hand == 1 else -tangent
	return hold_transform(layout.rim_point(angle), thumb, layout.wheel_basis().z * 0.65 - thumb * 0.75)


func _build_mesh() -> ArrayMesh:
	_build_pose(0.0)
	var open_verts := _verts.duplicate()
	var open_normals := _normals.duplicate()
	var colors := _colors.duplicate()
	_build_pose(1.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = open_verts
	arrays[Mesh.ARRAY_NORMAL] = open_normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var shape: Array = []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = _verts
	shape[Mesh.ARRAY_NORMAL] = _normals
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"closed")
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape])
	return mesh


## Right hand. Both poses must emit the same triangles in the same order.
func _build_pose(t: float) -> void:
	_verts = PackedVector3Array()
	_normals = PackedVector3Array()
	_colors = PackedColorArray()
	var across := Vector3.BACK
	# Palm, back plate, wrist, cuff and its stripe.
	_segment(Vector3(0.031, 0.048, 0.002), Vector3(0.031, -0.038, -0.001), across, 0.043, 0.015, LEATHER)
	_segment(Vector3(0.043, 0.040, 0.002), Vector3(0.043, -0.030, -0.001), across, 0.034, 0.008, BACK)
	_segment(Vector3(0.029, 0.038, 0.003), Vector3(0.029, 0.075, 0.004), across, 0.029, 0.018, LEATHER)
	_segment(Vector3(0.029, 0.064, 0.004), Vector3(0.029, 0.112, 0.006), across, 0.031, 0.021, BACK)
	_segment(Vector3(0.029, 0.078, 0.005), Vector3(0.029, 0.088, 0.005), across, 0.033, 0.023, TRIM)
	# Dark lining in the end of the cuff, so it reads as an open glove.
	_segment(Vector3(0.029, 0.098, 0.005), Vector3(0.029, 0.1155, 0.006), across, 0.0265, 0.0170, LINING)
	# Index to little finger. Angles are from "straight on" towards the palm.
	var lengths: Array[float] = [0.043, 0.048, 0.045, 0.036]
	for i in 4:
		var knuckle := Vector3(0.031, -0.032 + absf(i - 1.0) * 0.003, -0.031 + i * 0.021)
		var bend_a := deg_to_rad(lerpf(8.0 + i * 3.0, 72.0, t))
		var bend_b := deg_to_rad(lerpf(20.0 + i * 5.0, 165.0, t))
		var spread := (i - 1.5) * 0.07 * (1.0 - t)
		var mid := knuckle + Vector3(-sin(bend_a), -cos(bend_a), spread) * lengths[i]
		var tip := mid + Vector3(-sin(bend_b), -cos(bend_b), spread) * lengths[i] * 0.82
		_segment(knuckle, mid, across, 0.0098, 0.0112, LEATHER)
		_segment(mid, tip, across, 0.0090, 0.0100, LEATHER)
		_segment(knuckle + Vector3(0.008, 0.002, 0.0), knuckle.lerp(mid, 0.45) + Vector3(0.008, 0.0, 0.0),
				across, 0.0072, 0.0050, TRIM)
	var root := Vector3(0.026, 0.026, -0.034)
	var joint := root + Vector3(-0.05, -0.55, -0.83).normalized().slerp(Vector3(-0.45, -0.70, -0.55).normalized(), t) * 0.042
	var end := joint + Vector3(-0.15, -0.85, -0.50).normalized().slerp(Vector3(-0.95, -0.30, 0.10).normalized(), t) * 0.034
	_segment(root, joint, across, 0.0135, 0.0130, LEATHER)
	_segment(joint, end, across, 0.0105, 0.0105, LEATHER)


## A six-sided rounded bar from a to b: half_w along `side`, half_h across it.
func _segment(a: Vector3, b: Vector3, side: Vector3, half_w: float, half_h: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := (side - axis * side.dot(axis)).normalized()
	var v := axis.cross(u)
	var bevel := minf(half_h, (b - a).length() * 0.3)
	var centres: Array[Vector3] = [a - axis * bevel * 0.4, a + axis * bevel * 0.5, b - axis * bevel * 0.5, b + axis * bevel * 0.4]
	var sizes: Array[float] = [0.55, 1.0, 1.0, 0.55]
	var rings: Array[PackedVector3Array] = []
	for r in 4:
		var ring := PackedVector3Array()
		for k in 6:
			var angle := TAU * k / 6.0
			ring.append(centres[r] + (u * cos(angle) * half_w + v * sin(angle) * half_h / 0.866) * sizes[r])
		rings.append(ring)
	for r in 3:
		for k in 6:
			var n := (k + 1) % 6
			var out := (rings[r][k] + rings[r][n] + rings[r + 1][k] + rings[r + 1][n]) * 0.25 \
					- (centres[r] + centres[r + 1]) * 0.5
			_triangle(rings[r][k], rings[r][n], rings[r + 1][n], out, color)
			_triangle(rings[r][k], rings[r + 1][n], rings[r + 1][k], out, color)
	for k in range(1, 5):
		_triangle(rings[0][0], rings[0][k], rings[0][k + 1], -axis, color)
		_triangle(rings[3][0], rings[3][k], rings[3][k + 1], axis, color)


## `out` says which way is outside, so the winding and the normal come out right for either hand.
func _triangle(p: Vector3, q: Vector3, r: Vector3, out: Vector3, color: Color) -> void:
	if is_left:
		p.x = -p.x
		q.x = -q.x
		r.x = -r.x
		out.x = -out.x
	var normal := (r - p).cross(q - p).normalized()
	if normal.dot(out) < 0.0:
		var swap := q
		q = r
		r = swap
		normal = -normal
	var shade := 0.52 + 0.48 * clampf(normal.dot(LIGHT.normalized()) * 0.5 + 0.5, 0.0, 1.0)
	var lit := Color(color.r * shade, color.g * shade, color.b * shade)
	for point: Vector3 in [p, q, r]:
		_verts.append(point)
		_normals.append(normal)
		_colors.append(lit)
