extends Figures

const PEDALS := [0.15, 0.2, 0.3, 0.4, 0.5, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 1.0]

var _open := 0


## Every pedal gets its own car in its own lane, so all stops happen at once.
func test_braking() -> void:
	var results := {}
	var labs: Array[CarLab] = []
	for c in SPRINT:
		for s in GRIP:
			for pedal in PEDALS:
				var lab := CarLab.new(self, c, s, 0.0, labs.size() * 12.0)
				labs.append(lab)
				_open += 1
				_stop(lab, pedal, results, [c, s, pedal])
	while _open > 0:
		await tree.physics_frame
	for lab in labs:
		lab.free_car()
	for c in SPRINT:
		for s in GRIP:
			var best := 0.0
			var pedal_best := 0.0
			for pedal in PEDALS:
				if results[[c, s, pedal]] > best:
					best = results[[c, s, pedal]]
					pedal_best = pedal
			var full: float = results[[c, s, 1.0]]
			note("%s on %s: %.2f g at pedal %.2f, locked %.2f g" % [c, s, best, pedal_best, full])
			near(best, GRIP[s], GRIP[s] * 0.12, "%s braking on %s" % [c, s])
			if s == "tarmac":
				check(full < best * 0.95, "%s: locked wheels must stop longer on tarmac" % c)
				check(pedal_best < 0.95, "%s: brakes can lock the wheels" % c)


func _stop(lab: CarLab, pedal: float, results: Dictionary, key: Array) -> void:
	results[key] = await lab.brake_g(pedal)
	_open -= 1
