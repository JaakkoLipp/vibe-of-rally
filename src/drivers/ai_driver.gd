class_name AiDriver
extends RefCounted
## Drives one car through the same CarInput as the player, and through nothing else: it reads the car and the
## others, and steers, pedals and shifts. It never looks for the player in particular.

## Grip the driver dares to use, per skill level (easy, medium, hard).
const CORNER_USE: Array[float] = [0.72, 0.83, 0.93]
const BRAKE_USE: Array[float] = [0.52, 0.64, 0.76]
const REACTION: Array[float] = [0.45, 0.3, 0.18]
const MISTAKES: Array[float] = [1.8, 1.0, 0.55]
## Chance at a braking zone that someone sitting on the tail forces an error.
const NERVES: Array[float] = [0.6, 0.45, 0.25]
## Random aim error in metres.
const WANDER: Array[float] = [0.35, 0.18, 0.07]

const THINK := 0.04
## Centre to centre distance side by side: a car's width and 0.6 m.
const SIDE := 2.3
const LONG := 4.3
## Road a car's centre stays inside when off the line.
const EDGE := 1.05

enum Mistake { NONE, LATE_BRAKE, MISS_APEX, CLUMSY_FOOT, MISSED_GEAR, RUN_WIDE }

var car: Car
var track: Track
var line: RacingLine
var profile: DriverProfile
var level := 1
## After the flag: keep going, gently.
var cool_down := false
## Mistakes made so far: {s, kind}.
var mistakes: Array[Dictionary] = []
## Times it has had to back up or turn round.
var recoveries := 0
## Speed it is aiming for now, m/s, and metres it has moved off its own line.
var target_speed := 0.0
var shift := 0.0

var _rng := RandomNumberGenerator.new()
var _engine := EngineModel.new()
## Speed this driver wants at every sample.
var _plan: PackedFloat32Array
## The same for a car that has to stay on its side of the road.
var _side_plan: PackedFloat32Array = []
## Both again with later braking, for a move on someone.
var _late_plan: PackedFloat32Array = []
var _late_side: PackedFloat32Array = []
## Seconds left of going for the brakes late.
var _attack := 0.0
## Samples where braking starts.
var _zones: PackedByteArray
var _hint := -1
var _hints: PackedInt32Array
var _s := 0.0
var _d := 0.0
var _driven := 0.0
var _think := 0.0
var _go_wait := 0.0
var _shift_goal := 0.0
var _speed_cap := INF
## What the car being followed does, m/s^2: without it the follower always lags a tow rope behind.
var _cap_accel := 0.0
var _room_low := -INF
var _room_high := INF
var _throttle := 0.0
var _brake := 0.0
var _wheel := 0.0
var _abs := 1.0
var _foot := 1.0
var _gear := 1
var _gear_wait := 0.0
var _pass_side := 0.0
var _pass_hold := 0.0
var _stuck := 0.0
var _boxed := 0.0
var _want_back := false
var _reverse := 0.0
var _turning := false
var _turn_time := 0.0
var _turn_back := false
## Which way it swings round, +1 left. Kept for the whole turn, or one half undoes the other.
var _turn_dir := 1.0
## Seconds it has been held up by a slower car.
var _press := 0.0
## Seconds it has had a car right behind.
var _hunted := 0.0
## Which way the bend it is running wide in turns, +1 left.
var _wide := 0.0
var _mistake := Mistake.NONE
var _mistake_time := 0.0
var _zone_last := -1
var _wander := 0.0
var _wander_goal := 0.0
var _wander_time := 0.0


func setup(c: Car, t: Track, racing_line: RacingLine, who: DriverProfile, skill: int, seed_value: int) -> void:
	car = c
	track = t
	line = racing_line
	profile = who
	level = clampi(skill, 0, 2)
	_rng.seed = seed_value
	_engine.setup(c.spec)
	_think = fposmod(seed_value * 0.0137, THINK)
	_build_plan()
	reset()


