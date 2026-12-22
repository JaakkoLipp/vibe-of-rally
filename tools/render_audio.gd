extends SceneTree
## Renders the player's engine sound offline with the game's mixing maths, to check it by analysis.
## godot --headless --xr-mode off -s res://tools/render_audio.gd -- <out dir> [car]
## Writes <car>_drive.wav (idle, sweep, limiter-free hold, lift, shift), <car>_sweep_on/off.wav,
## every loop and every other sound.

const RATE := Synth.RATE
const BLOCK := 64

var _on: Array[PackedFloat32Array] = []
var _off: Array[PackedFloat32Array] = []
var _cycles := 0.0
var _spec: CarSpec


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if args.size() > 0 else "user://audio"
	var car_name := args[1] if args.size() > 1 else "coupe"
	DirAccess.make_dir_recursive_absolute(dir)
	_spec = load("res://data/cars/%s.tres" % car_name)
	var start := Time.get_ticks_usec()
	var loops := Synth.engine_set(_spec)
	var engine_ms := (Time.get_ticks_usec() - start) / 1000.0
	var names: Array[StringName] = [&"turbo", &"squeal", &"gravel", &"snow", &"wind", &"grind", &"starter",
			&"click", &"thump", &"beep_low", &"beep_high", &"tick", &"confirm", &"dump"]
	for n in names:
		Synth.sound(n)
	var all_ms := (Time.get_ticks_usec() - start) / 1000.0
	print("generated: engine %.0f ms, everything %.0f ms" % [engine_ms, all_ms])

	for band in Synth.BANDS.size():
		var on: AudioStreamWAV = loops["on"][band]
		var off: AudioStreamWAV = loops["off"][band]
		on.save_to_wav("%s/%s_on%d.wav" % [dir, car_name, band])
		off.save_to_wav("%s/%s_off%d.wav" % [dir, car_name, band])
		_on.append(Synth.samples(on))
		_off.append(Synth.samples(off))
	for n in names:
		Synth.sound(n).save_to_wav("%s/%s.wav" % [dir, n])

	var idle := _spec.idle_rpm
	var top := _spec.redline
	# Each row: seconds, rpm from, rpm to, throttle.
	_render("%s/%s_drive.wav" % [dir, car_name], [
		[2.0, idle, idle, 0.0], [5.0, idle, top, 1.0], [0.5, top, top, 1.0], [2.5, top, 2500.0, 0.0],
		[2.0, 2500.0, top - 300.0, 1.0], [0.15, top - 300.0, 5000.0, 0.1], [2.0, 5000.0, top, 1.0],
		[1.5, top, idle, 0.0]])
	_cycles = 0.0
	_render("%s/%s_sweep_on.wav" % [dir, car_name], [[12.0, idle, top, 1.0]])
	_cycles = 0.0
	_render("%s/%s_sweep_off.wav" % [dir, car_name], [[12.0, idle, top, 0.0]])
	quit()


func _render(path: String, parts: Array) -> void:
	var out := PackedByteArray()
	var throttle: float = parts[0][3]
	for part in parts:
		var blocks := int(part[0] * RATE / BLOCK)
		for b in blocks:
			var rpm := lerpf(part[1], part[2], float(b) / blocks)
			throttle = move_toward(throttle, part[3], 9.0 * BLOCK / RATE)
			var at := out.size()
			out.resize(at + BLOCK * 2)
			var mix := _block(rpm, throttle)
			for i in BLOCK:
				out.encode_s16(at + i * 2, roundi(clampf(mix[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = out
	stream.save_to_wav(path)


func _block(rpm: float, throttle: float) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(BLOCK)
	var step := rpm / 120.0 / RATE
	var level := EngineMix.level(rpm, _spec.redline)
	for band in Synth.BANDS.size():
		var w := EngineMix.band_weight(rpm, band) * level
		if w <= 0.0:
			continue
		_add(mix, _on[band], band, w * EngineMix.on_weight(throttle), step)
		_add(mix, _off[band], band, w * EngineMix.off_weight(throttle), step)
	_cycles += step * BLOCK
	return mix


func _add(mix: PackedFloat32Array, loop: PackedFloat32Array, band: int, gain: float, step: float) -> void:
	var size := loop.size()
	var length := Synth.cycle_length(band)
	for i in BLOCK:
		var x := fposmod((_cycles + step * i) * length, size)
		var a := int(x)
		mix[i] += lerpf(loop[a], loop[(a + 1) % size], x - a) * gain
