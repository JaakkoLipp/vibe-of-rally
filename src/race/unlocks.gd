class_name Unlocks
extends RefCounted
## Which cars are open. Worked out from the saved records and never saved itself, so the two cannot drift apart.
## A car without a rule here is open from the start.

const HOW := {
	&"wedge": "Finish any race in the top three.",
	&"lionne": "Set a bronze lap or better on all three tracks.",
	&"pleiad": "Finish a cup in the top three.",
	&"vierwerk": "Win the cup on Medium or Hard.",
}


static func is_open(car: StringName) -> bool:
	match car:
		&"wedge":
			return _had_a_podium()
		&"lionne":
			return Settings.TRACK_ORDER.all(func(t: StringName) -> bool: return Records.medal(t) != Records.Medal.NONE)
		&"pleiad":
			return Records.trophies() > 0
		&"vierwerk":
			return Records.cup_won() >= 1
	return true


## What opens a car, empty for one that needs nothing.
static func how(car: StringName) -> String:
	return HOW.get(car, "")


static func locked() -> Array[StringName]:
	return Settings.car_ids().filter(func(id: StringName) -> bool: return not is_open(id))


## Names the cars opened since `before` was locked(), two to a line so that it fits the results. Empty if none.
static func news(before: Array[StringName]) -> String:
	var names: PackedStringArray = []
	for id in before:
		if is_open(id):
			var spec := load("%s/%s.tres" % [Settings.CAR_DIR, id]) as CarSpec
			names.append(spec.title)
	if names.is_empty():
		return ""
	var lines: PackedStringArray = []
	for i in range(0, names.size(), 2):
		lines.append(", ".join(names.slice(i, i + 2)))
	return "New car%s: %s" % ["" if names.size() == 1 else "s", ",\n".join(lines)]


static func _had_a_podium() -> bool:
	for track in Settings.TRACK_ORDER:
		for winter: bool in [false, true]:
			for level in 3:
				var place := Records.best_place(track, winter, level)
				if place >= 1 and place <= 3:
					return true
	return false
