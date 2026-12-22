## The winter race is in test_race_winter.gd, so each file stays short.
extends TestCase

const TICK := 1.0 / 120.0
const FIELD := ["salmela", "holt", "brzeg", "caldeira", "pellow", "holt"]

static var _tracks: Dictionary = {}
static var _lines: Dictionary = {}

var race: Race
var track: Track
var cars: Array[Car] = []
var drivers: Array[AiDriver] = []
## Touches between cars, each new contact once.
var contacts := 0


func _build(winter: bool, count: int, laps: int, player := -1) -> void:
	if not _tracks.has(winter):
		_tracks[winter] = Track.build(load("res://data/tracks/loop.tres"), winter)
		_lines[winter] = RacingLine.build(_tracks[winter], load("res://data/cars/coupe.tres"))
	track = _tracks[winter]
	cars.clear()
	drivers.clear()
	contacts = 0
	for i in count:
		var car := Car.new()
		car.spec = load("res://data/cars/coupe.tres")
		car.ground = track.ground
		tree.root.add_child(car)
		car.contact_monitor = true
		car.max_contacts_reported = 4
		car.body_entered.connect(func(body: Node) -> void:
			if body is Car and car.get_index() < body.get_index():
				contacts += 1)
		cars.append(car)
		var driver: AiDriver = null
		if i != player:
			driver = AiDriver.new()
			driver.setup(car, track, _lines[winter], load("res://data/drivers/%s.tres" % FIELD[i]),
					1 if i == 5 else 2, 100 + i)
		drivers.append(driver)
	race = Race.new()
	tree.root.add_child(race)
	race.rng.seed = 4
	race.setup(track, cars, drivers, laps)


func _clear() -> void:
	race.queue_free()
	for car in cars:
		if is_instance_valid(car):
			car.queue_free()
	await ticks(2)


func _run_until(done: Callable, seconds: float) -> float:
	var t := 0.0
	while t < seconds and not done.call():
		await tree.physics_frame
		t += TICK
	return t


func _start() -> void:
	race.start_countdown()
	await _run_until(func() -> bool: return race.state == Race.State.RACING, 10.0)


func test_lights_then_go() -> void:
	_build(false, 4, 2, 3)
	var lit: Array[int] = []
	var went := [0]
	race.light.connect(func(n: int) -> void: lit.append(n))
	race.go.connect(func() -> void: went[0] += 1)
	await ticks(60)
	check(race.state == Race.State.GRID, "waits on the grid")
	var from: Array[Vector3] = []
	for car in cars:
		from.append(car.global_position)
	race.start_countdown()
	var t := 0.0
	var moved := 0.0
	var revs := 0.0
	while race.state == Race.State.COUNTDOWN and t < 10.0:
		await tree.physics_frame
		t += TICK
		# The player floors it in first gear and lets the clutch up: a jump start, if the grid lets go.
		cars[3].input.throttle = 1.0
		cars[3].input.gear_request = 1
		for i in cars.size():
			if race.state == Race.State.COUNTDOWN:
				moved = maxf(moved, cars[i].global_position.distance_to(from[i]))
		revs = maxf(revs, cars[0].rpm)
	check(lit == [1, 2, 3, 4, 5], "lights %s" % [lit])
	check(went[0] == 1, "go once")
	check(t > 5.3 and t < 6.9, "go after %.2f s" % t)
	check(moved < 0.1, "moved %.2f m before go" % moved)
	check(revs > 2500.0, "revs on the grid %.0f" % revs)
	cars[3].input.clear()
	cars[3].input.clutch = 1.0
	await ticks(360)
	var player_moved := cars[3].global_position.distance_to(from[3])
	check(player_moved < 1.0, "player left alone, moved %.1f" % player_moved)
	for i in 3:
		check(cars[i].global_position.distance_to(from[i]) > 8.0, "car %d away" % i)
	note("go after %.2f s, grid revs %.0f" % [t, revs])
	await _clear()


