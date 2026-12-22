class_name XrSession
extends Node
## Owns the OpenXR session: headset or flat screen, refresh rate and image quality.

## The head should be put back in the seat: first focus, or the player recentred in SteamVR.
signal recenter_needed
## Off while the headset is taken off or the system menu is up; the game should pause.
signal focus_changed(on: bool)

enum ImageMode { MSAA_4X, MSAA_2X, FOVEATED_LOW, FOVEATED_HIGH }

## Tests set this to play the VR paths without a headset: the game behaves as in VR, the screen stays flat.
static var pretend := false

var active := false

var _xr: OpenXRInterface
var _wish := 120.0
var _mode := ImageMode.MSAA_4X
var _had_focus := false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## False without a headset, so the flat screen keeps working.
func start() -> bool:
	if pretend:
		active = true
		return true
	var found := XRServer.find_interface("OpenXR") as OpenXRInterface
	if found == null or not found.is_initialized():
		return false
	_xr = found
	active = true
	_root().use_xr = true
	# The headset paces the frames. Waiting for the monitor as well would halve the rate.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_xr.session_begun.connect(_on_begun)
	_xr.session_focussed.connect(_on_focused)
	_xr.session_visible.connect(_on_unfocused)
	_xr.session_stopping.connect(_on_unfocused)
	_xr.pose_recentered.connect(_on_recentered)
	set_image_mode(_mode)
	set_refresh(_wish)
	return true


func set_refresh(hz: float) -> void:
	_wish = hz
	if _xr == null:
		return
	var rate := pick_refresh(_xr.get_available_display_refresh_rates(), hz)
	if rate > 0.0:
		_xr.display_refresh_rate = rate


func set_image_mode(mode: int) -> void:
	_mode = clampi(mode, 0, ImageMode.size() - 1) as ImageMode
	var level := apply_image_mode(_root(), _mode)
	if _xr != null:
		_xr.foveation_with_subsampled_images = false
		_xr.foveation_dynamic = false
		_xr.foveation_level = level


## Highest rate not above the wish; the lowest there is if all are above; 0 if the runtime tells none.
static func pick_refresh(available: Array, wish: float) -> float:
	var best := 0.0
	var lowest := 0.0
	for r: float in available:
		if r <= wish + 0.5 and r > best:
			best = r
		if lowest == 0.0 or r < lowest:
			lowest = r
	return best if best > 0.0 else lowest


## Sets the viewport up and returns the foveation level that goes with it.
## MSAA and foveation together garble on the Steam Frame, and foveation only works with FXAA on.
static func apply_image_mode(viewport: Viewport, mode: int) -> int:
	if mode == ImageMode.FOVEATED_LOW or mode == ImageMode.FOVEATED_HIGH:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		viewport.vrs_mode = Viewport.VRS_XR
		return 1 if mode == ImageMode.FOVEATED_LOW else 3
	viewport.msaa_3d = Viewport.MSAA_2X if mode == ImageMode.MSAA_2X else Viewport.MSAA_4X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.vrs_mode = Viewport.VRS_DISABLED
	return 0


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _on_begun() -> void:
	set_refresh(_wish)


func _on_focused() -> void:
	focus_changed.emit(true)
	if not _had_focus:
		_had_focus = true
		recenter_needed.emit()


func _on_unfocused() -> void:
	focus_changed.emit(false)


func _on_recentered() -> void:
	PlayerRig.forget_seat()
	recenter_needed.emit()
