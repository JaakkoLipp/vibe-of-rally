class_name GameLab
extends TestCase
## Starts the whole game in a clean set of files and waits on game time.

var game: Node
var world: GameWorld


func _open(mode := Settings.Mode.RACE, fresh := true) -> void:
	if fresh:
		_files()
		Settings.reset()
		Settings.school_done = true
		Settings.mode = mode
		Settings.save_file()
	game = (load("res://src/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(game)
	world = game.world
	await _until(func() -> bool: return not game._busy and game.menu.is_open, 20.0)


## Records, cup, ghosts and settings of the tests stay away from the real ones and from other test files.
func _files() -> void:
	var dir := "user://test_%d" % OS.get_process_id()
	_wipe(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/ghosts")
	Settings.path = dir + "/settings.cfg"
	Records.path = dir + "/records.cfg"
	Cup.path = dir + "/cup.cfg"
	GameWorld.ghost_dir = dir + "/ghosts"


func _wipe(dir: String) -> void:
	for d in [dir + "/ghosts", dir]:
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute("%s/%s" % [d, f])
			DirAccess.remove_absolute(d)


func _close(wipe := true) -> void:
	tree.paused = false
	game.queue_free()
	await ticks(3)
	if wipe:
		_wipe(Settings.path.get_base_dir())


func _choose(action: StringName) -> void:
	game.menu.chosen.emit(action, null)


## Presses Start for a mode as the menu does and waits for the countdown.
func _start(mode: Settings.Mode) -> void:
	Settings.mode = mode
	_choose(&"start")
	await _until(func() -> bool: return not game._busy and game.screen == game.Screen.DRIVE, 20.0)


func _to_green() -> void:
	await _until(func() -> bool: return world.race.state == Race.State.RACING, 15.0)


## Presses A on a results screen that has been up long enough.
func _go_on() -> void:
	game._screen_age = 5.0
	game._on_confirm()
	await _until(func() -> bool: return not game._busy, 20.0)


## Waits on game time, so a slow machine does not change the result.
func _until(done: Callable, seconds: float) -> void:
	for i in int(seconds * 120.0):
		if done.call():
			return
		await tree.physics_frame
