class_name CockpitParts
extends RefCounted
## Geometry of the three cockpits. `build()` makes the one static mesh and notes where the live parts go
## (`dials`, `lamps`, `board_frame`, `gear_frame`); the other functions make the moving meshes.

enum { CLASSIC, HATCH, RACE }
const FILL := 0.07
## What sets one car's interior apart from another on the same design: palette rows swapped, and the name on
## the wheel's hub. A car without an entry has the design as it is.
const TRIMS := {
	&"wedge": {badge = "LANZA", rows = {&"wood_rim": &"black", &"dash_warm": &"fabric_red", &"fabric": &"fabric_red"}},
	&"lionne": {badge = "502", rows = {&"dash_grey": &"carbon", &"fabric_red": &"fabric_blue"}},
	&"pleiad": {badge = "B22", rows = {&"fabric_red": &"fabric_blue", &"carbon": &"dash", &"cage": &"rim_gold"}},
	&"vierwerk": {badge = "S5", rows = {&"fabric_red": &"dash_grey", &"cage": &"switch_red", &"black": &"carbon"}},
}

var spec: CarSpec
var layout: CockpitLayout
var c: Dictionary
var style := CLASSIC
var livery := 0
var trim := {}

## name -> {frame, radius, full}
var dials := {}
## name -> {frame, size, colour}
var lamps := {}
var board_frame := Transform3D.IDENTITY
var sign_frame := Transform3D.IDENTITY
var gear_frame := Transform3D.IDENTITY

var b: MeshBuilder

# Cabin numbers, unpacked.
var half := 0.64
var side := 0.675
var sill := 0.86
var roof := 1.21
var floor_y := 0.22
var pillar := 0.52
var base_z := -0.8
var top_z := -0.22
var rear_top := 0.85
var rear_base := 1.35
var shw_base := 0.62
var shw_top := 0.55
## Near face of the dash.
var dash := -0.4
var wheel := Vector3.ZERO
var eye := Vector3.ZERO


func _init(for_spec: CarSpec, for_layout: CockpitLayout, cabin: Dictionary, for_livery: int) -> void:
	spec = for_spec
	layout = for_layout
	c = cabin
	livery = posmod(for_livery, 6)
	trim = TRIMS.get(spec.id, {})
	style = clampi(spec.cockpit, 0, 2)
	half = c.glass_half_width
	side = half + 0.035
	sill = c.sill_y
	roof = c.roof_y
	floor_y = c.floor_y
	pillar = c.pillar_z
	base_z = c.screen_base_z
	top_z = c.screen_top_z
	rear_top = c.rear_top_z
	rear_base = c.rear_base_z
	shw_base = c.screen_half_width_base
	shw_top = c.screen_half_width_top
	wheel = layout.wheel_centre
	eye = spec.eye
	# The dash must stay behind the wheel, whatever the body says.
	dash = clampf(c.dash_z, wheel.z - 0.24, wheel.z - 0.20)


func paint_row() -> StringName:
	return StringName("paint_%d" % livery)


func accent_row() -> StringName:
	return StringName("accent_%d" % livery)


# --- Small tools ----------------------------------------------------------------------------------

func _col(row: StringName, shade := 0.6, occlusion := 1.0, glow := 0.0) -> void:
	b.paint(trim.get("rows", {}).get(row, row), shade)
	b.ao = occlusion
	# A little fill light, as if bounced round the cabin. Hidden corners get almost none.
	b.glow = maxf(glow, FILL * occlusion * occlusion)


func _box(size: Vector3, at: Vector3, bevel := 0.0, basis := Basis.IDENTITY) -> void:
	var keep := b.xf
	b.xf = keep * Transform3D(basis, at)
	b.box(size, Vector3.ZERO, bevel)
	b.xf = keep


## Box given by two corners.
func _span(lo: Vector3, hi: Vector3, bevel := 0.0) -> void:
	_box((hi - lo).abs(), (lo + hi) * 0.5, bevel)


## Closed solid: a flat convex face pushed back by `by`.
func _prism(face: PackedVector3Array, by: Vector3) -> void:
	var p := face.duplicate()
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(by) > 0.0:
		p.reverse()
	b.polygon(p)
	var back := PackedVector3Array()
	for k in range(p.size() - 1, -1, -1):
		back.append(p[k] + by)
	b.polygon(back)
	for k in p.size():
		var m := (k + 1) % p.size()
		b.quad(p[k], p[k] + by, p[m] + by, p[m])


## Flat rectangle facing +Z of the current frame.
func _flat(at: Vector3, w: float, h: float) -> void:
	var x := Vector3(w * 0.5, 0.0, 0.0)
	var y := Vector3(0.0, h * 0.5, 0.0)
	b.quad(at - x - y, at + x - y, at + x + y, at - x + y)


## Tick on a dial: from radius r0 to r1 at an angle.
func _radial(angle: float, r0: float, r1: float, width: float, z: float) -> void:
	var d := Vector3(cos(angle), sin(angle), 0.0)
	var n := Vector3(-d.y, d.x, 0.0) * width * 0.5
	var o := Vector3(0.0, 0.0, z)
	b.quad(o + d * r0 - n, o + d * r1 - n, o + d * r1 + n, o + d * r0 + n)


## Screw head on a surface facing `normal`.
func _bolt(at: Vector3, normal: Vector3, radius := 0.006, row := &"bolt") -> void:
	var keep := b.ao
	var tint := normal.normalized()
	b.paint(row, 0.75)
	b.rod(at - tint * 0.001, at + tint * 0.0035, radius, radius * 0.7, 6, false, true)
	b.paint(&"black", 0.2)
	var u := tint.cross(Vector3.UP if absf(tint.y) < 0.9 else Vector3.RIGHT).normalized() * radius * 0.55
	var v := tint.cross(u).normalized() * radius * 0.13
	var o := at + tint * 0.0041
	b.quad(o - u - v, o + u - v, o + u + v, o - u + v)
	b.ao = keep


## Dashes of thread along a line, lying on a surface facing `normal`.
func _stitches(from: Vector3, to: Vector3, normal: Vector3, spacing := 0.018, row := &"text", shade := 0.3) -> void:
	_col(row, shade, b.ao)
	var along := (to - from).normalized()
	var across := normal.cross(along).normalized() * 0.0011
	var count := int(from.distance_to(to) / spacing)
	for k in count:
		var p := from + along * (spacing * (k + 0.15)) + normal * 0.0012
		var q := p + along * spacing * 0.55
		b.quad(p - across, q - across, q + across, p + across)


func _text(words: String, at: Vector3, height: float, row := &"text", shade := 0.8, glow := 0.5) -> void:
	var keep_ao := b.ao
	_col(row, shade, 1.0, glow)
	b.text(words, at, height)
	b.ao = keep_ao
	b.glow = 0.0


## Frame at `at` whose +Z looks at the driver's eye.
func _facing(at: Vector3, amount := 1.0) -> Transform3D:
	var look := Vector3.BACK.slerp((eye - at).normalized(), amount)
	return Transform3D(Basis.looking_at(look, Vector3.UP, true), at)


# --- The static cabin -----------------------------------------------------------------------------

func build() -> ArrayMesh:
	b = MeshBuilder.new()
	_floor_and_walls()
	_glasshouse()
	_dash()
	_column()
	_tunnel()
	_doors()
	_seat(eye.x, true)
	_seat(-eye.x, false)
	_rear()
	_mirror_and_visors()
	match style:
		CLASSIC: _classic_fittings()
		HATCH: _hatch_fittings()
		RACE: _race_fittings()
	_pedal_box()
	b.xf = Transform3D.IDENTITY
	return b.commit()


func _floor_and_walls() -> void:
	var back := rear_base - 0.32
	var mat: StringName = &"black" if style != RACE else &"alu"
	var floor_row: StringName = &"dash" if style == CLASSIC else (&"dash_grey" if style == HATCH else paint_row())
	_col(floor_row, 0.25, 0.75)
	_span(Vector3(-side - 0.03, floor_y - 0.05, base_z - 0.04), Vector3(side + 0.03, floor_y, back))
	# Floor mats with ribs.
	for x: float in [eye.x, -eye.x]:
		_col(mat, 0.3, 0.55)
		_span(Vector3(x - 0.2, floor_y, base_z + 0.02), Vector3(x + 0.2, floor_y + 0.012, eye.z - 0.1), 0.004)
		for k in 7:
			_col(mat, 0.7, 0.55)
			var rx := x - 0.15 + k * 0.05
			_span(Vector3(rx - 0.008, floor_y + 0.012, base_z + 0.05), Vector3(rx + 0.008, floor_y + 0.02, eye.z - 0.13), 0.003)
	# Firewall.
	_col(&"dash" if style != RACE else paint_row(), 0.2, 0.35)
	_span(Vector3(-side - 0.03, floor_y - 0.05, base_z - 0.05), Vector3(side + 0.03, sill - 0.05, base_z))
	# Kick panels and sills.
	for s: float in [-1.0, 1.0]:
		_col(&"black" if style != RACE else paint_row(), 0.5, 0.55)
		_span(Vector3(s * (side - 0.03), floor_y, base_z), Vector3(s * (side + 0.02), floor_y + 0.09, back), 0.008)


