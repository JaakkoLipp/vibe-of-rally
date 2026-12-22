class_name Props
extends RefCounted
## Everything people put beside the road: the start gantry, barriers, signs, the service area, spectators,
## and the hill silhouettes past the edge of the map. Planned first (so shadows and collision know about
## it), then built into one mesh per sector.

const SECTOR := 128.0
const LAMPS := 5
const LAMP_HEIGHT := 4.55
const GANTRY_S := 3.0
## Height and radius (both per unit of radius) of the rock shapes, for their shadows. [profile, height]
const MESA_SHAPES := [1.3, 2.4]
const MESA_RADII := [4.0, 6.0, 9.0, 12.0]
## Canyon rocks keep this far from the road edge, so a car running wide passes them.
const ROCK_CLEAR := 3.8
## How far past the road edge the arch's legs and the trestle's posts stand.
const ARCH_OUT := 7.0
const TRESTLE_OUT := 4.6
## Stretches with a canyon wall, as [from, to, side] in parts of the lap.
const WALL_RUNS: Array = [[0.06, 0.13, 1.0], [0.22, 0.34, -1.0], [0.24, 0.33, 1.0], [0.39, 0.445, 1.0],
		[0.40, 0.45, -1.0], [0.59, 0.70, -1.0], [0.61, 0.68, 1.0], [0.70, 0.745, -1.0], [0.79, 0.87, 1.0],
		[0.90, 0.96, -1.0]]
const WALL_PITCH := 6.5
## From the road edge to the foot of the wall's face.
const WALL_GAP := 9.0
## [metres back from the face, part of the height], and the colour of the band above each point.
const WALL_PROFILE: Array = [Vector2(-1.8, 0.0), Vector2(0.0, 0.16), Vector2(0.25, 0.46), Vector2(0.0, 0.49),
		Vector2(1.0, 0.52), Vector2(1.15, 0.77), Vector2(0.9, 0.81), Vector2(2.1, 0.83), Vector2(2.3, 1.0),
		Vector2(6.5, 0.98), Vector2(10.0, 0.0)]
const WALL_BANDS: Array = [&"rock_a", &"rock_b", &"rock_c", &"rock_a", &"rock_b", &"rock_top", &"rock_c",
		&"rock_b", &"rock_top", &"rock_a"]
const WALL_SHADES: Array = [0.45, 0.66, 0.7, 0.4, 0.62, 0.5, 0.6, 0.55, 0.65, 0.35]
## Height up to which a rock needs collision.
const HULL_HEIGHT := 3.5


class Item:
	var kind: StringName
	var xf := Transform3D.IDENTITY
	var data: Dictionary = {}


var items: Array[Item] = []
## Collision boxes as [Transform3D at the centre, size].
var boxes: Array = []
## Convex collision shapes of the canyon's rocks as [Transform3D, points].
var hulls: Array = []
## Cast shadows as [Transform3D at the base, size, lift].
var shadows: Array = []
## Ground footprints (x, z, radius) that trees stay out of.
var keep_clear: Array[Vector3] = []
## Round things that cast shadows, as [name, profile, position, radius] for ShadowBake.caster.
var casters: Array = []
var look := &"autumn"
var lights: MeshInstance3D
var people := 0

var _track: Track
var _ground: TrackMesh
var _rng := RandomNumberGenerator.new()
var _sectors := {}
var _light_meshes := {}
var _gantry := Transform3D.IDENTITY
var _harbour_z := INF
var _crest_notes: Array[Dictionary] = []


# --- Planning ------------------------------------------------------------------------------------------

func plan(t: Track, ground: TrackMesh) -> void:
	_track = t
	_ground = ground
	look = ground.look
	_rng.seed = 4711
	_plan_start()
	# Landmarks claim their ground before the small things do.
	if look == &"coast":
		_plan_coast()
	elif look == &"canyon":
		_plan_canyon()
	_plan_corners()
	_plan_boards()
	_plan_fences()
	_plan_logs()
	if look == &"canyon":
		_plan_mesas()


## A frame s metres along the lap, d metres right of the centre: +X right, +Z back towards oncoming cars.
func _at(s: float, d: float) -> Transform3D:
	var u := fposmod(s, _track.length) / _track.step
	var j := int(u) % _track.count
	var k := (j + 1) % _track.count
	var f := u - floorf(u)
	var p := _track.pos[j].lerp(_track.pos[k], f) + _track.right[j].lerp(_track.right[k], f).normalized() * d
	var forward := _track.dir[j].lerp(_track.dir[k], f).normalized()
	p.y = _ground.visible_y(p.x, p.z, _ground.edge_distance(p.x, p.z))
	return Transform3D(Basis.looking_at(forward), p)


func _half(s: float) -> float:
	return _track.half_width[int(fposmod(s, _track.length) / _track.step) % _track.count]


## True when a circle of the given radius stays off every part of the road.
func _free(p: Vector3, radius: float) -> bool:
	return _ground.edge_distance(p.x, p.z) > radius + 0.6


func _add(kind: StringName, xf: Transform3D, data := {}) -> Item:
	var item := Item.new()
	item.kind = kind
	item.xf = xf
	item.data = data
	items.append(item)
	return item


func _solid(xf: Transform3D, size: Vector3, shadow := true) -> void:
	boxes.append([xf * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size])
	if shadow:
		shadows.append([xf, size, 0.0])


func _clear(p: Vector3, radius: float) -> void:
	keep_clear.append(Vector3(p.x, p.z, radius))


func _plan_start() -> void:
	var w := _half(GANTRY_S)
	_gantry = _at(GANTRY_S, 0.0)
	# Legs a car running wide at the start does not catch.
	var reach := w + 3.0
	_add(&"gantry", _gantry, {span = reach})
	for side: float in [-1.0, 1.0]:
		var leg := _at(GANTRY_S, side * reach)
		_solid(leg, Vector3(0.6, 5.6, 0.6))
		_clear(leg.origin, 4.0)
	shadows.append([_gantry, Vector3(reach * 2.0, 0.45, 0.5), 5.0])
	shadows.append([_gantry, Vector3(9.0, 1.3, 0.25), 5.55])
	# Spectators on a bank to the right, behind planks.
	_barrier(&"planks", -40.0, 20.0, 1.0, 3.4)
	var s := -38.0
	while s < 18.0:
		var xf := _at(s, _half(s) + 6.4)
		_add(&"bank", xf, {from = s, to = minf(s + 4.0, 18.0)})
		_clear(xf.origin, 6.0)
		for row in 2:
			for k in 3:
				if _rng.randf() < 0.45:
					var at := s + k * 1.33 + _rng.randf_range(-0.3, 0.3)
					var seat := _at(at, _half(at) + 6.1 + row * 1.4 + _rng.randf_range(-0.2, 0.2))
					seat.origin.y += 0.66 + row * 0.33
					_add_person(seat, -1.0)
		s += 4.0
	# Service area on the left: hut, tents, trucks and flags.
	var hut := _at(8.0, -(_half(8.0) + 5.4))
	_add(&"hut", hut)
	_solid(hut, Vector3(3.0, 2.7, 3.0))
	_clear(hut.origin, 5.0)
	for k in 4:
		var at := -8.0 - k * 6.5
		var tent := _at(at, -(_half(at) + 7.0 + (k % 2) * 1.2))
		_add(&"tent", tent, {colour = [&"banner_teal", &"tent", &"banner_red", &"banner_sand"][k]})
		_solid(tent, Vector3(2.9, 0.2, 2.9), false)
		boxes.pop_back()
		shadows.append([tent, Vector3(3.0, 0.5, 3.0), 2.3])
		_clear(tent.origin, 4.5)
		if k < 3:
			for j in 2:
				var mate := _at(at - 2.0 + j * 1.6, -(_half(at) + 4.6 + _rng.randf_range(0.0, 0.6)))
				_add_person(mate, 1.0)
	for k in 2:
		var at := -12.0 - k * 11.0
		var truck := _at(at, -(_half(at) + 13.5))
		truck.basis = truck.basis.rotated(Vector3.UP, 0.25 - k * 0.6)
		_add(&"truck", truck, {paint = [&"paint_4", &"paint_1"][k], cab = [&"paint_2", &"paint_0"][k]})
		_solid(truck, Vector3(2.6, 2.9, 6.6))
		_clear(truck.origin, 6.0)
	for k in 9:
		var at := -42.0 + k * 9.5
		for side: float in [-1.0, 1.0]:
			if side < 0.0 and absf(at - GANTRY_S) < 8.0:
				continue
			var pole := _at(at, side * (_half(at) + (4.4 if side > 0.0 else 3.0)))
			_add(&"flag", pole, {colour = [&"banner_red", &"banner_sand", &"banner_teal"][(k + int(side + 1.0)) % 3]})
	_clear(_at(-20.0, -(_half(-20.0) + 10.0)).origin, 10.0)
	_clear(_at(8.0, _half(8.0) + 8.0).origin, 6.0)


func _add_person(xf: Transform3D, facing: float) -> void:
	# facing: -1 looks left (to the road from its right side), +1 looks right.
	var turned := xf.basis.rotated(Vector3.UP, -facing * PI * 0.5 + _rng.randf_range(-0.5, 0.5))
	var shirts: Array[StringName] = [&"banner_teal", &"banner_red", &"banner_sand", &"paint_3", &"paint_2", &"banner_navy"]
	_add(&"person", Transform3D(turned, xf.origin), {shirt = shirts[_rng.randi() % shirts.size()],
			size = _rng.randf_range(0.9, 1.08), cheer = _rng.randf() < 0.25})
	people += 1


## Corners as [first sample, last sample, turn sign, tightest radius].
func corners() -> Array:
	var out := []
	var n := _track.count
	var i := 0
	while i < n:
		if absf(_track.curvature[i]) < 1.0 / 42.0:
			i += 1
			continue
		var sign_of := signf(_track.curvature[i])
		var j := i
		var tight := 0.0
		while j < n and _track.curvature[j] * sign_of >= 1.0 / 42.0:
			tight = maxf(tight, absf(_track.curvature[j]))
			j += 1
		if j - i >= 4:
			out.append([i, j - 1, sign_of, 1.0 / tight])
		i = j
	return out


func _plan_corners() -> void:
	var index := 0
	for c: Array in corners():
		# Positive curvature turns left: the outside is to the right.
		var out: float = c[2]
		var from: float = (c[0] - 1) * _track.step
		var to: float = (c[1] + 3) * _track.step
		var hairpin: bool = c[3] < 22.0
		var style: StringName = [&"tyres", &"hay", &"planks"][index % 3]
		if hairpin:
			style = &"tyres"
		_barrier(style, from, to, out, 3.6)
		if hairpin or c[3] < 30.0:
			for k in 3:
				var s := lerpf(from, to, 0.3 + k * 0.22)
				var xf := _at(s, out * (_half(s) + 5.4))
				if _free(xf.origin, 1.2):
					xf.basis = xf.basis.rotated(Vector3.UP, -out * 0.6)
					_add(&"arrow", xf, {to = -out})
					shadows.append([xf, Vector3(2.0, 0.95, 0.15), 1.25])
					_clear(xf.origin, 2.5)
		var post := _at(from - 7.0, out * (_half(from) + 6.2))
		if _free(post.origin, 2.0):
			_add(&"marshal", post, {side = out})
			_solid(post, Vector3(1.8, 0.7, 1.8))
			shadows.append([post, Vector3(2.0, 0.2, 2.0), 2.5])
			_clear(post.origin, 3.5)
			var at := post
			at.origin.y += 0.62
			_add_person(at, -out)
		# A knot of onlookers behind the barrier at some corners.
		if index % 2 == 0:
			var mid := lerpf(from, to, 0.6)
			for k in 9:
				var s := mid + _rng.randf_range(-7.0, 7.0)
				var xf := _at(s, out * (_half(s) + _rng.randf_range(5.8, 8.4)))
				if _free(xf.origin, 1.0):
					_add_person(xf, -out)
					_clear(xf.origin, 2.0)
		for k in 3:
			var s := lerpf(from, to, k * 0.5) + 1.0
			var pole := _at(s, out * (_half(s) + 4.9))
			if index % 2 == 1 and _free(pole.origin, 0.5):
				_add(&"flag", pole, {colour = [&"banner_red", &"banner_sand", &"banner_teal"][k]})
		index += 1


