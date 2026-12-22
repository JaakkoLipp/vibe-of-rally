extends TestCase

func _surface(id: String) -> Surface:
	return load("res://data/surfaces/%s.tres" % id)


func test_peak_sits_at_peak_slip() -> void:
	for id in ["tarmac", "gravel", "snow"]:
		var s := _surface(id)
		var best := 0.0
		var best_slip := 0.0
		for i in range(1, 400):
			var slip := i * 0.002
			var f := TireModel.force(slip, 0.0, 2500.0, s).x
			if f > best:
				best = f
				best_slip = slip
		near(best_slip, s.peak_slip_long, 0.15 * s.peak_slip_long, id + " peak slip")


func test_combined_force_stays_inside_the_friction_limit() -> void:
	var s := _surface("tarmac")
	var limit := TireModel.friction(3000.0, s) * 3000.0
	for i in 30:
		for j in 30:
			var f := TireModel.force(-1.0 + i * 0.07, -1.0 + j * 0.07, 3000.0, s)
			check(f.length() <= limit * 1.001, "combined force %.0f over limit %.0f" % [f.length(), limit])


func test_braking_takes_grip_from_cornering() -> void:
	var s := _surface("tarmac")
	var pure := TireModel.force(0.0, 0.12, 3000.0, s).y
	var mixed := TireModel.force(-0.15, 0.12, 3000.0, s).y
	check(mixed < pure * 0.75, "lateral force should drop under braking: %.0f vs %.0f" % [mixed, pure])


func test_grip_per_newton_falls_with_load() -> void:
	var s := _surface("tarmac")
	check(TireModel.friction(5000.0, s) < TireModel.friction(2000.0, s) * 0.95, "load sensitivity")


func test_surfaces_differ() -> void:
	var t := _surface("tarmac")
	var g := _surface("gravel")
	var n := _surface("snow")
	check(t.grip > g.grip and g.grip > n.grip, "grip order tarmac > gravel > snow")
	check(g.peak_slip_lat > t.peak_slip_lat * 1.4, "gravel peaks at a larger slip angle")
	# Loose surfaces keep most of their grip in a full slide.
	var slide_t := TireModel.force(1.0, 0.0, 2500.0, t).x / TireModel.force(t.peak_slip_long, 0.0, 2500.0, t).x
	var slide_g := TireModel.force(1.0, 0.0, 2500.0, g).x / TireModel.force(g.peak_slip_long, 0.0, 2500.0, g).x
	check(slide_g > slide_t + 0.05, "gravel slides more gently: %.2f vs %.2f" % [slide_g, slide_t])


func test_no_load_no_force() -> void:
	check(TireModel.force(0.5, 0.5, 0.0, _surface("tarmac")) == Vector2.ZERO, "airborne tire makes no force")