func _glasshouse() -> void:
	var trim: StringName = &"dash"
	var trim_shade := 0.55
	if style == HATCH:
		trim = &"dash_grey"
		trim_shade = 0.45
	elif style == RACE:
		trim = paint_row()
		trim_shade = 0.45
	for s: float in [-1.0, 1.0]:
		# A pillar.
		var lo_in := Vector3(s * shw_base, sill - 0.04, base_z + 0.01)
		var lo_out := Vector3(s * (side + 0.02), sill - 0.04, base_z + 0.01)
		var hi_in := Vector3(s * shw_top, roof + 0.02, top_z)
		var hi_out := Vector3(s * (shw_top + 0.075), roof + 0.02, top_z)
		_col(trim, trim_shade, 0.8)
		_prism(PackedVector3Array([lo_in, lo_out, hi_out, hi_in]), Vector3(0.0, -0.012, 0.035))
		_col(&"rubber", 0.5, 0.8)
		b.pipe(PackedVector3Array([lo_in + Vector3(0.0, 0.045, 0.02), hi_in + Vector3(0.0, -0.025, 0.02)]), 0.009, 6)
		# B pillar.
		var bx := half - 0.005
		_col(trim, trim_shade, 0.75)
		_prism(PackedVector3Array([
				Vector3(s * bx, sill - 0.03, pillar - 0.045), Vector3(s * bx, sill - 0.03, pillar + 0.045),
				Vector3(s * (bx - 0.02), roof + 0.02, pillar + 0.035), Vector3(s * (bx - 0.02), roof + 0.02, pillar - 0.035)]),
				Vector3(s * 0.06, 0.0, 0.0))
		_col(&"rubber", 0.45, 0.8)
		for dz: float in [-0.048, 0.048]:
			b.pipe(PackedVector3Array([Vector3(s * (bx + 0.004), sill, pillar + dz),
					Vector3(s * (bx - 0.014), roof - 0.01, pillar + dz * 0.8)]), 0.006, 5)
		# C pillar: the side of it, and the face towards the rear glass.
		var top_front := maxf(rear_top - 0.12, pillar + 0.1)
		var base_front := maxf(rear_base - 0.16, pillar + 0.2)
		_col(trim, trim_shade * 0.9, 0.65)
		_prism(PackedVector3Array([
				Vector3(s * half, sill - 0.03, base_front), Vector3(s * half, sill - 0.03, rear_base + 0.02),
				Vector3(s * (half - 0.02), roof + 0.02, rear_top + 0.02), Vector3(s * (half - 0.02), roof + 0.02, top_front)]),
				Vector3(s * 0.06, 0.0, 0.0))
		_prism(PackedVector3Array([
				Vector3(s * shw_base, sill - 0.03, rear_base), Vector3(s * (half + 0.02), sill - 0.03, rear_base),
				Vector3(s * (half + 0.0), roof + 0.02, rear_top), Vector3(s * shw_top, roof + 0.02, rear_top)]),
				Vector3(0.0, 0.0, 0.035))
		# Roof rail above the side windows, with its drip rubber.
		_col(trim, trim_shade, 0.7)
		_span(Vector3(s * (shw_top + 0.01), roof - 0.004, top_z - 0.01), Vector3(s * (side + 0.02), roof + 0.035, rear_top + 0.02), 0.012)
		_col(&"rubber", 0.45, 0.7)
		b.pipe(PackedVector3Array([Vector3(s * (half - 0.012), roof - 0.006, top_z + 0.05),
				Vector3(s * (half - 0.015), roof - 0.006, top_front)]), 0.007, 5)
		if style != RACE:
			# Grab handle.
			_col(&"black", 0.7, 0.9)
			var gz := eye.z - 0.05
			var gx := s * (half - 0.035)
			b.pipe(PackedVector3Array([Vector3(gx + s * 0.03, roof - 0.004, gz - 0.09), Vector3(gx, roof - 0.03, gz - 0.06),
					Vector3(gx, roof - 0.03, gz + 0.06), Vector3(gx + s * 0.03, roof - 0.004, gz + 0.09)]), 0.008, 6)

	# Header rails front and back.
	_col(trim, trim_shade, 0.8)
	_span(Vector3(-shw_top - 0.08, roof - 0.008, top_z - 0.012), Vector3(shw_top + 0.08, roof + 0.045, top_z + 0.05), 0.012)
	_span(Vector3(-shw_top - 0.08, roof - 0.008, rear_top - 0.05), Vector3(shw_top + 0.08, roof + 0.045, rear_top + 0.012), 0.012)
	_col(&"rubber", 0.5, 0.8)
	b.pipe(PackedVector3Array([Vector3(-shw_top, roof - 0.01, top_z - 0.006), Vector3(shw_top, roof - 0.01, top_z - 0.006)]), 0.009, 6)
	b.pipe(PackedVector3Array([Vector3(-shw_top, roof - 0.01, rear_top + 0.008), Vector3(shw_top, roof - 0.01, rear_top + 0.008)]), 0.008, 6)
	# Screen rubber along the bottom.
	b.pipe(PackedVector3Array([Vector3(-shw_base, sill - 0.002, base_z + 0.012), Vector3(shw_base, sill - 0.002, base_z + 0.012)]), 0.012, 6)

	# Roof lining with bows.
	var lining: StringName = &"fabric" if style == CLASSIC else (&"dash_grey" if style == HATCH else paint_row())
	_col(lining, 1.0, 1.0, 0.16)
	_span(Vector3(-half - 0.02, roof + 0.024, top_z + 0.04), Vector3(half + 0.02, roof + 0.05, rear_top - 0.04))
	var mid := (top_z + rear_top) * 0.5
	for z: float in [lerpf(top_z, rear_top, 0.3), mid + 0.12]:
		_col(lining, 0.5, 0.9, 0.1)
		_span(Vector3(-half + 0.01, roof + 0.008, z - 0.022), Vector3(half - 0.01, roof + 0.03, z + 0.022), 0.01)
	# Interior lamp.
	_col(&"chrome", 0.5, 0.9)
	_span(Vector3(-0.055, roof + 0.008, top_z + 0.09), Vector3(0.055, roof + 0.028, top_z + 0.15), 0.006)
	_col(&"lamp", 0.3, 1.0, 0.15)
	_span(Vector3(-0.04, roof + 0.003, top_z + 0.1), Vector3(0.04, roof + 0.012, top_z + 0.14), 0.004)


func _dash() -> void:
	var w := side + 0.02
	var pad: StringName = &"dash"
	var pad_shade := 0.35
	var face: StringName = &"dash_warm"
	var face_shade := 0.6
	if style == HATCH:
		pad = &"dash_grey"
		pad_shade = 0.3
		face = &"dash_grey"
		face_shade = 0.65
	elif style == RACE:
		pad = &"carbon"
		pad_shade = 0.35
		face = &"carbon"
		face_shade = 0.75
	var lip := sill - 0.012
	# Top pad, falling slightly from the screen to the lip.
	_col(pad, pad_shade)
	_prism(PackedVector3Array([Vector3(-w, sill - 0.012, base_z), Vector3(w, sill - 0.012, base_z),
			Vector3(w, lip, dash - 0.015), Vector3(-w, lip, dash - 0.015)]), Vector3(0.0, -0.05, 0.0))
	if style == HATCH:
		_span(Vector3(-w, lip - 0.05, dash - 0.035), Vector3(w, lip + 0.002, dash + 0.006), 0.006)
	else:
		b.rod(Vector3(-w, lip - 0.018, dash - 0.015), Vector3(w, lip - 0.018, dash - 0.015), 0.019, 0.019, 10)
		if style == CLASSIC:
			_stitches(Vector3(-w, lip, dash - 0.015), Vector3(w, lip, dash - 0.015), Vector3.UP, 0.017, &"dash_warm", 1.0)
	# Seam across the top and the demister slots.
	_col(&"black", 0.1, 0.8)
	_span(Vector3(-w, lip - 0.001, dash - 0.09), Vector3(w, lip + 0.0012, dash - 0.086))
	for x: float in [eye.x, -eye.x]:
		_col(&"black", 0.5, 0.9)
		_span(Vector3(x - 0.14, sill - 0.015, base_z + 0.045), Vector3(x + 0.14, sill - 0.004, base_z + 0.095), 0.004)
		for k in 12:
			_col(&"black", 0.0, 0.5)
			var vx := x - 0.125 + k * 0.022
			_span(Vector3(vx, sill - 0.005, base_z + 0.053), Vector3(vx + 0.009, sill - 0.0028, base_z + 0.087))

	# Fascia.
	var low := sill - (0.21 if style != RACE else 0.17)
	_col(face, face_shade, 0.9)
	_span(Vector3(-w, low, dash - 0.09), Vector3(w, lip - 0.03, dash - 0.01), 0.006)
	# Knee rail and the dark under the dash.
	_col(pad, pad_shade + 0.1, 0.6)
	b.rod(Vector3(-w, low - 0.004, dash - 0.026), Vector3(w, low - 0.004, dash - 0.026), 0.017, 0.017, 8)
	_col(&"black", 0.3, 0.3)
	_span(Vector3(-w, low - 0.07, dash - 0.24), Vector3(w, low + 0.01, dash - 0.06), 0.01)
	# Loose wires in the driver's footwell.
	for k in 3:
		_col([&"switch_red", &"switch_amber", &"black"][k], 0.3, 0.45)
		b.pipe(PackedVector3Array([Vector3(eye.x + 0.17 + k * 0.012, low - 0.06, dash - 0.1),
				Vector3(eye.x + 0.2 + k * 0.014, low - 0.16 - k * 0.02, dash - 0.2),
				Vector3(eye.x + 0.23 + k * 0.012, low - 0.1, base_z + 0.01)]), 0.004, 4)

	# Screws along the fascia.
	for x: float in [-w + 0.05, eye.x - 0.19, eye.x + 0.185, -0.13 + 0.3, w - 0.05]:
		for y: float in [lip - 0.055, low + 0.025]:
			_bolt(Vector3(x, y, dash - 0.0095), Vector3.BACK, 0.0055)

	# Face vents.
	for x: float in [-w + 0.1, w - 0.1]:
		_vent(Vector3(x, lip - 0.075, dash - 0.008), 0.11, 0.055)

	match style:
		CLASSIC: _classic_cluster()
		HATCH: _hatch_cluster()
		RACE: _race_cluster()


func _vent(at: Vector3, w: float, h: float) -> void:
	_col(&"chrome" if style == CLASSIC else &"black", 0.5 if style == CLASSIC else 0.8)
	for y: float in [-1.0, 1.0]:
		_box(Vector3(w, 0.008, 0.016), at + Vector3(0.0, y * h * 0.5, 0.004), 0.002)
		_box(Vector3(0.008, h, 0.016), at + Vector3(y * w * 0.5, 0.0, 0.004), 0.002)
	_col(&"black", 0.0, 0.4)
	_box(Vector3(w - 0.008, h - 0.008, 0.004), at + Vector3(0.0, 0.0, -0.001))
	_col(&"black", 0.75, 0.8)
	for k in 4:
		_box(Vector3(w - 0.014, 0.0045, 0.012), at + Vector3(0.0, -h * 0.5 + h * (k + 1) / 5.0, 0.003),
				0.0, Basis(Vector3.RIGHT, 0.4))
	_box(Vector3(0.012, 0.012, 0.008), at + Vector3(0.012, 0.0, 0.012), 0.002)


## One dial in the current frame at `at` (local). Registers where its needle goes.
func _dial(name: StringName, at: Vector3, radius: float, full: float, major: int, minor: int,
		labels: PackedStringArray, title: String, red_from := -1.0) -> void:
	var keep := b.xf
	b.xf = keep * Transform3D(Basis.IDENTITY, at)
	_col(&"gauge_face", 0.25)
	b.disc(Vector3(0.0, 0.0, 0.001), radius, 28)
	_col(&"gauge_face", 0.9)
	b.ring(Vector3(0.0, 0.0, 0.001), radius * 0.985, 0.0012, 28, 4)
	_col(&"chrome" if style == CLASSIC else (&"black" if style == HATCH else &"alu"), 0.75)
	b.ring(Vector3(0.0, 0.0, 0.004), radius + 0.0032, 0.0042, 28, 6)
	var small := radius < 0.04
	var a0 := deg_to_rad(Cockpit.SWEEP.x)
	var a1 := deg_to_rad(Cockpit.SWEEP.y)
	if red_from >= 0.0:
		var from := lerpf(a0, a1, red_from / full)
		var steps := 8
		for k in steps:
			var p := lerpf(from, a1, float(k) / steps)
			var q := lerpf(from, a1, float(k + 1) / steps)
			var o := Vector3(0.0, 0.0, 0.0017)
			var dp := Vector3(cos(p), sin(p), 0.0)
			var dq := Vector3(cos(q), sin(q), 0.0)
			_col(&"switch_red", 0.85, 1.0, 0.5)
			b.quad(o + dq * radius * 0.82, o + dq * radius * 0.95, o + dp * radius * 0.95, o + dp * radius * 0.82)
	_col(&"text", 0.8, 1.0, 0.55)
	for k in (major - 1) * minor + 1:
		var angle := lerpf(a0, a1, float(k) / ((major - 1) * minor))
		var big := k % minor == 0
		_radial(angle, radius * (0.77 if big else 0.85), radius * 0.95,
				radius * (0.042 if big else 0.018), 0.0022)
	for k in labels.size():
		if labels[k] == "":
			continue
		var angle := lerpf(a0, a1, float(k) / (labels.size() - 1))
		var reach := radius * (0.54 if not small else 0.48)
		_text(labels[k], Vector3(cos(angle) * reach, sin(angle) * reach, 0.0024),
				radius * (0.135 if not small else 0.25))
	if title != "":
		_text(title, Vector3(0.0, -radius * (0.55 if not small else 0.62), 0.0024),
				maxf(radius * 0.11, 0.0055), &"text", 0.4, 0.4)
	_col(&"black", 0.4)
	b.rod(Vector3(0.0, 0.0, 0.001), Vector3(0.0, 0.0, 0.004), radius * 0.13, radius * 0.13, 10, false, true)
	b.xf = keep
	dials[name] = {frame = keep * Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.0, 0.0055)),
			radius = radius, full = full}


