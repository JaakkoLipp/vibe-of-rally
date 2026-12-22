## Four laps of snow for six cars. The race helpers live in test_race.gd.
extends TestCase


func test_race_winter() -> void:
	var races: TestCase = load("res://tests/test_race.gd").new()
	races.tree = tree
	await races._full_race(true)
	checks += races.checks
	failures.append_array(races.failures)
	notes.append_array(races.notes)
