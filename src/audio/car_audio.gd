class_name CarAudio
extends Node3D
## Everything one car makes audible. The player's car is heard from inside; the others are
## cheap point sources that go quiet (and stop) with distance.

const CABIN_BUS := &"Cabin"
## Opponents are not heard beyond this, and come back a little inside it.
const FAR := 90.0
const NEAR_AGAIN := 85.0
const SILENT := 0.002
## Engine cycles after which all three band loops (13, 26 and 42 cycles) start together again.
const PHASE_WRAP := 546.0

var car: Car
var controls: CockpitControls
var is_player := false

var _rpm := 0.0
var _throttle := 0.0
var _lift := 0.0
var _limiter := 0.0
var _cycles := 0.0
var _boost_before := 0.0
var _throttle_before := 0.0
var _velocity_before := Vector3.ZERO
var _thump_wait := 0.0
var _dump_wait := 0.0
var _far := false
var _turbo := false

var _engine_on: Array[Node] = []
var _engine_off: Array[Node] = []
var _voices: Array[Node] = []
## Per axle for the player, one for the whole car otherwise.
var _squeal: Array[AudioStreamPlayer3D] = []
var _loose: Array[AudioStreamPlayer3D] = []
var _wind: Node
var _whistle: Node
var _grind: Node
var _starter: Node
var _click: Node
var _thump: Node
var _dump: Node


static func ensure_cabin_bus() -> void:
	if AudioServer.get_bus_index(CABIN_BUS) >= 0:
		return
	var at := AudioServer.bus_count
	AudioServer.add_bus(at)
	AudioServer.set_bus_name(at, CABIN_BUS)
	AudioServer.set_bus_send(at, &"Master")
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = 4200.0
	filter.resonance = 0.6
	AudioServer.add_bus_effect(at, filter)


func setup(for_car: Car, cockpit: CockpitControls, player: bool) -> void:
	car = for_car
	controls = cockpit
	is_player = player
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for child in get_children():
		child.free()
	_engine_on.clear()
	_engine_off.clear()
	_voices.clear()
	_squeal.clear()
	_loose.clear()
	_turbo = car.spec.off_boost < 1.0
	_rpm = car.rpm
	_velocity_before = car.linear_velocity
	var loops := Synth.engine_set(car.spec)
	var on: Array[AudioStreamWAV] = loops["on"]
	var off: Array[AudioStreamWAV] = loops["off"]
	# The tires swap these in while driving. Making one then would cost several frames.
	for n: StringName in [&"squeal", &"gravel", &"snow"]:
		Synth.sound(n)
	if is_player:
		ensure_cabin_bus()
		for band in on.size():
			_engine_on.append(_flat(on[band], CABIN_BUS))
			_engine_off.append(_flat(off[band], CABIN_BUS))
		for z: float in [-0.5, 0.5]:
			var at := Vector3(0.0, 0.2, z * car.spec.wheelbase)
			_squeal.append(_point(Synth.sound(&"squeal"), at))
			_loose.append(_point(Synth.sound(&"gravel"), at))
		_wind = _flat(Synth.sound(&"wind"), &"Master")
		_grind = _flat(Synth.sound(&"grind"), CABIN_BUS)
		_starter = _flat(Synth.sound(&"starter"), CABIN_BUS)
		_click = _flat(Synth.sound(&"click"), &"Master")
		_thump = _flat(Synth.sound(&"thump"), CABIN_BUS)
		if _turbo:
			_whistle = _flat(Synth.sound(&"turbo"), CABIN_BUS)
			_dump = _flat(Synth.sound(&"dump"), CABIN_BUS)
		if not car.gear_changed.is_connected(_on_gear_changed):
			car.gear_changed.connect(_on_gear_changed)
	else:
		# Two engine voices (the bands being crossfaded) and one for the tires.
		for band in on.size():
			_engine_on.append(_point(on[band], Vector3(0.0, 0.5, 0.0)))
		_squeal.append(_point(Synth.sound(&"squeal"), Vector3(0.0, 0.2, 0.0)))


## Looping voices that are sounding right now. One-shots end by themselves and do not count.
func active_voices() -> int:
	var n := 0
	for v in _voices:
		var stream: AudioStreamWAV = v.get(&"stream")
		if v.get(&"playing") and stream.loop_mode != AudioStreamWAV.LOOP_DISABLED:
			n += 1
	return n


