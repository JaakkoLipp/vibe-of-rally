class_name Settings
extends RefCounted
## What the player chose, kept in user://settings.cfg. A bad file must never stop the game.

enum Mode { RACE, TIME_TRIAL, TEST_PAD, CUP, SCHOOL }

const SECTION := "settings"
const CAR_DIR := "res://data/cars"
const TRACK_DIR := "res://data/tracks"
const STEERING_RANGES: Array[int] = [360, 540, 720, 900]
const REFRESH_RATES: Array[int] = [120, 90]
const CAR_ORDER: Array[StringName] = [&"coupe", &"hatch", &"turbo", &"wedge", &"lionne", &"pleiad", &"vierwerk"]
const TRACK_ORDER: Array[StringName] = [&"loop", &"coast", &"canyon"]
const KEYS: Array[StringName] = [&"grip_toggle", &"auto_clutch", &"steering_range", &"refresh_rate",
		&"image_mode", &"readout", &"volume", &"car_id", &"winter", &"level", &"mode", &"auto_gears", &"music",
		&"ghost", &"track_id", &"school_done", &"last_mode"]

## Tests point this elsewhere.
static var path := "user://settings.cfg"

static var grip_toggle := false
static var auto_clutch := false
static var steering_range := 540
static var refresh_rate := 120
## XrSession.ImageMode
static var image_mode := 0
static var readout := false
## 0..1
static var volume := 0.8
static var car_id := &"coupe"
static var winter := false
## 0..2
static var level := 1
static var mode := Mode.RACE
static var auto_gears := false
## 0..1, on top of volume
static var music := 0.6
static var ghost := true
static var track_id := &"loop"
## The driving school was finished or skipped, so the menu stops suggesting it.
static var school_done := false
## What was last started, so the main menu opens on it.
static var last_mode := Mode.RACE


static func reset() -> void:
	grip_toggle = false
	auto_clutch = false
	steering_range = 540
	refresh_rate = 120
	image_mode = 0
	readout = false
	volume = 0.8
	car_id = &"coupe"
	winter = false
	level = 1
	mode = Mode.RACE
	auto_gears = false
	music = 0.6
	ghost = true
	track_id = &"loop"
	school_done = false
	last_mode = Mode.RACE


## Named get/set so callers and the menu can work with a key.
static func get_value(key: StringName) -> Variant:
	match key:
		&"grip_toggle": return grip_toggle
		&"auto_clutch": return auto_clutch
		&"steering_range": return steering_range
		&"refresh_rate": return refresh_rate
		&"image_mode": return image_mode
		&"readout": return readout
		&"volume": return volume
		&"car_id": return car_id
		&"winter": return winter
		&"level": return level
		&"mode": return mode
		&"auto_gears": return auto_gears
		&"music": return music
		&"ghost": return ghost
		&"track_id": return track_id
		&"school_done": return school_done
		&"last_mode": return last_mode
	return null


## Ignores values of the wrong type or out of range.
static func set_value(key: StringName, value: Variant) -> void:
	var number := value is int or value is float and is_finite(value)
	match key:
		&"grip_toggle":
			if value is bool: grip_toggle = value
		&"auto_clutch":
			if value is bool: auto_clutch = value
		&"readout":
			if value is bool: readout = value
		&"winter":
			if value is bool: winter = value
		&"auto_gears":
			if value is bool: auto_gears = value
		&"ghost":
			if value is bool: ghost = value
		&"school_done":
			if value is bool: school_done = value
		&"music":
			if number: music = clampf(value, 0.0, 1.0)
		&"track_id":
			if (value is String or value is StringName) and track_ids().has(StringName(value)):
				track_id = StringName(value)
		&"steering_range":
			if number and STEERING_RANGES.has(int(value)): steering_range = int(value)
		&"refresh_rate":
			if number and REFRESH_RATES.has(int(value)): refresh_rate = int(value)
		&"image_mode":
			if number and int(value) >= 0 and int(value) < XrSession.ImageMode.size(): image_mode = int(value)
		&"level":
			if number and int(value) >= 0 and int(value) <= 2: level = int(value)
		&"mode":
			if number and int(value) >= 0 and int(value) < Mode.size(): mode = int(value) as Mode
		&"last_mode":
			if number and int(value) >= 0 and int(value) < Mode.size(): last_mode = int(value) as Mode
		&"volume":
			if number: volume = clampf(value, 0.0, 1.0)
		&"car_id":
			if (value is String or value is StringName) and car_ids().has(StringName(value)):
				car_id = StringName(value)


static func load_file() -> void:
	reset()
	var file := ConfigFile.new()
	if not FileAccess.file_exists(path) or file.load(path) != OK:
		return
	for key in KEYS:
		if file.has_section_key(SECTION, key):
			set_value(key, file.get_value(SECTION, key))


static func save_file() -> void:
	var file := ConfigFile.new()
	for key in KEYS:
		file.set_value(SECTION, key, get_value(key))
	var error := file.save(path)
	if error != OK:
		push_warning("Could not save settings: %s" % error_string(error))


## The cars that have a data file, in the order the menu shows them.
static func car_ids() -> Array[StringName]:
	return _ids(CAR_DIR, CAR_ORDER)


static func track_ids() -> Array[StringName]:
	return _ids(TRACK_DIR, TRACK_ORDER)


static func _ids(dir: String, wanted: Array[StringName]) -> Array[StringName]:
	var found: Array[StringName] = []
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with(".tres"):
			found.append(StringName(f.get_basename()))
	found.sort_custom(func(a: StringName, b: StringName) -> bool:
		var i := wanted.find(a)
		var j := wanted.find(b)
		return (i if i >= 0 else 99) < (j if j >= 0 else 99))
	return found
