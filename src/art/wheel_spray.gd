class_name WheelSpray
extends Node3D
## What the wheels throw up: a rolling plume of soft low-poly puffs, and stones or clods when they dig in.
## Two draw calls per car. A particle is written once, at birth; shaders/spray.gdshader flies it from there.

## Particles alive at most, per car.
const PUFFS := 150
const STONES := 90
const PUFF_LIFE := 1.1
const STONE_LIFE := 0.8

var car: Car
## The player's own car never throws from the front wheels, which would fill the windscreen.
var is_player := false
## Particles born since setup.
var thrown := 0

var _puffs: MultiMeshInstance3D
var _stones: MultiMeshInstance3D
var _puff_next := 0
var _stone_next := 0
var _clock := 0.0
var _last_birth := -10.0
## Fractions of a particle still owed, per side.
var _puff_due := PackedFloat32Array([1.0, 1.0])
var _stone_due := PackedFloat32Array([1.0, 1.0])
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hit := GroundHit.new()
var _rng := RandomNumberGenerator.new()

static var _puff_mesh: ArrayMesh
static var _stone_mesh: ArrayMesh
static var _puff_material: ShaderMaterial
static var _stone_material: ShaderMaterial


func setup(of: Car) -> void:
	car = of
	for child in car.get_children():
		if child is CarBody and child.is_player:
			is_player = true
	for child in get_children():
		child.free()
	if _puff_mesh == null:
		_puff_mesh = _make_puff()
		_stone_mesh = _make_stone()
		_puff_material = _make_material(2.6, 0.55, 1.0)
		_stone_material = _make_material(0.6, -9.8, 0.0)
	var ground := Materials.ground()
	var size: Variant = ground.get_shader_parameter("shadow_size")
	for m: ShaderMaterial in [_puff_material, _stone_material]:
		m.set_shader_parameter("shadow_map", ground.get_shader_parameter("shadow_map"))
		m.set_shader_parameter("shadow_size", size if size != null else ShadowBake.SPAN)
	_puffs = _make_layer("SprayPuffs", _puff_mesh, _puff_material, PUFFS)
	_stones = _make_layer("SprayStones", _stone_mesh, _stone_material, STONES)
	_rng.seed = get_instance_id()


## 0 = nothing, 1 = a full rooster tail.
func intensity(w: WheelState) -> float:
	if not w.grounded or w.surface == null:
		return 0.0
	var speed := car.local_velocity.length()
	if w.surface.spray == Surface.Spray.NONE:
		# On tarmac only smoke, and only in a hard slide.
		return 0.3 if w.slide > 7.0 and speed > 8.0 else 0.0
	var rolling := clampf((speed - 4.0) / 24.0, 0.0, 1.0) * 0.6
	var sliding := clampf((w.slide - 0.8) / 6.0, 0.0, 1.0)
	return clampf(rolling + sliding, 0.0, 1.0)


func _make_layer(title: String, mesh: ArrayMesh, material: ShaderMaterial, count: int) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	multi.custom_aabb = AABB(Vector3(-300.0, -60.0, -300.0), Vector3(600.0, 160.0, 600.0))
	# A lifetime of nothing: invisible until written.
	for i in count:
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO))
		multi.set_instance_custom_data(i, Color(-100.0, 0.0, 0.0, 0.0))
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.top_level = true
	node.visible = false
	add_child(node)
	return node


