extends SceneTree
## Gameplay test runner.
##   godot --headless --path . -s tests/run.gd -- [filter] [--shots DIR]
## Runs every test_* method in tests/test_*.gd against a freshly booted world,
## writes tests/results/latest.json and exits nonzero on any failure.


## Collects every engine and script error. A runtime error aborts the test
## function and the awaiting runner resumes as if it returned, so without this
## a test that crashed halfway would report PASS.
class ErrorTrap extends Logger:
	var _mutex := Mutex.new()
	var _errors: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var where := "%s:%d (%s)" % [file, line, function]
		for bt in script_backtraces:
			if bt.get_frame_count() > 0:
				where = "%s:%d (%s)" % [bt.get_frame_file(0), bt.get_frame_line(0), bt.get_frame_function(0)]
				break
		var kind := "SCRIPT ERROR" if error_type == ERROR_TYPE_SCRIPT else "ERROR"
		var msg := "%s: %s at %s" % [kind, rationale if rationale != "" else code, where]
		_mutex.lock()
		_errors.append(msg)
		_mutex.unlock()

	## Returns the errors since the last call, repeats folded into a count.
	func take() -> Array[String]:
		_mutex.lock()
		var errs := _errors
		_errors = []
		_mutex.unlock()
		var counts := {}
		for e in errs:
			counts[e] = counts.get(e, 0) + 1
		var out: Array[String] = []
		for e in counts:
			out.append(e if counts[e] == 1 else "%s (x%d)" % [e, counts[e]])
		return out


var _trap := ErrorTrap.new()


func _initialize() -> void:
	OS.add_logger(_trap)
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var filter := ""
	var shots := ""
	var i := 0
	while i < args.size():
		if args[i] == "--shots":
			shots = args[i + 1]
			i += 1
		else:
			filter = args[i]
		i += 1
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	var results := []
	var failed := 0
	var t0 := Time.get_ticks_msec()
	for file in _test_files():
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			# A file that does not parse must fail the run, not vanish from it.
			failed += 1
			results.append({"test": file, "ok": false, "failures": ["test file failed to load or parse"], "notes": []})
			print("FAIL  %s  (does not load)" % file)
			continue
		for m in script.get_script_method_list():
			var name_: String = m["name"]
			if not name_.begins_with("test_") or (filter != "" and not (file + ":" + name_).contains(filter)):
				continue
			var h = load("res://tests/harness.gd").new(self)
			h.shots_dir = shots
			var suite = script.new()
			var start := Time.get_ticks_msec()
			await h.boot()
			await suite.call(name_, h)
			var frame_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			var mem_mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			await h.teardown()
			h.failures.append_array(h.unexpected(_trap.take()))
			var ok: bool = h.failures.is_empty()
			failed += 0 if ok else 1
			var r := {"test": file + ":" + name_, "ok": ok, "failures": h.failures, "notes": h.notes,
				"ms": Time.get_ticks_msec() - start, "process_ms": snappedf(frame_ms, 0.01), "static_mem_mb": snappedf(mem_mb, 0.1)}
			results.append(r)
			print("%s  %s  (%d ms)" % ["PASS" if ok else "FAIL", r["test"], r["ms"]])
			for f in h.failures:
				print("      - " + f)
			for n in h.notes:
				print("      · " + n)
	var summary := {"passed": results.size() - failed, "failed": failed, "total_ms": Time.get_ticks_msec() - t0, "results": results,
		"engine": Engine.get_version_info()["string"], "renderer": RenderingServer.get_current_rendering_driver_name()}
	DirAccess.make_dir_recursive_absolute("res://tests/results")
	var f := FileAccess.open("res://tests/results/latest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(summary, "\t"))
	f.close()
	print("\n%d passed, %d failed" % [summary["passed"], failed])
	quit(1 if failed > 0 or results.is_empty() else 0)


func _test_files() -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(f)
	out.sort()
	return out
