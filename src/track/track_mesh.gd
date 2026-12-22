class_name TrackMesh
extends RefCounted
## The ground you see: faceted terrain and the road ribbon on top of it, cut into square chunks that each
## draw in one call with the baked shadow map.

const HALF := 256.0
## Six by six: fewer draw calls than smaller pieces, for a few more triangles.
const CHUNK := 512.0 / 6.0
## Terrain vertex grid: 2 m apart. Far from the road only every other one is used (4 m cells).
const GRID := 257
## Cells nearer to the road edge than this are cut fine.
const FINE_REACH := 9.0
## The ribbon reaches this far past the road edge: verge, then a lip that dips into the terrain.
const VERGE := 2.6
## How far the terrain is pushed down under the ribbon.
const SINK := 0.1
const LIFT := 0.01
## The coast look: the sea lies on the side x > about this.
const SHORE_X := 154.0
## The sea surface lies this far under the lowest road near it, and the sea bed this far under the surface.
const SEA_DROP := 2.6
const SEA_BED := 1.5


class Soup:
	## Loose triangles of one chunk.
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()

	## Either winding: the face is turned upwards and the normal worked out from the corners.
	func tri(a: Vector3, b: Vector3, d: Vector3, ua: Vector2, ub: Vector2, ud: Vector2) -> void:
		var normal := (d - a).cross(b - a).normalized()
		if normal.y < 0.0:
			normal = -normal
			v.append(a)
			v.append(d)
			v.append(b)
			uv.append(ua)
			uv.append(ud)
			uv.append(ub)
		else:
			v.append(a)
			v.append(b)
			v.append(d)
			uv.append(ua)
			uv.append(ub)
			uv.append(ud)
		for i in 3:
			n.append(normal)
			c.append(Color.WHITE)


var track: Track
var triangles := 0
## Set before setup(). The coast look also carves the land down to the sea.
var look := &"autumn"
## Height of the sea surface, coast look only.
var sea := -INF
## Where the water begins, one x per metre of z.
var _shore := PackedFloat32Array()
## How much sand the dunes of the coast's gravel run add, on the 1 m grid. Empty elsewhere.
var _dune := PackedFloat32Array()
## Centre x, z and radius of each of those dunes.
var dunes: Array[Vector3] = []
## Terrain height of each 2 m vertex, sunk under the road.
var _y := PackedFloat32Array()
var _fine := PackedByteArray()
var _soups := {}
var _noise := FastNoiseLite.new()
var _patch := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _rows := {}


func setup(t: Track) -> void:
	track = t
	_noise.seed = 21
	_noise.frequency = 0.017
	_noise.fractal_octaves = 3
	_patch.seed = 5
	_patch.frequency = 0.13
	_rng.seed = 1234
	if look == &"coast":
		_shape_coast()
		_raise_dunes()
	_make_grid()
	if look == &"coast":
		_match_coast()


## Distance from the road edge in metres, negative on the road. INF more than about 18 m away.
func edge_distance(x: float, z: float) -> float:
	var i := track.ground.near_sample(x, z)
	if i < 0:
		return INF
	var n := track.count
	var best := INF
	for j: int in [(i + n - 1) % n, i]:
		var a := track.pos[j]
		var b := track.pos[(j + 1) % n]
		var abx := b.x - a.x
		var abz := b.z - a.z
		var f := clampf(((x - a.x) * abx + (z - a.z) * abz) / (abx * abx + abz * abz), 0.0, 1.0)
		var dx := x - a.x - abx * f
		var dz := z - a.z - abz * f
		best = minf(best, dx * dx + dz * dz)
	return sqrt(best) - track.half_width[i]


## x where the sea begins at this z. INF away from the coast look.
func shore_x(z: float) -> float:
	if _shore.is_empty():
		return INF
	return _shore[clampi(roundi(z + HALF), 0, _shore.size() - 1)]