## A run of barrier on one side of the road, with one collision box per four metres.
func _barrier(style: StringName, from: float, to: float, side: float, gap: float) -> void:
	var pitch := 1.15 if style == &"tyres" else (1.45 if style == &"hay" else (2.4 if style == &"wall" else 2.0))
	var points: Array[Vector3] = []
	var s := from
	# Steps along the offset line itself, which is longer than the centre line on the outside of a bend.
	var last := _at(from, side * (_half(from) + gap)).origin
	points.append(last)
	while s < to:
		s += 0.25
		var p := _at(s, side * (_half(s) + gap)).origin
		if p.distance_to(last) >= pitch:
			points.append(p)
			last = p
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		# Groups with gaps between, so the wall does not run on for ever.
		if style != &"planks" and style != &"wall" and k % 7 == 6:
			continue
		var mid := (a + b) * 0.5
		if not _free(mid, 0.8):
			continue
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var xf := Transform3D(Basis.looking_at(along.normalized()), mid)
		_add(style, xf, {length = a.distance_to(b), rise = b.y - a.y, index = k})
		_clear(mid, 1.8)
	var thick := 0.9 if style == &"tyres" else (0.65 if style == &"hay" else (0.55 if style == &"wall" else 0.18))
	var run: Array[Vector3] = []
	for p in points:
		if _free(p, 0.8):
			run.append(p)
		else:
			_solid_run(run, thick, 0.7 if style == &"hay" else 0.9)
			run.clear()
	_solid_run(run, thick, 0.7 if style == &"hay" else 0.9)


## One box for each stretch of a line that is straight enough, to spare collision shapes.
func _solid_run(points: Array[Vector3], thick: float, high: float, shadow := true) -> void:
	var from := 0
	while from < points.size() - 1:
		var to := from + 1
		while to + 1 < points.size() and _straight(points, from, to + 1):
			to += 1
		var a := points[from]
		var b := points[to]
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var mid := (a + b) * 0.5
		var low := minf(a.y, b.y)
		for k in range(from, to + 1):
			low = minf(low, points[k].y)
		# Reaches from below the lowest post to the top of the highest, so nothing slips under on a slope.
		var rise := absf(b.y - a.y)
		var xf := Transform3D(Basis.looking_at(along.normalized()), Vector3(mid.x, low, mid.z))
		_solid(xf, Vector3(thick, high + rise, along.length() + 0.1), false)
		if shadow:
			shadows.append([xf, Vector3(thick, high, along.length() + 0.1), 0.0])
		from = to


func _straight(points: Array[Vector3], from: int, to: int) -> bool:
	var a := Vector2(points[from].x, points[from].z)
	var b := Vector2(points[to].x, points[to].z)
	if a.distance_to(b) > 18.0:
		return false
	var side := (b - a).normalized().orthogonal()
	for k in range(from + 1, to):
		if absf((Vector2(points[k].x, points[k].z) - a).dot(side)) > 0.35:
			return false
	return true


## Thick advertising boards on the straights.
func _plan_boards() -> void:
	var names := ["NORTHWIND TYRES", "OLD KETTLE TEA", "FOXGLOVE OIL", "PINEMARTEN", "LANTERN COLA", "HOBB & DAUGHTERS"]
	if look == &"coast":
		names = ["SKERRY COAST", "NORTHWIND TYRES", "GULL & ROPE", "SALT PIER CO", "FOXGLOVE OIL", "LANTERN COLA"]
	elif look == &"canyon":
		names = ["EMBER CANYON", "NORTHWIND TYRES", "RED MESA WATER", "COPPER MULE", "FOXGLOVE OIL", "LANTERN COLA"]
	var made := 0
	var s := 34.0
	while s < _track.length - 60.0:
		var i := int(s / _track.step)
		var straight := true
		for k in range(-6, 7):
			straight = straight and absf(_track.curvature[posmod(i + k, _track.count)]) < 1.0 / 90.0
		var side := 1.0 if made % 2 == 0 else -1.0
		# Turned boards reach a metre towards the road; on the coast they stand that much further back.
		var xf := _at(s, side * (_half(s) + (4.9 if look == &"coast" else 4.2)))
		if straight and _free(xf.origin, 1.8) and (look == &"autumn" or _unclaimed(xf.origin, 2.0)) \
				and not (look == &"canyon" and _in_landing(s)):
			# Turned half way towards the road so it reads on approach.
			xf.basis = xf.basis.rotated(Vector3.UP, -side * 0.55)
			_add(&"board", xf, {words = names[made % names.size()],
					back = [&"banner_navy", &"banner_teal", &"banner_red"][made % 3]})
			_solid(xf, Vector3(3.4, 1.35, 0.18))
			_clear(xf.origin, 3.0)
			made += 1
			s += 70.0
		else:
			s += 8.0


## Post and rail fences along some stretches, for rhythm at speed.
func _plan_fences() -> void:
	for run: Array in [[0.12, 0.165, -1.0], [0.2, 0.245, 1.0], [0.47, 0.5, -1.0], [0.63, 0.665, 1.0],
			[0.82, 0.86, -1.0], [0.93, 0.965, 1.0]]:
		var s: float = run[0] * _track.length
		if look == &"coast" and _sea_side(s) == run[2]:
			continue
		var line: Array[Vector3] = []
		while s < run[1] * _track.length:
			var side: float = run[2]
			var a := _at(s, side * (_half(s) + 5.2)).origin
			var b := _at(s + 2.6, side * (_half(s + 2.6) + 5.2)).origin
			var mid := (a + b) * 0.5
			if _free(mid, 1.0) and a.distance_to(b) < 4.5:
				var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
				var xf := Transform3D(Basis.looking_at(along.normalized()), mid)
				_add(&"fence", xf, {length = a.distance_to(b), rise = b.y - a.y})
				shadows.append([xf, Vector3(0.14, 0.14, along.length()), 0.72])
				_clear(mid, 2.0)
				if line.is_empty():
					line.append(a)
				line.append(b)
			else:
				_solid_run(line, 0.16, 0.95, false)
				line.clear()
			s += 2.6
		_solid_run(line, 0.16, 0.95, false)


func _plan_logs() -> void:
	for f: float in [0.09, 0.31, 0.44, 0.57, 0.74, 0.88]:
		var s := f * _track.length
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var xf := _at(s, side * (_half(s) + 6.5))
		if _free(xf.origin, 2.2) and (look == &"autumn" or _unclaimed(xf.origin, 2.0)):
			_add(&"logs", xf)
			_solid(xf, Vector3(1.5, 1.0, 3.2))
			_clear(xf.origin, 3.5)


# --- Building ------------------------------------------------------------------------------------------

## Far things all share one mesh: they are small on screen and would otherwise each cost a draw call.
func _builder(p: Vector3, far := false) -> MeshBuilder:
	var key := Vector2i(floori((p.x + 256.0) / SECTOR), floori((p.z + 256.0) / SECTOR))
	if far:
		key = Vector2i(99, 99)
	if not _sectors.has(key):
		var mb := MeshBuilder.new()
		mb.smooth = false
		_sectors[key] = mb
	return _sectors[key]


func build(parent: Node3D, bake: ShadowBake, material: Material) -> void:
	for item in items:
		var p := item.xf.origin
		var mb := _builder(p, item.data.get("far", false))
		mb.xf = item.xf
		# The gantry is tall enough to stand in the sun whatever its feet do.
		mb.ao = 1.0 if item.kind == &"gantry" or item.data.get("bright", false) else 0.68 + 0.32 * bake.lit(p.x, p.z)
		mb.glow = 0.0
		call("_make_" + item.kind, mb, item.data)
	for key: Vector2i in _sectors:
		var node := MeshInstance3D.new()
		node.name = "Props_%d_%d" % [key.x, key.y]
		node.mesh = (_sectors[key] as MeshBuilder).commit()
		node.material_override = material
		parent.add_child(node)
	_sectors.clear()
	lights = MeshInstance3D.new()
	lights.name = "StartLights"
	lights.material_override = material
	lights.transform = _gantry
	parent.add_child(lights)
	set_lights(0, false)


## Red lamps lit from the left, or all of them green.
func set_lights(red_count: int, green: bool) -> void:
	var key := 100 if green else clampi(red_count, 0, LAMPS)
	if not _light_meshes.has(key):
		var mb := MeshBuilder.new()
		for k in LAMPS:
			var lit := green or k < key
			mb.glow = 1.0 if lit else 0.0
			mb.paint(&"switch_green" if green else &"lamp_red", 0.9 if lit else 0.0)
			mb.disc(Vector3((k - (LAMPS - 1) * 0.5) * 0.62, LAMP_HEIGHT, 0.39), 0.19, 10)
		_light_meshes[key] = mb.commit()
	lights.mesh = _light_meshes[key]


func _make_gantry(mb: MeshBuilder, data: Dictionary) -> void:
	var span: float = data.span
	for side: float in [-1.0, 1.0]:
		var x := side * span
		for dz: float in [-0.2, 0.2]:
			mb.paint(&"metal", 0.5).box(Vector3(0.16, 5.4, 0.16), Vector3(x, 2.6, dz))
		for k in 5:
			mb.paint(&"metal", 0.35).box(Vector3(0.14, 0.12, 0.4), Vector3(x, 0.6 + k * 1.05, 0.0))
		mb.paint(&"banner_red", 0.7).box(Vector3(0.7, 0.5, 0.7), Vector3(x, 0.2, 0.0), 0.08)
	mb.paint(&"metal", 0.7).box(Vector3(span * 2.0 + 0.4, 0.42, 0.5), Vector3(0.0, 5.15, 0.0), 0.06)
	mb.paint(&"banner_navy", 0.45).box(Vector3(9.0, 1.3, 0.2), Vector3(0.0, 6.22, 0.0), 0.05)
	for y: float in [5.63, 6.81]:
		mb.paint(&"banner_sand", 0.7).box(Vector3(9.1, 0.12, 0.26), Vector3(0.0, y, 0.0))
	mb.glow = 0.55
	var title: String = {&"coast": "SKERRY COAST", &"canyon": "EMBER CANYON"}.get(look, "KETTLE LOOP")
	mb.paint(&"text", 0.9).text(title, Vector3(0.0, 6.22, 0.115), 0.72)
	var back := mb.xf
	mb.xf = back * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	mb.text(title, Vector3(0.0, 6.22, 0.115), 0.72)
	mb.xf = back
	mb.glow = 0.0
	for k in LAMPS:
		mb.paint(&"black", 0.3).box(Vector3(0.52, 0.56, 0.3), Vector3((k - (LAMPS - 1) * 0.5) * 0.62, LAMP_HEIGHT, 0.22), 0.06)


func _make_person(mb: MeshBuilder, data: Dictionary) -> void:
	var k: float = data.size
	mb.xf = mb.xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO)
	mb.paint(&"dash_grey", 0.15).box(Vector3(0.32, 0.8, 0.2), Vector3(0.0, 0.4, 0.0))
	mb.paint(data.shirt, 0.65).box(Vector3(0.46, 0.62, 0.28), Vector3(0.0, 1.11, 0.0))
	mb.paint(&"gravel", 0.95).box(Vector3(0.25, 0.27, 0.25), Vector3(0.0, 1.58, 0.0))
	for side: float in [-1.0, 1.0]:
		mb.paint(data.shirt, 0.4)
		if data.cheer:
			mb.box(Vector3(0.11, 0.55, 0.13), Vector3(side * 0.31, 1.6, 0.0))
		else:
			mb.box(Vector3(0.11, 0.58, 0.14), Vector3(side * 0.3, 1.09, 0.0))


func _make_tyres(mb: MeshBuilder, data: Dictionary) -> void:
	var index: int = data.index
	for k in 3:
		var top := k == 2
		mb.paint(&"tyre_stack", 0.35 + k * 0.2)
		if top:
			mb.paint(&"line_white" if index % 2 == 0 else &"curb_red", 0.65)
		mb.rod(Vector3(0.0, k * 0.29, 0.0), Vector3(0.0, k * 0.29 + 0.25, 0.0), 0.47, 0.47, 7, false, top)
	mb.paint(&"black", 0.2).rod(Vector3(0.0, 0.83, 0.0), Vector3(0.0, 0.835, 0.0), 0.22, 0.22, 6, false, true)


