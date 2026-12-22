extends TestCase
## The world around the loop, in every look: nothing solid on the road, collision that matches the ground, a shadow bake
## that agrees with shade_at(), sensible counts, and the same world every time.

static var _built := {}


func _track(winter: bool) -> Track:
	return Track.build(load("res://data/tracks/loop.tres"), winter)


## One full build per season and look, shared by the tests below.
func _scenery(winter := false, look := &"autumn") -> TrackScenery:
	var key := [winter, look]
	if not _built.has(key):
		var scenery := TrackScenery.new()
		scenery.look_override = look
		tree.root.add_child(scenery)
		scenery.setup(_track(winter))
		# Out of the tree, so their collision never overlaps.
		tree.root.remove_child(scenery)
		_built[key] = scenery
	return _built[key]


## Distance from the road edge, worked out the slow way so it does not lean on the code under test.
func _edge(t: Track, p: Vector3) -> float:
	var best := INF
	for i in t.count:
		var a := Vector2(t.pos[i].x, t.pos[i].z)
		var b := Vector2(t.pos[(i + 1) % t.count].x, t.pos[(i + 1) % t.count].z)
		var at := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b)
		best = minf(best, at.distance_to(Vector2(p.x, p.z)) - t.half_width[i])
	return best


func test_both_seasons_build() -> void:
	for winter: bool in [false, true]:
		var s := _scenery(winter)
		var meshes := 0
		var multi := 0
		for node in s.get_children():
			if node is MeshInstance3D and (node as MeshInstance3D).mesh.get_surface_count() > 0:
				meshes += 1
			if node is MultiMeshInstance3D:
				multi += 1
		check(meshes > 60 and multi > 100, "winter %s: %d meshes, %d multimeshes" % [winter, meshes, multi])
		check(s.build_times["total"] < 4000, "build took %d ms" % s.build_times["total"])
		note("%s built in %d ms %s" % ["winter" if winter else "summer", s.build_times["total"], s.build_times])


func test_start_lights() -> void:
	var s := _scenery()
	var seen := {}
	for state: Array in [[0, false], [1, false], [5, false], [0, true]]:
		s.set_lights(state[0], state[1])
		seen[s.props.lights.mesh] = true
	check(seen.size() == 4, "each light state looks different, got %d" % seen.size())


func test_nothing_on_the_road() -> void:
	for look: StringName in [&"autumn", &"coast", &"canyon"]:
		_clear_road(_scenery(false, look))


func _clear_road(s: TrackScenery) -> void:
	var t := s.track
	for kind: int in Scatter.Kind.values():
		# Loose pebbles of a few centimetres lie on gravel on purpose.
		if kind == Scatter.Kind.STONE:
			continue
		var least := {Scatter.Kind.GRASS: 0.7, Scatter.Kind.BUSH_OLIVE: 2.5,
				Scatter.Kind.BUSH_RUST: 2.5, Scatter.Kind.ROCK: 2.5}.get(kind, 4.0) as float
		var worst := INF
		# Every tree, a sample of the thousands of tufts.
		var step := 17 if kind == Scatter.Kind.GRASS else 1
		for k in range(0, s.scatter.count(kind), step):
			worst = minf(worst, _edge(t, (s.scatter.items[kind][k] as Scatter.Item).at))
		check(worst >= least, "%s comes to %.2f m from the edge" % [Scatter.Kind.keys()[kind], worst])
	var biggest := 0.0
	for stone: Scatter.Item in s.scatter.items[Scatter.Kind.STONE]:
		biggest = maxf(biggest, stone.size)
	check(biggest < 1.6, "a pebble of size %.2f is big enough to matter" % biggest)
	for item in s.props.items:
		# These stand astride the road on purpose.
		if not item.kind in [&"gantry", &"bank", &"arch", &"bridge"]:
			check(_edge(t, item.xf.origin) > 0.8, "%s at %s is on the road" % [item.kind, item.xf.origin])
	for box: Array in s.collision_boxes():
		var xf: Transform3D = box[0]
		var half: Vector3 = (box[1] as Vector3) * 0.5
		var clear := true
		for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for v: float in [-1.0, 1.0]:
				clear = clear and _edge(t, xf * Vector3(half.x * v, 0.0, half.z * u)) > 0.3
		check(clear, "collision box at %s reaches the road" % xf.origin)


