class_name FlatView
extends Node
## Extra views without a headset: hold the right mouse button to look around, C for a chase camera.

signal chase_changed(on: bool)

var car: Car
var camera: Camera3D

var _chase := Camera3D.new()
var _look := Vector2.ZERO
var _smooth := Transform3D.IDENTITY


func setup(for_car: Car, seat_camera: Camera3D) -> void:
	car = for_car
	camera = seat_camera
	camera.fov = 72.0
	_chase.fov = 62.0
	_chase.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_chase)
	_smooth = car.global_transform


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look = (_look - event.relative * 0.004).clamp(Vector2(-2.6, -1.2), Vector2(2.6, 1.2))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_look = Vector2.ZERO
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_C:
		(camera if _chase.current else _chase).make_current()
		chase_changed.emit(_chase.current)


func _process(dt: float) -> void:
	if car == null:
		return
	camera.basis = Basis.from_euler(Vector3(_look.y, _look.x, 0.0))
	var now := car.get_global_transform_interpolated()
	_smooth.origin = now.origin
	_smooth.basis = _smooth.basis.orthonormalized().slerp(now.basis.orthonormalized(), 1.0 - exp(-dt * 6.0))
	var back := Vector3(_smooth.basis.z.x, 0.0, _smooth.basis.z.z).normalized()
	_chase.global_position = now.origin + back * 5.6 + Vector3.UP * 2.0
	_chase.look_at(now.origin + Vector3.UP * 0.9)
