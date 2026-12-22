class_name Race
extends Node
## Race control: the grid, the lights, timing, the order, and putting stranded cars back.
## Runs before the cars in each physics tick, so the drivers' inputs act in the same tick.

signal light(count: int)
signal go
signal car_finished(i: int)
## Car i came back to the road further along than it drove, and was put back where it left.
signal cut(i: int)
## Car i drove into the sea.
signal splash(i: int)
signal over

enum State { GRID, COUNTDOWN, RACING, FINISHED }

const LIGHTS := 5
const ENDLESS := 1 << 30
## Spacing of the leader's time marks, for gaps.
const MARK := 10.0
const FLIPPED_TIME := 2.5
const STALLED_TIME := 7.0
const FAR := 45.0
## Deeper in the sea than this, metres, a car is fished out.
const WADE := 0.5
## This close to the road edge still counts as the track.
const VERGE := 5.0

var state := State.GRID
var track: Track
var cars: Array[Car] = []
var drivers: Array[AiDriver] = []
var timers: Array[LapTimer] = []
var names: PackedStringArray = []
var order: Array[int] = []
var laps := 0
## Seconds since go.
var time := 0.0
## Rescues so far, per car.
var rescues: PackedInt32Array = []
## Set before start_countdown to make the hold after the last light repeatable.
var rng := RandomNumberGenerator.new()

var _clock := 0.0
var _lit := 0
var _hold := 0.0
var _finish_order: Array[int] = []
var _retired: PackedByteArray = []
var _marks: PackedFloat32Array = []
## Where on the lap each car's timer is, and how far the car has driven since it left the road there.
var _s: PackedFloat32Array = []
var _astray: PackedFloat32Array = []
var _hint: PackedInt32Array = []
var _good: PackedFloat32Array = []
var _flipped: PackedFloat32Array = []
var _stall: PackedFloat32Array = []
## Metres each car has gone along the road, back again counting down, and the most of that at the last sign of life.
## Not the timer's progress: that is the furthest ever, which a rescued car first has to win back.
var _along: PackedFloat32Array = []
var _stall_at: PackedFloat32Array = []
var _active: Array[Car] = []
var _over := false


func _init() -> void:
	process_physics_priority = -10


## Cars must be in the tree. A null driver is the player. 0 laps runs for ever.
## slots: the grid slot of each car, 0 = pole. Empty means the order of the cars.
func setup(t: Track, race_cars: Array[Car], race_drivers: Array[AiDriver], lap_count: int, slots: Array[int] = []) -> void:
	track = t
	cars = race_cars
	drivers = race_drivers
	laps = lap_count
	state = State.GRID
	time = 0.0
	_over = false
	_finish_order.clear()
	_marks.clear()
	_active = race_cars.duplicate()
	var n := cars.size()
	for a: PackedFloat32Array in [_good, _flipped, _stall, _stall_at]:
		a.clear()
	rescues.resize(n)
	rescues.fill(0)
	_retired.resize(n)
	_retired.fill(0)
	_hint.resize(n)
	_hint.fill(-1)
	_good.resize(n)
	_flipped.resize(n)
	_flipped.fill(0.0)
	_stall.resize(n)
	_stall.fill(0.0)
	_s.resize(n)
	_astray.resize(n)
	_astray.fill(0.0)
	_along.resize(n)
	_along.fill(0.0)
	_stall_at.resize(n)
	_stall_at.fill(-INF)
	timers.clear()
	names.clear()
	order.clear()
	for i in n:
		var car := cars[i]
		car.ground = t.ground
		car.frozen = true
		car.reset_to(t.grid_pose(slots[i] if slots.size() == n else i))
		var timer := LapTimer.new()
		timer.setup(t, laps if laps > 0 else ENDLESS)
		timers.append(timer)
		names.append(drivers[i].profile.name if drivers[i] != null else "You")
		order.append(i)
		_good[i] = t.locate(car.global_position).x
		_s[i] = _good[i]
		if drivers[i] != null:
			drivers[i].cool_down = false
			drivers[i].reset()
	if slots.size() == n:
		order.sort_custom(func(a: int, b: int) -> bool: return slots[a] < slots[b])


func start_countdown() -> void:
	if state != State.GRID:
		return
	state = State.COUNTDOWN
	_clock = 0.0
	_lit = 0
	_hold = rng.randf_range(0.4, 1.8)


func position_of(i: int) -> int:
	return order.find(i) + 1


## Seconds behind the leader: at the flag once finished, else when the leader was where car i is now.
func gap_to_leader(i: int) -> float:
	if order.is_empty() or i == order[0]:
		return 0.0
	if timers[i].finished:
		return timers[i].total - timers[order[0]].total
	var k := int(maxf(0.0, timers[i].progress) / MARK)
	if _marks.is_empty():
		return 0.0
	return maxf(0.0, time - _marks[mini(k, _marks.size() - 1)])


## One row per car, first place first.
func results() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for p in order.size():
		var i := order[p]
		rows.append({"name": names[i], "position": p + 1, "total": timers[i].total, "best": timers[i].best,
				"gap": gap_to_leader(i), "finished": timers[i].finished})
	return rows


## The car has left the race (quit, or removed from the world). It stays where it is in the order.
func retire(i: int) -> void:
	_retired[i] = 1
	_active.erase(cars[i])
	_check_over()


