// Inside of a dome that follows the camera. A vertical gradient with a soft low sun.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, ambient_light_disabled, fog_disabled;

#include "light.gdshaderinc"

uniform vec3 low : source_color = vec3(0.97, 0.80, 0.62);
uniform vec3 middle : source_color = vec3(0.86, 0.80, 0.70);
uniform vec3 high : source_color = vec3(0.48, 0.66, 0.72);
uniform vec3 disc : source_color = vec3(1.0, 0.95, 0.82);

varying vec3 v_dir;

void vertex() {
	v_dir = VERTEX;
	// Put the dome on the far plane (reversed depth).
	vec4 clip = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX * 100.0, 1.0);
	POSITION = vec4(clip.xy, clip.w * 0.000001, clip.w);
}

void fragment() {
	vec3 d = normalize(v_dir);
	float h = clamp(d.y, 0.0, 1.0);
	vec3 colour = mix(low, middle, smoothstep(0.0, 0.16, h));
	colour = mix(colour, high, smoothstep(0.10, 0.62, h));
	float s = dot(d, sun_direction);
	colour = mix(colour, fog_sun_colour, pow(clamp(s, 0.0, 1.0), 10.0) * 0.7);
	colour = mix(colour, disc, smoothstep(0.9975, 0.9982, s));
	ALBEDO = colour;
}
