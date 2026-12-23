class_name CarShapes
## Builds the meshes of the car designs: a lofted lower body, a greenhouse and small parts.
## Everything solid is one-sided towards the outside, so the player's car is invisible from its own cabin
## except for what really is outside the windows.

const NUMBERS: Array[int] = [7, 4, 12, 23, 31, 58]

## What sets the designs apart outside their measures. roof_accent: a roof in the second colour. c_width: of the rear
## pillar. low_accent, mid_accent: the two belts of the side. stripe10, half_accent: stripes on bonnet and tail.
## wing: the tall or the low one. A design without an entry is the coupe.
const STYLES := {
	&"coupe": {mid_accent = true, mid_behind_nose = true, stripe10 = true, roof_stripes = true, mirror_accent = true,
			roof_scoop = true, c_width = 0.2},
	&"hatch": {roof_accent = true, low_accent = true, mid_accent = true, black_flares = true, c_width = 0.11},
	&"turbo": {low_accent = true, half_accent = true, square_flares = true, big_flaps = true, wing = &"tall",
			vents = true, roof_scoop = true, c_width = 0.14},
	&"wedge": {low_accent = true, mirror_accent = true, c_width = 0.22},
	&"lionne": {mid_accent = true, square_flares = true, big_flaps = true, roof_scoop = true, c_width = 0.26},
	&"pleiad": {wing = &"low", roof_scoop = true, c_width = 0.16},
	&"vierwerk": {low_accent = true, mid_accent = true, stripe10 = true, roof_stripes = true,
			square_flares = true, big_flaps = true, wing = &"tall", roof_scoop = true, c_width = 0.24},
}
const PLAIN := {roof_accent = false, low_accent = false, mid_accent = false, mid_behind_nose = false, stripe10 = false,
		half_accent = false, roof_stripes = false, mirror_accent = false, black_flares = false, square_flares = false,
		big_flaps = false, wing = &"", vents = false, roof_scoop = false, c_width = 0.2}


## Sizes of one design, all taken from the spec so new cars fit without new numbers here.
static func design(spec: CarSpec) -> Dictionary:
	var kind := spec.id if STYLES.has(spec.id) else &"coupe"
	var half := spec.body_size * 0.5
	var eye := spec.eye
	var d := {
		kind = kind, W = half.x, H = spec.body_size.y, L = half.z, a = spec.wheelbase * 0.5,
		R = spec.wheel_radius, Ra = spec.wheel_radius + 0.065, floor = 0.2,
		well_front = spec.track_front * 0.5 - spec.wheel_width * 0.5 - 0.17,
		well_rear = spec.track_rear * 0.5 - spec.wheel_width * 0.5 - 0.05,
	}
	d.merge(PLAIN)
	d.merge(STYLES[kind], true)
	match kind:
		&"wedge":
			d.merge({inset = 0.06, flare = 0.07, band = 0.07, sill = 0.78, roof = d.H - 0.065, gw = d.W - 0.17,
					tw = d.W - 0.29, sb = eye.z - 0.92, st = eye.z - 0.28, pz = eye.z + 0.34,
					rt = eye.z + 0.42, rb = eye.z + 0.62, nose = 0.50, waist = 0.62, stripe = Vector2(0.36, 0.44)})
		&"lionne":
			d.merge({inset = 0.08, flare = 0.085, band = 0.08, sill = 0.85, roof = d.H - 0.072, gw = d.W - 0.13,
					tw = d.W - 0.22, sb = eye.z - 0.88, st = eye.z - 0.36, pz = eye.z + 0.36,
					rt = d.L - 0.44, rb = d.L - 0.2, nose = 0.62, waist = 0.70, stripe = Vector2(0.42, 0.50)})
		&"pleiad":
			d.merge({inset = 0.06, flare = 0.06, band = 0.06, sill = 0.87, roof = d.H - 0.075, gw = d.W - 0.14,
					tw = d.W - 0.25, sb = eye.z - 0.92, st = eye.z - 0.36, pz = eye.z + 0.36,
					rt = eye.z + 0.62, rb = eye.z + 1.04, nose = 0.62, waist = 0.72, stripe = Vector2(0.40, 0.48)})
		&"vierwerk":
			d.merge({inset = 0.09, flare = 0.095, band = 0.095, sill = 0.87, roof = d.H - 0.07, gw = d.W - 0.16,
					tw = d.W - 0.25, sb = eye.z - 0.90, st = eye.z - 0.46, pz = eye.z + 0.32,
					rt = eye.z + 0.56, rb = eye.z + 0.84, nose = 0.68, waist = 0.74, stripe = Vector2(0.50, 0.60)})
		&"hatch":
			d.merge({inset = 0.035, flare = 0.028, band = 0.05, sill = 0.85, roof = d.H - 0.07, gw = d.W - 0.095,
					tw = d.W - 0.165, sb = eye.z - 0.86, st = eye.z - 0.38, pz = eye.z + 0.40,
					rt = d.L - 0.27, rb = d.L - 0.07, nose = 0.65, waist = 0.69, stripe = Vector2(0.39, 0.50)})
		&"turbo":
			d.merge({inset = 0.085, flare = 0.09, band = 0.085, sill = 0.86, roof = d.H - 0.075, gw = d.W - 0.14,
					tw = d.W - 0.24, sb = eye.z - 0.90, st = eye.z - 0.38, pz = eye.z + 0.36,
					rt = eye.z + 0.74, rb = eye.z + 1.18, nose = 0.66, waist = 0.72, stripe = Vector2(0.36, 0.47)})
		_:
			d.merge({inset = 0.03, flare = 0.03, band = 0.045, sill = 0.825, roof = d.H - 0.072, gw = d.W - 0.11,
					tw = d.W - 0.215, sb = eye.z - 0.92, st = eye.z - 0.36, pz = eye.z + 0.34,
					rt = eye.z + 0.55, rb = d.L - 0.44, nose = 0.58, waist = 0.68, stripe = Vector2(0.55, 0.625)})
	d.sill = minf(d.sill, eye.y - 0.24)
	d.roof = maxf(d.roof, eye.y + 0.09)
	d.H = maxf(d.H, d.roof + 0.05)
	d.sb = maxf(d.sb, -d.a + 0.25)
	d.rb = minf(d.rb, d.L - 0.07)
	d.rt = minf(d.rt, d.rb - 0.08)
	# Top edge of the lower body along the car: (z, y).
	var axle_top: float = maxf(d.R + d.Ra + 0.085, d.sill - 0.012)
	var keys: Array[Vector2] = [Vector2(-d.L, d.nose - 0.05), Vector2(-d.L + 0.1, d.nose + 0.035),
			Vector2(-d.a, axle_top), Vector2(d.sb, d.sill), Vector2(d.rb, d.sill)]
	match kind:
		&"hatch":
			keys.append_array([Vector2(d.L, d.sill - 0.09)])
		&"wedge":
			# A wedge: the engine deck stays high to a chopped tail.
			keys.append_array([Vector2(d.L - 0.12, d.sill + 0.025), Vector2(d.L, d.sill - 0.02)])
		&"lionne":
			keys.append_array([Vector2(d.L, d.sill - 0.07)])
		&"pleiad":
			keys.append_array([Vector2(d.L - 0.12, d.sill + 0.012), Vector2(d.L, d.sill - 0.08)])
		&"vierwerk":
			keys.append_array([Vector2(d.L - 0.1, d.sill + 0.02), Vector2(d.L, d.sill - 0.05)])
		&"turbo":
			keys.append_array([Vector2(d.L - 0.1, d.sill + 0.015), Vector2(d.L, d.sill - 0.07)])
		_:
			keys.append_array([Vector2(d.L - 0.09, d.sill + 0.02), Vector2(d.L, d.sill - 0.04)])
	d.keys = keys
	# The driver has to see the road from about 6 m ahead, so nothing in front may reach the sight line.
	d.sight_eye = Vector2(eye.z, eye.y)
	return d


