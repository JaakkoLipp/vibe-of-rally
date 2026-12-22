extends TestCase
## Grabbing, steering and shifting, with hands moved through the cockpit as a player would.

const DT := 1.0 / 120.0
const L := CockpitControls.LEFT
const R := CockpitControls.RIGHT

var lab: CarLab
var car: Car
var layout := CockpitLayout.new()
var controls := CockpitControls.new()
var hands: Array[HandState] = [HandState.new(), HandState.new()]
var clicks := 0
var blocks := 0


func _start(sequential := false, gears := 5) -> void:
	lab = CarLab.new(self, "coupe")
	car = lab.car
	if sequential or gears != 5:
		car.spec = car.spec.duplicate()
		if sequential:
			car.spec.lever = CarSpec.Lever.SEQUENTIAL
		car.spec.gears = car.spec.gears.slice(0, gears)
	car.input.auto_clutch = false
	car.input.clutch = 1.0
	controls.setup(car, layout)
	controls.gear_clicked.connect(func(_h: int) -> void: clicks += 1)
	controls.gear_blocked.connect(func(_h: int) -> void: blocks += 1)
	for h in hands:
		h.tracked = true
		h.position = Vector3(0.0, 1.5, 0.5)
	await _wait(20)


## One rendered frame and one physics tick.
func _frame() -> void:
	controls.update(hands[L], hands[R], DT)
	await tree.physics_frame


func _wait(count: int) -> void:
	for i in count:
		await _frame()


func _grip(h: int, value: float) -> void:
	hands[h].grip = value
	await _frame()


func _take(h: int, at: Vector3) -> void:
	await _grip(h, 0.0)
	hands[h].position = at
	await _grip(h, 1.0)


func _rim(degrees: float) -> Vector3:
	return layout.rim_point(deg_to_rad(degrees))


## Moves a hand round the rim.
func _turn(h: int, from: float, to: float) -> void:
	var steps := maxi(1, int(ceilf(absf(to - from) / 8.0)))
	for i in steps:
		hands[h].position = _rim(lerpf(from, to, (i + 1.0) / steps))
		await _frame()


## Moves both hands round the rim together.
func _turn_both(left: float, right: float, by: float) -> void:
	var steps := maxi(1, int(ceilf(absf(by) / 8.0)))
	for i in steps:
		var d := by * (i + 1.0) / steps
		hands[L].position = _rim(left + d)
		hands[R].position = _rim(right + d)
		await _frame()


func _angle() -> float:
	return rad_to_deg(controls.wheel.angle)


## Moves the right hand so the knob is asked to go straight to `to`, checking the gate rules on the way.
func _lever(to: Vector2, frames := 10) -> void:
	var from := layout.knob_plane(hands[R].position)
	for i in frames:
		hands[R].position = layout.knob_point(from.lerp(to, (i + 1.0) / frames))
		var before := controls.gate.gear
		await _frame()
		var knob := controls.gate.knob
		if not controls.gate.sequential:
			check(absf(knob.y) <= ShiftGate.NEUTRAL_BAND + 0.001 or absf(knob.x - roundf(knob.x)) < 0.001,
					"knob between two slots at %s" % knob)
			check(before == controls.gate.gear or before == 0 or controls.gate.gear == 0,
					"jumped from gear %d to %d" % [before, controls.gate.gear])


func _take_lever() -> void:
	await _take(R, layout.knob_point(controls.gate.knob))
	check(controls.holding[R] == CockpitControls.SHIFTER, "right hand takes the lever")


## The H-pattern path a hand really takes: out to neutral, across, into the slot.
func _shift_to(gear: int) -> void:
	var slot := ShiftGate.slot(gear)
	await _lever(Vector2(layout.knob_plane(hands[R].position).x, 0.0))
	await _lever(Vector2(slot.x, 0.0))
	await _lever(slot)


func _end() -> void:
	lab.free_car()
	await tree.physics_frame


func test_grip_hold_has_hysteresis() -> void:
	var latch := GripLatch.new()
	check(not latch.update(0.5), "half a squeeze does not take hold")
	check(latch.update(0.7) and latch.just_pressed, "a squeeze takes hold")
	check(latch.update(0.45) and not latch.just_pressed, "easing off a little keeps hold")
	check(not latch.update(0.3), "letting go lets go")
	check(not latch.update(0.45), "and it takes a full squeeze again")


