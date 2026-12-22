// Dust, powder and stones. Every instance is born once and flies by itself from then on, so the CPU only
// writes new ones. Instance data: origin = birth place, basis x = start speed, basis y = (ground height,
// size in metres, lifetime), custom = (birth time, seed, palette u, palette v).
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled, fog_disabled, specular_disabled;

#include "light.gdshaderinc"

uniform sampler2D shadow_map : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float shadow_size = 512.0;
// Air drag, 1/s, and vertical pull, m/s2 (positive lifts).
uniform float drag = 2.6;
uniform float pull = 0.5;
// 1 = a puff that swells and shrinks, 0 = a stone that keeps its size and tumbles.
uniform float puff = 1.0;

instance uniform float clock = 0.0;

varying vec3 v_colour;
varying vec4 v_fog;

void vertex() {
	float age = clock - INSTANCE_CUSTOM.x;
	float ground = MODEL_MATRIX[1].x;
	float size = MODEL_MATRIX[1].y;
	float life = MODEL_MATRIX[1].z;
	float seed = INSTANCE_CUSTOM.y;
	float t = clamp(age / max(life, 0.01), 0.0, 1.0);

	vec3 velocity = MODEL_MATRIX[0].xyz;
	float slowed = (1.0 - exp(-drag * age)) / drag;
	vec3 centre = MODEL_MATRIX[3].xyz + velocity * slowed;
	centre.y += 0.5 * pull * age * age;

	float grow = mix(1.0, 0.25 + 0.75 * (1.0 - exp(-age * 3.0)) + 0.55 * t, puff);
	float radius = size * grow * (1.0 - smoothstep(mix(0.75, 0.45, puff), 1.0, t));
	if (age < 0.0 || age >= life) {
		radius = 0.0;
	}
	// Never a wall right in front of the eyes.
	float away = distance(centre, CAMERA_POSITION_WORLD);
	radius *= smoothstep(0.8, mix(2.0, 7.0, puff), away);
	// Dust rests on the ground instead of sinking into it; a stone that lands stays there.
	centre.y = max(centre.y, ground + radius * 0.45 * puff + 0.02);

	// Turned about two axes, so no two look alike.
	float a = seed * 6.283 + age * mix(14.0, 0.8, puff);
	float c = seed * 17.0 + age * mix(9.0, 0.5, puff);
	mat3 turn = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)))
			* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(c), sin(c)), vec3(0.0, -sin(c), cos(c)));
	vec3 normal = turn * NORMAL;
	vec3 world = centre + turn * VERTEX * radius * vec3(1.0, mix(1.0, 0.72, puff), 1.0);

	// Stones are lit like anything solid. Dust is lit nearly flat, as light goes through it: only its top is a
	// little brighter and its thin rim paler, so the facets melt together instead of reading as rock.
	float lit = textureLod(shadow_map, centre.xz / shadow_size + 0.5, 0.0).r;
	vec3 colour = textureLod(palette, INSTANCE_CUSTOM.zw, 0.0).rgb;
	vec3 solid = ambient_at(normal) + sun_colour * sun_at(normal) * lit;
	float facing = sun_at(vec3(0.0, 1.0, 0.0));
	float high = clamp(normal.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 soft = (ambient_at(vec3(0.0, 1.0, 0.0)) + sun_colour * facing * lit) * mix(0.82, 1.14, high);
	soft += sun_colour * sun_at(normal) * lit * 0.14;
	float rim = 1.0 - abs(dot(normal, normalize(CAMERA_POSITION_WORLD - world)));
	soft *= 1.0 + 0.16 * rim * rim;
	v_colour = colour * mix(solid, soft, puff);
	v_fog = fog_at(world, CAMERA_POSITION_WORLD);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	ALBEDO = mix(v_colour, v_fog.rgb, v_fog.a);
}
