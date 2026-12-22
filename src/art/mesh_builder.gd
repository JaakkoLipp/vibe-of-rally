class_name MeshBuilder
extends RefCounted
## Collects solid low-poly shapes with palette colours into one mesh, so a whole cockpit or car is one draw call.
## Set the state (xf, paint, ao, glow, smooth), then add shapes. Shapes are placed through `xf`.
## Points of a face go counter-clockwise when you look at its front.
## Vertex colour: r = occlusion (1 = open), g = glow (1 = ignores light).

var xf := Transform3D.IDENTITY
var ao := 1.0
var glow := 0.0
## Round shapes get smooth normals. Off gives facets.
var smooth := true

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()
var _tint := Vector2.ZERO

static var _font: Font


func paint(row: StringName, shade := 0.6) -> MeshBuilder:
	_tint = Palette.uv(row, shade)
	return self


func place(origin: Vector3, basis := Basis.IDENTITY) -> MeshBuilder:
	xf = Transform3D(basis, origin)
	return self


func triangle_count() -> int:
	return _i.size() / 3


func tri(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return
	n = (xf.basis * n).normalized() if xf.basis.determinant() > 0.0 else -(xf.basis * n).normalized()
	_push(a, n)
	_push(b, n)
	_push(c, n)
	_face(3)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(a, b, c)
	tri(a, c, d)


## Quad with a palette shade per side: a-b gets shade_ab, c-d gets shade_cd. Soft gradients on flat panels.
func quad_gradient(a: Vector3, b: Vector3, c: Vector3, d: Vector3, row: StringName, shade_ab: float, shade_cd: float) -> void:
	var n := (xf.basis * (b - a).cross(c - a)).normalized()
	_tint = Palette.uv(row, shade_ab)
	_push(a, n)
	_push(b, n)
	_tint = Palette.uv(row, shade_cd)
	_push(c, n)
	_push(d, n)
	var k := _v.size() - 4
	_i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])


## Box with cut edges. bevel in metres, 0 = sharp.
func box(size: Vector3, at := Vector3.ZERO, bevel := 0.0) -> void:
	var h := size * 0.5
	if bevel <= 0.0:
		for axis in 3:
			for s: float in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = s
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = 1.0
				var w := n.cross(u)
				var c := at + n * h
				var du := u * h
				var dw := w * h
				quad(c - du - dw, c + du - dw, c + du + dw, c - du + dw)
		return
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.95)
	# Each corner has three points, one on each neighbouring face.
	var corner := func(sx: float, sy: float, sz: float, axis: int) -> Vector3:
		var p := Vector3(sx * (h.x - b), sy * (h.y - b), sz * (h.z - b))
		p[axis] = [sx * h.x, sy * h.y, sz * h.z][axis]
		return at + p
	var fix := func(p: Array, out: Vector3) -> void:
		# Order the points so the face looks outwards.
		var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
		if n.dot(out) < 0.0:
			p.reverse()
		if p.size() == 4:
			quad(p[0], p[1], p[2], p[3])
		else:
			tri(p[0], p[1], p[2])
	for axis in 3:
		var a1 := (axis + 1) % 3
		var a2 := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			var face := []
			for q in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var k := [0.0, 0.0, 0.0]
				k[axis] = s
				k[a1] = q[0]
				k[a2] = q[1]
				face.append(corner.call(k[0], k[1], k[2], axis))
			var out := Vector3.ZERO
			out[axis] = s
			fix.call(face, out)
		# Edges that run along this axis.
		for s1: float in [-1.0, 1.0]:
			for s2: float in [-1.0, 1.0]:
				var k0 := [0.0, 0.0, 0.0]
				k0[a1] = s1
				k0[a2] = s2
				var k1 := k0.duplicate()
				k0[axis] = -1.0
				k1[axis] = 1.0
				var out := Vector3.ZERO
				out[a1] = s1
				out[a2] = s2
				fix.call([corner.call(k0[0], k0[1], k0[2], a1), corner.call(k1[0], k1[1], k1[2], a1),
						corner.call(k1[0], k1[1], k1[2], a2), corner.call(k0[0], k0[1], k0[2], a2)], out)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				fix.call([corner.call(sx, sy, sz, 0), corner.call(sx, sy, sz, 1), corner.call(sx, sy, sz, 2)],
						Vector3(sx, sy, sz))


## Cylinder or cone from a to b. Radius 0 at one end makes a cone.
func rod(a: Vector3, b: Vector3, radius_a: float, radius_b: float, sides := 8, cap_a := true, cap_b := true) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := axis.cross(u)
	var slope := (radius_a - radius_b) / maxf(a.distance_to(b), 1e-6)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var d0 := u * cos(a0) + w * sin(a0)
		var d1 := u * cos(a1) + w * sin(a1)
		if smooth:
			var n0 := (xf.basis * (d0 + axis * slope)).normalized()
			var n1 := (xf.basis * (d1 + axis * slope)).normalized()
			_push(a + d0 * radius_a, n0)
			_push(a + d1 * radius_a, n1)
			_push(b + d1 * radius_b, n1)
			_push(b + d0 * radius_b, n0)
			var k := _v.size() - 4
			_i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
		else:
			quad(a + d0 * radius_a, a + d1 * radius_a, b + d1 * radius_b, b + d0 * radius_b)
		if cap_a and radius_a > 0.0:
			tri(a, a + d1 * radius_a, a + d0 * radius_a)
		if cap_b and radius_b > 0.0:
			tri(b, b + d0 * radius_b, b + d1 * radius_b)


