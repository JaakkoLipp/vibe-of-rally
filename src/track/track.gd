class_name Track
extends RefCounted
## A loop resampled to even steps, with its ground and the conversions between world and lap positions.

## Surface indices in `surfaces`.
enum { TARMAC, GRAVEL, SNOW, CURB, GRASS, DEEP_SNOW }

const SURFACE_IDS: Array[StringName] = [&"tarmac", &"gravel", &"snow", &"curb", &"grass", &"deep_snow"]
const CURB_WIDTH := 0.6
## Corners tighter than this radius get a curb on the inside when they are tarmac.
const CURB_RADIUS := 45.0
const SPACING := 2.0
const GRID_SLOTS := 6

var length := 0.0
var count := 0
var step := 0.0
var winter := false
var title := ""
var def: TrackDef
## Height of the sea surface, if the scenery has put one there.
var sea := -INF
var pos: PackedVector3Array
var dir: PackedVector3Array
var right: PackedVector3Array
var half_width: PackedFloat32Array
## Radians, positive raises the right edge.
var bank: PackedFloat32Array
var curvature: PackedFloat32Array
var surface: PackedByteArray
var curb_left: PackedByteArray
var curb_right: PackedByteArray
var surfaces: Array[Surface] = []
var ground: TrackGround


static func build(def: TrackDef, snowy: bool) -> Track:
	var t := Track.new()
	t.def = def
	t.winter = snowy
	t.title = def.title
	for id in SURFACE_IDS:
		t.surfaces.append(load("res://data/surfaces/%s.tres" % id) as Surface)
	t._resample(def)
	t._shape(def.height_reach)
	t._paint(def)
	t.ground = TrackGround.new()
	t.ground.setup(t)
	return t