## Draws the coast line round the road, then lets the land fall to it. The road corridor stays as it is.
func _shape_coast() -> void:
	var wobble := FastNoiseLite.new()
	wobble.seed = 17
	wobble.frequency = 0.016
	var rows := int(HALF * 2.0) + 1
	var need := PackedFloat32Array()
	need.resize(rows)
	for iz in rows:
		need[iz] = SHORE_X + wobble.get_noise_1d(iz) * 9.0
	for i in track.count:
		var p := track.pos[i]
		var room := p.x + track.half_width[i] + 17.0
		var centre := roundi(p.z + HALF)
		for k in range(-30, 31):
			var iz := centre + k
			if iz >= 0 and iz < rows:
				need[iz] = maxf(need[iz], room - maxf(absf(k) - 12.0, 0.0) * 0.8)
	_shore.resize(rows)
	for iz in rows:
		var sum := 0.0
		for k in range(-10, 11):
			sum += need[clampi(iz + k, 0, rows - 1)]
		_shore[iz] = sum / 21.0
	var low := INF
	var lowest := INF
	for i in track.count:
		var p := track.pos[i]
		lowest = minf(lowest, p.y)
		if p.x > shore_x(p.z) - 60.0:
			low = minf(low, p.y)
	sea = (low if low < INF else lowest) - SEA_DROP
	track.sea = sea
	var ground := track.ground
	var heights := ground.heights
	var points := TrackGround.POINTS
	for iz in points:
		var line := _shore[mini(iz, rows - 1)]
		for ix in range(maxi(0, int(line - 34.0 + HALF)), points):
			var x := ix - HALF
			var d := x - line
			var w := smoothstep(-34.0, -6.0, d)
			if w <= 0.0:
				continue
			var edge := edge_distance(x, iz - HALF)
			w *= smoothstep(2.4, 9.0, edge)
			var target := sea + 0.4 - d * 0.04
			if d > 0.0:
				target = maxf(sea + 0.4 - d * 0.2, sea - SEA_BED)
			var k := iz * points + ix
			heights[k] = lerpf(heights[k], target, w)
	ground.heights = heights


## Height of the dune sand at a point.
func dune_at(x: float, z: float) -> float:
	if _dune.is_empty():
		return 0.0
	return _dune[clampi(roundi(z + HALF), 0, TrackGround.POINTS - 1) * TrackGround.POINTS
			+ clampi(roundi(x + HALF), 0, TrackGround.POINTS - 1)]


## True inside the track's gravel zone, which lies under snow in winter and keeps its dunes.
func _on_gravel_run(part: float) -> bool:
	return track.def != null and track.def.zones.any(func(zone: Dictionary) -> bool:
		return zone.surface == &"gravel" and part >= zone.from and part < zone.to)


## Long low dunes beside the gravel, both sides in turn. They are land like any other: a car runs up one and
## back down, and they keep clear of every stretch of road.
func _raise_dunes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	var points := TrackGround.POINTS
	var ground := track.ground
	var heights := ground.heights
	_dune.resize(points * points)
	var side := 1.0
	var i := 0
	while i < track.count:
		if not _on_gravel_run(i * track.step / track.length):
			i += 1
			continue
		side = -side
		var radius := rng.randf_range(7.5, 11.0)
		var tall := rng.randf_range(1.5, 2.8)
		var c := track.pos[i] + track.right[i] * side * (track.half_width[i] + radius * 0.8 + rng.randf_range(2.0, 6.0))
		var along := Vector2(track.dir[i].x, track.dir[i].z).rotated(rng.randf_range(-0.3, 0.3))
		i += rng.randi_range(5, 8)
		if c.x > shore_x(c.z) - 36.0:
			continue
		dunes.append(Vector3(c.x, c.z, radius))
		var reach := ceili(radius * 1.7)
		for iz in range(maxi(0, int(c.z + HALF) - reach), mini(points, int(c.z + HALF) + reach + 1)):
			for ix in range(maxi(0, int(c.x + HALF) - reach), mini(points, int(c.x + HALF) + reach + 1)):
				var off := Vector2(ix - HALF - c.x, iz - HALF - c.z)
				var u := off.dot(along) / (radius * 1.7)
				var v := off.cross(along) / radius
				var q := 1.0 - u * u - v * v
				if q <= 0.0:
					continue
				var k := iz * points + ix
				var lift := tall * q * q * smoothstep(3.6, 9.0, edge_distance(ix - HALF, iz - HALF))
				if lift > _dune[k]:
					heights[k] += lift - _dune[k]
					_dune[k] = lift
	ground.heights = heights


## The carve works on the 1 m physics grid but the land is drawn 2 to 4 m coarser, and a car would sink into
## the shore. So on the coast the wheels get the drawn facets everywhere off the road and its verge.
func _match_coast() -> void:
	var ground := track.ground
	var heights := ground.heights
	var points := TrackGround.POINTS
	for iz in points:
		var row := (iz >> 1) * GRID
		# Every 1 m point is a corner of a facet or the middle of one of its edges or of its diagonal.
		var down := (iz & 1) * GRID
		for ix in points:
			var k := iz * points + ix
			var near := row + (ix >> 1)
			var drawn := (_y[near] + _y[near + down + (ix & 1)]) * 0.5
			# Most of the map already agrees; only the rest is worth the distance to the road.
			if absf(drawn - heights[k]) > 0.04 and edge_distance(ix - HALF, iz - HALF) >= VERGE:
				heights[k] = drawn
	ground.heights = heights


