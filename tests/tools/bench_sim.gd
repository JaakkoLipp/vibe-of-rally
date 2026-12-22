extends SceneTree
## Cost of the driving model. godot --headless --xr-mode off -s res://tests/tools/bench_sim.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cars: Array[Car] = []
	for i in 6:
		var car := Car.new()
		car.spec = load("res://data/cars/coupe.tres")
		root.add_child(car)
		car.reset_to(Transform3D(Basis.IDENTITY, Vector3(i * 4.0, 0.0, 0.0)))
		car.set_physics_process(false)
		car.input.auto_clutch = true
		car.input.gear_request = 2
		car.input.throttle = 0.7
		car.input.steer_held = true
		car.input.steer_target = 0.6
		car.linear_velocity = Vector3(0.0, 0.0, -18.0)
		cars.append(car)
	await physics_frame
	var times: PackedFloat32Array = []
	for t in 600:
		var start := Time.get_ticks_usec()
		for car in cars:
			car._physics_process(1.0 / 120.0)
		times.append(Time.get_ticks_usec() - start)
		await physics_frame
	times.sort()
	print("6 cars, 4 sub-steps: median %.3f ms, 95th percentile %.3f ms per 120 Hz tick" % [
			times[300] * 0.001, times[570] * 0.001])
	quit()
