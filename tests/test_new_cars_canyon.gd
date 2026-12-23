extends "res://tests/lib/new_cars_lab.gd"
## The unlockable cars on canyon.


func test_summer() -> void:
	await _drive("canyon", false)


func test_winter() -> void:
	await _drive("canyon", true)
