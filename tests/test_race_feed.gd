extends TestCase

const DT := 1.0 / 120.0

var race: Race
var feed: RaceFeed
var car: Car
var places: Array = []
var splits: Array = []
var finals := 0
var fastest: Array = []
var ways: Array = []
var _s: PackedFloat32Array = []

static var _track: Track


## A race driven by hand: the test moves the timers, the order and the clock.
func _fresh(laps := 3, count := 3) -> void:
	if _track == null:
		_track = Track.build(load("res://data/tracks/loop.tres"), false)
	race = Race.new()
	race.track = _track
	race.laps = laps
	race.state = Race.State.RACING
	car = Car.new()
	car.spec = load("res://data/cars/coupe.tres")
	race.rescues.resize(count)
	_s.resize(count)
	for i in count:
		var timer := LapTimer.new()
		timer.setup(_track, laps if laps > 0 else Race.ENDLESS)
		race.timers.append(timer)
		race.cars.append(car)
		race.names.append("You" if i == 0 else "Rival %d" % i)
		race.order.append(i)
		_s[i] = _track.length - 10.0
		timer.update(_s[i], 0.0)
	feed = RaceFeed.new()
	feed.setup(race, 0)
	places = []
	splits = []
	finals = 0
	fastest = []
	ways = []
	feed.place_changed.connect(func(now: int, before: int) -> void: places.append([now, before]))
	feed.split.connect(func(d: float) -> void: splits.append(d))
	feed.final_lap.connect(func() -> void: finals += 1)
	feed.fastest_lap.connect(func(who: String, time: float) -> void: fastest.append([who, time]))
	feed.wrong_way.connect(func(on: bool) -> void: ways.append(on))


func _done() -> void:
	feed.free()
	race.free()
	car.free()


## Moves car i on along the lap at a speed, the feed watching.
func _drive(metres: float, speed := 30.0, i := 0) -> void:
	var left := metres
	while left > 0.0001:
		var move := minf(speed * DT, left)
		left -= move
		_s[i] = fposmod(_s[i] + move, _track.length)
		race.time += move / speed
		race.timers[i].update(_s[i], move / speed)
		feed.update(move / speed)


func _wait(seconds: float) -> void:
	for k in roundi(seconds / DT):
		race.time += DT
		feed.update(DT)


func test_splits_against_the_best_lap() -> void:
	_fresh(4)
	var lap := _track.length
	_drive(10.5 + lap)
	check(splits.is_empty(), "nothing to compare the first lap with")
	check(feed.best_splits.size() == 4, "first lap kept")
	near(feed.best_splits[3], (lap + 10.0) / 30.0, 0.05, "lap time")
	near(feed.best_splits[0], (lap * 0.25 + 10.0) / 30.0, 0.05, "quarter")
	_drive(lap, 40.0)
	check(splits.size() == 4, "four a lap: %d" % splits.size())
	if splits.size() == 4:
		near(splits[0], lap * 0.25 / 40.0 - (lap * 0.25 + 10.0) / 30.0, 0.05, "ahead at the first quarter")
		near(splits[3], lap / 40.0 - (lap + 10.0) / 30.0, 0.05, "and at the line")
	near(feed.best_splits[3], lap / 40.0, 0.05, "the faster lap is the new mark")
	splits.clear()
	_drive(lap, 20.0)
	check(splits.size() == 4 and splits[3] > 0.0, "behind")
	near(feed.best_splits[3], lap / 40.0, 0.05, "a slow lap changes nothing")
	_done()


func test_preset_splits_and_time_trial() -> void:
	_fresh(0, 1)
	feed.best_splits = PackedFloat32Array([10.0, 20.0, 30.0, 40.0])
	_drive(10.0 + _track.length * 0.26)
	check(splits.size() == 1, "split on the first lap")
	if splits.size() == 1:
		near(splits[0], (_track.length * 0.25 + 10.0) / 30.0 - 10.0, 0.05, "against the saved lap")
	_drive(_track.length * 3.0)
	check(splits.size() == 13 and finals == 0, "endless: splits, no final lap: %d %d" % [splits.size(), finals])
	_done()


func test_final_lap_once_and_nothing_after_the_flag() -> void:
	_fresh(3)
	_drive(10.5 + _track.length * 0.98)
	check(finals == 0, "lap 1")
	_drive(_track.length)
	check(finals == 0, "lap 2 of 3")
	_drive(_track.length)
	check(finals == 1, "on the last lap")
	_drive(_track.length * 1.5)
	check(finals == 1 and race.timers[0].finished, "once")
	# Four quarters of laps 2 and 3, none after.
	check(splits.size() == 8, "no split past the finish: %d" % splits.size())
	_done()
	_fresh(1)
	_drive(10.0 + _track.length * 1.1)
	check(finals == 0, "a one lap race has no final lap call")
	_done()


