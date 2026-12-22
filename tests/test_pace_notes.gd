extends TestCase


## A road drawn like a turtle: ["go", metres] and ["turn", degrees (left positive), radius].
func _trace(legs: Array) -> Array:
	var at := Vector2.ZERO
	var heading := 0.0
	var points: Array[Vector2] = []
	for leg: Array in legs:
		if leg[0] == "go":
			var steps := ceili(float(leg[1]) / 8.0)
			for k in steps:
				points.append(at)
				at += Vector2.from_angle(heading) * (float(leg[1]) / steps)
		else:
			var angle := deg_to_rad(float(leg[1]))
			var radius := float(leg[2])
			var arc := absf(angle) * radius
			var steps := maxi(ceili(arc / 5.0), 4)
			for k in steps:
				points.append(at)
				# Half the turn, the chord, half the turn: ends exactly on the arc.
				at += Vector2.from_angle(heading + angle / steps * 0.5) * (2.0 * radius * sin(absf(angle) / steps * 0.5))
				heading += angle / steps
	return [points, at]


## Builds a closed track. The straights at `free` are stretched so the loop closes.
func _track(legs: Array, free: Array = [], winter := false, height := Callable()) -> Track:
	if not free.is_empty():
		var end: Vector2 = _trace(legs)[1]
		var headings: Array[Vector2] = []
		for f: int in free:
			var heading := 0.0
			for i in f:
				if legs[i][0] == "turn":
					heading += deg_to_rad(float(legs[i][1]))
			headings.append(Vector2.from_angle(heading))
		# end + a * u + b * v = 0
		var u := headings[0]
		var v := headings[1]
		var a := (-end).cross(v) / u.cross(v)
		var b := u.cross(-end) / u.cross(v)
		legs = legs.duplicate(true)
		legs[free[0]][1] += a
		legs[free[1]][1] += b
		check(legs[free[0]][1] > 5.0 and legs[free[1]][1] > 5.0, "test track closes: %s %s" % [legs[free[0]], legs[free[1]]])
	var traced := _trace(legs)
	check((traced[1] as Vector2).length() < 1.0, "test track closes, off by %.1f" % (traced[1] as Vector2).length())
	var def := TrackDef.new()
	def.title = "test"
	for p: Vector2 in traced[0]:
		# Left is positive: x forward, -z to the left.
		var y: float = height.call(p) if height.is_valid() else 0.0
		def.points.append(Vector3(p.x, y, -p.y))
		def.widths.append(11.0)
		def.banks.append(0.0)
	def.zones = [{"from": 0.0, "to": 1.0, "surface": &"tarmac"}]
	return Track.build(def, winter)


func _turns(p: PaceNotes) -> Array[Dictionary]:
	return p.notes.filter(func(n: Dictionary) -> bool: return n.kind == PaceNotes.Kind.TURN)


func _texts(notes: Array[Dictionary]) -> String:
	return " ".join(notes.map(func(n: Dictionary) -> String: return n.text))


func _oval(radius := 40.0) -> Track:
	return _track([["go", 200.0], ["turn", 180, radius], ["go", 200.0], ["turn", 180, radius]])


func test_oval() -> void:
	var p := PaceNotes.build(_oval())
	var turns := _turns(p)
	note(_texts(p.notes))
	check(p.notes.size() == 2 and turns.size() == 2, "two corners, no more: " + _texts(p.notes))
	for n in turns:
		check(n.side == 1 and String(n.text).begins_with("L"), "left")
		check(n.severity >= 2 and n.severity <= 4, "a 40 m U-turn: %d" % n.severity)
	# The second corner reaches the start line.
	near(float(turns[0].s), 200.0, 8.0, "first corner starts after the straight")
	near(fposmod(float(turns[1].end) - float(turns[1].s), 2.0 * (200.0 + PI * 40.0)), PI * 40.0, 16.0, "its length")


## The same oval begun in the middle of a corner: the note across the line stays one note.
func test_corner_across_the_line() -> void:
	var t := _track([["turn", 90, 40.0], ["go", 200.0], ["turn", 180, 40.0], ["go", 200.0], ["turn", 90, 40.0]])
	var p := PaceNotes.build(t)
	check(p.notes.size() == 2, "still two corners: " + _texts(p.notes))
	var across: Array = p.notes.filter(func(n: Dictionary) -> bool: return n.end < n.s)
	check(across.size() == 1, "one runs over the line")
	var seen := p.ahead(float(across[0].s) - 10.0, 1)[0]
	check(is_same(seen, across[0]), "called before it")
	near(seen.distance, 10.0, 0.1, "distance to it")
	var inside := p.ahead(2.0, 1)[0]
	var half := fposmod(float(across[0].end) - float(across[0].s), t.length) * 0.5
	if fposmod(2.0 - float(across[0].s), t.length) < half:
		check(is_same(inside, across[0]) and inside.distance == 0.0, "in it, over the line")


func test_hairpin_s_and_tightening() -> void:
	var t := _track([["go", 100.0], ["turn", 90, 40.0], ["go", 60.0],
			["turn", 180, 13.0], ["go", 80.0], ["turn", -180, 13.0], ["go", 60.0],
			# An S, then a left that tightens.
			["go", 40.0], ["turn", 60, 30.0], ["turn", -60, 30.0], ["go", 80.0],
			["turn", 90, 90.0], ["turn", 90, 30.0], ["go", 260.0], ["turn", 90, 40.0]], [0, 2])
	var p := PaceNotes.build(t)
	var turns := _turns(p)
	note(_texts(p.notes))
	var sides := "".join(turns.map(func(n: Dictionary) -> String: return "L" if n.side > 0 else "R"))
	check(sides == "LLRLRLL", "corners in order: " + sides)
	if turns.size() != 7:
		return
	check(turns[1].text == "L1 hairpin" and turns[2].text == "R1 hairpin", "hairpins: " + _texts(turns))
	check(turns[0].severity > 1 and turns[6].severity > 1, "open corners are not hairpins")
	check(turns[5].severity == 2 or turns[5].severity == 3, "tightening: named for the tight part, %d" % turns[5].severity)


