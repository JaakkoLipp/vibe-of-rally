extends TestCase

## What each layout promises. `gap` is between centre lines, `inner` the tightest radius at the road's edge.
const LIMITS := {
	"loop": {"length": [950.0, 1250.0], "height": [6.0, 10.0], "grade": 0.1, "gap": 25.0, "inner": [9.0, 11.0], "kink": 0.017, "step": 0.06, "straight": [-35, 80],
			"tarmac": [0.40, 0.52], "hills": [9.0, 18.0]},
	"coast": {"length": [1300.0, 1500.5], "height": [7.0, 9.0], "grade": 0.1, "gap": 26.0, "inner": [11.0, 17.0], "kink": 0.014, "step": 0.095, "straight": [-60, 100],
			"tarmac": [0.75, 0.85], "hills": [9.0, 25.0]},
	"canyon": {"length": [1000.0, 1200.0], "height": [14.0, 20.0], "grade": 0.21, "gap": 26.0, "inner": [9.0, 12.0], "kink": 0.014, "step": 0.21, "straight": [-60, 100],
			"tarmac": [0.0, 0.15], "hills": [14.0, 32.0]},
}

static var _cache: Dictionary = {}


func _track(winter := false, name := "loop") -> Track:
	var key := "%s %s" % [name, winter]
	if not _cache.has(key):
		_cache[key] = Track.build(load("res://data/tracks/%s.tres" % name), winter)
	return _cache[key]


func _apart(t: Track, a: float, b: float) -> float:
	return absf(wrapf(a - b, -t.length * 0.5, t.length * 0.5))


func _hit(t: Track, p: Vector3) -> GroundHit:
	var hit := GroundHit.new()
	t.ground.sample(p.x, p.z, hit)
	return hit


func test_loop_closes() -> void:
	for name: String in LIMITS:
		_loop_closes(name)


func _loop_closes(name: String) -> void:
	var t := _track(false, name)
	near(t.pos[t.count - 1].distance_to(t.pos[0]), t.step, 0.05, "gap at the seam")
	check(t.dir[t.count - 1].angle_to(t.dir[0]) < 0.05, "direction at the seam")
	near(t.step, 2.0, 0.05, "step")
	var turn := 0.0
	for i in t.count:
		turn += t.curvature[i] * t.step
	near(turn, TAU, 0.05, name + " turns once to the left")


func test_limits() -> void:
	for name: String in LIMITS:
		_limits(name)


func _limits(name: String) -> void:
	var t := _track(false, name)
	var want: Dictionary = LIMITS[name]
	check(t.def.id == StringName(name) and t.def.blurb != "" and t.def.title != "", name + " is described")
	check(t.length >= want["length"][0] and t.length <= want["length"][1], "%s length %.0f" % [name, t.length])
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
		check(absf(p.x) < 206.0 and absf(p.z) < 206.0, name + " inside the area")
		for j in range(i + 1, t.count):
			if _apart(t, i * t.step, j * t.step) > 70.0:
				var q := t.pos[j]
				gap = minf(gap, Vector2(p.x - q.x, p.z - q.z).length())
	check(high - low >= want["height"][0] and high - low <= want["height"][1], "%s height range %.1f" % [name, high - low])
	check(grade < want["grade"], "%s grade %.3f" % [name, grade])
	check(narrow >= 9.95 and wide <= 13.05, "width %.2f to %.2f" % [narrow, wide])
	check(gap >= want["gap"], "%s gap between parts %.1f" % [name, gap])
	check(inner >= want["inner"][0] and inner <= want["inner"][1], "%s hairpin inner radius %.1f" % [name, inner])
	# No kinks: the bend of the road changes a little at a time.
	for i in t.count:
		var jump := absf(t.curvature[(i + 1) % t.count] - t.curvature[i])
		check(jump < want["kink"], "%s kink at %.0f, %.3f" % [name, i * t.step, jump])
		check(absf(t.curvature[i]) < 1.0 / 11.0, "%s too tight at %.0f" % [name, i * t.step])
	for s in range(want["straight"][0], want["straight"][1] + 1, 2):
		var i := posmod(int(floorf(s / t.step)), t.count)
		near(t.pos[i].y, t.pos[0].y, 0.05, name + " start is flat")
	for s in range(want["straight"][0], want["straight"][1] + 1, 2):
		var i := posmod(int(floorf(s / t.step)), t.count)
		check(absf(t.curvature[i]) < 0.004, "%s start straight bends at %d" % [name, s])
		check(t.half_width[i] > 6.2, "%s start straight narrow at %d" % [name, s])
	note("%s: length %.1f m, height %.1f, grade %.1f %%, gap %.1f m, hairpin %.1f m"
			% [name, t.length, high - low, grade * 100.0, gap, inner])
	var tar := 0
	var changes := 0
	for i in t.count:
		tar += int(t.surface[i] == Track.TARMAC)
		changes += int(t.surface[i] != t.surface[(i + 1) % t.count])
	var share := float(tar) / t.count
	check(share >= want["tarmac"][0] and share <= want["tarmac"][1], "%s tarmac share %.2f" % [name, share])
	check(changes >= 2, "surface changes")


