extends SceneTree
## One picture of the bare track. args: track fraction, yaw and pitch in degrees, field of view, winter 0/1, file.
func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var winter := a[4] == "1"
	Materials.apply_season(winter)
	var t := Track.build(load("res://data/tracks/loop.tres"), winter)
	var w := TrackScenery.new()
	root.add_child(w)
	w.setup(t)
	var cam := Camera3D.new()
	cam.fov = float(a[3])
	root.add_child(cam)
	cam.make_current()
	var p := t.pose(float(a[0]) * t.length, 0.0)
	cam.global_transform = p.translated(p.basis.y * 1.2)
	cam.rotate_object_local(Vector3.UP, deg_to_rad(float(a[1])))
	cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(a[2])))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[5])
	quit()
