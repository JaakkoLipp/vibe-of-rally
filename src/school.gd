class_name School
extends Node
## The driving school on the test pad: one short instruction at a time, and on to the next when the player has
## done it. It watches the car and the hands, never the buttons, so any way of doing a thing counts.

signal finished

enum Step { WHEEL, CLUTCH, FIRST, AWAY, STEER, SECOND, STOP, HANDBRAKE, REVERSE, DONE }

## Seconds a thing has to stay true before it counts.
const HOLD: Array[float] = [0.4, 0.4, 0.25, 0.5, 0.2, 0.25, 0.3, 0.15, 0.4]
## A needed control has to be gone this long before the school goes back to it.
const LOST := 0.7
const PRAISE := 0.9
const HINT_AFTER := 20.0
## Nobody is kept on a driving exercise for ever.
const GIVE_UP_AFTER := 90.0
const STALL_SHOWN := 1.2
const GOODBYE := 4.0
## Turning the car this far round counts as steering, radians.
const TURN := 1.0

var step := Step.WHEEL
var guide: SchoolGuide
## What the panel says now.
var text := ""

var _player: Player
var _panel: MessagePanel
var _sounds: UiSounds
var _running := false
var _done: PackedByteArray = []
var _true_for: PackedFloat32Array = []
var _lost_for := 0.0
var _on_step := 0.0
var _praise := 0.0
var _stall := 0.0
var _goodbye := 0.0
var _place := Vector3.ZERO
var _yaw := 0.0
## Heading swept while rolling: lowest and highest of the running total.
var _turned := 0.0
var _turn_low := 0.0
var _turn_high := 0.0
## Fastest since the car last stood still, and whether the brake was used on the way.
var _peak := 0.0
var _braked := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# After the hands and the keys have written this frame's input.
	process_priority = 200


func setup(player: Player, panel: MessagePanel, sounds: UiSounds) -> void:
	_player = player
	_panel = panel
	_sounds = sounds


func start() -> void:
	stop()
	if _player == null or not is_instance_valid(_player.car):
		return
	_running = true
	_done.resize(Step.DONE)
	_done.fill(0)
	_true_for.resize(Step.DONE)
	_true_for.fill(0.0)
	_lost_for = 0.0
	_praise = 0.0
	_stall = 0.0
	_goodbye = 0.0
	_forget_motion()
	if _player.vr:
		guide = SchoolGuide.new()
		guide.setup(_player.car.spec.eye)
		_player.car.add_child(guide)
	_enter(_next())


func stop() -> void:
	if is_instance_valid(guide):
		guide.clear()
		guide.queue_free()
	guide = null
	if _running and is_instance_valid(_panel):
		_panel.hide_text()
	_running = false
	text = ""


func is_running() -> bool:
	return _running


## How many lessons this car and this way of playing have.
func lesson_count() -> int:
	var n := 0
	for s in Step.DONE:
		n += int(_applies(s))
	return n


func _exit_tree() -> void:
	stop()


func _process(dt: float) -> void:
	if not _running:
		return
	if not is_instance_valid(_player) or not is_instance_valid(_player.car) or not is_instance_valid(_panel):
		stop()
		return
	# Behind a menu the hands are off everything. Nothing counts and nothing is lost.
	if not _player.driving:
		return
	if step == Step.DONE:
		_say_goodbye(dt)
		return
	_watch_motion()
	_praise = maxf(0.0, _praise - dt)
	_watch_lessons(dt)
	if _next() != step:
		if step == Step.DONE or _done[step] != 0:
			_praise = PRAISE
			if _sounds != null:
				_sounds.tick()
		_enter(_next())
	if step == Step.DONE:
		if guide != null:
			guide.clear()
		_show("Good" if _praise > 0.0 else text)
		return
	var car := _player.car
	if not car.engine.running:
		_stall = STALL_SHOWN
		# Stalling with your own clutch is not a stop. The automatic one can stall under hard braking,
		# which is no fault of the player's.
		if not car.input.auto_clutch:
			_braked = false
			_peak = 0.0
	else:
		_stall = maxf(0.0, _stall - dt)
	if _stall > 0.0:
		_point()
		_show("Stalled. It restarts by itself." if car.input.auto_clutch
				else "Stalled. Clutch down, it restarts by itself.")
		return
	if _praise > 0.0:
		if guide != null:
			guide.clear()
		_show("Good")
		return
	_watch_needs(dt)
	_on_step += dt
	if _on_step > GIVE_UP_AFTER and step >= Step.STEER:
		_done[step] = 1
		_enter(_next())
		return
	_point()
	_show(_instruction())


