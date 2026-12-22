class_name GhostLap
extends RefCounted
## One recorded lap: where the car was and how it was turned, about 20 times a second.
##
## File, little endian: "VRGH", u16 version, f64 lap time, u32 samples, then per sample 8 x f32 (time,
## position, rotation quaternion), then the MD5 of everything before it.

const MAGIC := 0x48475256
const VERSION := 1
const HEADER := 18
const SAMPLE := 32
const DIGEST := 16
const MAX_SAMPLES := 80000
const MAX_TIME := 3600.0
## Faster than this between two samples, the car was put somewhere else (a rescue): no smoothing.
const JUMP_SPEED := 100.0

var time := 0.0

## Sample times rise from 0 to `time`.
var _t: PackedFloat32Array = []
var _pos: PackedVector3Array = []
var _rot: PackedVector4Array = []


## Null unless the arrays make a sound lap.
static func make(lap_time: float, times: PackedFloat32Array, positions: PackedVector3Array,
		rotations: PackedVector4Array) -> GhostLap:
	var n := times.size()
	if not is_finite(lap_time) or lap_time <= 0.0 or lap_time > MAX_TIME:
		return null
	if n < 2 or n > MAX_SAMPLES or positions.size() != n or rotations.size() != n:
		return null
	if times[0] != 0.0 or absf(times[n - 1] - lap_time) > 0.01:
		return null
	for i in n:
		if not is_finite(times[i]) or i > 0 and times[i] <= times[i - 1]:
			return null
		if not positions[i].is_finite() or positions[i].length() > 1e5:
			return null
		var length := rotations[i].length()
		if not is_finite(length) or absf(length - 1.0) > 0.01:
			return null
	var lap := GhostLap.new()
	lap.time = lap_time
	lap._t = times
	lap._pos = positions
	lap._rot = rotations
	return lap


## Where the ghost is t seconds into the lap. Held at the ends.
func pose_at(t: float) -> Transform3D:
	var n := _t.size()
	if n == 0:
		return Transform3D.IDENTITY
	if not t > 0.0:
		return _pose(0)
	if t >= _t[n - 1]:
		return _pose(n - 1)
	var i := 0
	var high := n - 1
	while high - i > 1:
		@warning_ignore("integer_division")
		var mid := (i + high) / 2
		if _t[mid] <= t:
			i = mid
		else:
			high = mid
	if _jumps(i):
		return _pose(i)
	var h := _t[i + 1] - _t[i]
	var u := (t - _t[i]) / h
	var u2 := u * u
	var u3 := u2 * u
	var at := _pos[i] * (2.0 * u3 - 3.0 * u2 + 1.0) + _velocity(i) * (h * (u3 - 2.0 * u2 + u)) \
			+ _pos[i + 1] * (3.0 * u2 - 2.0 * u3) + _velocity(i + 1) * (h * (u3 - u2))
	return Transform3D(Basis(_quat(i).slerp(_quat(i + 1), u)), at)


## Writes the lap, never leaving half a file where a good one was.
func save_to(path: String) -> bool:
	var n := _t.size()
	if n < 2:
		return false
	var bytes := PackedByteArray()
	bytes.resize(HEADER + n * SAMPLE)
	bytes.encode_u32(0, MAGIC)
	bytes.encode_u16(4, VERSION)
	bytes.encode_double(6, time)
	bytes.encode_u32(14, n)
	for i in n:
		var o := HEADER + i * SAMPLE
		var p := _pos[i]
		var q := _rot[i]
		var values: Array[float] = [_t[i], p.x, p.y, p.z, q.x, q.y, q.z, q.w]
		for k in values.size():
			bytes.encode_float(o + k * 4, values[k])
	bytes.append_array(_digest(bytes))
	return Records.write_atomic(path, bytes)


## Null if the file is missing, damaged or from another version.
static func load_from(path: String) -> GhostLap:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var size := file.get_length()
	if size < HEADER + DIGEST or size > HEADER + DIGEST + MAX_SAMPLES * SAMPLE:
		return null
	var bytes := file.get_buffer(size)
	if bytes.size() != size or bytes.decode_u32(0) != MAGIC or bytes.decode_u16(4) != VERSION:
		return null
	var n := bytes.decode_u32(14)
	if size != HEADER + n * SAMPLE + DIGEST:
		return null
	if _digest(bytes.slice(0, size - DIGEST)) != bytes.slice(size - DIGEST):
		return null
	var times := PackedFloat32Array()
	var positions := PackedVector3Array()
	var rotations := PackedVector4Array()
	times.resize(n)
	positions.resize(n)
	rotations.resize(n)
	for i in n:
		var o := HEADER + i * SAMPLE
		times[i] = bytes.decode_float(o)
		positions[i] = Vector3(bytes.decode_float(o + 4), bytes.decode_float(o + 8), bytes.decode_float(o + 12))
		rotations[i] = Vector4(bytes.decode_float(o + 16), bytes.decode_float(o + 20), bytes.decode_float(o + 24),
				bytes.decode_float(o + 28))
	return make(bytes.decode_double(6), times, positions, rotations)


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash_ := HashingContext.new()
	hash_.start(HashingContext.HASH_MD5)
	hash_.update(bytes)
	return hash_.finish()


func _quat(i: int) -> Quaternion:
	var q := _rot[i]
	return Quaternion(q.x, q.y, q.z, q.w).normalized()


func _pose(i: int) -> Transform3D:
	return Transform3D(Basis(_quat(i)), _pos[i])


func _jumps(i: int) -> bool:
	return _pos[i].distance_to(_pos[i + 1]) > JUMP_SPEED * (_t[i + 1] - _t[i])


## Catmull-Rom for uneven spacing; one-sided at the ends and next to a jump.
func _velocity(i: int) -> Vector3:
	var from := i - 1 if i > 0 and not _jumps(i - 1) else i
	var to := i + 1 if i < _t.size() - 1 and not _jumps(i) else i
	if from == to:
		return Vector3.ZERO
	return (_pos[to] - _pos[from]) / (_t[to] - _t[from])
