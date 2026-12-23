class_name Materials
## The few materials everything shares, and the light of each season.

## The autumn sun. Low, so shadows are long. Each look keeps one direction for both seasons.
const SUN := Vector3(0.62, 0.42, 0.66)
const SUNS := {&"autumn": SUN, &"coast": Vector3(0.50, 0.53, 0.68), &"canyon": Vector3(0.70, 0.40, 0.59)}

## [sun colour, power, sky light, power, ground light, power, fog, fog towards the sun, fog shape, car shadow tint]
const LIGHT := {
	&"autumn": [
		["ffdcaa", 1.0, "bdbcdc", 0.68, "a5707a", 0.42, "f0bd98", "ffe2ae", Vector4(40.0, 1.0 / 420.0, 0.006, 0.94), "33243d"],
		["ffe1c4", 0.62, "b4c4ee", 0.72, "a9a6d0", 0.52, "cdd0ea", "ffe6d6", Vector4(30.0, 1.0 / 330.0, 0.006, 0.96), "46548f"],
	],
	&"coast": [
		["fff0d0", 1.02, "b4d6f0", 0.74, "8f9a80", 0.44, "bfe0de", "f6efd2", Vector4(70.0, 1.0 / 640.0, 0.006, 0.9), "23385a"],
		["ffe8d0", 0.66, "b0cdec", 0.74, "9fb0c8", 0.52, "c6dbe6", "f8e8da", Vector4(45.0, 1.0 / 460.0, 0.006, 0.93), "3c5680"],
	],
	&"canyon": [
		["ffae6e", 1.15, "a89ce8", 0.88, "a05c8a", 0.52, "d68f98", "ffbc84", Vector4(45.0, 1.0 / 500.0, 0.004, 0.9), "3a2258"],
		["ffc29c", 0.82, "b8b2ee", 0.85, "a890c4", 0.6, "ccb0d2", "ffd2c2", Vector4(35.0, 1.0 / 400.0, 0.005, 0.93), "4a3c80"],
	],
}

static var _cache := {}
static var _sun := SUN


## Sun of the look applied last.
static func sun_direction() -> Vector3:
	return _sun.normalized()


static func world() -> ShaderMaterial:
	return _shared("world")


static func ground() -> ShaderMaterial:
	return _shared("ground")


static func cockpit() -> ShaderMaterial:
	return _shared("cockpit")


static func car_shadow() -> ShaderMaterial:
	return _shared("car_shadow")


static func sky() -> ShaderMaterial:
	var m := _shared("sky")
	# It writes no depth, so it is drawn with the see-through things: after all solid ones, so that only the sky one
	# can see is shaded, and before every other see-through one, or it would paint over menus seen against it.
	m.render_priority = -100
	return m


static func water() -> ShaderMaterial:
	return _shared("water")


static func _shared(name: String) -> ShaderMaterial:
	if not _cache.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % name)
		_cache[name] = m
	return _cache[name]


## Shorthand for the autumn look.
static func apply_season(winter: bool) -> void:
	apply_look(&"autumn", winter)


## Sets palette, sun, light, fog and sky for a track's look in one season.
static func apply_look(look: StringName, winter: bool) -> void:
	if not LIGHT.has(look):
		look = &"autumn"
	_sun = SUNS[look]
	var v: Array = LIGHT[look][1 if winter else 0]
	var g := func(name: StringName, value: Variant) -> void: RenderingServer.global_shader_parameter_set(name, value)
	var linear := func(html: String, power: float) -> Vector3:
		var c := Color.html(html).srgb_to_linear()
		return Vector3(c.r, c.g, c.b) * power
	g.call(&"palette", Palette.texture(winter, look))
	g.call(&"sun_direction", sun_direction())
	g.call(&"sun_colour", linear.call(v[0], v[1]))
	g.call(&"sky_light", linear.call(v[2], v[3]))
	g.call(&"ground_light", linear.call(v[4], v[5]))
	g.call(&"fog_colour", linear.call(v[6], 1.0))
	g.call(&"fog_sun_colour", linear.call(v[7], 1.0))
	g.call(&"fog_shape", v[8])
	var paint := func(name: StringName, shade: float) -> Color: return Palette.colour(name, shade, winter, look)
	var s := sky()
	s.set_shader_parameter("low", paint.call(&"sky_low", 0.7))
	s.set_shader_parameter("middle", (paint.call(&"sky_low", 0.15) as Color).lerp(paint.call(&"sky_high", 0.9), 0.5))
	s.set_shader_parameter("high", paint.call(&"sky_high", 0.25))
	s.set_shader_parameter("disc", paint.call(&"sun", 0.9))
	car_shadow().set_shader_parameter("shadow_tint", Color.html(v[9]))
