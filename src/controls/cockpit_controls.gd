class_name CockpitControls
extends RefCounted
## Hands to CarInput. Knows where the wheel and the levers are and which hand holds what.
## All positions are in cockpit space, which is the car's own frame.

signal grabbed(hand: int, what: int)
signal released(hand: int, what: int)
signal gear_clicked(hand: int)
signal gear_blocked(hand: int)

enum { NONE = -1, WHEEL, SHIFTER, HANDBRAKE }

const LEFT := 0
const RIGHT := 1
## How far a hand may drift from what it holds.
const BREAK_AWAY := 0.32
const RIM_REACH := 0.11
const KNOB_REACH := 0.13
## Closer to the hub than this, a hand's direction swings too fast to steer with.
const HUB_DEAD := 0.09
## Further than this in front of or behind the wheel, a hand is leaving it and stops steering.
const WHEEL_DEPTH := 0.12

var car: Car
var layout: CockpitLayout
var wheel := WheelGrip.new()
var gate := ShiftGate.new()
var latches: Array[GripLatch] = [GripLatch.new(), GripLatch.new()]
var holding: PackedInt32Array = [NONE, NONE]
var handbrake := 0.0
## True while the lever is being held off a gear this frame.
var grinding := false

## Held something and dropped out of tracking.
var _lost: Array[bool] = [false, false]
var _knob_offset := Vector2.ZERO
var _brake_offset := 0.0
## What suspend() took from each hand, to give back if it is still there and still gripping.
var _resume: PackedInt32Array = [NONE, NONE]
var _resume_gear := 0


func setup(for_car: Car, cockpit: CockpitLayout) -> void:
	car = for_car
	layout = cockpit
	gate.sequential = car.spec.lever == CarSpec.Lever.SEQUENTIAL
	gate.top_gear = car.spec.top_gear()
	gate.clicked.connect(_on_gate_clicked)
	gate.blocked.connect(_on_gate_blocked)


## The same setting again changes nothing: it is applied after every option in the menu.
func set_toggle_grip(on: bool) -> void:
	for h in 2:
		if latches[h].toggle == on:
			continue
		latches[h].toggle = on
		latches[h].drop()
		_resume[h] = NONE


## Call every rendered frame, so the wheel never lags the hands.
func update(left: HandState, right: HandState, dt: float) -> void:
	var hands: Array[HandState] = [left, right]
	grinding = false
	wheel.limit = car.steer_range * 0.5
	# A hand that grabs now must anchor to where the wheel is now.
	if not wheel.is_held():
		wheel.angle = car.steer_angle
	for h in 2:
		_update_hold(h, hands[h])

	if wheel.is_held():
		wheel.update(_wheel_angle(left), _wheel_angle(right))
	else:
		wheel.angle = car.steer_angle
	car.input.steer_held = wheel.is_held()
	car.input.steer_target = wheel.angle

	var shift_hand := holding.find(SHIFTER)
	gate.held = shift_hand >= 0
	# The car can change gear itself (reset, automatic shifts). The lever follows.
	if not gate.held and gate.gear != car.input.gear_request:
		gate.gear = car.input.gear_request
	# An unseen hand leaves the lever where it is.
	if not gate.held:
		gate.update(Vector2.ZERO, _can_engage, dt)
	elif hands[shift_hand].tracked:
		gate.update(_knob_plane(hands[shift_hand].position) + _knob_offset, _can_engage, dt)
	car.input.gear_request = gate.gear

	var brake_hand := holding.find(HANDBRAKE)
	if brake_hand >= 0:
		if hands[brake_hand].tracked:
			handbrake = clampf(_brake_pull(hands[brake_hand].position) + _brake_offset, 0.0, 1.0)
	else:
		handbrake = move_toward(handbrake, 0.0, dt * 8.0)
	car.input.handbrake = handbrake if handbrake > 0.04 else 0.0


func release_all() -> void:
	for h in 2:
		_let_go(h)
		latches[h].drop()
		_resume[h] = NONE


## The menu is up and the hands are free. A hand that still grips (or had latched on) takes its control
## again on the next update, if it has not gone elsewhere.
func suspend() -> void:
	for h in 2:
		if holding[h] != NONE:
			_resume[h] = holding[h]
			_resume_gear = gate.gear
		_let_go(h)


## Where the glove goes while it holds something.
func hold_point(hand: int) -> Vector3:
	match holding[hand]:
		WHEEL: return layout.rim_point(wheel.rim_angle(hand))
		SHIFTER: return layout.knob_point(gate.knob)
		HANDBRAKE: return layout.brake_point(handbrake)
	return Vector3.ZERO