## Forgets what it was doing, after being put back on the road.
func reset() -> void:
	_hint = -1
	_throttle = 0.0
	_brake = 0.0
	_wheel = 0.0
	_abs = 1.0
	_foot = 1.0
	_gear = 1
	_stuck = 0.0
	_boxed = 0.0
	_reverse = 0.0
	_turning = false
	_press = 0.0
	_hunted = 0.0
	_pass_hold = 0.0
	_attack = 0.0
	_mistake = Mistake.NONE
	_mistake_time = 0.0
	shift = 0.0
	_shift_goal = 0.0
	_speed_cap = INF
	_cap_accel = 0.0
	_go_wait = REACTION[level] * _rng.randf_range(0.7, 1.3)


## Planned speed s metres along the lap.
func plan_at(s: float) -> float:
	var u := fposmod(s, track.length) / track.step
	var i := int(u) % track.count
	return lerpf(_plan[i], _plan[(i + 1) % track.count], u - floorf(u))


## The same for a car that is not on its own line and has to take the bends as the road gives them.
func side_at(s: float) -> float:
	var u := fposmod(s, track.length) / track.step
	var i := int(u) % track.count
	return lerpf(_side_plan[i], _side_plan[(i + 1) % track.count], u - floorf(u))


## The speed for s, `blend` of the way from the line to the side of it.
func _speed_for(s: float, blend: float) -> float:
	var u := fposmod(s, track.length) / track.step
	var i := int(u) % track.count
	var j := (i + 1) % track.count
	var f := u - floorf(u)
	var own := _late_plan if _attack > 0.0 else _plan
	var side := _late_side if _attack > 0.0 else _side_plan
	return lerpf(lerpf(own[i], own[j], f), lerpf(side[i], side[j], f), blend)


## Where this driver runs when alone, metres right of the centre.
func own_offset(s: float) -> float:
	return line.offset_at(s) * profile.line_use + profile.line_bias


func _build_plan() -> void:
	var n := track.count
	var use := CORNER_USE[level] * profile.corner_speed * profile.corner_speed
	_plan.resize(n)
	_side_plan.resize(n)
	_zones.resize(n)
	var bends := PackedFloat32Array()
	bends.resize(n)
	for i in n:
		_plan[i] = line.corner[i] * sqrt(use)
		# Smoothed over a car length or two, like the way a car can actually go.
		for k in range(-2, 3):
			bends[i] += track.curvature[posmod(i + k, n)] * 0.2
		_side_plan[i] = minf(_plan[i], sqrt(use * line.grip[i] * 9.81 / maxf(absf(bends[i]), 0.0005)))
	_late_plan = _plan.duplicate()
	_late_side = _side_plan.duplicate()
	var braking := BRAKE_USE[level] * (0.72 + 0.52 * profile.brake_late)
	var late := minf(braking * 1.18, maxf(braking, 0.95))
	_brake_into(_plan, line.curvature, braking)
	_brake_into(_side_plan, bends, braking)
	_brake_into(_late_plan, line.curvature, late)
	_brake_into(_late_side, bends, late)
	_zones.fill(0)
	var since := 0
	for i in n:
		since += 1
		if since > 25 and _plan[i] - _plan[(i + 4) % n] > 1.0:
			_zones[i] = 1
			since = 0


## Lowers the speeds before every bend to what the brakes can still take off in time.
func _brake_into(plan: PackedFloat32Array, bends: PackedFloat32Array, braking: float) -> void:
	var n := plan.size()
	for j in range(2 * n - 1, -1, -1):
		var i := j % n
		var next := (i + 1) % n
		var v := plan[next]
		var mu := line.grip[i] * 9.81
		var used := v * v * absf(bends[next]) / mu
		var slow := mu * braking * sqrt(maxf(0.15, 1.0 - used * used))
		plan[i] = minf(plan[i], sqrt(v * v + 2.0 * slow * track.step))


## Held to one side of the road by a car alongside, there is no cutting of corners: the bend is as tight as the
## road. The speed for that, INF if our own way fits between low and high.
func _squeezed(low: float, high: float, v: float) -> float:
	var most := 0.0
	var reach := 20.0 + v * 1.8
	var at := 0.0
	while at < reach:
		var own := own_offset(_s + at)
		most = maxf(most, maxf(low - own, own - high))
		at += 8.0
	if most < 0.4:
		return INF
	var s := _s + v * 0.16
	var i := int(fposmod(s, track.length) / track.step) % track.count
	return lerpf(plan_at(s), _side_plan[i], clampf((most - 0.4) / 1.6, 0.0, 1.0))


