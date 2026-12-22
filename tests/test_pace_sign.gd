extends TestCase


func _note(kind: PaceNotes.Kind, side: int, severity: int, surface: StringName, distance: float) -> Dictionary:
	return {"s": 0.0, "end": 0.0, "kind": kind, "side": side, "severity": severity, "surface": surface,
			"text": "", "distance": distance}


func _turn(side: int, severity: int, distance := 100.0) -> Dictionary:
	return _note(PaceNotes.Kind.TURN, side, severity, &"gravel", distance)


func _every_note() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for side: int in [1, -1]:
		for severity in range(1, 7):
			all.append(_turn(side, severity))
	all.append(_note(PaceNotes.Kind.CREST, 0, 0, &"tarmac", 100.0))
	for surface: StringName in [&"tarmac", &"gravel", &"snow"]:
		all.append(_note(PaceNotes.Kind.SURFACE, 0, 0, surface, 100.0))
	return all


func _show(sign: PaceSign, notes: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(notes)
	sign.update(typed, 30.0)


func _parts(sign: PaceSign) -> Array:
	return sign.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and c.visible)


func test_every_note_has_its_own_picture() -> void:
	var sign := PaceSign.new()
	var bigs := {}
	var smalls := {}
	for note in _every_note():
		_show(sign, [note, note])
		bigs[sign.main.mesh] = true
		smalls[sign.next.mesh] = true
		check(sign.main.mesh.get_surface_count() == 1 and sign.next.mesh.get_surface_count() == 1, "drawn")
		check(_parts(sign).size() <= 6, "draw calls: %d" % _parts(sign).size())
		# Everything stays on the face, clear of the bezel and the bar.
		for part: MeshInstance3D in [sign.main, sign.next]:
			var box := part.transform * part.mesh.get_aabb()
			check(box.position.x > -PaceSign.SIZE.x * 0.5 + 0.004 and box.end.x < PaceSign.SIZE.x * 0.5 - 0.004
					and box.end.y < PaceSign.SIZE.y * 0.5 - 0.004 and box.position.y > PaceSign.BAR_Y + 0.004,
					"on the face: %d %s" % [PaceSign.picture(note), box])
		check((sign.main.transform * sign.main.mesh.get_aabb()).end.x
				< (sign.next.transform * sign.next.mesh.get_aabb()).position.x, "the two do not touch")
	check(bigs.size() == 16 and smalls.size() == 16, "%d and %d pictures" % [bigs.size(), smalls.size()])
	sign.free()


## A left turn's head points left of up, further round the harder the corner, and a right turn mirrors it.
func test_arrows_bend_the_right_way() -> void:
	var sign := PaceSign.new()
	# The arrow is a line through 15 points (30 corners a joint, 6 a length), then the head's triangle.
	var head := 15 * 30 + 14 * 6
	for small: bool in [false, true]:
		for side: int in [1, -1]:
			var last := 181.0
			for severity in range(1, 7):
				_show(sign, [_turn(side, severity), _turn(side, severity)])
				var mesh := (sign.next if small else sign.main).mesh
				var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var base := (v[head] + v[head + 2]) * 0.5
				var heading := v[head + 1] - base
				# Positive to the left.
				var angle := rad_to_deg(atan2(-heading.x, heading.y)) * side
				if severity == 1:
					angle = absf(angle)
				near(angle, PaceSign.TURNS[severity - 1], 0.5, "%d side %d" % [severity, side])
				check(angle < last, "less bent than the one below")
				last = angle
				# The first corner of the first joint is the foot of the arrow.
				check((v[head + 1].x - v[0].x) * side < 0.0, "the tip is on that side of the foot, %d" % severity)
	sign.free()


func test_bar_runs_down() -> void:
	var sign := PaceSign.new()
	var last := 2.0
	for distance: float in [300.0, 150.0, 100.0, 40.0, 5.0]:
		_show(sign, [_turn(1, 3, distance)])
		check(sign.bar.visible and sign.bar.scale.x <= last, "shorter at %d" % distance)
		last = sign.bar.scale.x
	near(last, 5.0 / PaceSign.BAR_RANGE, 0.001, "in proportion")
	_show(sign, [_turn(1, 3, 0.0)])
	check(not sign.bar.visible, "gone in the corner")
	check(not sign.next.visible and sign.main.visible, "one note, one picture")
	_show(sign, [])
	check(not sign.main.visible and not sign.next.visible and not sign.bar.visible, "nothing to say")
	_show(sign, [_turn(1, 1, 75.0)])
	var red := sign.bar.mesh
	_show(sign, [_turn(1, 6, 75.0)])
	check(sign.bar.mesh != red, "the bar takes the colour")
	sign.free()


## A whole lap from a real track: nothing is built while driving.
func test_round_the_lap() -> void:
	var t := Track.build(load("res://data/tracks/loop.tres"), false)
	var p := PaceNotes.build(t)
	var sign := PaceSign.new()
	var meshes := {}
	for note in _every_note():
		_show(sign, [note, note])
		meshes[sign.main.mesh] = true
		meshes[sign.next.mesh] = true
		meshes[sign.bar.mesh] = true
	var s := 0.0
	while s < t.length:
		sign.update(p.ahead(s), 30.0)
		check(meshes.has(sign.main.mesh) and meshes.has(sign.next.mesh)
				and (not sign.bar.visible or meshes.has(sign.bar.mesh)), "made beforehand")
		s += 3.0
	sign.free()
