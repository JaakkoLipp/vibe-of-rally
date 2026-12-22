extends TestCase
## The whole VR chain with simulated hands: rig, grab controls, car, gloves. Drives off like a person would.

const L := 0
const R := 1

var car: Car
var player: Player
var rig: PlayerRig


func test_drive_off_by_hand() -> void:
	for id: String in ["coupe", "hatch", "turbo"]:
		await _sit_in(id)
		var layout := player.controls.layout
		# Both hands on the wheel at quarter to three.
		_hand(L, layout.rim_point(PI), 0.0)
		_hand(R, layout.rim_point(0.0), 0.0)
		await _frames(5)
		rig.left.grip = 1.0
		rig.right.grip = 1.0
		await _frames(5)
		check(player.controls.holding[L] == CockpitControls.WHEEL and player.controls.holding[R] == CockpitControls.WHEEL,
				"%s: both hands hold the wheel" % id)
		check(player.gloves[L].position.distance_to(rig.left.position) < 0.06, "%s: the glove sits on the rim" % id)

		# Clutch down, right hand to the lever, first gear.
		rig.clutch = 1.0
		rig.right.grip = 0.0
		await _frames(5)
		check(player.controls.holding[R] == CockpitControls.NONE, "%s: right hand lets go" % id)
		await _shift(1)
		check(car.gear == 1, "%s: first gear by hand (gear %d)" % [id, car.gear])

		# Pull away on the clutch with the right hand still on the lever: the pedals stay live.
		rig.throttle = 0.6
		for i in 120:
			rig.clutch = 1.0 - i / 120.0
			await _frames(1)
		rig.throttle = 1.0
		await _frames(90)
		check(car.speed > 4.0, "%s: pulls away (%.1f m/s)" % [id, car.speed])

		# Second gear, then steer left with the left hand alone.
		rig.throttle = 0.0
		rig.clutch = 1.0
		await _frames(8)
		await _shift(2)
		check(car.gear == 2, "%s: second gear by hand (gear %d)" % [id, car.gear])
		rig.clutch = 0.0
		rig.throttle = 0.5
		rig.right.grip = 0.0
		var heading := car.global_rotation.y
		for i in 40:
			_hand(L, layout.rim_point(PI + 0.02 * i), 1.0)
			await _frames(1)
		await _frames(120)
		check(wrapf(car.global_rotation.y - heading, -PI, PI) > 0.15, "%s: left hand down turns left (%.2f rad)" % [id,
				wrapf(car.global_rotation.y - heading, -PI, PI)])
		# The menu takes the hands off everything.
		player.driving = false
		check(player.controls.holding[L] == CockpitControls.NONE and car.input.throttle == 0.0, "%s: menu lets go" % id)
		player.get_parent().queue_free()
		await _frames(3)


func _sit_in(id: String) -> void:
	Settings.reset()
	var world := Node3D.new()
	tree.root.add_child(world)
	car = Car.new()
	car.spec = load("res://data/cars/%s.tres" % id)
	car.ground = Ground.new(load("res://data/surfaces/tarmac.tres"))
	world.add_child(car)
	car.reset_to(Transform3D.IDENTITY)
	player = Player.new()
	world.add_child(player)
	player.setup(car, true)
	rig = player.rig
	# The test plays the part of the headset.
	rig.set_process(false)
	rig.set_physics_process(false)
	player.driving = true
	await _frames(3)


## Hand to the knob, squeeze, move it to the slot of gear g in small steps, as an arm would.
func _shift(g: int) -> void:
	var layout := player.controls.layout
	var gate := player.controls.gate
	_hand(R, layout.knob_point(gate.knob), rig.right.grip)
	await _frames(4)
	rig.right.grip = 1.0
	await _frames(4)
	check(player.controls.holding[R] == CockpitControls.SHIFTER, "hand on the lever")
	var path: Array[Vector2] = []
	if car.spec.lever == CarSpec.Lever.SEQUENTIAL:
		# Pull back for up, then let it spring to the middle.
		path = [Vector2(0.0, -1.2), Vector2.ZERO]
	else:
		var slot := gate.slot(g)
		path = [Vector2(gate.knob.x, 0.0), Vector2(slot.x, 0.0), Vector2(slot.x, slot.y * 1.2)]
	for to in path:
		var from := gate.knob
		for i in 14:
			_hand(R, layout.knob_point(from.lerp(to, (i + 1) / 14.0)), 1.0)
			await _frames(1)
		await _frames(6)


func _hand(h: int, at: Vector3, grip: float) -> void:
	var hand := rig.left if h == L else rig.right
	hand.tracked = true
	hand.position = at
	hand.grip = grip


func _frames(n: int) -> void:
	for i in n:
		await tree.process_frame
