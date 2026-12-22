class_name Scatter
extends RefCounted
## Everything that grows or lies about: the forest, bushes and rocks, and the grass and loose stones
## along the road that give the sense of speed. Placed from a seed, drawn with one MultiMesh per cell and
## kind near the driver and one merged low-detail mesh per cell further out.

enum Kind { PINE, GOLD, BIRCH, RUST, BUSH_OLIVE, BUSH_RUST, ROCK, GRASS, STONE }

const TREES: Array[int] = [Kind.PINE, Kind.GOLD, Kind.BIRCH, Kind.RUST]
const CELL := 64.0
const SMALL_CELL := 40.0
## Cell distance at which full trees give way to the simple ones.
const NEAR := 54.0
const GRASS_RANGE := 54.0
const STONE_RANGE := 40.0
## Trunks keep this far from the road edge.
const TREE_CLEARANCE := 4.4
## Height and radius pairs from the ground up, for the shadow each kind casts.
const PROFILES := {
	Kind.PINE: [0.0, 0.25, 1.3, 0.25, 1.5, 2.3, 3.4, 1.0, 3.5, 1.95, 5.3, 0.75, 5.4, 1.5, 7.1, 0.5, 7.2, 1.0, 9.3, 0.05],
	Kind.GOLD: [0.0, 0.25, 2.0, 0.25, 2.4, 1.4, 3.6, 2.5, 5.0, 2.2, 6.4, 0.4],
	Kind.BIRCH: [0.0, 0.16, 2.8, 0.16, 3.3, 1.0, 5.0, 1.5, 6.8, 1.15, 8.2, 0.2],
	Kind.RUST: [0.0, 0.16, 0.8, 0.16, 1.1, 1.3, 2.3, 1.4, 3.8, 0.2],
	Kind.BUSH_OLIVE: [0.0, 0.8, 0.5, 1.0, 1.15, 0.2],
	Kind.BUSH_RUST: [0.0, 0.6, 0.4, 0.8, 0.85, 0.15],
	Kind.ROCK: [0.0, 1.0, 0.45, 0.8, 0.8, 0.15],
}
## Looks with other plants cast other shadows. Kinds keep their slots: in the coast look PINE and GOLD are
## wind-bent pines and RUST a flowering shrub; in the canyon PINE is a bare tree, GOLD a juniper.
const LOOK_PROFILES := {
	&"coast": {
		Kind.PINE: [0.0, 0.2, 2.6, 0.2, 3.2, 2.0, 4.4, 1.6, 5.8, 0.2],
		Kind.GOLD: [0.0, 0.25, 3.0, 0.25, 3.6, 2.6, 4.6, 2.3, 5.2, 0.3],
		Kind.RUST: [0.0, 0.3, 0.4, 1.3, 1.6, 1.0, 2.2, 0.2],
	},
	&"canyon": {
		Kind.PINE: [0.0, 0.22, 2.4, 0.2, 3.0, 0.9, 4.2, 0.6, 5.0, 0.05],
		Kind.GOLD: [0.0, 0.3, 0.8, 0.4, 1.2, 1.5, 2.6, 1.2, 3.4, 0.2],
		Kind.RUST: [0.0, 0.4, 0.5, 0.9, 1.5, 0.2],
	},
}
const RADIUS := {Kind.PINE: 2.3, Kind.GOLD: 2.6, Kind.BIRCH: 1.6, Kind.RUST: 1.5,
		Kind.BUSH_OLIVE: 1.1, Kind.BUSH_RUST: 0.9, Kind.ROCK: 1.0}


