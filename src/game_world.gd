class_name GameWorld
extends Node3D
## Builds what one event needs: scenery, cars, drivers and race. The scenery is kept while the place stays the same,
## everything else is made new each time.

const DRIVERS := "res://data/drivers"
const LAPS := 4
const FIELD := 6

static var ghost_dir := "user://ghosts"

var mode := Settings.Mode.RACE
var track_id := &"loop"
var winter := false
var level := 1
var car_id := &"coupe"

var scenery: Node3D
var ambience: Ambience
var track: Track
var line: RacingLine
var race: Race
var feed: RaceFeed
var notes: PaceNotes
var player: Player
var sign: PaceSign
var cars: Array[Car] = []
var bodies: Array[CarBody] = []
## The player's car as others see it, for the chase camera on a flat screen.
var outside: CarBody
var ghost: GhostCar
var has_ghost := false
## Lap time of the saved ghost, shown or not. INF if there is none to be had.
var ghost_time := INF
var recorder: GhostRecorder
var confetti: Confetti
var school: School

var _live: Node3D
var _place := ""
var _built := ""
var _sign_hint := -1
## The task writing a ghost to disk, -1 if none.
var _saving := -1
## Metres along the lap the pace sign is reading from.
var sign_at := 0.0


## What the menu asks for, or the current race of a cup.
func configure(cup: Cup) -> void:
	mode = Settings.mode
	track_id = Settings.track_id
	winter = Settings.winter
	level = Settings.level
	car_id = Settings.car_id
	if mode == Settings.Mode.CUP and cup != null:
		var event := cup.event()
		track_id = event["track"]
		winter = event["winter"]
		level = cup.level
		car_id = cup.car_id
	elif mode == Settings.Mode.SCHOOL:
		winter = false


func on_pad() -> bool:
	return mode == Settings.Mode.TEST_PAD or mode == Settings.Mode.SCHOOL


func has_opponents() -> bool:
	return mode == Settings.Mode.RACE or mode == Settings.Mode.CUP


## True if the world on screen is not the one asked for, or the race in it has been used.
func is_stale() -> bool:
	return _built != _key() or race != null and race.state != Race.State.GRID


## Asks for a rebuild. Not done here: the menu that asks sits in the car.
func wear_out() -> void:
	_built = ""


func _key() -> String:
	return "%s %s %s %s %s" % [mode, "pad" if on_pad() else String(track_id), winter, car_id, level if has_opponents() else 0]


func clear() -> void:
	finish_saving()
	if _live != null:
		_live.free()
	_live = null
	_built = ""
	cars.clear()
	bodies.clear()
	race = null
	feed = null
	notes = null
	player = null
	sign = null
	outside = null
	ghost = null
	has_ghost = false
	ghost_time = INF
	_sign_hint = -1
	recorder = null
	confetti = null
	school = null


func build(vr: bool) -> void:
	clear()
	_live = Node3D.new()
	_live.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_live)
	_build_place()
	var spec: CarSpec = load("%s/%s.tres" % [Settings.CAR_DIR, car_id])
	for i in FIELD if has_opponents() else 1:
		_add_car(spec, i)
	player = Player.new()
	_live.add_child(player)
	player.setup(cars[0], vr)
	if not vr:
		var view := FlatView.new()
		_live.add_child(view)
		view.setup(cars[0], player.rig.camera)
		view.chase_changed.connect(show_outside)
		outside = CarBody.new()
		outside.visible = false
		cars[0].add_child(outside)
		outside.setup(cars[0], 0, false)
	for i in cars.size():
		var audio := CarAudio.new()
		cars[i].add_child(audio)
		audio.setup(cars[i], player.controls if i == 0 else null, i == 0)
	var marks := TireMarks.new()
	_live.add_child(marks)
	marks.setup(cars, winter)
	if not on_pad():
		_build_race(spec)
	_built = _key()


func _build_place() -> void:
	var place := "%s %s" % ["pad" if on_pad() else String(track_id), winter]
	if place == _place and scenery != null:
		return
	if scenery != null:
		scenery.free()
		ambience.free()
	_place = place
	line = null
	if on_pad():
		track = null
		Materials.apply_look(&"autumn", winter)
		var pad := PadScenery.new()
		add_child(pad)
		pad.setup(winter)
		scenery = pad
	else:
		var def: TrackDef = load("%s/%s.tres" % [Settings.TRACK_DIR, track_id])
		track = Track.build(def, winter)
		Materials.apply_look(def.look, winter)
		var woods := TrackScenery.new()
		add_child(woods)
		woods.setup(track)
		scenery = woods
	ambience = Ambience.new()
	ambience.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ambience)
	ambience.setup(track, winter)


func _add_car(spec: CarSpec, slot: int) -> void:
	var car := Car.new()
	car.spec = spec
	if on_pad():
		car.ground = Ground.new(load("res://data/surfaces/%s.tres" % ("snow" if winter else "tarmac")))
	else:
		car.ground = track.ground
	_live.add_child(car)
	# On a track, Race.setup puts the cars on the grid.
	car.reset_to(PadScenery.start_pose() if on_pad() else track.grid_pose(slot))
	cars.append(car)
	var body := CarBody.new()
	car.add_child(body)
	body.setup(car, slot, slot == 0)
	bodies.append(body)
	var spray := WheelSpray.new()
	car.add_child(spray)
	spray.setup(car)


