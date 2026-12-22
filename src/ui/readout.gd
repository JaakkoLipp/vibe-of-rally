class_name Readout
extends Node3D
## Small performance panel. Times are gathered every frame, the text is rebuilt 4 times a second.

const BUCKETS := 4
const BUCKET_MS := 250.0

## Headset rate in Hz. Left at 0 it is asked from OpenXR or the screen.
var refresh_rate := 0.0
var missed := 0

var _sum := PackedFloat32Array()
var _worst := PackedFloat32Array()
var _count := PackedInt32Array()
var _bucket := 0
var _filled := 0.0
var _last_usec := 0
var _hz := 60.0
var _label: Label3D
var _measuring := RID()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sum.resize(BUCKETS)
	_worst.resize(BUCKETS)
	_count.resize(BUCKETS)
	add_child(GameMenu.panel_quad(Vector2(0.30, 0.235), GameMenu.PANEL, 10))
	_label = GameMenu.panel_label(0.022, GameMenu.TEXT, HORIZONTAL_ALIGNMENT_LEFT)
	_label.position = Vector3(-0.135, 0.0, 0.003)
	_label.text = "..."
	add_child(_label)


func _ready() -> void:
	_apply_visibility()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_ENTER_TREE:
		_apply_visibility(what == NOTIFICATION_EXIT_TREE)


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_usec) / 1000.0
	var first := _last_usec == 0
	_last_usec = now
	if not first and add_frame(ms):
		_write()


## Counts one frame; true when a quarter second is complete and the text is due.
func add_frame(ms: float) -> bool:
	_sum[_bucket] += ms
	_worst[_bucket] = maxf(_worst[_bucket], ms)
	_count[_bucket] += 1
	var late := roundi(ms * _rate() / 1000.0) - 1
	if late > 0 and ms > 1500.0 / _rate():
		missed += late
	_filled += ms
	if _filled < BUCKET_MS:
		return false
	_filled = 0.0
	_bucket = (_bucket + 1) % BUCKETS
	_sum[_bucket] = 0.0
	_worst[_bucket] = 0.0
	_count[_bucket] = 0
	return true


## x = average, y = worst frame time in ms over about the last second.
func frame_stats() -> Vector2:
	var total := 0.0
	var frames := 0
	var worst := 0.0
	for i in BUCKETS:
		total += _sum[i]
		frames += _count[i]
		worst = maxf(worst, _worst[i])
	return Vector2(total / maxi(frames, 1), worst)


func _rate() -> float:
	return refresh_rate if refresh_rate > 0.0 else _hz


func _ask_rate() -> void:
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	var hz := 0.0
	if xr != null and xr.is_initialized():
		hz = xr.display_refresh_rate
	if hz <= 0.0:
		hz = DisplayServer.screen_get_refresh_rate()
	_hz = hz if hz > 0.0 else 60.0


func _write() -> void:
	_ask_rate()
	var stats := frame_stats()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_measuring) if _measuring.is_valid() else 0.0
	_label.text = "%d fps   %d Hz\nframe %.1f ms   worst %.1f\nCPU %.1f   physics %.1f ms\nGPU %.1f ms\ndraw calls %d\nmissed %d" % [
		roundi(1000.0 / maxf(stats.x, 0.001)), roundi(_rate()), stats.x, stats.y,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		gpu, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), missed]


## Measuring costs GPU time of its own, so it runs only while the panel shows.
func _apply_visibility(leaving := false) -> void:
	var on := is_inside_tree() and is_visible_in_tree() and not leaving
	set_process(on)
	if on:
		_last_usec = 0
		missed = 0
		_ask_rate()
		_measuring = get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(_measuring, true)
	elif _measuring.is_valid():
		RenderingServer.viewport_set_measure_render_time(_measuring, false)
		_measuring = RID()
