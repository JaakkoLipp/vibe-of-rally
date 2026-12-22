class_name Synth
## All sound in the game, generated in code as looping or one-shot 16 bit mono streams.
## Streams are cached, because up to six identical cars play at once.

const RATE := 32000
## Nominal engine speed of each rpm band. band_rpm() gives the exact figure.
const BANDS: Array[float] = [1800.0, 3800.0, 6200.0]
## Loudness of every engine loop, so crossfades between them never jump.
const ENGINE_RMS := 0.2
## -3 dBFS.
const PEAK := 0.708
const KNEE := 0.5

static var _engines: Dictionary = {}
static var _sounds: Dictionary = {}


## Samples in one engine cycle (two crank turns). Whole, so a loop can repeat it exactly.
static func cycle_length(band: int) -> int:
	return roundi(RATE * 120.0 / BANDS[band])


static func band_rpm(band: int) -> float:
	return RATE * 120.0 / cycle_length(band)


## Engine loops for one car type: {"on": Array[AudioStreamWAV], "off": Array[AudioStreamWAV]}, one per band.
static func engine_set(spec: CarSpec) -> Dictionary:
	var key := "%s/%d/%.2f/%.2f" % [spec.id, spec.cylinders, spec.sound_growl, spec.sound_pitch]
	if _engines.has(key):
		return _engines[key]
	var on: Array[AudioStreamWAV] = []
	var off: Array[AudioStreamWAV] = []
	for band in BANDS.size():
		on.append(_engine_loop(spec, band, 0))
		off.append(_engine_loop(spec, band, 1))
	var made := {"on": on, "off": off}
	_engines[key] = made
	return made


## Every other sound, by name: turbo, squeal, gravel, snow, wind, grind, starter (loops);
## click, thump, beep_low, beep_high, tick, confirm, dump (one-shots).
static func sound(name: StringName) -> AudioStreamWAV:
	if _sounds.has(name):
		return _sounds[name]
	var made: AudioStreamWAV
	match name:
		&"turbo": made = _turbo()
		&"squeal": made = _squeal()
		&"gravel": made = _loose(2600.0, 250.0, 260.0, 0.17)
		&"snow": made = _loose(1100.0, 150.0, 90.0, 0.11)
		&"wind": made = _wind()
		&"grind": made = _grind()
		&"starter": made = _starter()
		&"click": made = _click()
		&"thump": made = _thump()
		&"beep_low": made = _beep(523.25, 0.22)
		&"beep_high": made = _beep(1046.5, 0.55)
		&"tick": made = _beep(1760.0, 0.035)
		&"confirm": made = _confirm()
		&"dump": made = _dump()
		_:
			push_error("Synth: no sound called %s" % name)
			return null
	_sounds[name] = made
	return made


static func clear_cache() -> void:
	_engines.clear()
	_sounds.clear()


## The samples of a stream in -1..1, for tests and offline rendering.
static func samples(stream: AudioStreamWAV) -> PackedFloat32Array:
	var bytes := stream.data
	var out := PackedFloat32Array()
	out.resize(bytes.size() >> 1)
	for i in out.size():
		out[i] = bytes.decode_s16(i * 2) / 32767.0
	return out


# --- Engine ---

static func _engine_loop(spec: CarSpec, band: int, load_state: int) -> AudioStreamWAV:
	var length := cycle_length(band)
	var cycles := ceili(0.8 * band_rpm(band) / 120.0)
	var total := length * cycles
	var cycle := _engine_cycle(spec, band, load_state)
	var growl := clampf(spec.sound_growl, 0.0, 1.0)
	var cylinders := maxi(spec.cylinders, 1)
	var off := load_state == 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spec.id, band, load_state])

	# Noise that swells with each firing: intake hiss on load, exhaust rush when off it.
	var noise := _noise(total, rng)
	_lowpass(noise, (900.0 if off else 2400.0) * spec.sound_pitch)
	_highpass(noise, 120.0 if off else 350.0)
	var swell := PackedFloat32Array()
	swell.resize(length)
	for i in length:
		var c := 0.5 + 0.5 * cos(TAU * cylinders * i / length)
		swell[i] = 0.25 + 0.75 * c * c
	var rms := _rms(cycle)
	var hiss := rms * (0.45 if off else 0.3 + 0.25 * growl) / maxf(_rms(noise) * 0.63, 0.0001)
	var out := PackedFloat32Array()
	out.resize(total)
	for i in total:
		var j := i % length
		out[i] = cycle[j] + noise[i] * swell[j] * hiss

	if off:
		_burble(out, cylinders, length, rms * (1.6 + 1.2 * growl), rng)
	_level(out, ENGINE_RMS)
	return _stream(out, true)


