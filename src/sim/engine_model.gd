class_name EngineModel
extends RefCounted
## Crank torque from rpm and throttle: torque curve, friction, idle control, rev limiter and turbo.

const STEP := 100.0

var spec: CarSpec
var boost := 0.0
var running := true
var cutting := false

var _table: PackedFloat32Array = []


func setup(s: CarSpec) -> void:
	spec = s
	_table.clear()
	var points := s.torque_curve
	var n := int(ceilf((s.redline + 1500.0) / STEP)) + 1
	var k := 0
	for i in n:
		var rpm := i * STEP
		while k < points.size() - 2 and rpm > points[k + 1].x:
			k += 1
		var a := points[k]
		var b := points[k + 1]
		_table.append(maxf(0.0, lerpf(a.y, b.y, clampf((rpm - a.x) / (b.x - a.x), 0.0, 1.0))))


func full_torque(rpm: float) -> float:
	var x := clampf(rpm / STEP, 0.0, _table.size() - 1.001)
	var i := int(x)
	return lerpf(_table[i], _table[i + 1], x - i)


func friction(rpm: float) -> float:
	return spec.friction_base + spec.friction_per_krpm * rpm * 0.001


## Net torque on the crank in Nm. Also moves boost and the limiter forward by dt.
func torque(rpm: float, throttle: float, dt: float) -> float:
	var drag := friction(rpm)
	if not running:
		boost = 0.0
		return -drag if rpm > 0.0 else 0.0
	if rpm > spec.redline:
		cutting = true
	elif rpm < spec.redline - 120.0:
		cutting = false
	var power := full_torque(rpm)
	if spec.off_boost < 1.0:
		var goal := throttle * smoothstep(spec.spool_rpm.x, spec.spool_rpm.y, rpm)
		var time := spec.spool_time if goal > boost else 0.2
		boost += (goal - boost) * minf(1.0, dt / time)
		# At low revs the curve holds hardly any boost, so there is hardly any to miss.
		var missing := clampf((rpm - spec.spool_rpm.x) / 2000.0 + 0.6, 0.0, 1.0)
		power *= lerpf(lerpf(1.0, spec.off_boost, missing), 1.0, boost)
	# Idle air valve: opens as revs drop below idle, up to a limit. A dumped clutch beats it.
	var idle := clampf(0.12 + (spec.idle_rpm - rpm) * 0.0012, 0.0, 0.3)
	# A small opening already fills the cylinders at low revs, so part throttle pulls harder there.
	var pull := pow(throttle, lerpf(0.4, 1.0, clampf(rpm / (spec.redline * 0.6), 0.0, 1.0)))
	var open := maxf(pull, idle)
	if cutting:
		open = 0.0
	return (power + drag) * open - drag
