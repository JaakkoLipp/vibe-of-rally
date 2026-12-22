class_name RacingLine
extends RefCounted
## The line a good driver takes and how fast. Several candidate lines (gentlest bends, shortest way, blends)
## are timed with a grip, power and brake model, and the quickest is then nudged corner by corner.

const MARGIN := 1.1
const CURB_USE := 0.35
const G := 9.81
const AIR := 1.2
## Friction a driver can count on, by surface id.
const GRIP := {&"tarmac": 1.0, &"curb": 1.0, &"gravel": 0.6, &"snow": 0.3}
## Share of the grip used under braking, to leave the pedal some room.
const BRAKE_USE := 0.92
## Weight on the driven wheels while accelerating, by CarSpec.Drive.
const DRIVEN_SHARE: Array[float] = [0.55, 0.5, 1.0]
## Cost of a kink in the line, in seconds per square metre of second difference.
const KINK_COST := 0.15

var offset: PackedFloat32Array
var speed: PackedFloat32Array
var curvature: PackedFloat32Array
## Speed each point's bend allows on its own, without looking ahead, and the grip counted on there.
var corner: PackedFloat32Array
var grip: PackedFloat32Array
## Predicted time for a flying lap, seconds.
var lap_time := 0.0

var _step := 2.0
var _length := 0.0

# Fixed per track and car, so that timing a line is cheap.
var _low: PackedFloat32Array
var _high: PackedFloat32Array
var _grade: PackedFloat32Array
var _hump: PackedFloat32Array
var _hold: PackedFloat32Array
var _bank: PackedFloat32Array
var _roll: PackedFloat32Array
var _plough: PackedFloat32Array
var _push: PackedFloat32Array
var _span: PackedFloat32Array
var _bend_at: PackedFloat32Array
var _px: PackedFloat32Array
var _pz: PackedFloat32Array
var _top := 0.0
var _drag := 0.0
var _driven := 0.55


static func build(track: Track, spec: CarSpec) -> RacingLine:
	var line := RacingLine.new()
	line._step = track.step
	line._length = track.length
	line._prepare(track, spec)
	line._choose(track)
	line._polish(track)
	line._score(track)
	return line


func offset_at(s: float) -> float:
	return _at(offset, s)


func speed_at(s: float) -> float:
	return _at(speed, s)


func curvature_at(s: float) -> float:
	return _at(curvature, s)


func _at(values: PackedFloat32Array, s: float) -> float:
	var u := fposmod(s, _length) / _step
	var i := int(u) % values.size()
	return lerpf(values[i], values[(i + 1) % values.size()], u - floorf(u))


## Times every candidate and blend, keeps the best.
func _choose(t: Track) -> void:
	var n := t.count
	var centre := PackedFloat32Array()
	centre.resize(n)
	_relax(t)
	var candidates: Array[PackedFloat32Array] = [offset.duplicate(), _minimise(t, 0.0), _minimise(t, 0.004), centre]
	var best := INF
	var best_line := centre
	for c in candidates:
		offset = c
		var time := _score(t)
		if time < best:
			best = time
			best_line = c
	for c in candidates:
		for f: float in [0.33, 0.66]:
			var mix := best_line.duplicate()
			for i in n:
				mix[i] = lerpf(mix[i], c[i], f)
			offset = mix
			var time := _score(t)
			if time < best:
				best = time
				best_line = mix
	offset = best_line


## Smooth bumps tried all round the lap, kept where the predicted time drops.
func _polish(t: Track) -> void:
	var n := t.count
	var best := _score(t)
	for pass_: Vector2 in [Vector2(18, 0.6)]:
		var reach := int(pass_.x)
		for centre in range(0, n, reach):
			for sign_: float in [1.0, -1.0]:
				var before := offset.duplicate()
				for k in range(-reach + 1, reach):
					var i := posmod(centre + k, n)
					var w := 0.5 + 0.5 * cos(PI * k / reach)
					offset[i] = clampf(offset[i] + sign_ * pass_.y * w, _low[i], _high[i])
				var time := _score(t)
				if time < best - 0.002:
					best = time
					break
				offset = before