func _make_hay(mb: MeshBuilder, data: Dictionary) -> void:
	var index: int = data.index
	mb.paint(&"hay", 0.45 + 0.35 * _rng.randf())
	mb.box(Vector3(0.62, 0.55, minf(data.length, 1.3)), Vector3(_rng.randf_range(-0.06, 0.06), 0.25, 0.0), 0.09)
	mb.paint(&"earth", 0.5)
	for z: float in [-0.32, 0.32]:
		mb.box(Vector3(0.64, 0.57, 0.06), Vector3(0.0, 0.25, z))
	if index % 3 == 1:
		mb.paint(&"hay", 0.8).box(Vector3(0.6, 0.5, 1.15), Vector3(0.0, 0.76, 0.3), 0.09)


func _make_planks(mb: MeshBuilder, data: Dictionary) -> void:
	var length: float = data.length
	var tilt := Basis(Vector3.RIGHT, atan2(data.rise, length))
	var index: int = data.index
	mb.paint(&"wood", 0.25).box(Vector3(0.16, 1.05, 0.16), Vector3(0.0, 0.42, -length * 0.5))
	var at := mb.xf
	mb.xf = at * Transform3D(tilt, Vector3.ZERO)
	for y: float in [0.42, 0.78]:
		var paint: StringName = &"wood"
		if y > 0.5:
			paint = &"line_white" if index % 2 == 0 else &"banner_red"
		mb.paint(paint, 0.65).box(Vector3(0.09, 0.22, length + 0.06), Vector3(0.0, y, 0.0))
	mb.xf = at


func _make_fence(mb: MeshBuilder, data: Dictionary) -> void:
	var length: float = data.length
	mb.paint(&"wood", 0.3).box(Vector3(0.17, 1.15, 0.17), Vector3(0.0, 0.45, -length * 0.5))
	var at := mb.xf
	mb.xf = at * Transform3D(Basis(Vector3.RIGHT, atan2(data.rise, length)), Vector3.ZERO)
	for y: float in [0.48, 0.86]:
		mb.paint(&"wood", 0.6 + y * 0.2).box(Vector3(0.09, 0.13, length), Vector3(0.0, y, 0.0))
	mb.xf = at


func _make_arrow(mb: MeshBuilder, data: Dictionary) -> void:
	var to: float = data.to
	for x: float in [-0.75, 0.75]:
		mb.paint(&"metal", 0.3).box(Vector3(0.14, 1.5, 0.14), Vector3(x, 0.7, -0.08))
	mb.paint(&"banner_red", 0.55).box(Vector3(2.1, 0.95, 0.1), Vector3(0.0, 1.72, 0.0), 0.03)
	mb.glow = 0.35
	mb.paint(&"line_white", 0.9)
	for k in 3:
		var x := (k - 1) * 0.58 * to
		var tip := Vector3(x + 0.22 * to, 1.72, 0.056)
		var up := Vector3(x - 0.08 * to, 2.08, 0.056)
		var down := Vector3(x - 0.08 * to, 1.36, 0.056)
		var back := Vector3(-0.24 * to, 0.0, 0.0)
		for quad: Array in [[tip, up, up + back, tip + back], [down, tip, tip + back, down + back]]:
			if to > 0.0:
				mb.quad(quad[0], quad[1], quad[2], quad[3])
			else:
				mb.quad(quad[3], quad[2], quad[1], quad[0])
	mb.glow = 0.0


func _make_board(mb: MeshBuilder, data: Dictionary) -> void:
	for x: float in [-1.4, 1.4]:
		mb.paint(&"wood", 0.3).box(Vector3(0.16, 0.9, 0.16), Vector3(x, 0.35, -0.02))
	mb.paint(data.back, 0.5).box(Vector3(3.4, 0.85, 0.14), Vector3(0.0, 0.93, 0.0), 0.03)
	mb.paint(&"banner_sand", 0.75).box(Vector3(3.5, 0.1, 0.18), Vector3(0.0, 1.38, 0.0))
	var words: String = data.words
	mb.glow = 0.3
	mb.paint(&"text", 0.95).text(words, Vector3(0.0, 0.93, 0.085), minf(0.34, 4.0 / words.length()))
	mb.glow = 0.0


func _make_flag(mb: MeshBuilder, data: Dictionary) -> void:
	mb.paint(&"metal", 0.7).box(Vector3(0.11, 3.9, 0.11), Vector3(0.0, 1.9, 0.0))
	for k in 3:
		var wave := [0.0, 0.11, -0.03][k] as float
		mb.paint(data.colour, 0.85 - k * 0.25 + (0.3 if k == 2 else 0.0))
		mb.box(Vector3(0.34, 0.66 - k * 0.07, 0.06), Vector3(0.21 + k * 0.32, 3.45 - k * 0.04, wave))


func _make_tent(mb: MeshBuilder, data: Dictionary) -> void:
	var h := 1.45
	for x: float in [-h, h]:
		for z: float in [-h, h]:
			mb.paint(&"metal", 0.5).box(Vector3(0.1, 2.2, 0.1), Vector3(x * 0.96, 1.05, z * 0.96))
	var peak := Vector3(0.0, 3.35, 0.0)
	var rim: PackedVector3Array = [Vector3(-h, 2.2, h), Vector3(h, 2.2, h), Vector3(h, 2.2, -h), Vector3(-h, 2.2, -h)]
	for k in 4:
		var a := rim[k]
		var b := rim[(k + 1) % 4]
		mb.paint(data.colour, 0.75).tri(a, b, peak)
		mb.paint(data.colour, 0.2).tri(b, a, peak - Vector3(0.0, 0.05, 0.0))
		mb.paint(&"tent", 0.6).quad(a - Vector3(0.0, 0.3, 0.0), b - Vector3(0.0, 0.3, 0.0), b, a)
		mb.paint(&"tent", 0.2).quad(b - Vector3(0.0, 0.3, 0.0), a - Vector3(0.0, 0.3, 0.0), a, b)
	mb.paint(&"wood", 0.55).box(Vector3(1.6, 0.08, 0.8), Vector3(0.0, 0.85, -0.5))
	for x: float in [-0.7, 0.7]:
		mb.paint(&"metal", 0.3).box(Vector3(0.08, 0.85, 0.6), Vector3(x, 0.42, -0.5))
	mb.paint(&"banner_red", 0.5).box(Vector3(0.45, 0.35, 0.35), Vector3(-0.4, 1.06, -0.5), 0.05)
	for k in 3:
		mb.paint(&"tyre_stack", 0.6).rod(Vector3(0.9, k * 0.24, 0.8), Vector3(0.9, k * 0.24 + 0.22, 0.8), 0.33, 0.33, 8, false, true)


func _make_hut(mb: MeshBuilder, _data: Dictionary) -> void:
	# The road is to the right of the hut, along +X.
	mb.paint(&"tent", 0.55).box(Vector3(2.9, 2.5, 2.9), Vector3(0.0, 1.2, 0.0), 0.06)
	mb.paint(&"wood", 0.35).box(Vector3(3.0, 0.35, 3.0), Vector3(0.0, 0.1, 0.0))
	mb.paint(&"glass", 0.55).box(Vector3(0.06, 0.8, 2.3), Vector3(1.46, 1.55, 0.0))
	mb.paint(&"glass", 0.4).box(Vector3(2.2, 0.8, 0.06), Vector3(0.0, 1.55, 1.46))
	mb.paint(&"wood", 0.6)
	for z: float in [-0.75, 0.0, 0.75]:
		mb.box(Vector3(0.1, 0.84, 0.09), Vector3(1.47, 1.55, z))
	for side: float in [-1.0, 1.0]:
		var eave := Vector3(side * 1.85, 2.45, 0.0)
		var ridge := Vector3(0.0, 3.25, 0.0)
		var z := Vector3(0.0, 0.0, 1.75)
		mb.paint(&"banner_red", 0.6)
		if side > 0.0:
			mb.quad(eave + z, eave - z, ridge - z, ridge + z)
		else:
			mb.quad(eave - z, eave + z, ridge + z, ridge - z)
		mb.paint(&"banner_red", 0.2)
		if side > 0.0:
			mb.quad(eave - z, eave + z, ridge + z, ridge - z)
		else:
			mb.quad(eave + z, eave - z, ridge - z, ridge + z)
	mb.paint(&"tent", 0.4)
	mb.tri(Vector3(-1.45, 2.45, 1.45), Vector3(1.45, 2.45, 1.45), Vector3(0.0, 3.2, 1.45))
	mb.tri(Vector3(1.45, 2.45, -1.45), Vector3(-1.45, 2.45, -1.45), Vector3(0.0, 3.2, -1.45))
	mb.paint(&"banner_navy", 0.4).box(Vector3(0.12, 0.55, 2.2), Vector3(1.55, 2.25, 0.0))
	var at := mb.xf
	mb.xf = at * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	mb.glow = 0.4
	mb.paint(&"text", 0.95).text("TIMING", Vector3(0.0, 2.25, 1.62), 0.3)
	mb.glow = 0.0
	mb.xf = at


