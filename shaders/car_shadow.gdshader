// Long soft shadow of one car. A flat quad lies on the road; each pixel looks at the sun and measures how much
// of the ray passes through two boxes, body and cabin.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled;

instance uniform vec3 sun_in_car = vec3(0.4, 0.4, -0.8);
instance uniform vec3 body = vec3(0.80, 0.80, 1.95);
instance uniform vec3 roof = vec3(0.60, 1.28, 0.85);
instance uniform float strength = 1.0;
// Where the unit quad goes: centre x, z and size x, z, in car space.
instance uniform vec4 rect = vec4(0.0, 0.0, 9.0, 11.0);
uniform vec3 shadow_tint : source_color = vec3(0.20, 0.14, 0.24);

varying vec3 v_car;

void vertex() {
	VERTEX.xz = rect.xy + VERTEX.xz * rect.zw;
	v_car = VERTEX;
}

float covered(vec3 p, vec3 s, vec3 low, vec3 high) {
	vec3 inv = 1.0 / (abs(s) + vec3(0.0001)) * (step(vec3(0.0), s) * 2.0 - 1.0);
	vec3 t0 = (low - p) * inv;
	vec3 t1 = (high - p) * inv;
	vec3 near = min(t0, t1);
	vec3 far = max(t0, t1);
	float enter = max(max(near.x, near.y), max(near.z, 0.0));
	float leave = min(min(far.x, far.y), far.z);
	// Softer the further the shadow is from what casts it.
	return smoothstep(0.0, 0.10 + enter * 0.32, leave - enter);
}

void fragment() {
	float a = covered(v_car, sun_in_car, vec3(-body.x, 0.16, -body.z), body);
	float b = covered(v_car, sun_in_car, vec3(-roof.x, body.y - 0.05, -roof.z * 0.75), roof);
	// Dark contact patch under the floor.
	vec2 q = abs(v_car.xz) - vec2(body.x - 0.15, body.z - 0.2);
	float under = 1.0 - smoothstep(-0.25, 0.22, max(q.x, q.y));
	float dark = max(max(a, b), under) * strength;
	// Not blend_mul: the Mobile renderer stores colours at half range, so multiplying by white darkens.
	ALBEDO = shadow_tint;
	ALPHA = dark * mix(0.52, 0.72, under);
}
