class_name GhostRecorder
extends RefCounted
## Takes down one lap of a car. start() at the line, sample() every physics tick, finish() at the line again.

const INTERVAL := 0.05

var _t: PackedFloat32Array = []
var _pos: PackedVector3Array = []
var _rot: PackedVector4Array = []
var _clock := 0.0
var _next := 0.0
var _last := Transform3D.IDENTITY
var _running := false


## Throws away what was recorded and begins a new lap.
func start() -> void:
	_t.clear()
	_pos.clear()
	_rot.clear()
	_clock = 0.0
	_next = 0.0
	_running = true


## The first call after start() is time 0; every later one is dt further on.
func sample(car: Car, dt: float) -> void:
	if not _running:
		return
	if not _t.is_empty():
		_clock += dt
	_last = car.global_transform
	if _clock > GhostLap.MAX_TIME:
		# Parked, not racing: there is no lap in this.
		_running = false
		_t.clear()
		_pos.clear()
		_rot.clear()
	elif _clock >= _next - 0.001:
		_add(_clock, _last)
		_next += INTERVAL


## The lap, ending at `time` where the car was last seen. Null if there is nothing to keep.
func finish(time: float) -> GhostLap:
	if not _running:
		return null
	_running = false
	if _t.is_empty() or not is_finite(time) or time <= 0.0:
		return null
	# A sample just short of the end would make the last step jerky.
	while _t.size() > 1 and _t[-1] > time - INTERVAL * 0.5:
		_t.remove_at(_t.size() - 1)
		_pos.remove_at(_pos.size() - 1)
		_rot.remove_at(_rot.size() - 1)
	_add(time, _last)
	return GhostLap.make(time, _t.duplicate(), _pos.duplicate(), _rot.duplicate())


func _add(t: float, pose: Transform3D) -> void:
	var q := pose.basis.orthonormalized().get_rotation_quaternion()
	_t.append(t)
	_pos.append(pose.origin)
	_rot.append(Vector4(q.x, q.y, q.z, q.w))
