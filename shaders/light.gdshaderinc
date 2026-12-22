// Shared light model. Everything is worked out per vertex: one low sun, sky and ground bounce, coloured fog.
global uniform vec3 sun_direction;
global uniform vec3 sun_colour;
global uniform vec3 sky_light;
global uniform vec3 ground_light;
global uniform vec3 fog_colour;
global uniform vec3 fog_sun_colour;
// x = start, y = 1 / range, z = height falloff, w = strongest
global uniform vec4 fog_shape;
global uniform sampler2D palette : source_color, filter_linear, repeat_disable;

vec3 ambient_at(vec3 normal) {
	return mix(ground_light, sky_light, normal.y * 0.5 + 0.5);
}

float sun_at(vec3 normal) {
	// A little wrap keeps shaded sides soft.
	return clamp((dot(normal, sun_direction) + 0.12) / 1.12, 0.0, 1.0);
}

vec4 fog_at(vec3 world, vec3 eye) {
	vec3 to = world - eye;
	float d = length(to);
	float a = clamp((d - fog_shape.x) * fog_shape.y, 0.0, 1.0);
	a = a * (2.0 - a) * exp(-max(world.y, 0.0) * fog_shape.z);
	float glow = pow(clamp(dot(to / max(d, 0.001), sun_direction), 0.0, 1.0), 6.0);
	return vec4(mix(fog_colour, fog_sun_colour, glow), a * fog_shape.w);
}
