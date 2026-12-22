// Tyre marks: lit and shadowed exactly like ground.gdshader. Each instance is one piece of a strip, its
// custom x is the kind, which picks the colours.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

uniform sampler2D shadow_map : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float shadow_size = 512.0;
uniform vec2 centre_uv[10];
uniform vec2 edge_uv[10];
uniform vec2 ground_uv[10];

varying vec3 v_colour;
varying vec3 v_ambient;
varying vec3 v_sun;
varying vec4 v_fog;
varying vec2 v_map;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 middle = (MODEL_MATRIX * vec4(0.0, 0.0, VERTEX.z, 1.0)).xyz;
	vec3 opposite = (MODEL_MATRIX * vec4(-VERTEX.x, -VERTEX.y, VERTEX.z, 1.0)).xyz;
	mat4 see = PROJECTION_MATRIX * VIEW_MATRIX;
	// Width on screen, pixels.
	vec4 a = see * vec4(world, 1.0);
	vec4 b = see * vec4(opposite, 1.0);
	float wide = length((a.xy / max(a.w, 0.1) - b.xy / max(b.w, 0.1)) * VIEWPORT_SIZE * 0.5);
	// The edge vertices of the middle strip sit at 0.6 of the width.
	wide /= max(abs(VERTEX.x + VERTEX.y), 0.01);

	// The lips lie under the middle of every other piece, where rear wheels run over the front ones' marks.
	world.y -= UV.x * 0.004;

	int kind = int(INSTANCE_CUSTOM.x + 0.5);
	vec3 centre = texture(palette, centre_uv[kind]).rgb;
	vec3 colour = UV.x > 0.5 ? texture(palette, edge_uv[kind]).rgb : centre;
	// A pale lip thinner than a pixel would sparkle, so it goes first.
	colour = mix(centre, colour, smoothstep(5.0, 9.0, wide));
	// Then the mark melts into the ground, and is gone before it can shimmer.
	float there = smoothstep(0.7, 2.2, wide);
	v_colour = mix(texture(palette, ground_uv[kind]).rgb, colour, there);
	if (there <= 0.0) {
		world = middle;
	}

	vec3 normal = normalize(cross(MODEL_MATRIX[2].xyz, MODEL_MATRIX[0].xyz));
	normal *= sign(normal.y);
	v_ambient = ambient_at(normal);
	v_sun = sun_colour * sun_at(normal);
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
	v_map = world.xz / shadow_size + 0.5;
	// Pulled a hair towards the eye: the same place on screen, but never fighting the road far away.
	POSITION = see * vec4(mix(world, CAMERA_POSITION_WORLD, 0.0012), 1.0);
}

void fragment() {
	vec2 baked = texture(shadow_map, v_map).rg;
	vec3 light = (v_ambient + v_sun * baked.r) * baked.g;
	ALBEDO = mix(v_colour * light, v_fog.rgb, v_fog.a);
}