func test_ground_matches_road() -> void:
	for name: String in LIMITS:
		_ground_matches_road(name)


func _ground_matches_road(name: String) -> void:
	var t := _track(false, name)
	var worst := 0.0
	for i in t.count:
		for d: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var across := d * t.half_width[i]
			var p := t.pos[i] + t.right[i] * across
			worst = maxf(worst, absf(t.ground.height_at(p.x, p.z) - (p.y + across * tan(t.bank[i]))))
	check(worst < 0.03, "road height error %.3f" % worst)
	note("worst road height error %.1f mm" % (worst * 1000.0))


func test_no_steps_on_road() -> void:
	for name: String in LIMITS:
		_no_steps_on_road(name)


func _no_steps_on_road(name: String) -> void:
	var t := _track(false, name)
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
	# A metre apart, so a slope shows as a step of its own grade: the limit follows each track's steepest.
	check(worst <= LIMITS[name]["step"], "%s step between grid points %.3f" % [name, worst])
	var top := -INF
	for v in h:
		top = maxf(top, v)
	check(top > LIMITS[name]["hills"][0] and top < LIMITS[name]["hills"][1], "%s hills reach %.1f m" % [name, top])
	note("largest step %.1f cm at %s, highest hill %.1f m" % [worst * 100.0, where, top])


func test_surfaces() -> void:
	for name: String in LIMITS:
		_surfaces(name)


func _surfaces(name: String) -> void:
	var seen := {}
	for winter: bool in [false, true]:
		var t := _track(winter, name)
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
		# The canyon's short tarmac is the start straight, with no corner to put a curb on.
		check(seen.has(id) or (name == "canyon" and id == &"curb"), "%s surface %s present" % [name, id])


func test_curbs_inside_tight_tarmac() -> void:
	for name: String in LIMITS:
		_curbs_inside_tight_tarmac(name)


func _curbs_inside_tight_tarmac(name: String) -> void:
	var t := _track(false, name)
	var curbed := 0
	for i in t.count:
		if t.curb_left[i] == 1 or t.curb_right[i] == 1:
			curbed += 1
			check(t.surface[i] == Track.TARMAC, "curb off tarmac")
		if t.surface[i] == Track.TARMAC and t.curvature[i] > 1.0 / 40.0:
			check(t.curb_left[i] == 1, "tight left has no curb at %d" % i)
	check(curbed > 20 or name == "canyon", name + " curbs exist")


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
	for name: String in LIMITS:
		_locate(name)


func _locate(name: String) -> void:
	var t := _track(false, name)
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
	for name: String in LIMITS:
		_seam(name)


func _seam(name: String) -> void:
	var t := _track(false, name)
	for s: float in [t.length - 1.5, t.length - 0.01, 0.0, 0.01, 1.5]:
		for hint: int in [-1, 0, t.count - 1]:
			var got := t.locate(t.point(s, 3.0), hint)
			check(_apart(t, got.x, s) < 0.1 and got.x >= 0.0 and got.x < t.length, "seam s %.2f got %.2f" % [s, got.x])
			near(got.y, 3.0, 0.1, "seam d")
	near(t.point(t.length + 5.0, 0.0).distance_to(t.point(5.0, 0.0)), 0.0, 0.001, "s wraps")


func test_grid() -> void:
	for name: String in LIMITS:
		_grid(name)


func _grid(name: String) -> void:
	var t := _track(false, name)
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
	for name: String in LIMITS:
		await _car_rests_on_grid(name)


func _car_rests_on_grid(name: String) -> void:
	for winter: bool in [false, true]:
		var t := _track(winter, name)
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
		var season := name + (" winter" if winter else " summer")
		check(car.global_position.distance_to(from) < 0.02, season + " car creeps")
		check(car.linear_velocity.length() < 0.05, season + " car at rest")
		check(from.distance_to(t.grid_pose(0).origin) < 0.25, "%s car stays on its slot, %.2f m" % [season, from.distance_to(t.grid_pose(0).origin)])
		check(car.global_basis.y.dot(Vector3.UP) > 0.99, season + " car upright")
		for w in car.wheels:
			check(w.grounded, season + " wheel on the ground")
		car.queue_free()
