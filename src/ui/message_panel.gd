class_name MessagePanel
extends Node3D
## Text in front of the player: loading, countdown, lap times, results.

const TITLE := 0.075
const LINE := 0.036
const TABLE_WIDTH := 0.72
const PAD := Vector2(0.028, 0.012)
## The top edge of a message: high in the windscreen, clear of the road, growing down as far as its lines need.
const TOP := 0.06
## The same for the countdown, which has to stay under the start lights.
const TOP_LOW := -0.07

var _title: Label3D
var _body: Label3D
## Table columns: place, name, time.
var _columns: Array[Label3D] = []
var _back: MeshInstance3D
## Behind the player's own row.
var _band: MeshInstance3D
var _left := 0.0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_back = GameMenu.panel_quad(Vector2.ONE, GameMenu.PANEL, 10)
	add_child(_back)
	_band = GameMenu.panel_quad(Vector2.ONE, GameMenu.BAND, 11)
	add_child(_band)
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
func show_text(title: String, body := "", seconds := 0.0, colour := GameMenu.TEXT, top := TOP) -> void:
	_title.text = title
	_title.modulate = colour
	_body.text = body
	for column in _columns:
		column.visible = false
	_band.visible = false
	# A dark plate behind it: thin letters are lost against a pale sky. Nothing to say, no plate.
	var head := _size(_title)
	var rest := _size(_body)
	var y := top - PAD.y
	_title.position.y = y - head.y * 0.5
	_body.position.y = y - head.y
	var size := Vector2(maxf(head.x, rest.x), head.y + rest.y) + PAD * 2.0
	(_back.mesh as QuadMesh).size = size
	_back.position = Vector3(0.0, top - size.y * 0.5, -0.002)
	_back.visible = title != "" or body != ""
	_left = seconds
	visible = true


func _size(label: Label3D) -> Vector2:
	if label.text == "":
		return Vector2.ZERO
	return label.font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) \
			* label.pixel_size


## Rows of [place, name, time] on a dark panel, with a line under them. `own` is the name to highlight.
func show_table(title: String, rows: Array[PackedStringArray], foot: String, own := "You") -> void:
	show_text(title, foot)
	_title.position.y = 0.0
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
	var bottom := _body.position.y - LINE * (1.9 + 1.25 * foot.count("\n"))
	(_back.mesh as QuadMesh).size = Vector2(TABLE_WIDTH, top - bottom)
	_back.position = Vector3(0.0, (top + bottom) * 0.5, -0.002)
	_back.visible = true
	for i in rows.size():
		if rows[i][1] == own:
			var row := height / rows.size()
			(_band.mesh as QuadMesh).size = Vector2(TABLE_WIDTH - 0.03, row)
			_band.position = Vector3(0.0, -0.07 - (i + 0.5) * row, -0.001)
			_band.visible = true


func hide_text() -> void:
	visible = false


func _process(dt: float) -> void:
	if visible and _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			visible = false
