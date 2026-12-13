## Headless test runner:  godot --headless --script res://tests/run_tests.gd [-- filter]
## Runs every test_* method in tests/test_*.gd and exits non-zero on failure.
extends SceneTree


func _init() -> void:
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files: Array[String] = []
	var dir := DirAccess.open("res://tests")
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	var passed := 0
	var failed := 0
	var start := Time.get_ticks_msec()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null:
			print("FAIL could not load ", f)
			failed += 1
			continue
		var methods: Array[String] = []
		for m in script.get_script_method_list():
			var n: String = m.name
			if n.begins_with("test_") and not (n in methods):
				methods.append(n)
		for n in methods:
			var label := f.get_basename() + "::" + n
			if filter != "" and not (filter in label):
				continue
			var t: TestCase = script.new()
			t.current = label
			var t0 := Time.get_ticks_msec()
			t.call(n)
			var ms := Time.get_ticks_msec() - t0
			if t.failures.is_empty():
				passed += 1
				print("  ok   %s (%d ms)" % [label, ms])
			else:
				failed += 1
				print("  FAIL %s" % label)
				for msg in t.failures:
					print("       ", msg)
	print("%d passed, %d failed in %.1f s" % [passed, failed, (Time.get_ticks_msec() - start) / 1000.0])
	quit(1 if failed > 0 else 0)