## Flat-shaded triangles of one plant or stone, with a palette shade per corner.
class Shape:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()

	## Corners counter-clockwise seen from the front.
	func tri(a: Vector3, b: Vector3, d: Vector3, row: StringName, sa: float, sb: float, sd: float,
			oa := 1.0, ob := 1.0, od := 1.0) -> void:
		var normal := (b - a).cross(d - a).normalized()
		for corner in [[a, sa, oa], [d, sd, od], [b, sb, ob]]:
			v.append(corner[0])
			n.append(normal)
			uv.append(Palette.uv(row, corner[1]))
			c.append(Color(corner[2], 0.0, 0.0, 1.0))

	## One skirt of a conifer: a jagged rim and a point, optionally with a snowy or sunlit cap and an underside.
	func tier(low: float, high: float, radius: float, sides: int, turn: float, row: StringName, cap: StringName,
			shade: float, under: bool, split := 0.0) -> void:
		var top := Vector3(0.0, high, 0.0)
		var rim: PackedVector3Array = []
		for k in sides:
			var a := turn + TAU * k / sides
			var out := radius * (1.0 if k % 2 == 0 else 0.76)
			rim.append(Vector3(cos(a) * out, low + (0.0 if k % 2 == 0 else (high - low) * 0.12), -sin(a) * out))
		for k in sides:
			var a := rim[k]
			var b := rim[(k + 1) % sides]
			if split > 0.0:
				var am := a.lerp(top, split)
				var bm := b.lerp(top, split)
				tri(a, b, bm, row, shade - 0.25, shade - 0.25, shade + 0.1, 0.85, 0.85, 1.0)
				tri(a, bm, am, row, shade - 0.25, shade + 0.1, shade + 0.1, 0.85, 1.0, 1.0)
				tri(am, bm, top, cap, shade + 0.15, shade + 0.15, shade + 0.4)
			else:
				tri(a, b, top, row, shade - 0.2, shade - 0.2, shade + 0.3, 0.85, 0.85, 1.0)
			if under:
				tri(b, a, Vector3(0.0, low + (high - low) * 0.2, 0.0), row, 0.35, 0.35, 0.3, 0.85, 0.85, 0.75)

	## A lumpy ball from an icosahedron, lighter on top. detail 1 cuts every face in four.
	func blob(at: Vector3, radii: Vector3, row: StringName, shade: float, detail: int, jitter: float,
			rng: RandomNumberGenerator, spread := 0.3) -> void:
		var t := (1.0 + sqrt(5.0)) * 0.5
		var p: Array[Vector3] = []
		for q: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
				Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
				Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
			p.append(q.normalized() * (1.0 + rng.randf_range(-jitter, jitter)))
		var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6,
				7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
		var mids := {}
		var mid := func(i: int, j: int) -> int:
			var key := Vector2i(mini(i, j), maxi(i, j))
			if not mids.has(key):
				mids[key] = p.size()
				p.append((p[i] + p[j]).normalized() * (1.0 + rng.randf_range(-jitter, jitter)))
			return mids[key]
		if detail > 0:
			var fine := []
			for f in range(0, faces.size(), 3):
				var a: int = faces[f]
				var b: int = faces[f + 1]
				var d: int = faces[f + 2]
				var ab: int = mid.call(a, b)
				var bd: int = mid.call(b, d)
				var da: int = mid.call(d, a)
				fine.append_array([a, ab, da, ab, b, bd, da, bd, d, ab, bd, da])
			faces = fine
		for f in range(0, faces.size(), 3):
			var a := p[faces[f]]
			var b := p[faces[f + 1]]
			var d := p[faces[f + 2]]
			var lift := rng.randf_range(-0.04, 0.04)
			var s := func(q: Vector3) -> float: return shade + q.y * spread + lift
			var o := func(q: Vector3) -> float: return clampf(0.84 + q.y * 0.25, 0.6, 1.0)
			tri(at + a * radii, at + b * radii, at + d * radii, row, s.call(a), s.call(b), s.call(d),
					o.call(a), o.call(b), o.call(d))

	## A few flat faces standing for a ball seen from afar: a point on top, and one below unless it lies down.
	func lump(at: Vector3, radii: Vector3, row: StringName, shade: float, under: bool, sides := 5) -> void:
		var rim: PackedVector3Array = []
		for k in sides:
			var a := TAU * k / sides + at.x
			rim.append(at + Vector3(cos(a), -0.1, -sin(a)) * radii)
		var top := at + Vector3(0.0, radii.y, 0.0)
		for k in sides:
			var a := rim[k]
			var b := rim[(k + 1) % sides]
			tri(a, b, top, row, shade - 0.1, shade - 0.1, shade + 0.3, 0.85, 0.85, 1.0)
			if under:
				tri(b, a, at - Vector3(0.0, radii.y * 0.8, 0.0), row, shade - 0.2, shade - 0.2, shade - 0.3, 0.8, 0.8, 0.7)

	## Takes away the faces that look down into the ground.
	func drop_undersides() -> void:
		for k in range(v.size() - 3, -1, -3):
			if n[k].y < -0.55:
				for j in 3:
					v.remove_at(k)
					n.remove_at(k)
					uv.remove_at(k)
					c.remove_at(k)

	func trunk(low: float, high: float, r0: float, r1: float, sides: int, row: StringName, shade: float) -> void:
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var d0 := Vector3(cos(a0), 0.0, -sin(a0))
			var d1 := Vector3(cos(a1), 0.0, -sin(a1))
			var a := d0 * r0 + Vector3(0.0, low, 0.0)
			var b := d1 * r0 + Vector3(0.0, low, 0.0)
			var cc := d1 * r1 + Vector3(0.0, high, 0.0)
			var d := d0 * r1 + Vector3(0.0, high, 0.0)
			tri(a, b, cc, row, shade, shade, shade + 0.1)
			tri(a, cc, d, row, shade, shade + 0.1, shade + 0.1)

	## A tapered branch from a to b, open at both ends.
	func limb(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, row: StringName, shade: float) -> void:
		var axis := (b - a).normalized()
		var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
		var w := axis.cross(u)
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var d0 := u * cos(a0) + w * sin(a0)
			var d1 := u * cos(a1) + w * sin(a1)
			tri(a + d0 * r0, a + d1 * r0, b + d1 * r1, row, shade - 0.15, shade - 0.15, shade + 0.15)
			tri(a + d0 * r0, b + d1 * r1, b + d0 * r1, row, shade - 0.15, shade + 0.15, shade + 0.15)

	## Stretches and then moves the corners added since `from`.
	func shift(from: int, by: Vector3, stretch := Vector3.ONE) -> void:
		for k in range(from, v.size()):
			v[k] = v[k] * stretch + by

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_COLOR] = c
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## One placed thing.
class Item:
	var at := Vector3.ZERO
	var size := 1.0
	var yaw := 0.0
	var tone := 0.0


## Kind -> Array[Item].
var items := {}
var near_shapes := {}
var far_shapes := {}
var winter := false
var look := &"autumn"
var triangles_far := 0

var _track: Track
var _ground: TrackMesh
var _rng := RandomNumberGenerator.new()
var _keep: Array[Vector3] = []
var _forest := FastNoiseLite.new()
var _species := FastNoiseLite.new()
## Where the canyon's crests end, along the lap.
var _jumps := PackedFloat32Array()


func _init() -> void:
	for kind: int in Kind.values():
		items[kind] = []


func count(kind: int) -> int:
	return (items[kind] as Array).size()


## keep_clear: circles (x, z, radius) that nothing tall may grow in.
func plan(t: Track, ground: TrackMesh, keep_clear: Array[Vector3]) -> void:
	_track = t
	_ground = ground
	winter = t.winter
	look = ground.look
	_keep = keep_clear.duplicate()
	_rng.seed = 90210
	_forest.seed = 33
	_forest.frequency = 0.019
	_species.seed = 77
	_species.frequency = 0.012
	_make_shapes()
	if look == &"coast":
		_coast_shapes()
	elif look == &"canyon":
		_canyon_shapes()
	_open_corners()
	_plant_roadside()
	_plant_forest()
	_plant_rocks()
	if look == &"coast":
		_shore_rocks()
	_strew()
	if look == &"coast":
		_marram()


## Keeps the inside of tight bends open, so the driver can see where the road goes.
func _open_corners() -> void:
	for i in range(0, _track.count, 3):
		var bend := _track.curvature[i]
		if absf(bend) < 1.0 / 48.0:
			continue
		# Positive curvature turns left, so the inside is towards negative d.
		var p := _track.pos[i] - _track.right[i] * signf(bend) * (_track.half_width[i] + 10.0)
		_keep.append(Vector3(p.x, p.z, 8.5))


