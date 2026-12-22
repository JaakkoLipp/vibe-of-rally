extends SceneTree
## Builds res://openxr_action_map.tres: one action set "driving" bound for the Valve Steam Frame
## controller, with the Oculus Touch profile as a fallback. Re-run after changing bindings:
##   godot --headless --xr-mode off -s res://tools/make_action_map.gd
## Paths were checked against Godot 4.8-stable (openxr_valve_controller_extension.cpp and
## openxr_interaction_profile_metadata.cpp). Both profiles register the same analog paths.

const OUT := "res://openxr_action_map.tres"
const LEFT := "/user/hand/left"
const RIGHT := "/user/hand/right"
const HANDS := [LEFT, RIGHT]
const VALVE := "/interaction_profiles/valve/frame_controller_valve"
const TOUCH := "/interaction_profiles/oculus/touch_controller"
# Haptic is not exposed as an OpenXRAction constant in 4.8 (openxr_action.h: BOOL, FLOAT, VECTOR2, POSE, HAPTIC).
const HAPTIC := 4

# name -> [type, toplevel paths]. Bools are bound on both hands; the profile decides which side has the input.
var _actions: Dictionary = {}


func _init() -> void:
	_actions = {
		"grip_pose": [OpenXRAction.OPENXR_ACTION_POSE, HANDS],
		"trigger": [OpenXRAction.OPENXR_ACTION_FLOAT, HANDS],
		"grip": [OpenXRAction.OPENXR_ACTION_FLOAT, HANDS],
		"primary": [OpenXRAction.OPENXR_ACTION_VECTOR2, HANDS],
		"ax_button": [OpenXRAction.OPENXR_ACTION_BOOL, HANDS],
		"by_button": [OpenXRAction.OPENXR_ACTION_BOOL, HANDS],
		"view_button": [OpenXRAction.OPENXR_ACTION_BOOL, HANDS],
		"menu_button": [OpenXRAction.OPENXR_ACTION_BOOL, HANDS],
		"haptic": [HAPTIC, HANDS],
	}

	var map := OpenXRActionMap.new()
	var driving := OpenXRActionSet.new()
	driving.resource_name = "driving"
	driving.localized_name = "Driving"
	var actions: Dictionary = {}
	for name: String in _actions:
		var a := OpenXRAction.new()
		a.resource_name = name
		a.localized_name = name.capitalize()
		a.action_type = _actions[name][0]
		a.toplevel_paths = PackedStringArray(_actions[name][1])
		driving.add_action(a)
		actions[name] = a
	map.add_action_set(driving)

	map.add_interaction_profile(_valve_profile(actions))
	map.add_interaction_profile(_touch_profile(actions))

	var err: Error = ResourceSaver.save(map, OUT)
	if err != OK:
		push_error("could not save %s: %s" % [OUT, error_string(err)])
		quit(1)
		return
	print("wrote %s" % OUT)
	quit(0)


func _valve_profile(actions: Dictionary) -> OpenXRInteractionProfile:
	var rows: Array = []
	for hand in HANDS:
		rows.append_array(_analog(actions, hand, "/input/grip/pose", "/input/trigger/value",
				"/input/squeeze/value", "/input/thumbstick", "/output/haptic"))
	rows.append([actions["ax_button"], RIGHT + "/input/a/click"])
	rows.append([actions["by_button"], RIGHT + "/input/b/click"])
	rows.append([actions["menu_button"], RIGHT + "/input/menu/click"])
	rows.append([actions["view_button"], LEFT + "/input/view/click"])
	return _profile(VALVE, rows)


func _touch_profile(actions: Dictionary) -> OpenXRInteractionProfile:
	var rows: Array = []
	for hand in HANDS:
		rows.append_array(_analog(actions, hand, "/input/grip/pose", "/input/trigger/value",
				"/input/squeeze/value", "/input/thumbstick", "/output/haptic"))
	rows.append([actions["ax_button"], RIGHT + "/input/a/click"])
	rows.append([actions["by_button"], RIGHT + "/input/b/click"])
	rows.append([actions["menu_button"], LEFT + "/input/menu/click"])
	rows.append([actions["view_button"], LEFT + "/input/y/click"])
	return _profile(TOUCH, rows)


## The same analog inputs on one hand's paths, as [action, binding path] rows.
func _analog(actions: Dictionary, hand: String, grip_pose: String, trigger: String,
		squeeze: String, stick: String, haptic: String) -> Array:
	return [
		[actions["grip_pose"], hand + grip_pose],
		[actions["trigger"], hand + trigger],
		[actions["grip"], hand + squeeze],
		[actions["primary"], hand + stick],
		[actions["haptic"], hand + haptic],
	]


func _profile(path: String, rows: Array) -> OpenXRInteractionProfile:
	var profile := OpenXRInteractionProfile.new()
	profile.interaction_profile_path = path
	var bindings: Array[OpenXRIPBinding] = []
	for row in rows:
		var b := OpenXRIPBinding.new()
		b.action = row[0]
		b.binding_path = row[1]
		bindings.append(b)
	profile.bindings = bindings
	return profile
