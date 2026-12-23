class_name Records
extends RefCounted
## Best laps, best places and trophies, saved the moment they happen. A bad file never stops the game.
## The file is JSON, not ConfigFile: a ConfigFile can build objects from its text.

enum Medal { NONE, BRONZE, SILVER, GOLD }

## Lap times outside this are not real.
const MIN_LAP := 20.0
const MAX_LAP := 3600.0
## Medal times as a share of the lap the racing line predicts: gold, silver, bronze. Gold is about the best AI
## lap, silver a medium one, bronze some 8 % off an easy one.
const MEDAL_PACE: Array[float] = [1.05, 1.085, 1.22]
## The prediction flatters four driven wheels and sells front drive short, by about this much on every track
## and in both seasons. Added to the shares, by CarSpec.Drive.
const MEDAL_DRIVE: Array[float] = [0.0, -0.018, 0.024]
const MAX_FILE := 65536

## Tests point this elsewhere. Setting it reads the file again.
static var path := "user://records.cfg":
	set(value):
		path = value
		_loaded = false

static var _data := {}
static var _loaded := false


static func best_lap(track: StringName, winter: bool, car: StringName) -> float:
	var v := _number(_lap_key(track, winter, car))
	return v if _is_lap(v) else 0.0


## True if this is a new best.
static func submit_lap(track: StringName, winter: bool, car: StringName, time: float) -> bool:
	if not _is_lap(time):
		return false
	var best := best_lap(track, winter, car)
	if best > 0.0 and time >= best:
		return false
	_data[_lap_key(track, winter, car)] = time
	_save()
	return true


static func best_place(track: StringName, winter: bool, level: int) -> int:
	var v := _number(_place_key(track, winter, level))
	return int(v) if v >= 1.0 and v <= 99.0 else 0


static func submit_place(track: StringName, winter: bool, level: int, place: int) -> bool:
	if place < 1 or place > 99 or level < 0 or level > 2:
		return false
	var best := best_place(track, winter, level)
	if best > 0 and place >= best:
		return false
	_data[_place_key(track, winter, level)] = place
	_save()
	return true


## [gold, silver, bronze] in seconds, to a tenth.
static func medal_times(line: RacingLine) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var drive := maxi(RacingLine.DRIVEN_SHARE.find(line._driven), 0)
	for pace in MEDAL_PACE:
		out.append(snappedf(line.lap_time * (pace + MEDAL_DRIVE[drive]), 0.1))
	return out


static func medal_for(time: float, times: PackedFloat32Array) -> Medal:
	if not is_finite(time) or time <= 0.0 or times.size() < 3:
		return Medal.NONE
	# A millisecond of room, because the times are stored in single precision.
	for i in 3:
		if time <= times[i] + 0.001:
			return (Medal.GOLD - i) as Medal
	return Medal.NONE


## Cups finished on the podium.
static func trophies() -> int:
	var v := _number("trophies")
	return int(v) if v >= 0.0 and v < 1e9 else 0


static func add_trophy(place: int) -> void:
	if place < 1 or place > 3:
		return
	# Read first: the first read replaces the dictionary that is being written to.
	var had := trophies()
	_data["trophies"] = had + 1
	_save()


## The best medal of a track: any car, either season.
static func medal(track: StringName) -> Medal:
	var v := _number("medal/%s" % track)
	return int(v) as Medal if v == Medal.BRONZE or v == Medal.SILVER or v == Medal.GOLD else Medal.NONE


## True if this is a better medal than before.
static func submit_medal(track: StringName, won: Medal) -> bool:
	if won <= medal(track):
		return false
	_data["medal/%s" % track] = int(won)
	_save()
	return true


## The hardest level a cup was won on, -1 if none was.
static func cup_won() -> int:
	var v := _number("cup_won")
	return int(v) - 1 if v == 1.0 or v == 2.0 or v == 3.0 else -1


static func submit_cup_win(level: int) -> void:
	if level < 0 or level > 2 or level <= cup_won():
		return
	_data["cup_won"] = level + 1
	_save()


## Writes to a temporary file and renames it over the old one, so a crash cannot lose what was there.
static func write_atomic(to: String, bytes: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var temp := to + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write %s: %s" % [temp, error_string(FileAccess.get_open_error())])
		return false
	var ok := file.store_buffer(bytes)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	if ok:
		ok = DirAccess.rename_absolute(temp, to) == OK
	if not ok:
		push_warning("Could not save %s" % to)
		DirAccess.remove_absolute(temp)
	return ok


## The dictionary in a JSON file, or an empty one for anything else.
static func read_json(from: String) -> Dictionary:
	if not FileAccess.file_exists(from):
		return {}
	var file := FileAccess.open(from, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE:
		return {}
	var bytes := file.get_buffer(file.get_length())
	# Zero bytes are what a torn write leaves; the text decoder complains about them.
	if bytes.has(0):
		return {}
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data


static func _lap_key(track: StringName, winter: bool, car: StringName) -> String:
	return "lap/%s/%d/%s" % [track, int(winter), car]


static func _place_key(track: StringName, winter: bool, level: int) -> String:
	return "place/%s/%d/%d" % [track, int(winter), level]


static func _is_lap(time: float) -> bool:
	return is_finite(time) and time >= MIN_LAP and time <= MAX_LAP


## 0 for a missing value or one that is not a finite number.
static func _number(key: String) -> float:
	if not _loaded:
		_data = read_json(path)
		_loaded = true
	var v: Variant = _data.get(key)
	if (v is float or v is int) and is_finite(v):
		return v
	return 0.0


static func _save() -> void:
	write_atomic(path, JSON.stringify(_data, "\t", true, true).to_utf8_buffer())
