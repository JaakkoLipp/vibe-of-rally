class_name TrackScenery
extends Node3D
## Everything you see and can hit around the loop: ground and road, forest, trackside, sky, the baked
## shadows and the static collision. Built once when a race starts.

## Most collision boxes for barriers, buildings and trunks together.
const MAX_BOXES := 1600
## Trunks further than this from the road edge cannot be reached in a race and get no box.
const TRUNK_REACH := 45.0

## Forces a look whatever the track says. For tools and tests; set before setup().
var look_override := &""
var look := &"autumn"
var track: Track
var terrain: TrackMesh
var scatter: Scatter
var props: Props
var bake: ShadowBake
var body: StaticBody3D
var sky: MeshInstance3D
## Milliseconds spent in each stage of setup().
var build_times := {}

var _clock := 0


func setup(t: Track) -> void:
	track = t
	look = look_override if look_override != &"" else _look_of(t)
	Materials.apply_look(look, t.winter)
	var start := Time.get_ticks_msec()
	_clock = start
	terrain = TrackMesh.new()
	terrain.look = look
	terrain.setup(t)
	_time("height grid")
	props = Props.new()
	props.plan(t, terrain)
	scatter = Scatter.new()
	scatter.plan(t, terrain, props.keep_clear)
	_time("placement")
	bake = ShadowBake.new()
	bake.begin(t.ground, Materials.sun_direction())
	scatter.cast_shadows(bake)
	for s: Array in props.shadows:
		bake.box(s[0], s[1], s[2])
	for c: Array in props.casters:
		bake.caster(c[0], c[1], c[2], c[3], 0.25, 1.5)
	bake.finish()
	Materials.ground().set_shader_parameter("shadow_map", bake.texture)
	Materials.ground().set_shader_parameter("shadow_size", ShadowBake.SPAN)
	_time("shadow bake")
	terrain.build_terrain()
	terrain.build_road()
	terrain.commit(self, Materials.ground())
	if look == &"coast":
		terrain.build_sea(self, Materials.water())
	_time("ground and road")
	scatter.build(self, bake, Materials.world())
	_time("vegetation")
	props.build(self, bake, Materials.world())
	props.build_hills(self, Materials.world())
	_make_sky()
	_time("props")
	_make_body()
	_time("collision")
	build_times["total"] = Time.get_ticks_msec() - start


## TrackDef.look of the track's definition, if it has one.
static func _look_of(t: Track) -> StringName:
	var def: Variant = t.get("def")
	if def is Object:
		var value: Variant = (def as Object).get("look")
		if value != null and StringName(value) != &"":
			return StringName(value)
	return &"autumn"


func _time(stage: String) -> void:
	var now := Time.get_ticks_msec()
	build_times[stage] = now - _clock
	_clock = now


## 0 = full sun, 1 = in shadow, from the same bake the ground shows.
func shade_at(p: Vector3) -> float:
	return 1.0 - bake.lit(p.x, p.z)


## Start gantry: this many red lamps lit, or all of them green.
func set_lights(red_count: int, green: bool) -> void:
	props.set_lights(red_count, green)


func _make_sky() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 10.0
	mesh.height = 20.0
	mesh.radial_segments = 20
	mesh.rings = 12
	sky = MeshInstance3D.new()
	sky.name = "Sky"
	sky.mesh = mesh
	sky.material_override = Materials.sky()
	sky.extra_cull_margin = 16384.0
	sky.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(sky)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and sky != null:
		sky.global_position = camera.global_position


func _make_body() -> void:
	body = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	var material := PhysicsMaterial.new()
	material.bounce = 0.05
	material.friction = 0.12
	body.physics_material_override = material
	var map := HeightMapShape3D.new()
	map.map_width = TrackGround.POINTS
	map.map_depth = TrackGround.POINTS
	map.map_data = track.ground.heights
	var floor_shape := CollisionShape3D.new()
	floor_shape.name = "Ground"
	floor_shape.shape = map
	body.add_child(floor_shape)
	var shapes := {}
	for box: Array in collision_boxes():
		var size: Vector3 = box[1]
		var key := size.snappedf(0.05)
		if not shapes.has(key):
			var shape := BoxShape3D.new()
			shape.size = key
			shapes[key] = shape
		var node := CollisionShape3D.new()
		node.shape = shapes[key]
		node.transform = box[0]
		body.add_child(node)
	# The canyon's rocks, shaped as they are drawn.
	for hull: Array in props.hulls:
		var shape := ConvexPolygonShape3D.new()
		shape.points = hull[1]
		var node := CollisionShape3D.new()
		node.shape = shape
		node.transform = hull[0]
		body.add_child(node)
	add_child(body)


## [centre transform, size] of every box: the trackside props first, then the trunks closest to the road.
func collision_boxes() -> Array:
	var out: Array = props.boxes.duplicate()
	var near := []
	for kind: int in Scatter.TREES + [Scatter.Kind.ROCK]:
		# On the coast this slot is a flowering shrub and in the canyon a twig bush: driven through, like the rest.
		if kind == Scatter.Kind.RUST and (look == &"coast" or look == &"canyon"):
			continue
		for item: Scatter.Item in scatter.items[kind]:
			if kind == Scatter.Kind.ROCK and item.size < 0.7:
				continue
			var edge := terrain.edge_distance(item.at.x, item.at.z)
			if edge < TRUNK_REACH:
				near.append([edge, item.at, item.size, kind])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var taken := {}
	for entry: Array in near:
		if out.size() >= MAX_BOXES:
			break
		var at: Vector3 = entry[1]
		# Trunks that almost touch share a box.
		var spot := Vector2i(floori(at.x), floori(at.z))
		if taken.has(spot):
			continue
		taken[spot] = true
		var size: float = entry[2]
		var wide := size * (1.6 if entry[3] == Scatter.Kind.ROCK else 0.5)
		var tall := size * (0.8 if entry[3] == Scatter.Kind.ROCK else 3.0)
		out.append([Transform3D(Basis.IDENTITY, at + Vector3(0.0, tall * 0.5, 0.0)), Vector3(wide, tall, wide)])
	return out