## One physics tick. Call before the car steps.
func update(dt: float, cars: Array[Car]) -> void:
	var input := car.input
	input.auto_clutch = true
	input.steer_held = true
	input.quick_handbrake = false
	input.clutch = 0.0
	var at := track.locate(car.global_position, _hint)
	_hint = int(at.z)
	_s = at.x
	_d = at.y
	if car.frozen:
		# On the grid: first gear, engine held near the launch revs.
		var goal := car.spec.launch_rpm * (0.85 + 0.15 * profile.throttle_aggression)
		_throttle = clampf(_throttle + (goal - car.rpm) * 0.00002, 0.05, 0.8)
		input.throttle = _throttle
		input.brake = 0.0
		input.handbrake = 1.0
		input.gear_request = 1
		input.steer_target = 0.0
		return
	input.handbrake = 0.0
	if _go_wait > 0.0:
		# Not awake yet: hold the car in first, whatever the pedals did before a rescue.
		_go_wait -= dt
		input.throttle = _throttle
		input.brake = 0.0
		input.handbrake = 1.0
		input.gear_request = 1
		input.steer_target = 0.0
		return
	var basis := car.global_basis
	var forward := -basis.z
	var v := car.speed
	var i := _hint
	var heading := forward.x * track.dir[i].x + forward.z * track.dir[i].z
	_driven += maxf(0.0, v * heading) * dt
	_think -= dt
	if _think <= 0.0:
		_think += THINK
		_look(cars)
	_err(dt)
	_attack -= dt
	if _recover(dt, heading, forward):
		return
	_steer(dt, basis, v)
	_pedals(dt, v)
	_gears(dt, v)


# --- Traffic ---