## Least squared bending, plus `pull` times the length (both as second and first differences), coarse to fine.
func _minimise(t: Track, pull: float) -> PackedFloat32Array:
	var n := t.count
	var out := PackedFloat32Array()
	out.resize(n)
	for level: Vector2i in [Vector2i(12, 80), Vector2i(6, 60), Vector2i(3, 40), Vector2i(1, 20)]:
		var ids: PackedInt32Array = []
		for i in range(0, n - level.x / 2, level.x):
			ids.append(i)
		var m := ids.size()
		var x: PackedFloat32Array = []
		var z: PackedFloat32Array = []
		for i in ids:
			x.append(_px[i] + t.right[i].x * out[i])
			z.append(_pz[i] + t.right[i].z * out[i])
		var lambda := pull * (level.x * t.step) ** 2
		for sweep in level.y:
			for k in m:
				var i := ids[k]
				var a := (k + m - 2) % m
				var b := (k + m - 1) % m
				var c := (k + 1) % m
				var d := (k + 2) % m
				var gx := x[a] - 4.0 * x[b] + 6.0 * x[k] - 4.0 * x[c] + x[d] - lambda * (x[b] - 2.0 * x[k] + x[c])
				var gz := z[a] - 4.0 * z[b] + 6.0 * z[k] - 4.0 * z[c] + z[d] - lambda * (z[b] - 2.0 * z[k] + z[c])
				var r := t.right[i]
				# Over-relaxed: the plain step crawls.
				var o := clampf(out[i] - 1.5 * (gx * r.x + gz * r.z) / (6.0 + 2.0 * lambda), _low[i], _high[i])
				out[i] = o
				x[k] = _px[i] + r.x * o
				z[k] = _pz[i] + r.z * o
		_fill(out, ids, n)
	return out


## Fills the points between for the next, finer level.
func _fill(values: PackedFloat32Array, ids: PackedInt32Array, n: int) -> void:
	var m := ids.size()
	for k in m:
		var i := ids[k]
		var gap := posmod(ids[(k + 1) % m] - i, n)
		for j in range(1, gap):
			var at := (i + j) % n
			values[at] = clampf(lerpf(values[i], values[ids[(k + 1) % m]], float(j) / gap), _low[at], _high[at])


## Coarse to fine: each point moves sideways until its bend is the mean of its neighbours' bends.
func _relax(t: Track) -> void:
	var n := t.count
	offset = PackedFloat32Array()
	offset.resize(n)
	var px := _px
	var pz := _pz
	for level: Vector2i in [Vector2i(12, 150), Vector2i(6, 120), Vector2i(3, 100), Vector2i(1, 60)]:
		var ids: PackedInt32Array = []
		for i in range(0, n - level.x / 2, level.x):
			ids.append(i)
		var m := ids.size()
		var x: PackedFloat32Array = []
		var z: PackedFloat32Array = []
		for i in ids:
			x.append(px[i] + t.right[i].x * offset[i])
			z.append(pz[i] + t.right[i].z * offset[i])
		for sweep in level.y:
			for k in m:
				var i := ids[k]
				var a := (k + m - 1) % m
				var c := (k + 1) % m
				var aa := (k + m - 2) % m
				var cc := (k + 2) % m
				var ax := x[a]
				var az := z[a]
				var ex := x[c] - ax
				var ez := z[c] - az
				var r := t.right[i]
				var across := r.x * ez - r.z * ex
				if absf(across) < 0.001:
					continue
				var before := sqrt((x[k] - ax) ** 2 + (z[k] - az) ** 2)
				var after := sqrt((x[c] - x[k]) ** 2 + (z[c] - z[k]) ** 2)
				# The bend here should be the mean of the bends on both sides (after R. Coulom's K1999).
				var bend_a := _bend(x[aa], z[aa], ax, az, x[k], z[k])
				var bend_c := _bend(x[k], z[k], x[c], z[c], x[cc], z[cc])
				var bend := (bend_a * after + bend_c * before) / (before + after)
				var chord := ((ax - px[i]) * ez - (az - pz[i]) * ex) / across
				var o := clampf(chord + bend * before * after * 0.5, _low[i], _high[i])
				offset[i] = o
				x[k] = px[i] + r.x * o
				z[k] = pz[i] + r.z * o
		_fill(offset, ids, n)


## Signed curvature of the circle through three points, left positive.
static func _bend(ax: float, az: float, bx: float, bz: float, cx: float, cz: float) -> float:
	var ux := bx - ax
	var uz := bz - az
	var vx := cx - bx
	var vz := cz - bz
	var sides := sqrt((ux * ux + uz * uz) * (vx * vx + vz * vz) * ((ux + vx) ** 2 + (uz + vz) ** 2))
	return 2.0 * (uz * vx - ux * vz) / maxf(sides, 0.000001)


