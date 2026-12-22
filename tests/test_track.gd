extends TestCase

static var _cache: Dictionary = {}


func _track(winter := false) -> Track:
	if not _cache.has(winter):
		_cache[winter] = Track.build(load("res://data/tracks/loop.tres"), winter)
	return _cache[winter]


func _apart(t: Track, a: float, b: float) -> float:
	return absf(wrapf(a - b, -t.length * 0.5, t.length * 0.5))


func _hit(t: Track, p: Vector3) -> GroundHit:
	var hit := GroundHit.new()
	t.ground.sample(p.x, p.z, hit)
	return hit


func test_loop_closes() -> void:
	var t := _track()
	near(t.pos[t.count - 1].distance_to(t.pos[0]), t.step, 0.05, "gap at the seam")
	check(t.dir[t.count - 1].angle_to(t.dir[0]) < 0.05, "direction at the seam")
	near(t.step, 2.0, 0.05, "step")
	var turn := 0.0
	for i in t.count:
		turn += t.curvature[i] * t.step
	near(turn, TAU, 0.05, "one turn to the left")


func test_limits() -> void:
	var t := _track()
	check(t.length >= 950.0 and t.length <= 1250.0, "length %.0f" % t.length)
	var low := INF
	var high := -INF
	var grade := 0.0
	var narrow := INF
	var wide := 0.0
	var gap := INF
	var inner := INF
	for i in t.count:
		var p := t.pos[i]
		low = minf(low, p.y)
		high = maxf(high, p.y)
		grade = maxf(grade, absf(t.pos[(i + 1) % t.count].y - p.y) / t.step)
		narrow = minf(narrow, t.half_width[i] * 2.0)
		wide = maxf(wide, t.half_width[i] * 2.0)
		inner = minf(inner, 1.0 / maxf(absf(t.curvature[i]), 0.0001) - t.half_width[i])
		check(absf(p.x) < 200.0 and absf(p.z) < 200.0, "inside the area")
		for j in range(i + 1, t.count):
			if _apart(t, i * t.step, j * t.step) > 70.0:
				var q := t.pos[j]
				gap = minf(gap, Vector2(p.x - q.x, p.z - q.z).length() - t.half_width[i] - t.half_width[j])
	check(high - low >= 6.0 and high - low <= 10.0, "height range %.1f" % (high - low))
	check(grade < 0.1, "grade %.3f" % grade)
	check(narrow >= 9.95 and wide <= 13.05, "width %.2f to %.2f" % [narrow, wide])
	check(gap >= 14.0, "gap between parts %.1f" % gap)
	check(inner >= 9.0 and inner <= 11.0, "hairpin inner radius %.1f" % inner)
	for s in range(-35, 80, 2):
		var i := posmod(int(floorf(s / t.step)), t.count)
		check(absf(t.curvature[i]) < 0.004, "start straight bends at %d" % s)
		check(t.half_width[i] > 6.2, "start straight narrow at %d" % s)
	note("length %.1f m, height %.1f, grade %.1f %%, gap %.1f m, hairpin %.1f m"
			% [t.length, high - low, grade * 100.0, gap, inner])
	var tar := 0
	var changes := 0
	for i in t.count:
		tar += int(t.surface[i] == Track.TARMAC)
		changes += int(t.surface[i] != t.surface[(i + 1) % t.count])
	near(float(tar) / t.count, 0.46, 0.06, "tarmac share")
	check(changes >= 2, "surface changes")


func test_ground_matches_road() -> void:
	var t := _track()
	var worst := 0.0
	for i in t.count:
		for d: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var across := d * t.half_width[i]
			var p := t.pos[i] + t.right[i] * across
			worst = maxf(worst, absf(t.ground.height_at(p.x, p.z) - (p.y + across * tan(t.bank[i]))))
	check(worst < 0.03, "road height error %.3f" % worst)
	note("worst road height error %.1f mm" % (worst * 1000.0))


