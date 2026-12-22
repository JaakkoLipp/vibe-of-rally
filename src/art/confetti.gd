class_name Confetti
extends Node3D
## A burst of paper squares for the podium: up, then fluttering down. One draw call. The flight is worked
## out in the vertex shader from the age of the burst, so bursting costs nothing but showing it.

const COUNT := 360
const SECONDS := 6.0
const SIDE := 0.08
## [palette row, shade].
const COLOURS := [[&"lamp_red", 0.8], [&"paint_2", 0.9], [&"switch_green", 0.8], [&"accent_3", 0.9],
		[&"tent", 1.0]]
const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float age = 0.0;
uniform float life = 6.0;

varying float v_light;

vec3 turn(vec3 v, vec3 axis, float angle) {
	return v * cos(angle) + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - cos(angle));
}

void vertex() {
	float seed = INSTANCE_CUSTOM.w;
	// Not all at the same instant.
	float t = max(age - fract(seed * 7.31) * 0.25, 0.0);
	// Air drag slows the throw; then the paper sinks at about a metre a second.
	float drag = 1.8;
	float sink = 1.0;
	float gone = (1.0 - exp(-drag * t)) / drag;
	vec3 way = INSTANCE_CUSTOM.xyz * gone;
	way.y += sink * gone - sink * t;
	float loose = min(t, 1.0) * 0.14;
	way.x += sin(t * (2.6 + fract(seed * 3.7) * 2.0) + seed * 40.0) * loose;
	way.z += cos(t * (2.2 + fract(seed * 5.3) * 2.0) + seed * 23.0) * loose;
	vec3 axis = normalize(vec3(sin(seed * 37.0), cos(seed * 17.0) * 0.5, sin(seed * 91.0)) + vec3(0.01));
	float spin = seed * 20.0 + t * (5.0 + fract(seed * 11.0) * 7.0);
	float size = 1.0 - smoothstep(life - 0.9, life - 0.1, age);
	vec3 face = turn(vec3(0.0, 0.0, 1.0), axis, spin);
	// The faces catch the light in turn.
	v_light = 0.6 + 0.4 * abs(dot(face, normalize(vec3(0.3, 0.8, 0.5))));
	VERTEX = turn(VERTEX * size, axis, spin) + way;
}

void fragment() {
	ALBEDO = COLOR.rgb * v_light;
}
"""

static var _shader: Shader

var age := 0.0
var cloud: MultiMeshInstance3D

var _material: ShaderMaterial


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_material.set_shader_parameter("life", SECONDS)

	var square := QuadMesh.new()
	square.size = Vector2(SIDE, SIDE * 0.7)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = square
	many.instance_count = COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in COUNT:
		many.set_instance_transform(i, Transform3D.IDENTITY)
		var c: Array = COLOURS[i % COLOURS.size()]
		many.set_instance_color(i, Palette.colour(c[0], c[1]).srgb_to_linear())
		var out := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 4.0
		# The throw in m/s, and a number to tell the pieces apart.
		many.set_instance_custom_data(i, Color(out.x, 3.0 + (rng.randf() + rng.randf()) * 3.2, out.y, rng.randf()))

	cloud = MultiMeshInstance3D.new()
	cloud.multimesh = many
	cloud.material_override = _material
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The pieces move in the shader, so say how far they can get.
	cloud.custom_aabb = AABB(Vector3(-5.0, -7.0, -5.0), Vector3(10.0, 13.0, 10.0))
	cloud.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cloud.visible = false
	add_child(cloud)
	set_process(false)


func burst(at: Vector3) -> void:
	if is_inside_tree():
		global_position = at
		reset_physics_interpolation()
	else:
		position = at
	age = 0.0
	_material.set_shader_parameter("age", 0.0)
	cloud.visible = true
	set_process(true)


func _process(dt: float) -> void:
	age += dt
	_material.set_shader_parameter("age", age)
	if age >= SECONDS:
		cloud.visible = false
		set_process(false)
