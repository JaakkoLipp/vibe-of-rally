extends SceneTree
## Prints a 0-100 run. godot --headless --xr-mode off --fixed-fps 120 -s res://tests/tools/trace_sprint.gd -- coupe

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var case := TestCase.new()
	case.tree = self
	var args := OS.get_cmdline_user_args()
	var lab := CarLab.new(case, args[0] if args.size() > 0 else "coupe")
	var car := lab.car
	lab.sprint(100.0)
	for i in 1200:
		await physics_frame
		if i % 24 == 0:
			print("t %.2f  %5.1f km/h  gear %d  %4.0f rpm  clutch %.2f  throttle %.2f  slip %.2f  acc %.2f  boost %.2f" % [
				i / 120.0 - 0.5, car.kmh, car.gear, car.rpm, car.engagement, car.input.throttle,
				maxf(car.wheels[2].slip_norm, car.wheels[0].slip_norm), -car.acceleration.z / 9.81, car.engine.boost])
		if car.kmh > 101.0:
			break
	quit()