func _say_goodbye(dt: float) -> void:
	# The last "Good" has its moment first.
	_praise = maxf(0.0, _praise - dt)
	if _praise > 0.0:
		return
	if _goodbye == 0.0:
		if _sounds != null:
			_sounds.confirm()
		if guide != null:
			guide.clear()
	_goodbye += dt
	if _goodbye < GOODBYE:
		_show("That is the school. Well driven!")
		return
	stop()
	finished.emit()


# --- What the player has done --------------------------------------------------------------------

func _watch_motion() -> void:
	var car := _player.car
	var at := car.global_position
	var yaw := car.global_rotation.y
	# Put back on the road: that was no driving.
	if at.distance_to(_place) > 4.0:
		_forget_motion()
	if car.speed > 2.0:
		_turned += wrapf(yaw - _yaw, -PI, PI)
		_turn_low = minf(_turn_low, _turned)
		_turn_high = maxf(_turn_high, _turned)
	# Also when sliding backwards out of a spin: a stop is a stop.
	if absf(car.speed) > 1.5 and car.input.brake > 0.3:
		_braked = true
	_peak = maxf(_peak, car.speed)
	_place = at
	_yaw = yaw


func _forget_motion() -> void:
	_place = _player.car.global_position
	_yaw = _player.car.global_rotation.y
	_turned = 0.0
	_turn_low = 0.0
	_turn_high = 0.0
	_peak = 0.0
	_braked = false


## Every lesson not yet done is watched, so doing a later thing early is accepted.
func _watch_lessons(dt: float) -> void:
	for s in Step.DONE:
		if _done[s] != 0 or not _applies(s) or s == step and _praise > 0.0:
			continue
		_true_for[s] = _true_for[s] + dt if _met(s, s == step) else 0.0
		if _true_for[s] >= HOLD[s]:
			_learnt(s)


## `asked` is false for a lesson that is not on the panel: then it has to be unmistakable.
func _met(s: int, asked: bool) -> bool:
	var car := _player.car
	var controls := _player.controls
	match s:
		Step.WHEEL:
			return asked and controls.holding[0] == CockpitControls.WHEEL and controls.holding[1] == CockpitControls.WHEEL
		Step.CLUTCH:
			return asked and car.input.clutch > 0.8
		Step.FIRST:
			return car.gear == 1
		Step.AWAY:
			return car.speed > 2.5 and car.gear > 0 and car.engine.running \
					and (car.input.auto_clutch or car.input.clutch < 0.25)
		Step.STEER:
			return _turn_high - _turn_low > TURN
		Step.SECOND:
			return car.gear >= 2 and (asked or car.speed > 2.0)
		Step.STOP:
			return _braked and _peak > 3.0 and absf(car.speed) < 0.5 and car.engine.running
		Step.HANDBRAKE:
			return car.speed > 3.0 and (car.input.quick_handbrake or car.input.handbrake > 0.4)
		Step.REVERSE:
			# The automatic gearbox backs up by itself after a long stop. That is not yet a lesson learnt.
			return car.gear < 0 and car.speed < -0.8 and (asked or not Settings.auto_gears)
	return false


func _learnt(s: int) -> void:
	_done[s] = 1
	# Some things cannot be done without the earlier ones.
	if s >= Step.FIRST and s != Step.REVERSE:
		_done[Step.CLUTCH] = 1
	if s >= Step.AWAY and s != Step.REVERSE:
		_done[Step.FIRST] = 1
		_done[Step.AWAY] = 1


