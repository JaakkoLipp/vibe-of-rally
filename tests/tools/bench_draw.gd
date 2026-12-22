extends SceneTree
## Draw calls and triangles of full race pictures: the player's seat with the five others close ahead, spray
## flying and marks laid, at 8 places round the lap. Field of view 100, square. Run with real rendering:
## SHOT_SIZE=1728x1728 SHOT_FRAMES=100000 tests/tools/shot.sh tests/tools/bench_draw.gd track season [shot.png]
## Looks ahead and 60 degrees to either side, then says what the worst pictures are made of.

const PLACES := 8
const YAWS := [0.0, 60.0, -60.0]
## Metres ahead of the player and right of the centre line, for the five others.
const FIELD := [Vector2(7.0, -2.0), Vector2(10.0, 2.0), Vector2(15.0, -1.5), Vector2(20.0, 1.8), Vector2(27.0, -0.5)]
const DRAWS := RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
const TRIS := RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
## Node name (or how it starts) to group.
const GROUPS := {"Ground_": "ground and road", "Far_": "far forest", "Props_": "trackside props", "StartLights": "trackside props",
		"Hills": "hills", "Sea": "sea", "Sky": "sky", "Body": "car bodies", "Wheels": "car wheels", "Shadow": "car shadows",
		"SprayPuffs": "wheel spray", "SprayStones": "wheel spray", "Marks": "tire marks"}

var game: Node
var world: GameWorld
var camera: Camera3D
var drivers: Array[AiDriver] = []


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.path = "user://draw_%d.cfg" % OS.get_process_id()
	Records.path = "user://draw_%d_records.cfg" % OS.get_process_id()
	Settings.reset()
	Settings.track_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.school_done = true
	Settings.save_file()
	root.disable_3d = true
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	world = game.world
	game.menu.chosen.emit(&"start", null)
	while game._busy or world.race.state == Race.State.GRID:
		await process_frame
	# The cars are placed and driven from here, not by race control.
	world.race.set_physics_process(false)
	world.player.keyboard.enabled = false
	game.set_process(false)
	game.panel.hide_text()
	var files := Array(ResourceLoader.list_directory(GameWorld.DRIVERS)).filter(
			func(f: String) -> bool: return f.ends_with(".tres"))
	for i in world.cars.size():
		var driver := AiDriver.new()
		driver.setup(world.cars[i], world.track, world.line,
				load("%s/%s" % [GameWorld.DRIVERS, files[i % files.size()]]), 1, i)
		drivers.append(driver)
		world.cars[i].frozen = false
	camera = Camera3D.new()
	camera.fov = 100.0
	camera.near = world.player.rig.camera.near
	camera.far = world.player.rig.camera.far
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.position = world.cars[0].spec.eye
	world.cars[0].add_child(camera)
	camera.make_current()

	var worst_draws := [0, 0, 0.0]
	var worst_tris := [0, 0, 0.0]
	var lines: PackedStringArray = []
	for place in PLACES:
		await _arrange(place)
		var line := "place %d:" % place
		for yaw: float in YAWS:
			var got := await _count(yaw)
			line += "  yaw %+d: %d / %.0fk" % [yaw, got.x, got.y / 1000.0]
			if got.x > worst_draws[0]:
				worst_draws = [got.x, place, yaw]
			if got.y > worst_tris[0]:
				worst_tris = [got.y, place, yaw]
			if a.size() > 2 and place == 0 and yaw == 0.0:
				root.get_texture().get_image().save_png(a[2])
		print(line)
	print("WORST %s %s: %d draws (place %d yaw %d), %d triangles (place %d yaw %d)" % [a[0], a[1],
			worst_draws[0], worst_draws[1], worst_draws[2], worst_tris[0], worst_tris[1], worst_tris[2]])
	for worst: Array in [worst_tris, worst_draws]:
		await _arrange(worst[1])
		await _break_down(worst[2])
		if worst_draws[1] == worst_tris[1] and worst_draws[2] == worst_tris[2]:
			break
	quit()


## Puts the field on the road at one eighth of the lap and drives it for a second, so there is spray.
func _arrange(place: int) -> void:
	root.disable_3d = true
	var at := (place + 0.3) / PLACES * world.track.length
	for i in world.cars.size():
		var car := world.cars[i]
		var off: Vector2 = Vector2.ZERO if i == 0 else FIELD[i - 1]
		var pose := world.track.pose(at + off.x, off.y)
		pose.origin.y += 0.05
		car.reset_to(pose)
		car.input.auto_clutch = true
		car.input.gear_request = 3
		car.linear_velocity = -pose.basis.z * 18.0
		drivers[i].reset()
	for t in 90:
		for i in world.cars.size():
			drivers[i].update(1.0 / 120.0, world.cars)
		await physics_frame
	root.disable_3d = false


func _count(yaw: float) -> Vector2i:
	camera.rotation.y = deg_to_rad(yaw)
	await process_frame
	await RenderingServer.frame_post_draw
	return Vector2i(RenderingServer.get_rendering_info(DRAWS), RenderingServer.get_rendering_info(TRIS))


func _group(node: Node) -> String:
	for key: String in GROUPS:
		if String(node.name).begins_with(key):
			return GROUPS[key]
	var n := node
	while n != null:
		if n is Cockpit:
			return "cockpit"
		if n is PaceSign:
			return "pace sign"
		n = n.get_parent()
	if String(node.name).begins_with("@"):
		return "other"
	return "vegetation"


## What each group of nodes adds to the picture, by hiding it. Cars and props stop moving while it counts.
func _break_down(yaw: float) -> void:
	world.set_process(false)
	world._live.process_mode = Node.PROCESS_MODE_DISABLED
	var groups := {}
	for node: Node in game.find_children("*", "GeometryInstance3D", true, false):
		if (node as Node3D).is_visible_in_tree():
			groups.get_or_add(_group(node), []).append(node)
	var full := await _count(yaw)
	print("  made of (full picture %d draws, %d triangles):" % [full.x, full.y])
	for group: String in groups:
		for node: Node3D in groups[group]:
			node.visible = false
		var got := await _count(yaw)
		for node: Node3D in groups[group]:
			node.visible = true
		print("    %-18s %4d draws %7d triangles  (%d nodes)" % [group, full.x - got.x, full.y - got.y, groups[group].size()])
	world._live.process_mode = Node.PROCESS_MODE_PAUSABLE
	world.set_process(true)
