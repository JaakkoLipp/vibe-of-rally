class_name UiSounds
extends Node
## Countdown beeps and menu noises.

var _beep := AudioStreamPlayer.new()
var _click := AudioStreamPlayer.new()


func _init() -> void:
	add_child(_beep)
	add_child(_click)
	# Made now, at loading: the first start beep would otherwise cost a frame on the green light.
	for name: StringName in [&"beep_low", &"beep_high", &"tick", &"confirm"]:
		Synth.sound(name)


## The countdown lamps beep low, the start beeps high.
func beep(high: bool) -> void:
	_play(_beep, &"beep_high" if high else &"beep_low")


func tick() -> void:
	_play(_click, &"tick")


func confirm() -> void:
	_play(_click, &"confirm")


func _play(v: AudioStreamPlayer, name: StringName) -> void:
	v.stream = Synth.sound(name)
	if v.is_inside_tree():
		v.play()
