extends TestCase

const DIR := "user://test_ghost"
const PATH := DIR + "/a.ghost"
const TICK := 1.0 / 120.0
const RADIUS := 60.0
const SPEED := 35.0


## A car going round a circle, already at speed at time 0.
func _truth(t: float) -> Transform3D:
	var a := t * SPEED / RADIUS
	return Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * RADIUS, 1.0 + 0.5 * sin(a * 2.0), -sin(a) * RADIUS))


func _record(seconds: float, truth: Callable = _truth) -> GhostLap:
	var car := Car.new()
	car.spec = load("res://data/cars/coupe.tres")
	# Switched off, so it stays where it is put.
	car.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(car)
	var recorder := GhostRecorder.new()
	recorder.start()
	for i in int(round(seconds / TICK)) + 1:
		car.global_transform = truth.call(i * TICK)
		recorder.sample(car, TICK)
	car.free()
	return recorder.finish(seconds)


func _worst(lap: GhostLap, until: float) -> Vector2:
	var worst := Vector2.ZERO
	var t := 0.0
	while t < until:
		var got := lap.pose_at(t)
		var want := _truth(t)
		worst.x = maxf(worst.x, got.origin.distance_to(want.origin))
		worst.y = maxf(worst.y, got.basis.get_rotation_quaternion().angle_to(want.basis.get_rotation_quaternion()))
		t += 0.0071
	return worst


func test_follows_a_moving_car() -> void:
	var lap := _record(10.0)
	check(lap != null, "a lap")
	near(lap.time, 10.0, 1e-6, "time")
	var worst := _worst(lap, 10.0)
	note("worst error %.3f m, %.4f rad" % [worst.x, worst.y])
	check(worst.x < 0.05, "position off by %.3f m" % worst.x)
	check(worst.y < 0.01, "rotation off by %.4f rad" % worst.y)
	# Smooth: a rendered frame at 120 Hz never moves much more or less than the car did.
	var last := lap.pose_at(0.0).origin
	for i in range(1, 1199):
		var now := lap.pose_at(i * TICK).origin
		var step := now.distance_to(last) / TICK
		if absf(step - SPEED) > 4.0:
			check(false, "jerk at %.3f s: %.1f m/s" % [i * TICK, step])
			break
		last = now
	check(lap.pose_at(-3.0).is_equal_approx(lap.pose_at(0.0)), "held before the start")
	check(lap.pose_at(NAN).is_equal_approx(lap.pose_at(0.0)), "nan is the start")
	check(lap.pose_at(99.0).is_equal_approx(lap.pose_at(10.0)), "held after the end")
	check(lap.pose_at(10.0).origin.distance_to(_truth(10.0).origin) < 0.01, "ends where the car did")


func test_end_between_samples() -> void:
	for end: float in [5.0 + TICK, 5.025, 5.0 + 5 * TICK]:
		var lap := _record(end)
		check(lap != null, "a lap")
		check(_worst(lap, lap.time).x < 0.15, "no kink at the end of %.3f: %.3f" % [end, _worst(lap, lap.time).x])


func test_rescue_does_not_swing() -> void:
	var lap := _record(4.0, func(t: float) -> Transform3D:
		return Transform3D(Basis(), Vector3(t * 30.0 - (40.0 if t > 2.0 else 0.0), 0.0, 0.0)))
	for i in 400:
		var t := i * 0.01
		var x := lap.pose_at(t).origin.x
		var before := t * 30.0
		var after := t * 30.0 - 40.0
		if minf(absf(x - before), absf(x - after)) > 1.6:
			check(false, "between the two places at %.2f: %.1f" % [t, x])
			return
	check(true, "no swing")


func test_nothing_to_keep() -> void:
	var recorder := GhostRecorder.new()
	check(recorder.finish(50.0) == null, "never started")
	recorder.start()
	check(recorder.finish(50.0) == null, "no samples")
	check(_record(0.0) == null, "no length")


func test_save_and_load() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var lap := _record(120.0)
	check(lap.save_to(PATH), "saved")
	var size := FileAccess.get_file_as_bytes(PATH).size()
	note("2 minute lap: %d bytes" % size)
	check(size < 100000, "too big: %d" % size)
	var back := GhostLap.load_from(PATH)
	check(back != null, "loads")
	near(back.time, 120.0, 1e-9, "time")
	for t: float in [0.0, 1.234, 60.0, 119.99, 200.0]:
		check(back.pose_at(t).is_equal_approx(lap.pose_at(t)), "same pose at %.2f" % t)
	check(lap.save_to(PATH), "saves over itself")
	check(not FileAccess.file_exists(PATH + ".tmp"), "no temporary file left")


