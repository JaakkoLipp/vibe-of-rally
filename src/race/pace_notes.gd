class_name PaceNotes
extends RefCounted
## The co-driver's book for one track, read from its shape: one note per corner a driver would name, plus
## crests and changes of surface. Built once; `ahead` only picks from it.

enum Kind { TURN, CREST, SURFACE }

const G := 9.81
## One grip for every surface and season, so that a corner keeps its number in winter.
const GRIP := 0.8
## Bends gentler than this radius are part of the straight.
const BEND := 1.0 / 220.0
## Bends the same way with less straight than this between them are one corner.
const MERGE_GAP := 16.0
## A corner turns at least this far, radians.
const MIN_TURN := 0.3
## A hairpin turns at least this far, on less than this radius. A long slow bend is a 2.
const HAIRPIN_TURN := 2.1
const HAIRPIN_RADIUS := 20.0
## km/h a corner allows: below the first it is a 1, ... from the last one on a 6.
const SPEEDS: Array[float] = [60.0, 75.0, 90.0, 110.0, 135.0]
## Corners faster than this are flat out and not worth a word.
const FLAT := 175.0
## Share of its weight the car has to lose for a crest to be called.
const CREST_UNLOAD := 0.2
const CREST_GAP := 30.0

## Sorted by s. Each: {s, end, kind, side, severity (0 unless TURN), surface, text, distance}.
var notes: Array[Dictionary] = []

var _length := 1.0
var _mid: PackedFloat32Array = []
## Note indices in the order of their middles.
var _order: PackedInt32Array = []
var _out: Array[Dictionary] = []


static func build(track: Track) -> PaceNotes:
	var p := PaceNotes.new()
	p._length = track.length
	var speed := p._turns(track)
	p._crests(track, speed)
	p._surfaces(track)
	p._index()
	return p


## The next `count` notes, nearest first. A note is gone once the car is past its middle. `distance` is the
## way to its start, 0 while the car is in it. The array and the dictionaries are reused by the next call.
func ahead(s: float, count := 2) -> Array[Dictionary]:
	var n := notes.size()
	var take := mini(count, n)
	if _out.size() != take:
		_out.resize(take)
	if take == 0:
		return _out
	s = fposmod(s, _length)
	var first := 0
	while first < n and _mid[_order[first]] <= s:
		first += 1
	for k in take:
		var i := _order[(first + k) % n]
		var note := notes[i]
		var to_start := fposmod(float(note.s) - s, _length)
		# Past the start but not the middle: the start is the long way round.
		note.distance = 0.0 if to_start > fposmod(_mid[i] - s, _length) else to_start
		_out[k] = note
	return _out


func _add(kind: Kind, s: float, end: float, side: int, severity: int, surface: StringName, text: String) -> void:
	notes.append({"s": fposmod(s, _length), "end": fposmod(end, _length), "kind": kind, "side": side,
			"severity": severity, "surface": surface, "text": text, "distance": 0.0})


func _index() -> void:
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.s < b.s)
	var order: Array[int] = []
	_mid.resize(notes.size())
	for i in notes.size():
		var note := notes[i]
		_mid[i] = fposmod(float(note.s) + fposmod(float(note.end) - float(note.s), _length) * 0.5, _length)
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return _mid[a] < _mid[b])
	_order = PackedInt32Array(order)


## Adds the corners and returns a rough racing speed (m/s) for every sample.
func _turns(t: Track) -> PackedFloat32Array:
	var n := t.count
	var speed := PackedFloat32Array()
	speed.resize(n)
	speed.fill(45.0)
	var bend := PackedFloat32Array()
	var side := PackedInt32Array()
	bend.resize(n)
	side.resize(n)
	for i in n:
		var sum := 0.0
		for k in range(-2, 3):
			sum += t.curvature[posmod(i + k, n)]
		bend[i] = sum / 5.0
		side[i] = int(signf(bend[i])) if absf(bend[i]) > BEND else 0

	for run: Vector3i in _runs(side, t.step):
		var turn := 0.0
		var tightest := 0.0
		var apex := run.x
		for k in run.y:
			var i := (run.x + k) % n
			turn += maxf(0.0, t.curvature[i] * run.z) * t.step
			if bend[i] * run.z > tightest:
				tightest = bend[i] * run.z
				apex = i
		if turn < MIN_TURN:
			continue
		var kmh := _allowed(t, apex, turn, 1.0 / tightest, run.z)
		for k in run.y:
			var i := (run.x + k) % n
			speed[i] = minf(speed[i], kmh / 3.6)
		if kmh >= FLAT:
			continue
		var severity := 1
		while severity <= SPEEDS.size() and kmh >= SPEEDS[severity - 1]:
			severity += 1
		# A 1 is a hairpin, so a short sharp corner or a long slow one is a 2.
		if severity == 1 and (turn < HAIRPIN_TURN or 1.0 / tightest > HAIRPIN_RADIUS):
			severity = 2
		var text := "%s%d" % ["L" if run.z > 0 else "R", severity]
		if severity == 1:
			text += " hairpin"
		_add(Kind.TURN, run.x * t.step, (run.x + run.y) * t.step, run.z, severity,
				t.surfaces[t.surface[apex]].id, text)

	# Brake into the corners, accelerate out of them. Twice round, to carry across the seam.
	for j in range(2 * n - 1, -1, -1):
		var i := j % n
		var next := speed[(i + 1) % n]
		speed[i] = minf(speed[i], sqrt(next * next + 2.0 * 8.0 * t.step))
	for j in 2 * n:
		var i := j % n
		var before := speed[(i + n - 1) % n]
		speed[i] = minf(speed[i], sqrt(before * before + 2.0 * 4.0 * t.step))
	return speed


