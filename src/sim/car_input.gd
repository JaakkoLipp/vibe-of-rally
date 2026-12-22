class_name CarInput
extends RefCounted
## Everything a driver can do. The player, the keyboard and the AI all write here and nowhere else.

## 0..1
var throttle := 0.0
var brake := 0.0
## 1 = pedal on the floor, clutch open.
var clutch := 0.0
var handbrake := 0.0
## A button: full handbrake with the clutch open.
var quick_handbrake := false
## Someone holds the steering wheel. If not, tire forces turn it.
var steer_held := false
## Steering wheel angle in radians, left is positive.
var steer_target := 0.0
## -1 reverse, 0 neutral, 1.. forward gears.
var gear_request := 0
## The car works the clutch.
var auto_clutch := false


func clear() -> void:
	throttle = 0.0
	brake = 0.0
	clutch = 0.0
	handbrake = 0.0
	quick_handbrake = false
	steer_held = false
	steer_target = 0.0
	gear_request = 0
