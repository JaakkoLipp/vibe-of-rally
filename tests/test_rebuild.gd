extends TestCase
## Worlds are built over and over, as between the races of an evening. Nothing may pile up.

const BUILDS := 15
## Between them these fill every cache: the places and seasons (palettes, scenery), the cars (meshes, engine
## sounds) and the modes. The pad is quick to build, which keeps the test short.
const EVENTS := [
	[Settings.Mode.RACE, &"loop", false, &"coupe"],
	[Settings.Mode.RACE, &"coast", true, &"hatch"],
	[Settings.Mode.TIME_TRIAL, &"canyon", false, &"turbo"],
	[Settings.Mode.TEST_PAD, &"loop", true, &"coupe"],
	[Settings.Mode.TEST_PAD, &"loop", false, &"turbo"],
	[Settings.Mode.SCHOOL, &"loop", false, &"hatch"],
]


func _build(world: GameWorld, event: Array) -> void:
	Settings.mode = event[0]
	Settings.track_id = event[1]
	Settings.winter = event[2]
	Settings.car_id = event[3]
	world.configure(null)
	world.build(false)
	# Long enough for queued frees and for sounds to start and be let go.
	await ticks(2)


func _count() -> Dictionary:
	# Stopped sounds are released by the mixer, which runs on real time.
	OS.delay_msec(60)
	await ticks(2)
	return {"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
			"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"bytes": Performance.get_monitor(Performance.MEMORY_STATIC)}


func test_rebuilding_does_not_pile_up() -> void:
	Settings.path = "user://rebuild_%d.cfg" % OS.get_process_id()
	Settings.reset()
	var world := GameWorld.new()
	tree.root.add_child(world)
	for event: Array in EVENTS:
		await _build(world, event)
	await _build(world, EVENTS[0])
	var before := await _count()
	var rng := RandomNumberGenerator.new()
	rng.seed = 15
	for i in BUILDS:
		await _build(world, EVENTS[rng.randi_range(0, EVENTS.size() - 1)])
	# The same world as at the start, so that the counts compare.
	await _build(world, EVENTS[0])
	var after := await _count()
	note("before %s" % before)
	note("after  %s" % after)
	# The drivers are dealt at random and tyres and sounds differ a little, hence the slack.
	check(after.objects - before.objects <= 20, "objects %d -> %d" % [before.objects, after.objects])
	check(after.nodes == before.nodes, "nodes %d -> %d" % [before.nodes, after.nodes])
	check(after.orphans <= before.orphans, "orphan nodes %d -> %d" % [before.orphans, after.orphans])
	check(after.resources - before.resources <= 10, "resources %d -> %d" % [before.resources, after.resources])
	check(after.bytes - before.bytes < 4e6, "static memory %.1f -> %.1f MB" % [before.bytes / 1e6, after.bytes / 1e6])
	world.free()
	await _count()
	DirAccess.remove_absolute(Settings.path)
