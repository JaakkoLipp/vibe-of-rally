class_name Ground
extends RefCounted
## What the wheels stand on. The base class is a flat plane that can tilt; tracks override sample().

var surface: Surface
var slope := 0.0


func _init(s: Surface = null, slope_degrees := 0.0) -> void:
	surface = s if s != null else load("res://data/surfaces/tarmac.tres")
	slope = tan(deg_to_rad(slope_degrees))


## Height, normal and surface below a world position. The slope climbs towards -Z.
func sample(_x: float, z: float, hit: GroundHit) -> void:
	hit.height = -z * slope
	hit.normal = Vector3(0.0, 1.0, slope).normalized()
	hit.surface = surface