## Sends the school back when what the current lesson builds on has been let go of.
func _watch_needs(dt: float) -> void:
	var need := _missing()
	_lost_for = _lost_for + dt if need != Step.DONE else 0.0
	if _lost_for < LOST:
		return
	_done[need] = 0
	_true_for[need] = 0.0
	_enter(_next())


func _missing() -> Step:
	var car := _player.car
	if _player.vr and step in [Step.CLUTCH, Step.AWAY, Step.STEER] \
			and not _player.controls.holding.has(CockpitControls.WHEEL):
		return Step.WHEEL
	if step == Step.FIRST and not car.input.auto_clutch and car.gear == 0 and car.input.clutch < 0.3:
		return Step.CLUTCH
	if step == Step.AWAY and car.gear <= 0 and not Settings.auto_gears:
		return Step.FIRST
	return Step.DONE


func _applies(s: int) -> bool:
	if s == Step.WHEEL:
		return _player.vr
	if s == Step.CLUTCH:
		return not _player.car.input.auto_clutch
	if s == Step.FIRST or s == Step.SECOND:
		return not Settings.auto_gears
	return true


func _next() -> Step:
	for s in Step.DONE:
		if _done[s] == 0 and _applies(s):
			return s as Step
	return Step.DONE


func _enter(s: Step) -> void:
	step = s
	_on_step = 0.0
	_lost_for = 0.0


# --- What the player sees ------------------------------------------------------------------------

func _show(body: String) -> void:
	# The pause menu hides the panel, so it is put up again whenever it has gone.
	if body == text and _panel.visible:
		return
	text = body
	_panel.show_text("", body)


func _instruction() -> String:
	var number := 0
	for s in step + 1:
		number += int(_applies(s))
	var hint := _on_step > HINT_AFTER
	var words := _keys(hint) if not _player.vr else _hands(hint)
	return "%d / %d\n%s" % [number, lesson_count(), words]


## Lessons that start from a moving car.
func _wants_speed() -> bool:
	match step:
		Step.STEER: return _player.car.speed < 1.0
		Step.STOP: return _peak < 3.0
		Step.HANDBRAKE: return _player.car.speed < 3.0
	return false


func _hands(hint: bool) -> String:
	var car := _player.car
	var manual := not car.input.auto_clutch
	var sequential := car.spec.lever == CarSpec.Lever.SEQUENTIAL
	if _wants_speed():
		if manual:
			return "Get rolling: 1st gear, right trigger,\nthen let the clutch up slowly."
		if Settings.auto_gears:
			return "Get rolling: squeeze the right trigger."
		return "Get rolling: a forward gear,\nthen squeeze the right trigger."
	match step:
		Step.WHEEL:
			if hint:
				return "Put your hands on the glowing rings,\n%s" % (
						"then press both grips once." if Settings.grip_toggle else "squeeze both grips and keep holding.")
			return "Grab the wheel with both grips."
		Step.CLUTCH:
			if hint:
				return "Pull the left thumbstick towards you\nand keep it there."
			return "Clutch: left stick down. Hold it."
		Step.FIRST:
			var keep := "Keep the clutch down. " if manual else ""
			if sequential:
				if hint:
					return "%sGrip the knob,\npull it towards you and let it go." % keep
				return "Right hand grips the gear lever.\nPull it back once: 1st."
			if hint:
				return "%sGrip the knob,\nfollow the arrow: left, then forward." % keep
			return "Right hand grips the gear lever.\nMove it left and forward: 1st."
		Step.AWAY:
			if not manual:
				return "Squeeze the right trigger to drive off."
			if hint:
				return "Squeeze the right trigger halfway.\nEase the left stick up, bit by bit."
			return "Right trigger: a little throttle.\nLet the clutch up slowly."
		Step.STEER:
			if hint:
				return "Keep rolling and keep the wheel turned\nuntil the car has come well round."
			return "Steer: turn the wheel with your hands.\nDrive round a bend."
		Step.SECOND:
			if sequential:
				if hint:
					return "Grip the knob, pull it towards you once.\nNo clutch needed."
				return "Pull the lever back once: 2nd."
			if manual:
				if hint:
					return "Hold the left stick down, pull the lever\nback on the left, then let the stick up."
				return "Clutch down, lever back: 2nd gear."
			if hint:
				return "Grip the knob and follow the arrow."
			return "Lever back: 2nd gear."
		Step.STOP:
			if manual:
				if hint:
					return "Hold the left stick down, then squeeze\nthe left trigger until you stand still."
				return "Clutch down, left trigger: stop."
			return "Squeeze the left trigger: stop."
		Step.HANDBRAKE:
			var clutch := "clutch down, " if manual else ""
			if hint:
				return "Turn the wheel sharply, then\n%shold the A button." % clutch
			return "Handbrake turn: steer hard,\n%sA button or handbrake lever." % clutch
		Step.REVERSE:
			return _reverse_hands(manual, sequential, hint)
	return ""