static func cabin(spec: CarSpec) -> Dictionary:
	var d := design(spec)
	return {
		glass_half_width = d.gw, sill_y = d.sill, roof_y = d.roof, pillar_z = d.pz,
		screen_base_z = d.sb, screen_top_z = d.st, rear_top_z = d.rt, rear_base_z = d.rb,
		screen_half_width_base = d.gw, screen_half_width_top = d.tw, floor_y = 0.25, dash_z = d.sb + 0.2,
	}


static func top_y(d: Dictionary, z: float) -> float:
	var keys: Array[Vector2] = d.keys
	var y := keys[0].y
	for k in keys.size() - 1:
		if z >= keys[k].x:
			y = lerpf(keys[k].y, keys[k + 1].y, clampf((z - keys[k].x) / maxf(keys[k + 1].x - keys[k].x, 0.001), 0.0, 1.0))
	if z < d.sb:
		var eye: Vector2 = d.sight_eye
		y = minf(y, eye.y - (eye.x - z) * eye.y / 6.0 - 0.012)
	return y


## Half width of the body side at z, without arches.
static func side_x(d: Dictionary, z: float) -> float:
	var x: float = d.W - d.inset
	var nose := clampf((-z - d.a) / maxf(d.L - d.a, 0.1), 0.0, 1.0)
	var tail := clampf((z - d.a) / maxf(d.L - d.a, 0.1), 0.0, 1.0)
	return x * (1.0 - 0.085 * nose * nose - 0.05 * tail * tail)


## Height of the lower edge: the floor, lifted into an arch over each axle.
static func low_y(d: Dictionary, z: float) -> float:
	for axle: float in [-d.a, d.a]:
		var t := z - axle
		if absf(t) <= d.Ra + 0.0005:
			return maxf(d.floor, d.R + sqrt(maxf(d.Ra * d.Ra - t * t, 0.0)))
	return d.floor


static func _stations(d: Dictionary, lod: int) -> PackedFloat32Array:
	var zf: float = -d.L + 0.03
	var zb: float = d.L - 0.03
	var out: Array[float] = [zf, zb, -d.L + 0.1, d.sb, d.rb]
	for axle: float in [-d.a, d.a]:
		var steps := 6 if lod == 0 else 2
		for k in steps + 1:
			out.append(axle + d.Ra * cos(PI * k / steps))
		if lod == 0:
			out.append(axle - d.Ra - 0.012)
			out.append(axle + d.Ra + 0.012)
	if lod == 0:
		out.append_array([d.L - 0.1, d.sb - 0.07, d.pz, lerpf(d.sb, d.pz, 0.5), lerpf(d.pz, d.a - d.Ra, 0.5),
				lerpf(-d.a + d.Ra, d.sb, 0.5)])
	out.sort()
	var clean := PackedFloat32Array()
	for z in out:
		if z < zf - 0.001 or z > zb + 0.001:
			continue
		# The vertical legs of the arches need their two stations close together.
		if clean.is_empty() or z - clean[-1] > 0.007:
			clean.append(z)
	return clean


## Right half of one cross section, from the middle of the floor round to the middle of the top.
static func _section(d: Dictionary, z: float, lod: int, end := false) -> PackedVector3Array:
	var xs := side_x(d, z)
	var floor_y: float = d.floor
	var low := low_y(d, z)
	var top := top_y(d, z)
	if end:
		xs -= 0.045
		floor_y += 0.07
		low = floor_y
		top -= 0.01
	var well: float = minf(d.well_front if z < 0.0 else d.well_rear, xs - 0.1)
	var y1 := maxf(low + 0.045, 0.34 + 0.035 * sin(z * 23.0) + 0.02 * sin(z * 57.0))
	var waist := maxf(minf(d.waist, top - 0.075), low + 0.02)
	y1 = minf(y1, waist)
	var deck := minf(d.gw, xs - 0.07)
	var crown := 0.022
	if z < d.sb:
		var eye: Vector2 = d.sight_eye
		crown = clampf(eye.y - (eye.x - z) * eye.y / 6.0 - top - 0.004, 0.004, 0.028)
	var p := PackedVector3Array([
		Vector3(0.0, floor_y, z), Vector3(well, floor_y, z), Vector3(well, low, z), Vector3(xs - 0.035, low, z),
		Vector3(xs, y1, z),
	])
	if lod == 0:
		var lo := clampf(d.stripe.x, y1, waist)
		p.append(Vector3(xs, lo, z))
		p.append(Vector3(xs, clampf(d.stripe.y, lo, waist), z))
	p.append(Vector3(xs, waist, z))
	p.append(Vector3(xs - 0.032, maxf(top - 0.028, waist), z))
	p.append(Vector3(deck, maxf(top, waist + 0.02), z))
	if lod == 0:
		p.append(Vector3(minf(0.29, deck - 0.05), top + crown * 0.75, z))
		p.append(Vector3(0.11, top + crown * 0.96, z))
	p.append(Vector3(0.0, top + crown, z))
	return p


## Palette row, shade at the lower edge, shade at the upper edge and occlusion for one strip of the loft.
static func _skin(d: Dictionary, lod: int, j: int, z: float, livery: int, side: float) -> Array:
	var paint := StringName("paint_%d" % livery)
	var accent := StringName("accent_%d" % livery)
	if j == 0:
		return [&"black", 0.2, 0.2, 0.4]
	if j == 1:
		return [&"black", 0.1, 0.1, 0.3]
	if j == 2:
		return [&"black", 0.3, 0.3, 0.35]
	var between: bool = absf(z) < d.a - d.Ra or z > d.a + d.Ra
	var arch: bool = absf(absf(z) - d.a) < d.Ra + 0.02
	if j == 3:
		return [&"mud", 0.25, 0.75, 0.85] if between else [paint, 0.2, 0.45, 0.8]
	var name := j
	if lod == 1:
		name = [6, 7, 8, 12][mini(j - 4, 3)] if j >= 4 else j
	var row := paint
	var from := 0.6
	var to := 0.6
	var ao := 1.0
	match name:
		4:
			from = 0.3
			to = 0.5
			ao = 0.9
			if d.low_accent and not arch:
				row = accent
		5:
			from = 0.45
			to = 0.65
			if d.mid_accent and not arch and not (d.mid_behind_nose and z < -d.a):
				row = accent
		6:
			from = 0.55
			to = 0.7
		7:
			from = 0.65
			to = 0.95
		8:
			from = 0.95
			to = 0.8
			if z > d.sb and z < d.rb:
				row = &"black"
				from = 0.5
				to = 0.3
		9, 10, 11:
			from = 0.62
			to = 0.62
			if lod == 0 and name == 10 and d.stripe10:
				row = accent
			if lod == 0 and name >= 10 and d.half_accent and side > 0.0 and z < d.sb:
				row = accent
		12:
			from = 0.62
			to = 0.62
	if z < d.sb and z > d.sb - 0.07 and name >= 9:
		return [&"black", 0.35, 0.35, 0.9]
	return [row, from, to, ao]