func _make_truck(mb: MeshBuilder, data: Dictionary) -> void:
	# A boxy service truck, nose towards -Z.
	mb.paint(&"dash", 0.4).box(Vector3(2.0, 0.3, 6.2), Vector3(0.0, 0.75, 0.0))
	mb.paint(data.paint, 0.65).box(Vector3(2.5, 2.0, 3.9), Vector3(0.0, 1.95, 1.0), 0.14)
	mb.paint(&"banner_sand", 0.8).box(Vector3(2.54, 0.3, 3.7), Vector3(0.0, 1.65, 1.0))
	mb.paint(data.cab, 0.65).box(Vector3(2.4, 1.55, 1.75), Vector3(0.0, 1.68, -2.1), 0.3)
	mb.paint(&"glass", 0.7).box(Vector3(2.1, 0.55, 0.08), Vector3(0.0, 2.0, -2.97))
	mb.paint(&"glass", 0.45).box(Vector3(2.44, 0.55, 0.85), Vector3(0.0, 2.0, -2.15))
	mb.paint(&"lamp", 0.8)
	for x: float in [-0.8, 0.8]:
		mb.box(Vector3(0.3, 0.18, 0.08), Vector3(x, 1.15, -3.0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-2.05, 1.1, 2.3]:
			mb.paint(&"rubber", 0.6).rod(Vector3(x * 0.92, 0.52, z), Vector3(x * 1.28, 0.52, z), 0.52, 0.52, 10)
			mb.paint(&"rim_white", 0.5).rod(Vector3(x * 1.28, 0.52, z), Vector3(x * 1.31, 0.52, z), 0.22, 0.22, 8, false, true)
	mb.paint(&"metal", 0.45).box(Vector3(1.9, 0.14, 3.2), Vector3(0.0, 3.05, 1.0))


func _make_marshal(mb: MeshBuilder, data: Dictionary) -> void:
	mb.paint(&"wood", 0.5).box(Vector3(1.9, 0.16, 1.9), Vector3(0.0, 0.55, 0.0))
	for x: float in [-0.8, 0.8]:
		for z: float in [-0.8, 0.8]:
			mb.paint(&"wood", 0.3).box(Vector3(0.14, 2.75, 0.14), Vector3(x, 1.25, z))
	mb.paint(&"banner_sand", 0.7).box(Vector3(2.2, 0.18, 2.2), Vector3(0.0, 2.7, 0.0), 0.05)
	var side: float = data.side
	mb.paint(&"banner_teal", 0.6).box(Vector3(0.1, 0.55, 1.75), Vector3(-side * 0.85, 0.95, 0.0))


func _make_bank(mb: MeshBuilder, data: Dictionary) -> void:
	# Follows the road, so it is built from world points rather than in its own frame.
	mb.xf = Transform3D.IDENTITY
	var profile := [Vector2(4.6, -0.15), Vector2(5.5, 0.66), Vector2(6.9, 0.68), Vector2(7.1, 1.0),
			Vector2(8.3, 1.02), Vector2(9.8, -0.25)]
	var rows: Array[StringName] = [&"earth", &"grass_dry", &"earth", &"grass_dry", &"grass"]
	var shades := [0.75, 0.55, 0.4, 0.7, 0.45]
	var from: float = data.from
	var to: float = data.to
	var a: PackedVector3Array = []
	var b: PackedVector3Array = []
	for p: Vector2 in profile:
		var near := _at(from, _half(from) + p.x).origin
		var far := _at(to, _half(to) + p.x).origin
		a.append(near + Vector3(0.0, p.y, 0.0))
		b.append(far + Vector3(0.0, p.y, 0.0))
	for k in profile.size() - 1:
		mb.paint(rows[k], shades[k]).quad(a[k], a[k + 1], b[k + 1], b[k])
	# Ends, so the bank is solid from the side.
	mb.paint(&"earth", 0.45)
	if from <= -37.0:
		for k in range(1, profile.size() - 1):
			mb.tri(a[0], a[k + 1], a[k])
	if to >= 17.5:
		for k in range(1, profile.size() - 1):
			mb.tri(b[0], b[k], b[k + 1])


func _make_logs(mb: MeshBuilder, _data: Dictionary) -> void:
	for spot: Vector2 in [Vector2(-0.48, 0.25), Vector2(0.0, 0.25), Vector2(0.48, 0.25), Vector2(-0.24, 0.66),
			Vector2(0.24, 0.66), Vector2(0.0, 1.06)]:
		var length := _rng.randf_range(2.7, 3.2)
		var a := Vector3(spot.x, spot.y, -length * 0.5)
		var b := Vector3(spot.x, spot.y, length * 0.5)
		mb.paint(&"trunk", 0.55).rod(a, b, 0.24, 0.23, 7, false, false)
		mb.paint(&"wood", 0.95).rod(a, a + Vector3(0.0, 0.0, -0.01), 0.24, 0.24, 7, false, true)
		mb.rod(b, b + Vector3(0.0, 0.0, 0.01), 0.23, 0.23, 7, false, true)


# --- Shared by the coast and canyon ------------------------------------------------------------------

## True when a circle stays clear of everything already claimed.
func _unclaimed(p: Vector3, radius: float) -> bool:
	for k in keep_clear:
		if Vector2(p.x - k.x, p.z - k.y).length() < radius + k.z:
			return false
	return true


## The metre mark of a straight piece of road near this fraction of the lap, away from the start; -1 if none.
func _straight_spot(fraction: float) -> float:
	for off in 120:
		var s := fposmod(fraction * _track.length + off * 4.0 * (1 if off % 2 == 0 else -1), _track.length)
		if s < 50.0 or s > _track.length - 60.0:
			continue
		var i := int(s / _track.step)
		var straight := true
		for k in range(-5, 6):
			straight = straight and absf(_track.curvature[posmod(i + k, _track.count)]) < 1.0 / 80.0
		var w := _half(s) + 11.0
		for side: float in [-w, -w * 0.5, w * 0.5, w]:
			var p := _at(s, side).origin
			# Room on both sides, and no other stretch of road underneath.
			straight = straight and _ground.edge_distance(p.x, p.z) > absf(side) - _half(s) - 1.5 \
					and p.x < _ground.shore_x(p.z) - 4.0 and _unclaimed(p, 1.0)
		if straight:
			return s
	return -1.0


## A free spot beside the road near this fraction of the lap: [transform, side], or [] if none.
func _spot_beside(fraction: float, out: float, radius: float) -> Array:
	for off in 60:
		var s := fposmod(fraction * _track.length + off * 5.0 * (1 if off % 2 == 0 else -1), _track.length)
		for side: float in [1.0, -1.0]:
			var xf := _at(s, side * (_half(s) + out))
			var p := xf.origin
			if _free(p, radius) and _unclaimed(p, radius) and p.x < _ground.shore_x(p.z) - radius - 3.0:
				return [xf, side]
	return []


# --- Coast -------------------------------------------------------------------------------------------

## +1 or -1: the side of the road the sea is on at s, or 0 when the sea is not alongside.
func _sea_side(s: float) -> float:
	var i := int(fposmod(s, _track.length) / _track.step) % _track.count
	var p := _track.pos[i]
	if _ground.shore_x(p.z) - p.x > 42.0 or absf(_track.right[i].x) < 0.6:
		return 0.0
	return signf(_track.right[i].x)


func _plan_coast() -> void:
	_plan_harbour()
	_plan_sea_wall()
	_plan_skerries()
	for f: float in [0.66, 0.88]:
		var spot := _spot_beside(f, 19.0, 6.0)
		if not spot.is_empty():
			var xf: Transform3D = spot[0]
			# The sails face the road.
			var turned := Transform3D(Basis(Vector3.UP, atan2(xf.basis.x.x, xf.basis.x.z) + (PI if spot[1] > 0.0 else 0.0)), xf.origin)
			# Set on the lowest ground under it, so no side hangs in the air on a slope.
			for k in 8:
				var a := TAU * k / 8.0
				var foot := turned.origin + Vector3(cos(a), 0.0, sin(a)) * 2.9
				turned.origin.y = minf(turned.origin.y, _ground.terrain_y(foot.x, foot.z) + 0.3)
			_add(&"windmill", turned, {bright = true})
			_solid(turned, Vector3(4.4, 9.0, 4.4), false)
			casters.append(["mill", PackedVector2Array([Vector2(0, 1), Vector2(3.4, 0.7), Vector2(4.4, 0.05)]), xf.origin, 2.6])
			_clear(xf.origin, 7.0)


## Boathouses, a jetty, two moored boats and the lighthouse, where the road runs low and near the water.
func _plan_harbour() -> void:
	var at := 0.0
	var gap := INF
	for i in _track.count:
		var p := _track.pos[i]
		# A high road hides what lies under it, so height counts against a spot.
		var here := _ground.shore_x(p.z) - p.x - _track.half_width[i] + maxf(p.y - _ground.sea - 3.0, 0.0) * 7.0
		if absf(p.z) < 165.0 and here < gap - 0.5:
			gap = here
			at = p.z
	_harbour_z = at
	var sea := _ground.sea
	var paints: Array[StringName] = [&"banner_red", &"paint_3", &"banner_red", &"banner_red"]
	for k in 4:
		var z := at - 13.0 + k * 7.4 + (3.0 if k > 1 else 0.0)
		var x := _ground.shore_x(z) - 2.6 + (k % 2) * 0.9
		var p := Vector3(x, sea + 0.55, z)
		if not _free(p, 5.0):
			continue
		var xf := Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.09, 0.09)), p)
		_add(&"boathouse", xf, {paint = paints[k], size = 1.0 + (0.18 if k == 2 else 0.0), bright = true})
		_solid(xf, Vector3(6.0, 3.4, 4.4))
		_clear(p, 6.0)
	var pier_z := at + 1.6
	var pier := Vector3(_ground.shore_x(pier_z) - 2.0, sea + 0.5, pier_z)
	_add(&"pier", Transform3D(Basis.IDENTITY, pier), {bright = true})
	boxes.append([Transform3D(Basis.IDENTITY, pier + Vector3(11.0, -0.5, 0.0)), Vector3(22.0, 1.0, 1.9)])
	_clear(pier, 4.0)
	for k in 2:
		var z := pier_z + (-2.9 if k == 0 else 3.0)
		var p := Vector3(_ground.shore_x(z) + 11.0 + k * 5.5, sea, z)
		_add(&"boat", Transform3D(Basis(Vector3.UP, PI * 0.5 + (0.08 if k == 0 else -0.12)), p),
				{hull = [&"banner_red", &"paint_3"][k], trim = [&"paint_3", &"banner_teal"][k], bright = true})
	# The lighthouse stands on its own rock a little along the coast.
	var z := at + (58.0 if at < 60.0 else -58.0)
	var p := Vector3(_ground.shore_x(z) + 17.0, sea, z)
	_add(&"lighthouse", Transform3D(Basis.IDENTITY, p), {bright = true})
	_clear(p, 12.0)


## Walls and posts stand this far out from the shore road, so a car can run three metres wide.
const COAST_EDGE := 4.0


## Stone walls and white posts between the shore road and the sea.
func _plan_sea_wall() -> void:
	var s := 26.0
	var turn := 0
	while s < _track.length - 30.0:
		var side := _sea_side(s)
		var end := s
		var limit := 46.0 if turn % 2 == 0 else 36.0
		while side != 0.0 and end < s + limit and end < _track.length - 30.0 and _sea_side(end + 4.0) == side \
				and absf(_track.curvature[int(end / _track.step) % _track.count]) < 1.0 / 42.0:
			end += 4.0
		if end - s < 12.0:
			s += 6.0
			continue
		# A wall would hide the harbour, so only posts there.
		var harbour := false
		var check := s
		while check <= end:
			harbour = harbour or absf(_at(check, 0.0).origin.z - _harbour_z) < 34.0
			check += 4.0
		if turn % 2 == 0 and not harbour:
			_barrier(&"wall", s, end, side, COAST_EDGE)
		else:
			var at := s
			while at < end:
				var xf := _at(at, side * (_half(at) + COAST_EDGE))
				if _free(xf.origin, 0.6):
					_add(&"post", xf, {winter = _track.winter})
					_solid(xf, Vector3(0.22, 0.95, 0.22))
				at += 3.4
		turn += 1
		s = end + 3.0


## Rock islands out to the horizon, some with a few pines.
func _plan_skerries() -> void:
	var made := 0
	var tries := 0
	while made < 46 and tries < 400:
		tries += 1
		var far := made >= 20
		var z := _rng.randf_range(-520.0, 520.0) if far else _rng.randf_range(-230.0, 230.0)
		var out := _rng.randf_range(120.0, 420.0) if far else _rng.randf_range(16.0, 110.0)
		var x := _ground.shore_x(clampf(z, -256.0, 256.0)) + out
		var radius := _rng.randf_range(7.0, 19.0) if far else _rng.randf_range(1.6, 7.0)
		var p := Vector3(x, _ground.sea, z)
		if not _unclaimed(p, radius + 3.0):
			continue
		made += 1
		var trees := 0
		if radius > 4.5 and _rng.randf() < 0.65:
			trees = _rng.randi_range(2, 5)
		_add(&"skerry", Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), p),
				{radius = radius, height = radius * _rng.randf_range(0.22, 0.46), trees = trees,
				seed = made, far = true, bright = true})
		_clear(p, radius)


# --- Canyon ------------------------------------------------------------------------------------------

func _plan_canyon() -> void:
	var s := _straight_spot(0.17)
	if s >= 0.0:
		_plan_bridge(s)
	s = _straight_spot(0.56)
	if s >= 0.0:
		_plan_arch(s)
	var spot := _spot_beside(0.36, 13.0, 4.0)
	if not spot.is_empty():
		var xf: Transform3D = spot[0]
		_add(&"watertower", xf, {side = spot[1], bright = true})
		_solid(xf, Vector3(5.0, 8.0, 5.0), false)
		casters.append(["tank", PackedVector2Array([Vector2(0, 0.2), Vector2(2.7, 0.2), Vector2(2.9, 1),
				Vector2(4.3, 1), Vector2(5.0, 0.05)]), xf.origin, 3.0])
		_clear(xf.origin, 7.0)
	for f: float in [0.74, 0.44]:
		spot = _spot_beside(f, 12.0, 6.0)
		if not spot.is_empty():
			_plan_camp(spot[0], spot[1])
			break
	# One great needle of rock to steer by.
	spot = _spot_beside(0.88, 34.0, 13.0)
	if not spot.is_empty():
		var p: Vector3 = (spot[0] as Transform3D).origin
		_add_rock(p, 7.0, 36.0, true, 99)


