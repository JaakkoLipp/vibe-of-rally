class_name CarBody
extends Node3D
## The visible car: body in two levels of detail, four wheels and the long shadow on the road.
## Child of a Car. Meshes are shared between cars of the same type and livery.

## Distance where the simple body takes over, metres.
const LOD_AT := 25.0
const LOD_MARGIN := 1.5
## The most the shadow can reach from the car's origin, across and along. It blends, so every pixel of it costs.
const SHADOW_REACH := Vector2(4.5, 5.5)

## 0 = full sun, 1 = in a baked shadow. Set by the game every frame.
var shade := 0.0
var car: Car
var is_player := false

var _bodies: Array[MeshInstance3D] = []
var _wheels: MultiMeshInstance3D
var _shadow: MeshInstance3D
var _prev_compression := PackedFloat32Array([0, 0, 0, 0])
var _compression := PackedFloat32Array([0, 0, 0, 0])
var _prev_spin := PackedFloat32Array([0, 0, 0, 0])
var _spin := PackedFloat32Array([0, 0, 0, 0])
var _prev_steer := PackedFloat32Array([0, 0, 0, 0])
var _steer := PackedFloat32Array([0, 0, 0, 0])
var _hit := GroundHit.new()
var _shade_set := -1.0
## Corners of what casts the shadow, car space.
var _casters := PackedVector3Array()

static var _meshes := {}
static var _quad: PlaneMesh


## The measures of the greenhouse, in car space. The side glass runs from glass_half_width at sill_y to
## screen_half_width_top at roof_y; windscreen and rear window join the matching z values at those heights.
static func cabin_shape(spec: CarSpec) -> Dictionary:
	return CarShapes.cabin(spec)


static func body_mesh(spec: CarSpec, livery: int, player: bool, lod: int) -> ArrayMesh:
	var key := [spec.id, spec.body_size, spec.wheelbase, spec.track_front, spec.track_rear,
			spec.wheel_radius, spec.eye, livery, player, lod]
	if not _meshes.has(key):
		_meshes[key] = CarShapes.body_mesh(spec, livery, player, lod)
	return _meshes[key]


static func wheel_mesh(spec: CarSpec) -> ArrayMesh:
	var key := [spec.id, spec.wheel_radius, spec.wheel_width]
	if not _meshes.has(key):
		_meshes[key] = CarShapes.wheel_mesh(spec)
	return _meshes[key]


func setup(of: Car, livery: int, player: bool) -> void:
	car = of
	is_player = player
	livery = posmod(livery, 6)
	for child in get_children():
		child.free()
	_bodies.clear()
	var spec := car.spec
	for lod in (1 if player else 2):
		var body := MeshInstance3D.new()
		body.name = "Body%d" % lod
		body.mesh = body_mesh(spec, livery, player, lod)
		body.material_override = Materials.world()
		if not player:
			if lod == 0:
				body.visibility_range_end = LOD_AT
				body.visibility_range_end_margin = LOD_MARGIN
			else:
				body.visibility_range_begin = LOD_AT
				body.visibility_range_begin_margin = LOD_MARGIN
		add_child(body)
		_bodies.append(body)

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = wheel_mesh(spec)
	multi.instance_count = 4
	_wheels = MultiMeshInstance3D.new()
	_wheels.name = "Wheels"
	_wheels.multimesh = multi
	_wheels.material_override = Materials.world()
	_wheels.custom_aabb = AABB(Vector3(-1.3, -0.4, -2.3), Vector3(2.6, 1.4, 4.6))
	_wheels.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_wheels)

	if _quad == null:
		_quad = PlaneMesh.new()
		# One metre square: the shader stretches it over the shadow of the moment.
		_quad.size = Vector2.ONE
	_shadow = MeshInstance3D.new()
	_shadow.name = "Shadow"
	_shadow.mesh = _quad
	_shadow.material_override = Materials.car_shadow()
	_shadow.top_level = true
	_shadow.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)
	var cabin := cabin_shape(spec)
	var half := spec.body_size * 0.5
	var body := Vector3(half.x, cabin.sill_y, half.z)
	var roof := Vector3(cabin.screen_half_width_top + 0.04, spec.body_size.y,
			maxf(absf(cabin.screen_top_z), absf(cabin.rear_top_z)) + 0.15)
	_shadow.set_instance_shader_parameter(&"body", body)
	_shadow.set_instance_shader_parameter(&"roof", roof)
	# The two boxes the shader traces, and at last the dark patch on the ground itself.
	_casters = _corners(Vector3(-body.x, 0.16, -body.z), body)
	_casters.append_array(_corners(Vector3(-roof.x, body.y - 0.05, -roof.z * 0.75), roof))
	_casters.append_array(_corners(Vector3(-body.x - 0.08, 0.0, -body.z - 0.03), Vector3(body.x + 0.08, 0.0, body.z + 0.03)))

	_shade_set = -1.0
	_record()
	_record()
	_update()


