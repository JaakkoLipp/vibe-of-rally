extends TestCase

const HP := 745.7


func _engine(car: String) -> EngineModel:
	var e := EngineModel.new()
	e.setup(load("res://data/cars/%s.tres" % car))
	return e


func test_peak_power() -> void:
	for pair in [["coupe", 160.0], ["hatch", 130.0], ["turbo", 300.0], ["wedge", 239.0], ["lionne", 246.0],
			["pleiad", 274.0], ["vierwerk", 411.0]]:
		if not ResourceLoader.exists("res://data/cars/%s.tres" % pair[0]):
			continue
		var e := _engine(pair[0])
		var best := 0.0
		for rpm in range(1000, int(e.spec.redline), 50):
			best = maxf(best, e.full_torque(rpm) * rpm * TAU / 60.0 / HP)
		near(best, pair[1], pair[1] * 0.02, pair[0] + " peak hp")


func test_closed_throttle_brakes() -> void:
	var e := _engine("coupe")
	check(e.torque(5000.0, 0.0, 0.002) < -20.0, "engine braking at 5000 rpm")


func test_idle_holds() -> void:
	var e := _engine("coupe")
	var w := 600.0 * TAU / 60.0
	for i in 2400:
		w += e.torque(w * 60.0 / TAU, 0.0, 1.0 / 480.0) / e.spec.engine_inertia / 480.0
	near(w * 60.0 / TAU, e.spec.idle_rpm, 120.0, "idle rpm")


func test_limiter_caps_revs() -> void:
	var e := _engine("coupe")
	var w := 3000.0 * TAU / 60.0
	var top := 0.0
	for i in 2400:
		w += e.torque(w * 60.0 / TAU, 1.0, 1.0 / 480.0) / e.spec.engine_inertia / 480.0
		top = maxf(top, w * 60.0 / TAU)
	check(top < e.spec.redline + 150.0, "revs stay near the limiter, got %.0f" % top)
	check(top > e.spec.redline - 50.0, "revs reach the limiter, got %.0f" % top)


func test_turbo_lag() -> void:
	var e := _engine("turbo")
	var first := e.torque(4500.0, 1.0, 0.01)
	var last := first
	var time := 0.0
	while e.boost < 0.8 and time < 5.0:
		last = e.torque(4500.0, 1.0, 0.01)
		time += 0.01
	check(last > first * 1.4, "boost adds torque: %.0f to %.0f" % [first, last])
	check(time > 0.25 and time < 1.5, "boost takes %.2f s to build" % time)


## Without boost the turbo is a plain two litre: enough to pull away, flat until the turbo wakes up.
func test_turbo_off_boost() -> void:
	var e := _engine("turbo")
	for rpm in range(1500, 4001, 500):
		e.boost = 0.0
		var t := e.torque(rpm, 1.0, 0.0)
		check(t > 110.0 and t < 190.0, "off boost at %d rpm: %.0f Nm" % [rpm, t])


func test_part_throttle_pulls_at_low_revs() -> void:
	var e := _engine("coupe")
	var low := e.torque(1500.0, 0.4, 0.0) / e.torque(1500.0, 1.0, 0.0)
	var high := e.torque(6000.0, 0.4, 0.0) / e.torque(6000.0, 1.0, 0.0)
	check(low > 0.5, "40 %% throttle at 1500 rpm gives %.0f %% torque" % (low * 100.0))
	check(high < 0.4, "40 %% throttle at 6000 rpm gives %.0f %% torque" % (high * 100.0))