func test_collision_matches_ground() -> void:
	var s := _scenery()
	tree.root.add_child(s)
	await ticks(3)
	var space := s.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var done := 0
	var worst := 0.0
	while done < 200:
		var x := rng.randf_range(-250.0, 250.0)
		var z := rng.randf_range(-250.0, 250.0)
		if done < 120:
			var p := s.track.point(rng.randf() * s.track.length, rng.randf_range(-9.0, 9.0))
			x = p.x
			z = p.z
		var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -40.0, z), 1)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit["shape"] != 0:
			continue
		done += 1
		check(not hit.is_empty(), "no ground under %.1f %.1f" % [x, z])
		if not hit.is_empty():
			worst = maxf(worst, absf((hit["position"] as Vector3).y - s.track.ground.height_at(x, z)))
	check(worst < 0.04, "collision is %.3f m off the ground" % worst)
	note("worst height difference %.4f m" % worst)
	check(s.body.get_child_count() - 1 <= TrackScenery.MAX_BOXES, "%d boxes" % (s.body.get_child_count() - 1))
	note("%d collision boxes, %d of them trackside" % [s.body.get_child_count() - 1, s.props.boxes.size()])
	tree.root.remove_child(s)


func test_shadow_bake() -> void:
	var s := _scenery()
	var t := s.track
	var shaded := 0
	var total := 0
	for i in t.count:
		for d: float in [-3.5, 0.0, 3.5]:
			var v := s.shade_at(t.point(i * t.step, d))
			check(v >= 0.0 and v <= 1.0, "shade in range")
			shaded += 1 if v > 0.5 else 0
			total += 1
	var part := float(shaded) / total
	check(part > 0.08 and part < 0.6, "%.0f %% of the road is shaded" % (part * 100.0))
	note("%.0f %% of the road is in shadow" % (part * 100.0))
	var image := s.bake.image
	check(image.get_width() == 1024 and image.has_mipmaps() and image.get_format() == Image.FORMAT_RG8, "bake format")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var worst := 0.0
	for n in 500:
		var px := rng.randi_range(0, 1022)
		var pz := rng.randi_range(0, 1022)
		var at := Vector3((px + 0.5) * 0.5 - 256.0, 0.0, (pz + 0.5) * 0.5 - 256.0)
		worst = maxf(worst, absf(s.shade_at(at) - (1.0 - image.get_pixel(px, pz).r)))
	check(worst < 0.01, "shade_at differs from the texture by %.3f" % worst)
	var lamp := Materials.ground().get_shader_parameter("shadow_map") as Texture2D
	check(lamp != null and lamp.get_width() == 1024, "ground material has the bake")


func test_counts_and_density() -> void:
	var s := _scenery()
	var trees := 0
	for kind: int in Scatter.TREES:
		trees += s.scatter.count(kind)
	check(trees > 1500 and trees < 4500, "%d trees" % trees)
	check(s.scatter.count(Scatter.Kind.GRASS) < 22000, "grass %d" % s.scatter.count(Scatter.Kind.GRASS))
	check(s.scatter.count(Scatter.Kind.STONE) < 12000, "stones %d" % s.scatter.count(Scatter.Kind.STONE))
	check(s.terrain.triangles < 130000, "ground triangles %d" % s.terrain.triangles)
	for kind: int in s.scatter.near_shapes:
		var tris: int = (s.scatter.near_shapes[kind] as Scatter.Shape).v.size() / 3
		check(tris <= 160, "%s near has %d triangles" % [Scatter.Kind.keys()[kind], tris])
	for kind: int in Scatter.TREES:
		var tris: int = (s.scatter.far_shapes[kind] as Scatter.Shape).v.size() / 3
		check(tris >= 14 and tris <= 40, "%s far has %d triangles" % [Scatter.Kind.keys()[kind], tris])
	# Grass is thickest within four metres of the edge: per metre of width.
	var close := 0
	var further := 0
	for k in range(0, s.scatter.count(Scatter.Kind.GRASS), 5):
		var edge := _edge(s.track, (s.scatter.items[Scatter.Kind.GRASS][k] as Scatter.Item).at)
		if edge < 4.0:
			close += 1
		elif edge < 9.0:
			further += 1
	check(close / 4.0 > further / 5.0 * 2.0, "grass near %d, further %d" % [close, further])
	note("trees %d, grass %d, stones %d, ground triangles %d" % [trees, s.scatter.count(Scatter.Kind.GRASS),
			s.scatter.count(Scatter.Kind.STONE), s.terrain.triangles])


