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


## A track as the game builds it: its own look, and on the coast its own land carved down to the sea.
func _real(id: String) -> TrackScenery:
	if not _built.has(id):
		var scenery := TrackScenery.new()
		tree.root.add_child(scenery)
		scenery.setup(Track.build(load("res://data/tracks/%s.tres" % id), false))
		tree.root.remove_child(scenery)
		_built[id] = scenery
	return _built[id]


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


## Read from the meshes themselves: the land a player sees is what the wheels must stand on.
func test_drawn_ground_is_the_driven_ground() -> void:
	for id: String in ["loop", "coast", "canyon"]:
		var s := _real(id)
		var t := s.track
		var drawn := _ground_faces(s)
		var worst := 0.0
		var where := Vector3.ZERO
		var over := 0
		var total := 0
		for i in range(0, t.count, 2):
			for side: float in [-1.0, 1.0]:
				for step in 27:
					# From a metre past the verge to 30 m out.
					var p := t.pos[i] + t.right[i] * side * (t.half_width[i] + TrackMesh.VERGE + 1.0 + step)
					if maxf(absf(p.x), absf(p.z)) > 254.0 or s.terrain.edge_distance(p.x, p.z) < TrackMesh.VERGE + 1.0:
						continue
					var top := -INF
					for f: PackedVector3Array in drawn.get(Vector2i(floori(p.x / 4.0), floori(p.z / 4.0)), []):
						var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(p.x, 100.0, p.z), Vector3.DOWN,
								f[0], f[1], f[2])
						if hit != null:
							top = maxf(top, (hit as Vector3).y)
					# The deep sea bed is not drawn.
					if top == -INF:
						continue
					var off := absf(top - t.ground.height_at(p.x, p.z))
					total += 1
					over += int(off > 0.1)
					if off > worst:
						worst = off
						where = p
		note("%s: drawn and driven ground differ by %.3f m at most, %d of %d points over 0.1 m" % [id, worst, over, total])
		check(total > 8000, "%s: only %d points" % [id, total])
		check(worst < 0.2, "%s: ground is %.2f m off at %s" % [id, worst, where])
		check(over < total / 200, "%s: %d of %d points over 0.1 m" % [id, over, total])


## The ground meshes' triangles, filed by 4 m cell.
func _ground_faces(s: TrackScenery) -> Dictionary:
	var out := {}
	for node in s.get_children():
		if not (node is MeshInstance3D and String(node.name).begins_with("Ground_")):
			continue
		var faces := (node as MeshInstance3D).mesh.get_faces()
		for k in range(0, faces.size(), 3):
			var f := faces.slice(k, k + 3)
			for cx in range(floori(minf(f[0].x, minf(f[1].x, f[2].x)) / 4.0), floori(maxf(f[0].x, maxf(f[1].x, f[2].x)) / 4.0) + 1):
				for cz in range(floori(minf(f[0].z, minf(f[1].z, f[2].z)) / 4.0), floori(maxf(f[0].z, maxf(f[1].z, f[2].z)) / 4.0) + 1):
					if not out.has(Vector2i(cx, cz)):
						out[Vector2i(cx, cz)] = []
					(out[Vector2i(cx, cz)] as Array).append(f)
	return out


## Flowering shrubs and twig bushes are driven through like any bush; only the trees of autumn are solid.
func test_shrubs_are_not_posts() -> void:
	for id: String in ["coast", "canyon"]:
		var s := _real(id)
		var at := {}
		for box: Array in s.collision_boxes():
			var origin: Vector3 = (box[0] as Transform3D).origin
			at[Vector2(origin.x, origin.z)] = true
		var solid := 0
		for item: Scatter.Item in s.scatter.items[Scatter.Kind.RUST]:
			solid += int(at.has(Vector2(item.at.x, item.at.z)))
		check(s.scatter.count(Scatter.Kind.RUST) > 0 and solid == 0, "%s: %d shrubs have a box" % [id, solid])


## A car running three metres wide on the coast meets nothing solid: only the barriers of the bends and the
## trunks stand closer, and no wall, post, board or gantry leg.
func test_coast_leaves_room_to_run_wide() -> void:
	var s := _real("coast")
	var closest := INF
	var where := Vector3.ZERO
	for box: Array in s.props.boxes:
		var xf: Transform3D = box[0]
		var half: Vector3 = (box[1] as Vector3) * 0.5
		# The bends' tyres and hay are meant to be met.
		if s.props.items.any(func(item: Props.Item) -> bool:
				return item.kind in [&"tyres", &"hay"] and item.xf.origin.distance_to(xf.origin) < 9.0):
			continue
		for u: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for v: float in [-1.0, 1.0]:
				var edge := _edge(s.track, xf * Vector3(half.x * v, 0.0, half.z * u))
				if edge < closest:
					closest = edge
					where = xf.origin
	note("closest wall or post %.2f m from the road edge" % closest)
	check(closest > 2.6, "a box %.2f m from the edge at %s" % [closest, where])


## The dunes by the gravel run are there under snow too, stay off the road and hide no trees.
func test_dunes() -> void:
	for winter: bool in [false, true]:
		var mesh := TrackMesh.new()
		mesh.look = &"coast"
		var t := Track.build(load("res://data/tracks/coast.tres"), winter)
		mesh.setup(t)
		check(mesh.dunes.size() > 10, "winter %s: %d dunes" % [winter, mesh.dunes.size()])
		var on_road := 0.0
		for i in t.count:
			for d: float in [-1.0, 0.0, 1.0]:
				var p := t.pos[i] + t.right[i] * d * (t.half_width[i] + 3.0)
				on_road = maxf(on_road, mesh.dune_at(p.x, p.z))
		check(on_road < 0.02, "winter %s: %.2f m of sand within 3 m of the road" % [winter, on_road])
	var s := _real("coast")
	var buried := 0
	for kind: int in Scatter.TREES:
		for item: Scatter.Item in s.scatter.items[kind]:
			buried += int(s.terrain.dune_at(item.at.x, item.at.z) > 0.25)
	check(buried == 0, "%d trees and shrubs on the dunes" % buried)


func test_real_tracks_are_clear() -> void:
	for id: String in ["coast", "canyon"]:
		_clear_road(_real(id))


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
	for key: Variant in _built:
		(_built[key] as Node).free()
	_built.clear()
	check(_built.is_empty(), "freed")