func test_grip_toggle() -> void:
	var latch := GripLatch.new()
	latch.toggle = true
	check(latch.update(1.0), "first press holds")
	check(latch.update(0.0), "stays held with the button up")
	check(not latch.update(1.0), "second press lets go")
	check(not latch.update(0.0), "stays let go")


func test_toggle_that_grabs_nothing_does_not_latch() -> void:
	await _start()
	controls.set_toggle_grip(true)
	await _take(R, Vector3(0.3, 1.4, 0.3))
	check(not controls.latches[R].holding, "nothing grabbed, nothing latched")
	await _grip(R, 0.0)
	hands[R].position = _rim(0.0)
	await _grip(R, 1.0)
	check(controls.holding[R] == CockpitControls.WHEEL, "the very next press grabs")
	await _grip(R, 0.0)
	check(controls.holding[R] == CockpitControls.WHEEL, "toggle keeps the wheel")
	await _grip(R, 1.0)
	check(controls.holding[R] == CockpitControls.NONE, "second press releases")
	await _end()


func test_squeeze_before_reaching_grabs_nothing() -> void:
	await _start()
	await _grip(R, 1.0)
	hands[R].position = _rim(0.0)
	await _frame()
	check(controls.holding[R] == CockpitControls.NONE, "a closed fist does not catch the rim")
	await _end()


func test_one_hand_steers() -> void:
	await _start()
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 60.0)
	near(_angle(), 60.0, 0.5, "left")
	near(rad_to_deg(car.input.steer_target), 60.0, 0.5, "reaches the car")
	check(car.input.steer_held, "held")
	await _turn(R, 60.0, -45.0)
	near(_angle(), -45.0, 0.5, "right")
	near(controls.hold_point(R).distance_to(hands[R].position), 0.0, 0.002, "glove on the hand")
	await _grip(R, 0.0)
	check(not car.input.steer_held, "let go")
	await _end()


func test_two_hands_steer() -> void:
	await _start()
	await _take(L, _rim(180.0))
	await _take(R, _rim(0.0))
	await _turn_both(180.0, 0.0, 100.0)
	near(_angle(), 100.0, 0.5, "both turn")
	await _turn_both(280.0, 100.0, -200.0)
	near(_angle(), -100.0, 0.5, "both turn back")
	await _end()


func test_hand_over_hand_to_both_locks() -> void:
	await _start()
	for side in [1.0, -1.0]:
		var target: float = 270.0 * side
		var before := _angle()
		var pulls := 0
		while absf(_angle() - target) > 1.0 and pulls < 10:
			var h := pulls % 2
			var start: float = (0.0 if h == R else 180.0)
			await _take(h, _rim(start))
			check(controls.holding[h] == CockpitControls.WHEEL, "regrab")
			await _turn(h, start, start + 100.0 * side)
			check((_angle() - before) * side >= -0.5, "never goes backwards")
			before = _angle()
			await _wait(8)
			await _grip(h, 0.0)
			await _wait(4)
			pulls += 1
		near(_angle(), target, 1.0, "full lock")
		near(rad_to_deg(car.steer_angle), target, 1.0, "car at lock")
	await _end()


func test_no_jump_past_half_a_turn_or_with_crossed_hands() -> void:
	await _start()
	await _take(L, _rim(180.0))
	await _take(R, _rim(0.0))
	var last := _angle()
	for i in 30:
		var d := (i + 1) * 8.0
		hands[L].position = _rim(180.0 + d)
		hands[R].position = _rim(d)
		await _frame()
		near(_angle(), minf(d, 270.0), 0.5, "smooth through 180 with crossed hands")
		check(absf(_angle() - last) < 9.0, "jumped %.0f to %.0f" % [last, _angle()])
		last = _angle()
	await _end()


func test_clamps_at_lock_and_comes_back() -> void:
	await _start()
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 260.0)
	await _turn(R, 260.0, 310.0)
	near(_angle(), 270.0, 0.5, "clamped")
	await _turn(R, 310.0, 270.0)
	near(_angle(), 270.0, 0.5, "hand back where the lock was met")
	await _turn(R, 270.0, 200.0)
	near(_angle(), 200.0, 0.5, "comes back with the hand")
	await _end()


func test_hand_far_past_the_lock_lets_go_without_a_jump() -> void:
	await _start()
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 270.0)
	await _turn(R, 270.0, 500.0)
	check(controls.holding[R] == CockpitControls.NONE, "let go")
	near(_angle(), 270.0, 0.5, "stays at lock")
	await _end()


