class_name PaceSign
extends Node3D
## The pace note instrument for the dash: the next corner as a bent arrow with its number, the one after
## small beside it, and the way to the next one as a bar that runs down. Faces +Z. Four draw calls; every
## picture is made beforehand and only swapped while driving.

const SIZE := Vector2(0.16, 0.09)
## The bar is full this far out, metres.
const BAR_RANGE := 150.0
const BAR_LENGTH := 0.138
const BAR_Y := -0.031
const MAIN_AT := Vector3(-0.022, 0.008, 0.001)
const NEXT_AT := Vector3(0.0515, 0.008, 0.001)
## By severity 1..6, then neutral for crests and surfaces: [palette row, shade].
const COLOURS := [[&"lamp_red", 1.0], [&"accent_1", 0.0], [&"lamp_amber", 1.0], [&"paint_2", 1.0],
		[&"paint_5", 1.0], [&"switch_green", 1.0], [&"text", 1.0]]
## How far the arrow turns and on what radius, by severity.
const TURNS := [180.0, 132.0, 100.0, 72.0, 46.0, 22.0]
const RADII := [0.011, 0.012, 0.014, 0.018, 0.024, 0.045]
## Numerals as strokes in a box 0.6 wide and 1 high.
const DIGITS := [
	[[0.1, 0.76], [0.36, 1.0], [0.36, 0.0]],
	[[0.02, 0.76], [0.14, 0.95], [0.34, 1.0], [0.52, 0.91], [0.58, 0.73], [0.5, 0.55], [0.02, 0.0], [0.6, 0.0]],
	[[0.04, 0.93], [0.28, 1.0], [0.5, 0.93], [0.57, 0.76], [0.47, 0.59], [0.22, 0.53], [0.49, 0.47], [0.6, 0.27],
			[0.52, 0.08], [0.3, 0.0], [0.02, 0.07]],
	[[0.44, 0.0], [0.44, 1.0], [0.0, 0.3], [0.62, 0.3]],
	[[0.54, 1.0], [0.08, 1.0], [0.05, 0.55], [0.32, 0.63], [0.52, 0.53], [0.6, 0.32], [0.52, 0.1], [0.3, 0.0],
			[0.03, 0.07]],
	[[0.5, 0.98], [0.25, 0.86], [0.08, 0.62], [0.02, 0.34], [0.1, 0.1], [0.3, 0.0], [0.5, 0.08], [0.6, 0.29],
			[0.5, 0.49], [0.3, 0.57], [0.06, 0.45]],
]
## Picture numbers: 0-5 left turns, 6-11 right turns, then these.
const CREST := 12
const SURFACES: Array[StringName] = [&"tarmac", &"gravel", &"snow"]

static var _big: Array[ArrayMesh] = []
static var _small: Array[ArrayMesh] = []
static var _bars: Array[ArrayMesh] = []
static var _body: ArrayMesh

var main: MeshInstance3D
var next: MeshInstance3D
var bar: MeshInstance3D


func _init() -> void:
	_build()
	_part(_body, Vector3.ZERO)
	main = _part(null, MAIN_AT)
	next = _part(null, NEXT_AT)
	bar = _part(null, Vector3(-BAR_LENGTH * 0.5, BAR_Y, 0.0012))
	update([], 0.0)


## notes: what PaceNotes.ahead gave. The speed is not needed yet.
func update(notes: Array[Dictionary], _speed: float) -> void:
	_show(main, _big, notes[0] if notes.size() > 0 else {})
	_show(next, _small, notes[1] if notes.size() > 1 else {})
	var fill := 0.0 if notes.is_empty() else clampf(float(notes[0].distance) / BAR_RANGE, 0.0, 1.0)
	bar.visible = fill > 0.005
	if bar.visible:
		var colour := 6
		if notes[0].kind == PaceNotes.Kind.TURN:
			colour = clampi(notes[0].severity, 1, 6) - 1
		bar.mesh = _bars[colour]
		bar.scale.x = fill


## Which picture a note gets.
static func picture(note: Dictionary) -> int:
	match note.kind:
		PaceNotes.Kind.TURN:
			return clampi(note.severity, 1, 6) - 1 + (0 if note.side > 0 else 6)
		PaceNotes.Kind.CREST:
			return CREST
	return CREST + 1 + maxi(SURFACES.find(note.surface), 0)


func _show(node: MeshInstance3D, pictures: Array[ArrayMesh], note: Dictionary) -> void:
	node.visible = not note.is_empty()
	if node.visible:
		node.mesh = pictures[picture(note)]