## Round bar through a list of points: roll cage, pipes, handles.
func pipe(points: PackedVector3Array, radius: float, sides := 6) -> void:
	for p in points.size() - 1:
		rod(points[p], points[p + 1], radius, radius, sides, true, true)


## Ring in the XY plane facing +Z. `from`/`to` in radians for a part of it.
func ring(centre: Vector3, radius: float, thickness: float, segments := 32, sides := 8, from := 0.0, to := TAU) -> void:
	for s in segments:
		var a0 := lerpf(from, to, float(s) / segments)
		var a1 := lerpf(from, to, float(s + 1) / segments)
		var c0 := Vector3(cos(a0), sin(a0), 0.0)
		var c1 := Vector3(cos(a1), sin(a1), 0.0)
		for t in sides:
			var b0 := TAU * t / sides
			var b1 := TAU * (t + 1) / sides
			var points: Array[Vector3] = []
			for pair in [[c0, b0], [c1, b0], [c1, b1], [c0, b1]]:
				var out: Vector3 = pair[0]
				var angle: float = pair[1]
				var n := out * cos(angle) + Vector3(0.0, 0.0, 1.0) * sin(angle)
				points.append(centre + out * radius + n * thickness)
				if smooth:
					_push(points[-1], (xf.basis * n).normalized())
			if smooth:
				var k := _v.size() - 4
				_i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
			else:
				quad(points[0], points[1], points[2], points[3])


## Flat disc facing +Z.
func disc(centre: Vector3, radius: float, sides := 24) -> void:
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		tri(centre, centre + Vector3(cos(a0), sin(a0), 0.0) * radius, centre + Vector3(cos(a1), sin(a1), 0.0) * radius)


## Low-poly ball. Stretch it with xf.basis.
func ball(centre: Vector3, radius: float, segments := 8, rings := 5) -> void:
	for r in rings:
		var t0 := PI * r / rings
		var t1 := PI * (r + 1) / rings
		for s in segments:
			var a0 := TAU * s / segments
			var a1 := TAU * (s + 1) / segments
			var p := func(t: float, a: float) -> Vector3: return Vector3(sin(t) * cos(a), cos(t), -sin(t) * sin(a))
			var q := [p.call(t1, a0), p.call(t1, a1), p.call(t0, a1), p.call(t0, a0)]
			if smooth:
				for d: Vector3 in q:
					_push(centre + d * radius, (xf.basis.inverse().transposed() * d).normalized())
				var k := _v.size() - 4
				_i.append_array([k, k + 2, k + 1, k, k + 3, k + 2])
			else:
				quad(centre + q[0] * radius, centre + q[1] * radius, centre + q[2] * radius, centre + q[3] * radius)


## Skin between outlines that have the same number of points. Each outline goes counter-clockwise seen from
## the far end of the list looking back at the first one.
func loft(outlines: Array[PackedVector3Array], closed := true) -> void:
	for k in outlines.size() - 1:
		var p := outlines[k]
		var q := outlines[k + 1]
		var n := p.size()
		for j in (n if closed else n - 1):
			var m := (j + 1) % n
			quad(p[j], p[m], q[m], q[j])


## Flat polygon (convex), counter-clockwise from the front.
func polygon(points: PackedVector3Array) -> void:
	for k in range(1, points.size() - 1):
		tri(points[0], points[k], points[k + 1])


## Vector text as geometry, facing +Z, centred on `at`. Height is the capital height in metres.
func text(words: String, at: Vector3, height: float) -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	var mesh := TextMesh.new()
	mesh.font = _font
	mesh.font_size = 64
	mesh.pixel_size = height / 46.0
	mesh.depth = 0.0
	mesh.curve_step = 2.0
	mesh.text = words
	var arrays := mesh.get_mesh_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := (xf.basis * Vector3(0.0, 0.0, 1.0)).normalized()
	var first := _v.size()
	for p in points:
		_push(at + p, n)
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
	for k in index:
		_i.append(first + k)


## Adds a finished mesh made by another builder.
func append(other: MeshBuilder, at := Transform3D.IDENTITY) -> void:
	var first := _v.size()
	var t := xf * at
	for k in other._v.size():
		_v.append(t * other._v[k])
		_n.append((t.basis * other._n[k]).normalized())
	_uv.append_array(other._uv)
	_c.append_array(other._c)
	for k in other._i:
		_i.append(first + k)


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _i.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _push(p: Vector3, world_normal: Vector3) -> void:
	_v.append(xf * p)
	_n.append(world_normal)
	_uv.append(_tint)
	_c.append(Color(ao, glow, 0.0, 1.0))


func _face(corners: int) -> void:
	# Godot draws clockwise triangles as front faces.
	var k := _v.size() - corners
	if xf.basis.determinant() > 0.0:
		_i.append_array([k, k + 2, k + 1])
	else:
		_i.append_array([k, k + 1, k + 2])