func test_hand_pulled_away_lets_go_without_a_jump() -> void:
	await _start()
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 50.0)
	await _wait(10)
	var from := _rim(50.0)
	for i in 20:
		hands[R].position = from + layout.wheel_basis().z * 0.025 * (i + 1)
		await _frame()
	check(controls.holding[R] == CockpitControls.NONE, "let go")
	near(_angle(), 50.0, 0.5, "no jump")
	hands[R].position = from
	await _frame()
	check(controls.holding[R] == CockpitControls.NONE, "needs a new squeeze")
	await _end()


## The wheel leans, so a straight pull towards the chest also moves down its face.
func test_hand_pulled_towards_the_chest_barely_steers() -> void:
	await _start()
	await _take(R, _rim(50.0))
	for i in 20:
		hands[R].position = _rim(50.0) + Vector3(0.0, 0.0, 0.025 * (i + 1))
		await _frame()
	check(controls.holding[R] == CockpitControls.NONE, "let go")
	near(_angle(), 0.0, 20.0, "only a small turn on the way out")
	await _end()


func test_releasing_one_of_two_disagreeing_hands_does_not_jump() -> void:
	await _start()
	await _take(L, _rim(180.0))
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 80.0)
	var before := _angle()
	near(before, 40.0, 0.5, "average of the hands")
	await _grip(R, 0.0)
	await _frame()
	near(_angle(), before, 0.5, "the other hand does not snap the wheel")
	await _turn(L, 180.0, 200.0)
	near(_angle(), before + 20.0, 0.5, "and still steers")
	await _end()


func test_cutting_across_the_hub_does_not_jump() -> void:
	await _start()
	await _take(R, _rim(0.0))
	var across := _rim(0.0)
	var other := layout.wheel_centre.lerp(_rim(180.0), 0.7)
	var last := 0.0
	for i in 40:
		hands[R].position = across.lerp(other, (i + 1) / 40.0)
		await _frame()
		check(absf(_angle() - last) < 30.0, "jumped %.0f to %.0f" % [last, _angle()])
		last = _angle()
	await _end()


func test_tracking_lost_and_found_elsewhere() -> void:
	await _start()
	await _take(R, _rim(0.0))
	await _turn(R, 0.0, 30.0)
	for found in [150.0, -100.0, 40.0]:
		var before := _angle()
		hands[R].tracked = false
		hands[R].position = Vector3.ZERO
		await _wait(5)
		near(_angle(), before, 0.5, "frozen while unseen")
		check(car.input.steer_held, "grip kept")
		hands[R].tracked = true
		hands[R].position = _rim(found) + layout.wheel_basis().z * 0.04
		await _wait(3)
		check(controls.holding[R] == CockpitControls.WHEEL, "takes hold again at %.0f" % found)
		near(_angle(), before, 0.5, "no jump at %.0f" % found)
		await _turn(R, found, found + 20.0)
		near(_angle(), before + 20.0, 0.5, "steers from the new place")
	var kept := _angle()
	hands[R].tracked = false
	await _wait(3)
	hands[R].tracked = true
	hands[R].position = _rim(0.0) + Vector3(0.0, 0.0, 0.3)
	await _wait(3)
	check(controls.holding[R] == CockpitControls.NONE, "too far away: let go")
	near(_angle(), kept, 0.5, "without a jump")
	await _end()


func test_tracking_lost_with_two_hands() -> void:
	await _start()
	await _take(L, _rim(180.0))
	await _take(R, _rim(0.0))
	hands[R].tracked = false
	await _turn(L, 180.0, 210.0)
	near(_angle(), 30.0, 0.5, "the seen hand steers alone")
	hands[R].tracked = true
	hands[R].position = _rim(-60.0)
	await _wait(3)
	near(_angle(), 30.0, 0.5, "no jump when the other returns")
	await _end()


func test_tracking_lost_on_lever_and_handbrake() -> void:
	await _start()
	await _take_lever()
	await _shift_to(3)
	hands[R].tracked = false
	hands[R].position = Vector3.ZERO
	await _wait(10)
	check(controls.gate.gear == 3 and controls.gate.knob.is_equal_approx(Vector2(0.0, 1.0)),
			"unseen hand leaves the lever alone, %s" % controls.gate.knob)
	hands[R].tracked = true
	hands[R].position = layout.knob_point(Vector2(0.0, 0.0))
	await _wait(3)
	check(controls.gate.gear == 3, "found elsewhere: still in 3rd")
	await _grip(R, 0.0)
	await _take(R, layout.brake_point(0.0))
	hands[R].position = layout.brake_point(0.6)
	await _frame()
	hands[R].tracked = false
	hands[R].position = Vector3.ZERO
	await _wait(5)
	near(controls.handbrake, 0.6, 0.02, "handbrake held while unseen")
	hands[R].tracked = true
	hands[R].position = layout.brake_point(0.3)
	await _wait(3)
	near(controls.handbrake, 0.6, 0.02, "no jump when found")
	await _end()