func _make_grid() -> void:
	_y.resize(GRID * GRID)
	_fine.resize(128 * 128)
	var ground := track.ground
	for cz in 128:
		for cx in 128:
			var d := edge_distance(cx * 4.0 + 2.0 - HALF, cz * 4.0 + 2.0 - HALF)
			_fine[cz * 128 + cx] = 1 if d < FINE_REACH else 0
	for iz in GRID:
		for ix in GRID:
			var x := ix * 2.0 - HALF
			var z := iz * 2.0 - HALF
			var h := ground.height_at(x, z)
			var d := edge_distance(x, z)
			if d < VERGE + 0.9:
				h -= SINK
			_y[iz * GRID + ix] = h
	# Coarse cells have straight edges, so the middle points they share with fine cells must lie on them.
	for cz in 128:
		for cx in 128:
			if _fine[cz * 128 + cx] == 1:
				continue
			var k := cz * 2 * GRID + cx * 2
			_y[k + 1] = (_y[k] + _y[k + 2]) * 0.5
			_y[k + 2 * GRID + 1] = (_y[k + 2 * GRID] + _y[k + 2 * GRID + 2]) * 0.5
			_y[k + GRID] = (_y[k] + _y[k + 2 * GRID]) * 0.5
			_y[k + GRID + 2] = (_y[k + 2] + _y[k + 2 * GRID + 2]) * 0.5
			_y[k + GRID + 1] = (_y[k] + _y[k + 2 * GRID + 2]) * 0.5


## Height of the terrain mesh (not the road ribbon), for standing things on it.
func terrain_y(x: float, z: float) -> float:
	var gx := clampf((x + HALF) * 0.5, 0.0, GRID - 1.001)
	var gz := clampf((z + HALF) * 0.5, 0.0, GRID - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var k := iz * GRID + ix
	var a := _y[k]
	var d := _y[k + GRID + 1]
	if fx > fz:
		var b := _y[k + 1]
		return a + (b - a) * fx + (d - b) * fz
	var c := _y[k + GRID]
	return a + (d - c) * fx + (c - a) * fz


## Height of what is visible at x, z: the ribbon near the road, the terrain elsewhere.
func visible_y(x: float, z: float, edge: float) -> float:
	if edge < VERGE - 0.5:
		return track.ground.height_at(x, z) + LIFT
	return terrain_y(x, z)


func _uv(row: StringName, shade: float) -> Vector2:
	if not _rows.has(row):
		_rows[row] = Palette.uv(row, 0.0).y
	return Vector2(clampf(shade, 0.0, 1.0) * 0.9375 + 0.03125, _rows[row])


func _soup(x: float, z: float) -> Soup:
	var key := Vector2i(floori((x + HALF) / CHUNK), floori((z + HALF) / CHUNK))
	var s: Soup = _soups.get(key)
	if s == null:
		s = Soup.new()
		_soups[key] = s
	return s


## Palette row of open land at a point: meadow, dry grass, bare earth on steep ground, darker hills.
func land_row(x: float, z: float, y: float, slope: float) -> StringName:
	if look == &"coast":
		if y < sea + 0.55:
			return &"rock" if slope < 0.985 else &"beach"
		if y < sea + 1.15 or dune_at(x, z) > 0.3:
			return &"beach"
	if slope < (0.85 if look == &"coast" else 0.9):
		return &"rock" if look == &"coast" else &"earth"
	if maxf(absf(x), absf(z)) > 196.0 or y > (11.0 if look == &"autumn" else 17.0):
		return &"hill"
	return &"grass_dry" if _dryness(x, z) > 0.5 else &"grass"


## 0 = green meadow, 1 = dry grass.
func _dryness(x: float, z: float) -> float:
	return smoothstep(-0.03, 0.17, _noise.get_noise_2d(x, z) + _patch.get_noise_2d(x, z) * 0.16)


## Meadow colour at a point. The two grasses are neighbours in the palette, so a point between them blends.
func _meadow_uv(p: Vector3, jitter: float) -> Vector2:
	var green := _uv(&"grass", land_shade(p.x, p.z) + jitter)
	return Vector2(green.x, lerpf(green.y, _uv(&"grass_dry", 0.0).y, _dryness(p.x, p.z)))


## Large soft light and dark across the land.
func land_shade(x: float, z: float) -> float:
	return 0.6 + _noise.get_noise_2d(z * 2.3 + 91.0, x * 2.3) * 0.75


func build_terrain() -> void:
	for cz in 128:
		for cx in 128:
			var fine := _fine[cz * 128 + cx] == 1
			var parts := 2 if fine else 1
			var step := 2 / parts
			for qz in parts:
				for qx in parts:
					var ix := cx * 2 + qx * step
					var iz := cz * 2 + qz * step
					var a := _vertex(ix, iz)
					var b := _vertex(ix + step, iz)
					var c := _vertex(ix, iz + step)
					var d := _vertex(ix + step, iz + step)
					# Nobody sees the sea bed.
					if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) < sea - 0.6:
						continue
					var soup := _soup(cx * 4.0 - HALF + 2.0, cz * 4.0 - HALF + 2.0)
					_land_tri(soup, a, b, d)
					_land_tri(soup, a, d, c)


