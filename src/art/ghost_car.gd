class_name GhostCar
extends Node3D
## The best lap, driving beside the player: a solid pale car with no collision, two draw calls.
## It is not drawn near the camera, so it can never fill the view.

## Metres from the camera: hidden inside HIDE_AT, shown again beyond SHOW_AT, so it does not flicker.
const HIDE_AT := 7.0
const SHOW_AT := 8.5
const COLOUR := Color("9fe0ee")

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "res://shaders/light.gdshaderinc"

uniform vec3 tint : source_color;

varying vec3 v_light;
varying vec4 v_fog;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Its own soft light, the same in every season, so the shape reads and the colour stays.
	float lit = 0.42 + 0.22 * (normal.y * 0.5 + 0.5) + 0.36 * sun_at(normal);
	v_light = vec3(lit * mix(0.35, 1.0, COLOR.r));
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
}

void fragment() {
	// Windows, tires and trim stay a little darker, or the shape is a featureless lump.
	float tone = mix(0.62, 1.0, sqrt(dot(texture(palette, UV).rgb, vec3(0.3, 0.6, 0.1))));
	ALBEDO = mix(tint * v_light * tone, v_fog.rgb, v_fog.a);
}
"""

static var _material: ShaderMaterial

var _lap: GhostLap
var _near := false


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


func setup(spec: CarSpec) -> void:
	for child in get_children():
		child.free()
	if _material == null:
		var shader := Shader.new()
		shader.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter(&"tint", COLOUR)
	for lod in 2:
		var body := MeshInstance3D.new()
		body.name = "Body%d" % lod
		body.mesh = CarBody.body_mesh(spec, 0, false, lod)
		if lod == 0:
			body.visibility_range_end = CarBody.LOD_AT
			body.visibility_range_end_margin = CarBody.LOD_MARGIN
		else:
			body.visibility_range_begin = CarBody.LOD_AT
			body.visibility_range_begin_margin = CarBody.LOD_MARGIN
		_add(body)

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = CarBody.wheel_mesh(spec)
	multi.instance_count = 4
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var front := i < 2
		multi.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI if side < 0.0 else 0.0), Vector3(
				side * (spec.track_front if front else spec.track_rear) * 0.5, spec.wheel_radius,
				(-0.5 if front else 0.5) * spec.wheelbase)))
	var wheels := MultiMeshInstance3D.new()
	wheels.name = "Wheels"
	wheels.multimesh = multi
	_add(wheels)


func play(lap: GhostLap) -> void:
	_lap = lap
	_near = false
	if lap == null:
		visible = false
	else:
		move_to(0.0)


func stop() -> void:
	_lap = null
	visible = false


## t = seconds into the lap. Call every rendered frame.
func move_to(t: float) -> void:
	if _lap == null:
		return
	var pose := _lap.pose_at(t)
	var camera: Camera3D = null
	if is_inside_tree():
		global_transform = pose
		camera = get_viewport().get_camera_3d()
	else:
		transform = pose
	if camera != null:
		var away := camera.global_position.distance_to(pose.origin)
		_near = away < (SHOW_AT if _near else HIDE_AT)
	# After its lap it would stand on the line in everybody's way.
	visible = not _near and t < _lap.time + 0.5


func _add(part: GeometryInstance3D) -> void:
	part.material_override = _material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