func _clear_of(x: float, z: float, margin: float) -> bool:
	for k in _keep:
		var dx := x - k.x
		var dz := z - k.y
		var r := k.z + margin
		if dx * dx + dz * dz < r * r:
			return false
	return true


func _add(kind: int, x: float, z: float, size: float, edge: float, sink := 0.05) -> void:
	var item := Item.new()
	item.at = Vector3(x, _ground.visible_y(x, z, edge) - sink, z)
	# Nothing grows in the sea, and the shore stays open so that the water can be seen.
	if _ground.look == &"coast" and (item.at.y < _ground.sea + (2.0 if kind in TREES else 0.7)
			or (kind in TREES and x > _ground.shore_x(z) - 26.0 and _rng.randf() < 0.85)):
		return
	# Dunes are bare sand: nothing but their own grass grows there.
	if kind != Kind.GRASS and kind != Kind.STONE and _ground.dune_at(x, z) > 0.25:
		return
	item.size = size
	item.yaw = _rng.randf() * TAU
	# Neighbours share a tone, so groves read as groves.
	item.tone = _species.get_noise_2d(x * 3.0 + 500.0, z * 3.0) * 0.22 + _rng.randf_range(-0.09, 0.09)
	# The sea wind has bent every pine the same way.
	if look == &"coast" and kind in TREES:
		item.yaw = _rng.randf_range(-0.4, 0.4)
	(items[kind] as Array).append(item)


func _tree_kind(x: float, z: float) -> int:
	if look == &"coast":
		if _rng.randf() < 0.12:
			return Kind.RUST
		return Kind.GOLD if _species.get_noise_2d(x, z) > 0.08 else Kind.PINE
	if look == &"canyon":
		var pick := _rng.randf()
		if pick < 0.66:
			return Kind.GOLD
		return Kind.PINE if pick < 0.86 else Kind.RUST
	if maxf(absf(x), absf(z)) > 215.0:
		return Kind.PINE
	if _rng.randf() < 0.07:
		return Kind.RUST
	var m := _species.get_noise_2d(x, z) + _rng.randf_range(-0.06, 0.06)
	if m > 0.14:
		return Kind.GOLD
	if m < -0.22:
		return Kind.BIRCH
	return Kind.PINE


## A loose line of trees beside the road: their shadows stripe it and they rush past the windows.
func _plant_roadside() -> void:
	for side: int in [-1, 1]:
		var i := 1 + (1 if side > 0 else 0)
		while i < _track.count:
			var mood := _forest.get_noise_2d(i * 3.1, side * 90.0)
			# Trees on the sunny side are the ones that lay shadows over the road.
			var sunny := _track.right[i].dot(Materials.sun_direction()) * side > 0.15
			var bar := -0.3 if sunny else -0.12
			if look != &"autumn":
				bar = 0.04 if look == &"coast" else 0.18
			if mood > bar:
				var j := i
				var d := (_track.half_width[j] + _rng.randf_range(TREE_CLEARANCE + 0.2, 7.0 if sunny else 9.0)) * side
				var p := _track.pos[j] + _track.right[j] * d + _track.dir[j] * _rng.randf_range(-2.0, 2.0)
				var edge := _ground.edge_distance(p.x, p.z)
				if edge >= TREE_CLEARANCE and _clear_of(p.x, p.z, 1.0):
					_add(_tree_kind(p.x, p.z), p.x, p.z, _rng.randf_range(0.95, 1.35) if sunny else _rng.randf_range(0.8, 1.15),
							edge, 0.12)
				# A second rank on the sunny side reaches the road with the tips of long shadows.
				var back := p + _track.right[j] * side * _rng.randf_range(3.5, 5.5) + _track.dir[j] * _rng.randf_range(-3.0, 3.0)
				var behind := _ground.edge_distance(back.x, back.z)
				if look != &"canyon" and sunny and _rng.randf() < (0.7 if look == &"autumn" else 0.35) and behind >= TREE_CLEARANCE + 2.0 and _clear_of(back.x, back.z, 1.0):
					_add(_tree_kind(back.x, back.z), back.x, back.z, _rng.randf_range(1.0, 1.4), behind, 0.15)
			i += (2 if sunny else 3) + _rng.randi_range(0, 3)


func _plant_forest() -> void:
	const STEP := 6.4
	var steps := int(496.0 / STEP)
	for iz in steps:
		for ix in steps:
			var x := ix * STEP - 248.0 + _rng.randf_range(-2.8, 2.8)
			var z := iz * STEP - 248.0 + _rng.randf_range(-2.8, 2.8)
			var edge := _ground.edge_distance(x, z)
			var wood := _forest.get_noise_2d(x, z)
			var far := maxf(absf(x), absf(z)) > 185.0
			var chance := smoothstep(-0.02, 0.2, wood) * 0.97
			if far:
				chance = maxf(chance, 0.45)
			if look == &"coast":
				chance *= 0.6 if x < 60.0 else 0.3
			elif look == &"canyon":
				chance = 0.02 + chance * 0.07
			if edge < 9.0 or not _clear_of(x, z, 1.5):
				continue
			if _rng.randf() < chance:
				var tall := 1.0 + clampf(wood, -0.1, 0.4) * 0.6
				_add(_tree_kind(x, z), x, z, _rng.randf_range(0.75, 1.2) * tall, edge, 0.15)
				if _rng.randf() < 0.14:
					_bush(x + _rng.randf_range(2.0, 3.5), z + _rng.randf_range(-3.0, 3.0))
			elif _rng.randf() < (0.05 if look == &"autumn" else 0.16):
				_bush(x, z)
	# Bushes crowd the edge of the road corridor.
	for i in _track.count:
		for side: int in [-1, 1]:
			if _rng.randf() > (0.22 if look == &"autumn" else 0.4) or _forest.get_noise_2d(i * 5.0, side * 40.0 + 300.0) < -0.12:
				continue
			var p := _track.pos[i] + _track.right[i] * side * (_track.half_width[i] + _rng.randf_range(3.6, 9.0))
			for k in _rng.randi_range(1, 3):
				_bush(p.x + _rng.randf_range(-1.4, 1.4) * k, p.z + _rng.randf_range(-1.4, 1.4) * k)