func _vertex(ix: int, iz: int) -> Vector3:
	return Vector3(ix * 2.0 - HALF, _y[iz * GRID + ix], iz * 2.0 - HALF)


func _land_tri(soup: Soup, a: Vector3, b: Vector3, c: Vector3) -> void:
	var mid := (a + b + c) / 3.0
	var slope := absf((b - a).cross(c - a).normalized().y)
	var row := land_row(mid.x, mid.z, mid.y, slope)
	var jitter := _rng.randf_range(-0.06, 0.06)
	if row == &"grass" or row == &"grass_dry":
		soup.tri(a, b, c, _meadow_uv(a, jitter), _meadow_uv(b, jitter), _meadow_uv(c, jitter))
		return
	soup.tri(a, b, c, _uv(row, land_shade(a.x, a.z) + jitter), _uv(row, land_shade(b.x, b.z) + jitter),
			_uv(row, land_shade(c.x, c.z) + jitter))


# --- Road ---------------------------------------------------------------------------------------------

## Sideways offset of the worn driving line: towards the inside of the bend.
func _line_offset(i: int) -> float:
	var sum := 0.0
	for k in range(-8, 9, 2):
		sum += track.curvature[posmod(i + k, track.count)]
	var room := track.half_width[i] - 2.4
	return clampf(-sum / 9.0 * 90.0, -room, room)


## The cuts across the road at sample i, ten strips from the left edge to the right one.
func _cuts(i: int, loose: bool) -> PackedFloat32Array:
	var w := track.half_width[i]
	var d := _line_offset(i)
	if loose:
		return PackedFloat32Array([-w, -w + 0.9, d - 1.55, d - 1.15, d - 0.55, d, d + 0.55, d + 1.15, d + 1.55, w - 0.9, w])
	return PackedFloat32Array([-w, -w + 0.22, -w + 0.4, d - 1.35, d - 0.5, d, d + 0.5, d + 1.35, w - 0.4, w - 0.22, w])


## Colour of strip k (0..9) at its left or right side for one surface.
func _strip(surface: int, k: int, side: int) -> Array:
	match surface:
		Track.TARMAC:
			match k:
				1, 8:
					return [&"line_white", 0.75]
				3, 6:
					return [&"tarmac_worn", 0.25 if (k == 3) == (side == 0) else 0.6]
				0, 9:
					return [&"tarmac", 0.25]
				_:
					return [&"tarmac", 0.6]
		Track.SNOW:
			match k:
				0, 9:
					return [&"verge", 0.95]
				2, 7:
					return [&"gravel_rut", 0.6 if (k == 2) == (side == 0) else 0.05]
				3, 6:
					return [&"gravel_rut", 0.15 if (k == 3) == (side == 0) else 0.55]
				4, 5:
					return [&"gravel", 0.95]
				_:
					return [&"gravel", 0.45]
		_:
			match k:
				0, 9:
					return [&"gravel", 0.95 if (k == 0) == (side == 0) else 0.7]
				2, 7:
					return [&"gravel_rut", 0.75 if (k == 2) == (side == 0) else 0.25]
				3, 6:
					return [&"gravel_rut", 0.3 if (k == 3) == (side == 0) else 0.8]
				4, 5:
					return [&"gravel", 0.85 if (k == 4) == (side == 1) else 0.65]
				_:
					return [&"gravel", 0.5]


func _road_point(i: int, d: float, lift := LIFT) -> Vector3:
	var p := track.pos[i] + track.right[i] * d
	p.y = track.ground.height_at(p.x, p.z) + lift
	return p