static func _shell(b: MeshBuilder, d: Dictionary, lod: int, livery: int) -> void:
	var zs := _stations(d, lod)
	var sections: Array[PackedVector3Array] = []
	for k in zs.size():
		sections.append(_section(d, zs[k], lod))
	sections.insert(0, _section(d, -d.L + 0.03, lod, true))
	sections.append(_section(d, d.L - 0.03, lod, true))
	# Pull the second and last but one in a little, which bevels nose and tail.
	for k in sections[1].size():
		sections[1][k].z += 0.035
		sections[-2][k].z -= 0.035
	var count := sections[0].size()
	for k in sections.size() - 1:
		var p := sections[k]
		var q := sections[k + 1]
		var z := (p[0].z + q[0].z) * 0.5
		for j in count - 1:
			# The top is open where the cabin sits.
			if j >= count - (4 if lod == 0 else 2) and z > d.sb and z < d.rb:
				continue
			for side: float in [1.0, -1.0]:
				var m := Vector3(side, 1.0, 1.0)
				var skin := _skin(d, lod, j, z, livery, side)
				b.ao = skin[3]
				if side > 0.0:
					b.quad_gradient(q[j] * m, p[j] * m, p[j + 1] * m, q[j + 1] * m, skin[0], skin[1], skin[2])
				else:
					b.quad_gradient(p[j] * m, q[j] * m, q[j + 1] * m, p[j + 1] * m, skin[0], skin[1], skin[2])
	# Flat nose and tail.
	var mirror := Vector3(-1.0, 1.0, 1.0)
	var paint := StringName("paint_%d" % livery)
	b.ao = 1.0
	for end in [0, 1]:
		var p := sections[0] if end == 0 else sections[-1]
		for j in count - 1:
			if j == 1:
				continue
			b.ao = 0.7 if j < 4 else 1.0
			var shade := 0.35 if j < 4 else 0.7
			if end == 0:
				b.quad_gradient(p[j], p[j] * mirror, p[j + 1] * mirror, p[j + 1], paint, shade - 0.1, shade)
			else:
				b.quad_gradient(p[j] * mirror, p[j], p[j + 1], p[j + 1] * mirror, paint, shade - 0.1, shade)
	b.ao = 1.0


## A convex outline extruded backwards: front and rim only, never a back face.
static func _extrude(b: MeshBuilder, outline: PackedVector3Array, depth: Vector3) -> void:
	b.polygon(outline)
	for i in outline.size():
		var p := outline[i]
		var q := outline[(i + 1) % outline.size()]
		b.quad(p + depth, q + depth, q, p)


## Plate with cut corners, facing +Z of the current placement, its front at z = 0.
static func _plate(b: MeshBuilder, at: Vector3, width: float, height: float, depth := 0.02, cut := 0.0) -> void:
	var x := width * 0.5
	var y := height * 0.5
	var pts := PackedVector3Array()
	if cut <= 0.0:
		pts = [at + Vector3(-x, -y, 0), at + Vector3(x, -y, 0), at + Vector3(x, y, 0), at + Vector3(-x, y, 0)]
	else:
		pts = [at + Vector3(-x + cut, -y, 0), at + Vector3(x - cut, -y, 0), at + Vector3(x, -y + cut, 0),
				at + Vector3(x, y - cut, 0), at + Vector3(x - cut, y, 0), at + Vector3(-x + cut, y, 0),
				at + Vector3(-x, y - cut, 0), at + Vector3(-x, -y + cut, 0)]
	if depth <= 0.0:
		b.polygon(pts)
	else:
		_extrude(b, pts, Vector3(0, 0, -depth))


static func _round(b: MeshBuilder, at: Vector3, radius: float, depth: float, sides := 10) -> void:
	var pts := PackedVector3Array()
	for s in sides:
		var a := TAU * s / sides
		pts.append(at + Vector3(cos(a), sin(a), 0.0) * radius)
	if depth <= 0.0:
		b.polygon(pts)
	else:
		_extrude(b, pts, Vector3(0, 0, -depth))


## Placement that looks forwards (-Z), backwards, right, left or up.
static func _face_front(b: MeshBuilder, z: float) -> void:
	b.place(Vector3(0, 0, z), Basis(Vector3.UP, PI))


static func _face_back(b: MeshBuilder, z: float) -> void:
	b.place(Vector3(0, 0, z))


static func _face_side(b: MeshBuilder, side: float, x: float) -> void:
	b.place(Vector3(side * x, 0, 0), Basis(Vector3.UP, side * PI * 0.5))


## A point on the right side window plane.
static func _glass_point(d: Dictionary, y: float, z: float, side: float) -> Vector3:
	return Vector3(side * lerpf(d.gw, d.tw, (y - d.sill) / (d.roof - d.sill)), y, z)


static func _quad_side(b: MeshBuilder, side: float, lo_front: Vector3, lo_back: Vector3, hi_back: Vector3,
		hi_front: Vector3, row: StringName, lo: float, hi: float) -> void:
	if side > 0.0:
		b.quad_gradient(lo_back, lo_front, hi_front, hi_back, row, lo, hi)
	else:
		b.quad_gradient(lo_front, lo_back, hi_back, hi_front, row, lo, hi)