## km/h through a corner of this radius and angle, using the width and bank of the road.
func _allowed(t: Track, apex: int, turn: float, radius: float, side: int) -> float:
	var tilt := tan(t.bank[apex]) * side
	var hold := (GRIP + tilt) / (1.0 - GRIP * tilt)
	var room := maxf(0.0, t.half_width[apex] - RacingLine.MARGIN)
	# The widest arc from the outside edge, over the inside edge and out again.
	var open := 1.0 - cos(minf(turn, PI) * 0.5)
	var line := maxf(radius - room, 2.0) + 2.0 * room / maxf(open, 0.01)
	return sqrt(G * hold * line) * 3.6


## Stretches of one side as (first sample, samples, side), around the loop.
static func _runs(side: PackedInt32Array, step: float) -> Array[Vector3i]:
	var n := side.size()
	# Start where a run starts, so none is cut in two by the start line.
	var from := -1
	for i in n:
		if side[i] != side[(i + n - 1) % n]:
			from = i
			if side[(i + n - 1) % n] == 0:
				break
	var runs: Array[Vector3i] = []
	if from < 0:
		if side[0] != 0:
			runs.append(Vector3i(0, n, side[0]))
		return runs
	var k := 0
	while k < n:
		var here := side[(from + k) % n]
		var length := 1
		while k + length < n and side[(from + k + length) % n] == here:
			length += 1
		if here != 0:
			var at := (from + k) % n
			var last: Vector3i = runs[-1] if not runs.is_empty() else Vector3i.ZERO
			var gap := posmod(at - last.x - last.y, n)
			if last.z == here and gap * step <= MERGE_GAP:
				runs[-1] = Vector3i(last.x, last.y + gap + length, here)
			else:
				runs.append(Vector3i(at, length, here))
		k += length
	# The last and the first may be one corner too.
	if runs.size() > 1:
		var first := runs[0]
		var last := runs[-1]
		var gap := posmod(first.x - last.x - last.y, n)
		if last.z == first.z and gap * step <= MERGE_GAP:
			runs[0] = Vector3i(last.x, last.y + gap + first.y, first.z)
			runs.pop_back()
	return runs


func _crests(t: Track, speed: PackedFloat32Array) -> void:
	var n := t.count
	var light := PackedInt32Array()
	light.resize(n)
	for i in n:
		# Over 16 m, about what the car's springs cannot follow.
		var hump := (t.pos[(i + 4) % n].y - 2.0 * t.pos[i].y + t.pos[(i + n - 4) % n].y) / (16.0 * t.step * t.step)
		light[i] = 1 if -hump * speed[i] * speed[i] / G > CREST_UNLOAD else 0
	var runs := _runs(light, t.step)
	var k := 1
	while k < runs.size():
		var gap := posmod(runs[k].x - runs[k - 1].x - runs[k - 1].y, n)
		if gap * t.step < CREST_GAP:
			runs[k - 1].y += gap + runs[k].y
			runs.remove_at(k)
		else:
			k += 1
	for run in runs:
		var id := t.surfaces[t.surface[run.x]].id
		_add(Kind.CREST, run.x * t.step, (run.x + run.y) * t.step, 0, 0, id, "Crest")


func _surfaces(t: Track) -> void:
	for i in t.count:
		if t.surface[i] != t.surface[(i + t.count - 1) % t.count]:
			var id := t.surfaces[t.surface[i]].id
			_add(Kind.SURFACE, i * t.step, i * t.step, 0, 0, id, String(id).capitalize())
