class_name Props
extends RefCounted
## Everything people put beside the road: the start gantry, barriers, signs, the service area, spectators,
## and the hill silhouettes past the edge of the map. Planned first (so shadows and collision know about
## it), then built into one mesh per sector.

const SECTOR := 128.0
const LAMPS := 5
const LAMP_HEIGHT := 4.55
const GANTRY_S := 3.0


class Item:
	var kind: StringName
	var xf := Transform3D.IDENTITY
	var data: Dictionary = {}


var items: Array[Item] = []
## Collision boxes as [Transform3D at the centre, size].
var boxes: Array = []
## Cast shadows as [Transform3D at the base, size, lift].
var shadows: Array = []
## Ground footprints (x, z, radius) that trees stay out of.
var keep_clear: Array[Vector3] = []
var lights: MeshInstance3D
var people := 0

var _track: Track
var _ground: TrackMesh
var _rng := RandomNumberGenerator.new()
var _sectors := {}
var _light_meshes := {}
var _gantry := Transform3D.IDENTITY


# --- Planning ------------------------------------------------------------------------------------------

func plan(t: Track, ground: TrackMesh) -> void:
	_track = t
	_ground = ground
	_rng.seed = 4711
	_plan_start()
	_plan_corners()
	_plan_boards()
	_plan_fences()
	_plan_logs()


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
	_add(&"gantry", _gantry, {span = w + 1.6})
	for side: float in [-1.0, 1.0]:
		var leg := _at(GANTRY_S, side * (w + 1.6))
		_solid(leg, Vector3(0.6, 5.6, 0.6))
		_clear(leg.origin, 4.0)
	shadows.append([_gantry, Vector3((w + 1.6) * 2.0, 0.45, 0.5), 5.0])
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
	var pitch := 1.15 if style == &"tyres" else (1.45 if style == &"hay" else 2.0)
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
		if style != &"planks" and k % 7 == 6:
			continue
		var mid := (a + b) * 0.5
		if not _free(mid, 0.8):
			continue
		var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var xf := Transform3D(Basis.looking_at(along.normalized()), mid)
		_add(style, xf, {length = a.distance_to(b), rise = b.y - a.y, index = k})
		_clear(mid, 1.8)
	var thick := 0.9 if style == &"tyres" else (0.65 if style == &"hay" else 0.18)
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
	var made := 0
	var s := 34.0
	while s < _track.length - 60.0:
		var i := int(s / _track.step)
		var straight := true
		for k in range(-6, 7):
			straight = straight and absf(_track.curvature[posmod(i + k, _track.count)]) < 1.0 / 90.0
		var side := 1.0 if made % 2 == 0 else -1.0
		var xf := _at(s, side * (_half(s) + 4.2))
		if straight and _free(xf.origin, 1.8):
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
		if _free(xf.origin, 2.2):
			_add(&"logs", xf)
			_solid(xf, Vector3(1.5, 1.0, 3.2))
			_clear(xf.origin, 3.5)


# --- Building ------------------------------------------------------------------------------------------

func _builder(p: Vector3) -> MeshBuilder:
	var key := Vector2i(floori((p.x + 256.0) / SECTOR), floori((p.z + 256.0) / SECTOR))
	if not _sectors.has(key):
		var mb := MeshBuilder.new()
		mb.smooth = false
		_sectors[key] = mb
	return _sectors[key]


func build(parent: Node3D, bake: ShadowBake, material: Material) -> void:
	for item in items:
		var p := item.xf.origin
		var mb := _builder(p)
		mb.xf = item.xf
		# The gantry is tall enough to stand in the sun whatever its feet do.
		mb.ao = 1.0 if item.kind == &"gantry" else 0.68 + 0.32 * bake.lit(p.x, p.z)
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
	mb.paint(&"text", 0.9).text("KETTLE LOOP", Vector3(0.0, 6.22, 0.115), 0.72)
	var back := mb.xf
	mb.xf = back * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	mb.text("KETTLE LOOP", Vector3(0.0, 6.22, 0.115), 0.72)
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
		mb.rod(Vector3(0.0, k * 0.29, 0.0), Vector3(0.0, k * 0.29 + 0.25, 0.0), 0.47, 0.47, 8, false, true)
	mb.paint(&"black", 0.2).rod(Vector3(0.0, 0.83, 0.0), Vector3(0.0, 0.835, 0.0), 0.22, 0.22, 8, false, true)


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


# --- Far hills -----------------------------------------------------------------------------------------

## Two rings of ridges past the map edge, so the land never just stops.
func build_hills(parent: Node3D, material: Material) -> void:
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
			ring.append([out * (radius - 34.0) + Vector3(0.0, -14.0, 0.0),
					out * (radius + noise.get_noise_2d(k * 0.7, layer * 3.0) * 16.0) + Vector3(0.0, h * 0.62, 0.0),
					out * (radius + 26.0) + Vector3(0.0, h, 0.0)])
		for k in SEGMENTS:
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
