class_name TrackGround
extends Ground
## Height grid of the whole map plus the road surfaces, cheap enough for every wheel on every tick.

const SIZE := 512.0
const HALF := 256.0
## Grid points along one side, 1 m apart. Rows run along z.
const POINTS := 513
## Flat strip beyond the road edge, so the curbs and edges are exactly on the road plane.
const SHOULDER := 1.2
const BLEND := 12.0
const RIB_HEIGHT := 0.025
const RIB_LENGTH := 0.8
const BUMPS := 64

var heights: PackedFloat32Array

var _cells: PackedInt32Array
var _px: PackedFloat32Array
var _pz: PackedFloat32Array
var _dx: PackedFloat32Array
var _dz: PackedFloat32Array
var _half: PackedFloat32Array
var _bend: PackedFloat32Array
var _road: Array[Surface] = []
var _curb_left: PackedByteArray
var _curb_right: PackedByteArray
var _curb: Surface
var _off: Surface
var _bumps: PackedFloat32Array
var _step := 2.0


func setup(t: Track) -> void:
	_step = t.step
	_half = t.half_width
	_bend = t.curvature
	_curb_left = t.curb_left
	_curb_right = t.curb_right
	_curb = t.surfaces[Track.CURB]
	_off = t.surfaces[Track.DEEP_SNOW if t.winter else Track.GRASS]
	surface = _off
	for i in t.count:
		_px.append(t.pos[i].x)
		_pz.append(t.pos[i].z)
		_dx.append(t.dir[i].x)
		_dz.append(t.dir[i].z)
		_road.append(t.surfaces[t.surface[i]])
	_make_bumps()
	_find_cells(t)
	_make_heights(t)


func _make_bumps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_bumps.resize(BUMPS * BUMPS)
	for i in _bumps.size():
		_bumps[i] = rng.randf_range(-1.0, 1.0)


## Nearest track sample for each grid point within reach of the road.
func _find_cells(t: Track) -> void:
	_cells.resize(POINTS * POINTS)
	_cells.fill(-1)
	var best: PackedFloat32Array = []
	best.resize(POINTS * POINTS)
	best.fill(INF)
	for i in t.count:
		var cx := _px[i] + HALF
		var cz := _pz[i] + HALF
		var reach := _half[i] + SHOULDER + BLEND + 1.0
		var reach2 := reach * reach
		for iz in range(maxi(0, ceili(cz - reach)), mini(POINTS - 1, floori(cz + reach)) + 1):
			var z := iz - cz
			var wide := sqrt(maxf(0.0, reach2 - z * z))
			for ix in range(maxi(0, ceili(cx - wide)), mini(POINTS - 1, floori(cx + wide)) + 1):
				var x := ix - cx
				var d := x * x + z * z
				var k := iz * POINTS + ix
				if d < best[k]:
					best[k] = d
					_cells[k] = i


## Rolling land that follows the road height nearby and rises into hills at the map border.
func _make_land(t: Track) -> PackedFloat32Array:
	const COARSE := 33
	var base: PackedFloat32Array = []
	for cz in COARSE:
		for cx in COARSE:
			var x := cx * 16.0 - HALF
			var z := cz * 16.0 - HALF
			var sum := 0.0
			var weight := 0.000002
			for i in range(0, t.count, 5):
				var ex := x - _px[i]
				var ez := z - _pz[i]
				var q := ex * ex + ez * ez + 200.0
				var w := 1.0 / (q * q)
				sum += t.pos[i].y * w
				weight += w
			base.append(sum / weight)
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.011
	var land: PackedFloat32Array = []
	land.resize(129 * 129)
	for lz in 129:
		for lx in 129:
			var x := lx * 4.0 - HALF
			var z := lz * 4.0 - HALF
			var u := minf(lx * 0.25, COARSE - 1.001)
			var v := minf(lz * 0.25, COARSE - 1.001)
			var i := int(v) * COARSE + int(u)
			var fu := u - floorf(u)
			var fv := v - floorf(v)
			var h := lerpf(lerpf(base[i], base[i + 1], fu), lerpf(base[i + COARSE], base[i + COARSE + 1], fu), fv)
			h += noise.get_noise_2d(x, z) * 2.2
			var rise := smoothstep(165.0, 250.0, maxf(absf(x), absf(z)))
			h += rise * (10.0 + 6.0 * noise.get_noise_2d(z * 1.7 + 300.0, x * 1.7))
			land[lz * 129 + lx] = h
	return land