static func _greenhouse(b: MeshBuilder, d: Dictionary, lod: int, livery: int, is_player: bool) -> void:
	var paint := StringName("paint_%d" % livery)
	var accent := StringName("accent_%d" % livery)
	var roof_row := accent if d.roof_accent else paint
	var h: float = d.roof - d.sill
	# Side windows: rows of seal, glass, rail; columns of A pillar, glass, B pillar, glass, C pillar.
	var ys: Array[float] = [d.sill, d.sill + 0.022, d.roof - 0.035, d.roof]
	var c_width: float = d.c_width
	for side: float in [-1.0, 1.0]:
		var cols := []
		for y in ys:
			var t: float = (y - d.sill) / h
			var front := lerpf(d.sb, d.st, t)
			var back := lerpf(d.rb, d.rt, t)
			var rear_glass := maxf(back - c_width, d.pz + 0.05)
			cols.append([front, front + 0.065, d.pz - 0.04, d.pz + 0.045, rear_glass, back])
		for row in 3:
			for col in 5:
				var glass := row == 1 and (col == 1 or col == 3)
				if glass and is_player:
					continue
				var name := paint
				var lo := 0.6
				var hi := 0.8
				if glass:
					name = &"glass"
					lo = 0.12
					hi = 0.62 if col == 1 else 0.5
				elif row == 0 or (row == 1 and col == 2 and lod == 0):
					name = &"black"
					lo = 0.4
					hi = 0.4
				_quad_side(b, side,
						_glass_point(d, ys[row], cols[row][col], side), _glass_point(d, ys[row], cols[row][col + 1], side),
						_glass_point(d, ys[row + 1], cols[row + 1][col + 1], side),
						_glass_point(d, ys[row + 1], cols[row + 1][col], side), name, lo, hi)
	# Windscreen and rear window: a painted frame round one pane with a slanted reflection.
	for end in 2:
		var a := Vector3(d.gw, d.sill, d.sb) if end == 0 else Vector3(-d.gw, d.sill, d.rb)
		var bb := Vector3(-a.x, a.y, a.z)
		var c := Vector3(-d.tw if end == 0 else d.tw, d.roof, d.st if end == 0 else d.rt)
		var dd := Vector3(-c.x, c.y, c.z)
		var at := func(u: float, v: float) -> Vector3: return a.lerp(bb, u).lerp(dd.lerp(c, u), v)
		var us: Array[float] = [0.0, 0.05, 0.95, 1.0]
		var vs: Array[float] = [0.0, 0.06, 0.9, 1.0]
		for row in 3:
			for col in 3:
				if row == 1 and col == 1:
					continue
				var name := &"black" if row == 0 else paint
				var shade := 0.35 if row == 0 else 0.7
				b.quad_gradient(at.call(us[col], vs[row]), at.call(us[col + 1], vs[row]),
						at.call(us[col + 1], vs[row + 1]), at.call(us[col], vs[row + 1]), name, shade, shade)
		if is_player:
			continue
		var lower := [0.05, 0.46, 0.6, 0.95]
		var upper := [0.05, 0.64, 0.78, 0.95]
		for band in 3:
			var lift := 0.22 if band == 1 else 0.0
			b.quad_gradient(at.call(lower[band], 0.06), at.call(lower[band + 1], 0.06),
					at.call(upper[band + 1], 0.9), at.call(upper[band], 0.9), &"glass", 0.15 + lift, 0.7 + lift)
	# Roof: a low cap with cut edges and no underside.
	var xs: Array[float] = [1.0, 0.11, -0.11, -1.0]
	var rings: Array[PackedVector3Array] = []
	for level in 3:
		var y: float = [d.roof, d.H - 0.028, d.H - 0.012][level]
		var half: float = d.tw - [0.0, 0.028, 0.1][level]
		var zf: float = d.st + [0.0, 0.035, 0.13][level]
		var zr: float = d.rt - [0.0, 0.035, 0.12][level]
		rings.append(PackedVector3Array([Vector3(half, y, zf), Vector3(half, y, zr), Vector3(-half, y, zr), Vector3(-half, y, zf)]))
	for level in 2:
		var p := rings[level]
		var q := rings[level + 1]
		for k in 4:
			var m := (k + 1) % 4
			b.paint(roof_row, 0.78 if level == 1 else 0.68)
			b.quad(p[m], p[k], q[k], q[m])
	var top := rings[2]
	var w := top[0].x
	xs[0] = w
	xs[3] = -w
	for k in 3:
		var row := roof_row
		if d.roof_stripes and k != 1 and lod == 0:
			# Carries the twin stripes over the roof.
			row = paint
		var y0 := top[0].y + (0.012 if k > 0 else 0.0)
		var y1 := top[0].y + (0.012 if k < 2 else 0.0)
		b.paint(row, 0.66)
		b.quad(Vector3(xs[k], y0, top[0].z), Vector3(xs[k + 1], y1, top[0].z),
				Vector3(xs[k + 1], y1, top[1].z), Vector3(xs[k], y0, top[1].z))
	if d.roof_stripes and lod == 0:
		b.paint(accent, 0.75)
		for side: float in [-1.0, 1.0]:
			var y: float = d.H - 0.009
			var p0 := Vector3(side * 0.11, y + 0.003, top[0].z)
			var p1 := Vector3(side * 0.27, y, top[0].z)
			var p2 := Vector3(side * 0.27, y, top[1].z)
			var p3 := Vector3(side * 0.11, y + 0.003, top[1].z)
			if side > 0.0:
				b.quad(p1, p0, p3, p2)
			else:
				b.quad(p0, p1, p2, p3)
	# Tip the roof's front and rear edges, so the flat top does not end in a gap.
	for end in 2:
		var z: float = top[0].z if end == 0 else top[1].z
		var y: float = top[0].y
		b.paint(roof_row, 0.66)
		var l := Vector3(-w, y, z)
		var r := Vector3(w, y, z)
		var mr := Vector3(xs[1], y + 0.012, z)
		var ml := Vector3(xs[2], y + 0.012, z)
		if end == 0:
			b.quad(r, l, ml, mr)
		else:
			b.quad(l, r, mr, ml)


