extends TestCase
## Ember Canyon's own scenery: what looks solid is solid, and nothing solid waits beside the road.

static var _scenery: TrackScenery


func _canyon() -> TrackScenery:
	if _scenery == null:
		_scenery = TrackScenery.new()
		tree.root.add_child(_scenery)
		_scenery.setup(Track.build(load("res://data/tracks/canyon.tres"), false))
		tree.root.remove_child(_scenery)
	return _scenery


## Footprints of everything solid, as polygons on the ground plane.
func _solids(s: TrackScenery) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for box: Array in s.collision_boxes():
		var half: Vector3 = (box[1] as Vector3) * 0.5
		var poly := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var at: Vector3 = (box[0] as Transform3D) * Vector3(half.x * c.x, 0.0, half.z * c.y)
			poly.append(Vector2(at.x, at.z))
		out.append(poly)
	for hull: Array in s.props.hulls:
		var points := PackedVector2Array()
		for v: Vector3 in hull[1]:
			var at: Vector3 = (hull[0] as Transform3D) * v
			points.append(Vector2(at.x, at.z))
		out.append(Geometry2D.convex_hull(points))
	return out


func _outside(solids: Array[PackedVector2Array], at: Vector2) -> float:
	var best := 20.0
	for poly in solids:
		if poly[0].distance_to(at) > 60.0:
			continue
		if Geometry2D.is_point_in_polygon(at, poly):
			return 0.0
		for e in poly.size():
			var on := Geometry2D.get_closest_point_to_segment(at, poly[e], poly[(e + 1) % poly.size()])
			best = minf(best, at.distance_to(on))
	return best


## Every point of the drawn rocks, arch and camp at the height of a car must be inside something solid,
## and none of it may stand where a car runs wide.
func test_solid_where_it_looks_solid() -> void:
	var s := _canyon()
	var solids := _solids(s)
	var deepest := 0.0
	var nearest := INF
	var seen := 0
	for item in s.props.items:
		if not item.kind in [&"rock", &"cliff", &"arch", &"ridgetent", &"wagon"]:
			continue
		var mb := MeshBuilder.new()
		mb.xf = item.xf
		s.props.call("_make_" + item.kind, mb, item.data)
		var faces := mb.commit().get_faces()
		for k in range(0, faces.size(), 3):
			for u in 5:
				for v in 5 - u:
					var p := faces[k] + (faces[k + 1] - faces[k]) * (u / 4.0) + (faces[k + 2] - faces[k]) * (v / 4.0)
					var high := p.y - s.terrain.terrain_y(p.x, p.z)
					var edge := s.terrain.edge_distance(p.x, p.z)
					if high < 0.3 or high > 1.6 or edge > 40.0:
						continue
					seen += 1
					nearest = minf(nearest, edge)
					deepest = maxf(deepest, _outside(solids, Vector2(p.x, p.z)))
	check(seen > 1000, "only %d points looked at" % seen)
	check(deepest < 0.25, "a car can drive %.2f m into the scenery" % deepest)
	check(nearest > 3.0, "rock comes to %.2f m from the road edge" % nearest)
	note("deepest %.2f m, nearest to the road %.2f m, %d hulls" % [deepest, nearest, s.props.hulls.size()])
	var shapes := 0
	for node in s.body.get_children():
		if (node as CollisionShape3D).shape is ConvexPolygonShape3D:
			shapes += 1
	check(shapes == s.props.hulls.size() and shapes > 0, "%d rock shapes in the body" % shapes)


## Each jump has its markers at the lip, and nothing solid lies where the car comes down.
func test_jumps_are_marked_and_land_clear() -> void:
	var s := _canyon()
	var t := s.track
	var solids := _solids(s)
	var crests := 0
	for note: Dictionary in PaceNotes.build(t).notes:
		if note.kind != PaceNotes.Kind.CREST:
			continue
		crests += 1
		var lips: Array[float] = []
		for item in s.props.items:
			if item.kind == &"crest" and absf(t.locate(item.xf.origin).x - float(note.end)) < 45.0:
				lips.append(t.locate(item.xf.origin).x)
		check(lips.size() == 2, "%d markers at the crest at %.0f m" % [lips.size(), note.s])
		if lips.is_empty():
			continue
		var along := lips[0] + 4.0
		while along < lips[0] + 50.0:
			for d: float in [-1.0, 1.0]:
				var half := t.half_width[int(along / t.step) % t.count]
				for out: float in [1.0, 2.0, 3.0, 4.0, 4.9]:
					var p := t.point(along, d * (half + out))
					check(_outside(solids, Vector2(p.x, p.z)) > 0.0,
							"something solid %.1f m beside the landing at %.0f m" % [out, along])
			along += 1.0
	check(crests == 2, "%d crests" % crests)


## Bushes and stones carry no box, so every boxed one near the road must leave room to run wide.
func test_nothing_to_catch_a_wheel() -> void:
	var s := _canyon()
	var worst := INF
	for item: Scatter.Item in s.scatter.items[Scatter.Kind.ROCK]:
		if item.size >= 0.7:
			worst = minf(worst, s.terrain.edge_distance(item.at.x, item.at.z) - item.size * 0.8)
	check(worst > 3.0, "a boulder's box comes to %.2f m from the road edge" % worst)


## The rock shapes are the canyon's alone, so the other tracks keep the collision they had.
func test_other_tracks_have_no_rock_shapes() -> void:
	for id: String in ["loop", "coast"]:
		var t := Track.build(load("res://data/tracks/%s.tres" % id), false)
		var ground := TrackMesh.new()
		ground.look = &"autumn" if id == "loop" else &"coast"
		ground.setup(t)
		var props := Props.new()
		props.plan(t, ground)
		check(props.hulls.is_empty(), "%s has %d rock shapes" % [id, props.hulls.size()])


func test_zz_free_the_world() -> void:
	_canyon().free()
	_scenery = null
	check(_scenery == null, "freed")
