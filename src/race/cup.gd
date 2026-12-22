class_name Cup
extends RefCounted
## Four races and a points table. Saved as the order of names in each race, so the table follows from it.

const EVENTS: Array[Dictionary] = [
	{"track": &"loop", "winter": false},
	{"track": &"coast", "winter": false},
	{"track": &"canyon", "winter": false},
	{"track": &"loop", "winter": true},
]
const POINTS: Array[int] = [10, 8, 6, 5, 4, 3]
const PLAYER := "You"
const DRIVER_DIR := "res://data/drivers"
const VERSION := 1

## Tests point this elsewhere.
static var path := "user://cup.cfg"

var car_id := &"coupe"
var level := 1
## Index of the race to run next; EVENTS.size() when all are done.
var event_index: int:
	get: return _results.size()

## One list of names per finished race, first place first.
var _results: Array[PackedStringArray] = []


func start(car: StringName, skill: int) -> void:
	car_id = car
	level = clampi(skill, 0, 2)
	_results.clear()


## The race to run next, or the last one when the cup is over.
func event() -> Dictionary:
	return EVENTS[mini(event_index, EVENTS.size() - 1)]


## Takes the finishing order. A name that is not in the cup takes its place but scores for nobody.
func finish_event(names_in_order: PackedStringArray) -> void:
	if not is_over():
		_results.append(names_in_order.duplicate())


func is_over() -> bool:
	return _results.size() >= EVENTS.size()


## The player first, then the drivers.
static func roster() -> PackedStringArray:
	var names := PackedStringArray([PLAYER])
	for f in ResourceLoader.list_directory(DRIVER_DIR):
		if f.ends_with(".tres"):
			names.append((load(DRIVER_DIR + "/" + f) as DriverProfile).name)
	return names


## Best first. Ties go to the better best finish, then to whoever was ahead in the latest race.
func standings() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var names := roster()
	for i in names.size():
		var places: Array[int] = []
		var points := 0
		var best := 1000
		for result in _results:
			var at := result.find(names[i])
			var place := at + 1 if at >= 0 else 1000
			places.append(place)
			best = mini(best, place)
			if at >= 0 and at < POINTS.size():
				points += POINTS[at]
		rows.append({"name": names[i], "points": points, "position": 0, "best": best, "places": places, "seat": i})
	rows.sort_custom(_ahead)
	var table: Array[Dictionary] = []
	for p in rows.size():
		table.append({"name": rows[p].name, "points": rows[p].points, "position": p + 1})
	return table


static func _ahead(a: Dictionary, b: Dictionary) -> bool:
	if a.points != b.points:
		return a.points > b.points
	if a.best != b.best:
		return a.best < b.best
	for k in range(a.places.size() - 1, -1, -1):
		if a.places[k] != b.places[k]:
			return a.places[k] < b.places[k]
	return a.seat < b.seat


func save() -> void:
	var results: Array = []
	for result in _results:
		results.append(Array(result))
	var data := {"version": VERSION, "car": String(car_id), "level": level, "results": results}
	Records.write_atomic(path, JSON.stringify(data).to_utf8_buffer())


## Null if no cup is saved, or the file is no good.
static func load_saved() -> Cup:
	var data := Records.read_json(path)
	var version: Variant = data.get("version")
	var car: Variant = data.get("car")
	var skill: Variant = data.get("level")
	var results: Variant = data.get("results")
	if not (version is float and version == VERSION and car is String and skill is float and results is Array):
		return null
	if not Settings.car_ids().has(StringName(car)) or not [0.0, 1.0, 2.0].has(skill) or results.size() > EVENTS.size():
		return null
	var cup := Cup.new()
	cup.start(StringName(car), int(skill))
	for result: Variant in results:
		if not result is Array:
			return null
		var names := PackedStringArray()
		for n: Variant in result:
			if not n is String:
				return null
			names.append(n)
		cup.finish_event(names)
	return cup


static func clear_saved() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
