extends SceneTree
## Pictures and costs of the bare track.
## One picture: track fraction, yaw and pitch in degrees, field of view, winter 0/1, file [, track [, look [, height]]].
## Costs: "stats", winter 0/1 [, track [, look]]: worst draw calls and triangles seen from the road.
## The track is a name in data/tracks; the look is forced if given.
func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var stats := a[0] == "stats"
	var winter := a[1 if stats else 4] == "1"
	var first := 2 if stats else 6
	var id := a[first] if a.size() > first else "loop"
	var w := TrackScenery.new()
	if a.size() > first + 1:
		w.look_override = StringName(a[first + 1])
	elif id != "loop":
		w.look_override = StringName(id)
	var t := Track.build(load("res://data/tracks/%s.tres" % id), winter)
	root.add_child(w)
	w.setup(t)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	if stats:
		print("build ", w.build_times)
		await _stats(t, cam)
		quit()
		return
	cam.fov = float(a[3])
	var p := t.pose(float(a[0]) * t.length, 0.0)
	cam.global_transform = p.translated(p.basis.y * (float(a[8]) if a.size() > 8 else 1.2))
	cam.rotate_object_local(Vector3.UP, deg_to_rad(float(a[1])))
	cam.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(a[2])))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[5])
	quit()


## Sweeps the lap looking ahead, to both sides and back. Run it square (SHOT_SIZE=900x900).
func _stats(t: Track, cam: Camera3D) -> void:
	cam.fov = 100.0
	var draws := [0, ""]
	var tris := [0, ""]
	for k in 60:
		var p := t.pose(k / 60.0 * t.length, 0.0)
		for yaw: float in [0.0, -45.0, 45.0, -90.0, 90.0, 180.0]:
			cam.global_transform = p.translated(p.basis.y * 1.2)
			cam.rotate_object_local(Vector3.UP, deg_to_rad(yaw))
			await process_frame
			await RenderingServer.frame_post_draw
			var d := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			var n := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
			var where := "at %.3f yaw %d" % [k / 60.0, yaw]
			if d > draws[0]:
				draws = [d, where]
			if n > tris[0]:
				tris = [n, where]
	print("worst draw calls %d (%s), worst triangles %d (%s)" % [draws[0], draws[1], tris[0], tris[1]])