func _plan_camp(xf: Transform3D, side: float) -> void:
	# +x of the camp's frame points away from the road.
	var frame := Transform3D(xf.basis.rotated(Vector3.UP, 0.0 if side > 0.0 else PI), xf.origin)
	var stand := func(x: float, z: float) -> Vector3:
		var p := frame * Vector3(x, 0.0, z)
		p.y = _ground.visible_y(p.x, p.z, _ground.edge_distance(p.x, p.z))
		return p
	_add(&"campfire", Transform3D(frame.basis, stand.call(-1.5, 0.0)))
	for k in 3:
		var place: Vector2 = [Vector2(1.8, -3.6), Vector2(3.0, 0.4), Vector2(1.4, 4.2)][k]
		var tent := Transform3D(frame.basis.rotated(Vector3.UP, [0.5, 0.0, -0.5][k]), stand.call(place.x, place.y))
		_add(&"ridgetent", tent, {colour = [&"tent", &"banner_sand", &"tent"][k]})
		_solid(tent, Vector3(2.6, 1.6, 2.6))
	var wagon := Transform3D(frame.basis.rotated(Vector3.UP, 0.35), stand.call(-0.5, -7.0))
	_add(&"wagon", wagon)
	_solid(wagon, Vector3(2.2, 2.6, 4.0))
	_solid(wagon * Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 1.0)), Vector3(1.25, 0.9, 0.66), false)
	_solid(wagon * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -2.75)), Vector3(0.2, 0.9, 1.5), false)
	_add_person(Transform3D(frame.basis, stand.call(-2.6, 1.2)), -side)
	_add_person(Transform3D(frame.basis, stand.call(-0.4, 1.5)), side)
	_clear(xf.origin, 10.0)


## A wooden trestle bridge between two rock outcrops, its deck well clear of the road.
func _plan_bridge(s: float) -> void:
	var xf := _at(s, 0.0)
	var w := _half(s)
	var top := xf.origin.y
	for d: float in [-w, w]:
		top = maxf(top, _at(s, d).origin.y)
	var deck := top - xf.origin.y + 6.6
	_add(&"bridge", xf, {half = w, deck = deck, bright = true})
	for side: float in [-1.0, 1.0]:
		var leg := _at(s, side * (w + TRESTLE_OUT))
		_solid(leg, Vector3(0.7, deck, 2.8), false)
		var end := _at(s, side * (w + 9.5))
		_add_rock(end.origin, 3.6, deck + end.origin.direction_to(xf.origin).y * 9.5 + 0.2, false, 7 + int(side))
		_clear(leg.origin, 5.0)
	shadows.append([xf, Vector3((w + 9.0) * 2.0, 0.5, 3.0), deck])
	_clear(xf.origin, 8.0)


## A natural arch of rock across the road.
func _plan_arch(s: float) -> void:
	var xf := _at(s, 0.0)
	var w := _half(s)
	var top := xf.origin.y
	for d: float in [-w, w]:
		top = maxf(top, _at(s, d).origin.y)
	var lift := top - xf.origin.y + 6.8
	_add(&"arch", xf, {half = w, lift = lift, bright = true})
	for side: float in [-1.0, 1.0]:
		var foot := _at(s, side * (w + ARCH_OUT))
		shadows.append([foot, Vector3(4.6, lift + 2.0, 4.0), 0.0])
		_clear(foot.origin, 7.0)
	shadows.append([xf, Vector3((w + ARCH_OUT - 2.2) * 2.0, 2.4, 3.2), lift])
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var pillars := _arch_pillars(lift, rng)
	for k in 2:
		hulls.append([xf * Transform3D(Basis.IDENTITY, Vector3((k * 2.0 - 1.0) * (w + ARCH_OUT), 0.0, 0.0)),
				_low_points(pillars[k])])
	_clear(xf.origin, 8.0)


## Rock walls along parts of the road, then mesas and towers over the open land.
func _plan_mesas() -> void:
	_plan_crests()
	for run: Array in WALL_RUNS:
		_plan_wall(run[0] * _track.length, run[1] * _track.length, run[2])
	var made := 0
	var tries := 0
	while made < 85 and tries < 900:
		tries += 1
		var p := Vector3(_rng.randf_range(-236.0, 236.0), 0.0, _rng.randf_range(-236.0, 236.0))
		var index := _rng.randi_range(0, 3)
		var radius: float = MESA_RADII[index]
		var edge := _ground.edge_distance(p.x, p.z)
		if edge < radius * 1.3 + 8.0 or not _unclaimed(p, radius):
			continue
		var tower := index < 2 and _rng.randf() < 0.6
		var height: float = radius * MESA_SHAPES[1 if tower or _rng.randf() < 0.3 else 0]
		p.y = _ground.terrain_y(p.x, p.z)
		_add_rock(p, radius, height, tower, made + 100)
		made += 1


func _add_rock(p: Vector3, radius: float, height: float, tower: bool, id: int) -> void:
	var turn := Basis(Vector3.UP, _rng.randf() * TAU)
	# Rocks off the road are seen from afar: fewer sides and ledges, and fallen blocks only close by.
	var away := _road_distance(p) - radius
	var data := {radius = radius, height = height, tower = tower, seed = id, bright = true, dropped = [],
			plain = away > 35.0, blocks = away < 22.0}
	var columns := _rock_columns(data)
	var low: Array[PackedVector3Array] = []
	for column: Array in columns:
		low.append((column[0] as Transform3D) * _low_points(column[1]))
	# Never a trap beside the road: a rock that reaches too close moves away, its shape stays whole.
	for attempt in 8:
		var short := ROCK_CLEAR - _nearest_edge(p, turn, low[0])
		if short <= 0.0:
			break
		if attempt == 7:
			return
		var nearest := _nearest_road(p)
		p += Vector3(p.x - nearest.x, 0.0, p.z - nearest.z).normalized() * (short + 0.3)
	p.y = _ground.terrain_y(p.x, p.z)
	for k: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		p.y = minf(p.y, _ground.terrain_y(p.x + k.x * radius, p.z + k.y * radius))
	var xf := Transform3D(turn, p)
	# Only the really distant ones share the mesh that is never culled.
	data.far = _road_distance(p) > 90.0
	# The furthest lose the faces that no part of the road looks at.
	data.unseen = away > 70.0
	for k in columns.size():
		# A fallen block too near the road is left out altogether.
		if k > 0 and _nearest_edge(p, turn, low[k]) < ROCK_CLEAR:
			data.dropped.append(k)
		else:
			hulls.append([xf, low[k]])
	_add(&"rock", xf, data)
	_clear(p, radius * 1.15)
	# Shadow shapes in a few sizes only, so each is worked out once.
	var steep := height / radius
	var shape := 1.3 if steep < 1.8 else (2.4 if steep < 3.5 else 5.0)
	var size: float = MESA_RADII[0]
	for r: float in MESA_RADII:
		if absf(r - radius) < absf(size - radius):
			size = r
	casters.append(["rock%d" % int(shape * 10.0), PackedVector2Array([Vector2(0, 1.0),
			Vector2(shape, 0.45 if shape > 4.0 else 0.72)]), p, size])


func _nearest_road(p: Vector3) -> Vector3:
	var nearest := _track.pos[0]
	for q in _track.pos:
		if Vector2(q.x - p.x, q.z - p.z).length_squared() < Vector2(nearest.x - p.x, nearest.z - p.z).length_squared():
			nearest = q
	return nearest


## Flat distance to the road, however far (TrackMesh.edge_distance gives up after a few metres).
func _road_distance(p: Vector3) -> float:
	var q := _nearest_road(p)
	return Vector2(q.x - p.x, q.z - p.z).length()


## Distance from the road edge to the closest of a rock's corners or the points between them.
func _nearest_edge(p: Vector3, turn: Basis, points: PackedVector3Array) -> float:
	var out := INF
	var centre := Vector3.ZERO
	for q in points:
		centre += q / points.size()
	for q in points:
		for f: float in [1.0, 0.7]:
			var at := p + turn * centre.lerp(q, f)
			out = minf(out, _ground.edge_distance(at.x, at.z))
	return out


## Canyon walls beside the road, broken wherever something else stands or a bend needs its view.
func _plan_wall(from: float, to: float, side: float) -> void:
	var nodes := []
	var s := from
	while s <= to:
		var node := _wall_node(s, side)
		if node.is_empty():
			_add_wall(nodes, side)
			nodes.clear()
		else:
			nodes.append(node)
		s += WALL_PITCH
	_add_wall(nodes, side)


## The wall's cross section s metres along, as world points from the foot by the road, up and down the back.
## Empty where no wall may stand.
func _wall_node(s: float, side: float) -> Array:
	var i := int(fposmod(s, _track.length) / _track.step) % _track.count
	# The inside of a bend stays open.
	if _track.curvature[i] * side < -1.0 / 75.0:
		return []
	var gap := WALL_GAP + sin(s * 0.11) * 1.1 + _rng.randf_range(-0.7, 0.9)
	var out := _half(s) + gap
	var face := _at(s, side * out).origin
	for d: float in [-1.6, 0.0, 6.0, 11.0]:
		if _ground.edge_distance(_at(s, side * (out + d)).origin.x, _at(s, side * (out + d)).origin.z) < 5.0:
			return []
	if not _unclaimed(_at(s, side * (out + 3.0)).origin, 2.0):
		return []
	var high := 12.0 + sin(s * 0.047 + side) * 4.0 + _rng.randf_range(-1.2, 1.5)
	var points := []
	for p: Vector2 in WALL_PROFILE:
		var at := _at(s, side * (out + p.x + _rng.randf_range(-0.25, 0.25))).origin
		points.append(Vector3(at.x, p.y, at.z))
	return [points, high, face.y, _at(s, 0.0).basis.x * side]


## Separate flat-topped blocks, stepping in height and depth, so the wall reads as buttresses of layered rock.
func _add_wall(nodes: Array, side: float) -> void:
	if nodes.size() < 3:
		return
	var high := 0.0
	var count := nodes.size() - 1
	for k in count:
		# Two blocks to a height, lower at both ends so a wall steps up out of the ground.
		if k % 2 == 0:
			high = nodes[k][1]
		var ends := mini(k, count - 1 - k)
		var tall: float = high * [0.45, 0.78, 1.0][mini(ends, 2)]
		var push := 0.0 if k % 2 == 0 else 1.1
		var base: float = (nodes[k][2] + nodes[k + 1][2]) * 0.5
		var columns: Array[PackedVector3Array] = []
		for n: int in [k, k + 1]:
			var column := PackedVector3Array()
			for j in WALL_PROFILE.size():
				var p: Vector3 = nodes[n][0][j] + (nodes[n][3] as Vector3) * push
				var last := j == 0 or j == WALL_PROFILE.size() - 1
				# The first and last points are dug in wherever the land lies.
				p.y = _ground.terrain_y(p.x, p.z) - 0.6 if last else base + p.y * tall
				column.append(p)
			columns.append(column)
		# Walked with the road on the right, which is the side the faces must look to.
		if side > 0.0:
			columns.reverse()
		var a := columns[0]
		var b := columns[1]
		var along := Vector3(b[1].x - a[1].x, 0.0, b[1].z - a[1].z)
		var lap := along.normalized() * 0.25
		for j in a.size():
			a[j] -= lap
			b[j] += lap
		var mid := (a[1] + b[1]) * 0.5
		_add(&"cliff", Transform3D(Basis.IDENTITY, Vector3(mid.x, 0.0, mid.z)), {a = a, b = b, index = k,
				bright = true})
		var points := PackedVector3Array()
		for column: PackedVector3Array in [a, b]:
			for j: int in [0, 1, 3, WALL_PROFILE.size() - 2, WALL_PROFILE.size() - 1]:
				points.append(column[j])
		hulls.append([Transform3D.IDENTITY, points])
		var back := (a[WALL_PROFILE.size() - 3] + b[WALL_PROFILE.size() - 3]) * 0.5
		var centre := (mid + back) * 0.5
		shadows.append([Transform3D(Basis.looking_at(along.normalized()), Vector3(centre.x, base, centre.z)),
				Vector3(5.0, tall, along.length() + 0.5), 0.0])
		_clear(centre, 5.0)