## A point between samples i and i + 1 (f = 0..1), d metres right of the centre.
func _between(i: int, f: float, d: float, lift: float) -> Vector3:
	var j := (i + 1) % track.count
	var p := track.pos[i].lerp(track.pos[j], f) + track.right[i].lerp(track.right[j], f).normalized() * d
	p.y = track.ground.height_at(p.x, p.z) + lift
	return p


## Lateral road offset and length in samples of a flat painted rectangle, cut so it follows the ground.
func _paint(s0: float, s1: float, d0: float, d1: float, row: StringName, shade: float, lift: float) -> void:
	var cuts := maxi(1, ceili((s1 - s0) / 1.0))
	var across := maxi(1, ceili((d1 - d0) / 1.6))
	for a in cuts:
		for b in across:
			var p: Array[Vector3] = []
			for corner in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var s := fposmod(lerpf(s0, s1, float(a + corner[0]) / cuts), track.length) / track.step
				var i := int(s) % track.count
				p.append(_between(i, s - floorf(s), lerpf(d0, d1, float(b + corner[1]) / across), lift))
			var soup := _soup(p[0].x, p[0].z)
			var uv := _uv(row, shade)
			soup.tri(p[0], p[1], p[2], uv, uv, uv)
			soup.tri(p[0], p[2], p[3], uv, uv, uv)


## A small irregular four-sided spot painted on the road.
func _blot(s: float, d: float, radius: float, row: StringName, shade: float) -> void:
	var u := fposmod(s, track.length) / track.step
	var i := int(u) % track.count
	var centre := _between(i, u - floorf(u), d, LIFT + 0.007)
	var turn := _rng.randf() * TAU
	var p: Array[Vector3] = []
	for k in 4:
		var a := turn + k * PI * 0.5
		var r := radius * _rng.randf_range(0.5, 1.4) * (1.5 if k % 2 == 0 else 0.8)
		p.append(centre + Vector3(cos(a) * r, 0.0, -sin(a) * r))
	var soup := _soup(centre.x, centre.z)
	var uv := _uv(row, shade)
	soup.tri(p[0], p[1], p[2], uv, uv, uv)
	soup.tri(p[0], p[2], p[3], uv, uv, uv)


## True close to a change of surface, where the two get mixed.
func _changing(i: int) -> bool:
	var here := track.surface[i]
	for k in range(-4, 5):
		if track.surface[posmod(i + k, track.count)] != here:
			return true
	return false


## The change of surface next to sample i: [sample it happens at, surface before, surface after].
func _change_near(i: int) -> Array:
	for k in range(-4, 6):
		var j := posmod(i + k, track.count)
		var before: int = track.surface[posmod(j - 1, track.count)]
		if before != track.surface[j]:
			return [i + k, before, track.surface[j]]
	return [i, track.surface[i], track.surface[i]]


## A change of surface, cut small: a ragged edge, then grit thinning out over the tarmac.
func _spill(i: int, here: PackedFloat32Array, next: PackedFloat32Array) -> void:
	const ALONG := 6
	var change := _change_near(i)
	var into_loose: bool = change[1] == Track.TARMAC
	for k in 10:
		var across := maxi(1, ceili((here[k + 1] - here[k]) / 0.6))
		for a in ALONG:
			for b in across:
				var p: Array[Vector3] = []
				var at: Array[Vector2] = []
				for corner in [[0, 0], [0, 1], [1, 1], [1, 0]]:
					var f := float(a + corner[0]) / ALONG
					var t := float(b + corner[1]) / across
					var d := lerpf(lerpf(here[k], here[k + 1], t), lerpf(next[k], next[k + 1], t), f)
					p.append(_between(i, f, d, LIFT))
					at.append(Vector2((i + f) * track.step, d))
				var soup := _soup(track.pos[i].x, track.pos[i].z)
				for half in 2:
					var c: Array[int] = [0, 1 if half == 0 else 2, 2 if half == 0 else 3]
					var mid := (at[c[0]] + at[c[1]] + at[c[2]]) / 3.0
					# Metres onto the tarmac side of the change, wavy across the road.
					var out: float = (mid.x - change[0] * track.step) * (-1.0 if into_loose else 1.0)
					out += _patch.get_noise_2d(mid.y * 3.5, change[0] * 11.0) * 2.6
					var look: Array
					if out < 0.0:
						look = [&"gravel", 0.55]
					elif out < 0.7:
						look = [&"gravel", 0.2]
					elif out < 1.9 and _rng.randf() < 0.75 - out * 0.3:
						look = [&"gravel_rut", 0.5]
					else:
						look = [&"tarmac", 0.55 if out < 2.6 else 0.6]
					if out > 1.9 and (k == 1 or k == 8):
						look = [&"line_white", 0.75]
					var u := _uv(look[0], look[1])
					soup.tri(p[c[0]], p[c[1]], p[c[2]], u, u, u)