func _look(cars: Array[Car]) -> void:
	if _hints.size() != cars.size():
		_hints.resize(cars.size())
		_hints.fill(-1)
	var v := maxf(0.0, car.speed)
	var own := own_offset(_s + 6.0 + v * 0.4)
	var half := track.half_width[_hint] - EDGE
	var low := -half
	var high := half
	# The part of that which cars right beside us take.
	var side_low := -half
	var side_high := half
	var cap := INF
	var cap_accel := 0.0
	var goal := own
	var passing := false
	var opening := _driven < 220.0
	var behind := false
	_want_back = false
	# Positive = the inside of the next bend is to the right.
	var inside := 0.0
	for k in 7:
		var bend := line.curvature_at(_s + 10.0 + k * 22.0)
		if absf(bend) > 0.012:
			inside = -signf(bend)
			break
	var held := false
	var chased := false
	_pass_hold -= THINK
	for k in cars.size():
		var other := cars[k]
		if other == car or not is_instance_valid(other):
			continue
		var p := other.global_position
		var dx := p.x - car.global_position.x
		var dz := p.z - car.global_position.z
		if dx * dx + dz * dz > 90.0 * 90.0:
			continue
		var at := track.locate(p, _hints[k])
		_hints[k] = int(at.z)
		var ds := wrapf(at.x - _s, -track.length * 0.5, track.length * 0.5)
		var od := at.y
		var along := other.linear_velocity.x * track.dir[_hints[k]].x + other.linear_velocity.z * track.dir[_hints[k]].z
		var closing := v - along
		var apart := _d - od
		# Inside a bend the same stretch of lap is shorter.
		var bent := track.curvature[posmod(_hint + int(ds * 0.5 / track.step), track.count)]
		var real := ds * clampf(1.0 + bent * (_d + od) * 0.5, 0.55, 1.3)
		if absf(real) < LONG + 0.8:
			# Alongside: keep our side of them.
			if absf(apart) > 0.9:
				if apart > 0.0:
					side_low = maxf(side_low, od + SIDE + 0.3)
				else:
					side_high = minf(side_high, od - SIDE - 0.3)
				low = maxf(low, side_low)
				high = minf(high, side_high)
				if ds > 1.5 and absf(apart) < SIDE - 0.3:
					cap = minf(cap, along - 0.5)
				continue
		if ds < 0.0 and ds > -11.0 and absf(apart) < SIDE:
			behind = true
		if ds < -LONG and ds > -18.0 and closing < 2.0:
			chased = true
		if ds > 0.0:
			var stopped := along < 1.5
			# A car that has lost it is still on the move: aim past where it is going.
			if along < 6.0:
				var across := other.linear_velocity.x * track.right[_hints[k]].x + other.linear_velocity.z * track.right[_hints[k]].z
				od = clampf(od + across * clampf(ds / maxf(v, 8.0), 0.0, 1.0), -half - 1.0, half + 1.0)
				apart = _d - od
			var reach := 14.0 + v * (0.7 + 0.5 * profile.passing) + maxf(0.0, closing) * (2.5 if stopped else 1.2)
			if ds > reach:
				continue
			var there := own_offset(at.x)
			var in_way := absf(od - there) < SIDE + 0.5 or absf(od - _d) < SIDE
			if not in_way:
				continue
			var left := od - SIDE - 0.25
			var right := od + SIDE + 0.25
			var left_ok := left >= -half
			var right_ok := right <= half
			# Faster than them here if only the road were clear.
			var pace := plan_at(_s + 10.0) - along
			var wants := stopped or closing > 1.5 - profile.passing \
					or ds < 22.0 and _press > 0.4 + 1.6 * (1.0 - profile.passing) \
					or ds < 16.0 and pace > 3.0 - 2.0 * profile.passing and closing > -1.0
			# Stay in their tracks until close: moving off the line early only costs speed.
			if not stopped and _pass_hold <= 0.0 and ds > 10.0 + v * 0.4 + maxf(0.0, closing) * 2.5:
				wants = false
			# No move in or into a tight bend: there is no room to make it stick, only to weave behind them.
			if not stopped and closing < 4.0 and (absf(line.curvature_at(_s + 8.0)) > 0.045
					or _pass_hold <= 0.0 and absf(line.curvature_at(_s + 25.0)) > 0.045):
				wants = false
			# Nor where the line is about to cross the road: a move broken off there leaves us on the wrong side.
			if _pass_hold <= 0.0 and not stopped and absf(own_offset(_s + 10.0 + v * 1.4) - own_offset(_s + 10.0)) > 4.5:
				wants = false
			# Nor into a sweep that only the racing line gets through: off it, that is a spin.
			if _pass_hold <= 0.0 and not stopped and side_at(_s + v) < 0.72 * plan_at(_s + v):
				wants = false
			if wants and (left_ok or right_ok) and not (opening and not stopped):
				var side := _pass_side if _pass_hold > 0.0 else 0.0
				if side < 0.0 and not left_ok or side > 0.0 and not right_ok:
					side = 0.0
				if side == 0.0:
					if not left_ok:
						side = 1.0
					elif not right_ok:
						side = -1.0
					else:
						# The nearer side, leaning to the inside of the next bend.
						var cost_left := absf(left - _d) + (2.0 if inside > 0.0 else 0.0)
						var cost_right := absf(right - _d) + (2.0 if inside < 0.0 else 0.0)
						side = -1.0 if cost_left < cost_right else 1.0
				_pass_side = side
				_pass_hold = 1.2
				goal = right if side > 0.0 else left
				passing = true
				if ds < 8.0 + v * 0.35 and not stopped:
					_attack = 1.5
				# Be round them before getting there, whatever the line does.
				if ds < 9.0 + v * 0.7:
					if side > 0.0:
						low = maxf(low, od + SIDE + 0.2)
					else:
						high = minf(high, od - SIDE - 0.2)
			# Until we are clear to one side, do not run into them.
			if absf(apart) < SIDE - 0.25:
				var gap := LONG + (1.0 if passing else
						(2.5 + v * 0.24 * (1.3 - profile.passing) if opening else 1.7 + v * 0.09 * (1.3 - profile.passing)))
				var room := real - gap
				# acceleration.z is positive while they brake.
				var slow := maxf(0.0, along - maxf(0.0, other.acceleration.z) * 0.15)
				var allowed := sqrt(slow * slow + 2.0 * 7.5 * line.grip[_hint] * maxf(0.0, room))
				if room < 0.0:
					allowed = maxf(0.0, slow + room * 0.8)
				else:
					allowed = maxf(allowed, slow + minf(room, 5.0) * 0.6)
				# Already on the way out: close up for as long as it takes to get clear, not stay parked behind.
				if passing and apart * _pass_side > 0.4:
					var clear := maxf(0.4, (SIDE - 0.25 - absf(apart)) / 1.4)
					allowed = maxf(allowed, slow + maxf(0.0, real - LONG - 0.5) / clear)
				if stopped and passing:
					if ds > LONG + 2.5:
						# A way round: keep rolling so the wheel can take us past.
						allowed = maxf(allowed, 4.0)
					elif absf(v) < 1.0 and _reverse <= 0.0:
						# Too close to steer round it: give it a moment, then back off.
						_boxed += THINK
						if _boxed > 1.2:
							_boxed = 0.0
							_want_back = true
				if allowed < cap:
					cap = allowed
					cap_accel = clampf(-other.acceleration.z, -8.0, 6.0)
				if ds < 24.0 and allowed < plan_at(_s + 10.0) - 0.5:
					held = true
		elif ds > -16.0 and not passing and closing < -0.5 and profile.defending > 0.5 and inside != 0.0 \
				and not opening and ds < -LONG - 1.0:
			# Cover the inside, once, leaving room.
			goal = lerpf(own, inside * (half - 0.6), (profile.defending - 0.4) * 0.8)
	_press = clampf(_press + (THINK if held else -0.4 * THINK), 0.0, 3.0)
	_hunted = clampf(_hunted + (THINK if chased else -2.0 * THINK), 0.0, 6.0)
	# Not into someone waiting behind.
	if _want_back and not behind:
		_reverse = 2.2
		recoveries += 1
	if side_low > -half or side_high < half:
		cap = minf(cap, _squeezed(side_low, side_high, v))
	_speed_cap = cap
	_cap_accel = cap_accel
	_room_low = low
	_room_high = high
	# Against the line where the wheel aims, or a line that swings across the road takes the move with it.
	_shift_goal = goal - own_offset(_s + clampf(4.0 + 0.3 * v, 5.0, 18.0)) if passing else goal - own