func test_no_steps_on_road() -> void:
	var t := _track()
	var h := t.ground.heights
	check(h.size() == 513 * 513, "grid size")
	var worst := 0.0
	var seen := {}
	var where := ""
	for i in t.count:
		var d := -t.half_width[i]
		while d <= t.half_width[i]:
			for along: float in [0.0, 1.0]:
				var p := t.pos[i] + t.right[i] * d + t.dir[i] * along
				var k := roundi(p.z + 256.0) * 513 + roundi(p.x + 256.0)
				if not seen.has(k):
					seen[k] = true
					for other: int in [k - 1, k + 1, k - 513, k + 513]:
						if absf(h[other] - h[k]) > worst:
							worst = absf(h[other] - h[k])
							where = "s %.0f d %.1f" % [i * t.step, d]
			d += 0.7
	check(worst <= 0.06, "step between grid points %.3f" % worst)
	var top := -INF
	for v in h:
		top = maxf(top, v)
	check(top > 9.0 and top < 18.0, "hills reach %.1f m" % top)
	note("largest step %.1f cm at %s, highest hill %.1f m" % [worst * 100.0, where, top])


func test_surfaces() -> void:
	var seen := {}
	for winter: bool in [false, true]:
		var t := _track(winter)
		check(t.winter == winter, "winter flag")
		var s := 0.0
		while s < t.length:
			var i := int(s / t.step)
			var road := _hit(t, t.point(s, 0.0)).surface.id
			seen[road] = true
			# Away from the zone changes, where one sample either way makes no difference.
			if t.surface[i] == t.surface[(i + 2) % t.count] and t.surface[i] == t.surface[(i + t.count - 2) % t.count]:
				check(road == t.surfaces[t.surface[i]].id, "road surface at %.0f" % s)
			if winter:
				check(road == &"snow", "winter road at %.0f" % s)
			for side: float in [-1.0, 1.0]:
				var curbs := t.curb_left if side < 0.0 else t.curb_right
				var off := _hit(t, t.point(s, side * (t.half_width[i] + 3.0))).surface.id
				seen[off] = true
				check(off == (&"deep_snow" if winter else &"grass"), "off road at %.0f is %s" % [s, off])
				if curbs[i] == 1 and curbs[(i + 1) % t.count] == 1:
					var on := _hit(t, t.point(s, side * (t.half_width[i] + 0.3))).surface.id
					seen[on] = true
					check(on == &"curb", "curb at %.0f is %s" % [s, on])
			s += 3.0
	for id in Track.SURFACE_IDS:
		check(seen.has(id), "surface %s present" % id)


func test_curbs_inside_tight_tarmac() -> void:
	var t := _track()
	var curbed := 0
	for i in t.count:
		if t.curb_left[i] == 1 or t.curb_right[i] == 1:
			curbed += 1
			check(t.surface[i] == Track.TARMAC, "curb off tarmac")
		if t.surface[i] == Track.TARMAC and t.curvature[i] > 1.0 / 40.0:
			check(t.curb_left[i] == 1, "tight left has no curb at %d" % i)
	check(curbed > 20, "curbs exist")


func test_bumps_and_ribs() -> void:
	var t := _track()
	var rough := 0.0
	var smooth := 0.0
	var ribs_low := INF
	var ribs_high := -INF
	for n in 3000:
		var s := n * 0.4
		var i := int(fposmod(s, t.length) / t.step)
		var p := t.point(s, 1.3)
		var under := _hit(t, p)
		var lift := absf(under.height - p.y)
		if under.surface.id == &"gravel":
			rough = maxf(rough, lift)
		else:
			smooth = maxf(smooth, lift)
		if t.curb_left[i] == 1 and t.curb_left[(i + 1) % t.count] == 1:
			var q := t.point(s, -(t.half_width[i] + 0.3))
			var rib := _hit(t, q).height - q.y
			ribs_low = minf(ribs_low, rib)
			ribs_high = maxf(ribs_high, rib)
	check(rough > 0.005 and rough <= 0.012, "gravel bumps %.4f" % rough)
	check(smooth < 0.001, "tarmac is smooth, %.4f" % smooth)
	check(ribs_high - ribs_low > 0.02 and ribs_high < 0.027, "ribs %.3f to %.3f" % [ribs_low, ribs_high])
	var hit := _hit(t, t.point(100.0, 0.0))
	check(hit.normal.y > 0.99 and absf(hit.normal.length() - 1.0) < 0.001, "normal")


