class_name TestCase
extends RefCounted
## Base for test files. Every method named test_* runs. Tests may await.

var tree: SceneTree
var failures: PackedStringArray = []
var checks := 0
var notes: PackedStringArray = []


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)


func near(value: float, expected: float, tolerance: float, what: String) -> void:
	check(absf(value - expected) <= tolerance,
			"%s: got %.4f, expected %.4f +/- %.4f" % [what, value, expected, tolerance])


func note(text: String) -> void:
	notes.append(text)


func ticks(count: int) -> void:
	for i in count:
		await tree.physics_frame