func build_road() -> void:
	var n := track.count
	for i in n:
		var j := (i + 1) % n
		var surface: int = track.surface[i]
		var loose := surface != Track.TARMAC
		var here := _cuts(i, loose)
		var next := _cuts(j, loose)
		var soup := _soup(track.pos[i].x, track.pos[i].z)
		var s := i * track.step
		if _changing(i):
			_spill(i, here, next)
		for k in (0 if _changing(i) else 10):
			var a := _road_point(i, here[k])
			var b := _road_point(i, here[k + 1])
			var c := _road_point(j, next[k + 1])
			var d := _road_point(j, next[k])
			var strength := 0.62 if loose else 0.3
			var patch0 := _patch.get_noise_2d(s * 0.9, here[k] * 3.0) * strength
			var patch1 := _patch.get_noise_2d((s + track.step) * 0.9, next[k] * 3.0) * strength
			for half in 2:
				var left := _strip(surface, k, 0)
				var right := _strip(surface, k, 1)
				if left[0] != right[0]:
					right = left
				var painted: bool = left[0] == &"line_white"
				var u0 := _uv(left[0], left[1] + (0.0 if painted else patch0))
				var u1 := _uv(right[0], right[1] + (0.0 if painted else patch0))
				var u2 := _uv(right[0], right[1] + (0.0 if painted else patch1))
				var u3 := _uv(left[0], left[1] + (0.0 if painted else patch1))
				if half == 0:
					soup.tri(a, b, c, u0, u1, u2)
				else:
					soup.tri(a, c, d, u0, u2, u3)
		for side: int in [-1, 1]:
			_verge(i, side)
		if loose:
			# Flat blotches of darker and paler grit. Fresh snow has none.
			for k in (0 if track.winter else 3):
				var at := _rng.randf_range(-track.half_width[i] + 0.3, track.half_width[i] - 0.6)
				var pale := _rng.randf() < 0.5
				_blot(s + _rng.randf() * track.step, at, _rng.randf_range(0.05, 0.13),
						&"gravel" if pale else &"gravel_rut", 1.0 if pale else 0.75)
		else:
			for k in 2:
				var at := _rng.randf_range(-track.half_width[i] + 0.6, track.half_width[i] - 0.6)
				_blot(s + _rng.randf() * track.step, at, _rng.randf_range(0.05, 0.11), &"tarmac",
						0.85 if _rng.randf() < 0.5 else 0.35)
			# Seams and the odd square repair.
			if i % 19 == 7:
				_paint(s, s + 0.09, -track.half_width[i] + 0.45, track.half_width[i] - 0.45, &"tarmac", 0.15, LIFT + 0.005)
			if _rng.randf() < 0.14:
				var at := _rng.randf_range(-track.half_width[i] + 1.0, track.half_width[i] - 2.5)
				_paint(s, s + _rng.randf_range(0.9, 2.6), at, at + _rng.randf_range(0.8, 1.6), &"tarmac",
						_rng.randf_range(0.42, 0.52), LIFT + 0.004)
		if (track.curb_left[i] == 1 or track.curb_right[i] == 1) and not track.winter:
			_curb(i)
	_start_paint()