# --- Mistakes ---

func _err(dt: float) -> void:
	_wander_time -= dt
	if _wander_time <= 0.0:
		_wander_time = 1.5
		_wander_goal = _rng.randf_range(-1.0, 1.0) * WANDER[level] * (1.3 - profile.smoothness * 0.6)
	_wander = move_toward(_wander, _wander_goal, dt * 0.25)
	if _mistake != Mistake.NONE:
		_mistake_time -= dt
		if _mistake_time <= 0.0:
			_mistake = Mistake.NONE
	# Each braking zone is one chance to get it wrong.
	var z := (_hint + 6) % track.count
	if z != _zone_last:
		_zone_last = z
		if _zones[z] == 1 and not cool_down:
			if _rng.randf() < profile.mistake_rate * MISTAKES[level]:
				make_mistake(_rng.randi_range(1, 4) as Mistake)
			elif _hunted > 2.0 and _one_bend() != 0.0 and _rng.randf() < NERVES[level] * (1.3 - profile.smoothness):
				# Watching the mirrors: in too deep and out wide, and there is the door.
				_hunted = 0.0
				_wide = _one_bend()
				make_mistake(Mistake.RUN_WIDE)


## +1 or -1 if the road ahead turns only that way, 0 if it is straight or changes over. Running wide in one half
## of an S ends in the trees of the other.
func _one_bend() -> float:
	var side := 0.0
	for k in 8:
		var bend := line.curvature_at(_s + 10.0 + k * 15.0)
		if absf(bend) > 0.008:
			if side != 0.0 and signf(bend) != side:
				return 0.0
			side = signf(bend)
	return side


## Starts one mistake now. Also used by the tests.
func make_mistake(kind: Mistake) -> void:
	_mistake = kind
	_mistake_time = [0.0, 3.0, 3.5, 2.5, 0.9, 3.5][kind]
	mistakes.append({"s": _s, "kind": kind})


# --- Recovery ---

