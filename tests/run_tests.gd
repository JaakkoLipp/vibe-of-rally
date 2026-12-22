extends SceneTree
## Headless test runner. See README. Pass file name parts after "--" to filter.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var filters := OS.get_cmdline_user_args()
	var files: PackedStringArray = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			if filters.is_empty() or Array(filters).any(func(x: String) -> bool: return x in f):
				files.append(f)
	files.sort()
	var failed := 0
	var passed := 0
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL  %s does not load" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var method: String = m["name"]
			if not method.begins_with("test_"):
				continue
			var case: TestCase = script.new()
			case.tree = self
			var start := Time.get_ticks_msec()
			@warning_ignore("redundant_await")
			await case.call(method)
			var ms := Time.get_ticks_msec() - start
			if case.checks == 0:
				case.failures.append("made no checks")
			var ok := case.failures.is_empty()
			print("%s  %s.%s (%d ms)" % ["ok  " if ok else "FAIL", f.get_basename(), method, ms])
			for n in case.notes:
				print("        ", n)
			for e in case.failures:
				print("      ! ", e)
			if ok:
				passed += 1
			else:
				failed += 1
	print("\n%d passed, %d failed" % [passed, failed])
	# The mixer lets go of stopped sounds in its own time. Quitting sooner reports them as leaked.
	for i in 5:
		OS.delay_msec(40)
		await process_frame
	quit(1 if failed > 0 or passed == 0 else 0)
