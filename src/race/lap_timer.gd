class_name LapTimer
extends RefCounted
## Lap count and times for one car, fed with its distance along the lap. A lap only counts after all
## checkpoints in order, each crossed forwards and without a jump, so cutting and reversing do not pay.

signal lap_done(number: int, time: float)

const CHECKPOINTS := 8
## A step along the lap longer than this (or faster than TOP_SPEED) is a cut or a teleport.
const JUMP := 25.0
const TOP_SPEED := 100.0

## 0 until the car first crosses the line, then the lap it is on.
var lap := 0
## Time of the lap in progress. Lap 1 includes the run from the grid, so the laps add up to total.
var lap_time := 0.0
var last := 0.0
var best := 0.0
var total := 0.0
var finished := false
## Furthest distance reached beyond the start line, over all laps. Negative on the grid.
var progress := 0.0
var laps := 0

var _length := 1.0
var _s := 0.0
var _placed := false
## Distance beyond the start line, unwrapped.
var _way := 0.0
## Next checkpoint to cross: 0 = the line at the start, CHECKPOINTS = the line at the end of a lap.
var _next := 0


func setup(track: Track, lap_count: int) -> void:
	_length = track.length
	laps = lap_count
	start()


func start() -> void:
	lap = 0
	lap_time = 0.0
	last = 0.0
	best = 0.0
	total = 0.0
	finished = false
	progress = 0.0
	_placed = false
	_next = 0


func update(s: float, dt: float) -> void:
	if finished:
		return
	s = fposmod(s, _length)
	if not _placed:
		_placed = true
		_s = s
		# The grid is just behind the line.
		_way = s - _length if s > _length * 0.5 else s
		progress = minf(_way, 0.0)
	var moved := wrapf(s - _s, -_length * 0.5, _length * 0.5)
	var from := _s
	_s = s
	_way += moved
	lap_time += dt
	total += dt
	if moved <= 0.0 or moved > maxf(JUMP, TOP_SPEED * dt):
		return
	var spacing := _length / CHECKPOINTS
	var at := (_next % CHECKPOINTS) * spacing
	var reach := fposmod(at - from, _length)
	if reach > 0.0 and reach <= moved:
		var past := moved - reach
		_way = maxi(lap - 1, 0) * _length + _next * spacing + past
		if _next == 0:
			lap = 1
			_next = 1
		elif _next == CHECKPOINTS:
			# The part of this tick after the line belongs to the next lap.
			var over := dt * past / moved
			_complete(lap_time - over, over)
			_next = 1
		else:
			_next += 1
	# Progress stops at a checkpoint that was skipped.
	var cap := maxi(lap - 1, 0) * _length + _next * spacing
	progress = maxf(progress, minf(_way, cap))


func _complete(time: float, over: float) -> void:
	last = time
	best = time if best == 0.0 else minf(best, time)
	var number := lap
	if number >= laps:
		finished = true
		total -= over
		lap_time = time
	else:
		lap += 1
		lap_time = over
	lap_done.emit(number, time)