## Strip of loose dirt between the road and the grass. In winter it is heaped into a low bank.
func _verge(i: int, side: int) -> void:
	var n := track.count
	var j := (i + 1) % n
	var curbs := track.curb_right if side > 0 else track.curb_left
	var inner := 0.0
	if curbs[i] == 1 and not track.winter:
		inner = Track.CURB_WIDTH
	var out := PackedFloat32Array([inner, inner + 0.45, 1.25, 1.9, VERGE])
	var up := PackedFloat32Array([LIFT, LIFT, LIFT, LIFT, -SINK - 0.03])
	if track.winter:
		out = PackedFloat32Array([0.0, 0.55, 1.15, 1.85, VERGE])
		up = PackedFloat32Array([LIFT, 0.05, 0.27, 0.17, -SINK - 0.03])
	var coast := look == &"coast"
	for k in 4:
		var p: Array[Vector3] = []
		var sample: Array[int] = [i, i, j, j]
		var col: Array[int] = [k, k + 1, k + 1, k]
		var uv: Array[Vector2] = []
		# The coast's grass starts along one wavy line, not in square bites.
		var meadow := k == 3 or (k == 2 and (coast or _rng.randf() < 0.45))
		var dirt: StringName = &"gravel" if track.surface[i] != Track.TARMAC and k == 0 else &"verge"
		for v in 4:
			var d := (track.half_width[sample[v]] + out[col[v]]) * side
			var rough := up[col[v]]
			if track.winter and col[v] == 2:
				rough += _patch.get_noise_2d(sample[v] * 7.0, side * 40.0) * 0.12
			if coast and not track.winter and col[v] == 2:
				d += _patch.get_noise_2d(sample[v] * 9.0, side * 31.0) * 0.9 * side
			p.append(_road_point(sample[v], d, rough))
			if meadow and not track.winter:
				var row := land_row(p[v].x, p[v].z, p[v].y, 1.0)
				if coast and (row == &"grass" or row == &"grass_dry"):
					uv.append(_meadow_uv(p[v], 0.0))
				else:
					uv.append(_uv(row, land_shade(p[v].x, p[v].z)))
			else:
				var shade := 0.65 + _patch.get_noise_2d(p[v].x * 3.0, p[v].z * 3.0) * 0.5
				if track.winter:
					# The coast's banks are softer: sea light on snow needs no hard stripes.
					shade = ([0.9, 0.68, 0.95, 0.85, 0.8] if coast else [0.9, 0.35, 1.0, 0.7, 0.75])[col[v]]
				uv.append(_uv(dirt, shade))
		var soup := _soup(track.pos[i].x, track.pos[i].z)
		# Rows within one triangle must match, or the palette would blend through unrelated colours.
		# The two meadow grasses are neighbouring rows, so those may blend.
		var low := _uv(&"grass", 0.0).y
		var high := _uv(&"grass_dry", 0.0).y
		var blends := coast and uv.all(func(at: Vector2) -> bool: return at.y >= low - 0.001 and at.y <= high + 0.001)
		for v: int in [1, 2, 3]:
			if not blends:
				uv[v].y = uv[0].y
		soup.tri(p[0], p[1], p[2], uv[0], uv[1], uv[2])
		soup.tri(p[0], p[2], p[3], uv[0], uv[2], uv[3])


## Red and white blocks with the same ribs the tires feel.
func _curb(i: int) -> void:
	const PIECES := 5
	for side: int in [-1, 1]:
		var curbs := track.curb_right if side > 0 else track.curb_left
		if curbs[i] == 0:
			continue
		var soup := _soup(track.pos[i].x, track.pos[i].z)
		for k in PIECES:
			var s0 := (i + float(k) / PIECES) * track.step
			var s1 := (i + float(k + 1) / PIECES) * track.step
			var row: StringName = &"curb_red" if int(floorf((s0 + s1) * 0.5 / 1.6)) % 2 == 0 else &"line_white"
			var f0 := float(k) / PIECES
			var f1 := float(k + 1) / PIECES
			var w0 := lerpf(track.half_width[i], track.half_width[(i + 1) % track.count], f0)
			var w1 := lerpf(track.half_width[i], track.half_width[(i + 1) % track.count], f1)
			var h0 := LIFT + 0.006 + TrackGround.RIB_HEIGHT * absf(fposmod(s0 / TrackGround.RIB_LENGTH, 1.0) * 2.0 - 1.0)
			var h1 := LIFT + 0.006 + TrackGround.RIB_HEIGHT * absf(fposmod(s1 / TrackGround.RIB_LENGTH, 1.0) * 2.0 - 1.0)
			var a := _between(i, f0, w0 * side, h0)
			var b := _between(i, f0, (w0 + Track.CURB_WIDTH) * side, h0)
			var c := _between(i, f1, (w1 + Track.CURB_WIDTH) * side, h1)
			var d := _between(i, f1, w1 * side, h1)
			var u := _uv(row, 0.75)
			soup.tri(a, b, c, u, u, u)
			soup.tri(a, c, d, u, u, u)
			var low := _uv(row, 0.3)
			var e := b - Vector3(0.0, h0 - LIFT, 0.0) + track.right[i] * 0.05 * side
			var g := c - Vector3(0.0, h1 - LIFT, 0.0) + track.right[i] * 0.05 * side
			soup.tri(b, e, g, low, low, low)
			soup.tri(b, g, c, low, low, low)