func _full_race(winter: bool) -> void:
	_build(winter, 6, 4)
	var finished: Array[int] = []
	var overs := [0]
	race.car_finished.connect(func(i: int) -> void: finished.append(i))
	race.over.connect(func() -> void: overs[0] += 1)
	await _start()
	var passes := 0
	var last: Array[int] = race.order.duplicate()
	var off := 0
	var samples := 0
	var t := 0.0
	var tick := 0
	while race.state != Race.State.FINISHED and t < 520.0:
		await tree.physics_frame
		t += TICK
		tick += 1
		if tick % 60 != 0:
			continue
		# Pairs that swapped places since the last look.
		for a in 6:
			for b in range(a + 1, 6):
				var i := last[a]
				var j := last[b]
				if race.position_of(j) < race.position_of(i) and not race.timers[j].finished:
					passes += 1
		last = race.order.duplicate()
		for i in 6:
			var at := track.locate(cars[i].global_position)
			samples += 1
			off += int(absf(at.y) > track.half_width[int(at.z)] + 0.3)
	var rescued := 0
	for r in race.rescues:
		rescued += r
	check(overs[0] == 1, "over once, got %d after %.0f s" % [overs[0], t])
	check(finished.size() == 6, "%d of 6 finished" % finished.size())
	check(rescued <= 3, "%d rescues %s" % [rescued, race.rescues])
	var rows := race.results()
	for p in rows.size():
		check(rows[p]["position"] == p + 1, "positions in order")
		check(rows[p]["total"] > 0.0 and rows[p]["best"] > 0.0, "classified %s" % rows[p]["name"])
		if p > 0:
			check(rows[p]["total"] >= rows[p - 1]["total"] - 0.02, "totals in order")
			check(rows[p]["gap"] >= rows[p - 1]["gap"] - 0.02, "gaps in order")
	for p in finished.size():
		check(race.position_of(finished[p]) == p + 1, "finishing order kept")
	var text := ""
	for row in rows:
		text += "%s %.1f (best %.1f)  " % [row["name"], row["total"], row["best"]]
	note(text)
	var mistakes := 0
	var recoveries := 0
	for d in drivers:
		mistakes += d.mistakes.size()
		recoveries += d.recoveries
	note("contacts %d, rescues %d, place swaps %d, mistakes %d, recoveries %d, off road %.1f %%"
			% [contacts, rescued, passes, mistakes, recoveries, 100.0 * off / samples])
	# Afterwards they cruise.
	await _run_until(func() -> bool: return false, 6.0)
	for car in cars:
		check(car.speed < 22.0, "cruising at %.0f m/s" % car.speed)
	await _clear()


func test_race_summer() -> void:
	await _full_race(false)


func test_rescue() -> void:
	_build(false, 3, 4)
	# Something for a car on its roof to lie on.
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	floor_body.position.y = -0.3
	tree.root.add_child(floor_body)
	await _start()
	await _run_until(func() -> bool: return race.timers[2].progress > 60.0, 30.0)
	var car := cars[0]
	var good := race.timers[0].progress
	var x := car.global_transform
	x.basis = x.basis.rotated(x.basis.z.normalized(), PI)
	x.origin.y += 1.5
	car.global_transform = x
	await _run_until(func() -> bool: return race.rescues[0] > 0, 6.0)
	check(race.rescues[0] == 1, "flipped car rescued")
	check(car.global_basis.y.y > 0.9, "upright again")
	check(car.linear_velocity.length() < 2.0, "at rest")
	var at := track.locate(car.global_position)
	check(absf(at.y) < track.half_width[int(at.z)], "on the road")
	check(-car.global_basis.z.dot(track.dir[int(at.z)]) > 0.9, "facing the right way")
	check(absf(wrapf(at.x - fposmod(good, track.length), -500.0, 500.0)) < 80.0, "near where it was")
	for other in [cars[1], cars[2]]:
		check(car.global_position.distance_to(other.global_position) > 4.0, "not on another car")

	cars[1].global_position = Vector3(230.0, -30.0, 230.0)
	await _run_until(func() -> bool: return race.rescues[1] > 0, 1.0)
	check(race.rescues[1] == 1, "off the map rescued")
	at = track.locate(cars[1].global_position)
	check(absf(at.y) < track.half_width[int(at.z)] and absf(cars[1].global_position.y - track.pos[int(at.z)].y) < 1.0,
			"back on the road")
	var before := race.timers[1].progress
	await _run_until(func() -> bool: return false, 8.0)
	check(race.timers[1].progress > before + 40.0, "drives on")
	floor_body.queue_free()
	await _clear()


## A car put back well behind its furthest point and slow to climb away from there is moving, not stuck.
func test_slow_car_is_not_rescued_for_ever() -> void:
	_build(false, 1, 4)
	await _start()
	var car := cars[0]
	await _run_until(func() -> bool: return race.timers[0].progress > 120.0, 30.0)
	race._good[0] = track.locate(car.global_position).x - 80.0
	race.rescue(0)
	var crawl := func(speed: float, seconds: float) -> void:
		for k in int(seconds / TICK):
			var along := track.dir[int(track.locate(car.global_position).z)]
			car.linear_velocity = Vector3(along.x * speed, car.linear_velocity.y, along.z * speed)
			await tree.physics_frame
	await crawl.call(2.0, 18.0)
	check(race.rescues[0] == 1, "crawling along for 18 s: %d rescues" % race.rescues[0])
	await crawl.call(0.0, 8.0)
	check(race.rescues[0] == 2, "standing still for 8 s: %d rescues" % race.rescues[0])
	await _clear()