func test_locate() -> void:
	var t := _track()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst_s := 0.0
	var worst_d := 0.0
	for n in 3000:
		var s := rng.randf() * t.length
		var d := rng.randf_range(-9.0, 9.0)
		var p := t.point(s, d)
		var near_i := posmod(int(s / t.step) + rng.randi_range(-6, 6), t.count)
		var hint := -1 if n % 3 == 0 else (near_i if n % 3 == 1 else rng.randi_range(0, t.count - 1))
		var got := t.locate(p, hint)
		worst_s = maxf(worst_s, _apart(t, got.x, s))
		worst_d = maxf(worst_d, absf(got.y - d))
		check(_apart(t, got.z * t.step, s) <= t.step * 1.5 + 1.0, "sample index at %.0f" % s)
	check(worst_s < 0.3 and worst_d < 0.3, "locate error s %.3f d %.3f" % [worst_s, worst_d])
	note("locate worst error: s %.2f m, d %.2f m" % [worst_s, worst_d])
	for d: float in [-30.0, 25.0]:
		var got := t.locate(t.point(40.0, d), -1)
		near(got.x, 40.0, 0.5, "far off the road, s")
		near(got.y, d, 0.3, "far off the road, d")
	t.locate(Vector3(250.0, 0.0, -250.0), -1)


func test_seam() -> void:
	var t := _track()
	for s: float in [t.length - 1.5, t.length - 0.01, 0.0, 0.01, 1.5]:
		for hint: int in [-1, 0, t.count - 1]:
			var got := t.locate(t.point(s, 3.0), hint)
			check(_apart(t, got.x, s) < 0.1 and got.x >= 0.0 and got.x < t.length, "seam s %.2f got %.2f" % [s, got.x])
			near(got.y, 3.0, 0.1, "seam d")
	near(t.point(t.length + 5.0, 0.0).distance_to(t.point(5.0, 0.0)), 0.0, 0.001, "s wraps")


func test_grid() -> void:
	var t := _track()
	var last := t.length
	for i in Track.GRID_SLOTS:
		var x := t.grid_pose(i)
		var at := t.locate(x.origin)
		check(at.x > t.length - 40.0 and at.x < last, "slot %d is behind the one before" % i)
		last = at.x
		near(absf(at.y), 2.8, 0.1, "slot side")
		check((-x.basis.z).dot(t.dir[int(at.z)]) > 0.99, "slot faces forward")
		near(x.basis.determinant(), 1.0, 0.001, "slot basis")


func test_sample_cost() -> void:
	var t := _track()
	var rng := RandomNumberGenerator.new()
	var xs: PackedFloat32Array = []
	var zs: PackedFloat32Array = []
	for n in 4096:
		var p := t.point(rng.randf() * t.length, rng.randf_range(-8.0, 8.0))
		xs.append(p.x)
		zs.append(p.z)
	var hit := GroundHit.new()
	var ground := t.ground
	var start := Time.get_ticks_usec()
	for n in 200000:
		ground.sample(xs[n & 4095], zs[n & 4095], hit)
	var cost := (Time.get_ticks_usec() - start) / 200000.0
	start = Time.get_ticks_usec()
	for n in 200000:
		var _x := xs[n & 4095]
		var _z := zs[n & 4095]
	cost -= (Time.get_ticks_usec() - start) / 200000.0
	note("sample() %.2f us on and beside the road" % cost)
	# Generous, so a loaded machine does not fail the run.
	check(cost < 8.0, "sample cost %.2f us" % cost)


func test_car_rests_on_grid() -> void:
	for winter: bool in [false, true]:
		var t := _track(winter)
		var car := Car.new()
		car.spec = load("res://data/cars/coupe.tres")
		car.ground = t.ground
		tree.root.add_child(car)
		car.input.auto_clutch = true
		car.reset_to(t.grid_pose(0))
		car.input.brake = 1.0
		await ticks(360)
		var from := car.global_position
		await ticks(240)
		var name := "winter" if winter else "summer"
		check(car.global_position.distance_to(from) < 0.02, name + " car creeps")
		check(car.linear_velocity.length() < 0.05, name + " car at rest")
		check(from.distance_to(t.grid_pose(0).origin) < 0.25, "%s car stays on its slot, %.2f m" % [name, from.distance_to(t.grid_pose(0).origin)])
		check(car.global_basis.y.dot(Vector3.UP) > 0.99, name + " car upright")
		for w in car.wheels:
			check(w.grounded, name + " wheel on the ground")
		car.queue_free()