## Centripetal Catmull-Rom through the control points, then cut into even steps of flat length.
func _resample(def: TrackDef) -> void:
	const FINE := 24
	var n := def.points.size()
	var line: PackedVector3Array = []
	var wide: PackedFloat32Array = []
	var tilt: PackedFloat32Array = []
	for i in n:
		var p0 := def.points[(i + n - 1) % n]
		var p1 := def.points[i]
		var p2 := def.points[(i + 1) % n]
		var p3 := def.points[(i + 2) % n]
		var t1 := sqrt(_flat(p0).distance_to(_flat(p1)))
		var t2 := t1 + sqrt(_flat(p1).distance_to(_flat(p2)))
		var t3 := t2 + sqrt(_flat(p2).distance_to(_flat(p3)))
		for k in FINE:
			var f := float(k) / FINE
			var u := lerpf(t1, t2, f)
			var a1 := p0.lerp(p1, u / t1)
			var a2 := p1.lerp(p2, (u - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (u - t2) / (t3 - t2))
			var b1 := a1.lerp(a2, u / t2)
			var b2 := a2.lerp(a3, (u - t1) / (t3 - t1))
			line.append(b1.lerp(b2, (u - t1) / (t2 - t1)))
			wide.append(lerpf(def.widths[i], def.widths[(i + 1) % n], f))
			tilt.append(lerpf(def.banks[i], def.banks[(i + 1) % n], f))
	var m := line.size()
	var run: PackedFloat32Array = [0.0]
	for i in m:
		run.append(run[i] + _flat(line[i]).distance_to(_flat(line[(i + 1) % m])))
	length = run[m]
	count = roundi(length / SPACING)
	step = length / count
	pos.resize(count)
	half_width.resize(count)
	bank.resize(count)
	var j := 0
	for i in count:
		var s := i * step
		while run[j + 1] < s:
			j += 1
		var f := (s - run[j]) / maxf(run[j + 1] - run[j], 0.0001)
		var k := (j + 1) % m
		pos[i] = line[j].lerp(line[k], f)
		half_width[i] = lerpf(wide[j], wide[k], f) * 0.5
		bank[i] = lerpf(tilt[j], tilt[k], f)


func _shape(height_reach: int) -> void:
	# Rounds off the joins between control points in height, width and bank.
	var y: PackedFloat32Array = []
	y.resize(count)
	for i in count:
		y[i] = pos[i].y
	y = _smooth(y, height_reach)
	half_width = _smooth(half_width, 4)
	bank = _smooth(bank, 5)
	for i in count:
		pos[i].y = y[i]
	dir.resize(count)
	right.resize(count)
	for i in count:
		dir[i] = _flat(pos[(i + 1) % count] - pos[(i + count - 1) % count]).normalized()
		right[i] = dir[i].cross(Vector3.UP)
	var bend: PackedFloat32Array = []
	bend.resize(count)
	for i in count:
		var a := dir[(i + count - 1) % count]
		var b := dir[(i + 1) % count]
		bend[i] = a.signed_angle_to(b, Vector3.UP) / (2.0 * step)
	curvature = _smooth(bend, 1)


func _paint(def: TrackDef) -> void:
	surface.resize(count)
	curb_left.resize(count)
	curb_right.resize(count)
	for i in count:
		var f := i * step / length
		var index := SNOW
		if not winter:
			index = GRAVEL
			for zone in def.zones:
				if f >= float(zone["from"]) and f < float(zone["to"]):
					index = SURFACE_IDS.find(zone["surface"])
		surface[i] = index
	for i in count:
		if surface[i] != TARMAC or absf(curvature[i]) < 1.0 / CURB_RADIUS:
			continue
		# Run the curb a little past the tight part.
		for k in range(-2, 3):
			var j := posmod(i + k, count)
			if surface[j] != TARMAC:
				continue
			if curvature[i] > 0.0:
				curb_left[j] = 1
			else:
				curb_right[j] = 1


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _smooth(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	var out := values.duplicate()
	for i in count:
		var sum := 0.0
		for k in range(-reach, reach + 1):
			sum += values[posmod(i + k, count)]
		out[i] = sum / (2 * reach + 1)
	return out


func _flat_distance2(p: Vector3, i: int) -> float:
	var x := p.x - pos[i].x
	var z := p.z - pos[i].z
	return x * x + z * z


func _walk(p: Vector3, from: int) -> int:
	var best := from
	var best_d := _flat_distance2(p, from)
	var moved := true
	while moved:
		moved = false
		var at := best
		for k: int in [-4, -3, -2, -1, 1, 2, 3, 4]:
			var j := posmod(at + k, count)
			var d := _flat_distance2(p, j)
			if d < best_d:
				best_d = d
				best = j
				moved = true
	return best


func _search_all(p: Vector3) -> int:
	var best := 0
	var best_d := INF
	for i in count:
		var d := _flat_distance2(p, i)
		if d < best_d:
			best_d = d
			best = i
	return best


## x = metres along the lap, y = metres right of the centre line, z = sample index.
## A hint (the last index) is quickest; a stale hint falls back to the grid.
func locate(p: Vector3, hint := -1) -> Vector3:
	var i := -1
	if hint >= 0:
		i = _walk(p, hint % count)
		var limit := half_width[i] + 8.0
		if _flat_distance2(p, i) > limit * limit:
			i = -1
	if i < 0:
		var near := ground.near_sample(p.x, p.z)
		i = _walk(p, near) if near >= 0 else _search_all(p)
	# The segment whose two end normals enclose p, then the fraction between them.
	var j := i if (p - pos[i]).dot(dir[i]) >= 0.0 else posmod(i - 1, count)
	var k := (j + 1) % count
	var a := (p - pos[j]).dot(dir[j])
	var b := (p - pos[k]).dot(dir[k])
	var f := clampf(a / (a - b), 0.0, 1.0) if absf(a - b) > 0.0001 else 0.0
	var c := pos[j].lerp(pos[k], f)
	var r := right[j].lerp(right[k], f).normalized()
	var d := (p.x - c.x) * r.x + (p.z - c.z) * r.z
	var s := fposmod((j + f) * step, length)
	if s > length - 0.001:
		s = 0.0
	return Vector3(s, d, (j + roundi(f)) % count)


## The world position s metres along the lap and d metres right of the centre, on the ground.
func point(s: float, d: float) -> Vector3:
	var u := fposmod(s, length) / step
	var j := int(u) % count
	var f := u - floorf(u)
	var k := (j + 1) % count
	var p := pos[j].lerp(pos[k], f) + right[j].lerp(right[k], f).normalized() * d
	p.y = ground.height_at(p.x, p.z)
	return p


## A car position on the ground at s, d, facing along the track.
func pose(s: float, d: float) -> Transform3D:
	var u := fposmod(s, length) / step
	var j := int(u) % count
	var ahead := dir[j].lerp(dir[(j + 1) % count], u - floorf(u)).normalized()
	var origin := point(s, d)
	var hit := GroundHit.new()
	ground.sample(origin.x, origin.z, hit)
	var up := hit.normal
	var forward := (ahead - up * ahead.dot(up)).normalized()
	return Transform3D(Basis(forward.cross(up), up, -forward), origin)


## Start slot i, 0 = pole (left, the inside of the first turn). Two per row behind the line, staggered.
func grid_pose(i: int) -> Transform3D:
	@warning_ignore("integer_division")
	var row := i / 2
	var col := i % 2
	return pose(-(6.0 + row * 8.0 + col * 4.0), -2.8 if col == 0 else 2.8)