func test_player_parked_backwards_and_gone() -> void:
	# A player who never leaves the grid: the others drive round and finish, the race stays open.
	_build(false, 3, 2, 0)
	var overs := [0]
	race.over.connect(func() -> void: overs[0] += 1)
	await _start()
	var parked := cars[0].global_position
	await _run_until(func() -> bool: return race.timers[1].finished and race.timers[2].finished, 200.0)
	check(race.timers[1].finished and race.timers[2].finished, "others finish past a parked player")
	check(cars[0].global_position.distance_to(parked) < 1.5, "player not moved by race control")
	check(race.rescues[0] == 0, "player not rescued for standing still")
	check(race.position_of(0) == 3 and overs[0] == 0, "player last, race open")
	note("parked player: contacts %d, rescues %s" % [contacts, race.rescues])
	# Backwards: progress does not grow.
	var progress := race.timers[0].progress
	cars[0].input.auto_clutch = true
	cars[0].input.steer_held = true
	cars[0].input.gear_request = -1
	cars[0].input.throttle = 0.4
	await _run_until(func() -> bool: return false, 4.0)
	check(race.timers[0].progress <= progress + 0.1, "no progress backwards")
	check(race.position_of(0) == 3, "still last")
	# The player quits.
	race.retire(0)
	cars[0].queue_free()
	await ticks(30)
	check(overs[0] == 1 and race.state == Race.State.FINISHED, "race over once the player has gone")
	check(race.results().size() == 3, "still listed")
	await _clear()


## Moves the car in a straight line, as if driven at 20 m/s, and lets race control look at every step.
## Stops when race control puts the car back.
func _tow(car: Car, to: Vector3) -> void:
	var from := car.global_position
	var way := to - from
	var steps := int(way.length() / 20.0 / TICK)
	var rescued := race.rescues[0]
	for k in steps:
		if race.rescues[0] != rescued:
			return
		var x := Transform3D(Basis.looking_at(Vector3(way.x, 0.0, way.z)), from + way * (k + 1.0) / steps)
		x.origin.y = track.ground.height_at(x.origin.x, x.origin.z)
		car.reset_to(x)
		car.linear_velocity = way.normalized() * 20.0
		# Race control looks before the car works this out itself.
		car.local_velocity = Vector3(0.0, 0.0, -20.0)
		await tree.physics_frame


func test_short_cut_goes_back() -> void:
	_build(false, 1, 4, 0)
	var cuts := [0]
	race.cut.connect(func(_i: int) -> void: cuts[0] += 1)
	await _start()
	var car := cars[0]
	# Up to the gravel, then straight across the infield: 210 m driven for 300 m of lap.
	for s in range(0, 577, 12):
		await _tow(car, track.point(s, 0.0))
	near(race.timers[0].progress, 576.0, 12.0, "timed along the road")
	check(cuts[0] == 0, "driving the road is no cut")
	await _tow(car, track.point(872.0, 0.0))
	check(cuts[0] == 1 and race.rescues[0] == 1, "the short cut is caught (%d)" % cuts[0])
	# The straight line runs along the road edge until about 625 m.
	near(track.locate(car.global_position).x, 605.0, 35.0, "back where it left the road")
	check(race.timers[0].progress < 650.0, "no distance gained: %.0f" % race.timers[0].progress)
	# Running wide and coming back is nobody's business.
	await _tow(car, track.point(600.0, 0.0))
	await _tow(car, track.point(612.0, 16.0))
	await _tow(car, track.point(640.0, 0.0))
	check(cuts[0] == 1 and race.rescues[0] == 1, "running wide is fine")
	near(race.timers[0].progress, 640.0, 12.0, "and the timer catches up")
	await _clear()


func test_out_of_the_sea() -> void:
	_build(false, 1, 4, 0)
	var wet := [0]
	race.splash.connect(func(_i: int) -> void: wet[0] += 1)
	await _start()
	var car := cars[0]
	await _tow(car, track.point(30.0, 0.0))
	track.sea = car.global_position.y - 0.3
	await ticks(10)
	check(wet[0] == 0, "a puddle is fine")
	track.sea = car.global_position.y + 2.0
	await ticks(1)
	track.sea = -INF
	await ticks(5)
	check(wet[0] == 1 and race.rescues[0] == 1, "deep water is not (%d)" % wet[0])
	near(track.locate(car.global_position).y, 0.0, 3.0, "back on the road")
	await _clear()


func test_endless() -> void:
	_build(false, 1, 0)
	await _start()
	await _run_until(func() -> bool: return race.timers[0].last > 0.0 and race.timers[0].lap == 2, 90.0)
	check(race.timers[0].lap == 2 and not race.timers[0].finished, "time trial runs on")
	check(race.results()[0]["finished"] == false, "a car on the track has no finish time")
	await _clear()
