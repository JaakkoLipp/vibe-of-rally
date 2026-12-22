class_name ShadowBake
extends RefCounted
## The one shadow map of the whole loop, worked out on the CPU: r = sun (1 = lit), g = occlusion.
## Hills shade themselves from the height grid; everything that stands on them is stamped along the sun.

const SIZE := 1024
const SPAN := 512.0
const HALF := 256.0
const TEXEL := SPAN / SIZE
## How dark the heart of a cast shadow gets (1 = no sun at all).
const DEPTH := 0.94

var image: Image
var texture: ImageTexture

var _sun_bytes: PackedByteArray
var _sun: Image
var _occ: Image
var _to_sun := Vector3.UP
## Flat unit vector the shadows run along, and metres of shadow per metre of height.
var _away := Vector2.ZERO
var _reach := 2.0
## Cast shadow and occlusion stamps, rendered once per shape and size.
var _stamps := {}


func begin(ground: TrackGround, sun: Vector3) -> void:
	_to_sun = sun.normalized()
	var flat := Vector2(_to_sun.x, _to_sun.z)
	_away = -flat.normalized()
	_reach = flat.length() / _to_sun.y
	_sun = _terrain(ground)
	_occ = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	_occ.fill(Color(1, 1, 1, 1))


## Sweeps from the sun side: each cell inherits the height of the shadow from its sunward neighbour.
func _terrain(ground: TrackGround) -> Image:
	const N := 256
	const CELL := 2.0
	var h: PackedFloat32Array = []
	h.resize(N * N)
	for iz in N:
		for ix in N:
			h[iz * N + ix] = ground.height_at(ix * CELL + 1.0 - HALF, iz * CELL + 1.0 - HALF)
	var top := h.duplicate()
	var lit := PackedByteArray()
	lit.resize(N * N * 4)
	lit.fill(255)
	var sx := 1 if _to_sun.x >= 0.0 else -1
	var sz := 1 if _to_sun.z >= 0.0 else -1
	var slant := absf(_to_sun.x / _to_sun.z)
	var step := CELL * sqrt(1.0 + slant * slant)
	var drop := step / _reach
	var whole := int(slant)
	var part := slant - whole
	for r in range(1, N):
		var iz := N - 1 - r if sz > 0 else r
		var from := iz + sz
		for c in N:
			var ix := N - 1 - c if sx > 0 else c
			var a := ix + sx * whole
			var b := a + sx
			if a < 0 or a >= N or b < 0 or b >= N:
				continue
			var shade_top := lerpf(top[from * N + a], top[from * N + b], part) - drop
			var k := iz * N + ix
			if shade_top > h[k]:
				top[k] = shade_top
				var dark := clampf((shade_top - h[k]) / 0.8, 0.0, 1.0)
				var v := int(255.0 * (1.0 - DEPTH * dark))
				lit[k * 4] = v
				lit[k * 4 + 1] = v
				lit[k * 4 + 2] = v
	var small := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, lit)
	small.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	return small


## A solid of revolution standing at `at`: profile holds (height, radius) pairs from the bottom up.
## key names the shape so its stamp is rendered once per size.
func caster(key: String, profile: PackedVector2Array, at: Vector3, size := 1.0, occlusion := 0.0, occlusion_radius := 0.0) -> void:
	var bucket := roundi(size * 8.0)
	var id := "%s/%d" % [key, bucket]
	if not _stamps.has(id):
		_stamps[id] = _make_stamp(profile, bucket / 8.0, occlusion, occlusion_radius * bucket / 8.0)
	var stamp: Array = _stamps[id]
	var px := roundi((at.x + HALF) / TEXEL)
	var pz := roundi((at.z + HALF) / TEXEL)
	var cast: Image = stamp[0]
	_sun.blend_rect(cast, Rect2i(Vector2i.ZERO, cast.get_size()), Vector2i(px, pz) + (stamp[1] as Vector2i))
	var soft: Image = stamp[2]
	if soft != null:
		_occ.blend_rect(soft, Rect2i(Vector2i.ZERO, soft.get_size()),
				Vector2i(px, pz) - soft.get_size() / 2)


