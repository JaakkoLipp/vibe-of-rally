class_name Materials
## The few materials everything shares, and the light of each season.

## Low sun: long shadows. Same direction in both seasons so one shadow bake fits both.
const SUN := Vector3(0.62, 0.42, 0.66)

static var _cache := {}


static func sun_direction() -> Vector3:
	return SUN.normalized()


static func world() -> ShaderMaterial:
	return _shared("world")


static func ground() -> ShaderMaterial:
	return _shared("ground")


static func cockpit() -> ShaderMaterial:
	return _shared("cockpit")


static func car_shadow() -> ShaderMaterial:
	return _shared("car_shadow")


static func sky() -> ShaderMaterial:
	return _shared("sky")


static func _shared(name: String) -> ShaderMaterial:
	if not _cache.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % name)
		_cache[name] = m
	return _cache[name]


## Sets palette, light and fog for a season.
static func apply_season(winter: bool) -> void:
	var g := func(name: StringName, value: Variant) -> void: RenderingServer.global_shader_parameter_set(name, value)
	g.call(&"palette", Palette.texture(winter))
	g.call(&"sun_direction", sun_direction())
	var linear := func(html: String, power: float) -> Vector3:
		var c := Color.html(html).srgb_to_linear()
		return Vector3(c.r, c.g, c.b) * power
	if winter:
		g.call(&"sun_colour", linear.call("ffe1c4", 0.62))
		g.call(&"sky_light", linear.call("b4c4ee", 0.72))
		g.call(&"ground_light", linear.call("a9a6d0", 0.52))
		g.call(&"fog_colour", linear.call("cdd0ea", 1.0))
		g.call(&"fog_sun_colour", linear.call("ffe6d6", 1.0))
		g.call(&"fog_shape", Vector4(30.0, 1.0 / 330.0, 0.006, 0.96))
	else:
		g.call(&"sun_colour", linear.call("ffdcaa", 1.0))
		g.call(&"sky_light", linear.call("bdbcdc", 0.68))
		g.call(&"ground_light", linear.call("a5707a", 0.42))
		g.call(&"fog_colour", linear.call("f0bd98", 1.0))
		g.call(&"fog_sun_colour", linear.call("ffe2ae", 1.0))
		g.call(&"fog_shape", Vector4(40.0, 1.0 / 420.0, 0.006, 0.94))
	var s := sky()
	s.set_shader_parameter("low", Palette.colour("sky_low", 0.7, winter))
	s.set_shader_parameter("middle", Palette.colour("sky_low", 0.15, winter).lerp(Palette.colour("sky_high", 0.9, winter), 0.5))
	s.set_shader_parameter("high", Palette.colour("sky_high", 0.25, winter))
	s.set_shader_parameter("disc", Palette.colour("sun", 0.9, winter))
	car_shadow().set_shader_parameter("shadow_tint", Color.html("46548f") if winter else Color.html("33243d"))