func _tach(at: Vector3, radius: float) -> void:
	var full := ceilf((spec.redline + 600.0) / 1000.0) * 1000.0
	var labels := PackedStringArray()
	for k in int(full / 1000.0) + 1:
		labels.append(str(k))
	_dial(&"tach", at, radius, full, labels.size(), 5 if radius > 0.05 else 2, labels, "RPM x1000", spec.redline)


func _speedo(at: Vector3, radius: float, full: float) -> void:
	var step := 40 if radius > 0.04 else 80
	var labels := PackedStringArray()
	for k in int(full) / step + 1:
		labels.append(str(k * step))
	_dial(&"speed", at, radius, full, labels.size(), 4, labels, "km/h")


func _small(name: StringName, at: Vector3, radius: float) -> void:
	var labels: PackedStringArray
	match name:
		&"fuel": labels = PackedStringArray(["E", "", "F"])
		&"temp": labels = PackedStringArray(["C", "", "H"])
		&"oil": labels = PackedStringArray(["0", "", "8"])
		_: labels = PackedStringArray(["0", "", "1"])
	var titles := {&"fuel": "FUEL", &"temp": "TEMP", &"oil": "OIL", &"boost": "BOOST"}
	_dial(name, at, radius, 1.0, 3, 4, labels, titles[name], 0.82 if name == &"temp" else -1.0)


## Warning lamp: a dark lens in the static mesh, lit by its own mesh.
func _lamp(name: StringName, at: Vector3, size: float, colour: StringName, words: String) -> void:
	_col(&"chrome" if style == CLASSIC else &"black", 0.55)
	b.ring(at + Vector3(0.0, 0.0, 0.002), size * 0.6, size * 0.14, 12, 4)
	_col(colour, 0.0, 0.45)
	b.disc(at + Vector3(0.0, 0.0, 0.0025), size * 0.55, 12)
	if words != "":
		_text(words, at + Vector3(0.0, -size * 1.25, 0.002), 0.0052, &"text", 0.3, 0.4)
	lamps[name] = {frame = b.xf * Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.0, 0.0038)),
			size = size * 0.55, colour = colour}


## The instrument pod ahead of the driver, leaning back to face the eye.
func _pod(width: float, height: float, face: StringName, face_shade: float, shell: StringName, hood_depth: float) -> Transform3D:
	var at := Vector3(wheel.x, sill - 0.072, dash + 0.032)
	var frame := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-22.0)), at)
	b.xf = frame
	_col(shell, 0.4)
	_box(Vector3(width + 0.026, height + 0.012, 0.075), Vector3(0.0, 0.0, -0.039), 0.012)
	_col(face, face_shade)
	_box(Vector3(width, height, 0.008), Vector3(0.0, 0.0, -0.004), 0.003)
	# Hood over the dials, with cheeks.
	_col(shell, 0.45)
	_box(Vector3(width + 0.035, 0.014, hood_depth), Vector3(0.0, height * 0.5 + 0.012, hood_depth * 0.5 - 0.035), 0.006)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.014, height * 0.75, hood_depth * 0.65),
				Vector3(s * (width * 0.5 + 0.012), height * 0.14, hood_depth * 0.33 - 0.035), 0.005)
		for y: float in [-1.0, 1.0]:
			_bolt(Vector3(s * (width * 0.5 - 0.009), y * (height * 0.5 - 0.009), 0.0), Vector3.BACK, 0.0042)
	return frame


func _classic_cluster() -> void:
	var frame := _pod(0.31, 0.142, &"alu", 0.15, &"dash", 0.062)
	_speedo(Vector3(-0.072, 0.0, 0.0), 0.061, 240.0)
	_tach(Vector3(0.072, 0.0, 0.0), 0.061)
	_lamp(&"oil", Vector3(-0.0, 0.043, 0.0), 0.012, &"lamp_red", "")
	_lamp(&"battery", Vector3(-0.0, -0.028, 0.0), 0.012, &"lamp_amber", "")
	_lamp(&"handbrake", Vector3(-0.0, -0.053, 0.0), 0.012, &"lamp_red", "")
	_text("OIL", Vector3(0.0, 0.027, 0.002), 0.0055, &"ink", 0.5, 0.0)
	b.xf = frame
	_lamp(&"shift", Vector3(0.0, 0.066, 0.004), 0.016, &"lamp_red", "")
	b.xf = Transform3D.IDENTITY

	# Three small dials on the centre stack, turned to the driver.
	var stack := _facing(Vector3(wheel.x + 0.335, sill - 0.092, dash + 0.022), 0.75)
	b.xf = stack
	_col(&"dash", 0.35)
	_box(Vector3(0.208, 0.084, 0.05), Vector3(0.0, 0.0, -0.027), 0.01)
	_col(&"alu", 0.45)
	_box(Vector3(0.198, 0.074, 0.006), Vector3(0.0, 0.0, -0.003), 0.002)
	var names: Array[StringName] = [&"fuel", &"temp", &"oil"]
	for k in 3:
		_small(names[k], Vector3((k - 1) * 0.064, 0.0, 0.0), 0.027)
	b.xf = Transform3D.IDENTITY
	_board(Vector3(wheel.x + 0.30, sill + 0.033, dash - 0.055), &"dash", &"chrome")


func _hatch_cluster() -> void:
	var frame := _pod(0.29, 0.15, &"black", 0.5, &"dash_grey", 0.05)
	_speedo(Vector3(-0.064, 0.006, 0.0), 0.059, 200.0)
	_tach(Vector3(0.062, 0.02, 0.0), 0.047)
	_small(&"fuel", Vector3(0.038, -0.048, 0.0), 0.021)
	_small(&"temp", Vector3(0.094, -0.048, 0.0), 0.021)
	_lamp(&"oil", Vector3(-0.128, -0.058, 0.0), 0.011, &"lamp_red", "")
	_lamp(&"battery", Vector3(-0.103, -0.06, 0.0), 0.011, &"lamp_amber", "")
	_lamp(&"handbrake", Vector3(-0.01, -0.062, 0.0), 0.011, &"lamp_red", "")
	b.xf = frame
	_lamp(&"shift", Vector3(0.128, 0.058, 0.0), 0.016, &"lamp_amber", "")
	b.xf = Transform3D.IDENTITY
	_board(Vector3(wheel.x + 0.29, sill + 0.036, dash - 0.05), &"dash_grey", &"black")


func _race_cluster() -> void:
	var frame := _pod(0.32, 0.15, &"carbon", 0.3, &"carbon", 0.055)
	_tach(Vector3(0.0, 0.0, 0.0), 0.069)
	_speedo(Vector3(-0.117, -0.02, 0.0), 0.039, 240.0)
	_small(&"boost", Vector3(0.117, -0.028, 0.0), 0.039)
	_lamp(&"oil", Vector3(-0.14, 0.047, 0.0), 0.012, &"lamp_red", "OIL")
	_lamp(&"battery", Vector3(-0.112, 0.047, 0.0), 0.012, &"lamp_amber", "BAT")
	_lamp(&"handbrake", Vector3(-0.084, 0.047, 0.0), 0.012, &"lamp_red", "BRK")
	b.xf = frame
	# Gear display.
	_col(&"black", 0.6)
	_box(Vector3(0.05, 0.056, 0.01), Vector3(0.117, 0.041, 0.002), 0.004)
	_col(&"screen", 0.4, 1.0, 0.3)
	_flat(Vector3(0.117, 0.041, 0.0078), 0.038, 0.044)
	gear_frame = frame * Transform3D(Basis.IDENTITY, Vector3(0.117, 0.041, 0.0095))
	# Shift light beside the tach, where the rim does not hide it.
	_lamp(&"shift", Vector3(0.071, 0.056, 0.0), 0.02, &"lamp_amber", "")
	b.xf = Transform3D.IDENTITY

	var stack := _facing(Vector3(wheel.x + 0.33, sill - 0.085, dash + 0.02), 0.75)
	b.xf = stack
	_col(&"carbon", 0.5)
	_box(Vector3(0.19, 0.08, 0.045), Vector3(0.0, 0.0, -0.024), 0.008)
	var names: Array[StringName] = [&"fuel", &"temp", &"oil"]
	for k in 3:
		_small(names[k], Vector3((k - 1) * 0.06, 0.0, 0.0), 0.025)
	b.xf = Transform3D.IDENTITY
	_board(Vector3(wheel.x + 0.29, sill + 0.036, dash - 0.055), &"carbon", &"alu")


## Timing display on top of the dash. The place nearest the road is for the pace sign, just clear of the wheel rim,
## so the display stands one place further over.
func _board(at: Vector3, shell: StringName, rim: StringName) -> void:
	var near := _facing(at, 0.9)
	sign_frame = near * Transform3D(Basis.IDENTITY, Vector3(0.012, 0.014, 0.0))
	b.xf = near
	_col(shell, 0.3, 0.7)
	_box(Vector3(0.03, 0.05, 0.02), Vector3(0.012, -0.05, -0.022), 0.004)
	var frame := _facing(at + Vector3(0.184, 0.0, 0.012), 0.9)
	b.xf = frame
	_col(shell, 0.4)
	_box(Vector3(0.138, 0.078, 0.032), Vector3(0.0, 0.0, -0.018), 0.008)
	_col(rim, 0.55)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.132, 0.005, 0.006), Vector3(0.0, s * 0.0345, 0.0), 0.0015)
		_box(Vector3(0.005, 0.064, 0.006), Vector3(s * 0.0635, 0.0, 0.0), 0.0015)
		_bolt(Vector3(s * 0.0635, -0.0345, 0.003), Vector3.BACK, 0.0035)
	_col(&"screen", 0.25, 1.0, 0.2)
	_flat(Vector3(0.0, 0.0, -0.0015), 0.122, 0.064)
	_col(shell, 0.3, 0.7)
	_box(Vector3(0.03, 0.04, 0.02), Vector3(0.0, -0.05, -0.022), 0.004)
	board_frame = frame * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0008))
	b.xf = Transform3D.IDENTITY


func _column() -> void:
	b.xf = Transform3D(layout.wheel_basis(), wheel)
	var shell: StringName = &"black" if style != HATCH else &"dash_grey"
	_col(&"alu", 0.2, 0.45)
	# The race wheel is dished: the column ends inside its hub, or it would stand in front of the badge.
	b.rod(Vector3(0.0, 0.0, -0.066 if style == RACE else -0.04), Vector3(0.0, 0.0, -0.24), 0.018, 0.018, 8)
	_col(shell, 0.45, 0.5)
	if style == RACE:
		b.rod(Vector3(0.0, 0.0, -0.11), Vector3(0.0, 0.0, -0.2), 0.03, 0.036, 10)
	else:
		_box(Vector3(0.085, 0.08, 0.1), Vector3(0.0, -0.008, -0.155), 0.022)
		# Ignition key.
		_col(&"chrome", 0.6, 0.7)
		b.rod(Vector3(0.042, -0.02, -0.14), Vector3(0.058, -0.022, -0.135), 0.011, 0.011, 8)
		_box(Vector3(0.018, 0.022, 0.004), Vector3(0.067, -0.023, -0.133), 0.001)
	# Stalks.
	for s: float in [-1.0, 1.0]:
		_col(shell, 0.55, 0.75)
		var tip := Vector3(s * 0.135, 0.012, -0.095)
		b.rod(Vector3(s * 0.03, 0.0, -0.15), tip, 0.007, 0.007, 6)
		b.rod(tip, tip + Vector3(s * 0.03, 0.004, 0.008), 0.0105, 0.009, 8)
		_col(&"text", 0.4, 0.8)
		b.ring(tip + Vector3(s * 0.008, 0.001, 0.002), 0.0105, 0.001, 8, 4)
	b.xf = Transform3D.IDENTITY