func _make_stamp(profile: PackedVector2Array, size: float, occlusion: float, occlusion_radius: float) -> Array:
	var centres: PackedVector2Array = []
	var radii: PackedFloat32Array = []
	var blur: PackedFloat32Array = []
	var low := Vector2(INF, INF)
	var high := -low
	for p in profile:
		var c := _away * (p.x * size * _reach)
		var r := p.y * size
		var w := 0.12 + 0.055 * p.x * size
		centres.append(c)
		radii.append(r)
		blur.append(w)
		low = low.min(c - Vector2.ONE * (r + w))
		high = high.max(c + Vector2.ONE * (r + w))
	var from := Vector2i((low / TEXEL).floor())
	var to := Vector2i((high / TEXEL).ceil())
	var wide := to.x - from.x + 1
	var tall := to.y - from.y + 1
	var data := PackedByteArray()
	data.resize(wide * tall * 4)
	for y in tall:
		for x in wide:
			var o := Vector2(from.x + x, from.y + y) * TEXEL
			var cover := 0.0
			for s in centres.size() - 1:
				var a := centres[s]
				var ab := centres[s + 1] - a
				var t := clampf((o - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				var d := o.distance_to(a + ab * t)
				var r := lerpf(radii[s], radii[s + 1], t)
				var w := lerpf(blur[s], blur[s + 1], t)
				cover = maxf(cover, clampf((r + w - d) / (2.0 * w), 0.0, 1.0))
			data[(y * wide + x) * 4 + 3] = int(255.0 * DEPTH * cover)
	var soft: Image = null
	if occlusion > 0.0:
		var half := ceili(occlusion_radius / TEXEL)
		var n := half * 2 + 1
		var dim := PackedByteArray()
		dim.resize(n * n * 4)
		for y in n:
			for x in n:
				var d := Vector2(x - half, y - half).length() * TEXEL / occlusion_radius
				dim[(y * n + x) * 4 + 3] = int(255.0 * occlusion * (1.0 - smoothstep(0.15, 1.0, d)))
		soft = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, dim)
	return [Image.create_from_data(wide, tall, false, Image.FORMAT_RGBA8, data), from, soft]


## A box standing on the ground (xf at the middle of its base, turned about Y). Traces a ray to the sun
## from every texel near it, so walls, roofs and the gantry beam (lift > 0) cast their own shapes.
func box(xf: Transform3D, size: Vector3, lift := 0.0, occlusion := 0.25) -> void:
	var inv := xf.basis.inverse()
	var ray := inv * _to_sun
	var half := Vector3(size.x * 0.5, size.y * 0.5, size.z * 0.5)
	var low := Vector2(INF, INF)
	var high := -low
	for corner in 8:
		var c := xf * Vector3(half.x * (1.0 if corner & 1 else -1.0), lift + (size.y if corner & 2 else 0.0),
				half.z * (1.0 if corner & 4 else -1.0))
		var p := Vector2(c.x, c.z) + _away * ((c.y - xf.origin.y) * _reach)
		low = low.min(p)
		high = high.max(p)
	low -= Vector2.ONE * 1.5
	high += Vector2.ONE * 1.5
	for pz in range(clampi(int((low.y + HALF) / TEXEL), 0, SIZE - 1), clampi(int((high.y + HALF) / TEXEL) + 1, 0, SIZE)):
		for px in range(clampi(int((low.x + HALF) / TEXEL), 0, SIZE - 1), clampi(int((high.x + HALF) / TEXEL) + 1, 0, SIZE)):
			var world := Vector3((px + 0.5) * TEXEL - HALF, xf.origin.y, (pz + 0.5) * TEXEL - HALF)
			var from := inv * (world - xf.origin) - Vector3(0.0, lift + half.y, 0.0)
			var enter := 0.0
			var leave := 1000.0
			# Distance to the sun at which the ray is level with the middle of the box sets the blur.
			var w := 0.15 + 0.035 * (lift + half.y) * _reach
			for axis in 3:
				var d := ray[axis] if absf(ray[axis]) > 1e-4 else 1e-4
				var t0 := (-half[axis] - w * 0.5 - from[axis]) / d
				var t1 := (half[axis] + w * 0.5 - from[axis]) / d
				enter = maxf(enter, minf(t0, t1))
				leave = minf(leave, maxf(t0, t1))
			var cover := clampf((leave - enter) / (w * 1.6), 0.0, 1.0)
			if cover > 0.0:
				var was := _sun.get_pixel(px, pz).r
				var v := minf(was, 1.0 - DEPTH * cover)
				_sun.set_pixel(px, pz, Color(v, v, v))
			if occlusion > 0.0 and lift <= 0.0:
				var near := Vector2(maxf(absf(from.x) - half.x, 0.0), maxf(absf(from.z) - half.z, 0.0)).length()
				if near < 1.2:
					var g := minf(_occ.get_pixel(px, pz).r, 1.0 - occlusion * (1.0 - near / 1.2))
					_occ.set_pixel(px, pz, Color(g, g, g))


func finish() -> void:
	var sun := _sun.get_data()
	var occ := _occ.get_data()
	_sun_bytes = PackedByteArray()
	_sun_bytes.resize(SIZE * SIZE)
	var both := PackedByteArray()
	both.resize(SIZE * SIZE * 2)
	for i in SIZE * SIZE:
		var r := sun[i * 4]
		_sun_bytes[i] = r
		both[i * 2] = r
		both[i * 2 + 1] = occ[i * 4]
	image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RG8, both)
	image.generate_mipmaps()
	texture = ImageTexture.create_from_image(image)
	_sun = null
	_occ = null
	_stamps.clear()


## How much of the sun reaches the ground at x, z: 1 = lit. Same bilinear filter as the shader.
func lit(x: float, z: float) -> float:
	var u := clampf((x + HALF) / TEXEL - 0.5, 0.0, SIZE - 1.001)
	var v := clampf((z + HALF) / TEXEL - 0.5, 0.0, SIZE - 1.001)
	var ix := int(u)
	var iz := int(v)
	var k := iz * SIZE + ix
	var fu := u - ix
	var a := _sun_bytes[k] + (_sun_bytes[k + 1] - _sun_bytes[k]) * fu
	var b := _sun_bytes[k + SIZE] + (_sun_bytes[k + SIZE + 1] - _sun_bytes[k + SIZE]) * fu
	return (a + (b - a) * (v - iz)) / 255.0