func _physics_process(dt: float) -> void:
	if state == State.GRID:
		_drive(dt)
		return
	if state == State.COUNTDOWN:
		_clock += dt
		if _lit < LIGHTS and _clock >= _lit + 1:
			_lit += 1
			light.emit(_lit)
		if _lit == LIGHTS and _clock >= LIGHTS + _hold:
			state = State.RACING
			for car in _active:
				if is_instance_valid(car):
					car.frozen = false
					# The freeze held it. Drivers who are pulling it say so again in the same tick.
					car.input.handbrake = 0.0
			go.emit()
		_drive(dt)
		return
	time += dt
	for i in cars.size():
		if _retired[i] == 1:
			continue
		if not is_instance_valid(cars[i]):
			_retired[i] = 1
			_active = _active.filter(func(c: Variant) -> bool: return is_instance_valid(c))
			_check_over()
			continue
		_follow(i, dt)
	_sort()
	_drive(dt)


func _drive(dt: float) -> void:
	for i in cars.size():
		if drivers[i] != null and _retired[i] == 0 and is_instance_valid(cars[i]):
			drivers[i].update(dt, _active)


func _follow(i: int, dt: float) -> void:
	var car := cars[i]
	var timer := timers[i]
	var at := track.locate(car.global_position, _hint[i])
	_hint[i] = int(at.z)
	var was := timer.finished
	if not _advance(i, at, dt):
		cut.emit(i)
		rescue(i)
		return
	while timer.progress >= _marks.size() * MARK:
		_marks.append(time)
	if timer.finished and not was:
		_finish_order.append(i)
		if drivers[i] != null:
			drivers[i].cool_down = true
		car_finished.emit(i)
		_check_over()

	var up := car.global_basis.y.y
	var off := car.global_position - track.pos[_hint[i]]
	var far := Vector2(off.x, off.z).length()
	var forward := -car.global_basis.z
	if up > 0.8 and absf(at.y) < track.half_width[_hint[i]] and forward.dot(track.dir[_hint[i]]) > 0.5 \
			and car.speed > 3.0:
		_good[i] = at.x
	_flipped[i] = _flipped[i] + dt if up < 0.35 else 0.0
	var stranded := _flipped[i] > FLIPPED_TIME or off.y < -8.0 or far > FAR
	if drivers[i] != null:
		_stall[i] += dt
		if _stall_at[i] == -INF or _along[i] > _stall_at[i] + 3.0 or timer.finished:
			_stall_at[i] = _along[i]
			_stall[i] = 0.0
		stranded = stranded or _stall[i] > STALLED_TIME
	if car.global_position.y < track.sea - WADE:
		splash.emit(i)
		stranded = true
	if stranded:
		rescue(i)


## Moves the timer of car i along. Off the road it stands still. False if the car took a short cut: it is
## back on the road, but further along than it has driven.
func _advance(i: int, at: Vector3, dt: float) -> bool:
	if absf(at.y) > track.half_width[_hint[i]] + VERGE:
		_astray[i] += cars[i].linear_velocity.length() * dt
		timers[i].update(_s[i], dt)
		return true
	var gain := wrapf(at.x - _s[i], -track.length * 0.5, track.length * 0.5)
	if gain > _astray[i] * 1.1 + 8.0:
		timers[i].update(_s[i], dt)
		return false
	_along[i] += gain
	# In short steps, because the timer takes a long one for a jump.
	while gain > 10.0:
		gain -= 10.0
		timers[i].update(at.x - gain, 0.0)
	timers[i].update(at.x, dt)
	_s[i] = at.x
	_astray[i] = 0.0
	return true


## Puts car i back where it was last going well: on the road, the right way, at rest and clear of the others.
func rescue(i: int) -> void:
	if state == State.GRID or state == State.COUNTDOWN:
		return
	var car := cars[i]
	var s := _good[i]
	var d := 0.0
	var found := false
	for back in 16:
		s = fposmod(_good[i] - back * 6.0, track.length)
		for side: float in [0.0, -2.6, 2.6]:
			var p := track.point(s, side)
			var free := true
			for j in cars.size():
				if j == i or _retired[j] == 1 or not is_instance_valid(cars[j]):
					continue
				# Not on top of a car, nor right in front of one at speed.
				if cars[j].global_position.distance_to(p) < 6.0 \
						or fposmod(s - _s[j], track.length) < 6.0 + maxf(cars[j].speed, 0.0):
					free = false
					break
			if free:
				d = side
				found = true
				break
		if found:
			break
	var xform := track.pose(s, d)
	xform.origin.y += 0.05
	car.reset_to(xform)
	_hint[i] = -1
	_s[i] = s
	_astray[i] = 0.0
	timers[i].update(s, 0.0)
	_flipped[i] = 0.0
	_stall[i] = 0.0
	_stall_at[i] = _along[i]
	rescues[i] += 1
	if drivers[i] != null:
		drivers[i].reset()


## Finished cars in the order they finished, then the rest by distance.
func _sort() -> void:
	# Insertion sort in place: nearly sorted every tick, and no allocations.
	for a in range(1, order.size()):
		var i := order[a]
		var b := a - 1
		while b >= 0 and _ahead(i, order[b]):
			order[b + 1] = order[b]
			b -= 1
		order[b + 1] = i


func _ahead(i: int, j: int) -> bool:
	if timers[i].finished or timers[j].finished:
		if timers[i].finished and timers[j].finished:
			return _finish_order.find(i) < _finish_order.find(j)
		return timers[i].finished
	return timers[i].progress > timers[j].progress + 0.01


func _check_over() -> void:
	if _over or state != State.RACING:
		return
	var player := drivers.find(null)
	var all := true
	for i in cars.size():
		if not timers[i].finished and _retired[i] == 0:
			all = false
	if all or player >= 0 and timers[player].finished:
		_over = true
		_sort()
		state = State.FINISHED
		over.emit()
