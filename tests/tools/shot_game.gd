extends SceneTree
## Pictures of the real game. args: car season mode (race/pad), then track fractions 0..1 to look from the seat.

const OUT := "res://build/shots/"

var _name := ""


func _initialize() -> void:
	_go.call_deferred()


func _snap(tag: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + _name + "_" + tag + ".png")
	print("%s_%s  draws %d  triangles %d" % [_name, tag,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _go() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var a := OS.get_cmdline_user_args()
	# Several of these may run at once.
	Settings.path = "user://shot_settings_%d.cfg" % OS.get_process_id()
	Settings.reset()
	# The unlockable cars need records that open them.
	Records.path = "user://shot_records_%d.cfg" % OS.get_process_id()
	Records.submit_place(&"loop", false, 1, 1)
	Records.add_trophy(1)
	Records.submit_cup_win(1)
	for track in Settings.track_ids():
		Records.submit_medal(track, Records.Medal.GOLD)
	Settings.car_id = StringName(a[0])
	Settings.winter = a[1] == "winter"
	Settings.mode = Settings.Mode.TEST_PAD if a[2] == "pad" else Settings.Mode.RACE
	Settings.save_file()
	print("settings: ", Settings.car_id, " winter ", Settings.winter)
	_name = "%s_%s" % [a[0], a[1]]
	var game: Node = (load("res://src/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game._busy or not game.menu.is_open:
		await process_frame
	await _snap("menu")
	game.menu.close()
	if game.world.track == null:
		await _snap("pad")
		quit()
		return
	var me: Car = game.world.cars[0]
	await _snap("grid")
	# Put the field round each point, player last, and take the picture from the seat and from behind.
	for k in range(3, a.size()):
		var at: float = float(a[k]) * game.world.track.length
		for i in 6:
			game.world.cars[i].reset_to(game.world.track.pose(at + (0.0 if i == 0 else 9.0 * i), (0.0 if i == 0 else (i % 2 * 3.0 - 1.5))))
		game.world.player.rig.camera.make_current()
		await _snap("%s_seat" % a[k])
		game.world.show_outside(true)
		var view := Camera3D.new()
		view.fov = 60
		root.add_child(view)
		var back: Vector3 = me.global_basis.z
		view.global_position = me.global_position + back * 7.0 + Vector3.UP * 2.6 + me.global_basis.x * 2.0
		view.look_at(me.global_position - back * 8.0 + Vector3.UP * 0.6)
		view.make_current()
		await _snap("%s_chase" % a[k])
		view.queue_free()
		game.world.show_outside(false)
	quit()
