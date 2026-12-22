class_name MessagePanel
extends Node3D
## A few lines of text in front of the player: loading, countdown, results.

var _title: Label3D
var _body: Label3D
var _left := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_title = GameMenu.panel_label(0.075, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_body = GameMenu.panel_label(0.036, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	for label: Label3D in [_title, _body]:
		label.outline_size = 14
		label.outline_modulate = GameMenu.INK
		add_child(label)
	_body.position.y = -0.06


## seconds 0 = until hide_text().
func show_text(title: String, body := "", seconds := 0.0) -> void:
	_title.text = title
	_body.text = body
	_left = seconds
	visible = true


func hide_text() -> void:
	visible = false


func _process(dt: float) -> void:
	if visible and _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			visible = false
