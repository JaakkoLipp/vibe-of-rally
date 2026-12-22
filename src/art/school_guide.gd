class_name SchoolGuide
extends MeshInstance3D
## The driving school's glowing hint for the hands: rings on what to grab and an arrow through the gear gate.
## Solid, one mesh, one draw call. It is rebuilt only when what it shows changes.

enum { HIDDEN, WHEEL, LEVER, BRAKE }

const RING := 0.038
const BAR := 0.0045
## The arrow floats this far above the knob, clear of the hand.
const LIFT := 0.065
const PULSE := """
shader_type spatial;
render_mode unshaded;
uniform vec4 tint : source_color;
void vertex() {
	VERTEX += NORMAL * 0.0016 * (0.5 + 0.5 * sin(TIME * 4.0));
}
void fragment() {
	ALBEDO = tint.rgb * (0.8 + 0.3 * sin(TIME * 4.0));
}
"""

var kind := HIDDEN

var _eye := Vector3.ZERO
var _key := Vector4i.ZERO


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	var shader := Shader.new()
	shader.code = PULSE
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("tint", Color.html("5ff2cf"))
	material_override = material


## The eye is where the rings turn to, in car space.
func setup(eye: Vector3) -> void:
	_eye = eye


func clear() -> void:
	kind = HIDDEN
	_key = Vector4i.ZERO
	visible = false


## Rings at quarter to three, for the hands that are not on the rim yet.
func show_wheel(layout: CockpitLayout, left: bool, right: bool) -> void:
	if not left and not right:
		clear()
		return
	if not _changed(Vector4i(WHEEL, int(left), int(right), 0)):
		return
	var b := MeshBuilder.new()
	var basis_now := layout.wheel_basis()
	for h in 2:
		if [left, right][h]:
			b.place(layout.rim_point(PI if h == 0 else 0.0) + basis_now.z * 0.03, basis_now)
			b.ring(Vector3.ZERO, RING, BAR, 24, 6)
	mesh = b.commit()


func show_brake(layout: CockpitLayout) -> void:
	if not _changed(Vector4i(BRAKE, 0, 0, 0)):
		return
	var b := MeshBuilder.new()
	_ring_facing(b, layout.brake_point(0.0))
	mesh = b.commit()


## A ring on the knob while no hand is on it, and the way the lever has to go from `from` to `to`.
func show_lever(layout: CockpitLayout, sequential: bool, from: int, to: int, held: bool) -> void:
	if not _changed(Vector4i(LEVER, int(held) + 2 * int(sequential), from, to)):
		return
	var b := MeshBuilder.new()
	if not held:
		_ring_facing(b, layout.knob_point(Vector2.ZERO if sequential else ShiftGate.slot(from)))
	var path := gate_path(sequential, from, to)
	if path.size() > 1:
		var points := PackedVector3Array()
		for p in path:
			points.append(layout.knob_point(p) + Vector3.UP * LIFT)
		b.place(Vector3.ZERO)
		b.pipe(points, BAR)
		var end := points[points.size() - 1]
		var along := (end - points[points.size() - 2]).normalized()
		b.rod(end - along * 0.004, end + along * 0.026, 0.014, 0.0, 10)
	mesh = b.commit()


## Lever positions to pass through, in the gate's -1..1 plane.
static func gate_path(sequential: bool, from: int, to: int) -> PackedVector2Array:
	var path := PackedVector2Array([Vector2.ZERO])
	if from == to:
		return path
	if sequential:
		# Back for up, forward for down.
		path.append(Vector2(0.0, -1.1 if to > from else 1.1))
		return path
	var a := ShiftGate.slot(from)
	var z := ShiftGate.slot(to)
	path[0] = a
	var steps := PackedVector2Array([z])
	if not is_equal_approx(a.x, z.x):
		steps = PackedVector2Array([Vector2(a.x, 0.0), Vector2(z.x, 0.0), z])
	for p in steps:
		if not p.is_equal_approx(path[path.size() - 1]):
			path.append(p)
	return path


func _ring_facing(b: MeshBuilder, at: Vector3) -> void:
	b.place(at, Basis.looking_at(at - _eye))
	b.ring(Vector3.ZERO, RING, BAR, 24, 6)


func _changed(key: Vector4i) -> bool:
	kind = key.x
	visible = true
	if key == _key:
		return false
	_key = key
	return true