## Stops a spin, turns round when facing the wrong way and backs off when stuck. True while doing so.
func _recover(dt: float, heading: float, forward: Vector3) -> bool:
	var input := car.input
	var v := car.speed
	var slip := Vector2(car.local_velocity.x, car.local_velocity.z).length()
	if not _turning and slip > 4.0 and (heading < -0.1 or absf(car.local_velocity.x) > 1.3 * absf(v)):
		# Spinning: both feet in until it has stopped. Catching it half way only drags it out.
		input.throttle = 0.0
		input.brake = 1.0
		input.handbrake = 1.0
		input.gear_request = 1
		_gear = 1
		_throttle = 0.0
		_brake = 1.0
		return true
	var r := track.right[_hint]
	if not _turning and heading < 0.0 and slip <= 4.0:
		_turning = true
		_turn_back = false
		_turn_time = 0.0
		recoveries += 1
		# The short way round; from dead backwards, towards the side with more road.
		var d := track.dir[_hint]
		_turn_dir = 1.0 if forward.z * d.x - forward.x * d.z > 0.0 else -1.0
		var side := car.global_basis.x.dot(r) * _d
		if heading < -0.75 and absf(side) > 0.5:
			_turn_dir = signf(side)
	if _turning:
		if heading > 0.65:
			_turning = false
			_stuck = 0.0
			_gear = 1
			return false
		_turn_time += dt
		var way := -1.0 if _turn_back else 1.0
		# Where the leading end is heading, and whether that runs out of room.
		var out := (forward.x * r.x + forward.z * r.z) * way
		var edge := absf(_d + out * 2.0) > track.half_width[_hint] + 1.2 and out * _d > 0.0
		if _turn_time > 0.6 and (edge or absf(v) < 0.5 and _turn_time > 1.2 or _turn_time > 4.0):
			_turn_back = not _turn_back
			_turn_time = 0.0
		_drive_at(_turn_back, _turn_dir * (-1.0 if _turn_back else 1.0), 0.55 if line.grip[_hint] > 0.45 else 0.45)
		return true
	if _reverse > 0.0:
		_reverse -= dt
		var side := _pass_side if _pass_hold > 0.0 else signf(own_offset(_s + 8.0) - _d)
		# Backing up with the wheel turned away swings the nose the other way.
		_drive_at(true, side * 0.6, 0.5)
		if _reverse <= 0.0:
			_gear = 1
		return true
	var wants := _speed_cap > 1.0 and input.throttle > 0.1 or _speed_cap <= 1.0
	_stuck = _stuck + dt if absf(v) < 1.0 and wants else maxf(0.0, _stuck - dt)
	if _stuck > 1.2:
		_stuck = 0.0
		_reverse = 1.4
		recoveries += 1
	return false


## Slow manoeuvring: brake to a stop before changing direction.
func _drive_at(back: bool, lock: float, throttle: float) -> void:
	var input := car.input
	var v := car.speed
	var wrong := v > 0.8 if back else v < -0.8
	input.gear_request = -1 if back else 1
	input.brake = 0.8 if wrong else (0.5 if absf(v) > 4.0 else 0.0)
	input.throttle = 0.0 if input.brake > 0.0 else throttle
	_wheel = move_toward(_wheel, lock * car.steer_range * 0.5, 9.0 / 120.0)
	input.steer_target = _wheel
	_gear = input.gear_request
	_throttle = input.throttle
	_brake = input.brake


# --- Wheel and pedals ---