func _reverse_hands(manual: bool, sequential: bool, hint: bool) -> String:
	var car := _player.car
	if car.gear >= 0 and car.speed > 1.0:
		return "Reverse next. Brake to a stop."
	if Settings.auto_gears:
		return "Stand still and keep the left trigger\nsqueezed: the car backs up."
	if car.gear >= 0:
		var clutch := "Clutch down. " if manual else ""
		if sequential:
			return "%sPush the lever forward,\nagain and again, until the dash says R." % clutch
		if hint:
			return "%sFollow the arrow:\nlever all the way right, then back." % clutch
		return "%sLever right and back: R." % clutch
	if manual:
		return "Right trigger, let the clutch up slowly\nand back up."
	return "Right trigger: back up."


func _keys(hint: bool) -> String:
	var car := _player.car
	var manual := not car.input.auto_clutch
	if _wants_speed():
		return "Get rolling: hold W." if Settings.auto_gears else "Get rolling: E for a gear, then hold W."
	match step:
		Step.CLUTCH:
			return "Hold Shift: the clutch."
		Step.FIRST:
			return "E shifts up. Tap it once for 1st." if hint else "Press E: first gear."
		Step.AWAY:
			if manual:
				return "Hold W, then let go of Shift."
			return "Keep W or the up arrow pressed." if hint else "Hold W to drive off."
		Step.STEER:
			if hint:
				return "Hold W and keep A or D pressed\nuntil the car has come well round."
			return "Steer with A and D."
		Step.SECOND:
			return "Tap E while rolling. Q shifts down." if hint else "Press E again: 2nd gear."
		Step.STOP:
			return "Let go of W and keep S pressed." if hint else "Hold S: brake to a stop."
		Step.HANDBRAKE:
			if hint:
				return "Get fast with W. Then press A or D\nand hold Space."
			return "Handbrake turn: steer with A or D\nand hold Space."
		Step.REVERSE:
			if car.gear >= 0 and car.speed > 1.0:
				return "Reverse next. Hold S to stop."
			if Settings.auto_gears:
				return "Stand still and keep S pressed:\nthe car backs up."
			if car.gear >= 0:
				return "Reverse: tap Q until the dash says R."
			return "Hold W to back up."
	return ""


## The glowing marker: where the hand goes for this lesson.
func _point() -> void:
	if guide == null:
		return
	var controls := _player.controls
	var layout := controls.layout
	var car := _player.car
	var target := 99
	match step:
		Step.WHEEL:
			guide.show_wheel(layout, controls.holding[0] != CockpitControls.WHEEL,
					controls.holding[1] != CockpitControls.WHEEL)
			return
		Step.FIRST: target = 1
		Step.SECOND: target = 2
		Step.HANDBRAKE:
			if car.speed >= 3.0 and not controls.holding.has(CockpitControls.HANDBRAKE):
				guide.show_brake(layout)
				return
		Step.REVERSE: target = -1
	var gear := controls.gate.gear
	if target == 99 or Settings.auto_gears or gear == target or _wants_speed() or target < 0 and car.speed > 1.0:
		guide.clear()
		return
	guide.show_lever(layout, controls.gate.sequential, gear, target, controls.holding.has(CockpitControls.SHIFTER))
