class_name TireMarks
extends Node3D
## What the tyres leave behind, all cars together: rubber on tarmac when they slide, ruts on loose ground
## whenever they roll. Short strips in one ring-buffered MultiMesh (one draw call); the oldest go first.
## A piece is nothing but its transform: basis x = half the width at its start, y = half the width at its end,
## z = the way from start to end. The mesh is made so that this gives a trapezoid, and neighbours share an edge.

## A full buffer draws all of this every frame, six triangles each: about 60 m of history for every car of six.
const CAPACITY := 3072
## Metres of driving per piece.
const STEP := 0.5
const STEP_SLIDING := 0.4
## Further than this from the last point in one tick is a reset or a teleport, not driving.
const BROKEN := 1.3
## Above the smooth ground height. The road mesh lies 0.01 above it and its grit blots 0.017.
const LIFT := 0.022

enum Kind { RUBBER_LIGHT, RUBBER, GRAVEL, GRAVEL_SLID, SNOW, SNOW_SLID, GRASS, GRASS_SLID, DEEP, DEEP_SLID }

## Per kind: centre colour, edge colour and the colour of the ground, which it melts into far away.
const COLOURS := [
	[&"tarmac", 0.0, &"tarmac", 0.0, &"tarmac", 0.6],
	[&"rubber", 1.0, &"tarmac", 0.0, &"tarmac", 0.6],
	[&"gravel_rut", 0.12, &"gravel_rut", 0.12, &"gravel", 0.6],
	[&"gravel_rut", 0.0, &"gravel", 1.0, &"gravel", 0.6],
	[&"gravel_rut", 0.55, &"gravel_rut", 0.55, &"gravel", 0.7],
	[&"gravel_rut", 0.05, &"gravel", 1.0, &"gravel", 0.7],
	[&"grass", 0.12, &"grass", 0.12, &"grass", 0.6],
	[&"earth", 0.35, &"grass_dry", 0.85, &"grass", 0.6],
	[&"grass", 0.12, &"grass", 0.12, &"grass", 0.7],
	[&"gravel_rut", 0.4, &"grass", 1.0, &"grass", 0.7],
]

## Pieces laid since setup, also the ones already overwritten.
var laid := 0
## Where every piece in the buffer starts and ends, for tests and tools.
var starts := PackedVector3Array()
var ends := PackedVector3Array()
var kinds := PackedByteArray()

var cars: Array[Car] = []

var _multi: MultiMesh
var _ground: TrackGround
var _next := 0
# Per wheel: is a strip running, the last point on the ground, and the edge there.
var _live := PackedByteArray()
var _anchor := PackedVector3Array()
var _end := PackedVector3Array()
var _side := PackedVector3Array()

static var _mesh: ArrayMesh


func setup(of: Array[Car], winter: bool) -> void:
	cars = of
	for child in get_children():
		child.free()
	laid = 0
	_next = 0
	starts.resize(CAPACITY)
	ends.resize(CAPACITY)
	kinds.resize(CAPACITY)
	var wheels := cars.size() * 4
	_live.resize(wheels)
	_live.fill(0)
	_anchor.resize(wheels)
	_end.resize(wheels)
	_side.resize(wheels)
	_ground = cars[0].ground as TrackGround if not cars.is_empty() else null
	if _mesh == null:
		_mesh = _strip_mesh()
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_custom_data = true
	_multi.mesh = _mesh
	_multi.instance_count = CAPACITY
	_multi.visible_instance_count = 0
	# Saves the engine from measuring every instance each time one changes.
	_multi.custom_aabb = AABB(Vector3(-300.0, -60.0, -300.0), Vector3(600.0, 160.0, 600.0))
	var node := MultiMeshInstance3D.new()
	node.name = "Marks"
	node.multimesh = _multi
	node.material_override = _material(winter)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.top_level = true
	add_child(node)


## Takes every mark away, for a restart.
func clear() -> void:
	laid = 0
	_next = 0
	_live.fill(0)
	_multi.visible_instance_count = 0