func _start_paint() -> void:
	var w := track.half_width[0]
	var squares := int(w * 2.0 / 0.6)
	var size := w * 2.0 / squares
	for row in 2:
		for k in squares:
			var light := (row + k) % 2 == 0
			_paint(row * 0.6, row * 0.6 + 0.6, -w + k * size, -w + (k + 1) * size,
					&"line_white" if light else &"black", 0.8 if light else 0.5, LIFT + 0.006)
	for slot in Track.GRID_SLOTS:
		var at := track.locate(track.grid_pose(slot).origin)
		var front := at.x + 2.3
		var d := at.y
		var paint: StringName = &"banner_red" if track.winter else &"line_white"
		_paint(front, front + 0.14, d - 1.15, d + 1.15, paint, 0.8, LIFT + 0.006)
		for side: float in [-1.15, 1.03]:
			_paint(front - 0.9, front, d + side, d + side + 0.12, paint, 0.8, LIFT + 0.006)


# --- Sea ----------------------------------------------------------------------------------------------

## Opaque low-poly water from the shore to the horizon, with a ragged line of foam where it meets land.
func build_sea(parent: Node3D, material: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 611
	var mb := MeshBuilder.new()
	# Rows along z, finer where the track is; columns by distance from the shore.
	var rows := PackedFloat32Array([-1500.0, -950.0, -620.0, -420.0])
	var z := -300.0
	while z <= 300.0:
		rows.append(z)
		z += 12.0
	rows.append_array(PackedFloat32Array([420.0, 620.0, 950.0, 1500.0]))
	var cols := PackedFloat32Array([-7.0, 0.0, 7.0, 15.0, 25.0, 37.0, 50.0, 62.0, 76.0, 94.0, 122.0, 162.0, 225.0,
			330.0, 520.0, 850.0, 1500.0])
	var grid: Array[PackedVector3Array] = []
	for r in rows.size():
		var line := PackedVector3Array()
		var shore := shore_x(clampf(rows[r], -HALF, HALF))
		for k in cols.size():
			var loose := 0.0 if k < 2 or cols[k] > 300.0 else (cols[k] - cols[k - 1]) * 0.3
			line.append(Vector3(shore + cols[k] + rng.randf_range(-loose, loose), sea,
					rows[r] + rng.randf_range(-loose, loose) * 0.6))
		grid.append(line)
	for r in rows.size() - 1:
		for k in cols.size() - 1:
			var a := grid[r][k]
			var b := grid[r][k + 1]
			var c := grid[r + 1][k + 1]
			var d := grid[r + 1][k]
			for half: Array in [[a, d, c], [a, c, b]]:
				var mid: float = (half[0].x + half[1].x + half[2].x) / 3.0 - shore_x(clampf(half[0].z, -HALF, HALF))
				var row: StringName = &"sea_shallow" if mid < 17.0 else (&"sea_mid" if mid < 66.0 else &"sea_deep")
				var shade := 0.55 + rng.randf_range(-0.14, 0.14)
				# Long pale streaks of wind on the water.
				if mid > 30.0 and rng.randf() < 0.05:
					shade = 1.0
				mb.paint(row, shade).tri(half[0], half[1], half[2])
	# Foam: follow the line where the land goes under.
	var last_in := Vector3.ZERO
	var last_out := Vector3.ZERO
	var at := -252.0
	var first := true
	while at <= 252.0:
		var x := shore_x(at) - 24.0
		while x < shore_x(at) + 14.0 and track.ground.height_at(x, at) > sea + 0.02:
			x += 0.5
		var wide := rng.randf_range(0.7, 2.0)
		var inner := Vector3(x - 0.5, sea + 0.09, at)
		var outer := Vector3(x + wide, sea + 0.09, at)
		if not first and absf(inner.x - last_in.x) < 14.0:
			mb.paint(&"foam", rng.randf_range(0.55, 1.0))
			mb.tri(last_in, inner, outer)
			mb.tri(last_in, outer, last_out)
			# A second broken line a little way out.
			if rng.randf() < 0.4:
				var gap := Vector3(rng.randf_range(1.8, 3.5), -0.02, 0.0)
				mb.paint(&"foam", 0.3).tri(last_out + gap, outer + gap, outer + gap + Vector3(0.45, 0.0, 0.0))
		first = false
		last_in = inner
		last_out = outer
		at += 3.0
	var node := MeshInstance3D.new()
	node.name = "Sea"
	node.mesh = mb.commit()
	node.material_override = material
	parent.add_child(node)
	triangles += mb.triangle_count()


## Makes one MeshInstance3D per chunk under `parent`.
func commit(parent: Node3D, material: Material) -> void:
	for key: Vector2i in _soups:
		var s: Soup = _soups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		arrays[Mesh.ARRAY_NORMAL] = s.n
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		arrays[Mesh.ARRAY_COLOR] = s.c
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = "Ground_%d_%d" % [key.x, key.y]
		node.mesh = mesh
		node.material_override = material
		parent.add_child(node)
		triangles += s.v.size() / 3
	_soups.clear()
