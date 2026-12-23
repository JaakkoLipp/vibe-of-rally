class_name GameMenu
extends Node3D
## The in-world menu: flat quads and Label3D, about 0.9 m wide, meant to hang 1.2 m from the eyes.
## Value rows write Settings and then report `chosen(key, value)`; button rows report `chosen(action, null)`.
## It draws over the cockpit, so the car never cuts through it.

signal chosen(action: StringName, value: Variant)

enum Kind { MAIN, PAUSE }
enum Page { MAIN, PAUSE, OPTIONS, RACE, CUP, TRIAL, PAD }

const WIDTH := 0.92
const ROW := 0.068
const ROWS := 10
const TITLES := ["Vibe of Rally", "Paused", "Options", "Race", "Cup", "Time trial", "Test pad"]
## Pages under the main page, by the row that opens them, and the mode they start.
const SETUP := {
	&"race": [Page.RACE, Settings.Mode.RACE], &"cup": [Page.CUP, Settings.Mode.CUP],
	&"trial": [Page.TRIAL, Settings.Mode.TIME_TRIAL], &"pad": [Page.PAD, Settings.Mode.TEST_PAD],
}
const PANEL := Color(0.055, 0.065, 0.085, 0.97)
const BAND := Color(0.80, 0.19, 0.10, 0.99)
const MARK := Color(1.0, 0.76, 0.18, 0.99)
const TEXT := Color(0.97, 0.96, 0.93)
const DIM := Color(0.74, 0.77, 0.82)
const INK := Color(0.05, 0.05, 0.07)
const STICK_ON := 0.6
const REPEAT_FIRST := 0.42
const REPEAT_NEXT := 0.14

var is_open := false
var page := Page.MAIN
var selected := 0
## Called with the page, returns the line above the help: records, medal times. Set by the game.
var info: Callable
## A cup is waiting to be continued.
var cup_saved := false
## Which controls the help lines talk about.
var vr := false

var _kind := Kind.MAIN
var _rows: Array[Dictionary] = []
var _cars: Array[StringName] = []
var _car_titles: PackedStringArray = []
var _car_blurbs: PackedStringArray = []
## The car to go back to when the page is left with a locked one showing.
var _open_car := &"coupe"
var _tracks: Array[StringName] = []
var _track_titles: PackedStringArray = []
var _track_blurbs: PackedStringArray = []
var _note: Label3D
var _title: Label3D
var _help: Label3D
var _names: Array[Label3D] = []
var _values: Array[Label3D] = []
var _mark: MeshInstance3D
var _back: MeshInstance3D
var _band: MeshInstance3D
var _stick := Vector2i.ZERO
var _stick_clock := 0.0
var _stick_armed := false

