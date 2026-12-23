extends TestCase
## The car meshes keep their budgets and measures, the wheels follow the simulation, and only loose ground sprays.

var KINDS: Array[StringName] = Settings.car_ids()


## Every car as it ships.
func _spec(kind: StringName) -> CarSpec:
	return load("res://data/cars/%s.tres" % kind).duplicate()


func _car(kind: StringName, surface := "gravel") -> Car:
	var car := Car.new()
	car.spec = _spec(kind)
	car.ground = Ground.new(load("res://data/surfaces/%s.tres" % surface))
	tree.root.add_child(car)
	car.reset_to(Transform3D.IDENTITY)
	return car


func _triangles(mesh: ArrayMesh) -> int:
	return (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func test_budgets_and_bounds() -> void:
	for kind in KINDS:
		var spec := _spec(kind)
		var near_mesh := CarBody.body_mesh(spec, 0, false, 0)
		var far_mesh := CarBody.body_mesh(spec, 0, false, 1)
		var own := CarBody.body_mesh(spec, 0, true, 0)
		var wheel := CarBody.wheel_mesh(spec)
		note("%s: LOD0 %d, LOD1 %d, player %d, wheel %d triangles" % [
				kind, _triangles(near_mesh), _triangles(far_mesh), _triangles(own), _triangles(wheel)])
		check(_triangles(near_mesh) >= 2000 and _triangles(near_mesh) <= 3500, "%s LOD0 budget" % kind)
		check(_triangles(far_mesh) >= 400 and _triangles(far_mesh) <= 700, "%s LOD1 budget" % kind)
		check(_triangles(own) <= 3500, "%s player budget" % kind)
		check(_triangles(wheel) < 350, "%s wheel budget" % kind)
		check(near_mesh.get_surface_count() == 1 and far_mesh.get_surface_count() == 1, "one draw call")
		var half := spec.body_size * 0.5
		for mesh: ArrayMesh in [near_mesh, far_mesh, own]:
			var box := mesh.get_aabb()
			# The mirrors stick out; the aerial stands above the roof.
			check(box.position.x >= -half.x - 0.1 and box.end.x <= half.x + 0.1, "%s width %s" % [kind, box])
			check(box.position.z >= -half.z - 0.06 and box.end.z <= half.z + 0.06, "%s length %s" % [kind, box])
			check(box.position.y >= 0.08, "%s bottom above ground %s" % [kind, box])
			check(box.end.y <= spec.body_size.y + 0.3, "%s height %s" % [kind, box])
		near(wheel.get_aabb().size.y * 0.5, spec.wheel_radius, 0.012, "wheel radius")


## No car is another one in a different file: each has a shape of its own.
func test_every_car_has_its_own_shape() -> void:
	var seen := {}
	for kind in KINDS:
		var points: PackedVector3Array = CarBody.body_mesh(_spec(kind), 0, false, 0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check(CarShapes.design(_spec(kind)).kind == kind, "%s is drawn as itself" % kind)
		seen[hash(points)] = kind
	check(seen.size() == KINDS.size(), "%d shapes for %d cars" % [seen.size(), KINDS.size()])


func test_all_liveries_build() -> void:
	for kind in KINDS:
		var car := _car(kind)
		for livery in 6:
			for player: bool in [false, true]:
				var body := CarBody.new()
				car.add_child(body)
				body.setup(car, livery, player)
				var lods := body.find_children("Body*", "MeshInstance3D", false, false)
				check(lods.size() == (1 if player else 2), "%s levels of detail" % kind)
				check(_triangles((lods[0] as MeshInstance3D).mesh) > 500, "%s livery %d has a mesh" % [kind, livery])
				body.free()
		check(CarBody.body_mesh(car.spec, 2, false, 0) == CarBody.body_mesh(car.spec, 2, false, 0), "cached")
		car.free()


func test_wheels_follow_the_simulation() -> void:
	var car := _car(&"coupe")
	car.set_physics_process(false)
	car.freeze = true
	var body := CarBody.new()
	car.add_child(body)
	body.setup(car, 0, false)
	for i in 4:
		car.wheels[i].compression = 0.05 + 0.03 * i
		car.wheels[i].steer = 0.4 if i < 2 else 0.0
		car.wheels[i].spin = 0.0
	await ticks(3)
	for i in 4:
		var w := car.wheels[i]
		var at := body.wheel_transform(i)
		near(at.origin.y, w.mount.y - (car.spec.travel - w.compression), 0.001, "wheel height")
		near(at.origin.x, w.mount.x, 0.001, "wheel x")
		var axle := at.basis.x
		near(absf(atan(-axle.z / axle.x)), w.steer, 0.001, "steering angle")
		check(axle.x * w.side > 0.0, "the outer face looks outwards")
	# A turned wheel points its nose to the left for positive steer, like the tire forces.
	check((body.wheel_transform(0).basis.x * car.wheels[0].side).z < 0.0, "steer direction")
	car.wheels[2].spin = 0.5
	await ticks(3)
	check((body.wheel_transform(2).basis * Vector3.UP).z < -0.3, "rolling forward turns the top forward")
	car.free()


func test_cabin_shape() -> void:
	for kind in KINDS:
		var spec := _spec(kind)
		var c := CarBody.cabin_shape(spec)
		var eye := spec.eye
		check(eye.y > c.sill_y + 0.15 and eye.y < c.roof_y - 0.05, "%s eye between sill and roof" % kind)
		check(c.roof_y < spec.body_size.y + 0.02, "%s glass below the roof" % kind)
		check(absf(eye.x) < c.screen_half_width_top, "%s eye inside the sides" % kind)
		check(c.screen_base_z < c.screen_top_z and c.screen_top_z < eye.z, "%s windscreen ahead" % kind)
		check(eye.z < c.pillar_z and c.pillar_z < c.rear_top_z + 0.25, "%s B pillar behind the eye" % kind)
		check(c.rear_top_z < c.rear_base_z and c.rear_base_z < spec.body_size.z * 0.5, "%s rear window" % kind)
		check(c.screen_half_width_top < c.screen_half_width_base, "%s tumblehome" % kind)
		check(c.floor_y < c.sill_y and c.dash_z > c.screen_base_z and c.dash_z < eye.z, "%s dash and floor" % kind)
		_check_view(kind, spec)


## From the eye the bonnet must not hide the road from 6 m on, and nothing of the player's mesh may face
## the eye inside the glass box.
func _check_view(kind: StringName, spec: CarSpec) -> void:
	var arrays := CarBody.body_mesh(spec, 0, true, 0).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var c := CarBody.cabin_shape(spec)
	var eye := spec.eye
	for x: float in [-0.36, 0.0, 0.3]:
		var road := Vector3(x, 0.0, eye.z - 6.0)
		var blocked := false
		for i in range(0, index.size(), 3):
			# Godot's front faces are clockwise, so only those seen from the eye count.
			var a := points[index[i]]
			var b := points[index[i + 1]]
			var d := points[index[i + 2]]
			if (d - a).cross(b - a).dot(eye - a) > 0.0 and Geometry3D.segment_intersects_triangle(eye, road, a, b, d) != null:
				blocked = true
		check(not blocked, "%s road visible at x %.2f" % [kind, x])
	var inside := 0
	for i in range(0, index.size(), 3):
		var centre := (points[index[i]] + points[index[i + 1]] + points[index[i + 2]]) / 3.0
		if absf(centre.x) < c.screen_half_width_top - 0.02 and centre.y > c.sill_y + 0.12 and centre.y < c.roof_y - 0.03 \
				and centre.z > c.screen_top_z and centre.z < c.rear_top_z:
			inside += 1
	check(inside == 0, "%s cabin is empty (%d faces)" % [kind, inside])


func test_spray_only_from_loose_ground() -> void:
	for surface: String in ["tarmac", "gravel", "grass", "snow"]:
		var car := _car(&"coupe", surface)
		car.set_physics_process(false)
		car.freeze = true
		var spray := WheelSpray.new()
		car.add_child(spray)
		spray.setup(car)
		var layers := spray.find_children("Spray*", "MultiMeshInstance3D", false, false)
		check(layers.size() == 2, "two draw calls")
		var triangles := 0
		for node: MultiMeshInstance3D in layers:
			var multi := node.multimesh
			triangles += _triangles(multi.mesh as ArrayMesh) * multi.instance_count
		check(triangles <= 4200, "%d triangles of spray per car" % triangles)
		car.local_velocity = Vector3(1.0, 0.0, -20.0)
		for w in car.wheels:
			w.grounded = true
			w.surface = car.ground.surface
			w.slide = 3.0
		for i in 10:
			await tree.process_frame
		var thrown := spray.thrown
		check((thrown > 0) == (surface != "tarmac"), "%s threw %d" % [surface, thrown])
		check(layers.all(func(n: MultiMeshInstance3D) -> bool: return n.visible == (thrown > 0)), "%s shown" % surface)
		for w in car.wheels:
			w.grounded = false
		for i in 10:
			await tree.process_frame
		check(spray.thrown == thrown, "%s nothing in the air" % surface)
		car.free()
	note("spray: up to %d triangles per car" % (WheelSpray.PUFFS * 20 + WheelSpray.STONES * 8))