func _physics_process(_dt: float) -> void:
	if car != null:
		_record()


func _process(_dt: float) -> void:
	if car != null:
		_update()


## Keeps the last two physics states, so wheels move evenly at any display rate.
func _record() -> void:
	for i in car.wheels.size():
		var w := car.wheels[i]
		_prev_compression[i] = _compression[i]
		_compression[i] = w.compression
		_prev_spin[i] = _spin[i]
		_spin[i] = w.spin
		_prev_steer[i] = _steer[i]
		_steer[i] = w.steer


## Where wheel i is drawn, in car space.
func wheel_transform(i: int, blend := 1.0) -> Transform3D:
	var w := car.wheels[i]
	var compression := lerpf(_prev_compression[i], _compression[i], blend)
	var turn := Basis(Vector3.UP, lerpf(_prev_steer[i], _steer[i], blend)) \
			* Basis(Vector3.RIGHT, -lerp_angle(_prev_spin[i], _spin[i], blend))
	if w.side < 0.0:
		turn = turn * Basis(Vector3.UP, PI)
	return Transform3D(turn, Vector3(w.mount.x, w.mount.y - (car.spec.travel - compression), w.mount.z))


func _update() -> void:
	var blend := Engine.get_physics_interpolation_fraction()
	for i in car.wheels.size():
		_wheels.multimesh.set_instance_transform(i, wheel_transform(i, blend))
	if shade != _shade_set:
		_shade_set = shade
		for body in _bodies:
			body.set_instance_shader_parameter(&"shade", shade)
		_wheels.set_instance_shader_parameter(&"shade", shade)
	_lay_shadow()


## Puts the shadow quad on the ground plane under the four wheels.
func _lay_shadow() -> void:
	if not car.is_inside_tree():
		return
	var xf := car.get_global_transform_interpolated()
	var height := 0.0
	var normal := Vector3.ZERO
	for w in car.wheels:
		var p := xf * w.mount
		car.ground.sample(p.x, p.z, _hit)
		height += _hit.height * 0.25
		normal += _hit.normal
	normal = normal.normalized()
	var back := xf.basis.z - normal * xf.basis.z.dot(normal)
	if back.length_squared() < 0.01:
		back = xf.basis.y - normal * xf.basis.y.dot(normal)
	back = back.normalized()
	var basis := Basis(normal.cross(back), normal, back)
	var origin := Vector3(xf.origin.x, height, xf.origin.z) + normal * 0.012
	_shadow.global_transform = Transform3D(basis, origin)
	var above := xf.origin.y - height
	var strength := clampf(1.0 - (above - 0.12) / 1.3, 0.0, 1.0) * (1.0 - 0.65 * clampf(shade, 0.0, 1.0))
	_shadow.visible = strength > 0.01
	_shadow.set_instance_shader_parameter(&"strength", strength)
	var sun := Materials.sun_direction() * basis
	_shadow.set_instance_shader_parameter(&"sun_in_car", sun)
	_fit_shadow(sun)


## Shrinks the quad to where the boxes can throw a shadow along this sun.
func _fit_shadow(sun: Vector3) -> void:
	var across := sun.x / maxf(sun.y, 0.05)
	var along := sun.z / maxf(sun.y, 0.05)
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for c in _casters:
		var at := Vector2(c.x - across * c.y, c.z - along * c.y)
		low = low.min(at)
		high = high.max(at)
	low = low.max(-SHADOW_REACH)
	high = high.min(SHADOW_REACH)
	_shadow.set_instance_shader_parameter(&"rect", Vector4((low.x + high.x) * 0.5, (low.y + high.y) * 0.5,
			high.x - low.x, high.y - low.y))
	_shadow.custom_aabb = AABB(Vector3(low.x, -0.05, low.y), Vector3(high.x - low.x, 0.1, high.y - low.y))


static func _corners(low: Vector3, high: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for x: float in [low.x, high.x]:
		for y: float in [low.y, high.y]:
			for z: float in [low.z, high.z]:
				out.append(Vector3(x, y, z))
	return out