func _build_race(spec: CarSpec) -> void:
	if line == null or line.get_meta(&"car", &"") != car_id:
		line = RacingLine.build(track, spec)
		line.set_meta(&"car", car_id)
	var drivers: Array[AiDriver] = [null]
	if cars.size() > 1:
		var files := Array(ResourceLoader.list_directory(DRIVERS)).filter(func(f: String) -> bool: return f.ends_with(".tres"))
		files.sort()
		# A different grid each time, so races do not repeat.
		files.shuffle()
		for i in range(1, cars.size()):
			var driver := AiDriver.new()
			driver.setup(cars[i], track, line, load("%s/%s" % [DRIVERS, files[(i - 1) % files.size()]]), level, randi())
			drivers.append(driver)
	race = Race.new()
	_live.add_child(race)
	# The player starts last and has to fight through. Alone, that is pole.
	var slots: Array[int] = []
	for i in cars.size():
		slots.append(cars.size() - 1 if i == 0 else i - 1)
	race.setup(track, cars, drivers, LAPS if cars.size() > 1 else 0, slots)
	feed = RaceFeed.new()
	_live.add_child(feed)
	feed.setup(race, 0)
	notes = PaceNotes.build(track)
	sign = PaceSign.new()
	player.cockpit.add_child(sign)
	sign.transform = player.cockpit.sign_frame
	confetti = Confetti.new()
	_live.add_child(confetti)
	if mode == Settings.Mode.TIME_TRIAL:
		recorder = GhostRecorder.new()
		ghost = GhostCar.new()
		_live.add_child(ghost)
		ghost.setup(spec)


func ghost_path() -> String:
	return "%s/%s_%s_%s.ghost" % [ghost_dir, track_id, "winter" if winter else "summer", car_id]


## Puts the saved ghost on the road, or none if it is switched off.
func load_ghost() -> void:
	if ghost == null:
		return
	finish_saving()
	var saved := GhostLap.load_from(ghost_path())
	ghost_time = saved.time if saved != null else INF
	var lap := saved if Settings.ghost else null
	show_ghost(lap)
	if lap != null:
		feed.best_splits = quarter_times(lap)


## When the ghost passed each quarter of the lap, so the first lap already has something to beat.
func quarter_times(lap: GhostLap) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var quarter := track.length / RaceFeed.QUARTERS
	var hint := -1
	var t := 0.0
	while t < lap.time and out.size() < RaceFeed.QUARTERS - 1:
		var at := track.locate(lap.pose_at(t).origin, hint)
		hint = int(at.z)
		if int(at.x / quarter) == out.size() + 1:
			out.append(t)
		t += 0.02
	if out.size() < RaceFeed.QUARTERS - 1:
		return PackedFloat32Array()
	out.append(lap.time)
	return out


func show_ghost(lap: GhostLap) -> void:
	has_ghost = lap != null
	if has_ghost:
		ghost.play(lap)
	else:
		ghost.stop()


## The lap just driven becomes the ghost.
func keep_ghost(lap: GhostLap) -> void:
	if lap == null:
		return
	finish_saving()
	DirAccess.make_dir_recursive_absolute(ghost_dir)
	ghost_time = lap.time
	# Writing takes several milliseconds, too long for the physics tick at the line.
	# A lambda, because it holds on to the lap; with the ghost switched off nothing else does.
	var path := ghost_path()
	_saving = WorkerThreadPool.add_task(func() -> void: lap.save_to(path))
	if Settings.ghost:
		show_ghost(lap)


## Waits until the last ghost is on disk.
func finish_saving() -> void:
	if _saving >= 0:
		WorkerThreadPool.wait_for_task_completion(_saving)
		_saving = -1


func _exit_tree() -> void:
	finish_saving()


func show_outside(on: bool) -> void:
	if outside != null:
		outside.visible = on
		bodies[0].visible = not on
		player.cockpit.visible = not on


func _process(_dt: float) -> void:
	if _live == null or player == null:
		return
	for i in cars.size():
		bodies[i].shade = scenery.shade_at(cars[i].global_position)
	player.cockpit.shade = bodies[0].shade
	if outside != null:
		outside.shade = bodies[0].shade
	if sign != null:
		# Where the car is now, not the furthest it has been: after a rescue the corner is ahead again.
		var at := track.locate(cars[0].global_position, _sign_hint)
		_sign_hint = int(at.z)
		sign_at = at.x
		sign.update(notes.ahead(sign_at), cars[0].speed)
	if ghost != null and race.state == Race.State.RACING:
		# The timer moves in physics ticks. Between two of them the ghost has to move as well.
		var tick := 1.0 / Engine.physics_ticks_per_second
		ghost.move_to(race.timers[0].lap_time + (Engine.get_physics_interpolation_fraction() - 1.0) * tick)


func _physics_process(dt: float) -> void:
	if recorder != null and race.state == Race.State.RACING and not get_tree().paused:
		recorder.sample(cars[0], dt)