func test_fastest_lap() -> void:
	_fresh(5)
	_drive(10.5 + _track.length, 40.0, 1)
	_drive(10.5 + _track.length, 30.0, 0)
	check(fastest.is_empty(), "not for lap 1")
	_drive(_track.length, 30.0, 0)
	check(fastest.size() == 1 and fastest[0][0] == "You", "first lap 2")
	_drive(_track.length, 35.0, 1)
	check(fastest.size() == 2 and fastest[1][0] == "Rival 1", "a rival beats it")
	near(fastest[-1][1], _track.length / 35.0, 0.05, "time")
	_drive(_track.length, 32.0, 0)
	check(fastest.size() == 2, "slower is not news")
	_done()


func test_places() -> void:
	_fresh()
	race.order.assign([1, 2, 0])
	_wait(2.0)
	race.order.assign([0, 1, 2])
	_wait(0.9)
	check(places.is_empty(), "nothing at the start")
	_wait(0.6)
	check(places.is_empty(), "the place after the start is where one begins")
	race.order.assign([1, 0, 2])
	_wait(0.3)
	race.order.assign([0, 1, 2])
	_wait(1.0)
	check(places.is_empty(), "a flicker does not count")
	for k in 10:
		race.order.assign([1, 0, 2] if k % 2 == 0 else [0, 1, 2])
		_wait(0.25)
	check(places.is_empty(), "door to door says nothing")
	race.order.assign([1, 0, 2])
	_wait(0.3)
	check(places.is_empty(), "not yet")
	_wait(0.2)
	check(places == [[2, 1]], "lost a place: %s" % [places])
	_wait(2.0)
	check(places.size() == 1, "said once")
	# Down one more and straight back up two: one call from where it was.
	race.order.assign([1, 2, 0])
	_wait(0.2)
	race.order.assign([0, 1, 2])
	_wait(0.5)
	check(places.size() == 2 and places[1] == [1, 2], "won it back: %s" % [places])
	_done()


## Puts the car on the road, moving along it at a speed (negative is backwards).
func _move(speed: float, seconds: float) -> void:
	var at := _track.pose(100.0, 0.0)
	car.transform = at
	car.linear_velocity = _track.dir[roundi(100.0 / _track.step)] * speed
	_wait(seconds)


func test_wrong_way() -> void:
	_fresh()
	_move(0.0, 5.0)
	check(ways.is_empty(), "standing")
	_move(-2.5, 5.0)
	check(ways.is_empty(), "backing out of a wall")
	_move(-10.0, 1.3)
	_move(20.0, 0.2)
	_move(-10.0, 1.3)
	check(ways.is_empty(), "a spin is not it")
	_move(-10.0, 0.4)
	check(ways == [true], "driving back: %s" % [ways])
	_move(0.0, 2.0)
	_move(-3.0, 1.0)
	check(ways == [true], "stays while stopped or crawling back")
	_move(8.0, 0.1)
	check(ways == [true, false], "off going forward")
	_move(-10.0, 2.0)
	race.rescues[0] += 1
	_move(0.0, 0.1)
	check(ways == [true, false, true, false], "a rescue clears it: %s" % [ways])
	_done()
	_fresh()
	race.state = Race.State.COUNTDOWN
	_move(-10.0, 3.0)
	check(ways.is_empty(), "not before go")
	_done()


func test_setup_again() -> void:
	_fresh()
	feed.setup(race, 0)
	_drive(10.0 + _track.length * 2.0)
	check(finals == 1 and splits.size() == 4, "signals once after a second setup: %d %d" % [finals, splits.size()])
	_done()


## With the real race and AI drivers: the feed runs by itself in the tree.
func test_live_race() -> void:
	var t := Track.build(load("res://data/tracks/loop.tres"), false)
	var line := RacingLine.build(t, load("res://data/cars/coupe.tres"))
	var cars: Array[Car] = []
	var drivers: Array[AiDriver] = []
	for i in 2:
		var c := Car.new()
		c.spec = load("res://data/cars/coupe.tres")
		c.ground = t.ground
		tree.root.add_child(c)
		cars.append(c)
		var d := AiDriver.new()
		d.setup(c, t, line, load("res://data/drivers/%s.tres" % ["salmela", "holt"][i]), 2, 10 + i)
		drivers.append(d)
	var live := Race.new()
	tree.root.add_child(live)
	live.rng.seed = 4
	live.setup(t, cars, drivers, 2)
	var f := RaceFeed.new()
	tree.root.add_child(f)
	f.setup(live, 0)
	var got := {"splits": 0, "final": 0, "wrong": 0, "fastest": 0}
	f.split.connect(func(_d: float) -> void: got.splits += 1)
	f.final_lap.connect(func() -> void: got.final += 1)
	f.wrong_way.connect(func(on: bool) -> void: got.wrong += int(on))
	f.fastest_lap.connect(func(_w: String, _t: float) -> void: got.fastest += 1)
	live.start_countdown()
	for k in 120 * 150:
		await tree.physics_frame
		if live.timers[0].finished:
			break
	check(live.timers[0].finished, "the car finished")
	check(got.splits == 4 and got.final == 1 and got.wrong == 0 and got.fastest >= 1, "a clean race: %s" % got)
	f.queue_free()
	live.queue_free()
	for c in cars:
		c.queue_free()
	await ticks(2)