static var _font: Font


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false
	_back = panel_quad(Vector2(WIDTH, 1.0), PANEL, 10)
	_band = panel_quad(Vector2(WIDTH, 0.115), BAND, 11)
	_mark = panel_quad(Vector2(WIDTH - 0.04, ROW * 0.94), MARK, 11)
	for quad in [_back, _band, _mark]:
		add_child(quad)
	_title = panel_label(0.062, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_help = panel_label(0.031, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_help.width = (WIDTH - 0.08) / _help.pixel_size
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = panel_label(0.034, MARK, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	add_child(_help)
	add_child(_note)
	for i in ROWS:
		var name_label := panel_label(0.043, TEXT, HORIZONTAL_ALIGNMENT_LEFT)
		var value_label := panel_label(0.043, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		add_child(name_label)
		add_child(value_label)
		_names.append(name_label)
		_values.append(value_label)


func open(kind: Kind) -> void:
	_kind = kind
	_cars = Settings.car_ids()
	_car_titles.clear()
	_car_blurbs.clear()
	for id in _cars:
		var spec := load("%s/%s.tres" % [Settings.CAR_DIR, id]) as CarSpec
		var title := spec.title if spec != null and spec.title != "" else String(id).capitalize()
		if Unlocks.is_open(id):
			_car_titles.append(title)
			_car_blurbs.append(spec.blurb if spec != null else "")
		else:
			_car_titles.append(title + " (locked)")
			_car_blurbs.append("Locked. " + Unlocks.how(id))
	_tracks = Settings.track_ids()
	_track_titles.clear()
	_track_blurbs.clear()
	for id in _tracks:
		var def := load("%s/%s.tres" % [Settings.TRACK_DIR, id]) as TrackDef
		_track_titles.append(def.title if def != null and def.title != "" else String(id).capitalize())
		_track_blurbs.append(def.blurb if def != null else "")
	is_open = true
	visible = true
	# A stick already pushed (the clutch) must be let go before it moves the cursor.
	_stick_armed = false
	_show_page(Page.MAIN if kind == Kind.MAIN else Page.PAUSE)


## Straight to a page under the main one, as if its row had been pressed.
func open_page(which: Page) -> void:
	open(Kind.MAIN)
	for id: StringName in SETUP:
		if SETUP[id][0] == which:
			Settings.mode = SETUP[id][1]
			_show_page(which)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	_keep_car_open()
	Settings.save_file()


## x: change the value (right is +1). y: move the cursor (down is +1).
func navigate(dir: Vector2i) -> void:
	if not is_open:
		return
	if dir.y != 0:
		selected = posmod(selected + signi(dir.y), _rows.size())
		_refresh()
	elif dir.x != 0:
		_change(signi(dir.x))


func activate() -> void:
	if not is_open:
		return
	var row := _rows[selected]
	if row.has("options"):
		_change(1)
		return
	var id: StringName = row["id"]
	if SETUP.has(id):
		Settings.mode = SETUP[id][1]
		_show_page(SETUP[id][0])
		return
	match id:
		&"options":
			_show_page(Page.OPTIONS)
		&"back":
			back()
		_:
			if id == &"start" and not Unlocks.is_open(Settings.car_id):
				return
			if id == &"school":
				Settings.mode = Settings.Mode.SCHOOL
			if id == &"start" or id == &"school":
				Settings.save_file()
			chosen.emit(id, null)


## B button or Escape: up one page; from the pause page, back to driving.
func back() -> void:
	if not is_open:
		return
	# Before anything is saved.
	_keep_car_open()
	if page == Page.OPTIONS:
		Settings.save_file()
		var from := Page.MAIN if _kind == Kind.MAIN else Page.PAUSE
		_show_page(from)
		selected = _row_index(&"options")
		_refresh()
	elif page == Page.PAUSE:
		chosen.emit(&"resume", null)
	else:
		for id: StringName in SETUP:
			if SETUP[id][0] == page:
				Settings.save_file()
				_show_page(Page.MAIN)
				selected = _row_index(id)
				_refresh()
				break


## Feed the thumbstick every frame (OpenXR: y up is positive).
func stick(at: Vector2, dt: float) -> void:
	var dir := Vector2i.ZERO
	if maxf(absf(at.x), absf(at.y)) > STICK_ON:
		dir = Vector2i(int(signf(at.x)), 0) if absf(at.x) > absf(at.y) else Vector2i(0, -int(signf(at.y)))
	if dir == Vector2i.ZERO:
		if at.length() < 0.3:
			_stick_armed = true
			_stick = Vector2i.ZERO
		return
	if not _stick_armed:
		return
	if dir != _stick:
		_stick = dir
		_stick_clock = REPEAT_FIRST
		navigate(dir)
		return
	_stick_clock -= dt
	if _stick_clock <= 0.0:
		_stick_clock = REPEAT_NEXT
		navigate(dir)


func row_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for row in _rows:
		ids.append(row["id"])
	return ids


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_open or key == null or not key.pressed:
		return
	var code := key.physical_keycode
	if code == KEY_UP or code == KEY_W:
		navigate(Vector2i(0, -1))
	elif code == KEY_DOWN or code == KEY_S:
		navigate(Vector2i(0, 1))
	elif code == KEY_LEFT or code == KEY_A:
		navigate(Vector2i(-1, 0))
	elif code == KEY_RIGHT or code == KEY_D:
		navigate(Vector2i(1, 0))
	elif (code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE) and not key.echo:
		activate()
	elif (code == KEY_ESCAPE or code == KEY_BACKSPACE) and not key.echo:
		back()
	else:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _change(step: int) -> void:
	var row := _rows[selected]
	if not row.has("options"):
		return
	var id: StringName = row["id"]
	var options: Array = row["options"]
	var at := posmod(_option_index(id, options) + step, options.size())
	Settings.set_value(id, options[at])
	_refresh()
	chosen.emit(id, Settings.get_value(id))


func _option_index(id: StringName, options: Array) -> int:
	var now: Variant = Settings.get_value(id)
	if id != &"volume" and id != &"music":
		return maxi(options.find(now), 0)
	return clampi(roundi(float(now) * 10.0), 0, 10)


## A locked car can be looked at, never driven.
func _keep_car_open() -> void:
	if Unlocks.is_open(Settings.car_id):
		_open_car = Settings.car_id
	else:
		Settings.car_id = _open_car


func _show_page(which: Page) -> void:
	_keep_car_open()
	page = which
	var mode := Settings.mode
	match which:
		Page.MAIN:
			_rows = [
				_button(&"race", "Race", "Five opponents, four laps, you start last."),
				_button(&"cup", "Cup", "Four races on all tracks, points for every finish."),
				_button(&"trial", "Time trial", "You, the road and the ghost of your best lap."),
				_button(&"school", "Driving school", "Wheel, clutch and lever, one step at a time."),
				_button(&"pad", "Test pad", "Open tarmac to play on. Nothing to hit but cones."),
				_button(&"options", "Options", "Controls, picture and sound."),
				_button(&"quit", "Quit", "Leave the game."),
			]
		Page.RACE:
			_rows = [_track_row(), _season_row(), _car_row(), _level_row(), _button(&"start", "Start", "To the grid."), _back_row()]
		Page.CUP:
			_rows = [_car_row(), _level_row(), _button(&"start", "New cup",
					"Throws the saved cup away and starts at race 1." if cup_saved else "Four races. The best total wins.")]
			if cup_saved:
				_rows.push_front(_button(&"continue_cup", "Continue cup", "On to the next race."))
			_rows.append(_back_row())
		Page.TRIAL:
			_rows = [_track_row(), _season_row(), _car_row(),
				_option(&"ghost", "Ghost", [true, false], ["On", "Off"], "Your best lap drives with you as a pale car."),
				_button(&"start", "Start", "As many laps as you like."), _back_row()]
		Page.PAD:
			_rows = [_car_row(), _season_row(), _button(&"start", "Start", "Onto the pad."), _back_row()]
		Page.PAUSE:
			_rows = [
				_button(&"resume", "Resume", "Back to driving."),
				_button(&"back_on_road", "Back on the road", "Stuck or upside down: put the car on the road."),
				_button(&"restart", "Restart", "Start again from the grid."),
				_button(&"options", "Options", "Controls, picture and sound."),
				_button(&"main_menu", "Main menu", "Leave this drive."),
				_button(&"quit", "Quit", "Leave the game."),
			]
			if mode == Settings.Mode.TEST_PAD or mode == Settings.Mode.SCHOOL:
				_rows.remove_at(1)
			elif mode == Settings.Mode.CUP:
				_rows[2]["help"] = "Nothing is scored before the flag. This race starts over."
				_rows[4]["help"] = "The cup is saved. This race starts over when you come back."
		Page.OPTIONS:
			var volumes := []
			var percents := []
			for i in 11:
				volumes.append(i / 10.0)
				percents.append("%d %%" % (i * 10))
			_rows = [
				_option(&"grip_toggle", "Grip", [false, true], ["Hold", "Toggle"],
						"Hold the grip button to hang on, or press once to grab and again to let go."),
				_option(&"auto_gears", "Gears", [false, true], ["Manual", "Automatic"],
						"Automatic changes gear for you, clutch included. Hold the brake to reverse."),
				_option(&"auto_clutch", "Clutch", [false, true], ["Manual", "Automatic"],
						"Manual: %s for the clutch." % ("push the left stick down" if vr else "hold Shift")),
				_option(&"steering_range", "Steering", Settings.STEERING_RANGES,
						["360°", "540°", "720°", "900°"], "Turn of the wheel from lock to lock."),
				_option(&"refresh_rate", "Refresh rate", Settings.REFRESH_RATES, ["120 Hz", "90 Hz"],
						"90 Hz leaves more time per frame."),
				_option(&"image_mode", "Image", [0, 1, 2, 3],
						["MSAA 4x", "MSAA 2x", "Foveated low", "Foveated high"],
						"MSAA: clean edges. Foveated: faster, softer away from where you look."),
				_option(&"readout", "Readout", [false, true], ["Off", "On"], "Show frame times."),
				_option(&"volume", "Volume", volumes, percents, "Loudness of everything."),
				_option(&"music", "Music", volumes, percents, "Loudness of the music."),
				_button(&"back", "Back", "Keep these and go back."),
			]
	_title.text = TITLES[which]
	selected = 0
	if which == Page.MAIN:
		var last: StringName = &"race"
		for id: StringName in SETUP:
			if SETUP[id][1] == Settings.last_mode:
				last = id
		selected = _row_index(last if Settings.school_done else &"school")
	elif row_ids().has(&"start"):
		selected = _row_index(&"continue_cup") if row_ids().has(&"continue_cup") else _row_index(&"start")
	_refresh()


func _track_row() -> Dictionary:
	return _option(&"track_id", "Track", _tracks, _track_titles, "", _track_blurbs)


func _season_row() -> Dictionary:
	return _option(&"winter", "Season", [false, true], ["Summer", "Winter"], "Winter covers the same road in snow.")


func _car_row() -> Dictionary:
	return _option(&"car_id", "Car", _cars, _car_titles, "", _car_blurbs)


func _level_row() -> Dictionary:
	return _option(&"level", "Skill", [0, 1, 2], ["Easy", "Medium", "Hard"], "How fast the other drivers are.")


func _back_row() -> Dictionary:
	return _button(&"back", "Back", "To the main menu.")


func _row_index(id: StringName) -> int:
	return maxi(row_ids().find(id), 0)


func _button(id: StringName, text: String, help: String) -> Dictionary:
	return {"id": id, "text": text, "help": help}


## helps: one line per option instead of the same help for all.
func _option(id: StringName, text: String, options: Array, labels: Array, help: String, helps := []) -> Dictionary:
	return {"id": id, "text": text, "help": help, "options": options, "labels": labels, "helps": helps}


func _refresh() -> void:
	var count := _rows.size()
	var note: String = info.call(page) if info.is_valid() else ""
	var height := 0.135 + count * ROW + 0.135 + (0.05 if note != "" else 0.0)
	var top := height * 0.5
	(_back.mesh as QuadMesh).size.y = height
	_band.position = Vector3(0.0, top - 0.0575, 0.001)
	_title.position = Vector3(0.0, top - 0.0575, 0.004)
	for i in ROWS:
		var used := i < count
		_names[i].visible = used
		_values[i].visible = used
		if not used:
			continue
		var row := _rows[i]
		var y := top - 0.140 - (i + 0.5) * ROW
		var on := i == selected
		var buttonlike := not row.has("options")
		_names[i].text = row["text"]
		_names[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if buttonlike else HORIZONTAL_ALIGNMENT_LEFT
		_names[i].position = Vector3(0.0 if buttonlike else -WIDTH * 0.5 + 0.05, y, 0.004)
		_values[i].position = Vector3(WIDTH * 0.5 - 0.05, y, 0.004)
		var value := ""
		if not buttonlike:
			var labels: Array = Array(row["labels"])
			var at := _option_index(row["id"], row["options"])
			value = labels[at] if at < labels.size() else ""
			if on:
				value = "‹  %s  ›" % value
		_values[i].text = value
		_names[i].modulate = INK if on else TEXT
		_values[i].modulate = INK if on else TEXT
		if on:
			_mark.position = Vector3(0.0, y, 0.002)
	var now := _rows[selected]
	_help.text = now["help"]
	if now.has("options") and not now["helps"].is_empty():
		_help.text = now["helps"][_option_index(now["id"], now["options"])]
	# Start does nothing with a locked car: say why, on the row where it is pressed.
	if now["id"] == &"start" and row_ids().has(&"car_id") and not Unlocks.is_open(Settings.car_id):
		_help.text = "Locked. " + Unlocks.how(Settings.car_id)
	_help.position = Vector3(0.0, -top + 0.062, 0.004)
	_note.text = note
	_note.position = Vector3(0.0, -top + 0.145, 0.004)


## A distance-field copy of the built-in font: edges stay sharp at any distance and angle.
static func sharp_font() -> Font:
	if _font == null:
		var base := ThemeDB.fallback_font as FontFile
		if base == null:
			return ThemeDB.fallback_font
		var copy := base.duplicate() as FontFile
		copy.multichannel_signed_distance_field = true
		copy.msdf_pixel_range = 8
		copy.msdf_size = 48
		copy.clear_cache()
		# A letter costs a few milliseconds the first time it shows. Pay for all of them here, while the game loads,
		# not as a hitch at the first lap time. Add any new signs our texts use.
		for signs: Vector2i in [Vector2i(32, 126), Vector2i(0xB0, 0xB0), Vector2i(0x2039, 0x203A)]:
			copy.render_range(0, Vector2i(48, 0), signs.x, signs.y)
		_font = copy
	return _font


## `height` is the font size in metres. Shared with Readout.
static func panel_label(height: float, color: Color, align: HorizontalAlignment) -> Label3D:
	var label := Label3D.new()
	label.font = sharp_font()
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 0
	label.modulate = color
	label.horizontal_alignment = align
	# Left- and right-aligned text starts at the node, so rows line up.
	label.no_depth_test = true
	label.render_priority = 13
	label.outline_render_priority = 12
	return label


## Transparent so that it sorts by priority over the world, like the text on it.
static func panel_quad(size: Vector2, color: Color, priority: int) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.no_depth_test = true
	material.render_priority = priority
	material.disable_fog = true
	quad.material = material
	var node := MeshInstance3D.new()
	node.mesh = quad
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