func _make_heights(t: Track) -> void:
	var land := _make_land(t)
	var n := t.count
	var y: PackedFloat32Array = []
	var tilt: PackedFloat32Array = []
	for i in n:
		y.append(t.pos[i].y)
		tilt.append(tan(t.bank[i]))
	heights.resize(POINTS * POINTS)
	var soft: PackedInt32Array = []
	for iz in POINTS:
		var z := iz - HALF
		var v := minf(iz * 0.25, 127.999)
		var fv := v - floorf(v)
		var row := int(v) * 129
		for ix in POINTS:
			var k := iz * POINTS + ix
			var u := minf(ix * 0.25, 127.999)
			var a := row + int(u)
			var fu := u - floorf(u)
			var top := land[a] + (land[a + 1] - land[a]) * fu
			var bottom := land[a + 129] + (land[a + 130] - land[a + 129]) * fu
			var h := top + (bottom - top) * fv
			var i := _cells[k]
			if i >= 0:
				var x := ix - HALF
				# Same interpolation as locate(), so there are no steps where the nearest sample changes.
				var j := i if (x - _px[i]) * _dx[i] + (z - _pz[i]) * _dz[i] >= 0.0 else (i + n - 1) % n
				var m := (j + 1) % n
				var front := (x - _px[j]) * _dx[j] + (z - _pz[j]) * _dz[j]
				var back := (x - _px[m]) * _dx[m] + (z - _pz[m]) * _dz[m]
				var f := clampf(front / (front - back), 0.0, 1.0) if absf(front - back) > 0.0001 else 0.0
				var rx := -lerpf(_dz[j], _dz[m], f)
				var rz := lerpf(_dx[j], _dx[m], f)
				var d := ((x - lerpf(_px[j], _px[m], f)) * rx + (z - lerpf(_pz[j], _pz[m], f)) * rz) \
						/ sqrt(rx * rx + rz * rz)
				var edge := lerpf(_half[j], _half[m], f) + SHOULDER
				var plane := lerpf(y[j], y[m], f) + clampf(d, -edge, edge) * lerpf(tilt[j], tilt[m], f)
				var out := absf(d) - edge
				if out <= 0.0:
					h = plane
				else:
					h = lerpf(plane, h, smoothstep(0.0, BLEND, out))
					if out > 1.0 and ix > 0 and iz > 0 and ix < POINTS - 1 and iz < POINTS - 1:
						soft.append(k)
			heights[k] = h
	# Softens the creases where the slopes of two parts of the road meet.
	for pass_index in 3:
		for k in soft:
			heights[k] = (heights[k] * 4.0 + (heights[k - 1] + heights[k + 1] + heights[k - POINTS]
					+ heights[k + POINTS]) * 2.0 + heights[k - POINTS - 1] + heights[k - POINTS + 1]
					+ heights[k + POINTS - 1] + heights[k + POINTS + 1]) / 16.0


## Smooth ground height without bumps or curb ribs; the meshes use this.
func height_at(x: float, z: float) -> float:
	var gx := clampf(x + HALF, 0.0, SIZE - 0.001)
	var gz := clampf(z + HALF, 0.0, SIZE - 0.001)
	var ix := int(gx)
	var iz := int(gz)
	var k := iz * POINTS + ix
	var a := heights[k] + (heights[k + 1] - heights[k]) * (gx - ix)
	var b := heights[k + POINTS] + (heights[k + POINTS + 1] - heights[k + POINTS]) * (gx - ix)
	return a + (b - a) * (gz - iz)


## Nearest track sample of the grid point next to x, z; -1 far from the road.
func near_sample(x: float, z: float) -> int:
	return _cells[clampi(roundi(z + HALF), 0, POINTS - 1) * POINTS + clampi(roundi(x + HALF), 0, POINTS - 1)]


func sample(x: float, z: float, hit: GroundHit) -> void:
	var gx := clampf(x + HALF, 0.0, 511.999)
	var gz := clampf(z + HALF, 0.0, 511.999)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var k := iz * 513 + ix
	var h00 := heights[k]
	var h10 := heights[k + 1]
	var h01 := heights[k + 513]
	var h11 := heights[k + 514]
	var a := h00 + (h10 - h00) * fx
	var b := h01 + (h11 - h01) * fx
	var height := a + (b - a) * fz
	hit.normal = Vector3(h00 - h10 + (h10 - h00 - h11 + h01) * fz, 1.0, a - b).normalized()
	var under := _off
	var i := _cells[int(gz + 0.5) * 513 + int(gx + 0.5)]
	if i >= 0:
		var ex := x - _px[i]
		var ez := z - _pz[i]
		var tx := _dx[i]
		var tz := _dz[i]
		var along := ex * tx + ez * tz
		# Lateral offset to the curved centre line, not to the tangent.
		var d := ez * tx - ex * tz + 0.5 * _bend[i] * along * along
		var out := absf(d) - _half[i]
		if out <= 0.0:
			under = _road[i]
		elif out <= 0.6 and (_curb_left[i] if d < 0.0 else _curb_right[i]) == 1:
			under = _curb
			height += RIB_HEIGHT * absf(fposmod((i * _step + along) / RIB_LENGTH, 1.0) * 2.0 - 1.0)
	var rough := under.roughness
	if rough > 0.0:
		var u := x + 1024.0
		var v := z + 1024.0
		var bx := int(u)
		var bz := int(v)
		var su := u - bx
		var sv := v - bz
		var x0 := bx & 63
		var x1 := (bx + 1) & 63
		var z0 := (bz & 63) * 64
		var z1 := ((bz + 1) & 63) * 64
		var near := _bumps[z0 + x0] + (_bumps[z0 + x1] - _bumps[z0 + x0]) * su
		var far := _bumps[z1 + x0] + (_bumps[z1 + x1] - _bumps[z1 + x0]) * su
		height += rough * (near + (far - near) * sv)
	hit.height = height
	hit.surface = under