func _tunnel() -> void:
	var tx := 0.04
	var back := rear_base - 0.32
	var row: StringName = &"dash" if style == CLASSIC else (paint_row() if style == HATCH else &"carbon")
	var top := floor_y + 0.16
	_col(row, 0.45 if style != HATCH else 0.35, 0.65)
	var section := PackedVector3Array([Vector3(tx - 0.15, floor_y, base_z), Vector3(tx - 0.105, top, base_z),
			Vector3(tx + 0.125, top, base_z), Vector3(tx + 0.17, floor_y, base_z)])
	_prism(section, Vector3(0.0, 0.0, back - base_z))
	for z: float in [eye.z - 0.55, eye.z - 0.1, eye.z + 0.1, back - 0.1]:
		for x: float in [tx - 0.085, tx + 0.105]:
			_bolt(Vector3(x, top, z), Vector3.UP, 0.007)
	if style == HATCH:
		# Pressed ribs in the bare metal.
		for x: float in [-0.04, 0.02]:
			_col(row, 0.55, 0.7)
			_span(Vector3(tx + x, top - 0.004, eye.z + 0.12), Vector3(tx + x + 0.02, top + 0.005, back - 0.02), 0.004)

	var base := layout.shifter_base
	var seq := spec.lever == CarSpec.Lever.SEQUENTIAL
	var plate_y := base.y + (0.23 if seq else 0.15)
	if style == HATCH:
		_boot(Vector3(base.x, top, base.z), 0.058, plate_y - 0.012, 0.031)
	else:
		# A pedestal under the gate.
		var row_c: StringName = &"dash_warm" if style == CLASSIC else &"carbon"
		_col(row_c, 0.55, 0.75)
		_prism(PackedVector3Array([
				Vector3(base.x - 0.072, top - 0.02, base.z - 0.11), Vector3(base.x + 0.072, top - 0.02, base.z - 0.11),
				Vector3(base.x + 0.072, top - 0.02, base.z + 0.11), Vector3(base.x - 0.072, top - 0.02, base.z + 0.11)]),
				Vector3(0.0, 0.01, 0.0))
		_box(Vector3(0.106, plate_y - top, 0.142), Vector3(base.x, (plate_y + top) * 0.5 - 0.006, base.z), 0.012)
		if seq:
			_sequential_plate(Vector3(base.x, plate_y, base.z))
		else:
			_gate_plate(Vector3(base.x, plate_y, base.z), (plate_y - base.y) / layout.knob_point(Vector2.ZERO).distance_to(base))
	# Handbrake mount with its master cylinder and line.
	var bb := layout.brake_base
	_col(&"alu", 0.45, 0.8)
	_span(Vector3(bb.x - 0.034, top - 0.01, bb.z - 0.075), Vector3(bb.x + 0.034, top + 0.012, bb.z + 0.06), 0.004)
	for s: float in [-1.0, 1.0]:
		_col(&"alu", 0.6, 0.85)
		_prism(PackedVector3Array([Vector3(bb.x + s * 0.02, top, bb.z - 0.045), Vector3(bb.x + s * 0.02, top, bb.z + 0.04),
				Vector3(bb.x + s * 0.02, bb.y + 0.025, bb.z + 0.014), Vector3(bb.x + s * 0.02, bb.y + 0.025, bb.z - 0.018)]),
				Vector3(s * 0.006, 0.0, 0.0))
		_bolt(Vector3(bb.x + s * 0.026, bb.y, bb.z), Vector3(s, 0.0, 0.0), 0.009)
		for z: float in [-0.063, 0.048]:
			_bolt(Vector3(bb.x + s * 0.022, top + 0.012, bb.z + z), Vector3.UP, 0.006)
	_col(&"chrome", 0.45, 0.8)
	b.rod(Vector3(bb.x, top + 0.035, bb.z - 0.04), Vector3(bb.x, top + 0.03, bb.z - 0.16), 0.014, 0.014, 8)
	_col(&"switch_amber", 0.4, 0.7)
	b.pipe(PackedVector3Array([Vector3(bb.x, top + 0.03, bb.z - 0.16), Vector3(bb.x + 0.02, top + 0.012, bb.z - 0.22),
			Vector3(bb.x + 0.03, top + 0.008, base_z + 0.02)]), 0.004, 5)


## Rubber gaiter around a lever.
func _boot(at: Vector3, radius: float, up_to: float, neck: float) -> void:
	var keep := b.smooth
	b.smooth = false
	_col(&"black", 0.45, 0.7)
	_box(Vector3(radius * 2.3, 0.014, radius * 2.5), at + Vector3(0.0, 0.004, 0.0), 0.004)
	var h := up_to - at.y
	for k in 4:
		var t0 := k / 4.0
		var t1 := (k + 1) / 4.0
		_col(&"rubber", 0.35 + 0.45 * (k % 2), 0.8)
		var r0 := lerpf(radius, neck, t0)
		var r1 := lerpf(radius, neck, t1)
		b.rod(at + Vector3(0.0, h * t0, 0.0), at + Vector3(0.0, h * t1, 0.0),
				r0 * (1.08 if k % 2 == 1 else 0.92), r1 * (0.92 if k % 2 == 1 else 1.08), 8, false, k == 3)
	b.smooth = keep
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			_bolt(at + Vector3(s * radius * 0.95, 0.011, t * radius * 1.05), Vector3.UP, 0.005)


## The metal H-gate. `ratio` is how far up the lever the plate sits, as a share of its length.
func _gate_plate(at: Vector3, ratio: float) -> void:
	var sx := layout.shifter_throw.x * ratio
	var sz := layout.shifter_throw.y * ratio
	_col(&"alu", 0.75)
	_box(Vector3(0.104, 0.008, 0.138), at + Vector3(0.0, -0.004, 0.0), 0.003)
	_col(&"black", 0.0, 0.4)
	var y := at.y + 0.0007
	var slot := 0.0085
	var quad := func(x0: float, z0: float, x1: float, z1: float) -> void:
		b.quad(Vector3(at.x + x0, y, at.z + z1), Vector3(at.x + x1, y, at.z + z1),
				Vector3(at.x + x1, y, at.z + z0), Vector3(at.x + x0, y, at.z + z0))
	# Crossbar, then each column above and below it, without overlaps.
	quad.call(-sx - slot, -slot, sx + slot, slot)
	for col in 3:
		var x := (col - 1) * sx
		if col * 2 < spec.top_gear():
			quad.call(x - slot, -sz - slot, x + slot, -slot)
		if col * 2 + 1 < spec.top_gear() or col == 2:
			quad.call(x - slot, slot, x + slot, sz + slot)
	# Engraved pattern.
	var keep := b.xf
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	b.xf = Transform3D(flat, Vector3(at.x, at.y + 0.0009, at.z))
	for g in range(-1, spec.top_gear() + 1):
		if g == 0:
			continue
		var p := ShiftGate.slot(g)
		_text("R" if g < 0 else str(g), Vector3(p.x * (sx + 0.006), p.y * (sz + 0.021), 0.0), 0.0125, &"ink", 0.2, 0.0)
	b.xf = keep
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			_bolt(at + Vector3(s * 0.044, 0.0, t * 0.061), Vector3.UP, 0.0048)


func _sequential_plate(at: Vector3) -> void:
	_col(&"alu", 0.7)
	_box(Vector3(0.096, 0.008, 0.16), at + Vector3(0.0, -0.004, 0.0), 0.003)
	_col(&"black", 0.0, 0.4)
	_box(Vector3(0.019, 0.0012, 0.108), at + Vector3(0.0, 0.0003, 0.0))
	var keep := b.xf
	b.xf = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(at.x, at.y + 0.0012, at.z))
	# Forward is down a gear, back is up.
	_text("DOWN", Vector3(0.0, 0.067, 0.0), 0.0095, &"ink", 0.2, 0.0)
	_text("UP", Vector3(0.0, -0.068, 0.0), 0.0095, &"ink", 0.2, 0.0)
	for s: float in [-1.0, 1.0]:
		_col(&"switch_red" if s > 0.0 else &"switch_green", 0.7)
		for x: float in [-0.028, 0.028]:
			b.tri(Vector3(x - 0.01, s * 0.026, 0.0) if s > 0.0 else Vector3(x + 0.01, s * 0.026, 0.0),
					Vector3(x + 0.01, s * 0.026, 0.0) if s > 0.0 else Vector3(x - 0.01, s * 0.026, 0.0),
					Vector3(x, s * 0.046, 0.0))
	b.xf = keep
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			_bolt(at + Vector3(s * 0.038, 0.0, t * 0.069), Vector3.UP, 0.0048)