func test_h_pattern_all_gears() -> void:
	await _start()
	await _take_lever()
	for gear in [1, 2, 3, 4, 5, -1, 0, 3, 0]:
		var before := controls.gate.gear
		clicks = 0
		await _shift_to(gear)
		check(controls.gate.gear == gear, "wanted %d, got %d" % [gear, controls.gate.gear])
		check(car.gear == gear, "car in %d, got %d" % [gear, car.gear])
		var expected := 0 if before == gear else (1 if before == 0 or gear == 0 else 2)
		check(clicks == expected, "%d to %d clicked %d times" % [before, gear, clicks])
		await _wait(10)
		check(clicks == expected, "no chatter at rest")
	await _end()


func test_no_diagonal_between_gates() -> void:
	await _start()
	await _take_lever()
	await _shift_to(1)
	await _lever(Vector2(0.0, 1.0))
	check(controls.gate.gear == 1, "pushing sideways in the slot stays in 1st, got %d" % controls.gate.gear)
	for to in [Vector2(0.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0)]:
		await _lever(to, 30)
	await _end()


func test_fast_moves_are_safe() -> void:
	await _start()
	await _take_lever()
	await _shift_to(1)
	for gear in [2, 1, 2]:
		await _lever(ShiftGate.slot(gear), 1)
		check(controls.gate.gear == 0, "one frame only reaches neutral")
		await _lever(ShiftGate.slot(gear), 1)
		check(controls.gate.gear == gear, "then %d, got %d" % [gear, controls.gate.gear])
	await _lever(ShiftGate.slot(-1), 1)
	await _lever(ShiftGate.slot(-1), 2)
	check(controls.gate.gear == 2, "straight across the back is a wall, got %d" % controls.gate.gear)
	await _lever(ShiftGate.slot(2), 1)
	for gear in [5, 2, 3, -1, 1]:
		await _lever(ShiftGate.slot(gear), 1)
		await _lever(ShiftGate.slot(gear), 2)
		check(controls.gate.gear == gear, "fast to %d, got %d" % [gear, controls.gate.gear])
	await _end()


func test_lever_springs_back() -> void:
	await _start()
	await _take_lever()
	await _shift_to(1)
	await _lever(Vector2(-1.0, 0.6))
	await _grip(R, 0.0)
	await _wait(40)
	check(controls.gate.gear == 1 and controls.gate.knob.is_equal_approx(Vector2(-1.0, 1.0)), "back into its gate")
	await _take_lever()
	await _lever(Vector2(-1.0, 0.4))
	check(controls.gate.gear == 0, "pulled out of gear")
	await _grip(R, 0.0)
	await _wait(40)
	check(controls.gate.knob.is_equal_approx(Vector2.ZERO), "to neutral, %s" % controls.gate.knob)
	await _end()


func test_gear_changed_by_the_car_moves_the_lever() -> void:
	await _start()
	await _take_lever()
	await _shift_to(1)
	await _grip(R, 0.0)
	car.input.gear_request = 3
	await _wait(60)
	check(controls.gate.knob.is_equal_approx(ShiftGate.slot(3)), "lever follows, %s" % controls.gate.knob)
	clicks = 0
	await _take_lever()
	await _wait(5)
	check(controls.gate.gear == 3 and clicks == 0, "grabbing it keeps 3rd, got %d" % controls.gate.gear)
	await _end()


func test_missing_fifth_is_a_wall() -> void:
	await _start(false, 4)
	await _take_lever()
	await _shift_to(5)
	check(controls.gate.gear == 0 and blocks == 0 and not controls.grinding, "no gate, no grind")
	await _end()


func test_grinds_without_clutch() -> void:
	await _start()
	car.input.clutch = 0.0
	await _wait(30)
	await _take_lever()
	await _shift_to(1)
	check(controls.gate.gear == 0 and car.input.gear_request == 0, "stays out")
	near(controls.gate.knob.y, ShiftGate.TEETH, 0.001, "at the teeth")
	check(controls.grinding and blocks > 0, "grinding")
	controls.update(hands[L], hands[R], DT)
	check(controls.grinding, "still grinding while pushed")
	car.input.clutch = 1.0
	await _wait(20)
	check(controls.gate.gear == 1 and car.gear == 1, "clutch down lets it in")
	check(not controls.grinding, "and it goes quiet")
	await _end()