func _bush(x: float, z: float) -> void:
	var edge := _ground.edge_distance(x, z)
	if edge < 3.2 or not _clear_of(x, z, -3.0):
		return
	var kind := Kind.BUSH_RUST if _species.get_noise_2d(x * 2.0, z * 2.0 + 200.0) > 0.05 else Kind.BUSH_OLIVE
	# The other looks have one kind of bush: a draw call less in every cell.
	if look != &"autumn":
		kind = Kind.BUSH_OLIVE
	_add(kind, x, z, _rng.randf_range(0.65, 1.3), edge, 0.1)


func _plant_rocks() -> void:
	for i in _track.count:
		for side: int in [-1, 1]:
			if _rng.randf() > (0.09 if look == &"autumn" else (0.2 if look == &"canyon" else 0.14)):
				continue
			var p := _track.pos[i] + _track.right[i] * side * (_track.half_width[i] + _rng.randf_range(3.4, 7.5))
			var edge := _ground.edge_distance(p.x, p.z)
			if edge > 3.2 and _clear_of(p.x, p.z, -2.0):
				for k in _rng.randi_range(1, 3):
					var q := p + Vector3(_rng.randf_range(-0.7, 0.7), 0.0, _rng.randf_range(-0.7, 0.7)) * k
					var near := _ground.edge_distance(q.x, q.z)
					if near > 2.8:
						var size := _rng.randf_range(0.14, 0.42) if look != &"canyon" else _rng.randf_range(0.3, 0.95)
						_add(Kind.ROCK, q.x, q.z, _passable(size, q, near), near, 0.08)
	var groups := 0
	while groups < (150 if look == &"canyon" else 70):
		var x := _rng.randf_range(-210.0, 210.0)
		var z := _rng.randf_range(-210.0, 210.0)
		var edge := _ground.edge_distance(x, z)
		if edge < 9.0 or not _clear_of(x, z, 3.0):
			continue
		groups += 1
		var big := _rng.randf_range(0.9, 2.1)
		for k in _rng.randi_range(2, 4):
			var px := x + _rng.randf_range(-1.5, 1.5) * k
			var pz := z + _rng.randf_range(-1.5, 1.5) * k
			var near := _ground.edge_distance(px, pz)
			if near > 4.0:
				_add(Kind.ROCK, px, pz, _passable(big / (1.0 + k * 0.7), Vector3(px, 0.0, pz), near), near, 0.2)


## Canyon rocks near the road stay under the size that gets a collision box (0.7), so none catches a car
## running wide, and none at all gets one beside the landing of a jump.
func _passable(size: float, at: Vector3, edge: float) -> float:
	if look != &"canyon":
		return size
	if edge < 6.5:
		if _jumps.is_empty():
			for note: Dictionary in PaceNotes.build(_track).notes:
				if note.kind == PaceNotes.Kind.CREST:
					_jumps.append(float(note.end))
		var s := _track.locate(at).x
		for end in _jumps:
			if s > end - 15.0 and s < end + 40.0:
				return minf(size, 0.69)
	return minf(size, maxf(0.69, (edge - 3.5) / 0.8))


## Boulders in heaps along the water line.
func _shore_rocks() -> void:
	var z := -225.0
	while z < 225.0:
		z += _rng.randf_range(5.0, 16.0)
		var line := _ground.shore_x(z)
		var x := line + _rng.randf_range(-4.0, 1.5)
		var big := _rng.randf_range(0.5, 1.9)
		for k in _rng.randi_range(2, 5):
			var p := Vector2(x + _rng.randf_range(-1.6, 1.6) * k * 0.6, z + _rng.randf_range(-1.5, 1.5) * k * 0.6)
			var edge := _ground.edge_distance(p.x, p.y)
			if edge > 5.0 and _clear_of(p.x, p.y, 0.5):
				_add(Kind.ROCK, p.x, p.y, big / (1.0 + k * 0.45), edge, 0.15)


## Clumps of tall beach grass along the crests of the dunes.
func _marram() -> void:
	for dune in _ground.dunes:
		for clump in 7:
			var x := dune.x + _rng.randf_range(-0.7, 0.7) * dune.z
			var z := dune.y + _rng.randf_range(-0.7, 0.7) * dune.z
			for k in 4:
				var px := x + _rng.randf_range(-0.8, 0.8)
				var pz := z + _rng.randf_range(-0.8, 0.8)
				var edge := _ground.edge_distance(px, pz)
				if edge > 4.0 and _ground.dune_at(px, pz) > 0.4:
					_add(Kind.GRASS, px, pz, _rng.randf_range(1.5, 2.6), edge, 0.05)


## Grass tufts and loose stones, thickest within four metres of the road edge.
func _strew() -> void:
	var bank := 1.0 if winter else 0.0
	for i in _track.count:
		var loose := _track.surface[i] != Track.TARMAC
		var half := _track.half_width[i]
		for side: int in [-1, 1]:
			var curb := (_track.curb_right if side > 0 else _track.curb_left)[i] == 1
			var start := 0.75 if curb else 0.0
			for k in 11:
				var out := 0.0
				if k < 9:
					out = lerpf(1.2 + start + bank * 1.1, 4.3 + bank, pow(_rng.randf(), 1.5))
				else:
					out = _rng.randf_range(4.3, 9.5)
				if winter and k % 2 == 1:
					continue
				# Dry country has few tufts, and sand right down to the road.
				if (look == &"canyon" and k % 3 != 0) or (look == &"coast" and k % 4 == 3):
					continue
				var size := _rng.randf_range(0.7, 1.25) * (0.7 if out < 1.8 else 1.0)
				_strew_one(Kind.GRASS, i, side, half + out, size, 0.8, 0.025)
			var stones := 10 if loose else 3
			for k in stones:
				var out := _rng.randf_range(-0.55, 1.7) if loose else _rng.randf_range(0.35 + start, 1.9)
				if winter:
					out = _rng.randf_range(-0.5, 0.45)
					if k > 2:
						continue
				var size := _rng.randf_range(0.55, 1.5) * (0.6 if out < 0.0 else 1.0)
				_strew_one(Kind.STONE, i, side, half + out, size, -1.0, 0.012)
		if loose and not winter and i % 2 == 0:
			# A few stones left on the crown.
			_strew_one(Kind.STONE, i, 1, _rng.randf_range(-0.4, 0.4), 0.55, -INF, 0.01)


