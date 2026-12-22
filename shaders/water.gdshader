// Calm opaque sea and its foam: flat palette bands, a slow low swell, a few drifting glints.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

varying vec3 v_light;
varying vec4 v_fog;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float a = world.x * 0.19 + world.z * 0.07 + TIME * 0.75;
	float b = world.z * 0.16 - world.x * 0.05 + TIME * 0.55;
	float swell = sin(a) + sin(b);
	VERTEX.y += swell * 0.055;
	// The slope of the swell tilts the light a little, which is all the sparkle a calm sea needs.
	vec3 normal = normalize(vec3(-(cos(a) * 0.19 - cos(b) * 0.05) * 0.5, 1.0, -(cos(a) * 0.07 + cos(b) * 0.16) * 0.5));
	v_light = ambient_at(vec3(0.0, 1.0, 0.0)) + sun_colour * (sun_at(normal) * 0.75 + 0.06 * swell);
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
}

void fragment() {
	ALBEDO = mix(texture(palette, UV).rgb * v_light, v_fog.rgb, v_fog.a);
}