func test_matched_revs_need_no_clutch() -> void:
	await _start()
	await lab.reach(70.0)
	car.input.throttle = 0.0
	car.input.clutch = 0.0
	car.input.gear_request = 0
	await _wait(10)
	check(car.gear == 0, "out of gear")
	await _take_lever()
	await _lever(Vector2(0.0, 0.0))
	car.engine_omega = 6800.0 / Car.RPM
	await _lever(Vector2(0.0, -1.0), 2)
	check(controls.gate.gear == 0 and controls.grinding, "wrong revs stop at the teeth")
	await _lever(Vector2.ZERO, 2)
	check(not controls.grinding, "pulling back stops the noise")
	car.engine_omega = car.gearbox_rpm(4) / Car.RPM
	await _lever(Vector2(0.0, -1.0), 1)
	check(controls.gate.gear == 4, "matched revs go in, got %d" % controls.gate.gear)
	await _end()


func test_reverse_blocked_while_rolling() -> void:
	for auto in [false, true]:
		await _start()
		await lab.reach(30.0)
		car.input.throttle = 0.0
		car.input.auto_clutch = auto
		car.input.clutch = 1.0
		car.input.gear_request = 0
		await _wait(60)
		await _take_lever()
		blocks = 0
		await _shift_to(-1)
		check(car.speed > 1.5, "still rolling")
		check(controls.gate.gear == 0 and controls.grinding and blocks > 0, "no reverse, auto clutch %s" % auto)
		await _end()
		controls = CockpitControls.new()


func test_sequential_lever() -> void:
	await _start(true)
	await _take_lever()
	check(controls.gate.sequential, "sequential")
	clicks = 0
	await _lever(Vector2(0.0, -1.0))
	await _wait(20)
	check(controls.gate.gear == 1 and clicks == 1, "back is up, one per pull, got %d" % controls.gate.gear)
	await _lever(Vector2(0.0, -0.6))
	await _lever(Vector2(0.0, -1.0))
	check(controls.gate.gear == 1, "must pass centre first")
	await _lever(Vector2.ZERO)
	await _lever(Vector2(0.0, -1.0))
	check(controls.gate.gear == 2 and car.gear == 2, "second pull")
	await _lever(Vector2.ZERO)
	await _lever(Vector2(0.0, 1.0))
	check(controls.gate.gear == 1 and clicks == 3, "forward is down, got %d" % controls.gate.gear)
	await _grip(R, 0.0)
	await _wait(30)
	check(controls.gate.knob.is_equal_approx(Vector2.ZERO) and controls.gate.gear == 1, "springs to centre")
	await _end()


func test_handbrake_is_analog_and_springs_back() -> void:
	await _start()
	await _take(R, layout.brake_point(0.0))
	check(controls.holding[R] == CockpitControls.HANDBRAKE, "holds the handbrake")
	for pull in [0.25, 0.5, 1.0, 0.7]:
		hands[R].position = layout.brake_point(pull)
		await _frame()
		near(controls.handbrake, pull, 0.02, "lever")
		near(car.input.handbrake, pull, 0.02, "input")
	await _grip(R, 0.0)
	await _wait(30)
	check(controls.handbrake == 0.0 and car.input.handbrake == 0.0, "springs back")
	await _end()


func test_pedals_stay_live_with_hand_on_lever() -> void:
	await _start()
	await _take_lever()
	for v in [0.2, 0.9]:
		car.input.throttle = v
		car.input.brake = v * 0.5
		car.input.clutch = 1.0 - v * 0.1
		await _shift_to(2)
		await _shift_to(0)
		check(car.input.throttle == v and car.input.brake == v * 0.5 and car.input.clutch == 1.0 - v * 0.1,
				"pedals untouched")
	await _end()


func test_release_all() -> void:
	await _start()
	await _take(L, _rim(180.0))
	await _take(R, layout.knob_point(Vector2.ZERO))
	controls.release_all()
	await _wait(3)
	check(controls.holding[L] == CockpitControls.NONE and controls.holding[R] == CockpitControls.NONE, "empty")
	check(not car.input.steer_held, "wheel free")
	await _end()