func _doors() -> void:
	var back := rear_base - 0.32
	var card: StringName = &"fabric" if style == CLASSIC else (&"dash_grey" if style == HATCH else &"carbon")
	var front := base_z
	for s: float in [-1.0, 1.0]:
		# The card itself, and the quarter panel behind the B pillar.
		_col(card, 0.3 if style == CLASSIC else 0.45, 0.8)
		_span(Vector3(s * side, floor_y, front), Vector3(s * (side + 0.03), sill - 0.03, pillar - 0.01), 0.006)
		_col(card, 0.3, 0.6)
		_span(Vector3(s * side, floor_y, pillar + 0.01), Vector3(s * (side + 0.03), sill - 0.03, rear_base), 0.006)
		# Door top: trim ledge and the window seal.
		var top: StringName = &"dash" if style == CLASSIC else (&"dash_grey" if style == HATCH else paint_row())
		_col(top, 0.55, 0.9)
		_span(Vector3(s * (side - 0.022), sill - 0.045, front), Vector3(s * (side + 0.035), sill - 0.006, rear_base), 0.013)
		_col(&"rubber", 0.6)
		b.pipe(PackedVector3Array([Vector3(s * (half + 0.004), sill - 0.001, front + 0.02),
				Vector3(s * (half + 0.004), sill - 0.001, pillar - 0.05)]), 0.0075, 6)
		var x := s * (side - 0.002)
		var z0 := eye.z - 0.5
		if style == RACE:
			# Bare panel: riveted, with a pull strap and a net-free window.
			_col(&"alu", 0.35, 0.8)
			_span(Vector3(x - s * 0.006, floor_y + 0.14, z0 - 0.12), Vector3(x, sill - 0.1, pillar - 0.09), 0.003)
			for k in 8:
				for y: float in [floor_y + 0.16, sill - 0.12]:
					_bolt(Vector3(x - s * 0.006, y, lerpf(z0 - 0.09, pillar - 0.12, k / 7.0)), Vector3(-s, 0.0, 0.0), 0.0045)
			_col(&"switch_red", 0.55, 0.9)
			b.pipe(PackedVector3Array([Vector3(x - s * 0.008, sill - 0.14, eye.z - 0.3), Vector3(x - s * 0.045, sill - 0.16, eye.z - 0.24),
					Vector3(x - s * 0.045, sill - 0.16, eye.z - 0.12), Vector3(x - s * 0.008, sill - 0.14, eye.z - 0.06)]), 0.007, 5)
			continue
		# Raised middle panel with stitching.
		_col(&"leather" if style == CLASSIC else accent_row(), 0.55 if style == CLASSIC else 0.2, 0.85)
		_span(Vector3(x - s * 0.01, sill - 0.27, z0 - 0.05), Vector3(x, sill - 0.09, pillar - 0.09), 0.006)
		for y: float in [sill - 0.102, sill - 0.258]:
			_stitches(Vector3(x - s * 0.01, y, z0 - 0.035), Vector3(x - s * 0.01, y, pillar - 0.105), Vector3(-s, 0.0, 0.0),
					0.02, &"text", 0.2)
		if style == CLASSIC:
			_col(&"wood_rim", 0.55, 0.95)
			_span(Vector3(x - s * 0.014, sill - 0.08, front + 0.1), Vector3(x, sill - 0.052, pillar - 0.06), 0.005)
		# Armrest.
		_col(&"black", 0.7, 0.85)
		_span(Vector3(x - s * 0.055, sill - 0.245, eye.z - 0.22), Vector3(x, sill - 0.215, eye.z + 0.08), 0.012)
		# Latch handle in its cup.
		var hz := eye.z - 0.3
		_col(&"black", 0.2, 0.6)
		_span(Vector3(x - s * 0.014, sill - 0.17, hz - 0.06), Vector3(x - s * 0.008, sill - 0.12, hz + 0.06), 0.002)
		_col(&"chrome", 0.7)
		b.pipe(PackedVector3Array([Vector3(x - s * 0.014, sill - 0.145, hz - 0.045), Vector3(x - s * 0.03, sill - 0.145, hz - 0.03),
				Vector3(x - s * 0.03, sill - 0.145, hz + 0.045)]), 0.007, 6)
		# Window winder.
		var hub := Vector3(x - s * 0.012, sill - 0.24, eye.z - 0.4)
		_col(&"chrome", 0.55)
		b.rod(hub, hub + Vector3(-s * 0.012, 0.0, 0.0), 0.017, 0.015, 10)
		var tip := hub + Vector3(-s * 0.014, -0.045, 0.045)
		b.rod(hub + Vector3(-s * 0.012, 0.0, 0.0), tip, 0.008, 0.006, 6)
		_col(&"black", 0.8)
		b.rod(tip, tip + Vector3(-s * 0.022, 0.0, 0.0), 0.009, 0.009, 8)
		# Speaker and map pocket.
		var sp := Vector3(x - s * 0.004, floor_y + 0.2, front + 0.24)
		_col(&"black", 0.3, 0.7)
		b.rod(sp + Vector3(s * 0.004, 0.0, 0.0), sp + Vector3(-s * 0.008, 0.0, 0.0), 0.065, 0.06, 14)
		for k in 5:
			_col(&"black", 0.85, 0.7)
			_box(Vector3(0.004, 0.006, 0.09 - absf(k - 2) * 0.016), sp + Vector3(-s * 0.009, (k - 2) * 0.019, 0.0))
		_col(card, 0.6, 0.7)
		_span(Vector3(x - s * 0.035, floor_y + 0.1, eye.z - 0.32), Vector3(x, floor_y + 0.2, eye.z + 0.1), 0.01)
		# Lock pin.
		_col(&"chrome", 0.6)
		b.rod(Vector3(s * (side - 0.006), sill - 0.008, pillar - 0.1), Vector3(s * (side - 0.006), sill + 0.022, pillar - 0.1),
				0.005, 0.007, 6)


func _seat(x: float, driver: bool) -> void:
	var race := style == RACE
	var cloth: StringName = &"leather"
	var cloth_shade := 0.6
	var edge: StringName = &"black"
	var insert: StringName = &"fabric"
	if style == HATCH:
		insert = &"fabric_red" if livery % 2 == 0 else &"fabric_blue"
		cloth = insert
		cloth_shade = 0.35
	elif race:
		cloth = &"black"
		cloth_shade = 0.8
		insert = &"fabric_red" if livery % 2 == 0 else &"fabric_blue"
		edge = &"carbon"
	var front := eye.z - 0.30
	var hinge := eye.z + 0.20
	var top := floor_y + 0.2
	# Rails and base.
	for s: float in [-1.0, 1.0]:
		_col(&"alu", 0.2, 0.4)
		_span(Vector3(x + s * 0.17, floor_y, front + 0.02), Vector3(x + s * 0.2, floor_y + 0.07, hinge), 0.005)
		_bolt(Vector3(x + s * 0.185, floor_y + 0.07, front + 0.05), Vector3.UP, 0.007)
	_col(edge, 0.4, 0.55)
	_span(Vector3(x - 0.215, floor_y + 0.07, front), Vector3(x + 0.215, top - 0.04, hinge + 0.05), 0.02)
	# Cushion and its side bolsters.
	_col(cloth, cloth_shade * 0.8, 0.75)
	_span(Vector3(x - 0.17, top - 0.06, front - 0.01), Vector3(x + 0.17, top, hinge), 0.028)
	_col(insert, 0.55, 0.85)
	_span(Vector3(x - 0.11, top - 0.02, front + 0.03), Vector3(x + 0.11, top + 0.006, hinge - 0.02), 0.01)
	for k in 4:
		_col(insert, 0.15, 0.55)
		var z := front + 0.09 + k * 0.085
		_span(Vector3(x - 0.108, top + 0.0055, z), Vector3(x + 0.108, top + 0.0072, z + 0.006))
	for s: float in [-1.0, 1.0]:
		var bx := x + s * 0.19
		_col(cloth, cloth_shade, 0.9)
		_span(Vector3(bx - 0.045, top - 0.07, front - 0.02), Vector3(bx + 0.045, top + 0.05, hinge + 0.04), 0.035)
		_stitches(Vector3(bx - s * 0.012, top + 0.05, front + 0.02), Vector3(bx - s * 0.012, top + 0.05, hinge - 0.02),
				Vector3.UP, 0.019, accent_row(), 0.6)
		_col(&"black", 0.2, 0.5)
		_span(Vector3(x + s * 0.141, top - 0.004, front + 0.02), Vector3(x + s * 0.15, top + 0.004, hinge - 0.02))

	# Backrest, reclined. Local frame: y up the back, -z is the front face.
	var back := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(x, top - 0.02, hinge + 0.04))
	b.xf = back
	var high := 0.64 if race else 0.56
	_col(edge, 0.35 if not race else 0.7, 0.7)
	_box(Vector3(0.40, high, 0.055), Vector3(0.0, high * 0.5, 0.035), 0.024)
	_col(cloth, cloth_shade * 0.8, 0.7)
	_box(Vector3(0.34, high - 0.04, 0.05), Vector3(0.0, high * 0.5, -0.0), 0.022)
	_col(insert, 0.55, 0.85)
	_box(Vector3(0.21, high - 0.14, 0.02), Vector3(0.0, high * 0.5 - 0.02, -0.022), 0.008)
	for k in 5:
		_col(insert, 0.15, 0.5)
		_box(Vector3(0.206, 0.006, 0.004), Vector3(0.0, 0.08 + k * (high - 0.18) / 5.0, -0.0325))
	for s: float in [-1.0, 1.0]:
		_col(cloth, cloth_shade, 0.9)
		_box(Vector3(0.082, high - 0.08, 0.12), Vector3(s * 0.177, (high - 0.08) * 0.5, -0.028), 0.035)
		_stitches(Vector3(s * 0.165, 0.06, -0.088), Vector3(s * 0.165, high - 0.12, -0.088), Vector3.FORWARD,
				0.019, accent_row(), 0.6)
		_col(&"black", 0.2, 0.45)
		_box(Vector3(0.008, high - 0.14, 0.006), Vector3(s * 0.131, high * 0.5 - 0.02, -0.027))
		# Shoulder wings.
		_col(cloth, cloth_shade * 0.9, 0.85)
		_box(Vector3(0.085, 0.14, 0.09 if race else 0.06), Vector3(s * 0.19, high - 0.12, -0.02), 0.03)
		if race:
			# Harness slots.
			_col(&"carbon", 0.3, 0.4)
			_box(Vector3(0.058, 0.04, 0.004), Vector3(s * 0.07, high - 0.1, -0.027), 0.001)
	if race:
		# Head restraint is part of the shell.
		_col(cloth, cloth_shade, 0.9)
		for s: float in [-1.0, 1.0]:
			_box(Vector3(0.055, 0.16, 0.085), Vector3(s * 0.14, high + 0.03, -0.012), 0.025)
		_box(Vector3(0.33, 0.12, 0.055), Vector3(0.0, high + 0.055, 0.025), 0.022)
	else:
		for s: float in [-1.0, 1.0]:
			_col(&"chrome", 0.45, 0.7)
			b.rod(Vector3(s * 0.05, high - 0.02, 0.02), Vector3(s * 0.05, high + 0.07, 0.035), 0.007, 0.007, 6)
		_col(cloth, cloth_shade, 0.9)
		_box(Vector3(0.22, 0.13, 0.075), Vector3(0.0, high + 0.1, 0.03), 0.03)
		_col(insert, 0.55, 0.9)
		_box(Vector3(0.14, 0.07, 0.014), Vector3(0.0, high + 0.1, -0.008), 0.005)

	# Harness, lying unbuckled on the seat.
	var web: StringName = &"switch_red" if style == CLASSIC else (&"black" if style == HATCH else &"switch_green")
	if race and livery % 2 == 1:
		web = &"switch_red"
	for s: float in [-1.0, 1.0]:
		_col(web, 0.35, 0.85)
		_box(Vector3(0.048, high - 0.12, 0.007), Vector3(s * 0.07, high * 0.5 + 0.015, -0.0385), 0.002)
		_stitches(Vector3(s * 0.07 - 0.015, 0.14, -0.0422), Vector3(s * 0.07 - 0.015, high - 0.1, -0.0422),
				Vector3.FORWARD, 0.016)
		_col(&"alu", 0.6)
		_box(Vector3(0.06, 0.035, 0.012), Vector3(s * 0.07, 0.19, -0.044), 0.003)
	_col(&"black", 0.5, 0.9)
	_box(Vector3(0.05, 0.03, 0.008), Vector3(-0.07, 0.31, -0.044), 0.002)
	b.xf = Transform3D.IDENTITY
	for s: float in [-1.0, 1.0]:
		_col(web, 0.3, 0.8)
		_prism(PackedVector3Array([
				Vector3(x + s * 0.195, top + 0.053, hinge - 0.1), Vector3(x + s * 0.155, top + 0.053, hinge - 0.13),
				Vector3(x + s * 0.08, top + 0.014, hinge - 0.27), Vector3(x + s * 0.12, top + 0.014, hinge - 0.24)]),
				Vector3(0.0, -0.007, 0.0))
		_col(&"alu", 0.7, 0.9)
		_box(Vector3(0.036, 0.012, 0.05), Vector3(x + s * 0.092, top + 0.018, hinge - 0.265), 0.004,
				Basis(Vector3.UP, -s * 0.6))
	if driver:
		# Buckle, resting between the knees.
		_col(&"alu", 0.5, 0.9)
		b.rod(Vector3(x, top + 0.006, front + 0.09), Vector3(x, top + 0.028, front + 0.09), 0.035, 0.032, 12)
		_col(&"switch_red", 0.7)
		b.rod(Vector3(x, top + 0.028, front + 0.09), Vector3(x, top + 0.035, front + 0.09), 0.018, 0.016, 10)