func test_severity_follows_radius() -> void:
	var last := 0
	for radius: float in [14.0, 25.0, 45.0, 90.0, 160.0]:
		var turns := _turns(PaceNotes.build(_oval(radius)))
		check(turns.size() == 2, "corners at %d" % radius)
		if turns.is_empty():
			return
		check(turns[0].severity >= last, "wider is never tighter: %d at %d" % [turns[0].severity, radius])
		last = turns[0].severity
	check(last >= 5, "a 160 m bend is nearly flat: %d" % last)
	check(_turns(PaceNotes.build(_oval(14.0)))[0].severity == 1, "14 m U-turn is a hairpin")
	check(_turns(PaceNotes.build(_oval(320.0))).is_empty(), "a 320 m bend is flat out: no word")


func test_circle() -> void:
	var p := PaceNotes.build(_track([["turn", 360, 50.0]]))
	check(p.notes.size() == 1 and p.notes[0].side == 1, "one endless corner: " + _texts(p.notes))
	check(p.ahead(100.0).size() == 1, "asking for two gives the one")


func test_crest() -> void:
	# A sharp brow half way down the first straight.
	var hill := func(p: Vector2) -> float:
		return 0.0 if absf(p.y) > 1.0 else maxf(0.0, 4.0 - absf(p.x - 200.0) * 0.1)
	var t := _track([["go", 320.0], ["turn", 180, 40.0], ["go", 320.0], ["turn", 180, 40.0]], [], false, hill)
	var p := PaceNotes.build(t)
	var crests: Array = p.notes.filter(func(n: Dictionary) -> bool: return n.kind == PaceNotes.Kind.CREST)
	check(crests.size() == 1, "one crest: " + _texts(p.notes))
	if crests.size() == 1:
		near(float(crests[0].s), 195.0, 15.0, "at the top")
		check(crests[0].text == "Crest" and crests[0].severity == 0, "labelled")


func test_kettle_loop() -> void:
	var def: TrackDef = load("res://data/tracks/loop.tres")
	var t := Track.build(def, false)
	var p := PaceNotes.build(t)
	note("; ".join(p.notes.map(func(n: Dictionary) -> String: return "%d %s" % [n.s, n.text])))
	var turns := _turns(p)
	check(turns.size() >= 6 and turns.size() <= 12, "a sensible number of corners: %d" % turns.size())
	check(turns.any(func(n: Dictionary) -> bool: return n.text == "L1 hairpin"), "the hairpin")
	var surfaces: Array = p.notes.filter(func(n: Dictionary) -> bool: return n.kind == PaceNotes.Kind.SURFACE)
	check(surfaces.size() == 2 and surfaces[0].text == "Gravel" and surfaces[1].text == "Tarmac", "surface changes")
	near(float(surfaces[0].s), 0.3622 * t.length, t.step + 0.1, "gravel starts")
	# Every tight bit of road is inside a note.
	for i in t.count:
		if absf(t.curvature[i]) > 1.0 / 35.0:
			var s := i * t.step
			check(turns.any(func(n: Dictionary) -> bool:
				return n.side == int(signf(t.curvature[i])) \
						and fposmod(s - float(n.s), t.length) <= fposmod(float(n.end) - float(n.s), t.length) + 4.0),
					"corner at %d m has a note" % s)
	for i in range(1, p.notes.size()):
		check(p.notes[i].s >= p.notes[i - 1].s, "sorted")
	# Winter is all snow: the corners keep their numbers, no surface calls.
	var snowy := PaceNotes.build(Track.build(def, true))
	check(_texts(_turns(snowy)) == _texts(turns), "winter: " + _texts(snowy.notes))
	check(snowy.notes.all(func(n: Dictionary) -> bool: return n.kind != PaceNotes.Kind.SURFACE), "no surface in snow")


func test_ahead() -> void:
	var t := _oval()
	var p := PaceNotes.build(t)
	var a := p.notes[0]
	var b := p.notes[1]
	var mid := float(a.s) + (float(a.end) - float(a.s)) * 0.5
	var got := p.ahead(50.0)
	check(is_same(got[0], a) and is_same(got[1], b), "next two")
	near(got[0].distance, float(a.s) - 50.0, 0.01, "distance")
	check(got[1].distance > got[0].distance, "further")
	got = p.ahead(mid - 2.0)
	check(is_same(got[0], a) and got[0].distance == 0.0, "still there before its middle")
	got = p.ahead(mid + 2.0)
	check(is_same(got[0], b) and is_same(got[1], a), "gone past its middle")
	near(got[1].distance, t.length - mid - 2.0 + float(a.s), 0.01, "round the lap")
	# Past the last middle: round to the first.
	got = p.ahead(t.length - 1.0)
	check(is_same(got[0], a), "wraps")
	near(got[0].distance, float(a.s) + 1.0, 0.01, "over the line")
	var again := p.ahead(t.length * 3.0 + 50.0)
	check(is_same(again, got), "same array every call")
	near(again[0].distance, float(a.s) - 50.0, 0.01, "s past the lap")
	var bare := p.ahead(-10.0, 1)
	check(bare.size() == 1 and is_same(bare[0], a), "count and negative s")
