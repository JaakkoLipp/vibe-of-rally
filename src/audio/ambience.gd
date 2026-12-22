class_name Ambience
extends Node3D
## The sound of the place: wind everywhere, birds in summer, the sea on the coast, and people where
## props puts spectators. A few fixed sources beside the road; only those near the camera play.
## Everything stays well under the engine.

const MAX_VOICES := 8
## One voice is kept for the wind and one for cheering.
const MAX_SPOTS := MAX_VOICES - 2
## A source that plays is kept a little past its reach.
const SLACK := 8.0
const CHEER_SECONDS := 4.0
const WIND_SUMMER := 0.22
const WIND_WINTER := 0.45
## Per kind: gain, the distance it is heard at full gain, and the distance where it is silent.
const KINDS := {
	&"birds": {"gain": 0.6, "unit": 16.0, "reach": 75.0},
	&"sea": {"gain": 0.6, "unit": 32.0, "reach": 170.0},
	&"crowd": {"gain": 0.55, "unit": 10.0, "reach": 80.0},
}


class Spot:
	var kind: StringName
	var voice: AudioStreamPlayer3D


var spots: Array[Spot] = []

var _wind: AudioStreamPlayer
var _cheer: AudioStreamPlayer
var _cheer_left := 0.0
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


## track may be null (the test pad, the menu): then there is only wind, and birds in summer.
func setup(track: Track, winter: bool) -> void:
	for child in get_children():
		child.free()
	spots.clear()
	_cheer_left = 0.0
	_wait = 0.0
	_rng.seed = 90210
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_wind = _flat(&"wind", WIND_WINTER if winter else WIND_SUMMER)
	_cheer = _flat(&"cheer", 0.5)
	if track == null:
		if not winter:
			for k in 4:
				_spot(&"birds", Vector3(30.0, 5.0, 0.0).rotated(Vector3.UP, k * TAU / 4.0 + 0.6))
		_start_wind()
		return
	if not winter:
		for k in 8:
			var s := (k + 0.4) * track.length / 8.0
			var side := 1.0 if k % 2 == 0 else -1.0
			_spot(&"birds", track.point(s, side * 20.0) + Vector3.UP * 6.0)
	for at in crowd_spots(track):
		_spot(&"crowd", at)
	var def: Variant = track.get(&"def")
	if def != null and def.get(&"look") == &"coast":
		for at in sea_spots(track):
			_spot(&"sea", at)
	_start_wind()


## Where Props stands its spectators: the bank at the start, and every other corner.
static func crowd_spots(track: Track) -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.append(track.point(-10.0, track.half_width[0] + 7.0) + Vector3.UP * 2.0)
	var props := Props.new()
	props._track = track
	var found := props.corners()
	for i in range(0, found.size(), 2):
		var c: Array = found[i]
		var s := lerpf((c[0] - 1) * track.step, (c[1] + 3) * track.step, 0.6)
		var j := int(fposmod(s, track.length) / track.step) % track.count
		# Positive curvature turns left, so the outside is to the right.
		var at := track.point(s, float(c[2]) * (track.half_width[j] + 7.0)) + Vector3.UP * 1.5
		if at.distance_to(out[0]) > 30.0:
			out.append(at)
	return out


## Up to four places beside the road where the land falls away the most: towards the sea.
static func sea_spots(track: Track) -> Array[Vector3]:
	var found := []
	for i in range(0, track.count, 6):
		for side: float in [-1.0, 1.0]:
			var far := track.pos[i] + track.right[i] * side * 60.0
			if absf(far.x) > 250.0 or absf(far.z) > 250.0:
				continue
			var drop := track.pos[i].y - track.ground.height_at(far.x, far.z)
			var near := track.pos[i] + track.right[i] * side * 32.0
			near.y = track.pos[i].y
			found.append([drop, near])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[Vector3] = []
	for f: Array in found:
		var at: Vector3 = f[1]
		if out.all(func(p: Vector3) -> bool: return p.distance_to(at) > 90.0):
			out.append(at)
		if out.size() == 4:
			break
	return out


## The crowd reacts: strength 0..1, small for an overtake, full for the finish and the podium.
func cheer(strength: float) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength <= 0.0 or _cheer == null or not is_inside_tree():
		return
	var gain := 0.2 + 0.55 * strength
	# A small cheer does not cut off a big one that has only just begun.
	if _cheer_left > CHEER_SECONDS * 0.5 and gain < db_to_linear(_cheer.volume_db):
		return
	_cheer.volume_db = linear_to_db(gain)
	_cheer.pitch_scale = _rng.randf_range(0.95, 1.06)
	_cheer.play()
	_cheer_left = CHEER_SECONDS / _cheer.pitch_scale


func active_voices() -> int:
	var n := 0
	for child in get_children():
		n += int(child.get(&"playing"))
	return n


func _ready() -> void:
	_start_wind()


func _process(dt: float) -> void:
	if _cheer_left > 0.0:
		_cheer_left -= dt
		if _cheer_left <= 0.0:
			_cheer.stop()
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.25
		_choose()


## Starts the nearest sources within reach and stops the rest.
func _choose() -> void:
	var camera := get_viewport().get_camera_3d()
	var near := []
	if camera != null:
		var ear := camera.global_position
		for spot in spots:
			var d := ear.distance_to(spot.voice.global_position)
			if d < float(KINDS[spot.kind]["reach"]) + (SLACK if spot.voice.playing else 0.0):
				near.append([d, spot])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted := {}
	for i in mini(near.size(), MAX_SPOTS):
		wanted[near[i][1]] = true
	# Stop before starting, so the limit holds at every moment.
	for spot in spots:
		if spot.voice.playing and not wanted.has(spot):
			spot.voice.stop()
	for spot: Spot in wanted:
		if not spot.voice.playing:
			# Anywhere in the loop, so two of a kind never sound in step.
			spot.voice.play(_rng.randf() * spot.voice.stream.get_length())


func _start_wind() -> void:
	if _wind != null and is_inside_tree() and not _wind.playing:
		_wind.play()


func _flat(sound: StringName, gain: float) -> AudioStreamPlayer:
	var v := AudioStreamPlayer.new()
	v.stream = load("res://data/audio/%s.wav" % sound)
	v.volume_db = linear_to_db(gain)
	add_child(v)
	return v


func _spot(kind: StringName, at: Vector3) -> void:
	var spot := Spot.new()
	spot.kind = kind
	var v := AudioStreamPlayer3D.new()
	var sound := String(kind)
	if kind == &"birds":
		sound = "birds_a" if spots.size() % 2 == 0 else "birds_b"
		v.pitch_scale = _rng.randf_range(0.92, 1.08)
	v.stream = load("res://data/audio/%s.wav" % sound)
	v.position = at
	v.unit_size = KINDS[kind]["unit"]
	v.max_distance = KINDS[kind]["reach"]
	v.max_db = 0.0
	v.volume_db = linear_to_db(float(KINDS[kind]["gain"]))
	v.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(v)
	spot.voice = v
	spots.append(spot)