func _part(mesh: ArrayMesh, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = Materials.cockpit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


static func _build() -> void:
	if _body != null:
		return
	_body = _case()
	for i in CREST + 1 + SURFACES.size():
		_big.append(_icon(i, false))
		_small.append(_icon(i, true))
	for c: Array in COLOURS:
		var b := _lit()
		b.paint(c[0], c[1])
		b.polygon(PackedVector3Array([Vector3(0.0, -0.0035, 0.0), Vector3(BAR_LENGTH, -0.0035, 0.0),
				Vector3(BAR_LENGTH, 0.0035, 0.0), Vector3(0.0, 0.0035, 0.0)]))
		_bars.append(b.commit())


## A builder for parts that shine by themselves, readable in any shadow.
static func _lit() -> MeshBuilder:
	var b := MeshBuilder.new()
	b.glow = 1.0
	return b


## Dark face in a thin metal bezel, with the slot for the bar and the line before the small picture.
static func _case() -> ArrayMesh:
	var b := MeshBuilder.new()
	var half := SIZE * 0.5
	var outer := _rounded(half, 0.012)
	var lip := _rounded(half - Vector2(0.0012, 0.0012), 0.011)
	var inner := _rounded(half - Vector2(0.0042, 0.0042), 0.008)
	# Housing behind, then the bezel: a sloped outer edge, a flat lip and a step down to the face.
	b.paint(&"dash", 0.45)
	b.loft([_at(outer, -0.016), _at(outer, 0.0)] as Array[PackedVector3Array])
	b.paint(&"alu", 0.35)
	b.loft([_at(outer, 0.0), _at(lip, 0.0028)] as Array[PackedVector3Array])
	b.paint(&"alu", 0.65)
	b.loft([_at(lip, 0.0028), _at(inner, 0.0028)] as Array[PackedVector3Array])
	b.paint(&"black", 0.3)
	b.loft([_at(inner, 0.0028), _at(inner, 0.0)] as Array[PackedVector3Array])
	# The face glows a little so it stays the same dark in sun and shadow.
	b.glow = 0.85
	b.paint(&"gauge_face", 0.4)
	b.polygon(_at(inner, 0.0))
	b.glow = 1.0
	b.paint(&"gauge_face", 1.0)
	_line(b, [Vector2(0.027, -0.019), Vector2(0.027, 0.034)], 0.0014, 0.0004)
	_line(b, [Vector2(-BAR_LENGTH * 0.5, BAR_Y), Vector2(BAR_LENGTH * 0.5, BAR_Y)], 0.0095, 0.0006)
	return b.commit()


## Outline counter-clockwise seen from the front.
static func _rounded(half: Vector2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var corners := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for c in 4:
		var centre: Vector2 = (half - Vector2(radius, radius)) * corners[c]
		for k in 6:
			out.append(centre + Vector2.from_angle(PI * 0.5 * (c + k / 5.0)) * radius)
	return out


static func _at(outline: PackedVector2Array, z: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in outline:
		out.append(Vector3(p.x, p.y, z))
	return out


## A thick line with round ends and joints.
static func _line(b: MeshBuilder, points: Array, width: float, z := 0.0) -> void:
	for i in points.size():
		var p: Vector2 = points[i]
		b.disc(Vector3(p.x, p.y, z), width * 0.5, 10)
		if i == 0:
			continue
		var q: Vector2 = points[i - 1]
		var n := (p - q).orthogonal().normalized() * width * 0.5
		# orthogonal() turns clockwise, so this order faces the front.
		b.quad(Vector3(q.x + n.x, q.y + n.y, z), Vector3(p.x + n.x, p.y + n.y, z),
				Vector3(p.x - n.x, p.y - n.y, z), Vector3(q.x - n.x, q.y - n.y, z))


static func _icon(which: int, small: bool) -> ArrayMesh:
	var b := _lit()
	if which < CREST:
		_turn(b, which % 6 + 1, 1 if which < 6 else -1, small)
	else:
		# Crests and surfaces have the room of arrow and number together.
		var box := Vector2(0.036, 0.036) if small else Vector2(0.068, 0.054)
		var width := 0.0052 if small else 0.009
		var colour: Array = COLOURS[6]
		if which > CREST:
			colour = [[&"tarmac_worn", 1.0], [&"gravel", 1.0], [&"screen_ink", 1.0]][which - CREST - 1]
		b.paint(colour[0], colour[1])
		match which - CREST:
			0: _crest(b, box, width)
			1: _tarmac(b, box, width)
			2: _gravel(b, box)
			3: _snow(b, box, width)
	return b.commit()


static func _turn(b: MeshBuilder, severity: int, side: int, small: bool) -> void:
	b.paint(COLOURS[severity - 1][0], COLOURS[severity - 1][1])
	# Big: arrow left of the number. Small: arrow above it. Both are offsets from the picture's place.
	var box := Vector2(0.031, 0.029) if small else Vector2(0.05, 0.056)
	var centre := Vector2(0.0, 0.0125) if small else Vector2(-0.022, 0.0)
	_arrow(b, severity, side, centre, box, 0.0056 if small else 0.0095, 0.55 if small else 1.0)
	var height := 0.0165 if small else 0.038
	var at := Vector2(0.0, -0.0185) if small else Vector2(0.025, 0.0)
	var corner := at - Vector2(0.3, 0.5) * height
	var digit: Array = DIGITS[severity - 1]
	_line(b, digit.map(func(p: Array) -> Vector2: return corner + Vector2(p[0], p[1]) * height),
			0.0042 if small else 0.0075)


## Up, round the bend to `side` (+1 left) and on, fitted into the box. Only the path is scaled, never the stroke.
static func _arrow(b: MeshBuilder, severity: int, side: int, centre: Vector2, box: Vector2, width: float,
		size: float) -> void:
	var angle := deg_to_rad(TURNS[severity - 1])
	var radius: float = RADII[severity - 1] * size
	var stem := (0.03 if severity < 3 else 0.022) * size
	var path: Array[Vector2] = [Vector2.ZERO]
	for k in 13:
		var a := angle * k / 12.0
		path.append(Vector2(-side * radius * (1.0 - cos(a)), stem + radius * sin(a)))
	var heading := Vector2(-side * sin(angle), cos(angle))
	path.append(path[-1] + heading * 0.006 * size)
	var head := Vector2(0.015, 0.0115) * (0.6 if size < 1.0 else 1.0)
	var across := heading.orthogonal()
	var scale := 1.0
	var low := Vector2.ZERO
	var high := Vector2.ZERO
	for attempt in 4:
		var end := path[-1] * scale
		low = end + heading * head.x
		high = low
		for p: Vector2 in [end + across * head.y, end - across * head.y]:
			low = low.min(p)
			high = high.max(p)
		for p in path:
			low = low.min(p * scale - Vector2(width, width) * 0.5)
			high = high.max(p * scale + Vector2(width, width) * 0.5)
		var over := high - low
		scale *= minf(box.x / over.x, box.y / over.y)
	var shift := centre - (low + high) * 0.5
	var points := path.map(func(p: Vector2) -> Vector2: return p * scale + shift)
	_line(b, points, width)
	var base: Vector2 = points[-1]
	var tip := base + heading * head.x
	b.tri(Vector3(base.x + across.x * head.y, base.y + across.y * head.y, 0.0),
			Vector3(tip.x, tip.y, 0.0),
			Vector3(base.x - across.x * head.y, base.y - across.y * head.y, 0.0))


## A brow in the road and the car going light over it.
static func _crest(b: MeshBuilder, box: Vector2, width: float) -> void:
	var road := [[-0.5, -0.4], [-0.32, -0.37], [-0.18, -0.12], [-0.08, 0.02], [0.0, 0.05], [0.08, 0.02],
			[0.18, -0.12], [0.32, -0.37], [0.5, -0.4]]
	_line(b, road.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]) * box), width)
	_line(b, [Vector2(-0.2, 0.25) * box, Vector2(0.0, 0.47) * box, Vector2(0.2, 0.25) * box], width)


