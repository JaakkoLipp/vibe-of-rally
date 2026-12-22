class_name PlayerRig
extends XROrigin3D
## The player in the seat: head, two hands, pedals and haptics. Add it as a child of the car.
## Without a headset the camera sits at the origin, so recenter() alone gives the flat screen view.

signal button_down(button: Btn)
signal button_up(button: Btn)

enum Btn { A, B, VIEW, MENU }

const LEFT := 0
const RIGHT := 1
const ACTIONS: Dictionary[StringName, Btn] = {
	&"ax_button": Btn.A, &"by_button": Btn.B,
	&"view_button": Btn.VIEW, &"menu_button": Btn.MENU,
}
## Resting fingers must not creep the car; a fully squeezed trigger must reach 1.
const TRIGGER_LOW := 0.05
const TRIGGER_HIGH := 0.95
const CLUTCH_LOW := 0.12
const CLUTCH_HIGH := 0.9
const PULSE_GAP_MS := 25
## Longer than the gap, so pulses overlap into a steady buzz.
const PULSE_SECONDS := 0.045

var camera: XRCamera3D
var controllers: Array[XRController3D] = []
## In the parent's (the car's) space, refreshed every frame.
var left := HandState.new()
var right := HandState.new()
var throttle := 0.0
var brake := 0.0
var clutch := 0.0

## The head pose of the last recentre the player asked for. Every new world seats the player by it, or a
## restart would recentre to wherever the head happens to be while the world loads.
static var _seat := Transform3D.IDENTITY
static var _has_seat := false

var _last_pulse: PackedInt64Array = [-PULSE_GAP_MS, -PULSE_GAP_MS]
var _pending_eye := Vector3.ZERO
var _pending := false
var _pending_keep := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Read the hands before anyone else uses them this frame.
	process_priority = -100
	camera = XRCamera3D.new()
	camera.near = 0.05
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	for h in 2:
		var c := XRController3D.new()
		c.tracker = &"left_hand" if h == LEFT else &"right_hand"
		c.pose = &"grip"
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		c.button_pressed.connect(_on_button.bind(true))
		c.button_released.connect(_on_button.bind(false))
		add_child(c)
		controllers.append(c)


func _ready() -> void:
	current = true
	camera.make_current()


func _process(_dt: float) -> void:
	if _pending and _head_known():
		_place_head(_pending_eye, _pending_keep)
	_read_hand(LEFT, left)
	_read_hand(RIGHT, right)
	throttle = trigger_value(controllers[RIGHT].get_float(&"trigger"))
	brake = trigger_value(controllers[LEFT].get_float(&"trigger"))
	clutch = clutch_value(stick(LEFT))


func stick(hand: int) -> Vector2:
	return controllers[hand].get_vector2(&"primary")


## Puts the head at `eye` (car space) looking along the car's -Z, and remembers that seat. Before the
## headset reports a head pose, the wish is kept and applied as soon as it does.
func recenter(eye: Vector3) -> void:
	_place_head(eye, true)


## Seats a new rig as the player last chose, or recentres if they never did.
func sit(eye: Vector3) -> void:
	if not _has_seat:
		_place_head(eye, false)
		return
	_pending = false
	_move_to(recentred_origin(_seat, eye))


## After the runtime has moved its own origin, the old seat means nothing.
static func forget_seat() -> void:
	_has_seat = false


func _place_head(eye: Vector3, keep: bool) -> void:
	_pending = not _head_known()
	_pending_eye = eye
	_pending_keep = keep
	if _pending:
		return
	var head := _head_pose()
	if keep:
		_seat = head
		_has_seat = true
	_move_to(recentred_origin(head, eye))


func _move_to(origin: Transform3D) -> void:
	transform = origin
	if is_inside_tree():
		reset_physics_interpolation()


## levels[hand] = Vector2(amplitude 0..1, frequency Hz), as Haptics.level() gives them.
func play_haptics(levels: Array[Vector2]) -> void:
	var now := Time.get_ticks_msec()
	for h in mini(levels.size(), 2):
		if pulse_due(now, _last_pulse[h], levels[h].x):
			_last_pulse[h] = now
			controllers[h].trigger_haptic_pulse("haptic", levels[h].y, minf(levels[h].x, 1.0), PULSE_SECONDS, 0.0)


## Origin transform that brings a head pose (in origin space) to `eye`, turning about the vertical
## only: tilting the world to level the player's head would be sickening.
static func recentred_origin(head: Transform3D, eye: Vector3) -> Transform3D:
	var forward := -head.basis.z
	var flat := Vector2(forward.x, forward.z)
	if flat.length() < 0.3:
		# Looking at the floor or the sky: the ear axis still says which way the player faces.
		var ahead := Vector3.UP.cross(head.basis.x)
		flat = Vector2(ahead.x, ahead.z)
	var turn := Basis(Vector3.UP, -atan2(-flat.x, -flat.y))
	return Transform3D(turn, eye - turn * head.origin)


static func trigger_value(raw: float) -> float:
	return clampf((raw - TRIGGER_LOW) / (TRIGGER_HIGH - TRIGGER_LOW), 0.0, 1.0)


## Stick pulled towards the player (negative y) is the pedal going down.
static func clutch_value(stick_at: Vector2) -> float:
	return clampf((-stick_at.y - CLUTCH_LOW) / (CLUTCH_HIGH - CLUTCH_LOW), 0.0, 1.0)


static func pulse_due(now_ms: int, last_ms: int, amplitude: float) -> bool:
	return amplitude > 0.02 and now_ms - last_ms >= PULSE_GAP_MS


## Straight from the tracker: a camera that has just been made may not have heard of the head yet.
func _head_pose() -> Transform3D:
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	var head_pose := head.get_pose(&"default") if head != null else null
	return head_pose.get_adjusted_transform() if head_pose != null else camera.transform


func _head_known() -> bool:
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	if head == null:
		return true
	var head_pose := head.get_pose(&"default")
	return head_pose != null and head_pose.has_tracking_data


func _read_hand(h: int, state: HandState) -> void:
	var c := controllers[h]
	var at := transform * c.transform
	state.tracked = c.get_has_tracking_data()
	state.position = at.origin
	state.basis = at.basis
	state.grip = c.get_float(&"grip")


func _on_button(action: String, down: bool) -> void:
	var button: int = ACTIONS.get(StringName(action), -1)
	if button < 0:
		return
	if down:
		button_down.emit(button)
	else:
		button_up.emit(button)
