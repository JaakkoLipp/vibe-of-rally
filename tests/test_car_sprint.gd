extends Figures


func test_sprint_to_100() -> void:
	for c in SPRINT:
		var lab := CarLab.new(self, c)
		var time: float = await lab.sprint(100.0)
		note("%s 0-100 km/h in %.2f s, gear %d" % [c, time, lab.car.gear])
		near(time, SPRINT[c], SPRINT[c] * 0.05, c + " 0-100")
		lab.free_car()
