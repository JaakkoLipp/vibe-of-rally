class_name WheelSpray
extends Node3D
## Crumbs of dirt or snow thrown by the wheels: one emitter per side, opaque little chips.
## The palette swap makes them dust in summer and snow in winter.

## Particles of one emitter; a car has two.
const AMOUNT := 34
const LIFETIME := 0.55

var car: Car
## The player's own car never throws from the front wheels, which would fill the windscreen.
var is_player := false

var _emitters: Array[CPUParticles3D] = []

static var _chip: ArrayMesh


func setup(of: Car) -> void:
	car = of
	for child in car.get_children():
		if child is CarBody and child.is_player:
			is_player = true
	for child in get_children():
		child.free()
	_emitters.clear()
	if _chip == null:
		_chip = CarShapes.chip_mesh()
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.55))
	size.add_point(Vector2(0.45, 1.0))
	size.add_point(Vector2(1.0, 0.0))
	for i in 2:
		var p := CPUParticles3D.new()
		p.name = "Spray%d" % i
		p.mesh = _chip
		p.material_override = Materials.world()
		p.amount = AMOUNT
		p.lifetime = LIFETIME
		p.lifetime_randomness = 0.35
		p.emitting = false
		p.local_coords = false
		p.top_level = true
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.16
		p.particle_flag_align_y = true
		p.spread = 26.0
		p.gravity = Vector3(0.0, -7.5, 0.0)
		p.damping_min = 0.5
		p.damping_max = 2.0
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.4
		p.scale_amount_curve = size
		add_child(p)
		_emitters.append(p)


## 0 = nothing, 1 = a full rooster tail.
func intensity(w: WheelState) -> float:
	if not w.grounded or w.surface == null:
		return 0.0
	var speed := car.local_velocity.length()
	if w.surface.spray == Surface.Spray.NONE:
		# On tarmac only a hint, and only in a hard slide.
		return 0.3 if w.slide > 7.0 and speed > 8.0 else 0.0
	var rolling := clampf((speed - 4.0) / 24.0, 0.0, 1.0) * 0.6
	var sliding := clampf((w.slide - 0.8) / 6.0, 0.0, 1.0)
	return clampf(rolling + sliding, 0.0, 1.0)


func _process(_dt: float) -> void:
	if car == null or not car.is_inside_tree():
		return
	var xf := car.get_global_transform_interpolated()
	# Sliding backwards would carry the chips through the cabin.
	var backwards := car.local_velocity.z > 2.0
	for side in 2:
		var w := car.wheels[2 + side]
		var amount := intensity(w)
		if not is_player:
			var front := intensity(car.wheels[side])
			if front > amount + 0.2:
				w = car.wheels[side]
				amount = front
		if is_player and backwards:
			amount = 0.0
		var p := _emitters[side]
		p.emitting = amount > 0.08
		if not p.emitting:
			continue
		var radius := car.spec.wheel_radius
		p.global_position = xf * Vector3(w.mount.x, 0.14, w.mount.z + radius * 0.8)
		var spin := clampf(w.omega * radius - car.speed, -10.0, 16.0)
		var throw := xf.basis.z * clampf(spin * 0.4, -3.0, 5.5) + xf.basis.x * w.side * 0.5
		var up := 1.1 + amount * 0.7 + minf(absf(spin) * 0.16, 1.6)
		if is_player:
			up = minf(up, 2.2)
		var velocity := car.linear_velocity * 0.52 + throw + Vector3.UP * up
		var fast := velocity.length()
		p.direction = velocity / maxf(fast, 0.01)
		p.initial_velocity_min = fast * 0.65
		p.initial_velocity_max = fast * 1.15
		p.scale_amount_min = 0.55 + amount * 0.35
		p.scale_amount_max = 0.85 + amount * 0.75
