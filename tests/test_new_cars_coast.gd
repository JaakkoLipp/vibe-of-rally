extends "res://tests/lib/new_cars_lab.gd"
## The unlockable cars on coast.


func test_summer() -> void:
	await _drive("coast", false)


func test_winter() -> void:
	await _drive("coast", true)