func _rear() -> void:
	var back := rear_base - 0.32
	var row: StringName = &"fabric" if style == CLASSIC else (&"dash_grey" if style == HATCH else paint_row())
	_col(row, 0.35, 0.55)
	_span(Vector3(-side - 0.03, floor_y - 0.02, back), Vector3(side + 0.03, sill - 0.09, back + 0.03))
	_col(row, 0.55, 0.85)
	_span(Vector3(-side - 0.02, sill - 0.11, back), Vector3(side + 0.02, sill - 0.075, rear_base + 0.02), 0.006)
	_span(Vector3(-shw_base - 0.02, sill - 0.09, rear_base - 0.015), Vector3(shw_base + 0.02, sill - 0.002, rear_base + 0.03), 0.008)
	_col(&"rubber", 0.5)
	b.pipe(PackedVector3Array([Vector3(-shw_base, sill, rear_base - 0.008), Vector3(shw_base, sill, rear_base - 0.008)]), 0.011, 6)
	for s: float in [-1.0, 1.0]:
		# Speakers on the shelf, or for the race car the strut tops.
		var at := Vector3(s * 0.36, sill - 0.075, (back + rear_base) * 0.5)
		_col(&"black" if style != RACE else &"alu", 0.45, 0.9)
		b.rod(at, at + Vector3(0.0, 0.018, 0.0), 0.075, 0.065, 12)
		if style == RACE:
			for k in 3:
				var a := TAU * k / 3.0
				_bolt(at + Vector3(cos(a) * 0.045, 0.018, sin(a) * 0.045), Vector3.UP, 0.009)


func _mirror_and_visors() -> void:
	var at := Vector3(0.02, roof - 0.062, top_z + 0.07)
	_col(&"black", 0.7, 0.9)
	b.rod(Vector3(0.02, roof - 0.004, top_z + 0.03), at + Vector3(0.0, 0.01, -0.012), 0.008, 0.008, 6)
	b.xf = _facing(at, 0.75)
	_col(&"black" if style != CLASSIC else &"chrome", 0.55)
	_box(Vector3(0.21, 0.064, 0.024), Vector3.ZERO, 0.011)
	var z := 0.0128
	_tint_gradient(Vector3(-0.093, -0.022, z), Vector3(0.093, -0.022, z), Vector3(0.093, 0.022, z), Vector3(-0.093, 0.022, z))
	b.xf = Transform3D.IDENTITY
	for s: float in [-1.0, 1.0]:
		var x := s * 0.34
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(7.0))
		_col(&"dash" if style != HATCH else &"dash_grey", 0.8, 0.8)
		_box(Vector3(0.3, 0.012, 0.11), Vector3(x, roof - 0.004, top_z + 0.11), 0.005, tilt)
		_col(&"chrome", 0.4, 0.8)
		b.rod(Vector3(x - 0.14, roof + 0.004, top_z + 0.052), Vector3(x + 0.14, roof + 0.004, top_z + 0.052), 0.0045, 0.0045, 6)


## Mirror glass: a flat gradient from dark road to pale sky.
func _tint_gradient(a: Vector3, bb: Vector3, cc: Vector3, d: Vector3) -> void:
	b.ao = 1.0
	b.glow = 0.55
	b.quad_gradient(a, bb, cc, d, &"glass", 0.15, 1.0)
	b.glow = 0.0


func _pedal_box() -> void:
	for k in 3:
		var p := pedal_pivot(k)
		_col(&"alu", 0.25, 0.3)
		b.rod(p + Vector3(-0.035, 0.0, 0.0), p + Vector3(0.035, 0.0, 0.0), 0.012, 0.012, 8)
	# Foot rest.
	_col(&"alu", 0.5, 0.4)
	_box(Vector3(0.08, 0.2, 0.012), Vector3(eye.x - 0.235, floor_y + 0.12, base_z + 0.1), 0.003,
			Basis(Vector3.RIGHT, -0.7))
	for i in 5:
		_col(&"black", 0.5, 0.4)
		_box(Vector3(0.07, 0.008, 0.006), Vector3(eye.x - 0.235, floor_y + 0.065 + i * 0.027,
				base_z + 0.155 - i * 0.031), 0.0, Basis(Vector3.RIGHT, -0.7))


# --- Variant details ------------------------------------------------------------------------------

func _toggle(at: Vector3, row: StringName, words: String, up := true) -> void:
	_col(&"chrome", 0.45)
	b.rod(at, at + Vector3(0.0, 0.0, 0.006), 0.0095, 0.0085, 6)
	var tip := at + Vector3(0.0, 0.012 if up else -0.012, 0.028)
	_col(&"chrome", 0.8)
	b.rod(at + Vector3(0.0, 0.0, 0.004), tip, 0.0032, 0.004, 6)
	_col(row, 0.75)
	b.ball(tip, 0.0058, 6, 4)
	if words != "":
		_text(words, at + Vector3(0.0, -0.022, 0.001), 0.0058, &"text", 0.7, 0.45)


## A toggle under a red flip cover.
func _covered(at: Vector3, words: String, open: bool) -> void:
	_toggle(at, &"chrome", "", not open)
	_text(words, at + Vector3(0.0, -0.033, 0.001), 0.0058, &"text", 0.7, 0.45)
	var hinge := at + Vector3(0.0, 0.015, 0.004)
	var basis := Basis(Vector3.RIGHT, deg_to_rad(-105.0 if open else 0.0))
	_col(&"switch_red", 0.6)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(0.003, 0.038, 0.028), hinge + basis * Vector3(s * 0.01, -0.018, 0.016), 0.001, basis)
	_box(Vector3(0.023, 0.038, 0.004), hinge + basis * Vector3(0.0, -0.018, 0.032), 0.0015, basis)
	b.rod(hinge + Vector3(-0.012, 0.0, 0.0), hinge + Vector3(0.012, 0.0, 0.0), 0.0035, 0.0035, 6)


func _knob_dial(at: Vector3, radius: float, turn: float) -> void:
	_col(&"chrome", 0.5)
	b.rod(at, at + Vector3(0.0, 0.0, 0.008), radius * 1.2, radius * 1.15, 10)
	_col(&"black", 0.7)
	b.rod(at + Vector3(0.0, 0.0, 0.008), at + Vector3(0.0, 0.0, 0.024), radius, radius * 0.85, 10)
	_col(&"text", 0.8, 1.0, 0.3)
	_radial_at(at + Vector3(0.0, 0.0, 0.0245), turn, radius * 0.25, radius * 0.8, 0.0022)


func _radial_at(at: Vector3, angle: float, r0: float, r1: float, width: float) -> void:
	var d := Vector3(cos(angle), sin(angle), 0.0)
	var n := Vector3(-d.y, d.x, 0.0) * width * 0.5
	b.quad(at + d * r0 - n, at + d * r1 - n, at + d * r1 + n, at + d * r0 + n)


## Glovebox lid on the passenger side.
func _glovebox(row: StringName, shade: float) -> void:
	var x := -eye.x
	var y := sill - 0.115
	_col(&"black", 0.1, 0.5)
	_span(Vector3(x - 0.16, y - 0.068, dash - 0.012), Vector3(x + 0.16, y + 0.058, dash - 0.008))
	_col(row, shade, 0.95)
	_span(Vector3(x - 0.155, y - 0.063, dash - 0.012), Vector3(x + 0.155, y + 0.053, dash - 0.002), 0.004)
	_col(&"chrome", 0.65)
	_span(Vector3(x - 0.03, y + 0.022, dash - 0.004), Vector3(x + 0.03, y + 0.038, dash + 0.008), 0.004)
	b.rod(Vector3(x + 0.055, y + 0.03, dash - 0.004), Vector3(x + 0.055, y + 0.03, dash + 0.004), 0.009, 0.008, 10)


func _classic_fittings() -> void:
	_glovebox(&"wood_rim", 0.45)
	# Chrome strip under the lip.
	_col(&"chrome", 0.6)
	b.pipe(PackedVector3Array([Vector3(-side, sill - 0.047, dash - 0.008), Vector3(eye.x - 0.18, sill - 0.047, dash - 0.008)]), 0.003, 5)
	b.pipe(PackedVector3Array([Vector3(eye.x + 0.19, sill - 0.047, dash - 0.006), Vector3(side, sill - 0.047, dash - 0.006)]), 0.003, 5)
	# Switch knobs left of the wheel.
	for k in 2:
		_knob_dial(Vector3(eye.x - 0.23, sill - 0.075 - k * 0.06, dash - 0.01), 0.013, 1.2 + k)
	_text("LIGHTS", Vector3(eye.x - 0.23, sill - 0.103, dash - 0.008), 0.0065, &"ink", 0.4, 0.0)
	_text("WIPER", Vector3(eye.x - 0.23, sill - 0.163, dash - 0.008), 0.0065, &"ink", 0.4, 0.0)

	# Lower centre stack: rocker row, heater sliders and a radio.
	var stack := _facing(Vector3(wheel.x + 0.34, sill - 0.185, dash + 0.02), 0.45)
	b.xf = stack
	_col(&"dash", 0.4, 0.85)
	_box(Vector3(0.208, 0.098, 0.06), Vector3(0.0, -0.004, -0.032), 0.008)
	var words := ["FAN", "FOG", "DEMIST", "HAZARD"]
	var rows: Array[StringName] = [&"chrome", &"switch_amber", &"chrome", &"switch_red"]
	for k in 4:
		_toggle(Vector3(-0.072 + k * 0.048, 0.022, 0.0), rows[k], words[k])
	_col(&"alu", 0.55)
	_box(Vector3(0.18, 0.038, 0.005), Vector3(0.0, -0.028, -0.001), 0.001)
	_col(&"black", 0.3)
	_box(Vector3(0.075, 0.018, 0.004), Vector3(0.0, -0.028, 0.0025), 0.001)
	_text("88  92  96  104", Vector3(0.0, -0.028, 0.0048), 0.0055, &"switch_amber", 0.8, 0.7)
	for s: float in [-1.0, 1.0]:
		_knob_dial(Vector3(s * 0.065, -0.028, 0.002), 0.01, 1.6 - s)
	b.xf = Transform3D.IDENTITY
	# Stack sides down to the tunnel.
	_col(&"dash_warm", 0.5, 0.6)
	_span(Vector3(wheel.x + 0.245, floor_y, dash - 0.1), Vector3(wheel.x + 0.44, sill - 0.21, dash - 0.02), 0.01)


func _hatch_fittings() -> void:
	_glovebox(&"dash_grey", 0.55)
	# Boxy centre pod with covered toggles.
	var stack := _facing(Vector3(wheel.x + 0.335, sill - 0.128, dash + 0.022), 0.65)
	b.xf = stack
	_col(&"dash_grey", 0.4)
	_box(Vector3(0.208, 0.146, 0.06), Vector3(0.0, -0.004, -0.033), 0.006)
	_col(&"black", 0.65)
	_box(Vector3(0.192, 0.07, 0.006), Vector3(0.0, 0.022, -0.003), 0.001)
	var words := ["IGN", "PUMP", "FAN", "LAMPS"]
	for k in 4:
		_covered(Vector3(-0.069 + k * 0.046, 0.022, 0.0), words[k], k == 0)
	for k in 3:
		_knob_dial(Vector3(-0.06 + k * 0.06, -0.04, -0.003), 0.013, 2.2 - k * 0.6)
	_text("AIR      HEAT      FLOW", Vector3(0.0, -0.065, -0.002), 0.0062, &"text", 0.7, 0.4)
	for s: float in [-1.0, 1.0]:
		for y: float in [-0.067, 0.059]:
			_bolt(Vector3(s * 0.095, y, -0.003), Vector3.BACK, 0.0045)
	b.xf = Transform3D.IDENTITY
	_col(&"dash_grey", 0.3, 0.55)
	_span(Vector3(wheel.x + 0.25, floor_y + 0.12, dash - 0.12), Vector3(wheel.x + 0.43, sill - 0.17, dash - 0.02), 0.006)
	# Parcel tray on the passenger side.
	_col(&"dash_grey", 0.5, 0.6)
	_span(Vector3(-eye.x - 0.2, sill - 0.3, dash - 0.14), Vector3(side, sill - 0.285, dash - 0.01), 0.005)
	_span(Vector3(-eye.x - 0.2, sill - 0.3, dash - 0.02), Vector3(side, sill - 0.265, dash - 0.008), 0.004)
	# Rally clock on the left.
	b.xf = _facing(Vector3(eye.x - 0.23, sill - 0.09, dash + 0.01), 0.6)
	_col(&"black", 0.6)
	_box(Vector3(0.085, 0.055, 0.035), Vector3(0.0, 0.0, -0.018), 0.007)
	_col(&"screen", 0.3, 1.0, 0.2)
	_flat(Vector3(0.0, 0.006, 0.0003), 0.066, 0.026)
	_text("12:47", Vector3(0.0, 0.006, 0.0012), 0.015, &"screen_ink", 0.6, 1.0)
	_text("TRIP", Vector3(0.0, -0.017, 0.0008), 0.0062)
	b.xf = Transform3D.IDENTITY