func _load_bytes(bytes: PackedByteArray) -> GhostLap:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return GhostLap.load_from(PATH)


func _sealed(body: PackedByteArray) -> PackedByteArray:
	var out := body.duplicate()
	var hash_ := HashingContext.new()
	hash_.start(HashingContext.HASH_MD5)
	hash_.update(body)
	out.append_array(hash_.finish())
	return out


func test_bad_files() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	check(GhostLap.load_from(DIR + "/none") == null, "missing")
	_record(3.0).save_to(PATH)
	var good := FileAccess.get_file_as_bytes(PATH)
	check(_load_bytes(good) != null, "the good one loads")
	check(_load_bytes(PackedByteArray()) == null, "empty")
	check(_load_bytes(good.slice(0, 10)) == null, "a stub")
	check(_load_bytes(good.slice(0, good.size() / 2)) == null, "half")
	check(_load_bytes(good.slice(0, good.size() - 1)) == null, "one byte short")
	check(_load_bytes(good + PackedByteArray([0])) == null, "one byte long")
	var flipped := good.duplicate()
	flipped[100] = flipped[100] ^ 1
	check(_load_bytes(flipped) == null, "a flipped bit")
	# Right checksum, wrong contents.
	var body := good.slice(0, good.size() - 16)
	for change: Callable in [
			func(b: PackedByteArray) -> void: b.encode_u16(4, 2),
			func(b: PackedByteArray) -> void: b.encode_u32(14, 4000000000),
			func(b: PackedByteArray) -> void: b.encode_double(6, NAN),
			func(b: PackedByteArray) -> void: b.encode_double(6, 500.0),
			func(b: PackedByteArray) -> void: b.encode_float(18 + 32 * 3 + 4, NAN),
			func(b: PackedByteArray) -> void: b.encode_float(18 + 32 * 3, 0.0),
			func(b: PackedByteArray) -> void: b.encode_float(18 + 32 * 3 + 16, 5.0)]:
		var bytes := body.duplicate()
		change.call(bytes)
		check(_load_bytes(_sealed(bytes)) == null, "a sealed lie is refused")


func test_pose_at_allocates_nothing() -> void:
	var lap := _record(30.0)
	var sum := 0.0
	var before := Performance.get_monitor(Performance.MEMORY_STATIC)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 3000:
		sum += lap.pose_at(i * 0.01).origin.x
	check(is_finite(sum), "ran")
	check(Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "no objects")
	check(Performance.get_monitor(Performance.MEMORY_STATIC) - before < 4096, "no memory kept")


func test_ghost_car() -> void:
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var ghost := GhostCar.new()
	tree.root.add_child(ghost)
	ghost.setup(load("res://data/cars/coupe.tres"))
	check(not ghost.visible, "nothing to show yet")
	check(ghost.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "not interpolated")
	check(ghost.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
	# Drives away from the camera along -z at 10 m/s.
	var lap := _record(5.0, func(t: float) -> Transform3D:
		return Transform3D(Basis(), Vector3(0.0, 0.0, -t * 10.0)))
	camera.global_position = Vector3.ZERO
	ghost.play(lap)
	var shown := func(away: float) -> bool:
		ghost.move_to(away / 10.0)
		return ghost.visible
	check(not shown.call(0.0), "hidden on top of the camera")
	check(not shown.call(6.9), "hidden near")
	check(not shown.call(7.6), "stays hidden just beyond the limit")
	check(shown.call(9.0), "shown away")
	check(shown.call(7.6), "stays shown coming back")
	check(not shown.call(6.9), "hidden again")
	check(shown.call(30.0), "shown far")
	near(ghost.global_position.z, -30.0, 0.05, "placed")
	ghost.stop()
	check(not ghost.visible, "stopped")
	ghost.move_to(3.0)
	check(not ghost.visible, "stays stopped")
	ghost.play(null)
	check(not ghost.visible, "no lap, no ghost")
	ghost.queue_free()
	camera.queue_free()
	await ticks(2)
