extends GameLab
## Every track in both seasons starts a race in the whole game.


func test_every_place_starts() -> void:
	await _open()
	for id in Settings.track_ids():
		for winter in [false, true]:
			Settings.track_id = id
			Settings.winter = winter
			await _start(Settings.Mode.RACE)
			await _to_green()
			check(world.track_id == id and world.winter == winter, "%s, winter %s" % [id, winter])
			await ticks(120 * 5)
			for i in range(1, 6):
				check(world.cars[i].speed > 3.0, "%s %s: opponent %d moves" % [id, winter, i])
			check(world.sign != null and world.notes.notes.size() > 3, "%s has pace notes" % id)
	await _close()