func test_same_every_time() -> void:
	var first := _plan()
	var second := _plan()
	check(first[0] == second[0], "vegetation differs between builds")
	check(first[1] == second[1], "props differ between builds")


func _plan() -> Array:
	var t := _track(false)
	var ground := TrackMesh.new()
	ground.setup(t)
	var props := Props.new()
	props.plan(t, ground)
	var scatter := Scatter.new()
	scatter.plan(t, ground, props.keep_clear)
	var plants: PackedVector3Array = []
	for kind: int in Scatter.Kind.values():
		for item: Scatter.Item in scatter.items[kind]:
			plants.append(item.at)
	return [plants, str(props.boxes)]


func test_road_is_the_same_in_every_look() -> void:
	var plain := _track(false)
	for look: StringName in [&"coast", &"canyon"]:
		var s := _scenery(false, look)
		var worst := 0.0
		var clearance := INF
		for i in plain.count:
			for d: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var p := plain.point(i * plain.step, d * plain.half_width[i])
				worst = maxf(worst, absf(p.y - s.track.ground.height_at(p.x, p.z)))
		check(worst < 0.001, "%s moves the road by %.3f m" % [look, worst])
		# Anything that spans the road leaves room under it.
		for item in s.props.items:
			if item.kind == &"arch":
				clearance = minf(clearance, item.data.lift - absf(s.track.ground.height_at(item.xf.origin.x,
						item.xf.origin.z) - item.xf.origin.y))
			elif item.kind == &"bridge":
				clearance = minf(clearance, item.data.deck)
		if look == &"canyon":
			check(clearance >= 6.0 and clearance < 20.0, "clearance %.1f m" % clearance)


func test_looks() -> void:
	var coast := _scenery(false, &"coast")
	check(coast.find_child("Sea", false, false) != null, "the coast has a sea")
	var sea := coast.terrain.sea
	var under := 0
	for i in coast.track.count:
		var p := coast.track.pos[i]
		if p.x > coast.terrain.shore_x(p.z) - 60.0 and p.y < sea + 1.5:
			under += 1
	check(under == 0, "%d road samples at sea level" % under)
	check(coast.track.ground.height_at(230.0, 0.0) < sea - 1.0, "the land goes under the sea")
	for look: StringName in [&"coast", &"canyon"]:
		var s := _scenery(false, look)
		check(s.build_times["total"] < 4000, "build took %d ms" % s.build_times["total"])
		note("%s built in %d ms" % [look, s.build_times["total"]])
		_hills_face_inwards(s)
	for winter: bool in [false, true]:
		for look: StringName in [&"autumn", &"coast", &"canyon"]:
			Materials.apply_look(look, winter)
			check(Materials.sun_direction().y > 0.25, "%s sun is above the horizon" % look)
	Materials.apply_season(false)
	check(Materials.sun_direction().is_equal_approx(Materials.SUN.normalized()), "apply_season is the autumn look")
	check(Palette.colour("grass", 0.3) != Palette.colour("grass", 0.3, false, &"canyon"), "looks change the palette")


## Runs last: the shared builds are freed so nothing is left over at exit.
## The hill ring is seen from inside. Wound the wrong way it is culled and nobody notices.
func test_hills_face_the_track() -> void:
	_hills_face_inwards(_scenery())


func _hills_face_inwards(s: TrackScenery) -> void:
	var node: MeshInstance3D = s.find_child("Hills", true, false)
	var faces := node.mesh.get_faces()
	var away := 0
	for k in range(0, faces.size(), 3):
		# Godot's front faces run clockwise.
		var out := (faces[k + 2] - faces[k]).cross(faces[k + 1] - faces[k])
		if out.dot(faces[k]) > 0.0:
			away += 1
	@warning_ignore("integer_division")
	check(away == 0, "%d of %d hill triangles face away" % [away, faces.size() / 3])


func test_zz_free_the_worlds() -> void:
	for key: Array in _built:
		(_built[key] as Node).free()
	_built.clear()
	check(_built.is_empty(), "freed")