func _make_cliff(mb: MeshBuilder, data: Dictionary) -> void:
	mb.xf = Transform3D.IDENTITY
	var a: PackedVector3Array = data.a
	var b: PackedVector3Array = data.b
	var light := 0.07 if int(data.index) % 2 == 0 else -0.05
	for j in a.size() - 1:
		mb.paint(WALL_BANDS[j], WALL_SHADES[j] + light).quad(a[j], b[j], b[j + 1], a[j + 1])
	mb.paint(&"rock_b", 0.45 + light)
	var along := b[1] - a[1]
	_cap(mb, a, -along)
	_cap(mb, b, along)


## The co-driver's crest notes, worked out once.
func _crests() -> Array[Dictionary]:
	if _crest_notes.is_empty():
		for note in PaceNotes.build(_track).notes:
			if note.kind == PaceNotes.Kind.CREST:
				_crest_notes.append(note)
	return _crest_notes


## The end of a wall block, wound to look the given way.
func _cap(mb: MeshBuilder, column: PackedVector3Array, out: Vector3) -> void:
	var area := Vector3.ZERO
	for k in range(1, column.size() - 1):
		area += (column[k] - column[0]).cross(column[k + 1] - column[0])
	var points := column.duplicate()
	if area.dot(out) < 0.0:
		points.reverse()
	mb.polygon(points)


## True where a car is still coming down from a jump.
func _in_landing(s: float) -> bool:
	for note in _crests():
		if s > float(note.end) - 20.0 and s < float(note.end) + 45.0:
			return true
	return false


## A marker at each side of the lip of every jump, standing against the sky well before the road drops.
func _plan_crests() -> void:
	for note in _crests():
		var lip: float = note.s
		var s: float = note.s
		while s < float(note.end) + 16.0:
			if _at(s, 0.0).origin.y > _at(lip, 0.0).origin.y:
				lip = s
			s += 2.0
		for side: float in [-1.0, 1.0]:
			var xf := _at(lip, side * (_half(lip) + 5.8))
			_add(&"crest", xf, {bright = true})
			_solid(xf, Vector3(0.3, 4.6, 0.3))
			_clear(xf.origin, 4.0)
		# No trunk may take root beside the landing.
		var down: float = note.end - 15.0
		while down < float(note.end) + 45.0:
			for side: float in [-1.0, 1.0]:
				_clear(_at(down, side * (_half(down) + 3.0)).origin, 3.0)
			down += 4.0


## A tall timber with a pale board and two arrows pointing up.
func _make_crest(mb: MeshBuilder, _data: Dictionary) -> void:
	mb.paint(&"trunk", 0.35).box(Vector3(0.26, 4.8, 0.26), Vector3(0.0, 2.2, 0.0))
	mb.paint(&"banner_sand", 0.95).box(Vector3(1.7, 1.9, 0.14), Vector3(0.0, 4.7, 0.0))
	mb.glow = 0.35
	mb.paint(&"banner_navy", 0.2)
	for y: float in [4.15, 4.95]:
		for x: float in [-1.0, 1.0]:
			# Both faces of each half of the arrow.
			var a := Vector3(x * 0.65, y, 0.08)
			var b := Vector3(0.0, y + 0.5, 0.08)
			var c := Vector3(0.0, y + 0.18, 0.08)
			var d := Vector3(x * 0.65, y - 0.32, 0.08)
			if x > 0.0:
				mb.quad(d, a, b, c)
			else:
				mb.quad(c, b, a, d)
	mb.glow = 0.0


# --- Rock and coast shapes ---------------------------------------------------------------------------

## A column of layered rock: [height, radius] steps (both as parts of the whole) with a colour band each.
func _rock_stack(mb: MeshBuilder, radius: float, height: float, steps: Array, rows: Array, top: StringName,
		sides: int, rng: RandomNumberGenerator, sink := 1.5) -> void:
	_paint_rings(mb, _rock_rings(radius, height, steps, sides, rng, sink), rows, top)


func _rock_rings(radius: float, height: float, steps: Array, sides: int, rng: RandomNumberGenerator,
		sink := 1.5) -> Array[PackedVector3Array]:
	var wide := PackedFloat32Array()
	var turn := PackedFloat32Array()
	for k in sides:
		wide.append(rng.randf_range(0.76, 1.2))
		turn.append(TAU * (k + rng.randf_range(-0.28, 0.28)) / sides)
	var rings: Array[PackedVector3Array] = []
	for j in steps.size():
		var ring := PackedVector3Array()
		var step: Vector2 = steps[j]
		var y := step.x * height - (sink if j == 0 else 0.0)
		var rough := 0.0 if j == 0 else rng.randf_range(-0.025, 0.025) * height
		for k in sides:
			var r := radius * step.y * wide[k] * rng.randf_range(0.95, 1.05)
			ring.append(Vector3(cos(turn[k]) * r, y + (rough if j == steps.size() - 1 else 0.0), -sin(turn[k]) * r))
		rings.append(ring)
	return rings


func _paint_rings(mb: MeshBuilder, rings: Array[PackedVector3Array], rows: Array, top: StringName,
		only_seen := false) -> void:
	for j in rings.size() - 1:
		var row: StringName = rows[j % rows.size()]
		for k in rings[j].size():
			var m := (k + 1) % rings[j].size()
			if only_seen and not _road_sees(mb.xf * rings[j][k], mb.xf.basis
					* (rings[j][m] - rings[j][k]).cross(rings[j + 1][k] - rings[j][k])):
				continue
			mb.paint(row, 0.62 + (0.16 if k % 2 == 0 else -0.06))
			mb.quad(rings[j][k], rings[j][m], rings[j + 1][m], rings[j + 1][k])
	mb.paint(top, 0.75)
	mb.polygon(rings[rings.size() - 1])


const MESA_STEPS: Array = [Vector2(0.0, 1.3), Vector2(0.17, 1.04), Vector2(0.2, 0.94), Vector2(0.5, 0.91),
		Vector2(0.53, 0.82), Vector2(0.74, 0.8), Vector2(0.77, 0.73), Vector2(1.0, 0.69)]
const TOWER_STEPS: Array = [Vector2(0.0, 1.45), Vector2(0.16, 0.92), Vector2(0.4, 0.74), Vector2(0.44, 0.58),
		Vector2(0.68, 0.6), Vector2(0.73, 0.43), Vector2(0.9, 0.42), Vector2(0.92, 0.62), Vector2(1.0, 0.5)]
const BUTTE_STEPS: Array = [Vector2(0.0, 1.45), Vector2(0.34, 0.98), Vector2(0.37, 1.0), Vector2(0.62, 0.92),
		Vector2(0.65, 0.76), Vector2(0.97, 0.72), Vector2(1.0, 0.64)]
const BANDS: Array = [&"rock_a", &"rock_b", &"rock_c", &"rock_b", &"rock_a", &"rock_c", &"rock_b", &"rock_a"]


## A rock and the blocks fallen round its foot, as [offset, rings, rows]; the main column first.
func _rock_columns(data: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 800 + int(data.seed)
	var radius: float = data.radius
	var id := int(data.seed)
	var bands := BANDS.slice(id % 3) + BANDS.slice(0, id % 3)
	var steps := TOWER_STEPS if data.tower else (MESA_STEPS if id % 3 != 1 else BUTTE_STEPS)
	var plain: bool = data.get("plain", false)
	var sides := 6 if plain else (7 if radius < 5.0 else (9 if radius < 8.0 else 12))
	if plain:
		# The thin ledges cannot be seen from there.
		var coarse := [steps[0]]
		for k in range(1, steps.size()):
			if k == steps.size() - 1 or steps[k].x - (coarse[-1] as Vector2).x > 0.1:
				coarse.append(steps[k])
		steps = coarse
	var out := [[Transform3D.IDENTITY, _rock_rings(radius, data.height, steps, sides, rng), bands]]
	for k in 3 if data.get("blocks", false) else 0:
		var a := rng.randf() * TAU
		var size := radius * rng.randf_range(0.16, 0.3)
		var offset := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * radius * 0.98, -0.2, -sin(a) * radius * 0.98))
		out.append([offset, _rock_rings(size, size * 1.1, [Vector2(0.0, 1.2), Vector2(0.6, 0.95), Vector2(1.0, 0.55)],
				5, rng, 0.6), [&"rock_a", &"rock_b"]])
	return out


func _make_rock(mb: MeshBuilder, data: Dictionary) -> void:
	var at := mb.xf
	var columns := _rock_columns(data)
	for k in columns.size():
		if k in data.get("dropped", []):
			continue
		mb.xf = at * (columns[k][0] as Transform3D)
		_paint_rings(mb, columns[k][1], columns[k][2], &"rock_top", data.get("unseen", false))
	mb.xf = at


## True if a face at this point with this outward normal looks towards any part of the road.
func _road_sees(at: Vector3, normal: Vector3) -> bool:
	var n := normal.normalized()
	for i in range(0, _track.count, 8):
		if (_track.pos[i] - at).dot(n) > -6.0:
			return true
	return false


## The two legs of the natural arch, from the same numbers for mesh and collision.
func _arch_pillars(lift: float, rng: RandomNumberGenerator) -> Array:
	var out := []
	for side in 2:
		out.append(_rock_rings(2.5, lift + 2.9, [Vector2(0.0, 1.5), Vector2(0.2, 1.05), Vector2(0.45, 0.9),
				Vector2(0.62, 1.0), Vector2(1.0, 1.15)], 9, rng, 3.0))
	return out


