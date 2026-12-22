class_name Music
extends Node
## Menu and podium music, rendered by tools/render_music.py. Changing tunes cross-fades; it plays on
## while the game is paused.

const FADE := 0.8
const TUNES := {
	&"menu": "res://data/audio/menu.wav",
	&"podium": "res://data/audio/podium.wav",
}

## 0..1, on top of the master volume.
var volume := 1.0:
	set(value):
		volume = clampf(value, 0.0, 1.0)
		_apply()

var _players: Array[AudioStreamPlayer] = []
var _names: Array[StringName] = [&"", &""]
## Where each voice is in its fade and where it is going, 0..1.
var _gains := PackedFloat32Array([0.0, 0.0])
var _targets := PackedFloat32Array([0.0, 0.0])
var _speeds := PackedFloat32Array([0.0, 0.0])
var _front := 0
## Held from the start, so that a change of tune never reads the disk.
var _tunes := {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for name: StringName in TUNES:
		_tunes[name] = load(TUNES[name])


func _ready() -> void:
	# play() before the node was in the tree.
	if _names[_front] != &"" and _targets[_front] > 0.0:
		_apply()
		_players[_front].play()


func play(name: StringName) -> void:
	if not TUNES.has(name):
		push_error("Music: no tune called %s" % name)
		return
	var back := 1 - _front
	if _names[_front] == name and (_players[_front].playing or not is_inside_tree()):
		# Already on, or on its way out after stop(): bring it back without starting over.
		_fade(_front, 1.0, FADE)
		return
	if _names[back] == name and _players[back].playing:
		_front = back
	else:
		# The quieter voice gives way.
		if _gains[back] > _gains[_front]:
			_front = back
		_front = 1 - _front
		_players[_front].stop()
		_players[_front].stream = _tunes[name]
		_names[_front] = name
		_gains[_front] = 0.0
		_apply()
		if is_inside_tree():
			_players[_front].play()
	_fade(_front, 1.0, FADE)
	_fade(1 - _front, 0.0, FADE)


func stop(fade: float = FADE) -> void:
	for i in 2:
		_fade(i, 0.0, fade)


## The tune playing or fading in, empty after stop() or when a tune has ended.
func current() -> StringName:
	var on := _targets[_front] > 0.0 and (_players[_front].playing or not is_inside_tree())
	return _names[_front] if on else &""


func active_voices() -> int:
	return int(_players[0].playing) + int(_players[1].playing)


func _fade(i: int, target: float, seconds: float) -> void:
	_targets[i] = target
	_speeds[i] = 1.0 / maxf(seconds, 0.001)
	if seconds <= 0.0:
		_gains[i] = target
		_apply()
		if target <= 0.0:
			_players[i].stop()


func _process(dt: float) -> void:
	for i in 2:
		if _gains[i] == _targets[i]:
			continue
		_gains[i] = move_toward(_gains[i], _targets[i], dt * _speeds[i])
		if _gains[i] <= 0.0:
			_players[i].stop()
	_apply()


func _apply() -> void:
	for i in _players.size():
		# Equal power, so the middle of a cross-fade is not quieter than its ends.
		var gain := sin(_gains[i] * PI * 0.5) * volume
		_players[i].volume_db = linear_to_db(maxf(gain, 0.00001))
