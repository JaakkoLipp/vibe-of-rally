extends "res://tests/lib/new_cars_lab.gd"
## The unlockable cars on loop.


func test_summer() -> void:
	await _drive("loop", false)


func test_winter() -> void:
	await _drive("loop", true)