## One engine cycle as a sum of half crank orders. Harmonic k sits at k * rpm / 120 Hz, so
## k = cylinders is the firing frequency; the rest comes from the cylinders not being quite equal.
static func _engine_cycle(spec: CarSpec, band: int, load_state: int) -> PackedFloat32Array:
	var length := cycle_length(band)
	var base := band_rpm(band) / 120.0
	var cylinders := maxi(spec.cylinders, 1)
	var growl := clampf(spec.sound_growl, 0.0, 1.0)
	var tone := spec.sound_pitch
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([spec.id, cylinders])
	var strength := PackedFloat32Array()
	var late := PackedFloat32Array()
	for c in cylinders:
		# Unequal pairs give the half orders that make an engine growl.
		var pair := 1.0 if (c >> 1) % 2 == 0 else -1.0
		strength.append(1.0 + rng.randf_range(-0.05, 0.05) + pair * growl * 0.28)
		late.append(rng.randf_range(-1.0, 1.0) * (0.004 + 0.012 * growl))
	var off := load_state == 1
	var cutoff := (750.0 if off else 2600.0 + band * 500.0) * tone
	var top := mini(int(minf(cutoff * 2.2, RATE * 0.4) / base), 220)

	var out := PackedFloat32Array()
	out.resize(length)
	for k in range(1, top + 1):
		var re := 0.0
		var im := 0.0
		for c in cylinders:
			var at := -TAU * k * (float(c) / cylinders + late[c])
			re += strength[c] * cos(at)
			im += strength[c] * sin(at)
		var f := k * base
		var order := float(k) / cylinders
		var amp := sqrt(re * re + im * im) / cylinders
		amp *= pow(order, -0.85) if order >= 1.0 else 0.5 + 0.7 * growl
		# Two exhaust resonances and a roll-off, so it stays round for an hour.
		amp *= 1.0 + 0.7 * _peak(f, 330.0 * tone, 140.0) + 0.5 * _peak(f, 1100.0 * tone, 350.0)
		var x := f / cutoff
		amp /= 1.0 + x * x * x
		amp *= f * f / (f * f + 900.0)
		if amp < 0.0005:
			continue
		# Quadrature between neighbouring bands and between load states keeps the power steady
		# while crossfading, because all loops run locked to the same crank angle.
		var phase := atan2(im, re) + 0.012 * k * k + band * PI * 0.5 \
				+ load_state * PI * 0.5 * (1.0 if k % 2 == 1 else -1.0)
		var step := TAU * k / length
		var turn := 2.0 * cos(step)
		var now := amp * sin(phase)
		var before := amp * sin(phase - step)
		for i in length:
			out[i] += now
			var next := turn * now - before
			before = now
			now = next
	return out


## Soft pops on the overrun, at random firings.
static func _burble(out: PackedFloat32Array, cylinders: int, length: int, size: float, rng: RandomNumberGenerator) -> void:
	var total := out.size()
	var spacing := float(length) / cylinders
	var firings := int(total / spacing)
	for n in firings:
		if rng.randf() > 0.14:
			continue
		var start := int(n * spacing)
		var amp := size * rng.randf_range(0.4, 1.0)
		var state := 0.0
		var env := 1.0
		for i in 320:
			state += 0.16 * (rng.randf_range(-1.0, 1.0) - state)
			env *= 0.987
			var at := (start + i) % total
			out[at] += state * env * amp * 2.5 * minf(1.0, i / 24.0)


static func _peak(f: float, centre: float, width: float) -> float:
	var x := (f - centre) / width
	return 1.0 / (1.0 + x * x)


# --- Other sounds ---