func _strew_one(kind: int, i: int, side: int, d: float, size: float, min_edge: float, sink: float) -> void:
	var p := _track.pos[i] + _track.right[i] * d * side + _track.dir[i] * _rng.randf_range(-1.0, 1.0)
	var edge := _ground.edge_distance(p.x, p.z)
	if edge >= min_edge:
		_add(kind, p.x, p.z, size, edge, sink)


# --- Shapes --------------------------------------------------------------------------------------------

func _make_shapes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var tip: StringName = &"pine_tip" if winter else &"pine"
	var s := Shape.new()
	s.trunk(-0.2, 2.2, 0.26, 0.16, 5, &"trunk", 0.4)
	var tiers := [[1.4, 4.3, 2.3], [3.4, 6.0, 1.95], [5.3, 7.7, 1.5], [7.0, 9.3, 1.05]]
	for k in 4:
		var t: Array = tiers[k]
		s.tier(t[0], t[1], t[2], 8, k * 0.9, &"pine", tip, 0.42 + k * 0.1, true, 0.5 if winter or k > 1 else 0.0)
	near_shapes[Kind.PINE] = s
	s = Shape.new()
	s.tier(1.3, 4.9, 2.2, 6, 0.0, &"pine", tip, 0.45, false)
	s.tier(3.6, 7.0, 1.75, 6, 0.6, &"pine", tip, 0.55, false)
	s.tier(5.8, 9.3, 1.25, 6, 1.2, &"pine", tip, 0.68, false)
	far_shapes[Kind.PINE] = s

	s = Shape.new()
	s.trunk(-0.2, 3.0, 0.26, 0.14, 6, &"trunk", 0.5)
	s.blob(Vector3(0.0, 4.2, 0.0), Vector3(1.9, 1.75, 1.9), &"leaf_gold", 0.54, 1, 0.16, rng)
	s.blob(Vector3(1.55, 3.3, 0.5), Vector3(1.25, 1.0, 1.25), &"leaf_gold", 0.4, 0, 0.16, rng)
	s.blob(Vector3(-1.45, 3.7, -0.3), Vector3(1.3, 1.05, 1.3), &"leaf_gold", 0.6, 0, 0.16, rng)
	s.blob(Vector3(-0.25, 5.65, 0.35), Vector3(1.35, 1.15, 1.35), &"leaf_gold", 0.78, 0, 0.16, rng)
	near_shapes[Kind.GOLD] = s
	s = Shape.new()
	s.trunk(-0.2, 2.4, 0.26, 0.2, 3, &"trunk", 0.5)
	s.blob(Vector3(0.0, 4.25, 0.0), Vector3(2.6, 2.3, 2.6), &"leaf_gold", 0.56, 0, 0.14, rng)
	far_shapes[Kind.GOLD] = s

	s = Shape.new()
	var bands := [[-0.2, 0.9, &"birch"], [0.9, 1.05, &"trunk"], [1.05, 2.6, &"birch"], [2.6, 2.72, &"trunk"],
			[2.72, 5.6, &"birch"]]
	for b: Array in bands:
		var r0 := lerpf(0.17, 0.07, clampf(b[0] / 5.6, 0.0, 1.0))
		var r1 := lerpf(0.17, 0.07, clampf(b[1] / 5.6, 0.0, 1.0))
		s.trunk(b[0], b[1], r0, r1, 6, b[2], 0.6)
	var leaf: StringName = &"leaf_gold"
	s.blob(Vector3(0.15, 4.7, 0.1), Vector3(1.35, 1.5, 1.35), leaf, 0.72, 0, 0.14, rng)
	s.blob(Vector3(-0.35, 5.9, -0.15), Vector3(1.2, 1.35, 1.2), leaf, 0.8, 0, 0.14, rng)
	s.blob(Vector3(0.2, 7.0, 0.05), Vector3(0.9, 1.2, 0.9), leaf, 0.88, 0, 0.14, rng)
	s.blob(Vector3(0.75, 3.7, -0.35), Vector3(0.75, 0.8, 0.75), leaf, 0.62, 0, 0.14, rng)
	near_shapes[Kind.BIRCH] = s
	s = Shape.new()
	s.trunk(-0.2, 4.0, 0.17, 0.1, 3, &"birch", 0.6)
	s.blob(Vector3(0.0, 5.7, 0.0), Vector3(1.45, 2.5, 1.45), leaf, 0.76, 0, 0.14, rng)
	far_shapes[Kind.BIRCH] = s

	s = Shape.new()
	s.trunk(-0.2, 1.4, 0.18, 0.1, 5, &"trunk", 0.4)
	s.blob(Vector3(0.0, 1.9, 0.0), Vector3(1.45, 1.2, 1.45), &"leaf_rust", 0.5, 0, 0.14, rng)
	s.blob(Vector3(0.25, 2.8, -0.15), Vector3(1.05, 1.1, 1.05), &"leaf_rust", 0.66, 0, 0.14, rng)
	s.blob(Vector3(-0.7, 1.6, 0.5), Vector3(0.8, 0.7, 0.8), &"leaf_rust", 0.42, 0, 0.14, rng)
	s.blob(Vector3(0.0, 3.5, 0.0), Vector3(0.55, 0.65, 0.55), &"leaf_rust", 0.8, 0, 0.14, rng)
	near_shapes[Kind.RUST] = s
	s = Shape.new()
	s.trunk(-0.2, 1.2, 0.18, 0.14, 3, &"trunk", 0.4)
	s.blob(Vector3(0.0, 2.35, 0.0), Vector3(1.4, 1.6, 1.4), &"leaf_rust", 0.56, 0, 0.14, rng)
	far_shapes[Kind.RUST] = s

	for pair: Array in [[Kind.BUSH_OLIVE, &"leaf_olive", 1.0], [Kind.BUSH_RUST, &"leaf_rust", 0.8]]:
		var k: float = pair[2]
		s = Shape.new()
		s.blob(Vector3(0.0, 0.4, 0.0) * k, Vector3(0.85, 0.75, 0.85) * k, pair[1], 0.55, 0, 0.18, rng)
		s.blob(Vector3(0.65, 0.25, 0.2) * k, Vector3(0.6, 0.55, 0.6) * k, pair[1], 0.45, 0, 0.18, rng)
		s.blob(Vector3(-0.45, 0.3, -0.45) * k, Vector3(0.65, 0.6, 0.65) * k, pair[1], 0.66, 0, 0.18, rng)
		near_shapes[pair[0]] = s
		s = Shape.new()
		s.blob(Vector3(0.1, 0.35, 0.0) * k, Vector3(1.15, 0.8, 1.05) * k, pair[1], 0.55, 0, 0.18, rng)
		far_shapes[pair[0]] = s

	s = Shape.new()
	s.blob(Vector3(0.0, 0.2, 0.0), Vector3(1.0, 0.62, 0.85), &"rock", 0.55, 0, 0.3, rng, 0.35)
	near_shapes[Kind.ROCK] = s
	far_shapes[Kind.ROCK] = s

	near_shapes[Kind.GRASS] = _tuft(rng)
	s = Shape.new()
	var ring: PackedVector3Array = [Vector3(0.05, 0.012, 0.0), Vector3(0.008, 0.016, -0.04),
			Vector3(-0.045, 0.008, -0.006), Vector3(0.0, 0.014, 0.036)]
	var stone: StringName = &"gravel"
	for k in 4:
		s.tri(ring[k], ring[(k + 1) % 4], Vector3(0.004, 0.048, 0.0), stone, 0.45, 0.6, 1.0)
		s.tri(ring[(k + 1) % 4], ring[k], Vector3(0.0, -0.01, 0.0), stone, 0.2, 0.2, 0.1)
	near_shapes[Kind.STONE] = s


