extends TestCase

const PATH := "user://test_cup/cup.cfg"
const A := "Maren Holt"
const B := "Rhys Pellow"
const C := "Ines Caldeira"
const D := "Tomasz Brzeg"
const E := "Veikko Salmela"


func _cup() -> Cup:
	Cup.path = PATH
	Cup.clear_saved()
	var cup := Cup.new()
	cup.start(&"hatch", 2)
	return cup


func _order(cup: Cup) -> Array:
	return cup.standings().map(func(r: Dictionary) -> String: return r.name)


func _row(cup: Cup, who: String) -> Dictionary:
	for r in cup.standings():
		if r.name == who:
			return r
	return {}


func test_events_and_points() -> void:
	var cup := _cup()
	check(Cup.EVENTS.map(func(e: Dictionary) -> String: return "%s%s" % [e.track, e.winter]) ==
			["loopfalse", "coastfalse", "canyonfalse", "looptrue"], "the four events")
	check(cup.standings().size() == 6, "six in the table")
	for name: String in ["You", A, B, C, D, E]:
		check(not _row(cup, name).is_empty(), "%s is in" % name)
	for k in 4:
		check(not cup.is_over() and cup.event_index == k, "event %d" % k)
		check(cup.event() == Cup.EVENTS[k], "event data")
		cup.finish_event(["You", A, B, C, D, E])
	check(cup.is_over(), "over")
	cup.finish_event([E, D, C, B, A, "You"])
	check(cup.event_index == 4, "no fifth race")
	check(cup.event() == Cup.EVENTS[3], "still an event to show")
	var table := cup.standings()
	check(table[0].name == "You" and table[0].points == 40 and table[0].position == 1, "winner")
	check(table[5].name == E and table[5].points == 12 and table[5].position == 6, "last")


func test_tie_goes_to_best_finish() -> void:
	var cup := _cup()
	# A: 10 + 4 = 14. B: 8 + 6 = 14. A has a win.
	cup.finish_event([A, B, "You", C, D, E])
	cup.finish_event(["You", C, B, D, A, E])
	check(_row(cup, A).points == 14 and _row(cup, B).points == 14, "level on points")
	check(_row(cup, A).position < _row(cup, B).position, "the win counts")


func test_tie_goes_to_latest_event() -> void:
	for first: bool in [true, false]:
		var cup := _cup()
		var x := [A, B, "You", C, D, E]
		var y := [B, A, "You", C, D, E]
		cup.finish_event(x if first else y)
		cup.finish_event(y if first else x)
		check(_order(cup)[0] == (B if first else A), "winner of the last race leads")


func test_strange_names() -> void:
	var cup := _cup()
	cup.finish_event(["Nobody", "You", "You", "", A])
	check(_row(cup, "You").points == 8, "second place, once: %d" % _row(cup, "You").points)
	check(_row(cup, A).points == 4, "fifth")
	check(_row(cup, B).points == 0, "missing scores nothing")
	cup.finish_event([])
	cup.finish_event(["a", "b", "c", "d", "e", "f", "g", "You"])
	check(cup.standings().size() == 6 and cup.event_index == 3, "still sound")
	check(_row(cup, "You").points == 8, "eighth is no points")


func test_save_and_load() -> void:
	var cup := _cup()
	check(Cup.load_saved() == null, "none yet")
	cup.finish_event([B, "You", A, E, C, D])
	cup.finish_event(["You", "stranger", D, B])
	cup.save()
	var back := Cup.load_saved()
	check(back != null, "loads")
	check(back.car_id == &"hatch" and back.level == 2 and back.event_index == 2, "where we were")
	check(back.standings() == cup.standings(), "same table")
	Cup.clear_saved()
	check(Cup.load_saved() == null, "cleared")
	Cup.clear_saved()


func test_bad_files() -> void:
	var cup := _cup()
	cup.finish_event([B, "You"])
	cup.save()
	var good := FileAccess.get_file_as_string(PATH)
	for text: String in ["", good.left(good.length() / 2), "null", "[1]", "{}", "Object(Node)",
			good.replace("hatch", "tank"), good.replace('"level":2', '"level":7'),
			good.replace('"level":2', '"level":"2"'), good.replace('"version":1', '"version":9'),
			good.replace('"You"', "5"), good.replace('"results":[', '"results":[3,'),
			'{"version":1,"car":"coupe","level":1,"results":[[],[],[],[],[]]}']:
		check(text != good, "the case changes the file")
		var f := FileAccess.open(PATH, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		check(Cup.load_saved() == null, "refused: " + text.left(60))