func _race_fittings() -> void:
	_cage()
	# Switch panel on a plate under the small dials.
	var stack := _facing(Vector3(wheel.x + 0.34, sill - 0.175, dash + 0.025), 0.55)
	b.xf = stack
	_col(&"alu", 0.35)
	_box(Vector3(0.2, 0.09, 0.012), Vector3(0.0, 0.0, -0.007), 0.003)
	var words := ["IGN", "PUMP", "FAN", "WIPE", "LAMP"]
	var rows: Array[StringName] = [&"switch_red", &"switch_green", &"switch_amber", &"chrome", &"switch_amber"]
	for k in 5:
		var x := -0.074 + k * 0.037
		_col(rows[k], 0.45)
		_box(Vector3(0.028, 0.022, 0.003), Vector3(x, 0.02, -0.0005), 0.001)
		if k == 0:
			_covered(Vector3(x, 0.022, 0.0), words[k], false)
		else:
			_toggle(Vector3(x, 0.014, 0.0), rows[k], words[k])
	_col(&"switch_red", 0.7)
	b.rod(Vector3(-0.055, -0.028, 0.0), Vector3(-0.055, -0.028, 0.014), 0.011, 0.01, 10)
	_text("START", Vector3(-0.018, -0.028, 0.0005), 0.0075, &"ink", 0.3, 0.1)
	_knob_dial(Vector3(0.052, -0.024, -0.001), 0.012, 0.9)
	for s: float in [-1.0, 1.0]:
		for y: float in [-0.035, 0.035]:
			_bolt(Vector3(s * 0.09, y, -0.001), Vector3.BACK, 0.0045)
	b.xf = Transform3D.IDENTITY
	# Fuse panel with labels on the passenger side.
	var fuse := _facing(Vector3(-eye.x + 0.01, sill - 0.105, dash + 0.022), 0.35)
	b.xf = fuse
	_col(&"black", 0.55)
	_box(Vector3(0.22, 0.105, 0.028), Vector3(0.0, 0.0, -0.012), 0.006)
	var names := ["PUMP", "IGN", "FAN", "LAMP", "WIPE", "HORN"]
	var rows_f: Array[StringName] = [&"switch_red", &"switch_amber", &"switch_green", &"switch_amber", &"switch_red", &"switch_green"]
	for k in 6:
		var p := Vector3(-0.065 + (k % 3) * 0.065, 0.024 - (k / 3) * 0.048, 0.003)
		_col(rows_f[k], 0.75)
		_box(Vector3(0.03, 0.016, 0.01), p, 0.003)
		_col(&"gauge_ivory", 0.7)
		_flat(p + Vector3(0.0, -0.018, 0.0005), 0.042, 0.011)
		_text(names[k], p + Vector3(0.0, -0.018, 0.001), 0.0064, &"ink", 0.2, 0.0)
	for s: float in [-1.0, 1.0]:
		_bolt(Vector3(s * 0.099, 0.042, 0.002), Vector3.BACK, 0.0045)
		_bolt(Vector3(s * 0.099, -0.042, 0.002), Vector3.BACK, 0.0045)
	b.xf = Transform3D.IDENTITY
	# Extinguisher pull handle on the dash, and the bottle in the passenger footwell.
	var handle := Vector3(0.17, sill - 0.09, dash - 0.005)
	_col(&"switch_amber", 0.8)
	b.disc(handle + Vector3(0.0, 0.0, 0.001), 0.032, 16)
	_text("E", handle + Vector3(0.0, -0.022, 0.0018), 0.011, &"ink", 0.2, 0.0)
	_col(&"chrome", 0.6)
	b.rod(handle, handle + Vector3(0.0, 0.0, 0.035), 0.006, 0.006, 8)
	_col(&"switch_red", 0.65)
	b.rod(handle + Vector3(-0.028, 0.0, 0.038), handle + Vector3(0.028, 0.0, 0.038), 0.009, 0.009, 8)
	var bz := eye.z - 0.5
	_col(&"switch_red", 0.5, 0.75)
	b.rod(Vector3(-eye.x - 0.14, floor_y + 0.08, bz), Vector3(-eye.x + 0.14, floor_y + 0.08, bz), 0.062, 0.062, 12)
	_col(&"chrome", 0.5, 0.75)
	b.rod(Vector3(-eye.x - 0.14, floor_y + 0.08, bz), Vector3(-eye.x - 0.19, floor_y + 0.08, bz), 0.025, 0.018, 8)
	for x: float in [-0.08, 0.08]:
		_col(&"alu", 0.5, 0.75)
		b.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-eye.x + x, floor_y + 0.08, bz))
		b.ring(Vector3.ZERO, 0.064, 0.007, 14, 4)
		b.xf = Transform3D.IDENTITY
	# Carbon weave hint: fine lines on the fascia.
	_col(&"carbon", 1.0, 0.8)
	for k in 5:
		_span(Vector3(-side, sill - 0.155 + k * 0.009, dash - 0.0102), Vector3(side, sill - 0.1535 + k * 0.009, dash - 0.0093))


func _cage() -> void:
	var r := 0.021
	var hoop := maxf(pillar + 0.1, eye.z + 0.46)
	var foot := floor_y + 0.02
	_col(&"cage", 0.55, 0.85)
	var x := half - 0.045
	# Main hoop behind the seats.
	b.pipe(PackedVector3Array([Vector3(-side + 0.03, foot, hoop), Vector3(-x, sill, hoop), Vector3(-x + 0.05, roof - 0.015, hoop),
			Vector3(x - 0.05, roof - 0.015, hoop), Vector3(x, sill, hoop), Vector3(side - 0.03, foot, hoop)]), r, 8)
	b.pipe(PackedVector3Array([Vector3(-x, sill - 0.02, hoop), Vector3(x, sill - 0.02, hoop)]), r * 0.85, 6)
	b.pipe(PackedVector3Array([Vector3(-x + 0.05, roof - 0.015, hoop), Vector3(side - 0.04, foot, hoop + 0.02)]), r * 0.85, 6)
	for s: float in [-1.0, 1.0]:
		_col(&"cage", 0.55, 0.85)
		# Front legs follow the A pillars down past the ends of the dash.
		b.pipe(PackedVector3Array([Vector3(s * (x - 0.05), roof - 0.015, hoop), Vector3(s * (shw_top - 0.005), roof - 0.022, top_z + 0.035),
				Vector3(s * (shw_base - 0.012), sill + 0.01, base_z + 0.11), Vector3(s * (side - 0.035), sill - 0.12, dash - 0.05),
				Vector3(s * (side - 0.035), foot, dash - 0.02)]), r, 8)
		# Door bars, crossed.
		b.pipe(PackedVector3Array([Vector3(s * (side - 0.03), sill - 0.09, dash - 0.02), Vector3(s * (side - 0.03), foot + 0.12, hoop - 0.01)]), r * 0.85, 6)
		b.pipe(PackedVector3Array([Vector3(s * (side - 0.03), foot + 0.1, dash - 0.02), Vector3(s * (side - 0.03), sill - 0.09, hoop - 0.01)]), r * 0.85, 6)
		# Back stays.
		b.pipe(PackedVector3Array([Vector3(s * (x - 0.05), roof - 0.015, hoop), Vector3(s * (x - 0.09), sill - 0.08, rear_base - 0.06)]), r, 6)
		# Padding where a helmet would reach.
		_col(&"black", 0.75)
		if s < 0.0:
			b.rod(Vector3(-x + 0.005, sill + 0.08, hoop), Vector3(-x + 0.035, roof - 0.07, hoop), r * 1.6, r * 1.6, 8)
	_col(&"cage", 0.5, 0.6)
	b.pipe(PackedVector3Array([Vector3(-side + 0.04, sill - 0.16, dash - 0.05), Vector3(side - 0.04, sill - 0.16, dash - 0.05)]), r * 0.8, 6)


# --- Moving parts ---------------------------------------------------------------------------------