## What an empty hand would grab here.
func reachable(at: Vector3) -> int:
	var best := NONE
	var closest := INF
	var knob := at.distance_to(layout.knob_point(gate.knob)) / KNOB_REACH
	var brake := at.distance_to(layout.brake_point(handbrake)) / KNOB_REACH
	var rim := layout.rim_distance(at) / RIM_REACH
	for pair in [[knob, SHIFTER], [brake, HANDBRAKE], [rim, WHEEL]]:
		if pair[0] < 1.0 and pair[0] < closest and (pair[1] == WHEEL or not holding.has(pair[1])):
			closest = pair[0]
			best = pair[1]
	return best


func _update_hold(h: int, hand: HandState) -> void:
	var latch := latches[h]
	if not hand.tracked:
		# A hand that drops out of view for a moment keeps its grip, but stops steering.
		_lost[h] = holding[h] != NONE
		return
	latch.update(hand.grip)
	if _resume[h] != NONE:
		var was := _resume[h]
		_resume[h] = NONE
		if latch.holding:
			if not _give_back(h, was, hand):
				latch.drop()
			return
	if holding[h] != NONE:
		if _lost[h]:
			_lost[h] = false
			if latch.holding and _take_up_again(h, hand):
				return
			_let_go(h)
			latch.drop()
			return
		var drift := hand.position.distance_to(hold_point(h))
		if not latch.holding or drift > BREAK_AWAY:
			_let_go(h)
			latch.drop()
		return
	if not latch.holding:
		return
	if not latch.just_pressed:
		return
	var what := reachable(hand.position)
	if what == NONE:
		latch.drop()
		return
	holding[h] = what
	match what:
		WHEEL:
			wheel.grab(h, layout.wheel_angle(hand.position))
		SHIFTER:
			_knob_offset = gate.knob - _knob_plane(hand.position)
		HANDBRAKE:
			_brake_offset = handbrake - _brake_pull(hand.position)
	grabbed.emit(h, what)


func _give_back(h: int, what: int, hand: HandState) -> bool:
	# The car was reset behind the menu: a hand on the lever would put the old gear back.
	if what != WHEEL and holding.has(what) or what == SHIFTER and car.input.gear_request != _resume_gear:
		return false
	holding[h] = what
	if not _take_up_again(h, hand):
		holding[h] = NONE
		return false
	grabbed.emit(h, what)
	return true


## A hand seen again may be elsewhere. It takes hold from there, unless that is too far off.
func _take_up_again(h: int, hand: HandState) -> bool:
	match holding[h]:
		WHEEL:
			if layout.rim_distance(hand.position) > RIM_REACH * 2.0:
				return false
			wheel.grab(h, layout.wheel_angle(hand.position))
		SHIFTER:
			if hand.position.distance_to(hold_point(h)) > KNOB_REACH * 2.0:
				return false
			_knob_offset = gate.knob - _knob_plane(hand.position)
		HANDBRAKE:
			if hand.position.distance_to(hold_point(h)) > KNOB_REACH * 2.0:
				return false
			_brake_offset = handbrake - _brake_pull(hand.position)
	return true


## The car takes any gear with its automatic clutch. The lever still refuses reverse while rolling.
func _can_engage(g: int) -> bool:
	if g < 0 and car.gear >= 0 and car.speed > 1.5:
		return false
	return car.can_engage(g)


func _let_go(h: int) -> void:
	var what := holding[h]
	if what == NONE:
		return
	if what == WHEEL:
		wheel.release(h)
		# The other hand may disagree with the wheel; it must not snap over to it.
		wheel.reanchor(1 - h)
	holding[h] = NONE
	_lost[h] = false
	released.emit(h, what)


func _wheel_angle(hand: HandState) -> float:
	if not hand.tracked or layout.hub_distance(hand.position) < HUB_DEAD \
			or layout.wheel_depth(hand.position) > WHEEL_DEPTH:
		return NAN
	return layout.wheel_angle(hand.position)


func _knob_plane(at: Vector3) -> Vector2:
	return layout.knob_plane(at)


func _brake_pull(at: Vector3) -> float:
	return layout.brake_pull(at)


func _on_gate_clicked() -> void:
	gear_clicked.emit(holding.find(SHIFTER))


func _on_gate_blocked() -> void:
	grinding = true
	gear_blocked.emit(holding.find(SHIFTER))