static func _tarmac(b: MeshBuilder, box: Vector2, width: float) -> void:
	for s: float in [-1.0, 1.0]:
		_line(b, [Vector2(s * 0.45, -0.45) * box, Vector2(s * 0.17, 0.45) * box], width)
	_line(b, [Vector2(0.0, -0.42) * box, Vector2(0.0, -0.18) * box], width)
	_line(b, [Vector2(0.0, 0.12) * box, Vector2(0.0, 0.3) * box], width)


static func _gravel(b: MeshBuilder, box: Vector2) -> void:
	# x, y, radius, turn.
	for s: Array in [[-0.3, -0.2, 0.19, 0.2], [0.09, -0.27, 0.15, 0.9], [0.36, -0.12, 0.13, 0.4],
			[-0.09, 0.13, 0.15, 1.3], [0.24, 0.19, 0.17, 0.0], [-0.37, 0.27, 0.11, 0.7]]:
		var points := PackedVector3Array()
		for k in 6:
			var p: Vector2 = Vector2(s[0], s[1]) * box + Vector2.from_angle(TAU * k / 6.0 + s[3]) * s[2] * box.y \
					* (1.0 if k % 2 == 0 else 0.82)
			points.append(Vector3(p.x, p.y, 0.0))
		b.polygon(points)


static func _snow(b: MeshBuilder, box: Vector2, width: float) -> void:
	var reach := box.y * 0.46
	for k in 6:
		var out := Vector2.from_angle(TAU * k / 6.0 + PI * 0.5)
		_line(b, [Vector2.ZERO, out * reach], width * 0.8)
		for s: float in [-1.0, 1.0]:
			_line(b, [out * reach * 0.6, out * reach * 0.6 + out.rotated(s * 0.9) * reach * 0.3], width * 0.8)