static func _turbo() -> AudioStreamWAV:
	var n := RATE
	var rng := _rng(1)
	var air := _noise(n, rng)
	_lowpass(air, 5200.0)
	_highpass(air, 2200.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var wobble := 0.35 * sin(TAU * 7.0 * t)
		out[i] = sin(TAU * 2400.0 * t + wobble) + 0.3 * sin(TAU * 3610.0 * t + wobble) + air[i] * 1.2
	_level(out, 0.18)
	return _stream(out, true)


static func _squeal() -> AudioStreamWAV:
	var n := RATE
	var rng := _rng(2)
	var hiss := _noise(n, rng)
	_lowpass(hiss, 2600.0)
	_highpass(hiss, 800.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		# Whole numbers of cycles in one second, so the loop closes.
		var bend := 2.2 * sin(TAU * 11.0 * t) + 1.3 * sin(TAU * 23.0 * t)
		var tone := sin(TAU * 820.0 * t + bend) + 0.45 * sin(TAU * 1640.0 * t + bend * 2.0) \
				+ 0.25 * sin(TAU * 947.0 * t - bend)
		out[i] = tone * (0.8 + 0.2 * sin(TAU * 5.0 * t)) + hiss[i] * 2.0
	_level(out, 0.18)
	return _stream(out, true)


## Loose surface: a low rush with stones (or packed snow) knocking on top.
static func _loose(high: float, low: float, grains: float, rms: float) -> AudioStreamWAV:
	var n := RATE * 3 / 2
	var rng := _rng(int(high))
	var out := _noise(n, rng)
	_lowpass(out, high * 0.35)
	_highpass(out, low * 0.5)
	for g in int(grains * 1.5):
		var at := rng.randi_range(0, n - 1)
		var amp := pow(rng.randf(), 3.0) * 2.5
		var env := 1.0
		for i in 90:
			out[(at + i) % n] += rng.randf_range(-1.0, 1.0) * env * amp
			env *= 0.95
	_lowpass(out, high)
	_highpass(out, low)
	_level(out, rms)
	return _stream(out, true)


static func _wind() -> AudioStreamWAV:
	var n := RATE * 2
	var rng := _rng(3)
	var out := _noise(n, rng)
	_lowpass(out, 700.0)
	_lowpass(out, 1400.0)
	_highpass(out, 80.0)
	for i in n:
		var t := float(i) / RATE
		out[i] *= 1.0 + 0.2 * sin(TAU * 0.5 * t) + 0.12 * sin(TAU * 2.5 * t)
	_level(out, 0.16)
	return _stream(out, true)


static func _grind() -> AudioStreamWAV:
	var n := RATE / 2
	var rng := _rng(4)
	var out := _noise(n, rng)
	_lowpass(out, 3800.0)
	_highpass(out, 500.0)
	for i in n:
		var t := float(i) / RATE
		var teeth := fposmod(t * 74.0, 1.0)
		out[i] = out[i] * (1.0 - teeth) * (1.0 - teeth) * 2.0 + 0.25 * (teeth - 0.5) + 0.15 * sin(TAU * 1310.0 * t)
	_level(out, 0.2)
	return _stream(out, true)


static func _starter() -> AudioStreamWAV:
	var n := RATE / 2
	var rng := _rng(5)
	var noise := _noise(n, rng)
	_lowpass(noise, 1500.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		# The motor labours once per compression.
		var load_now := 0.5 + 0.5 * sin(TAU * 8.0 * t)
		var whine := sin(TAU * 420.0 * t + 4.0 * sin(TAU * 8.0 * t)) + 0.4 * sin(TAU * 840.0 * t)
		out[i] = whine * (0.35 + 0.3 * load_now) + sin(TAU * 64.0 * t) * load_now + noise[i] * load_now
	_level(out, 0.18)
	return _stream(out, true)


static func _click() -> AudioStreamWAV:
	var rng := _rng(6)
	var out := PackedFloat32Array()
	out.resize(RATE / 16)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = rng.randf_range(-1.0, 1.0) * exp(-t * 900.0) * 0.6 + sin(TAU * 1900.0 * t) * exp(-t * 220.0) \
				+ sin(TAU * 240.0 * t) * exp(-t * 90.0) * 0.8
	return _one_shot(out, 0.5)


static func _thump() -> AudioStreamWAV:
	var rng := _rng(7)
	var out := _noise(RATE / 3, rng)
	_lowpass(out, 500.0)
	for i in out.size():
		var t := float(i) / RATE
		out[i] = out[i] * exp(-t * 30.0) * 1.5 + sin(TAU * (90.0 - 100.0 * t) * t) * exp(-t * 16.0)
	return _one_shot(out, PEAK)


static func _beep(hz: float, seconds: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(int(RATE * seconds))
	for i in out.size():
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.006) * minf(1.0, (seconds - t) / (seconds * 0.45))
		out[i] = (sin(TAU * hz * t) + 0.2 * sin(TAU * hz * 2.0 * t)) * env
	return _one_shot(out, 0.45)


static func _confirm() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(RATE / 5)
	for i in out.size():
		var t := float(i) / RATE
		var hz := 880.0 if t < 0.07 else 1318.5
		var local := t if t < 0.07 else t - 0.07
		out[i] = sin(TAU * hz * local) * minf(1.0, local / 0.004) * exp(-local * 28.0)
	return _one_shot(out, 0.45)


## Dump valve: a sigh of air that flutters as the compressor surges.
static func _dump() -> AudioStreamWAV:
	var rng := _rng(8)
	var out := _noise(RATE * 2 / 5, rng)
	_lowpass(out, 4200.0)
	_highpass(out, 900.0)
	var beat := 0.0
	for i in out.size():
		var t := float(i) / RATE
		beat += (26.0 - 30.0 * t) / RATE
		var flutter := 0.15 + 0.85 * pow(0.5 + 0.5 * cos(TAU * beat), 3.0)
		out[i] *= flutter * minf(1.0, t / 0.008) * exp(-t * 9.0) * minf(1.0, (0.4 - t) / 0.05)
	return _one_shot(out, 0.5)


# --- Building blocks ---

static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func _noise(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


## One pole, started from the end of the buffer so that a loop stays a loop.
static func _lowpass(buf: PackedFloat32Array, hz: float) -> void:
	var k := 1.0 - exp(-TAU * hz / RATE)
	var state := 0.0
	var n := buf.size()
	for i in range(maxi(0, n - 1000), n):
		state += k * (buf[i] - state)
	for i in n:
		state += k * (buf[i] - state)
		buf[i] = state


static func _highpass(buf: PackedFloat32Array, hz: float) -> void:
	var k := 1.0 - exp(-TAU * hz / RATE)
	var state := 0.0
	var n := buf.size()
	for i in range(maxi(0, n - 1000), n):
		state += k * (buf[i] - state)
	for i in n:
		state += k * (buf[i] - state)
		buf[i] -= state


static func _rms(buf: PackedFloat32Array) -> float:
	var sum := 0.0
	for x in buf:
		sum += x * x
	return sqrt(sum / maxi(1, buf.size()))


## Removes DC, sets the loudness and rounds off whatever would pass -3 dBFS.
static func _level(buf: PackedFloat32Array, rms: float) -> void:
	var n := buf.size()
	var mean := 0.0
	for x in buf:
		mean += x
	mean /= n
	var sum := 0.0
	for i in n:
		var x := buf[i] - mean
		buf[i] = x
		sum += x * x
	var gain := rms / maxf(sqrt(sum / n), 0.000001)
	var room := PEAK - KNEE
	mean = 0.0
	for i in n:
		var x := buf[i] * gain
		if x > KNEE:
			x = KNEE + room * tanh((x - KNEE) / room)
		elif x < -KNEE:
			x = -KNEE - room * tanh((-x - KNEE) / room)
		buf[i] = x
		mean += x
	mean /= n
	for i in n:
		buf[i] -= mean


static func _one_shot(buf: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var top := 0.000001
	for x in buf:
		top = maxf(top, absf(x))
	var n := buf.size()
	for i in n:
		# Short fade at the end, so nothing stops with a click.
		buf[i] *= peak / top * minf(1.0, (n - 1 - i) / 64.0)
	return _stream(buf, false)


static func _stream(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, roundi(clampf(buf[i], -1.0, 1.0) * 32767.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.stereo = false
	out.data = bytes
	if loop:
		out.loop_mode = AudioStreamWAV.LOOP_FORWARD
		out.loop_begin = 0
		out.loop_end = buf.size()
	return out
