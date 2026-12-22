// Cars, trees, stones, buildings. Vertex colour: r = occlusion, g = glow.
// MultiMesh instances: colour.r darkens (baked tree shadow), custom.x shifts the palette shade.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

// 0 = in the sun, 1 = in a baked shadow. Set per car every frame.
instance uniform float shade = 0.0;

varying vec3 v_light;
varying vec4 v_fog;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	UV.x = clamp(UV.x + INSTANCE_CUSTOM.x, 0.03, 0.97);
	vec3 lit = (ambient_at(normal) + sun_colour * sun_at(normal) * (1.0 - shade)) * COLOR.r;
	v_light = mix(lit, vec3(1.0), COLOR.g);
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
}

void fragment() {
	ALBEDO = mix(texture(palette, UV).rgb * v_light, v_fog.rgb, v_fog.a);
}
