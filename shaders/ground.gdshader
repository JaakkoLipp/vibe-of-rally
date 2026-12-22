// Road and terrain. The baked shadow map holds r = sun (1 = lit), g = occlusion near trees and walls.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

uniform sampler2D shadow_map : filter_linear_mipmap, repeat_disable, hint_default_white;
// Side of the square the shadow map covers, metres, centred on the origin.
uniform float shadow_size = 512.0;

varying vec3 v_ambient;
varying vec3 v_sun;
varying vec4 v_fog;
varying vec2 v_map;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_ambient = ambient_at(normal) * COLOR.r;
	v_sun = sun_colour * sun_at(normal) * COLOR.r;
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
	v_map = world.xz / shadow_size + 0.5;
}

void fragment() {
	vec2 baked = texture(shadow_map, v_map).rg;
	vec3 light = (v_ambient + v_sun * baked.r) * baked.g;
	ALBEDO = mix(texture(palette, UV).rgb * light, v_fog.rgb, v_fog.a);
}