func _steer(dt: float, basis: Basis, v: float) -> void:
	var speed := absf(v)
	var reach := clampf(4.0 + 0.3 * speed, 5.0, 18.0)
	# Passing moves are eased in; getting out of the way is quicker.
	var rate := 2.2 if absf(_shift_goal) > absf(shift) else 1.2
	shift = move_toward(shift, _shift_goal, dt * rate)
	var s := _s + reach
	var u := fposmod(s, track.length) / track.step
	var i := int(u) % track.count
	var j := (i + 1) % track.count
	var f := u - floorf(u)
	var half := lerpf(track.half_width[i], track.half_width[j], f)
	var aim := own_offset(s) + shift + _wander
	if _mistake == Mistake.MISS_APEX:
		aim += signf(line.curvature_at(s + 8.0)) * 1.8
	elif _mistake == Mistake.RUN_WIDE and line.curvature_at(s + 8.0) * _wide > 0.008:
		aim += _wide * 3.0
	var edge := half - (EDGE if absf(shift) > 0.2 else 0.6)
	# Give room by easing over: a swerve to a line far away ends off the other side of it.
	var low := minf(_room_low, _d + 1.6)
	var high := maxf(_room_high, _d - 1.6)
	aim = clampf(aim, minf(maxf(-edge, low), edge), maxf(minf(edge, high), -edge))
	var target := track.pos[i].lerp(track.pos[j], f) + track.right[i].lerp(track.right[j], f) * aim
	var to := target - car.global_position
	var x := to.dot(basis.x)
	var z := to.dot(basis.z)
	# Pure pursuit: the circle through the aim point. Left positive.
	var kappa := -2.0 * x / maxf(x * x + z * z, 4.0)
	var spec := car.spec
	var angle := atan(spec.wheelbase * kappa * (1.0 + 0.0012 * speed * speed))
	var yaw := car.angular_velocity.dot(basis.y)
	if v > 3.0:
		angle -= 0.09 * (yaw - v * line.curvature_at(_s + v * 0.15))
		# The tail stepping out: velocity points away from the nose, so follow it.
		var slide := atan2(car.local_velocity.x, v)
		var over := signf(slide) * maxf(0.0, absf(slide) - 0.06)
		angle -= over * 1.0
	var lock := car.steer_range * 0.5
	var goal := clampf(angle / deg_to_rad(spec.max_steer_deg), -1.0, 1.0) * lock
	var quick := 1.0 if absf(goal - _wheel) > 0.5 else 0.0
	var tau := lerpf(0.04 + 0.06 * profile.smoothness, 0.03, quick)
	_wheel = move_toward(_wheel, lerpf(_wheel, goal, minf(1.0, dt / tau)), 11.0 * dt)
	car.input.steer_target = _wheel


