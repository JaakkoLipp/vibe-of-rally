extends TestCase
## The sky is drawn in the see-through pass, because it writes no depth. Whatever is drawn there before it and
## writes no depth either is painted over wherever the sky shows behind: menus, messages, spray.


func test_the_sky_goes_under_everything_see_through() -> void:
	var sky := Materials.sky().render_priority
	var panel := GameMenu.panel_quad(Vector2.ONE, GameMenu.PANEL, 10)
	var label := GameMenu.panel_label(0.04, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	check(sky < (panel.mesh as QuadMesh).material.render_priority, "sky %d under the plates" % sky)
	check(sky < label.render_priority and sky < label.outline_render_priority, "sky %d under the text" % sky)
	# Spray, shadows and confetti keep the default.
	check(sky < 0, "sky %d under what has no priority of its own" % sky)
	panel.free()
	label.free()