## The part of a column a car can touch: every ring up to the first one well over its roof.
func _low_points(rings: Array[PackedVector3Array]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for ring in rings:
		out.append_array(ring)
		var lowest := INF
		for p in ring:
			lowest = minf(lowest, p.y)
		if lowest > HULL_HEIGHT:
			break
	return out


func _make_arch(mb: MeshBuilder, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	var half: float = data.half
	var lift: float = data.lift
	var at := mb.xf
	var pillars := _arch_pillars(lift, rng)
	for k in 2:
		mb.xf = at * Transform3D(Basis.IDENTITY, Vector3((k * 2.0 - 1.0) * (half + ARCH_OUT), 0.0, 0.0))
		_paint_rings(mb, pillars[k], [&"rock_a", &"rock_b", &"rock_c", &"rock_b"], &"rock_top")
	mb.xf = at
	# The span, slice by slice: flat underneath at the pillars, rising over the road.
	const SLICES := 9
	var span := half + ARCH_OUT - 0.6
	var slices := []
	for i in SLICES + 1:
		var t := float(i) / SLICES
		var x := lerpf(-span, span, t)
		var low := lift + sin(t * PI) * 1.3 + rng.randf_range(0.0, 0.25)
		var high := lift + 2.6 + sin(t * PI) * 1.1 + rng.randf_range(-0.4, 0.5)
		var deep := 1.55 + rng.randf_range(-0.3, 0.4) + absf(t - 0.5) * 0.9
		var mid := lerpf(low, high, 0.45)
		slices.append([Vector3(x, low, deep), Vector3(x, mid, deep + 0.35), Vector3(x, high, deep * 0.7),
				Vector3(x, high, -deep * 0.7), Vector3(x, mid, -deep - 0.35), Vector3(x, low, -deep)])
	for i in SLICES:
		var p: Array = slices[i]
		var q: Array = slices[i + 1]
		var rows: Array[StringName] = [&"rock_a", &"rock_b", &"rock_top", &"rock_b", &"rock_c", &"rock_a"]
		for k in 6:
			var m := (k + 1) % 6
			mb.paint(rows[k], 0.6 + (0.12 if i % 2 == 0 else -0.05))
			mb.quad(p[k], q[k], q[m], p[m])


func _make_bridge(mb: MeshBuilder, data: Dictionary) -> void:
	var half: float = data.half
	var deck: float = data.deck
	var reach := half + 9.0
	var planks := int(reach * 2.0 / 1.1)
	for k in planks:
		var x := -reach + (k + 0.5) * reach * 2.0 / planks
		mb.paint(&"wood", 0.4 + 0.3 * float((k * 7) % 3) / 2.0)
		mb.box(Vector3(reach * 2.0 / planks - 0.06, 0.16, 3.2), Vector3(x, deck + 0.42, 0.0))
	for z: float in [-1.35, 1.35]:
		mb.paint(&"trunk", 0.55).box(Vector3(reach * 2.0, 0.34, 0.3), Vector3(0.0, deck + 0.17, z))
		mb.paint(&"wood", 0.55).box(Vector3(reach * 2.0, 0.14, 0.14), Vector3(0.0, deck + 1.55, z))
		var x := -reach + 0.2
		while x < reach:
			mb.paint(&"wood", 0.3).box(Vector3(0.15, 1.1, 0.15), Vector3(x, deck + 1.0, z))
			x += 2.4
	for side: float in [-1.0, 1.0]:
		var x := side * (half + TRESTLE_OUT)
		for z: float in [-1.2, 1.2]:
			mb.paint(&"trunk", 0.6).box(Vector3(0.45, deck + 1.0, 0.45), Vector3(x, deck * 0.5 - 0.5, z))
		for y: float in [deck * 0.3, deck * 0.68]:
			mb.paint(&"trunk", 0.4).box(Vector3(0.22, 0.22, 2.8), Vector3(x, y, 0.0))
		# Struts up to the deck, clear of the road.
		mb.paint(&"trunk", 0.5)
		for z: float in [-1.2, 1.2]:
			var a := Vector3(x, deck - 2.2, z)
			mb.rod(a, a + Vector3(-side * 2.0, 2.2, 0.0), 0.14, 0.14, 5, false, false)
			mb.rod(a, a + Vector3(side * 2.4, 2.2, 0.0), 0.14, 0.14, 5, false, false)
	mb.paint(&"banner_navy", 0.45).box(Vector3(6.4, 0.95, 0.16), Vector3(0.0, deck + 0.55, 1.62))
	mb.glow = 0.45
	mb.paint(&"text", 0.95).text("EMBER CANYON", Vector3(0.0, deck + 0.55, 1.71), 0.5)
	mb.glow = 0.0


func _make_watertower(mb: MeshBuilder, data: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			mb.paint(&"trunk", 0.6).rod(Vector3(x * 2.3, -0.4, z * 2.3), Vector3(x * 1.6, 8.0, z * 1.6), 0.24, 0.2, 5, false, false)
	for y: float in [2.6, 5.4]:
		var r := 2.3 - (y + 0.4) / 8.4 * 0.7
		for k: float in [-1.0, 1.0]:
			mb.paint(&"trunk", 0.4).box(Vector3(r * 2.0, 0.2, 0.2), Vector3(0.0, y, k * r))
			mb.box(Vector3(0.2, 0.2, r * 2.0), Vector3(k * r, y, 0.0))
	mb.paint(&"wood", 0.35).rod(Vector3(0, 7.9, 0), Vector3(0, 8.25, 0), 3.0, 3.0, 12, true, true)
	mb.paint(&"wood", 0.7).rod(Vector3(0, 8.25, 0), Vector3(0, 11.6, 0), 2.6, 2.6, 12, false, true)
	for y: float in [8.8, 11.0]:
		mb.paint(&"metal", 0.25).rod(Vector3(0, y, 0), Vector3(0, y + 0.16, 0), 2.66, 2.66, 12, false, false)
	mb.paint(&"banner_red", 0.5).rod(Vector3(0, 11.6, 0), Vector3(0, 13.5, 0), 3.0, 0.05, 12, true, false)
	mb.paint(&"wood", 0.9).box(Vector3(0.09, 0.09, 0.09), Vector3(0.0, 13.55, 0.0))
	var at := mb.xf
	var side: float = data.side
	mb.xf = at * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3.ZERO)
	mb.paint(&"banner_navy", 0.4).box(Vector3(2.9, 1.0, 0.14), Vector3(0.0, 9.9, 2.66))
	mb.glow = 0.4
	mb.paint(&"text", 0.95).text("EMBER", Vector3(0.0, 9.9, 2.74), 0.6)
	mb.glow = 0.0
	mb.xf = at


func _make_campfire(mb: MeshBuilder, _data: Dictionary) -> void:
	for k in 7:
		var a := TAU * k / 7.0
		mb.paint(&"rock", 0.3 + 0.2 * (k % 2)).box(Vector3(0.3, 0.22, 0.26), Vector3(cos(a) * 0.7, 0.08, sin(a) * 0.7), 0.07)
	for k in 3:
		var a := TAU * k / 3.0
		mb.paint(&"trunk", 0.3).rod(Vector3(cos(a) * 0.6, 0.08, sin(a) * 0.6), Vector3(-cos(a) * 0.1, 0.34, -sin(a) * 0.1), 0.09, 0.08, 5)
	mb.glow = 1.0
	mb.paint(&"lamp_amber", 0.4).rod(Vector3(0, 0.15, 0), Vector3(0.05, 0.95, 0), 0.3, 0.0, 5, false, false)
	mb.paint(&"lamp_amber", 1.0).rod(Vector3(0.16, 0.15, 0.1), Vector3(0.2, 0.62, 0.12), 0.17, 0.0, 4, false, false)
	mb.paint(&"lamp", 0.7).rod(Vector3(-0.1, 0.15, -0.08), Vector3(-0.12, 0.55, -0.1), 0.15, 0.0, 4, false, false)
	mb.glow = 0.0


func _make_ridgetent(mb: MeshBuilder, data: Dictionary) -> void:
	var a := Vector3(-1.25, 0.0, 1.35)
	var b := Vector3(1.25, 0.0, 1.35)
	var top := Vector3(0.0, 1.65, 1.35)
	var back := Vector3(0.0, 0.0, -2.7)
	mb.paint(data.colour, 0.7).quad(b, b + back, top + back, top)
	mb.paint(data.colour, 0.45).quad(a + back, a, top, top + back)
	mb.paint(data.colour, 0.3).tri(a, b, top)
	mb.tri(b + back, a + back, top + back)
	mb.paint(&"black", 0.4).tri(Vector3(-0.5, 0.0, 1.37), Vector3(0.5, 0.0, 1.37), Vector3(0.0, 1.15, 1.37))


func _make_wagon(mb: MeshBuilder, _data: Dictionary) -> void:
	mb.paint(&"wood", 0.45).box(Vector3(1.9, 0.55, 3.6), Vector3(0.0, 0.95, 0.0), 0.06)
	for x: float in [-1.05, 1.05]:
		for z: float in [-1.15, 1.15]:
			mb.paint(&"trunk", 0.4).rod(Vector3(x - 0.08, 0.6, z), Vector3(x + 0.08, 0.6, z), 0.6, 0.6, 10)
			mb.paint(&"wood", 0.8).rod(Vector3(x - 0.1, 0.6, z), Vector3(x + 0.1, 0.6, z), 0.18, 0.18, 8)
	# The canvas hood.
	var arc: Array[Vector2] = [Vector2(-0.98, 1.2), Vector2(-0.88, 2.05), Vector2(-0.45, 2.55), Vector2(0.0, 2.68),
			Vector2(0.45, 2.55), Vector2(0.88, 2.05), Vector2(0.98, 1.2)]
	for k in arc.size() - 1:
		var p := Vector3(arc[k].x, arc[k].y, 1.5)
		var q := Vector3(arc[k + 1].x, arc[k + 1].y, 1.5)
		var back := Vector3(0.0, 0.0, -3.0)
		mb.paint(&"tent", 0.35 + 0.1 * k).quad(q, p, p + back, q + back)
		mb.paint(&"tent", 0.15).quad(p, q, q + back, p + back)
	mb.paint(&"trunk", 0.5).box(Vector3(0.12, 0.12, 1.8), Vector3(0.0, 0.75, -2.6))
	for x: float in [1.7, 2.3]:
		mb.paint(&"wood", 0.55).rod(Vector3(x, 0.0, 1.0), Vector3(x, 0.85, 1.0), 0.3, 0.3, 9)
		mb.paint(&"metal", 0.3).rod(Vector3(x, 0.55, 1.0), Vector3(x, 0.62, 1.0), 0.32, 0.32, 9, false, false)


func _make_wall(mb: MeshBuilder, data: Dictionary) -> void:
	var length: float = data.length
	var index: int = data.index
	var at := mb.xf
	mb.xf = at * Transform3D(Basis(Vector3.RIGHT, atan2(data.rise, length)), Vector3.ZERO)
	mb.paint(&"line_white", 0.15 + 0.3 * (index % 3) / 2.0).box(Vector3(0.5, 0.62, length + 0.05), Vector3(0.0, 0.21, 0.0))
	mb.paint(&"line_white", 0.85).box(Vector3(0.62, 0.17, length - 0.18), Vector3(0.0, 0.6, 0.0), 0.05)
	mb.xf = at


func _make_post(mb: MeshBuilder, data: Dictionary) -> void:
	# White posts vanish against snow, so in winter they are red with white heads.
	var winter: bool = data.get("winter", false)
	mb.paint(&"banner_red" if winter else &"line_white", 0.9).box(Vector3(0.18, 0.9, 0.18), Vector3(0.0, 0.4, 0.0), 0.04)
	mb.paint(&"line_white" if winter else &"banner_red", 0.7).box(Vector3(0.2, 0.2, 0.2), Vector3(0.0, 0.86, 0.0))


func _make_windmill(mb: MeshBuilder, _data: Dictionary) -> void:
	mb.paint(&"rock", 0.6).rod(Vector3(0, -0.6, 0), Vector3(0, 0.8, 0), 2.9, 2.7, 8, false, true)
	mb.paint(&"paint_3", 0.85).rod(Vector3(0, 0.8, 0), Vector3(0, 7.6, 0), 2.5, 1.7, 8, false, false)
	mb.paint(&"banner_red", 0.6).rod(Vector3(0, 7.6, 0), Vector3(0, 10.0, 0), 2.0, 0.05, 8, true, false)
	mb.paint(&"banner_navy", 0.4).box(Vector3(1.0, 1.7, 0.1), Vector3(0.0, 1.6, 2.4))
	mb.paint(&"glass", 0.7).box(Vector3(0.6, 0.7, 0.1), Vector3(0.0, 5.0, 2.02))
	var hub := Vector3(0.0, 7.2, 2.35)
	mb.paint(&"trunk", 0.5).rod(hub - Vector3(0, 0, 1.0), hub + Vector3(0, 0, 0.25), 0.3, 0.3, 8)
	var at := mb.xf
	for k in 4:
		mb.xf = at * Transform3D(Basis(Vector3.BACK, k * PI * 0.5 + 0.42), hub)
		mb.paint(&"wood", 0.5).box(Vector3(0.2, 5.6, 0.14), Vector3(0.0, 2.8, 0.0))
		for j in 4:
			mb.paint(&"paint_3", 0.75 + 0.15 * (j % 2)).box(Vector3(1.0, 0.95, 0.07), Vector3(0.55, 1.9 + j * 1.0, 0.0))
	mb.xf = at


func _make_lighthouse(mb: MeshBuilder, _data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	_rock_stack(mb, 7.5, 3.0, [Vector2(0.0, 1.35), Vector2(0.35, 1.0), Vector2(0.7, 0.86), Vector2(1.0, 0.6)],
			[&"rock"], &"rock", 11, rng, 2.0)
	for k in 5:
		var y := 3.0 + k * 2.9
		var r0 := lerpf(2.4, 1.5, k / 5.0)
		var r1 := lerpf(2.4, 1.5, (k + 1) / 5.0)
		mb.paint(&"banner_red" if k % 2 == 0 else &"paint_3", 0.75)
		mb.rod(Vector3(0, y, 0), Vector3(0, y + 2.9, 0), r0, r1, 12, false, false)
	mb.paint(&"banner_navy", 0.5).rod(Vector3(0, 17.5, 0), Vector3(0, 17.9, 0), 2.3, 2.3, 12)
	for k in 8:
		var a := TAU * k / 8.0
		mb.paint(&"paint_3", 0.9).box(Vector3(0.14, 0.9, 0.14), Vector3(cos(a) * 2.1, 18.3, sin(a) * 2.1))
	mb.paint(&"paint_3", 0.9).rod(Vector3(0, 18.75, 0), Vector3(0, 18.9, 0), 2.2, 2.2, 12, false, false)
	mb.glow = 1.0
	mb.paint(&"lamp", 0.7).rod(Vector3(0, 17.9, 0), Vector3(0, 19.7, 0), 1.15, 1.15, 10, false, false)
	mb.glow = 0.0
	mb.paint(&"banner_red", 0.55).rod(Vector3(0, 19.7, 0), Vector3(0, 21.4, 0), 1.6, 0.05, 12, true, false)
	mb.paint(&"banner_navy", 0.35).box(Vector3(0.12, 1.6, 0.9), Vector3(-2.35, 3.8, 0.0))


func _make_boathouse(mb: MeshBuilder, data: Dictionary) -> void:
	var k: float = data.size
	mb.xf = mb.xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO)
	var paint: StringName = data.paint
	var trim: StringName = &"banner_red" if paint == &"paint_3" else &"paint_3"
	mb.paint(&"wood", 0.4).box(Vector3(7.4, 0.25, 4.9), Vector3(0.4, -0.1, 0.0))
	for x: float in [-2.8, 0.2, 3.8]:
		for z: float in [-2.1, 2.1]:
			mb.paint(&"trunk", 0.3).box(Vector3(0.3, 2.0, 0.3), Vector3(x, -1.0, z))
	mb.paint(paint, 0.65).box(Vector3(5.8, 2.6, 4.2), Vector3(0.0, 1.3, 0.0))
	# Gables and roof, ridge running out to sea.
	for x: float in [-2.9, 2.9]:
		var s := signf(x)
		mb.paint(paint, 0.65).tri(Vector3(x, 2.6, s * 2.1), Vector3(x, 2.6, -s * 2.1), Vector3(x, 4.25, 0.0))
	for z: float in [-1.0, 1.0]:
		var eave := Vector3(0.0, 2.45, z * 2.5)
		var ridge := Vector3(0.0, 4.4, 0.0)
		var x := Vector3(3.15 * z, 0.0, 0.0)
		mb.paint(&"banner_navy", 0.55 + z * 0.15).quad(eave - x, eave + x, ridge + x, ridge - x)
		mb.paint(&"banner_navy", 0.1).quad(eave + x, eave - x, ridge - x, ridge + x)
	for x: float in [-2.92, 2.92]:
		for z: float in [-2.08, 2.08]:
			mb.paint(trim, 0.9).box(Vector3(0.14, 2.6, 0.14), Vector3(x, 1.3, z))
		mb.paint(&"black", 0.6).box(Vector3(0.08, 2.0, 1.9), Vector3(x, 1.0, 0.0))
		mb.paint(trim, 0.9).box(Vector3(0.12, 0.16, 2.2), Vector3(x, 2.05, 0.0))
		mb.box(Vector3(0.1, 1.95, 0.12), Vector3(x, 1.0, 0.0))
		mb.box(Vector3(0.12, 0.6, 0.6), Vector3(x, 3.15, 0.0))
		mb.paint(&"glass", 0.6).box(Vector3(0.16, 0.4, 0.4), Vector3(x, 3.15, 0.0))


func _make_pier(mb: MeshBuilder, _data: Dictionary) -> void:
	for k in 20:
		mb.paint(&"wood", 0.45 + 0.3 * float((k * 7) % 3) / 2.0)
		mb.box(Vector3(1.04, 0.16, 1.9), Vector3(0.55 + k * 1.1, 0.0, 0.0))
	for k in 6:
		for z: float in [-0.95, 0.95]:
			mb.paint(&"trunk", 0.35).box(Vector3(0.28, 2.4, 0.28), Vector3(1.0 + k * 4.1, -0.75, z))
			mb.paint(&"paint_3", 0.8).box(Vector3(0.3, 0.14, 0.3), Vector3(1.0 + k * 4.1, 0.52, z))
	mb.paint(&"wood", 0.6).box(Vector3(0.7, 0.55, 0.7), Vector3(16.0, 0.36, 0.45), 0.05)
	mb.paint(&"banner_red", 0.6).rod(Vector3(18.0, 0.1, -0.5), Vector3(18.0, 0.75, -0.5), 0.28, 0.28, 9)


func _make_boat(mb: MeshBuilder, data: Dictionary) -> void:
	# Stations from stern to bow along -Z: half beam and sheer height.
	var z := [2.5, 1.5, 0.0, -1.5, -2.9]
	var beam := [0.75, 1.05, 1.15, 0.8, 0.04]
	var sheer := [0.75, 0.68, 0.65, 0.75, 1.05]
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var p := [Vector3(0.0, -0.2, z[k]), Vector3(side * beam[k] * 0.8, 0.12, z[k]),
					Vector3(side * beam[k], sheer[k], z[k])]
			var q := [Vector3(0.0, -0.2, z[k + 1]), Vector3(side * beam[k + 1] * 0.8, 0.12, z[k + 1]),
					Vector3(side * beam[k + 1], sheer[k + 1], z[k + 1])]
			for j in 2:
				mb.paint(data.hull if j == 0 else data.trim, 0.7)
				if side > 0.0:
					mb.quad(p[j], q[j], q[j + 1], p[j + 1])
				else:
					mb.quad(q[j], p[j], p[j + 1], q[j + 1])
			var deck := Vector3(0.0, 0.5, z[k])
			var ahead := Vector3(0.0, 0.5, z[k + 1])
			mb.paint(&"wood", 0.7)
			if side > 0.0:
				mb.quad(deck, p[2], q[2], ahead)
			else:
				mb.quad(p[2], deck, ahead, q[2])
	mb.paint(data.hull, 0.45)
	var a := Vector3(-0.75, 0.75, 2.5)
	var b := Vector3(0.75, 0.75, 2.5)
	mb.quad(Vector3(-0.6, 0.12, 2.5), Vector3(0.6, 0.12, 2.5), b, a)
	mb.tri(Vector3(-0.6, 0.12, 2.5), Vector3(0.0, -0.2, 2.5), Vector3(0.6, 0.12, 2.5))
	mb.paint(&"paint_3", 0.9).box(Vector3(1.2, 0.85, 1.3), Vector3(0.0, 0.95, 0.9), 0.1)
	mb.paint(&"glass", 0.5).box(Vector3(1.26, 0.3, 0.9), Vector3(0.0, 1.1, 0.9))
	mb.paint(data.trim, 0.6).box(Vector3(1.35, 0.14, 1.5), Vector3(0.0, 1.45, 0.9))
	mb.paint(&"wood", 0.8).box(Vector3(0.12, 3.6, 0.12), Vector3(0.0, 2.3, -0.6))
	mb.box(Vector3(0.1, 0.1, 1.5), Vector3(0.0, 2.0, 0.1))


func _make_skerry(mb: MeshBuilder, data: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300 + int(data.seed)
	var radius: float = data.radius
	var height: float = data.height
	_rock_stack(mb, radius, height, [Vector2(0.0, 1.25), Vector2(0.3, 1.02), Vector2(0.72, 0.78), Vector2(1.0, 0.45)],
			[&"rock", &"rock", &"rock"], &"hill" if radius > 4.5 else &"rock", 7 if radius < 4.0 else 10, rng, 1.0)
	for k in int(data.trees):
		var a := rng.randf() * TAU
		var p := Vector3(cos(a), 0.0, sin(a)) * radius * rng.randf_range(0.0, 0.3) + Vector3(0.0, height * 0.9, 0.0)
		var tall := rng.randf_range(2.6, 4.6)
		for j in 2:
			var y := tall * (0.1 + 0.36 * j)
			mb.paint(&"pine", 0.35 + 0.2 * j)
			mb.rod(p + Vector3(0.0, y, 0.0), p + Vector3(-0.3 * (j + 1), y + tall * 0.55, 0.0),
					tall * (0.34 - 0.08 * j), 0.0, 6, false, false)


# --- Far hills -----------------------------------------------------------------------------------------

## Two rings of ridges past the map edge, so the land never just stops.
func build_hills(parent: Node3D, material: Material) -> void:
	if look == &"canyon":
		_build_cliffs(parent, material)
		return
	var mb := MeshBuilder.new()
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 1.0
	for layer in 2:
		const SEGMENTS := 72
		var radius := 292.0 if layer == 0 else 430.0
		var tall := 46.0 if layer == 0 else 105.0
		var row: StringName = &"hill" if layer == 0 else &"hill_far"
		var ring := []
		for k in SEGMENTS:
			var a := TAU * k / SEGMENTS
			var out := Vector3(cos(a), 0.0, -sin(a))
			var h := tall + noise.get_noise_2d(cos(a) * 3.0 + layer * 9.0, sin(a) * 3.0) * tall * 0.75 \
					+ noise.get_noise_2d(cos(a) * 9.0, sin(a) * 9.0 + layer * 4.0) * tall * 0.3
			# On the coast the ring opens to the sea, sloping down into it on both sides.
			if look == &"coast":
				h *= 1.0 - smoothstep(0.1, 0.55, out.x)
			ring.append([out * (radius - 34.0) + Vector3(0.0, -14.0, 0.0),
					out * (radius + noise.get_noise_2d(k * 0.7, layer * 3.0) * 16.0) + Vector3(0.0, h * 0.62, 0.0),
					out * (radius + 26.0) + Vector3(0.0, h, 0.0)])
		for k in SEGMENTS:
			if look == &"coast" and cos(TAU * (k + 0.5) / SEGMENTS) > 0.5:
				continue
			var p: Array = ring[k]
			var q: Array = ring[(k + 1) % SEGMENTS]
			var lift := 0.12 * (k % 2)
			mb.paint(row, 0.25 + lift).tri(p[0], q[1], q[0])
			mb.paint(row, 0.35 + lift * 0.5).tri(p[0], p[1], q[1])
			mb.paint(row, 0.55 + lift).tri(p[1], q[2], q[1])
			mb.paint(row, 0.75 - lift).tri(p[1], p[2], q[2])
	var node := MeshInstance3D.new()
	node.name = "Hills"
	node.mesh = mb.commit()
	node.material_override = material
	parent.add_child(node)


## The canyon's horizon: two rings of flat-topped cliffs, banded, only the faces that look inwards.
func _build_cliffs(parent: Node3D, material: Material) -> void:
	var mb := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for layer in 2:
		const SEGMENTS := 120
		var radius := 300.0 if layer == 0 else 440.0
		var tall := 44.0 if layer == 0 else 92.0
		# One height per butte, with a gap or a slope between.
		var heights: Array[float] = []
		while heights.size() < SEGMENTS:
			var h := tall * rng.randf_range(0.55, 1.25)
			for k in rng.randi_range(3, 8):
				heights.append(h)
			h = tall * rng.randf_range(0.22, 0.45)
			for k in rng.randi_range(1, 4):
				heights.append(h)
		heights.resize(SEGMENTS)
		# [how far in from the ridge, part of the height]
		var profile: Array[Vector2] = [Vector2(48.0, -0.3), Vector2(30.0, 0.26), Vector2(19.0, 0.31), Vector2(15.0, 0.62),
				Vector2(7.0, 0.68), Vector2(4.0, 1.0)]
		var rows: Array[StringName] = [&"hill", &"rock_top", &"rock_b", &"rock_c", &"rock_a"]
		if layer == 1:
			rows = [&"hill_far", &"hill_far", &"hill_far", &"hill_far", &"hill_far"]
		var shades := [0.3, 0.55, 0.35, 0.75, 0.6] if layer == 0 else [0.2, 0.45, 0.35, 0.8, 0.6]
		var ring := []
		for k in SEGMENTS:
			var a := TAU * k / SEGMENTS
			var out := Vector3(cos(a), 0.0, -sin(a))
			var jag := rng.randf_range(-7.0, 7.0)
			var column: Array[Vector3] = []
			for p in profile:
				column.append(out * (radius - p.x + jag) + Vector3(0.0, heights[k] * p.y, 0.0))
			ring.append(column)
		for k in SEGMENTS:
			var p: Array = ring[k]
			var q: Array = ring[(k + 1) % SEGMENTS]
			for j in profile.size() - 1:
				mb.paint(rows[j], shades[j] + 0.1 * (k % 2))
				mb.tri(p[j], q[j + 1], q[j])
				mb.tri(p[j], p[j + 1], q[j + 1])
	var node := MeshInstance3D.new()
	node.name = "Hills"
	node.mesh = mb.commit()
	node.material_override = material
	parent.add_child(node)