func _pedals(dt: float, v: float) -> void:
	var spec := car.spec
	var i := _hint
	var mu := line.grip[i] * 9.81
	var lead := v * 0.16
	var late := 0.0
	if _mistake == Mistake.LATE_BRAKE:
		late = 9.0
	# Off the line the bend is tighter than the plan counted on, and more so the further off.
	var off := maxf(absf(shift), absf(own_offset(_s) - _d) - 2.0)
	# Most where the line and the road disagree most; a move on a straightforward bend costs little.
	var tight := side_at(_s + lead) / maxf(plan_at(_s + lead), 1.0)
	var blend := clampf((off - 0.8) / 2.2, 0.0, 0.75 if tight < 0.8 else 0.4)
	var here := _speed_for(_s + lead - late, blend)
	var soon := _speed_for(_s + lead - late + 4.0, blend)
	var factor := 1.0
	var wanted := here * factor
	if _mistake == Mistake.RUN_WIDE and absf(line.curvature[i]) > 0.008:
		wanted *= 0.85
	if cool_down:
		wanted = minf(here * 0.7, 17.0)
	# Running wide of where we meant to be: back off until it comes back.
	var wide := (own_offset(_s) + shift - _d) * signf(-line.curvature[i])
	if absf(line.curvature[i]) > 0.012 and wide < -1.0:
		wanted *= maxf(0.85, 1.0 + (wide + 1.0) * 0.06)
	# Well off our own path and on the way over the edge: slow down for as much as it would overshoot.
	if absf(own_offset(_s) + shift - _d) > 1.2:
		var out := car.linear_velocity.dot(track.right[i])
		var soon_at := absf(_d + out * 0.8) if out * _d > 0.0 else absf(_d)
		# Not all at once: standing on the brakes or snapping the throttle shut in a bend spins the car.
		wanted *= clampf(1.0 - (soon_at - track.half_width[i] + 0.4) * 0.15, 0.65, 1.0)
	wanted = minf(wanted, _speed_cap)
	target_speed = wanted
	var slope := (soon * soon - here * here) / 8.0 if wanted >= here * factor - 0.01 else 0.0
	if v < wanted - 1.5:
		slope = maxf(slope, 0.0)
	if wanted == _speed_cap:
		slope = _cap_accel
	var resist := line._drag * v * v + car.wheels[0].surface.rolling_resistance * 9.81 \
			+ 4.0 * car.wheels[0].surface.plough * v / spec.mass
	# Held up behind someone, react harder.
	var accel := slope + (wanted - v) * (4.0 if wanted == _speed_cap else 1.8)

	var throttle := 0.0
	var brake := 0.0
	var driven_slip := 0.0
	var worst_slip := 0.0
	var front_slip := 0.0
	for w in car.wheels:
		if not w.grounded:
			continue
		worst_slip = maxf(worst_slip, w.slip_norm)
		if w.front:
			front_slip = maxf(front_slip, w.slip_norm)
		# Wheelspin only: the drag of a closed throttle also slips, and taking it for spin keeps the foot up.
		if w.driven_share > 0.0 and w.slip_long > 0.0:
			driven_slip = maxf(driven_slip, w.slip_norm)
	if accel < -resist - 0.4:
		brake = clampf((-accel - resist) * spec.mass * spec.wheel_radius / spec.brake_torque, 0.0,
				1.1 * mu * spec.mass * spec.wheel_radius / spec.brake_torque)
		_abs = clampf(_abs + (-5.0 if worst_slip > 1.35 and v > 3.0 else 2.0) * dt, 0.4, 1.0)
		brake *= _abs
		# Tires that are busy turning have little left for braking. Asking for more spins the car.
		var turning := minf(absf(v * car.angular_velocity.dot(car.global_basis.y)) / mu, 1.0)
		brake = minf(brake, maxf(0.2, sqrt(1.0 - turning * turning)) * mu * spec.mass * spec.wheel_radius / spec.brake_torque)
	else:
		var ratio := absf(spec.ratio(car.gear if car.gear > 0 else 1))
		var full := _engine.full_torque(car.rpm) * ratio * spec.efficiency / spec.wheel_radius / spec.mass
		throttle = clampf((accel + resist) / maxf(full, 0.5), 0.0, 1.0)
		# Cornering leaves less for the engine.
		var used := minf(1.0, v * v * absf(line.curvature[i]) / mu)
		var spare := sqrt(1.0 - used * used)
		# More driven wheels may use more of it, but a strong engine still has to wait for the exit.
		var share: float = minf(RacingLine.DRIVEN_SHARE[spec.drive], 0.6)
		throttle = minf(throttle, 0.15 + 0.2 * profile.throttle_aggression + spare * mu * share / maxf(full, 0.5))
		# Feel for wheelspin and for the tail coming round.
		var limit := 0.85 + 0.3 * profile.throttle_aggression
		var feel := clampf(1.0 - (driven_slip - limit) * 1.2, 0.15, 1.0)
		# The fronts ploughing on: power only pushes them wider. Not counted twice where they also drive.
		feel = minf(feel, clampf(1.0 - (front_slip - 1.05) * 1.5, 0.3, 1.0))
		var slide := absf(atan2(car.local_velocity.x, maxf(v, 4.0)))
		feel *= clampf(1.0 - (slide - 0.12) * 3.0, 0.25, 1.0)
		_foot = move_toward(_foot, feel, dt * (8.0 if feel < _foot else 2.5))
		throttle *= _foot
	if _mistake == Mistake.CLUMSY_FOOT and brake == 0.0:
		throttle = 1.0 if fposmod(_mistake_time, 0.9) > 0.35 else 0.0
	if wanted < 0.5 and v < 2.0:
		brake = 0.6
		throttle = 0.0
	var up := 3.0 + 5.0 * profile.throttle_aggression
	_throttle = move_toward(_throttle, throttle, dt * (up if throttle > _throttle else 12.0))
	_brake = move_toward(_brake, brake, dt * (7.0 if brake > _brake else 10.0))
	car.input.throttle = _throttle if _brake < 0.05 else 0.0
	car.input.brake = _brake


func _gears(dt: float, v: float) -> void:
	var spec := car.spec
	_gear_wait -= dt
	_gear = clampi(_gear, 1, spec.top_gear())
	if _gear_wait <= 0.0:
		# Road speed, so spinning wheels do not trigger a change.
		var per := absf(v) / spec.wheel_radius * Car.RPM
		if _gear < spec.top_gear() and per * spec.ratio(_gear) > spec.redline * 0.93:
			_gear += 1
			_gear_wait = 0.6
			if _mistake == Mistake.MISSED_GEAR:
				_gear -= 1
				car.input.gear_request = 0
				_gear_wait = 0.1
				return
		elif _gear > 1 and per * spec.ratio(_gear - 1) < spec.redline * (0.74 if _brake > 0.1 else 0.66):
			_gear -= 1
			_gear_wait = 0.35
	if _mistake == Mistake.MISSED_GEAR and _mistake_time > 0.3 and car.input.gear_request == 0:
		return
	car.input.gear_request = _gear