## A clump of thick blades, three faces each.
func _tuft(rng: RandomNumberGenerator) -> Shape:
	var s := Shape.new()
	# The coast and canyon put their triangles into rocks and water instead.
	var blades := 6 if look == &"autumn" else 4
	for blade in blades:
		var turn := blade * TAU / blades + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(turn), 0.0, -sin(turn))
		var foot := out * rng.randf_range(0.02, 0.09)
		var tip := foot + out * rng.randf_range(0.03, 0.11) + Vector3(0.0, rng.randf_range(0.12, 0.25), 0.0)
		var row: StringName = &"grass_dry" if blade % 3 != 0 else &"verge"
		if look == &"canyon":
			row = &"leaf_olive"
		var dark := 0.35
		var light := 0.85
		if winter:
			row = &"grass_dry" if blade % 3 != 0 else &"earth"
			dark = 0.0
			light = 0.35 if blade % 3 != 0 else 0.9
		var base: PackedVector3Array = []
		for k in 3:
			var a := turn + k * TAU / 3.0
			base.append(foot + Vector3(cos(a), 0.0, -sin(a)) * 0.036)
		for k in 3:
			s.tri(base[k], base[(k + 1) % 3], tip, row, dark, dark, light, 0.75, 0.75, 1.0)
	return s


## Wind-bent pines and round bushes. -X is downwind.
func _coast_shapes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	var cap: StringName = &"pine_tip"
	var lean := Vector3(-1.0, 0.0, 0.0)
	# [height, radius, how far downwind the crown's middle sits]
	var crowns := [[2.9, 2.25, 0.8], [4.0, 1.8, 1.35], [4.95, 1.2, 1.8]]
	var s := Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(-0.25, 2.0, 0.0), 0.24, 0.17, 5, &"trunk", 0.45)
	s.limb(Vector3(-0.25, 2.0, 0.0), Vector3(-1.0, 3.7, 0.0), 0.17, 0.11, 5, &"trunk", 0.45)
	s.limb(Vector3(-1.0, 3.7, 0.0), Vector3(-1.8, 5.0, 0.0), 0.11, 0.06, 4, &"trunk", 0.45)
	for k in 3:
		var t: Array = crowns[k]
		var from := s.v.size()
		s.tier(t[0], t[0] + 1.15, t[1], 8, k * 0.8, &"pine", cap, 0.45 + k * 0.12, true, 0.5 if winter or k == 2 else 0.0)
		s.shift(from, lean * float(t[2]), Vector3(1.15, 1.0, 0.9))
	near_shapes[Kind.PINE] = s
	s = Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(-1.2, 4.0, 0.0), 0.24, 0.1, 3, &"trunk", 0.45)
	for k in 3:
		var t: Array = crowns[k]
		var from := s.v.size()
		s.tier(t[0], t[0] + 1.3, t[1], 6, k * 0.6, &"pine", cap, 0.5 + k * 0.12, false)
		s.shift(from, lean * float(t[2]), Vector3(1.15, 1.0, 0.9))
	far_shapes[Kind.PINE] = s

	# The broad umbrella pine.
	s = Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(-0.35, 2.6, 0.0), 0.26, 0.18, 6, &"trunk", 0.6)
	s.limb(Vector3(-0.35, 2.6, 0.0), Vector3(-1.3, 4.0, 0.2), 0.18, 0.1, 5, &"trunk", 0.6)
	s.limb(Vector3(-0.3, 2.4, 0.0), Vector3(0.5, 3.9, -0.3), 0.12, 0.07, 4, &"trunk", 0.6)
	s.blob(Vector3(-1.2, 4.35, 0.1), Vector3(2.2, 0.85, 1.9), &"pine", 0.62, 0, 0.12, rng)
	s.blob(Vector3(0.55, 4.15, -0.3), Vector3(1.35, 0.65, 1.3), &"pine", 0.5, 0, 0.16, rng)
	s.blob(Vector3(-2.6, 3.95, 0.25), Vector3(1.15, 0.55, 1.1), &"pine", 0.55, 0, 0.16, rng)
	near_shapes[Kind.GOLD] = s
	s = Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(-1.0, 4.0, 0.0), 0.26, 0.14, 3, &"trunk", 0.6)
	s.blob(Vector3(-1.0, 4.3, 0.0), Vector3(2.9, 1.0, 2.1), &"pine", 0.6, 0, 0.14, rng)
	far_shapes[Kind.GOLD] = s

	# Coral flowering shrub.
	s = Shape.new()
	s.blob(Vector3(0.0, 0.8, 0.0), Vector3(1.15, 1.0, 1.15), &"leaf_olive", 0.5, 0, 0.15, rng)
	s.blob(Vector3(0.35, 1.45, -0.1), Vector3(0.8, 0.7, 0.8), &"leaf_rust", 0.68, 0, 0.18, rng)
	s.blob(Vector3(-0.55, 1.15, 0.35), Vector3(0.62, 0.55, 0.62), &"leaf_rust", 0.55, 0, 0.18, rng)
	near_shapes[Kind.RUST] = s
	s = Shape.new()
	s.blob(Vector3(0.0, 1.0, 0.0), Vector3(1.3, 1.25, 1.3), &"leaf_rust", 0.55, 0, 0.15, rng)
	far_shapes[Kind.RUST] = s

	s = Shape.new()
	s.blob(Vector3(0.0, 0.42, 0.0), Vector3(0.95, 0.8, 0.95), &"leaf_olive", 0.55, 0, 0.14, rng)
	s.blob(Vector3(-0.8, 0.28, 0.3), Vector3(0.62, 0.55, 0.62), &"leaf_olive", 0.45, 0, 0.14, rng)
	s.blob(Vector3(0.6, 0.2, -0.35), Vector3(0.55, 0.45, 0.55), &"leaf_gold", 0.5, 0, 0.14, rng)
	near_shapes[Kind.BUSH_OLIVE] = s
	s = Shape.new()
	s.blob(Vector3(-0.15, 0.38, 0.0), Vector3(1.15, 0.8, 1.0), &"leaf_olive", 0.55, 0, 0.1, rng)
	far_shapes[Kind.BUSH_OLIVE] = s


