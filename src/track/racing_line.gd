class_name RacingLine
extends RefCounted
## The line a good driver takes and how fast: offsets relaxed towards even, gentle bends inside the road,
## then speeds limited by grip, power and brakes.

const MARGIN := 1.1
const CURB_USE := 0.35
const G := 9.81
const AIR := 1.2
## Friction a driver can count on, by surface id.
const GRIP := {&"tarmac": 1.0, &"curb": 1.0, &"gravel": 0.6, &"snow": 0.3}
## Share of the grip used under braking, to leave the pedal some room.
const BRAKE_USE := 0.92
## Weight on the driven wheels of a rear drive car while accelerating.
const DRIVEN_SHARE := 0.55

var offset: PackedFloat32Array
var speed: PackedFloat32Array
var curvature: PackedFloat32Array
## Predicted time for a flying lap, seconds.
var lap_time := 0.0

var _step := 2.0
var _length := 0.0


static func build(track: Track, spec: CarSpec) -> RacingLine:
	var line := RacingLine.new()
	line._step = track.step
	line._length = track.length
	line._relax(track)
	line._time(track, spec)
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


## Coarse to fine: each point moves sideways until its bend is the mean of its neighbours' bends.
func _relax(t: Track) -> void:
	var n := t.count
	var low: PackedFloat32Array = []
	var high: PackedFloat32Array = []
	for i in n:
		var room := t.half_width[i] - MARGIN
		low.append(-room - (CURB_USE if t.curb_left[i] == 1 else 0.0))
		high.append(room + (CURB_USE if t.curb_right[i] == 1 else 0.0))
	offset.resize(n)
	var px: PackedFloat32Array = []
	var pz: PackedFloat32Array = []
	for i in n:
		px.append(t.pos[i].x)
		pz.append(t.pos[i].z)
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
				var o := clampf(chord + bend * before * after * 0.5, low[i], high[i])
				offset[i] = o
				x[k] = px[i] + r.x * o
				z[k] = pz[i] + r.z * o
		# Fill the points between for the next, finer level.
		for k in m:
			var i := ids[k]
			var next := ids[(k + 1) % m]
			var gap := posmod(next - i, n)
			for j in range(1, gap):
				var at := (i + j) % n
				offset[at] = clampf(lerpf(offset[i], offset[next], float(j) / gap), low[at], high[at])


## Signed curvature of the circle through three points, left positive.
static func _bend(ax: float, az: float, bx: float, bz: float, cx: float, cz: float) -> float:
	var ux := bx - ax
	var uz := bz - az
	var vx := cx - bx
	var vz := cz - bz
	var sides := sqrt((ux * ux + uz * uz) * (vx * vx + vz * vz) * ((ux + vx) ** 2 + (uz + vz) ** 2))
	return 2.0 * (uz * vx - ux * vz) / maxf(sides, 0.000001)


func _time(t: Track, spec: CarSpec) -> void:
	var n := t.count
	var p: PackedVector3Array = []
	for i in n:
		p.append(t.pos[i] + t.right[i] * offset[i])
	var span: PackedFloat32Array = []
	for i in n:
		var next := p[(i + 1) % n]
		span.append(Vector2(next.x - p[i].x, next.z - p[i].z).length())
	var bend: PackedFloat32Array = []
	for i in n:
		var a := p[i] - p[(i + n - 2) % n]
		var b := p[(i + 2) % n] - p[i]
		a.y = 0.0
		b.y = 0.0
		bend.append(2.0 * a.signed_angle_to(b, Vector3.UP) / (a.length() + b.length()))
	curvature.resize(n)
	for i in n:
		curvature[i] = (bend[(i + n - 1) % n] + bend[i] + bend[(i + 1) % n]) / 3.0

	var engine := EngineModel.new()
	engine.setup(spec)
	var top := _top_speed(spec, engine)
	var mu: PackedFloat32Array = []
	var grade: PackedFloat32Array = []
	speed.resize(n)
	for i in n:
		var surface := t.surfaces[t.surface[i]]
		mu.append(float(GRIP.get(surface.id, surface.grip * 0.9)) * spec.tire_grip)
		grade.append((t.pos[(i + 1) % n].y - t.pos[(i + n - 1) % n].y) / (2.0 * t.step))
		var k := curvature[i]
		var tilt := tan(t.bank[i]) * signf(k)
		# A crest (negative) takes load off the tires, a dip adds it.
		var hump := (t.pos[(i + 4) % n].y - 2.0 * t.pos[i].y + t.pos[(i + n - 4) % n].y) / (16.0 * t.step * t.step)
		var hold := (mu[i] + tilt) / (1.0 - mu[i] * tilt)
		var need := absf(k) + maxf(0.0, -hump) * mu[i]
		speed[i] = minf(top, sqrt(G * hold / maxf(need, 0.0001)))

	# Twice round, so the limits carry across the seam.
	for j in 2 * n:
		var i := j % n
		var next := (i + 1) % n
		var v := speed[i]
		var room := _spare(v, curvature[i], mu[i])
		var drive := minf(_drive_force(spec, engine, v) / spec.mass, mu[i] * G * DRIVEN_SHARE * room)
		var gain := drive - _resist(spec, t.surfaces[t.surface[i]], v) - G * grade[i]
		speed[next] = minf(speed[next], sqrt(maxf(1.0, v * v + 2.0 * gain * span[i])))
	for j in range(2 * n - 1, -1, -1):
		var i := j % n
		var next := (i + 1) % n
		var v := speed[next]
		var room := _spare(v, curvature[next], mu[i])
		var slow := mu[i] * G * BRAKE_USE * room + _resist(spec, t.surfaces[t.surface[i]], v) + G * grade[i]
		speed[i] = minf(speed[i], sqrt(maxf(1.0, v * v + 2.0 * slow * span[i])))

	lap_time = 0.0
	for i in n:
		lap_time += 2.0 * span[i] / (speed[i] + speed[(i + 1) % n])


## Share of the grip left for driving or braking while cornering at v.
func _spare(v: float, k: float, mu: float) -> float:
	var used := v * v * absf(k) / (mu * G)
	return sqrt(maxf(0.0, 1.0 - used * used))


func _resist(spec: CarSpec, surface: Surface, v: float) -> float:
	return 0.5 * AIR * spec.drag_area * v * v / spec.mass + surface.rolling_resistance * G \
			+ 4.0 * surface.plough * v / spec.mass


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