## In the wheel's frame: x right, y up, z towards the driver.
func wheel_mesh() -> ArrayMesh:
	b = MeshBuilder.new()
	var r := layout.wheel_radius
	var t := layout.rim_thickness
	match style:
		CLASSIC:
			_col(&"wood_rim", 0.6)
			b.ring(Vector3.ZERO, r, t, 40, 8)
			# Darker laminations and rivets.
			_col(&"wood_rim", 0.1)
			b.ring(Vector3(0.0, 0.0, t * 0.9), r, t * 0.14, 40, 4)
			for k in 24:
				var a := TAU * (k + 0.5) / 24.0
				_col(&"chrome", 0.7)
				var p := Vector3(cos(a), sin(a), 0.0) * (r - t * 0.45)
				b.rod(p + Vector3(0.0, 0.0, t * 0.82), p + Vector3(0.0, 0.0, t * 1.02), 0.0032, 0.0022, 5, false, true)
			for a: float in [0.0, PI, PI * 1.5]:
				_spoke(a, r - t * 0.7, 0.045, 0.028, -0.028, &"alu", 0.75)
				_col(&"black", 0.1, 0.6)
				var d := Vector3(cos(a), sin(a), 0.0)
				for k in 3:
					var at := lerpf(0.066, r - 0.045, k / 2.0)
					var z := lerpf(-0.028, 0.0, (at - 0.03) / (r - t * 0.7 - 0.03))
					b.disc(d * at + Vector3(0.0, 0.0, z + 0.0052), 0.0085 - k * 0.0012, 10)
			_col(&"black", 0.6)
			b.rod(Vector3(0.0, 0.0, -0.045), Vector3(0.0, 0.0, -0.018), 0.044, 0.042, 16)
			_col(&"chrome", 0.75)
			b.ring(Vector3(0.0, 0.0, -0.016), 0.036, 0.0045, 20, 6)
			_col(&"black", 0.8)
			b.rod(Vector3(0.0, 0.0, -0.018), Vector3(0.0, 0.0, -0.006), 0.032, 0.026, 16)
			var mark: String = trim.get("badge", "GT")
			_text(mark, Vector3(0.0, 0.0, -0.0055), 0.016 if mark.length() < 4 else 0.012, &"gauge_ivory", 0.8, 0.2)
			for k in 6:
				var a := TAU * k / 6.0 + 0.5
				_bolt(Vector3(cos(a) * 0.0405, sin(a) * 0.0405, -0.018), Vector3.BACK, 0.0036)
		HATCH:
			_col(&"black", 0.7)
			b.ring(Vector3.ZERO, r, t, 36, 8)
			# Finger grips behind the rim.
			for k in 20:
				var a := TAU * k / 20.0
				_col(&"black", 0.45)
				b.ball(Vector3(cos(a) * (r - 0.004), sin(a) * (r - 0.004), -t * 0.62), 0.009, 6, 3)
			for a: float in [-0.22, PI + 0.22]:
				_spoke(a, r - t * 0.7, 0.07, 0.048, -0.02, &"black", 0.75)
			_col(&"dash_grey", 0.3)
			_box(Vector3(0.14, 0.085, 0.036), Vector3(0.0, -0.014, -0.028), 0.016)
			_col(&"black", 0.8)
			_box(Vector3(0.105, 0.056, 0.012), Vector3(0.0, -0.014, -0.008), 0.005)
			_text(trim.get("badge", "SPORT"), Vector3(0.0, -0.014, -0.0015), 0.013, &"text", 0.6, 0.2)
			_col(accent_row(), 0.6)
			_box(Vector3(0.105, 0.005, 0.004), Vector3(0.0, -0.048, -0.0085), 0.001)
		RACE:
			# Suede rim with its top marker.
			_col(&"fabric", 0.12)
			b.ring(Vector3.ZERO, r, t, 40, 8, deg_to_rad(96.0), deg_to_rad(444.0))
			_col(&"switch_amber", 0.9)
			b.ring(Vector3.ZERO, r, t * 1.04, 3, 8, deg_to_rad(84.0), deg_to_rad(96.0))
			_stitches(Vector3(-0.001, r - t * 1.05, 0.0), Vector3(-0.001, r + t * 1.05, 0.0), Vector3.BACK, 0.006)
			for k in 30:
				var a := TAU * k / 30.0
				var d := Vector3(cos(a), sin(a), 0.0)
				_col(&"switch_red", 0.7)
				var n := Vector3(-d.y, d.x, 0.0) * 0.004
				var p := d * (r - t * 0.72) + Vector3(0.0, 0.0, t * 0.75)
				b.quad(p - n - d * 0.001, p - n + d * 0.001, p + n + d * 0.001, p + n - d * 0.001)
			# Deep dish: the spokes run back to the boss.
			for a: float in [-0.09, PI + 0.09, PI * 1.5]:
				_spoke(a, r - t * 0.7, 0.036, 0.024, -0.075, &"carbon", 0.8)
				var d := Vector3(cos(a), sin(a), 0.0)
				_bolt(d * 0.105 + Vector3(0.0, 0.0, -0.033), Vector3.BACK, 0.005)
			_col(&"alu", 0.45)
			b.rod(Vector3(0.0, 0.0, -0.11), Vector3(0.0, 0.0, -0.075), 0.033, 0.033, 14)
			_col(&"carbon", 0.8)
			b.rod(Vector3(0.0, 0.0, -0.08), Vector3(0.0, 0.0, -0.062), 0.05, 0.047, 16)
			for k in 6:
				var a := TAU * k / 6.0
				_bolt(Vector3(cos(a) * 0.037, sin(a) * 0.037, -0.062), Vector3.BACK, 0.0048)
			_col(&"switch_red", 0.65)
			b.rod(Vector3(0.0, 0.0, -0.062), Vector3(0.0, 0.0, -0.052), 0.02, 0.017, 12)
			if trim.has("badge"):
				_text(trim.badge, Vector3(0.0, 0.0, -0.0515), 0.012, &"gauge_ivory", 0.8, 0.3)
	return _done()


## A flat spoke from the dished hub out to the rim.
func _spoke(angle: float, out: float, wide: float, narrow: float, depth: float, row: StringName, shade: float) -> void:
	var d := Vector3(cos(angle), sin(angle), 0.0)
	var n := Vector3(-d.y, d.x, 0.0)
	var a := d * 0.03 + Vector3(0.0, 0.0, depth + 0.004)
	var z := d * out + Vector3(0.0, 0.0, 0.003)
	_col(row, shade)
	_prism(PackedVector3Array([a - n * wide * 0.5, z - n * narrow * 0.5, z + n * narrow * 0.5, a + n * wide * 0.5]),
			Vector3(0.0, 0.0, -0.008))


## Along +Y from the pivot to the knob.
func lever_mesh() -> ArrayMesh:
	b = MeshBuilder.new()
	var h := layout.shifter_height
	var top := Vector3(0.0, h, 0.0)
	_col(&"chrome", 0.65)
	b.rod(Vector3(0.0, h * 0.25, 0.0), Vector3(0.0, h - 0.015, 0.0), 0.0075, 0.0065, 10)
	if spec.lever == CarSpec.Lever.SEQUENTIAL:
		_col(&"alu", 0.5)
		b.rod(Vector3(0.0, h - 0.13, 0.0), Vector3(0.0, h - 0.06, 0.0), 0.012, 0.012, 10)
		_col(&"black", 0.65)
		b.rod(top + Vector3(0.0, -0.065, 0.0), top + Vector3(0.0, 0.028, 0.0), 0.018, 0.022, 12)
		for k in 4:
			_col(&"black", 0.2)
			b.xf = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), top + Vector3(0.0, -0.045 + k * 0.018, 0.0))
			b.ring(Vector3.ZERO, 0.019 + k * 0.001, 0.0018, 12, 4)
		b.xf = Transform3D.IDENTITY
		_col(&"switch_red", 0.7)
		b.rod(top + Vector3(0.0, 0.028, 0.0), top + Vector3(0.0, 0.038, 0.0), 0.021, 0.016, 12)
	elif style == CLASSIC:
		_col(&"chrome", 0.8)
		b.rod(top + Vector3(0.0, -0.036, 0.0), top + Vector3(0.0, -0.02, 0.0), 0.011, 0.015, 12)
		_col(&"wood_rim", 0.6)
		b.ball(top, 0.026, 12, 8)
		_col(&"chrome", 0.75)
		b.rod(top + Vector3(0.0, 0.0245, 0.0), top + Vector3(0.0, 0.0275, 0.0), 0.011, 0.01, 12)
		_knob_pattern(top + Vector3(0.0, 0.0279, 0.0), 0.0075)
	else:
		_col(&"black", 0.65)
		b.rod(top + Vector3(0.0, -0.045, 0.0), top + Vector3(0.0, 0.012, 0.0), 0.016, 0.026, 8)
		b.rod(top + Vector3(0.0, 0.012, 0.0), top + Vector3(0.0, 0.027, 0.0), 0.026, 0.019, 8)
		_col(&"gauge_ivory", 0.7)
		b.rod(top + Vector3(0.0, 0.027, 0.0), top + Vector3(0.0, 0.0285, 0.0), 0.017, 0.017, 8)
		_knob_pattern(top + Vector3(0.0, 0.029, 0.0), 0.0125)
	return _done()


## The shift pattern drawn on top of a knob.
func _knob_pattern(at: Vector3, size: float) -> void:
	b.xf = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at)
	_col(&"ink", 0.3)
	_flat(Vector3.ZERO, size * 1.5, size * 0.11)
	for k in 3:
		_flat(Vector3((k - 1) * size * 0.69, 0.0, 0.0001), size * 0.11, size * 1.1)
	b.xf = Transform3D.IDENTITY


## Along +Y from the pivot to the grip.
func brake_mesh() -> ArrayMesh:
	b = MeshBuilder.new()
	var length := layout.brake_length
	var grip := length * 0.9
	_col(&"alu", 0.55)
	_box(Vector3(0.028, grip - 0.085, 0.012), Vector3(0.0, (grip - 0.085) * 0.5, 0.0), 0.004)
	for k in 4:
		_col(&"black", 0.15)
		var y := 0.08 + k * 0.042
		b.rod(Vector3(0.0, y, -0.0065), Vector3(0.0, y, 0.0065), 0.008 - k * 0.0007, 0.008 - k * 0.0007, 8)
	_col(&"chrome", 0.6)
	b.rod(Vector3(0.0, grip - 0.09, 0.0), Vector3(0.0, grip - 0.055, 0.0), 0.012, 0.012, 10)
	_col(&"switch_red", 0.55)
	b.rod(Vector3(0.0, grip - 0.058, 0.0), Vector3(0.0, grip + 0.055, 0.0), 0.0175, 0.0175, 12)
	_col(&"switch_red", 0.2)
	for k in 5:
		b.xf = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, grip - 0.044 + k * 0.022, 0.0))
		b.ring(Vector3.ZERO, 0.0175, 0.0018, 12, 4)
	b.xf = Transform3D.IDENTITY
	_col(&"alu", 0.8)
	b.rod(Vector3(0.0, grip + 0.055, 0.0), Vector3(0.0, grip + 0.07, 0.0), 0.02, 0.013, 12)
	return _done()


func pedal_pivot(k: int) -> Vector3:
	var x: float = [0.105, -0.015, -0.135][k]
	return Vector3(eye.x + x, floor_y + 0.31, base_z + 0.12)


## 0 throttle, 1 brake, 2 clutch. Hangs from its pivot.
func pedal_mesh(k: int) -> ArrayMesh:
	b = MeshBuilder.new()
	var pad := Vector3(0.0, -0.21, 0.075)
	_col(&"alu", 0.35, 0.5)
	b.pipe(PackedVector3Array([Vector3.ZERO, Vector3(0.0, -0.1, 0.01), pad + Vector3(0.0, 0.02, -0.012)]), 0.008, 6)
	var size := Vector3(0.046, 0.13, 0.012) if k == 0 else Vector3(0.066, 0.07, 0.012)
	var tilt := Basis(Vector3.RIGHT, -0.5)
	_col(&"alu", 0.7, 0.65)
	_box(size, pad, 0.004, tilt)
	for i in (6 if k == 0 else 3):
		_col(&"black", 0.4, 0.65)
		var y := -size.y * 0.5 + size.y * (i + 0.5) / (6.0 if k == 0 else 3.0)
		_box(Vector3(size.x * 0.8, 0.007, 0.004), pad + tilt * Vector3(0.0, y, 0.0075), 0.0, tilt)
	return _done()


## Points along +X, pivot at the origin.
func needle_mesh(radius: float) -> ArrayMesh:
	b = MeshBuilder.new()
	var w := maxf(radius * 0.035, 0.0012)
	var z := Vector3(0.0, 0.0, 0.0006)
	_col(&"needle", 0.8, 1.0, 0.8)
	b.quad(z + Vector3(0.0, -w, 0.0), z + Vector3(radius * 0.88, -w * 0.25, 0.0),
			z + Vector3(radius * 0.88, w * 0.25, 0.0), z + Vector3(0.0, w, 0.0))
	_col(&"black", 0.3)
	b.quad(z + Vector3(-radius * 0.24, -w * 1.2, 0.0), z + Vector3(0.0, -w, 0.0),
			z + Vector3(0.0, w, 0.0), z + Vector3(-radius * 0.24, w * 1.2, 0.0))
	b.rod(Vector3.ZERO, Vector3(0.0, 0.0, 0.0028), radius * 0.1, radius * 0.08, 10, false, true)
	_col(&"chrome", 0.7)
	b.disc(Vector3(0.0, 0.0, 0.003), radius * 0.04, 8)
	return _done()


func lamp_mesh(size: float, colour: StringName) -> ArrayMesh:
	b = MeshBuilder.new()
	_col(colour, 0.85, 1.0, 1.0)
	b.disc(Vector3.ZERO, size, 12)
	_col(colour, 1.0, 1.0, 1.0)
	b.disc(Vector3(-size * 0.2, size * 0.2, 0.0003), size * 0.35, 8)
	return _done()


func _done() -> ArrayMesh:
	b.xf = Transform3D.IDENTITY
	return b.commit()