## Bare trees, junipers and dry scrub.
func _canyon_shapes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 63
	var snow: StringName = &"rock_top"
	# The dead tree: limbs as [from, to, radius at each end].
	var trees := {
		Kind.PINE: [[Vector3(0, -0.2, 0), Vector3(0.15, 2.2, 0), 0.28, 0.19],
				[Vector3(0.15, 2.2, 0), Vector3(-0.2, 3.8, 0.1), 0.19, 0.11],
				[Vector3(-0.2, 3.8, 0.1), Vector3(0.1, 5.0, 0.0), 0.11, 0.05],
				[Vector3(0.1, 1.8, 0), Vector3(1.35, 3.0, 0.3), 0.13, 0.06],
				[Vector3(1.35, 3.0, 0.3), Vector3(1.5, 3.9, 0.2), 0.07, 0.04],
				[Vector3(0.0, 2.7, 0), Vector3(-1.3, 3.5, -0.4), 0.11, 0.045],
				[Vector3(-0.1, 3.5, 0.1), Vector3(0.7, 4.4, -0.5), 0.08, 0.04]],
	}
	for kind: int in trees:
		var s := Shape.new()
		for limb: Array in trees[kind]:
			s.limb(limb[0], limb[1], limb[2], limb[3], 5, &"birch", 0.5)
		near_shapes[kind] = s
		s = Shape.new()
		for k in [0, 3]:
			var limb: Array = trees[kind][k]
			s.limb(limb[0], limb[1], limb[2], maxf(limb[3], 0.1), 3, &"birch", 0.5)
		far_shapes[kind] = s

	var top: StringName = snow if winter else &"leaf_gold"
	var s := Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(0.2, 1.3, 0.0), 0.3, 0.2, 5, &"trunk", 0.5)
	s.blob(Vector3(0.0, 1.7, 0.0), Vector3(1.55, 1.05, 1.45), &"leaf_gold", 0.42, 0, 0.3, rng)
	s.blob(Vector3(0.55, 2.55, -0.2), Vector3(1.05, 0.85, 1.0), top, 0.65, 0, 0.3, rng)
	s.blob(Vector3(-0.85, 1.35, 0.4), Vector3(0.85, 0.6, 0.8), &"leaf_gold", 0.3, 0, 0.3, rng)
	s.blob(Vector3(-0.2, 3.1, 0.15), Vector3(0.6, 0.55, 0.6), top, 0.8, 0, 0.3, rng)
	near_shapes[Kind.GOLD] = s
	s = Shape.new()
	s.limb(Vector3(0.0, -0.2, 0.0), Vector3(0.1, 1.2, 0.0), 0.3, 0.2, 3, &"trunk", 0.5)
	s.lump(Vector3(0.0, 1.8, 0.0), Vector3(1.7, 1.0, 1.6), &"leaf_gold", 0.4, true)
	s.lump(Vector3(0.4, 2.55, -0.1), Vector3(1.1, 0.95, 1.05), &"leaf_gold", 0.6, false)
	far_shapes[Kind.GOLD] = s

	# Dry bushes: spiky fans of twigs and a low grey-green clump.
	for pair: Array in [[Kind.BUSH_OLIVE, &"leaf_olive", 1.0], [Kind.RUST, &"leaf_rust", 1.35]]:
		var k: float = pair[2]
		s = Shape.new()
		var spikes := 11 if pair[0] != Kind.RUST else 14
		for b in spikes:
			var turn := b * TAU * 0.381966 * 2.0
			var out := Vector3(cos(turn), 0.0, -sin(turn))
			var tip := out * rng.randf_range(0.35, 1.0) + Vector3(0.0, rng.randf_range(0.45, 1.15), 0.0)
			var side := Vector3(-out.z, 0.0, out.x) * 0.2
			var foot := out * 0.12
			var shade := rng.randf_range(0.45, 0.8)
			s.tri((foot - side) * k, (foot + out * 0.3) * k, tip * k, pair[1], shade - 0.3, shade - 0.1, shade + 0.3)
			s.tri((foot + out * 0.3) * k, (foot + side) * k, tip * k, pair[1], shade - 0.1, shade - 0.3, shade + 0.3)
			s.tri((foot + side) * k, (foot - side) * k, tip * k, pair[1], shade - 0.35, shade - 0.35, shade + 0.1)
		s.blob(Vector3(0.0, 0.2, 0.0) * k, Vector3(0.55, 0.4, 0.55) * k, pair[1], 0.35, 0, 0.3, rng)
		s.drop_undersides()
		near_shapes[pair[0]] = s
		s = Shape.new()
		s.lump(Vector3(0.0, 0.3, 0.0) * k, Vector3(0.85, 0.65, 0.85) * k, pair[1], 0.45, false)
		if pair[0] == Kind.RUST:
			s.lump(Vector3(0.0, 0.85, 0.0) * k, Vector3(0.55, 0.5, 0.55) * k, pair[1], 0.6, false)
		far_shapes[pair[0]] = s

	var s2 := Shape.new()
	s2.blob(Vector3(0.0, 0.25, 0.0), Vector3(1.0, 0.75, 0.85), &"rock", 0.55, 0, 0.34, rng, 0.4)
	s2.drop_undersides()
	near_shapes[Kind.ROCK] = s2
	var s3 := Shape.new()
	s3.lump(Vector3(0.0, 0.25, 0.0), Vector3(1.05, 0.75, 0.9), &"rock", 0.45, false)
	far_shapes[Kind.ROCK] = s3


