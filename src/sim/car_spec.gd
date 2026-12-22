class_name CarSpec
extends Resource
## All data for one car. One file per car in data/cars.

enum Drive { REAR, FRONT, ALL }
enum Lever { H_PATTERN, SEQUENTIAL }

@export var id: StringName
@export var title := ""
@export_multiline var blurb := ""

@export_group("Body")
@export var mass := 1000.0
@export var inertia := Vector3(1250.0, 1400.0, 380.0)
## Centre of mass above ground, metres.
@export var com_height := 0.48
## Share of weight on the front axle.
@export var front_weight := 0.53
@export var wheelbase := 2.4
@export var track_front := 1.42
@export var track_rear := 1.40
@export var drag_area := 0.72
@export var downforce_area := 0.0
@export var body_size := Vector3(1.62, 1.28, 3.95)

@export_group("Engine")
## x = rpm, y = Nm at full throttle (and full boost).
@export var torque_curve: PackedVector2Array
@export var idle_rpm := 950.0
@export var redline := 7200.0
@export var engine_inertia := 0.14
@export var friction_base := 14.0
@export var friction_per_krpm := 5.0
## Share of torque without boost. 1 = no turbo.
@export var off_boost := 1.0
@export var spool_time := 0.6
@export var spool_rpm := Vector2(2200.0, 3800.0)
@export var launch_rpm := 4500.0

@export_group("Drivetrain")
@export var drive := Drive.REAR
@export var lever := Lever.H_PATTERN
@export var gears: PackedFloat32Array = [3.2, 1.95, 1.4, 1.08, 0.86]
@export var reverse_ratio := 3.3
@export var final_drive := 4.1
@export var efficiency := 0.88
## Share of torque to the front axle, all-wheel drive only.
@export var front_torque := 0.4
## Limited slip: preload Nm, and lock per Nm of axle torque.
@export var diff_preload := 60.0
@export var diff_lock := 0.35
@export var centre_lock := 0.4
@export var clutch_capacity := 2.2
## Seconds without drive during an automatic shift.
@export var shift_time := 0.22

@export_group("Wheels")
@export var wheel_radius := 0.30
@export var wheel_width := 0.19
@export var wheel_inertia := 0.95
@export var tire_grip := 1.0
@export var brake_torque := 2900.0
@export var brake_front := 0.62
@export var handbrake_torque := 2600.0
@export var max_steer_deg := 34.0

@export_group("Suspension")
@export var spring_front := 30000.0
@export var spring_rear := 27000.0
@export var damp_bump := 2100.0
@export var damp_rebound := 3000.0
@export var arb_front := 14000.0
@export var arb_rear := 6000.0
@export var travel := 0.19

@export_group("Look and sound")
@export var cylinders := 4
@export var sound_growl := 0.5
@export var sound_pitch := 1.0
@export var cockpit := 0
## Eye point: x from the car centre (left is negative), y above ground, z behind the middle of the wheelbase.
@export var eye := Vector3(-0.36, 1.10, 0.28)


func top_gear() -> int:
	return gears.size()


func ratio(gear: int) -> float:
	if gear == 0:
		return 0.0
	if gear < 0:
		return -reverse_ratio * final_drive
	return gears[gear - 1] * final_drive