func _prepare(t: Track, spec: CarSpec) -> void:
	var n := t.count
	var engine := EngineModel.new()
	engine.setup(spec)
	_top = _top_speed(spec, engine)
	_drag = 0.5 * AIR * spec.drag_area / spec.mass
	_driven = DRIVEN_SHARE[spec.drive]
	_push.resize(int(_top * 2.0) + 4)
	for i in _push.size():
		_push[i] = _drive_force(spec, engine, i * 0.5) / spec.mass
	for i in n:
		var room := t.half_width[i] - MARGIN
		_low.append(-room - (CURB_USE if t.curb_left[i] == 1 else 0.0))
		_high.append(room + (CURB_USE if t.curb_right[i] == 1 else 0.0))
		_px.append(t.pos[i].x)
		_pz.append(t.pos[i].z)
		var surface := t.surfaces[t.surface[i]]
		grip.append(float(GRIP.get(surface.id, surface.grip * 0.9)) * spec.tire_grip)
		_roll.append(surface.rolling_resistance * G)
		_plough.append(4.0 * surface.plough / spec.mass)
		_grade.append(G * (t.pos[(i + 1) % n].y - t.pos[(i + n - 1) % n].y) / (2.0 * t.step))
		# A crest (negative) takes load off the tires, a dip adds it.
		_hump.append((t.pos[(i + 4) % n].y - 2.0 * t.pos[i].y + t.pos[(i + n - 4) % n].y) / (16.0 * t.step * t.step))
		_bank.append(tan(t.bank[i]))
	speed.resize(n)
	corner.resize(n)
	curvature.resize(n)
	_span.resize(n)
	_bend_at.resize(n)


## Speeds for the current offsets. Returns the lap time plus the cost of kinks.
func _score(t: Track) -> float:
	var n := t.count
	var x := PackedFloat32Array()
	var z := PackedFloat32Array()
	x.resize(n)
	z.resize(n)
	for i in n:
		x[i] = _px[i] + t.right[i].x * offset[i]
		z[i] = _pz[i] + t.right[i].z * offset[i]
	for i in n:
		var next := (i + 1) % n
		var ex := x[next] - x[i]
		var ez := z[next] - z[i]
		_span[i] = sqrt(ex * ex + ez * ez)
		var a := (i + n - 2) % n
		var c := (i + 2) % n
		_bend_at[i] = _bend(x[a], z[a], x[i], z[i], x[c], z[c])
	for i in n:
		curvature[i] = (_bend_at[(i + n - 1) % n] + _bend_at[i] + _bend_at[(i + 1) % n]) / 3.0
		var k := curvature[i]
		var tilt := _bank[i] * signf(k)
		var mu := grip[i]
		var hold := (mu + tilt) / (1.0 - mu * tilt)
		var need := absf(k) + maxf(0.0, -_hump[i]) * mu
		corner[i] = minf(_top, sqrt(G * hold / maxf(need, 0.0001)))
		speed[i] = corner[i]

	# A quarter lap extra, so the limits carry across the seam.
	@warning_ignore("integer_division")
	var round_ := n + n / 4
	for j in round_:
		var i := j % n
		var next := (i + 1) % n
		var v := speed[i]
		var mu := grip[i] * G
		var used := v * v * absf(curvature[i]) / mu
		var drive := minf(_push[int(v * 2.0)], mu * _driven * sqrt(maxf(0.0, 1.0 - used * used)))
		var gain := drive - _drag * v * v - _roll[i] - _plough[i] * v - _grade[i]
		var reach := sqrt(maxf(1.0, v * v + 2.0 * gain * _span[i]))
		if reach < speed[next]:
			speed[next] = reach
	for j in range(round_ - 1, -1, -1):
		var i := j % n
		var next := (i + 1) % n
		var v := speed[next]
		var mu := grip[i] * G
		var used := v * v * absf(curvature[next]) / mu
		var slow := mu * BRAKE_USE * sqrt(maxf(0.0, 1.0 - used * used)) + _drag * v * v + _roll[i] \
				+ _plough[i] * v + _grade[i]
		var reach := sqrt(maxf(1.0, v * v + 2.0 * slow * _span[i]))
		if reach < speed[i]:
			speed[i] = reach

	lap_time = 0.0
	var kinks := 0.0
	for i in n:
		lap_time += 2.0 * _span[i] / (speed[i] + speed[(i + 1) % n])
		var second := offset[(i + 1) % n] - 2.0 * offset[i] + offset[(i + n - 1) % n]
		kinks += second * second
	return lap_time + KINK_COST * kinks


## Force at the wheels in the best gear.
func _drive_force(spec: CarSpec, engine: EngineModel, v: float) -> float:
	var best := 0.0
	for gear in range(1, spec.top_gear() + 1):
		var ratio := spec.ratio(gear)
		var rpm := v / spec.wheel_radius * ratio * Car.RPM
		if rpm > spec.redline:
			continue
		if gear == 1:
			rpm = maxf(rpm, spec.launch_rpm)
		best = maxf(best, engine.full_torque(rpm) * ratio * spec.efficiency / spec.wheel_radius)
	return best


func _top_speed(spec: CarSpec, engine: EngineModel) -> float:
	var v := 20.0
	var limit := spec.redline / Car.RPM / spec.ratio(spec.top_gear()) * spec.wheel_radius
	while v < limit and _drive_force(spec, engine, v) > 0.5 * AIR * spec.drag_area * v * v + 0.013 * spec.mass * G:
		v += 0.5
	return minf(v, limit)
