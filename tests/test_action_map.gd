extends TestCase
## Checks res://openxr_action_map.tres against the controller layout in tools/make_action_map.gd.
## The expected bindings are written out here on purpose, so a wrong generator edit is caught.

const PATH := "res://openxr_action_map.tres"
const LEFT := "/user/hand/left"
const RIGHT := "/user/hand/right"
const VALVE := "/interaction_profiles/valve/frame_controller_valve"
const TOUCH := "/interaction_profiles/oculus/touch_controller"
const HAPTIC := 4  # OpenXRAction.ActionType value; not exposed as a constant in 4.8

const ACTIONS := {
	"grip_pose": OpenXRAction.OPENXR_ACTION_POSE,
	"trigger": OpenXRAction.OPENXR_ACTION_FLOAT,
	"grip": OpenXRAction.OPENXR_ACTION_FLOAT,
	"primary": OpenXRAction.OPENXR_ACTION_VECTOR2,
	"ax_button": OpenXRAction.OPENXR_ACTION_BOOL,
	"by_button": OpenXRAction.OPENXR_ACTION_BOOL,
	"view_button": OpenXRAction.OPENXR_ACTION_BOOL,
	"menu_button": OpenXRAction.OPENXR_ACTION_BOOL,
	"haptic": HAPTIC,
}

# Analog inputs both profiles share, per hand: [action, path suffix].
const ANALOG := [
	["grip_pose", "/input/grip/pose"],
	["trigger", "/input/trigger/value"],
	["grip", "/input/squeeze/value"],
	["primary", "/input/thumbstick"],
	["haptic", "/output/haptic"],
]

# [profile, action, binding path]
const EXPECTED := [
	[VALVE, "ax_button", RIGHT + "/input/a/click"],
	[VALVE, "by_button", RIGHT + "/input/b/click"],
	[VALVE, "menu_button", RIGHT + "/input/menu/click"],
	[VALVE, "view_button", LEFT + "/input/view/click"],
	[TOUCH, "ax_button", RIGHT + "/input/a/click"],
	[TOUCH, "by_button", RIGHT + "/input/b/click"],
	[TOUCH, "menu_button", LEFT + "/input/menu/click"],
	[TOUCH, "view_button", LEFT + "/input/y/click"],
]


func _map() -> OpenXRActionMap:
	var map := load(PATH) as OpenXRActionMap
	check(map != null, "%s loads as OpenXRActionMap" % PATH)
	return map


func _driving(map: OpenXRActionMap) -> OpenXRActionSet:
	var action_set := map.find_action_set("driving") if map else null
	check(action_set != null, "action set 'driving' exists")
	return action_set


func _action_named(action_set: OpenXRActionSet, name: String) -> OpenXRAction:
	for a in action_set.get_actions():
		if a.resource_name == name:
			return a
	return null


func test_actions_exist_with_types() -> void:
	var map := _map()
	var action_set := _driving(map)
	if action_set == null:
		return
	check(action_set.get_action_count() == ACTIONS.size(),
			"driving has %d actions, expected %d" % [action_set.get_action_count(), ACTIONS.size()])
	for name in ACTIONS:
		var a := _action_named(action_set, name)
		check(a != null, "action '%s' exists" % name)
		if a:
			check(a.action_type == ACTIONS[name],
					"action '%s' type %d, expected %d" % [name, a.action_type, ACTIONS[name]])
			check(a.toplevel_paths.has(LEFT) and a.toplevel_paths.has(RIGHT),
					"action '%s' is on both hands" % name)


func test_both_profiles_exist() -> void:
	var map := _map()
	if map == null:
		return
	check(map.find_interaction_profile(VALVE) != null, "Valve Steam Frame profile exists")
	check(map.find_interaction_profile(TOUCH) != null, "Oculus Touch fallback profile exists")


func test_analog_bindings_on_both_hands() -> void:
	var map := _map()
	if map == null:
		return
	for profile_path in [VALVE, TOUCH]:
		var profile := map.find_interaction_profile(profile_path)
		if profile == null:
			continue
		for hand in [LEFT, RIGHT]:
			for row in ANALOG:
				_expect_binding(profile, row[0], hand + row[1], profile_path)


func test_button_bindings() -> void:
	var map := _map()
	if map == null:
		return
	for row in EXPECTED:
		var profile := map.find_interaction_profile(row[0])
		if profile:
			_expect_binding(profile, row[1], row[2], row[0])


func test_no_binding_points_to_a_missing_action() -> void:
	var map := _map()
	var action_set := _driving(map)
	if map == null or action_set == null:
		return
	for i in map.get_interaction_profile_count():
		var profile := map.get_interaction_profile(i)
		for j in profile.get_binding_count():
			var b := profile.get_binding(j)
			var where := "%s %s" % [profile.interaction_profile_path, b.binding_path]
			check(b.action != null, "binding has an action: " + where)
			if b.action:
				check(action_set.get_actions().has(b.action),
						"binding targets an action in the driving set: " + where)


func _expect_binding(profile: OpenXRInteractionProfile, action_name: String, path: String, profile_path: String) -> void:
	var found := 0
	for j in profile.get_binding_count():
		var b := profile.get_binding(j)
		if b.binding_path == path and b.action and b.action.resource_name == action_name:
			found += 1
	check(found == 1, "%s: %s bound to %s exactly once (found %d)" % [profile_path, action_name, path, found])
