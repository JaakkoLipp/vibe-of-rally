extends TestCase
## Which cars are open follows from the records alone.

const DIR := "user://test_unlocks"
const NEW: Array[StringName] = [&"wedge", &"lionne", &"pleiad", &"vierwerk"]
const OLD: Array[StringName] = [&"coupe", &"hatch", &"turbo"]


func _fresh(text := "") -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + f)
	if text != "":
		FileAccess.open(DIR + "/records.cfg", FileAccess.WRITE).store_string(text)
	Records.path = DIR + "/records.cfg"


func test_a_new_player_has_the_three_starters() -> void:
	_fresh()
	for car in OLD:
		check(Unlocks.is_open(car), "%s is open" % car)
		check(Unlocks.how(car) == "", "%s needs nothing" % car)
	for car in NEW:
		check(not Unlocks.is_open(car), "%s is locked" % car)
		check(Unlocks.how(car) != "", "%s says how" % car)


func test_a_podium_opens_the_wedge() -> void:
	_fresh()
	Records.submit_place(&"coast", true, 0, 4)
	check(not Unlocks.is_open(&"wedge"), "fourth is not enough")
	Records.submit_place(&"coast", true, 0, 3)
	check(Unlocks.is_open(&"wedge"), "third is")


func test_medals_on_all_tracks_open_the_lionne() -> void:
	_fresh()
	check(not Records.submit_medal(&"loop", Records.Medal.NONE), "no medal is not stored")
	check(Records.submit_medal(&"loop", Records.Medal.GOLD), "gold")
	check(not Records.submit_medal(&"loop", Records.Medal.BRONZE), "a worse one changes nothing")
	Records.submit_medal(&"coast", Records.Medal.BRONZE)
	check(not Unlocks.is_open(&"lionne"), "two of three")
	Records.submit_medal(&"canyon", Records.Medal.BRONZE)
	Records.path = Records.path
	check(Records.medal(&"loop") == Records.Medal.GOLD, "kept")
	check(Unlocks.is_open(&"lionne"), "three of three")


func test_cups_open_the_last_two() -> void:
	_fresh()
	Records.add_trophy(2)
	check(Unlocks.is_open(&"pleiad"), "a cup podium")
	check(not Unlocks.is_open(&"vierwerk"), "but no win")
	check(Records.cup_won() == -1, "none yet")
	Records.submit_cup_win(0)
	check(not Unlocks.is_open(&"vierwerk"), "Easy is not enough")
	Records.submit_cup_win(2)
	Records.submit_cup_win(0)
	Records.path = Records.path
	check(Records.cup_won() == 2, "the hardest one is kept")
	check(Unlocks.is_open(&"vierwerk"), "open")


func test_odd_values_open_nothing() -> void:
	for text: String in ['{"medal/loop": 9, "medal/coast": "gold", "medal/canyon": 1.5, "cup_won": 1e400, "trophies": -1}',
			'{"medal/loop": [1], "cup_won": 7, "place/loop/0/0": 0, "place/loop/0/1": "first"}', "nonsense"]:
		_fresh(text)
		for car in NEW:
			check(not Unlocks.is_open(car), "%s stays locked with %s" % [car, text])


func test_news_names_only_what_is_new() -> void:
	_fresh()
	Records.add_trophy(1)
	var before := Unlocks.locked()
	check(Unlocks.news(before) == "", "nothing happened")
	Records.submit_place(&"loop", false, 1, 1)
	check(Unlocks.news(before) == "New car: Lanza Cuneo", "one: %s" % Unlocks.news(before))
	Records.submit_cup_win(1)
	check(Unlocks.news(before) == "New cars: Lanza Cuneo, Vierwerk S5", "two: %s" % Unlocks.news(before))
	Records.path = DIR + "/more.cfg"
	DirAccess.remove_absolute(Records.path)
	Records.path = Records.path
	var all := Unlocks.locked()
	Records.submit_place(&"loop", false, 1, 1)
	Records.add_trophy(1)
	Records.submit_cup_win(2)
	check(Unlocks.news(all).split("\n").size() == 2, "three names take two lines: %s" % Unlocks.news(all))
