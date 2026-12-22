class_name Surface
extends Resource
## What a tire feels on one kind of ground. Slip values are ratios: 0.1 = 10 %.

enum Spray { NONE, DUST, SNOW }

@export var id: StringName
## Friction coefficient at the reference load.
@export var grip := 1.0
## Slip ratio where drive and brake force peak.
@export var peak_slip_long := 0.1
## Tangent of the slip angle where cornering force peaks.
@export var peak_slip_lat := 0.14
## Pacejka C. Higher drops off more after the peak.
@export var shape := 1.45
## Pacejka E.
@export var curvature := 0.0
## Loss of friction for each extra reference load.
@export var load_sensitivity := 0.1
## Distance a tire rolls before force builds, metres.
@export var relaxation := 0.2
@export var rolling_resistance := 0.013
## Extra drag from ploughing, newton per (m/s) per wheel.
@export var plough := 0.0
## Height of bumps, metres.
@export var roughness := 0.0
@export var spray := Spray.NONE

var _stiffness := 0.0


## Pacejka B, set so the curve peaks at a normalised slip of 1.
func stiffness() -> float:
	if _stiffness > 0.0:
		return _stiffness
	var goal := tan(PI / (2.0 * shape))
	var low := 0.0
	var high := 100.0
	for i in 50:
		var b := (low + high) * 0.5
		if b - curvature * (b - atan(b)) < goal:
			low = b
		else:
			high = b
	_stiffness = low
	return low
