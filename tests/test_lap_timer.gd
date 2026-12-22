extends TestCase

const DT := 1.0 / 120.0

var _track: Track
var _timer: LapTimer
var _s := 0.0
var _done: Array = []


func _fresh(laps := 3) -> void:
	_track = Track.new()
	_track.length = 1200.0
	_timer = LapTimer.new()
	_timer.setup(_track, laps)
	_done = []
	_timer.lap_done.connect(func(number: int, time: float) -> void: _done.append([number, time]))
	_timer.start()
	_s = 1190.0
	_timer.update(_s, DT)


## Drives some metres along the lap, negative for backwards, at 30 m/s.
func _drive(metres: float) -> void:
	var left := absf(metres)
	while left > 0.0:
		var move := minf(0.25, left)
		left -= move
		_s = fposmod(_s + move * signf(metres), _track.length)
		_timer.update(_s, DT)


func _jump(to: float) -> void:
	_s = to
	_timer.update(_s, DT)


func test_laps_count() -> void:
	_fresh()
	check(_timer.lap == 0 and _timer.progress < 0.0, "on the grid")
	_drive(11.0)
	check(_timer.lap == 1 and _done.is_empty(), "first crossing starts lap 1")
	_drive(1200.0)
	check(_timer.lap == 2 and _done.size() == 1 and _done[0][0] == 1, "one lap done")
	near(_timer.last, 1210.0 / 30.0, 0.05, "lap 1 time includes the grid")
	_drive(600.0)
	near(_timer.progress, 1801.0, 0.5, "progress")
	_drive(600.0)
	near(_timer.last, 40.0, 0.02, "lap 2 time")
	near(_timer.best, 40.0, 0.02, "best")
	check(not _timer.finished, "not yet")
	_drive(1200.0)
	check(_timer.finished and _timer.lap == 3 and _done.size() == 3, "finished after three")
	near(_timer.total, _done[0][1] + _done[1][1] + _done[2][1], 0.02, "laps add up")
	var total := _timer.total
	_drive(100.0)
	near(_timer.total, total, 0.0, "clock stopped")


func test_backwards_does_not_count() -> void:
	_fresh()
	var from := _timer.progress
	_drive(-2500.0)
	check(_timer.lap == 0 and _done.is_empty(), "no lap backwards")
	near(_timer.progress, from, 0.001, "progress does not rise backwards")
	_fresh()
	_drive(500.0)
	var reached := _timer.progress
	_drive(-1700.0)
	near(_timer.progress, reached, 0.001, "progress holds")
	_drive(200.0)
	near(_timer.progress, reached, 0.001, "no gain on ground already covered")
	check(_done.is_empty(), "no lap from reversing")


func test_shuffle_on_the_line() -> void:
	_fresh()
	_drive(12.0)
	for i in 100:
		_drive(-4.0)
		_drive(4.0)
	check(_timer.lap == 1 and _done.is_empty(), "shuffling gives no laps")
	near(_timer.progress, 2.0, 0.5, "shuffling gives no progress")


func test_back_over_the_line_after_a_lap() -> void:
	_fresh()
	_drive(1215.0)
	_drive(-20.0)
	_drive(20.0)
	check(_done.size() == 1 and _timer.lap == 2, "crossing again adds nothing")


func test_cutting_does_not_count() -> void:
	_fresh()
	_drive(10.0 + 200.0)
	_jump(900.0)
	_drive(310.0)
	check(_done.is_empty() and _timer.lap == 1, "cut lap is not counted")
	check(_timer.progress <= 300.5, "progress stops at the missed checkpoint, got %.0f" % _timer.progress)
	# Going round properly from here makes it good again.
	_drive(1200.0)
	check(_done.size() == 1 and _timer.lap == 2, "the next full round counts")
	_fresh()
	_drive(10.0)
	for i in 12:
		_jump(fposmod(_s + 100.0, 1200.0))
	check(_done.is_empty(), "teleporting round counts nothing")
	check(_timer.progress < 1.0, "teleporting gives no progress")
