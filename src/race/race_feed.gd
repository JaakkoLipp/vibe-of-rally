class_name RaceFeed
extends Node
## Watches a race for the moments worth telling the player about. It only reads the race.
## Call setup after Race.setup, so that the lap timers exist.

signal place_changed(now: int, before: int)
## At each quarter of a lap: seconds behind (+) or ahead (-) of the best lap so far.
signal split(delta: float)
signal final_lap
signal fastest_lap(who: String, time: float)
signal wrong_way(on: bool)

const QUARTERS := 4
## A new place counts once it has held this long, and not at all right after the start.
const PLACE_HOLD := 0.4
const SETTLE := 3.0
## Backwards faster than this (m/s) for this long is the wrong way; forwards faster than BACK_ON ends it.
const BACK_SPEED := 4.0
const BACK_TIME := 1.5
const FORWARD_SPEED := 2.0

## Lap time at each quarter of the best lap, the last one the lap time. Empty until a lap is done.
## Set it after setup to measure against a saved lap.
var best_splits: PackedFloat32Array = []

var race: Race
var player := 0

var _timer: LapTimer
var _splits: PackedFloat32Array = []
var _quarter := 1
var _final := false
var _fastest := 0.0
var _place := 0
var _candidate := 0
var _held := 0.0
var _backwards := 0.0
var _wrong := false
var _hint := -1
var _rescues := 0
var _wired: Array = []


func setup(for_race: Race, player_index: int) -> void:
	_unwire()
	race = for_race
	player = player_index
	_timer = race.timers[player]
	best_splits = PackedFloat32Array()
	_splits.resize(QUARTERS)
	_quarter = 1
	_final = false
	_fastest = 0.0
	_place = 0
	_candidate = 0
	_held = 0.0
	_backwards = 0.0
	_wrong = false
	_hint = -1
	_rescues = 0
	for i in race.timers.size():
		var on_lap := _on_lap.bind(i)
		race.timers[i].lap_done.connect(on_lap)
		_wired.append([race.timers[i], on_lap])


func _unwire() -> void:
	for pair: Array in _wired:
		var timer: LapTimer = pair[0]
		if timer.lap_done.is_connected(pair[1]):
			timer.lap_done.disconnect(pair[1])
	_wired.clear()


func _exit_tree() -> void:
	# The timers hold the connection, not this node's life.
	_unwire()


func _physics_process(dt: float) -> void:
	update(dt)


## One tick, after the race has moved.
func update(dt: float) -> void:
	if race == null or race.state == Race.State.GRID or race.state == Race.State.COUNTDOWN:
		return
	if _timer.finished:
		_set_wrong(false)
		return
	_follow_splits()
	_follow_place(dt)
	_follow_way(dt)


func _follow_splits() -> void:
	if _timer.lap == 0:
		return
	var quarter := race.track.length / QUARTERS
	var start := (_timer.lap - 1) * race.track.length
	# The last quarter is the lap itself and comes from the timer.
	while _quarter < QUARTERS and _timer.progress >= start + _quarter * quarter:
		_splits[_quarter - 1] = _timer.lap_time
		if best_splits.size() == QUARTERS:
			split.emit(_timer.lap_time - best_splits[_quarter - 1])
		_quarter += 1


func _on_lap(number: int, time: float, car: int) -> void:
	if number >= 2 and (_fastest == 0.0 or time < _fastest):
		_fastest = time
		fastest_lap.emit(race.names[car], time)
	if car != player:
		return
	_splits[QUARTERS - 1] = time
	var measured := best_splits.size() == QUARTERS
	var better := not measured or time < best_splits[QUARTERS - 1]
	if measured:
		split.emit(time - best_splits[QUARTERS - 1])
	# Only a lap with all its marks can be the one to beat.
	if better and _quarter == QUARTERS:
		best_splits = _splits.duplicate()
	_quarter = 1
	if not _final and race.laps > 1 and number == race.laps - 1:
		_final = true
		final_lap.emit()


func _follow_place(dt: float) -> void:
	if race.time < SETTLE:
		return
	var now := race.position_of(player)
	if _place == 0:
		_place = now
	if now == _place:
		_candidate = now
		_held = 0.0
		return
	if now != _candidate:
		_candidate = now
		_held = 0.0
	_held += dt
	if _held >= PLACE_HOLD - 0.0001:
		var before := _place
		_place = now
		place_changed.emit(now, before)


func _follow_way(dt: float) -> void:
	if player >= race.cars.size() or not is_instance_valid(race.cars[player]):
		return
	var car := race.cars[player]
	# A rescue puts the car back the right way round.
	if player < race.rescues.size() and race.rescues[player] != _rescues:
		_rescues = race.rescues[player]
		_hint = -1
		_set_wrong(false)
	var at := race.track.locate(car.global_position if car.is_inside_tree() else car.position, _hint)
	_hint = int(at.z)
	var along := car.linear_velocity.dot(race.track.dir[_hint])
	if along < -BACK_SPEED:
		_backwards += dt
		if _backwards >= BACK_TIME:
			_set_wrong(true)
	else:
		_backwards = 0.0
		if along > FORWARD_SPEED:
			_set_wrong(false)


func _set_wrong(on: bool) -> void:
	if not on:
		_backwards = 0.0
	if on != _wrong:
		_wrong = on
		wrong_way.emit(on)