static func _arch_flares(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var row := StringName("paint_%d" % livery) if not d.black_flares else &"black"
	for axle: float in [-d.a, d.a]:
		for side: float in [-1.0, 1.0]:
			var inner := PackedVector2Array()
			var outer := PackedVector2Array()
			var ro: float = d.Ra + d.band
			inner.append(Vector2(axle + d.Ra, d.floor + 0.02))
			outer.append(Vector2(axle + ro, d.floor + 0.02))
			for k in 7:
				var a := PI * k / 6.0
				# Boxy arches: square the circle off for the wide car.
				var square := 1.0
				if d.square_flares and k % 6 != 0:
					square = 1.04
				inner.append(Vector2(axle + cos(a) * d.Ra, d.R + sin(a) * d.Ra))
				outer.append(Vector2(axle + cos(a) * ro * square, d.R + sin(a) * ro))
			inner.append(Vector2(axle - d.Ra, d.floor + 0.02))
			outer.append(Vector2(axle - ro, d.floor + 0.02))
			var wide: float = minf(d.W + 0.008, d.W - d.inset + d.flare)
			for k in inner.size() - 1:
				var at := func(p: Vector2, x: float) -> Vector3: return Vector3(side * x, p.y, p.x)
				var deep0 := side_x(d, outer[k].x) - 0.04
				var deep1 := side_x(d, outer[k + 1].x) - 0.04
				var i0: Vector3 = at.call(inner[k], wide)
				var i1: Vector3 = at.call(inner[k + 1], wide)
				var o0: Vector3 = at.call(outer[k], wide - 0.012)
				var o1: Vector3 = at.call(outer[k + 1], wide - 0.012)
				var e0: Vector3 = at.call(outer[k], deep0)
				var e1: Vector3 = at.call(outer[k + 1], deep1)
				var u0: Vector3 = at.call(inner[k], deep0)
				var u1: Vector3 = at.call(inner[k + 1], deep1)
				var faces := [[i0, o0, o1, i1, 0.72, 1.0], [o0, e0, e1, o1, 0.95, 1.0], [u0, i0, i1, u1, 0.3, 0.45]]
				for f: Array in faces:
					b.ao = f[5]
					b.paint(row, f[4])
					if side > 0.0:
						b.quad(f[0], f[1], f[2], f[3])
					else:
						b.quad(f[1], f[0], f[3], f[2])
	b.ao = 1.0


## Flat strip lying on the body side.
static func _side_strip(b: MeshBuilder, d: Dictionary, side: float, z: float, y: float, width: float, height: float, out := 0.004) -> void:
	_face_side(b, side, side_x(d, z) + out)
	_plate(b, Vector3(-side * z, y, 0), width, height, 0.0)


static func _doors(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var front: float = maxf(d.sb + 0.04, -d.a + d.Ra + d.band + 0.02)
	var back: float = minf(d.pz + 0.04, d.a - d.Ra - d.band - 0.02)
	var waist: float = d.waist
	for side: float in [-1.0, 1.0]:
		b.ao = 0.8
		b.paint(&"black", 0.3)
		for z: float in [front, back]:
			_side_strip(b, d, side, z, (waist + 0.33) * 0.5, 0.012, waist - 0.33)
		_side_strip(b, d, side, (front + back) * 0.5, 0.335, back - front, 0.012)
		b.ao = 1.0
		b.paint(&"chrome", 0.55)
		_face_side(b, side, side_x(d, back) + 0.016)
		_plate(b, Vector3(-side * (back - 0.1), waist - 0.035, 0), 0.11, 0.026, 0.016)
		# Number panel.
		var zc := lerpf(front, back, 0.45)
		var height: float = minf(0.27, waist - 0.39)
		var y := waist - 0.035 - height * 0.5
		_face_side(b, side, side_x(d, zc) + 0.008)
		b.paint(&"black" if livery == 3 else &"gauge_ivory", 0.5 if livery == 3 else 0.9)
		_plate(b, Vector3(-side * zc, y, 0), height * 1.55, height, 0.0, 0.035)
		_face_side(b, side, side_x(d, zc) + 0.012)
		b.paint(&"text" if livery == 3 else &"ink", 0.9 if livery == 3 else 0.3)
		b.text(str(NUMBERS[livery]), Vector3(-side * zc, y, 0), height * 0.68)
	b.place(Vector3.ZERO)


static func _mirrors(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	b.place(Vector3.ZERO)
	var z: float = d.sb + 0.14
	for side: float in [-1.0, 1.0]:
		var x: float = d.gw + 0.11
		b.paint(&"black", 0.55)
		b.rod(Vector3(side * (d.gw + 0.01), d.sill - 0.01, z), Vector3(side * x, d.sill + 0.045, z), 0.013, 0.013, 4, false, false)
		b.paint(StringName("accent_%d" % livery if d.mirror_accent else "paint_%d" % livery), 0.65)
		b.box(Vector3(0.145, 0.085, 0.075), Vector3(side * x, d.sill + 0.075, z), 0.022)
		# The glass looks back at the driver.
		b.paint(&"glass", 0.85)
		b.glow = 0.2
		_plate(b, Vector3(side * x, d.sill + 0.075, z + 0.039), 0.115, 0.06, 0.0, 0.016)
		b.glow = 0.0


static func _wipers(b: MeshBuilder, d: Dictionary) -> void:
	b.place(Vector3.ZERO)
	var up := Vector3(0.0, d.roof - d.sill, d.st - d.sb).normalized()
	var out := Vector3(0.0, -up.z, up.y)
	var base := Vector3(0.0, d.sill, d.sb) + out * 0.012 + up * 0.012
	b.paint(&"black", 0.4)
	for x: float in [-0.42, 0.08]:
		var pivot := base + Vector3(x, 0, 0)
		var tip := pivot + Vector3(0.3, 0, 0) + up * 0.045
		b.rod(pivot, tip, 0.007, 0.006, 3, true, true)
		b.rod(pivot.lerp(tip, 0.3) + up * 0.008, tip + Vector3(0.1, 0, 0) + up * 0.01, 0.009, 0.009, 3, true, true)


static func _mudflaps(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	b.place(Vector3.ZERO)
	var big: bool = d.big_flaps
	for axle: float in [-d.a, d.a]:
		for side: float in [-1.0, 1.0]:
			var z: float = axle + d.Ra + (0.045 if big else 0.035)
			var x: float = d.W - (0.15 if big else 0.14)
			b.paint(&"black", 0.55)
			b.box(Vector3(0.23, 0.22 if big else 0.18, 0.018), Vector3(side * x, 0.21 if big else 0.22, z))
			if axle > 0.0:
				b.paint(StringName("accent_%d" % livery), 0.6)
				_plate(b, Vector3(side * x, 0.17, z + 0.012), 0.19, 0.045, 0.0)


static func _common_tail(b: MeshBuilder, d: Dictionary) -> void:
	_face_back(b, d.L)
	b.paint(&"chrome", 0.5)
	b.rod(Vector3(-d.W * 0.5, d.floor + 0.04, -0.14), Vector3(-d.W * 0.5, d.floor + 0.04, 0.005), 0.034, 0.038, 7, false, true)
	b.paint(&"black", 0.1)
	_round(b, Vector3(-d.W * 0.5, d.floor + 0.04, 0.008), 0.026, 0.0, 7)
	b.paint(&"switch_red", 0.7)
	b.ring(Vector3(d.W * 0.34, d.floor + 0.08, -0.012), 0.035, 0.009, 7, 3)


static func _lamp(b: MeshBuilder, row: StringName, shade: float, glow: float) -> void:
	b.paint(row, shade)
	b.glow = glow


static func _nose_coupe(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = side_x(d, zf) - 0.045
	_face_front(b, zf - 0.012)
	b.ao = 0.75
	b.paint(&"black", 0.25)
	_plate(b, Vector3(0, 0.445, 0), w * 2.0 - 0.06, 0.155, 0.014, 0.04)
	b.ao = 1.0
	b.paint(&"chrome", 0.4)
	for y: float in [0.415, 0.475]:
		_face_front(b, zf - 0.016)
		_plate(b, Vector3(0, y, 0), 0.54, 0.014, 0.0)
	for side: float in [-1.0, 1.0]:
		var x := side * (w - 0.185)
		_face_front(b, zf - 0.028)
		b.paint(&"chrome", 0.7)
		_round(b, Vector3(x, 0.45, 0), 0.094, 0.03, 12)
		_face_front(b, zf - 0.032)
		_lamp(b, &"lamp", 0.55, 0.45)
		_round(b, Vector3(x, 0.45, 0), 0.072, 0.0, 12)
		_face_front(b, zf - 0.035)
		_lamp(b, &"lamp", 1.0, 0.8)
		_round(b, Vector3(x - 0.012, 0.462, 0), 0.032, 0.0, 8)
		_face_front(b, zf - 0.03)
		_lamp(b, &"lamp_amber", 0.7, 0.35)
		_plate(b, Vector3(side * (w - 0.045), 0.45, 0), 0.055, 0.07, 0.018, 0.014)
		b.glow = 0.0
	# Slim chrome bumper.
	b.place(Vector3.ZERO)
	b.paint(&"chrome", 0.75)
	b.box(Vector3(w * 2.0 + 0.09, 0.052, 0.07), Vector3(0, 0.325, -d.L + 0.02), 0.018)
	b.paint(&"black", 0.5)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(0.05, 0.085, 0.05), Vector3(side * 0.34, 0.33, -d.L + 0.0), 0.012)
	b.paint(StringName("accent_%d" % livery), 0.55)
	_face_front(b, zf - 0.008)
	_plate(b, Vector3(0, 0.255, 0), w * 1.7, 0.035, 0.0)
	# Tail: a dark panel with two pairs of round lamps.
	var zb: float = d.L - 0.03
	var wb: float = side_x(d, zb) - 0.045
	_face_back(b, zb + 0.008)
	b.paint(&"black", 0.3)
	_plate(b, Vector3(0, 0.62, 0), wb * 2.0 - 0.08, 0.17, 0.01, 0.035)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var x := side * (wb - 0.13 - k * 0.14)
			_face_back(b, zb + 0.022)
			_lamp(b, &"lamp_red", 0.6 if k == 0 else 0.35, 0.45)
			_round(b, Vector3(x, 0.62, 0), 0.058, 0.014, 10)
			_face_back(b, zb + 0.025)
			_lamp(b, &"lamp_amber" if k == 0 else &"lamp", 0.8, 0.4)
			_round(b, Vector3(x, 0.62, 0), 0.022, 0.0, 6)
			b.glow = 0.0
	b.place(Vector3.ZERO)
	b.paint(&"chrome", 0.7)
	b.box(Vector3(wb * 2.0 + 0.09, 0.052, 0.065), Vector3(0, 0.39, d.L - 0.015), 0.018)
	_face_back(b, zb + 0.014)
	b.paint(&"gauge_ivory", 0.8)
	_plate(b, Vector3(0, 0.485, 0), 0.34, 0.085, 0.008, 0.012)
	_face_back(b, zb + 0.018)
	b.paint(&"ink", 0.3)
	b.text("TARN", Vector3(0, 0.485, 0), 0.045)
	# Ducktail lip and filler cap.
	b.place(Vector3.ZERO)
	b.paint(StringName("accent_%d" % livery), 0.7)
	b.box(Vector3(wb * 1.85, 0.05, 0.11), Vector3(0, top_y(d, d.L - 0.11) + 0.022, d.L - 0.11), 0.014)
	_face_side(b, -1.0, side_x(d, d.a) - 0.022)
	b.paint(&"chrome", 0.6)
	_round(b, Vector3(d.a + 0.05, d.sill - 0.075, 0), 0.05, 0.02, 8)
	b.place(Vector3.ZERO)


static func _nose_hatch(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = side_x(d, zf) - 0.045
	_face_front(b, zf - 0.012)
	b.paint(&"black", 0.3)
	_plate(b, Vector3(0, 0.50, 0), w * 2.0 - 0.02, 0.165, 0.014, 0.02)
	b.paint(&"chrome", 0.45)
	_face_front(b, zf - 0.016)
	for y: float in [0.47, 0.51, 0.55]:
		_plate(b, Vector3(0, y, 0), 0.5, 0.012, 0.0)
	b.paint(StringName("accent_%d" % livery), 0.65)
	_face_front(b, zf - 0.02)
	_plate(b, Vector3(0, 0.51, 0), 0.07, 0.07, 0.008, 0.02)
	for side: float in [-1.0, 1.0]:
		var x := side * (w - 0.145)
		_face_front(b, zf - 0.028)
		b.paint(&"chrome", 0.65)
		_plate(b, Vector3(x, 0.50, 0), 0.19, 0.14, 0.018, 0.022)
		_face_front(b, zf - 0.032)
		_lamp(b, &"lamp", 0.55, 0.45)
		_plate(b, Vector3(x, 0.50, 0), 0.155, 0.108, 0.0, 0.016)
		_face_front(b, zf - 0.035)
		_lamp(b, &"lamp", 1.0, 0.8)
		_plate(b, Vector3(x - 0.028, 0.518, 0), 0.055, 0.04, 0.0, 0.01)
		_face_front(b, zf - 0.028)
		_lamp(b, &"lamp_amber", 0.7, 0.35)
		_plate(b, Vector3(x, 0.393, 0), 0.14, 0.035, 0.012)
		b.glow = 0.0
	b.place(Vector3.ZERO)
	b.paint(&"black", 0.65)
	b.box(Vector3(w * 2.0 + 0.1, 0.11, 0.09), Vector3(0, 0.305, -d.L + 0.028), 0.028)
	var zb: float = d.L - 0.03
	var wb: float = side_x(d, zb) - 0.045
	for side: float in [-1.0, 1.0]:
		var x := side * (wb - 0.07)
		_face_back(b, zb + 0.022)
		b.paint(&"black", 0.3)
		_plate(b, Vector3(x, 0.64, 0), 0.125, 0.27, 0.02, 0.025)
		_face_back(b, zb + 0.025)
		_lamp(b, &"lamp_red", 0.6, 0.45)
		_plate(b, Vector3(x, 0.60, 0), 0.095, 0.15, 0.0, 0.012)
		_lamp(b, &"lamp_amber", 0.7, 0.4)
		_plate(b, Vector3(x, 0.72, 0), 0.095, 0.07, 0.0, 0.012)
		b.glow = 0.0
	b.place(Vector3.ZERO)
	b.paint(&"black", 0.65)
	b.box(Vector3(wb * 2.0 + 0.1, 0.11, 0.09), Vector3(0, 0.34, d.L - 0.028), 0.028)
	_face_back(b, zb + 0.006)
	b.paint(&"gauge_ivory", 0.8)
	_plate(b, Vector3(0, 0.56, 0), 0.34, 0.1, 0.008, 0.012)
	_face_back(b, zb + 0.01)
	b.paint(&"ink", 0.3)
	b.text("PIKA", Vector3(0, 0.56, 0), 0.052)
	b.paint(&"black", 0.4)
	_face_back(b, zb + 0.004)
	_plate(b, Vector3(0, 0.71, 0), 0.14, 0.028, 0.006)
	# Small spoiler over the rear window.
	b.place(Vector3.ZERO)
	b.paint(StringName("accent_%d" % livery), 0.45)
	b.box(Vector3(d.tw * 1.9, 0.032, 0.17), Vector3(0, d.H - 0.035, d.rt + 0.045), 0.012)
	_face_side(b, 1.0, side_x(d, d.a) - 0.022)
	b.paint(&"black", 0.6)
	_round(b, Vector3(-d.a + 0.1, d.sill - 0.085, 0), 0.052, 0.02, 8)
	b.place(Vector3.ZERO)


static func _nose_turbo(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	var zf: float = -d.L + 0.03
	var w: float = side_x(d, zf) - 0.045
	var accent := StringName("accent_%d" % livery)
	_face_front(b, zf - 0.012)
	b.paint(&"black", 0.3)
	_plate(b, Vector3(0, 0.515, 0), w * 2.0 - 0.02, 0.135, 0.014, 0.03)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			_face_front(b, zf - 0.02)
			_lamp(b, &"lamp", 0.55 if k == 0 else 0.3, 0.45)
			_plate(b, Vector3(side * (w - 0.11 - k * 0.165), 0.515, 0), 0.15, 0.09, 0.008, 0.018)
			b.glow = 0.0
	# Bumper with an air dam below it.
	b.place(Vector3.ZERO)
	b.paint(&"black", 0.6)
	b.box(Vector3(w * 2.0 + 0.11, 0.085, 0.09), Vector3(0, 0.385, -d.L + 0.03), 0.024)
	b.paint(accent, 0.55)
	b.box(Vector3(w * 2.0 + 0.04, 0.09, 0.07), Vector3(0, 0.235, -d.L + 0.045), 0.02)
	_face_front(b, zf - 0.03)
	b.paint(&"black", 0.15)
	_plate(b, Vector3(0, 0.235, 0), 0.6, 0.048, 0.008)
	# Four extra lamps.
	for k in 4:
		var x: float = (k - 1.5) * 0.245
		var y := 0.50 if k == 1 or k == 2 else 0.485
		b.place(Vector3.ZERO)
		b.paint(&"black", 0.55)
		b.rod(Vector3(x, y, -d.L + 0.03), Vector3(x, y, -d.L - 0.035), 0.072, 0.105, 10, false, false)
		_face_front(b, -d.L - 0.035)
		b.paint(&"chrome", 0.8)
		_round(b, Vector3(-x, y, 0), 0.103, 0.0, 10)
		_face_front(b, -d.L - 0.039)
		_lamp(b, &"lamp_amber" if k == 0 or k == 3 else &"lamp", 0.75, 0.55)
		_round(b, Vector3(-x, y, 0), 0.08, 0.0, 10)
		_face_front(b, -d.L - 0.042)
		_lamp(b, &"lamp", 1.0, 0.8)
		_round(b, Vector3(-x + 0.018, y + 0.018, 0), 0.028, 0.0, 6)
		b.glow = 0.0
	# Tail.
	var zb: float = d.L - 0.03
	var wb: float = side_x(d, zb) - 0.045
	_face_back(b, zb + 0.012)
	b.paint(&"black", 0.3)
	_plate(b, Vector3(0, 0.66, 0), wb * 2.0 - 0.05, 0.18, 0.012, 0.025)
	for side: float in [-1.0, 1.0]:
		_face_back(b, zb + 0.018)
		_lamp(b, &"lamp_red", 0.6, 0.45)
		_plate(b, Vector3(side * (wb - 0.18), 0.66, 0), 0.26, 0.13, 0.008, 0.015)
		_face_back(b, zb + 0.021)
		_lamp(b, &"lamp_amber", 0.7, 0.4)
		_plate(b, Vector3(side * (wb - 0.095), 0.66, 0), 0.07, 0.11, 0.0)
		b.glow = 0.0
	_face_back(b, zb + 0.018)
	b.paint(&"text", 0.8)
	b.text("VARG", Vector3(0, 0.66, 0), 0.058)
	b.place(Vector3.ZERO)
	b.paint(&"black", 0.6)
	b.box(Vector3(wb * 2.0 + 0.1, 0.11, 0.085), Vector3(0, 0.43, d.L - 0.028), 0.028)


static func _rear_wing(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	b.place(Vector3.ZERO)
	var accent := StringName("accent_%d" % livery)
	# Tall rear wing: two swept end plates, two struts, a blade with an accent flap.
	var wing_y: float = d.H - 0.1
	var z: float = d.L - 0.16
	var span: float = d.W - 0.13
	var deck := top_y(d, z)
	b.paint(StringName("paint_%d" % livery), 0.75)
	b.box(Vector3(span * 2.0, 0.035, 0.22), Vector3(0, wing_y, z - 0.015), 0.012)
	b.paint(accent, 0.7)
	b.box(Vector3(span * 2.0, 0.055, 0.035), Vector3(0, wing_y + 0.03, z + 0.11), 0.012)
	for side: float in [-1.0, 1.0]:
		b.paint(&"black", 0.55)
		b.box(Vector3(0.04, wing_y - deck, 0.09), Vector3(side * span * 0.55, (wing_y + deck) * 0.5, z - 0.02), 0.012)
		b.paint(accent, 0.55)
		b.box(Vector3(0.028, 0.15, 0.27), Vector3(side * (span + 0.012), wing_y + 0.005, z + 0.005), 0.012)


static func _bonnet_vents(b: MeshBuilder, d: Dictionary) -> void:
	# Bonnet vents: louvres lying on the bonnet.
	b.place(Vector3.ZERO)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var z: float = -d.a - 0.02 + k * 0.1
			var y := top_y(d, z) + 0.025
			var x := side * 0.37
			b.paint(&"black", 0.2)
			b.quad(Vector3(x - 0.11, y - 0.004, z + 0.03), Vector3(x + 0.11, y - 0.004, z + 0.03),
					Vector3(x + 0.11, y + 0.014, z - 0.035), Vector3(x - 0.11, y + 0.014, z - 0.035))
			b.paint(&"black", 0.75)
			b.quad(Vector3(x - 0.11, y - 0.012, z - 0.04), Vector3(x - 0.11, y + 0.014, z - 0.035),
					Vector3(x + 0.11, y + 0.014, z - 0.035), Vector3(x + 0.11, y - 0.012, z - 0.04))


static func _slashes(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	b.place(Vector3.ZERO)
	# Two slashes of accent colour at the front of the door.
	b.paint(StringName("accent_%d" % livery), 0.65)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var z: float = maxf(d.sb + 0.09, -d.a + d.Ra + d.band + 0.07) + k * 0.12
			var x := side_x(d, z) + 0.006
			var p0 := Vector3(side * x, 0.47, z)
			var p1 := Vector3(side * x, 0.47, z + 0.075)
			var p2 := Vector3(side * x, d.waist - 0.02, z + 0.205)
			var p3 := Vector3(side * x, d.waist - 0.02, z + 0.13)
			if side > 0.0:
				b.quad(p1, p0, p3, p2)
			else:
				b.quad(p0, p1, p2, p3)


static func _roof_parts(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	# Everything here stands on the roof, so the player's car leaves it out: its undersides would show.
	b.place(Vector3.ZERO)
	if d.roof_scoop:
		b.paint(StringName("paint_%d" % livery), 0.8)
		b.box(Vector3(0.26, 0.04, 0.2), Vector3(0, d.H - 0.006, d.st + 0.26), 0.016)
		b.paint(&"black", 0.15)
		_face_front(b, d.st + 0.157)
		_plate(b, Vector3(0, d.H - 0.004, 0), 0.19, 0.018, 0.0)
	# Race number on the roof for the chase view.
	var z: float = lerpf(d.st, d.rt, 0.66) + 0.04
	b.place(Vector3(0, d.H + 0.004, z), Basis(Vector3.RIGHT, -PI * 0.5))
	b.paint(&"gauge_ivory", 0.9)
	_plate(b, Vector3.ZERO, 0.38, 0.28, 0.0, 0.05)
	b.place(Vector3(0, d.H + 0.008, z), Basis(Vector3.RIGHT, -PI * 0.5))
	b.paint(&"ink", 0.3)
	b.text(str(NUMBERS[livery]), Vector3.ZERO, 0.17)
	b.place(Vector3.ZERO)


static func body_mesh(spec: CarSpec, livery: int, is_player: bool, lod: int) -> ArrayMesh:
	var d := design(spec)
	var b := MeshBuilder.new()
	b.smooth = false
	_shell(b, d, lod, livery)
	_greenhouse(b, d, lod, livery, is_player)
	if lod == 0:
		_mirrors(b, d, livery)
		_wipers(b, d)
		if d.vents:
			_bonnet_vents(b, d)
		# Seen from the driver's seat everything below the belt would show through the culled shell.
		if not is_player:
			_arch_flares(b, d, livery)
			_doors(b, d, livery)
			_mudflaps(b, d, livery)
			match d.kind:
				&"hatch": _nose_hatch(b, d, livery)
				&"turbo":
					_nose_turbo(b, d, livery)
					_slashes(b, d, livery)
				&"coupe": _nose_coupe(b, d, livery)
				_: CarShapesExtra.ends(b, d, livery)
			_common_tail(b, d)
			_roof_parts(b, d, livery)
		if d.wing == &"tall":
			_rear_wing(b, d, livery)
		# What the driver sees of the new cars over the bonnet and in the mirrors.
		CarShapesExtra.body_work(b, d, livery, is_player)
	else:
		_far_parts(b, d, livery)
	return b.commit()


## Just enough lamps, numbers and wing to read at a distance.
static func _far_parts(b: MeshBuilder, d: Dictionary, livery: int) -> void:
	for side: float in [-1.0, 1.0]:
		_face_front(b, -d.L + 0.02)
		_lamp(b, &"lamp", 0.7, 0.5)
		_plate(b, Vector3(side * (d.W - 0.27), 0.48, 0), 0.17, 0.12, 0.0)
		_face_back(b, d.L - 0.02)
		_lamp(b, &"lamp_red", 0.6, 0.45)
		_plate(b, Vector3(side * (d.W - 0.22), 0.62, 0), 0.2, 0.12, 0.0)
		b.glow = 0.0
		b.paint(&"gauge_ivory", 0.9)
		var z: float = lerpf(d.sb, d.pz, 0.5)
		_face_side(b, side, side_x(d, z) + 0.012)
		_plate(b, Vector3(-side * z, 0.52, 0), 0.4, 0.25, 0.0)
	_face_front(b, -d.L + 0.018)
	b.paint(&"black", 0.3)
	_plate(b, Vector3(0, 0.46, 0), d.W * 0.8, 0.12, 0.0)
	b.place(Vector3.ZERO)
	b.paint(&"black", 0.6)
	for z: float in [-d.L + 0.04, d.L - 0.04]:
		b.box(Vector3(d.W * 1.75, 0.08, 0.08), Vector3(0, 0.32, z))
	if d.wing != &"":
		var wing_y: float = d.H - (0.1 if d.wing == &"tall" else 0.3)
		var z: float = d.L - 0.17
		var deck := top_y(d, z)
		# The same colour as close up: the low wing is painted like the body.
		b.paint(StringName(("accent_%d" if d.wing == &"tall" else "paint_%d") % livery), 0.65)
		b.box(Vector3((d.W - 0.13) * 2.0, 0.07, 0.24), Vector3(0, wing_y, z))
		b.paint(&"black", 0.5)
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(0.04, wing_y - deck, 0.09), Vector3(side * (d.W - 0.13) * 0.55, (wing_y + deck) * 0.5, z))
	CarShapesExtra.far_parts(b, d, livery)
	b.place(Vector3.ZERO)


## One wheel with its axle along X and the outer face towards +X.
static func wheel_mesh(spec: CarSpec) -> ArrayMesh:
	var style: Dictionary = {
		&"hatch": {spokes = 5, rim = &"rim_white", width = 0.052, hub = &"rim_dark"},
		&"turbo": {spokes = 6, rim = &"rim_gold", width = 0.04, hub = &"black"},
		&"wedge": {spokes = 5, rim = &"rim_gold", width = 0.056, hub = &"black"},
		&"lionne": {spokes = 7, rim = &"rim_white", width = 0.036, hub = &"black"},
		&"pleiad": {spokes = 5, rim = &"rim_gold", width = 0.03, hub = &"rim_gold"},
		&"vierwerk": {spokes = 6, rim = &"rim_white", width = 0.062, hub = &"rim_dark"},
	}.get(spec.id, {spokes = 8, rim = &"alu", width = 0.032, hub = &"rim_dark"})
	var b := MeshBuilder.new()
	var radius := spec.wheel_radius
	var hw := spec.wheel_width * 0.5
	var rim := radius * 0.66
	const SIDES := 14
	var at := func(x: float, r: float, a: float) -> Vector3: return Vector3(x, cos(a) * r, sin(a) * r)
	for s in SIDES:
		var a0 := TAU * s / SIDES
		var a1 := TAU * (s + 1) / SIDES
		var tread := radius if s % 2 == 0 else radius - 0.022
		var profile := [Vector2(hw - 0.012, rim), Vector2(hw, radius - 0.055), Vector2(hw - 0.028, tread),
				Vector2(-hw + 0.028, tread), Vector2(-hw, radius - 0.055), Vector2(-hw + 0.012, rim)]
		for k in profile.size() - 1:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			b.paint(&"rubber", [0.75, 0.9, 0.35 if s % 2 == 1 else 0.6, 0.6, 0.5][k])
			b.quad(at.call(p.x, p.y, a0), at.call(q.x, q.y, a0), at.call(q.x, q.y, a1), at.call(p.x, p.y, a1))
		# Walls of the tread blocks.
		var other := radius - 0.022 if s % 2 == 0 else radius
		var high := maxf(tread, other)
		var low := minf(tread, other)
		var x := hw - 0.028
		b.paint(&"rubber", 0.2)
		var p0: Vector3 = at.call(x, low, a1)
		var p1: Vector3 = at.call(x, high, a1)
		var p2: Vector3 = at.call(-x, high, a1)
		var p3: Vector3 = at.call(-x, low, a1)
		var s0: Vector3 = at.call(hw, radius - 0.055, a1)
		var s1: Vector3 = at.call(-hw, radius - 0.055, a1)
		if tread > other:
			b.quad(p0, p3, p2, p1)
			b.tri(s0, p0, p1)
			b.tri(s1, p2, p3)
		else:
			b.quad(p1, p2, p3, p0)
			b.tri(s0, p1, p0)
			b.tri(s1, p3, p2)
		# Rim lip, barrel, brake disc and back plate.
		var face := hw - 0.012
		b.paint(style.rim, 0.85)
		b.quad(at.call(face, rim * 0.84, a0), at.call(face, rim, a0), at.call(face, rim, a1), at.call(face, rim * 0.84, a1))
		b.ao = 0.5
		b.paint(style.rim, 0.25)
		var deep := hw - 0.07
		b.quad(at.call(face, rim * 0.84, a1), at.call(deep, rim * 0.84, a1), at.call(deep, rim * 0.84, a0), at.call(face, rim * 0.84, a0))
		b.paint(&"rim_dark", 0.35)
		b.tri(Vector3(deep, 0, 0), at.call(deep, rim * 0.86, a0), at.call(deep, rim * 0.86, a1))
		b.paint(&"black", 0.4)
		b.tri(Vector3(-hw + 0.02, 0, 0), at.call(-hw + 0.02, rim, a1), at.call(-hw + 0.02, rim, a0))
		b.ao = 1.0
	var front := hw - 0.02
	var spokes: int = style.spokes
	for k in spokes:
		var a := TAU * k / spokes
		var dir := Vector3(0, cos(a), sin(a))
		var across := Vector3(0, -sin(a), cos(a))
		var half: float = style.width * 0.5
		var i0 := Vector3(front, 0, 0) + dir * rim * 0.2 - across * half * 0.7
		var i1 := Vector3(front, 0, 0) + dir * rim * 0.2 + across * half * 0.7
		var o0 := Vector3(front - 0.008, 0, 0) + dir * rim * 0.86 - across * half
		var o1 := Vector3(front - 0.008, 0, 0) + dir * rim * 0.86 + across * half
		var back := Vector3(-0.035, 0, 0)
		b.paint(style.rim, 0.8)
		b.quad(i0, o0, o1, i1)
		b.paint(style.rim, 0.45)
		b.quad(i0 + back, o0 + back, o0, i0)
		b.quad(i1, o1, o1 + back, i1 + back)
	# Hub.
	var cap := hw - 0.004
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		var r := rim * 0.27
		b.paint(style.hub, 0.7)
		b.tri(Vector3(cap, 0, 0), at.call(cap, r, a0), at.call(cap, r, a1))
		b.paint(style.hub, 0.4)
		b.quad(at.call(cap, r, a0), at.call(cap - 0.04, r, a0), at.call(cap - 0.04, r, a1), at.call(cap, r, a1))
	return b.commit()


## One thrown crumb of dirt or snow, about 9 cm: an uneven octahedron.
static func chip_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	var x := [Vector3(0.05, 0.004, 0.006), Vector3(-0.042, -0.006, 0.0)]
	var y := [Vector3(0.006, 0.048, 0.0), Vector3(-0.004, -0.04, 0.004)]
	var z := [Vector3(0.0, 0.006, 0.046), Vector3(0.008, 0.0, -0.038)]
	for i in 2:
		for j in 2:
			for k in 2:
				b.paint(&"spray_dust", 1.0 if j == 0 else 0.55)
				if (i + j + k) % 2 == 0:
					b.tri(x[i], y[j], z[k])
				else:
					b.tri(x[i], z[k], y[j])
	return b.commit()
