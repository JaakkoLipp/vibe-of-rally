class_name WheelState
extends RefCounted
## One wheel: fixed data, state, and results other systems read.

var front := false
var side := 1.0
var driven_share := 0.0
var mount := Vector3.ZERO
var spring := 0.0
var brake_max := 0.0
var handbrake_max := 0.0

var omega := 0.0
var slip_long := 0.0
var slip_lat := 0.0
var compression := 0.0
var steer := 0.0
## Rotation for the visible wheel.
var spin := 0.0

var grounded := false
var load_n := 0.0
var surface: Surface
var force_lat := 0.0
## Sliding speed of the contact patch, m/s.
var slide := 0.0
## Combined slip, 1 = at the grip peak.
var slip_norm := 0.0
var bump_speed := 0.0
var contact := Vector3.ZERO

# Scratch for the current tick.
var arm := Vector3.ZERO
var fwd := Vector3.ZERO
var right := Vector3.ZERO
var normal := Vector3.UP