# --- Shadows and drawing -------------------------------------------------------------------------------

func cast_shadows(bake: ShadowBake) -> void:
	var changed: Dictionary = LOOK_PROFILES.get(look, {})
	for kind: int in PROFILES:
		var flat: Array = changed.get(kind, PROFILES[kind])
		var profile: PackedVector2Array = []
		for k in range(0, flat.size(), 2):
			profile.append(Vector2(flat[k], flat[k + 1]))
		var tree := kind in TREES
		var key := "kind%d" % kind
		for item: Item in items[kind]:
			if item.size < 0.3:
				continue
			bake.caster(key, profile, item.at, item.size, 0.32 if tree else 0.22, RADIUS[kind] * 1.15)


func _cell(at: Vector3, side: float) -> Vector2i:
	return Vector2i(floori((at.x + 256.0) / side), floori((at.z + 256.0) / side))


## How bright a thing standing at the item is. Tall things look past their own shadow, towards the sun.
func _brightness(bake: ShadowBake, item: Item, kind: int, sunward: Vector3) -> float:
	var p := item.at
	if PROFILES.has(kind):
		p += sunward * (RADIUS[kind] * item.size + 0.8)
	return 0.6 + 0.4 * bake.lit(p.x, p.z)


func build(parent: Node3D, bake: ShadowBake, material: Material) -> void:
	var sun := Materials.sun_direction()
	var sunward := Vector3(sun.x, 0.0, sun.z).normalized()
	var meshes := {}
	for kind: int in near_shapes:
		meshes[kind] = (near_shapes[kind] as Shape).mesh()
	var far := {}
	var boxes := {}
	for kind: int in items:
		var small := kind == Kind.GRASS or kind == Kind.STONE
		var side := SMALL_CELL if small else CELL
		var cells := {}
		for item: Item in items[kind]:
			var key := _cell(item.at, side)
			if not cells.has(key):
				cells[key] = []
			(cells[key] as Array).append(item)
		for key: Vector2i in cells:
			var list: Array = cells[key]
			var box := _cell_box(key, side)
			var buffer := PackedFloat32Array()
			buffer.resize(list.size() * 20)
			var at := 0
			for item: Item in list:
				var basis := Basis(Vector3.UP, item.yaw).scaled(Vector3.ONE * item.size)
				var light := _brightness(bake, item, kind, sunward)
				for row in 3:
					buffer[at + row * 4] = basis.x[row]
					buffer[at + row * 4 + 1] = basis.y[row]
					buffer[at + row * 4 + 2] = basis.z[row]
					buffer[at + row * 4 + 3] = item.at[row]
				buffer[at + 12] = light
				buffer[at + 13] = light
				buffer[at + 14] = light
				buffer[at + 15] = 1.0
				buffer[at + 16] = item.tone
				at += 20
				# Loose pebbles are too small to matter in the distance.
				# In the canyon the small bushes and stones are dropped from the distance as well.
				if far_shapes.has(kind) and (kind != Kind.ROCK or item.size > 0.55) \
						and (look != &"canyon" or not kind in [Kind.ROCK, Kind.BUSH_OLIVE] or item.size > 0.95):
					if not far.has(key):
						far[key] = Shape.new()
						boxes[key] = box
					else:
						boxes[key] = (boxes[key] as AABB).merge(box)
					_append(far[key], far_shapes[kind], Transform3D(basis, item.at), item.tone, light)
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.use_colors = true
			multi.use_custom_data = true
			multi.mesh = meshes[kind]
			multi.instance_count = list.size()
			multi.buffer = buffer
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d_%d" % [Kind.keys()[kind], key.x, key.y]
			node.multimesh = multi
			node.material_override = material
			node.custom_aabb = box
			node.visibility_range_end = GRASS_RANGE if kind == Kind.GRASS else (STONE_RANGE if kind == Kind.STONE else NEAR)
			parent.add_child(node)
	for key: Vector2i in far:
		var shape: Shape = far[key]
		var node := MeshInstance3D.new()
		node.name = "Far_%d_%d" % [key.x, key.y]
		node.mesh = shape.mesh()
		node.material_override = material
		# Near and far must measure their distance from the same point, or trees double or vanish.
		node.custom_aabb = boxes[key]
		node.visibility_range_begin = NEAR
		parent.add_child(node)
		triangles_far += shape.v.size() / 3


## The same box for every kind in a cell: the visibility range is measured to its centre.
func _cell_box(key: Vector2i, side: float) -> AABB:
	var x := key.x * side - 256.0
	var z := key.y * side - 256.0
	var y := _track.ground.height_at(x + side * 0.5, z + side * 0.5)
	return AABB(Vector3(x - 4.0, y - 14.0, z - 4.0), Vector3(side + 8.0, 40.0, side + 8.0))


func _append(to: Shape, from: Shape, xf: Transform3D, tone: float, light: float) -> void:
	to.v.append_array(xf * from.v)
	to.n.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * from.n)
	to.uv.append_array(Transform2D(0.0, Vector2(tone, 0.0)) * from.uv)
	var shaded := from.c
	if light < 0.99:
		shaded = from.c.duplicate()
		for k in shaded.size():
			shaded[k].r *= light
	to.c.append_array(shaded)