static func _make_material(drag: float, pull: float, puff: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/spray.gdshader")
	m.set_shader_parameter("drag", drag)
	m.set_shader_parameter("pull", pull)
	m.set_shader_parameter("puff", puff)
	return m


## A lumpy icosahedron with smooth normals: 20 triangles that read as a soft ball.
static func _make_puff() -> ArrayMesh:
	const T := 1.618034
	var p := PackedVector3Array([
			Vector3(-1, T, 0), Vector3(1, T, 0), Vector3(-1, -T, 0), Vector3(1, -T, 0),
			Vector3(0, -1, T), Vector3(0, 1, T), Vector3(0, -1, -T), Vector3(0, 1, -T),
			Vector3(T, 0, -1), Vector3(T, 0, 1), Vector3(-T, 0, -1), Vector3(-T, 0, 1)])
	var lumps := [1.15, 0.9, 1.0, 1.1, 0.85, 1.12, 1.05, 0.9, 1.15, 0.88, 0.95, 1.1]
	var normals := PackedVector3Array()
	for i in p.size():
		normals.append(p[i].normalized())
		p[i] = normals[i] * lumps[i]
	var index := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2,
			10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	# Godot's front faces are clockwise.
	for i in range(0, index.size(), 3):
		var swap := index[i + 1]
		index[i + 1] = index[i + 2]
		index[i + 2] = swap
	return _mesh_of(p, normals, index)


## A squashed, lopsided octahedron with flat faces.
static func _make_stone() -> ArrayMesh:
	var x := [Vector3(1.2, 0.05, 0.1), Vector3(-0.9, -0.1, 0.0)]
	var y := [Vector3(0.1, 0.8, 0.0), Vector3(-0.1, -0.6, 0.1)]
	var z := [Vector3(0.0, 0.1, 1.0), Vector3(0.2, 0.0, -0.8)]
	var p := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in 2:
		for j in 2:
			for k in 2:
				var a: Vector3 = x[i]
				var b: Vector3 = y[j]
				var c: Vector3 = z[k]
				var n := (b - a).cross(c - a).normalized()
				if n.dot(a + b + c) < 0.0:
					n = -n
				else:
					var swap := b
					b = c
					c = swap
				p.append_array([a, b, c])
				normals.append_array([n, n, n])
	return _mesh_of(p, normals, PackedInt32Array(range(p.size())))


static func _mesh_of(points: PackedVector3Array, normals: PackedVector3Array, index: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _process(dt: float) -> void:
	if car == null or not car.is_inside_tree():
		return
	_clock += dt
	var xf := car.get_global_transform_interpolated()
	# Sliding backwards would carry it all through the cabin.
	var backwards := car.local_velocity.z > 2.0
	var radius := car.spec.wheel_radius
	for side in 2:
		var w := car.wheels[2 + side]
		var amount := intensity(w)
		if not is_player:
			var front := intensity(car.wheels[side])
			if front > amount + 0.2:
				w = car.wheels[side]
				amount = front
		var from := xf * Vector3(w.mount.x, 0.0, w.mount.z + radius * 0.8)
		if amount <= 0.08 or is_player and backwards:
			_puff_due[side] = 1.0
			_stone_due[side] = 1.0
			_from[side] = from
			continue
		# Spread over the way since the last frame, so a fast car leaves no gaps.
		if _from[side].distance_squared_to(from) > 4.0:
			_from[side] = from
		_throw(side, w, amount, _from[side], from, xf.basis, dt)
		_from[side] = from
	var showing := _clock - _last_birth < PUFF_LIFE * 1.3
	_puffs.visible = showing
	_stones.visible = showing
	if showing:
		_puffs.set_instance_shader_parameter(&"clock", _clock)
		_stones.set_instance_shader_parameter(&"clock", _clock)


func _throw(side: int, w: WheelState, amount: float, from: Vector3, to: Vector3, basis: Basis, dt: float) -> void:
	var surface := w.surface
	var spin := clampf(w.omega * car.spec.wheel_radius - car.speed, -10.0, 16.0)
	# How hard the tyre is digging.
	var dig := clampf(maxf(absf(spin) - 1.5, w.slide - 3.0) / 6.0, 0.0, 1.0)
	var puffs := 0.0
	var stones := 0.0
	var size := 0.0
	var colour := &"spray_dust"
	var chip := &"gravel_rut"
	var low := 0.25
	var high := 0.55
	if surface.spray == Surface.Spray.NONE:
		puffs = 30.0
		size = 0.2
		colour = &"birch"
		low = 0.55
		high = 0.95
	elif surface.spray == Surface.Spray.SNOW:
		puffs = 24.0 + 46.0 * amount
		stones = 26.0 * dig
		size = 0.17 + 0.3 * amount
		chip = &"spray_dust"
		low = 0.65
		high = 1.0
	elif surface.id == &"grass":
		puffs = 10.0 * amount
		stones = 8.0 + 30.0 * amount
		size = 0.14 + 0.16 * amount
		colour = &"earth"
		chip = &"earth" if _rng.randf() < 0.6 else &"grass"
		low = 0.7
		high = 1.0
	else:
		puffs = 22.0 + 48.0 * amount
		stones = 45.0 * dig
		size = 0.17 + 0.32 * amount
	var ground := _ground_under(to)
	# Back and a little outwards, carried along with the car.
	var carried := car.linear_velocity
	var out := basis.x * w.side
	var back := basis.z * clampf(spin * 0.35, -1.5, 4.0)

	_puff_due[side] += puffs * dt
	var n := int(_puff_due[side])
	_puff_due[side] -= n
	for i in n:
		var at := from.lerp(to, _rng.randf()) + out * _rng.randf_range(-0.15, 0.2)
		at.y = ground + _rng.randf_range(0.06, 0.2)
		var velocity := carried * 0.3 + back + out * _rng.randf_range(-0.3, 2.0) \
				+ Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.4, 1.0 + 1.4 * amount), _rng.randf_range(-0.6, 0.6))
		_birth(_puffs.multimesh, _puff_next, at, velocity, ground,
				size * _rng.randf_range(0.65, 1.3), PUFF_LIFE * _rng.randf_range(0.65, 1.0),
				Palette.uv(colour, _rng.randf_range(low, high)), dt)
		_puff_next = (_puff_next + 1) % PUFFS

	_stone_due[side] += stones * dt
	n = int(_stone_due[side])
	_stone_due[side] -= n
	for i in n:
		var at := from.lerp(to, _rng.randf())
		at.y = ground + 0.1
		var up := _rng.randf_range(1.5, 3.0 if is_player else 4.2)
		var velocity := carried * 0.6 + back * _rng.randf_range(1.0, 2.0) + out * _rng.randf_range(-0.3, 2.2) \
				+ Vector3(0.0, up, 0.0)
		var big := surface.id == &"grass"
		_birth(_stones.multimesh, _stone_next, at, velocity, ground,
				_rng.randf_range(0.035, 0.085 if big else 0.07), STONE_LIFE * _rng.randf_range(0.6, 1.0),
				Palette.uv(chip, _rng.randf_range(0.0, 0.6) if surface.id == &"gravel" else _rng.randf_range(0.2, 0.9)), dt)
		_stone_next = (_stone_next + 1) % STONES


func _birth(multi: MultiMesh, i: int, at: Vector3, velocity: Vector3, ground: float, size: float, life: float,
		uv: Vector2, dt: float) -> void:
	multi.set_instance_transform(i, Transform3D(Basis(velocity, Vector3(ground, size, life), Vector3.ZERO), at))
	# Born somewhere within the last frame.
	multi.set_instance_custom_data(i, Color(_clock - dt * _rng.randf(), _rng.randf(), uv.x, uv.y))
	_last_birth = _clock
	thrown += 1


func _ground_under(at: Vector3) -> float:
	car.ground.sample(at.x, at.z, _hit)
	return _hit.height