func _process(dt: float) -> void:
	if car == null or not is_instance_valid(car) or not car.is_inside_tree():
		return
	global_transform = car.get_global_transform_interpolated()
	if not is_player and _out_of_range():
		return
	_engine(dt)
	_tires()
	if is_player:
		_extras(dt)


func _out_of_range() -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var d := camera.global_position.distance_to(global_position)
	var far := d > (NEAR_AGAIN if _far else FAR)
	if far and not _far:
		for v in _voices:
			v.call(&"stop")
	_far = far
	return far


func _engine(dt: float) -> void:
	var engine := car.engine
	_rpm = lerpf(_rpm, car.rpm, 1.0 - exp(-dt * 30.0))
	_lift = maxf(0.0, _lift - dt)
	var want := 0.0 if _lift > 0.0 or not engine.running else car.input.throttle
	_throttle = move_toward(_throttle, want, dt * 9.0)
	_cycles = fposmod(_cycles + _rpm / 120.0 * dt, PHASE_WRAP)

	var gain := EngineMix.level(_rpm, car.spec.redline)
	if not engine.running:
		# Spinning down, or turned over by the starter.
		gain *= clampf(_rpm / car.spec.idle_rpm, 0.0, 1.0) * 0.6
	var load_now := _throttle
	if engine.cutting:
		# The limiter stutters: spark on, spark off.
		_limiter = fposmod(_limiter + dt * 15.0, 1.0)
		if _limiter > 0.5:
			gain *= 0.45
			load_now = 0.0

	if is_player:
		# All six loops run together while the engine is heard: restarting one would put it
		# out of step with the others and the crossfades would beat.
		var on := EngineMix.on_weight(load_now) * gain
		var off := EngineMix.off_weight(load_now) * gain
		var floor_gain := SILENT if gain >= SILENT else 0.0
		for band in _engine_on.size():
			var w := EngineMix.band_weight(_rpm, band)
			var p := EngineMix.pitch(_rpm, band)
			_drive_voice(_engine_on[band], maxf(w * on, floor_gain), p)
			_drive_voice(_engine_off[band], maxf(w * off, floor_gain), p)
	else:
		var loudness := gain * lerpf(0.6, 1.0, load_now)
		for band in _engine_on.size():
			_drive_voice(_engine_on[band], EngineMix.band_weight(_rpm, band) * loudness, EngineMix.pitch(_rpm, band))


func _tires() -> void:
	var axles := _squeal.size()
	for axle in axles:
		var squeal := 0.0
		var loose := 0.0
		var snow := false
		var from := axle * 2
		var to := from + 2 if axles == 2 else 4
		for i in range(from, to):
			var w: WheelState = car.wheels[i]
			if not w.grounded or w.surface == null:
				continue
			var weight := clampf(w.load_n / (car.spec.mass * 2.5), 0.0, 1.2)
			var sliding := clampf((w.slip_norm - 0.85) * 0.9, 0.0, 1.0) * clampf((w.slide - 0.6) / 4.0, 0.0, 1.0)
			var id := w.surface.id
			if id == &"tarmac" or id == &"curb":
				squeal = maxf(squeal, sliding * weight)
			else:
				var rolling := clampf(car.linear_velocity.length() / 35.0, 0.0, 1.0)
				loose = maxf(loose, (rolling * 0.5 + sliding * 0.7) * weight)
				snow = snow or id == &"snow" or id == &"deep_snow"
		var pace := clampf(car.linear_velocity.length() / 30.0, 0.0, 1.0)
		if is_player:
			_drive_voice(_squeal[axle], squeal * 0.55, 0.85 + 0.25 * pace)
			_swap(_loose[axle], &"snow" if snow else &"gravel")
			_drive_voice(_loose[axle], loose * 0.8, 0.7 + 0.5 * pace)
		elif loose > squeal:
			_swap(_squeal[axle], &"snow" if snow else &"gravel")
			_drive_voice(_squeal[axle], loose * 0.8, 0.7 + 0.5 * pace)
		else:
			if squeal > SILENT:
				_swap(_squeal[axle], &"squeal")
			_drive_voice(_squeal[axle], squeal * 0.7, 0.85 + 0.25 * pace)


