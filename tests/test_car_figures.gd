extends TestCase
## The figures from the brief: 0-100 km/h, braking and lateral g.

const SPRINT := {"coupe": 7.0, "hatch": 8.0, "turbo": 5.0}
const GRIP := {"tarmac": 1.0, "gravel": 0.6, "snow": 0.3}


func _cars() -> Array:
	return SPRINT.keys().filter(func(c: String) -> bool: return ResourceLoader.exists("res://data/cars/%s.tres" % c))


func test_sprint_to_100() -> void:
	for c in _cars():
		var lab := CarLab.new(self, c)
		var time: float = await lab.sprint(100.0)
		note("%s 0-100 km/h in %.2f s, gear %d" % [c, time, lab.car.gear])
		near(time, SPRINT[c], SPRINT[c] * 0.05, c + " 0-100")
		lab.free_car()


func test_braking() -> void:
	for c in _cars():
		for s in GRIP:
			var best := 0.0
			var pedal_best := 0.0
			var full := 0.0
			for pedal in [0.15, 0.2, 0.3, 0.4, 0.5, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 1.0]:
				var lab := CarLab.new(self, c, s)
				var g: float = await lab.brake_g(pedal)
				if g > best:
					best = g
					pedal_best = pedal
				if pedal == 1.0:
					full = g
				lab.free_car()
			note("%s on %s: %.2f g at pedal %.2f, locked %.2f g" % [c, s, best, pedal_best, full])
			near(best, GRIP[s], GRIP[s] * 0.12, "%s braking on %s" % [c, s])
			if s == "tarmac":
				check(full < best * 0.95, "%s: locked wheels must stop longer on tarmac" % c)
				check(pedal_best < 0.95, "%s: brakes can lock the wheels" % c)


func test_cornering() -> void:
	for c in _cars():
		for s in GRIP:
			var lab := CarLab.new(self, c, s)
			var g: float = await lab.corner_g(60.0)
			note("%s on %s: %.2f g" % [c, s, g])
			near(g, GRIP[s], GRIP[s] * 0.12, "%s cornering on %s" % [c, s])
			lab.free_car()
