extends Figures


func test_braking() -> void:
	for c in SPRINT:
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
