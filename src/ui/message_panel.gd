class_name MessagePanel
extends Node3D
## Text in front of the player: loading, countdown, lap times, results.

const TITLE := 0.075
const LINE := 0.036
const TABLE_WIDTH := 0.72

var _title: Label3D
var _body: Label3D
## Table columns: place, name, time.
var _columns: Array[Label3D] = []
var _back: MeshInstance3D
var _left := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_back = GameMenu.panel_quad(Vector2.ONE, GameMenu.PANEL, 10)
	add_child(_back)
	_title = GameMenu.panel_label(TITLE, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_body = GameMenu.panel_label(LINE, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	for align: HorizontalAlignment in [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_RIGHT]:
		_columns.append(GameMenu.panel_label(LINE, GameMenu.TEXT, align))
	_columns[0].position.x = -TABLE_WIDTH * 0.5 + 0.04
	_columns[1].position.x = -TABLE_WIDTH * 0.5 + 0.10
	_columns[2].position.x = TABLE_WIDTH * 0.5 - 0.04
	for label: Label3D in [_title, _body] + _columns:
		label.outline_modulate = GameMenu.INK
		add_child(label)
	for label: Label3D in [_body] + _columns:
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP


## seconds 0 = until hide_text().
func show_text(title: String, body := "", seconds := 0.0) -> void:
	_title.text = title
	_body.text = body
	# Loose text over the scenery needs an outline.
	_title.outline_size = 14
	_body.outline_size = 14
	_body.position.y = -0.06
	_back.visible = false
	for column in _columns:
		column.visible = false
	_left = seconds
	visible = true


## Rows of [place, name, time] on a dark panel, with a line under them.
func show_table(title: String, rows: Array[PackedStringArray], foot: String) -> void:
	show_text(title, foot)
	_title.outline_size = 0
	_body.outline_size = 0
	for c in 3:
		var lines: PackedStringArray = []
		for row in rows:
			lines.append(row[c])
		_columns[c].text = "\n".join(lines)
		_columns[c].position.y = -0.07
		_columns[c].visible = true
	# Lines sit further apart than the letters are tall.
	var height := rows.size() * _columns[1].font.get_height(64) * _columns[1].pixel_size
	_body.position.y = -0.07 - height - 0.03
	var top := 0.075
	var bottom := _body.position.y - LINE * 1.9
	(_back.mesh as QuadMesh).size = Vector2(TABLE_WIDTH, top - bottom)
	_back.position = Vector3(0.0, (top + bottom) * 0.5, -0.002)
	_back.visible = true


func hide_text() -> void:
	visible = false


func _process(dt: float) -> void:
	if visible and _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			visible = false