## The baked shadows are the ground's own, so the ground must have them by now.
func _material(winter: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/tire_mark.gdshader")
	var centre := PackedVector2Array()
	var edge := PackedVector2Array()
	var under := PackedVector2Array()
	for k in COLOURS.size():
		var c: Array = COLOURS[k]
		# Snow has its own contrast: the same shades of the winter palette are far paler.
		var darker := -0.1 if winter and k < Kind.GRAVEL else 0.0
		centre.append(Palette.uv(c[0], c[1] + darker))
		edge.append(Palette.uv(c[2], c[3] + darker))
		under.append(Palette.uv(c[4], c[5]))
	m.set_shader_parameter("centre_uv", centre)
	m.set_shader_parameter("edge_uv", edge)
	m.set_shader_parameter("ground_uv", under)
	var ground := Materials.ground()
	m.set_shader_parameter("shadow_map", ground.get_shader_parameter("shadow_map"))
	var size: Variant = ground.get_shader_parameter("shadow_size")
	m.set_shader_parameter("shadow_size", size if size != null else ShadowBake.SPAN)
	return m


## Three strips across (edge, middle, edge). A vertex at (x, 0, 0) is on the start edge, at (0, x, 1) on the
## end edge. UV.x = 1 marks the edge strips.
static func _strip_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var across := [-1.0, -0.6, 0.6, 1.0]
	for k in 3:
		var a: float = across[k]
		var b: float = across[k + 1]
		var first := points.size()
		points.append_array([Vector3(a, 0, 0), Vector3(b, 0, 0), Vector3(0, b, 1), Vector3(0, a, 1)])
		for i in 4:
			uvs.append(Vector2(0.0 if k == 1 else 1.0, 0.0))
		index.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _physics_process(_dt: float) -> void:
	var k := -1
	for car in cars:
		for w in car.wheels:
			k += 1
			if not w.grounded:
				_live[k] = 0
				continue
			var at := w.contact
			var sliding := w.slip_norm > 1.25 and w.slide > 2.2
			var surface := w.surface
			# Hard ground (no spray) only takes rubber.
			if surface.spray == Surface.Spray.NONE and not sliding:
				_live[k] = 0
				continue
			if _live[k] == 0:
				_start(k, w, at)
				continue
			var from := _anchor[k]
			var x := at.x - from.x
			var z := at.z - from.z
			var far := x * x + z * z
			var step := STEP_SLIDING if sliding else STEP
			if far < step * step:
				continue
			if far > BROKEN * BROKEN:
				_start(k, w, at)
				continue
			_lay(k, w, car.spec.wheel_width, at, sliding)


func _start(k: int, w: WheelState, at: Vector3) -> void:
	_live[k] = 1
	_anchor[k] = at
	_end[k] = Vector3.ZERO
	_side[k] = Vector3.ZERO


func _lay(k: int, w: WheelState, width: float, at: Vector3, sliding: bool) -> void:
	var surface := w.surface
	var kind: int
	var half := width * (0.5 if sliding else 0.42)
	if surface.spray == Surface.Spray.NONE:
		kind = Kind.RUBBER if w.slide > 5.0 else Kind.RUBBER_LIGHT
	else:
		match surface.id:
			&"gravel": kind = Kind.GRAVEL
			&"snow": kind = Kind.SNOW
			&"deep_snow": kind = Kind.DEEP
			_: kind = Kind.GRASS
		if sliding and w.slide > 3.0:
			kind += 1
			half = width * 0.68
	var to := Vector3(at.x, _height(at, surface) + LIFT + 0.002 * (kind & 1), at.z)
	var from := _end[k]
	var fresh := from == Vector3.ZERO
	if fresh:
		var back := _anchor[k]
		from = Vector3(back.x, _height(back, surface) + LIFT + 0.002 * (kind & 1), back.z)
	var way := to - from
	var side := w.normal.cross(way).normalized() * half
	var last := _side[k]
	if fresh:
		last = side
	elif side.dot(last) < 0.0:
		# Backing up: keep left on the left, or the strip twists.
		side = -side
	var i := _next
	_multi.set_instance_transform(i, Transform3D(Basis(last, side, way), from))
	_multi.set_instance_custom_data(i, Color(kind, 0.0, 0.0, 0.0))
	starts[i] = from
	ends[i] = to
	kinds[i] = kind
	_next = (i + 1) % CAPACITY
	laid += 1
	if laid <= CAPACITY:
		_multi.visible_instance_count = laid
	_anchor[k] = at
	_end[k] = to
	_side[k] = side


## Height of the ground you see at a contact point. The physics one has bumps the meshes do not.
func _height(at: Vector3, surface: Surface) -> float:
	if _ground == null:
		return at.y
	var y := _ground.height_at(at.x, at.z)
	if surface.id != &"grass" and surface.id != &"deep_snow":
		return y
	# The open land is cut 2 m wide, so its facets can stand above the fine height grid.
	var x0 := floorf(at.x * 0.5) * 2.0
	var z0 := floorf(at.z * 0.5) * 2.0
	var fx := (at.x - x0) * 0.5
	var fz := (at.z - z0) * 0.5
	var a := _ground.height_at(x0, z0)
	var d := _ground.height_at(x0 + 2.0, z0 + 2.0)
	var mesh: float
	if fx > fz:
		var b := _ground.height_at(x0 + 2.0, z0)
		mesh = a + (b - a) * fx + (d - b) * fz
	else:
		var c := _ground.height_at(x0, z0 + 2.0)
		mesh = a + (d - c) * fx + (c - a) * fz
	return maxf(y, mesh)