func _extras(dt: float) -> void:
	var speed := car.linear_velocity.length()
	var air := clampf(speed / 55.0, 0.0, 1.0)
	_drive_voice(_wind, air * air * 0.5, 0.7 + 0.6 * air)

	var grinding: bool = car.grinding or (controls != null and controls.get("grinding") == true)
	_drive_voice(_grind, 0.6 if grinding else 0.0, clampf(0.7 + _rpm / 9000.0, 0.7, 1.4))
	_drive_voice(_starter, 0.6 if car.starting > 0.0 and not car.engine.running else 0.0, 1.0)

	_thump_wait = maxf(0.0, _thump_wait - dt)
	# A sudden change of velocity is a hit. A reset to rest is not.
	var jolt := (car.linear_velocity - _velocity_before).length()
	_velocity_before = car.linear_velocity
	var bump := 0.0
	for w in car.wheels:
		bump = maxf(bump, w.bump_speed)
	var hit := maxf((jolt - 1.5) / 5.0 if car.linear_velocity != Vector3.ZERO else 0.0, (bump - 1.4) / 3.0)
	if hit > 0.05 and _thump_wait <= 0.0:
		_thump_wait = 0.18
		_shot(_thump, clampf(hit, 0.15, 1.0), 1.0)

	if not _turbo:
		return
	var boost := car.engine.boost if car.engine.running else 0.0
	_drive_voice(_whistle, boost * boost * 0.16, 0.55 + 0.35 * boost + 0.35 * _rpm / car.spec.redline)
	_dump_wait = maxf(0.0, _dump_wait - dt)
	var throttle := 0.0 if _lift > 0.0 else car.input.throttle
	if throttle < 0.2 and _throttle_before >= 0.2:
		if _boost_before > 0.45 and _dump_wait <= 0.0:
			_dump_wait = 0.4
			_shot(_dump, _boost_before * 0.6, 1.0)
	# Only remember the boost while on the throttle: it falls fast after a lift.
	if throttle >= 0.2:
		_boost_before = boost
	_throttle_before = throttle


func _on_gear_changed(_gear: int) -> void:
	_shot(_click, 0.55, 1.0 if _gear != 0 else 0.85)
	if car.input.auto_clutch:
		_lift = car.spec.shift_time * 0.5


func _flat(stream: AudioStreamWAV, bus: StringName) -> AudioStreamPlayer:
	var v := AudioStreamPlayer.new()
	v.stream = stream
	v.bus = bus
	_register(v)
	return v


func _point(stream: AudioStreamWAV, at: Vector3) -> AudioStreamPlayer3D:
	var v := AudioStreamPlayer3D.new()
	v.stream = stream
	v.position = at
	v.unit_size = 4.0 if is_player else 9.0
	v.max_distance = 0.0 if is_player else FAR
	v.max_db = 0.0
	v.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_register(v)
	return v


func _register(v: Node) -> void:
	add_child(v)
	_voices.append(v)


## Changes what a tire voice plays, only when it has to.
func _swap(v: AudioStreamPlayer3D, name: StringName) -> void:
	var stream := Synth.sound(name)
	if v.stream != stream:
		v.stop()
		v.stream = stream


## Sets a looping voice; one that cannot be heard is stopped. Works on both player types.
func _drive_voice(v: Node, gain: float, pitch: float) -> void:
	if gain < SILENT:
		if v.get(&"playing"):
			v.call(&"stop")
		return
	v.set(&"volume_db", linear_to_db(gain))
	v.set(&"pitch_scale", clampf(pitch, 0.05, 4.0))
	if not v.get(&"playing"):
		var from := 0.0
		var band := _band_of(v)
		if band >= 0:
			# Join at the same crank angle as the loops already running.
			var stream: AudioStreamWAV = v.get(&"stream")
			var loop_cycles := roundf(stream.get_length() * Synth.RATE / Synth.cycle_length(band))
			from = fposmod(_cycles, loop_cycles) * Synth.cycle_length(band) / Synth.RATE
		v.call(&"play", from)


func _band_of(v: Node) -> int:
	var band := _engine_on.find(v)
	return band if band >= 0 else _engine_off.find(v)


func _shot(v: Node, gain: float, pitch: float) -> void:
	v.set(&"volume_db", linear_to_db(gain))
	v.set(&"pitch_scale", pitch)
	v.call(&"play")
