extends TestCase
## Marks appear where they should, join up, never bridge a jump, stay on the ground, and cost little.


func _cars(surface: String, count := 1) -> Array[Car]:
	var out: Array[Car] = []
	var ground := Ground.new(load("res://data/surfaces/%s.tres" % surface))
	for i in count:
		var car := Car.new()
		car.spec = load("res://data/cars/coupe.tres")
		car.ground = ground
		tree.root.add_child(car)
		car.set_physics_process(false)
		car.freeze = true
		for w in car.wheels:
			w.surface = ground.surface
		out.append(car)
	return out


func _marks(cars: Array[Car]) -> TireMarks:
	var marks := TireMarks.new()
	tree.root.add_child(marks)
	marks.setup(cars, false)
	marks.set_physics_process(false)
	return marks


## Puts the wheels of a car that stands at `at` on the ground.
func _place(car: Car, at: Vector3, sliding := false) -> void:
	for w in car.wheels:
		w.grounded = true
		w.normal = Vector3.UP
		w.contact = at + Vector3(w.mount.x, 0.0, w.mount.z)
		w.slide = 5.5 if sliding else 0.0
		w.slip_norm = 2.0 if sliding else 0.3


func _drive(marks: TireMarks, car: Car, from: Vector3, metres: float, speed: float, sliding := false) -> Vector3:
	var at := from
	for i in int(metres / speed * 120.0):
		at += Vector3(0.0, 0.0, -speed / 120.0)
		_place(car, at, sliding)
		marks._physics_process(1.0 / 120.0)
	return at


func _end(marks: TireMarks, cars: Array[Car]) -> void:
	marks.free()
	for car in cars:
		car.free()


func test_who_leaves_marks() -> void:
	for surface: String in ["tarmac", "curb", "gravel", "snow", "grass", "deep_snow"]:
		for sliding: bool in [false, true]:
			var cars := _cars(surface)
			var marks := _marks(cars)
			_drive(marks, cars[0], Vector3.ZERO, 10.0, 20.0, sliding)
			var hard := surface == "tarmac" or surface == "curb"
			check((marks.laid > 0) == (sliding or not hard), "%s sliding %s laid %d" % [surface, sliding, marks.laid])
			if marks.laid > 0:
				# Four wheels, one piece per 0.35 to 0.6 m each.
				var each := 10.0 / (marks.laid / 4.0)
				check(each >= 0.35 and each <= 0.62, "%s a piece every %.2f m" % [surface, each])
				check((marks.kinds[0] == TireMarks.Kind.RUBBER) == hard, "%s colour" % surface)
			_end(marks, cars)


func test_strips_join_and_lie_on_the_ground() -> void:
	var cars := _cars("gravel")
	var marks := _marks(cars)
	_drive(marks, cars[0], Vector3.ZERO, 8.0, 25.0)
	for i in range(4, marks.laid):
		check(marks.starts[i].distance_to(marks.ends[i - 4]) < 0.001, "piece %d joins the one before" % i)
	for i in marks.laid:
		check(marks.ends[i].y > 0.0 and marks.ends[i].y < 0.04, "a little above the ground")
	_end(marks, cars)


func test_no_line_across_jumps_and_resets() -> void:
	var cars := _cars("gravel")
	var car := cars[0]
	var marks := _marks(cars)
	var at := _drive(marks, car, Vector3.ZERO, 5.0, 20.0)
	# Teleport.
	at = _drive(marks, car, at + Vector3(30.0, 0.0, 12.0), 5.0, 20.0)
	# A jump: off the ground for a while.
	for w in car.wheels:
		w.grounded = false
	marks._physics_process(1.0 / 120.0)
	_drive(marks, car, at + Vector3(0.0, 0.0, -9.0), 5.0, 20.0)
	for i in marks.laid:
		check(marks.starts[i].distance_to(marks.ends[i]) < 1.0, "piece %d is %.1f m long" % [
				i, marks.starts[i].distance_to(marks.ends[i])])
	_end(marks, cars)


func test_the_oldest_go_first() -> void:
	var cars := _cars("gravel", 6)
	var marks := _marks(cars)
	var node := marks.get_node("Marks") as MultiMeshInstance3D
	check(marks.find_children("*", "GeometryInstance3D", true, false).size() == 1, "one draw call")
	check(node.multimesh.instance_count == TireMarks.CAPACITY, "fixed buffer")
	for n in 2400:
		for c in 6:
			_place(cars[c], Vector3(c * 4.0, 0.0, -n * 30.0 / 120.0))
		marks._physics_process(1.0 / 120.0)
	check(marks.laid > TireMarks.CAPACITY, "wrapped, %d laid" % marks.laid)
	check(node.multimesh.visible_instance_count == TireMarks.CAPACITY, "all shown")
	var last := posmod(marks.laid - 1, TireMarks.CAPACITY)
	near(marks.ends[last].z, -600.0, 3.0, "the newest is in the buffer")
	note("%d pieces of %d triangles, %d triangles when full" % [TireMarks.CAPACITY, 6, TireMarks.CAPACITY * 6])
	_end(marks, cars)


func test_cost() -> void:
	var cars := _cars("gravel", 6)
	var marks := _marks(cars)
	const TICKS := 40
	# The best of thirty short stretches, so that a busy machine does not count against the marks.
	var each := INF
	for part in 30:
		var spent := 0
		for n in TICKS:
			for c in 6:
				_place(cars[c], Vector3(c * 4.0, 0.0, -(part * TICKS + n) * 30.0 / 120.0))
			var start := Time.get_ticks_usec()
			marks._physics_process(1.0 / 120.0)
			spent += Time.get_ticks_usec() - start
		each = minf(each, spent / float(TICKS) / 1000.0)
	note("6 cars at 108 km/h: %.3f ms per tick" % each)
	check(each < 0.06, "%.3f ms per tick" % each)
	_end(marks, cars)
