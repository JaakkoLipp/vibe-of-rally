extends Figures


func test_cornering() -> void:
	for c in SPRINT:
		for s in GRIP:
			var lab := CarLab.new(self, c, s)
			var g: float = await lab.corner_g(60.0)
			note("%s on %s: %.2f g" % [c, s, g])
			near(g, GRIP[s], GRIP[s] * 0.12, "%s cornering on %s" % [c, s])
			lab.free_car()
