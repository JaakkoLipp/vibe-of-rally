// The player's cockpit. Sunlight comes in only through the windows: each pixel looks along the sun and checks
// where that ray leaves the cabin. Sun patches wander over the dash as the car turns, without a shadow map.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

uniform mat4 to_car = mat4(1.0);
uniform vec3 sun_in_car = vec3(0.4, 0.5, -0.7);
uniform float shade = 0.0;
// Cabin: x = half width at the glass, y = sill of the glass, z = top of the glass, w = z of the B pillar.
uniform vec4 cabin = vec4(0.66, 0.86, 1.20, 0.55);
// Windscreen base z, windscreen top z, rear glass top z, rear glass base z.
uniform vec4 glass = vec4(-0.85, -0.30, 0.95, 1.35);

varying vec3 v_ambient;
varying vec3 v_sun;
varying vec3 v_car;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_car = (to_car * vec4(world, 1.0)).xyz;
	// Inside, light comes from the windows: less from above, more from the sides and front.
	vec3 room = mix(ground_light, sky_light, 0.62 + 0.26 * normal.y) * 1.25;
	v_ambient = mix(room * mix(0.25, 1.0, COLOR.r), vec3(1.0), COLOR.g);
	v_sun = sun_colour * sun_at(normal) * (1.0 - shade) * (1.0 - COLOR.g);
}

float band(float value, float low, float high, float soft) {
	return smoothstep(low - soft, low + soft, value) * (1.0 - smoothstep(high - soft, high + soft, value));
}

float through_windows(vec3 p, vec3 s) {
	float up = max(s.y, 0.02);
	float t_roof = (cabin.z + 0.02 - p.y) / up;
	// Side glass.
	float t_side = (sign(s.x) * cabin.x - p.x) / (abs(s.x) < 0.001 ? 0.001 : s.x);
	vec3 a = p + s * t_side;
	float side = band(a.y, cabin.y, cabin.z, 0.012) * band(a.z, glass.x + 0.12, glass.w - 0.1, 0.02)
			* smoothstep(0.03, 0.05, abs(a.z - cabin.w));
	// Windscreen or rear glass: a leaning plane z = z0 + (y - sill) * lean.
	bool front = s.z < 0.0;
	float z0 = front ? glass.x : glass.w;
	float lean = ((front ? glass.y : glass.z) - z0) / (cabin.z - cabin.y);
	float t_end = (z0 + (p.y - cabin.y) * lean - p.z) / (s.z - s.y * lean + (front ? -0.001 : 0.001));
	vec3 b = p + s * t_end;
	float end = band(b.y, cabin.y, cabin.z, 0.012) * (1.0 - smoothstep(cabin.x - 0.07, cabin.x - 0.045, abs(b.x)));
	bool by_side = t_side < t_end || t_end < 0.0;
	float first = by_side ? t_side : t_end;
	return t_roof < first ? 0.0 : (by_side ? side : end);
}

void fragment() {
	float sun = through_windows(v_car, sun_in_car);
	ALBEDO = texture(palette, UV).rgb * (v_ambient + v_sun * sun);
}
