class_name HandState
extends RefCounted
## One hand in cockpit space: where it is and what it presses. Filled by the XR rig, or by a test.

var tracked := false
var position := Vector3.ZERO
var basis := Basis.IDENTITY
## Analog grip button, 0..1.
var grip := 0.0
