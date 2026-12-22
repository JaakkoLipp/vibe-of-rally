class_name CockpitLayout
extends Resource
## Positions of everything the hands touch, in car space, plus the geometry that maps hands to controls.

@export var wheel_centre := Vector3(-0.36, 0.80, -0.16)
## Lean of the wheel: 0 = upright, 90 = flat like a bus.
@export var wheel_lean := 24.0
@export var wheel_radius := 0.175
@export var rim_thickness := 0.015
@export var shifter_base := Vector3(-0.02, 0.36, 0.02)
@export var shifter_height := 0.30
## Knob travel from the middle, metres.
@export var shifter_throw := Vector2(0.045, 0.055)
@export var brake_base := Vector3(0.09, 0.34, 0.10)
@export var brake_length := 0.36
## Lever angle above horizontal at rest and fully pulled, degrees. It points forward and up.
@export var brake_angles := Vector2(52.0, 88.0)


## Wheel frame: x right, y up along the rim, z towards the driver.
func wheel_basis() -> Basis:
	return Basis(Vector3.RIGHT, deg_to_rad(-wheel_lean))


func _in_wheel(at: Vector3) -> Vector3:
	return wheel_basis().inverse() * (at - wheel_centre)


func wheel_angle(at: Vector3) -> float:
	var p := _in_wheel(at)
	return atan2(p.y, p.x)


func hub_distance(at: Vector3) -> float:
	var p := _in_wheel(at)
	return Vector2(p.x, p.y).length()


func rim_distance(at: Vector3) -> float:
	var p := _in_wheel(at)
	return Vector2(Vector2(p.x, p.y).length() - wheel_radius, p.z).length()


## Distance in front of or behind the plane of the wheel.
func wheel_depth(at: Vector3) -> float:
	return absf(_in_wheel(at).z)


func rim_point(angle: float) -> Vector3:
	return wheel_centre + wheel_basis() * Vector3(cos(angle), sin(angle), 0.0) * wheel_radius


func knob_point(knob: Vector2) -> Vector3:
	var x := knob.x * shifter_throw.x
	var z := -knob.y * shifter_throw.y
	return shifter_base + Vector3(x, sqrt(shifter_height * shifter_height - x * x - z * z), z)


func knob_plane(at: Vector3) -> Vector2:
	var p := at - shifter_base
	return Vector2(p.x / shifter_throw.x, -p.z / shifter_throw.y)


func brake_direction(pull: float) -> Vector3:
	var a := deg_to_rad(lerpf(brake_angles.x, brake_angles.y, pull))
	return Vector3(0.0, sin(a), -cos(a))


func brake_point(pull: float) -> Vector3:
	return brake_base + brake_direction(pull) * brake_length * 0.9


func brake_pull(at: Vector3) -> float:
	var p := at - brake_base
	return (rad_to_deg(atan2(p.y, -p.z)) - brake_angles.x) / (brake_angles.y - brake_angles.x)
