extends SceneTree

## Deterministic multi-run soak probe for slice2_smoke.gd (Eje E — E1 / E3).
## Runs N consecutive headless executions, detects any check that fails or flips
## across runs, and supports --runs <N>, --suite <name>, and --json.

const DEFAULT_RUNS: int = 15
const SMOKE: String = "res://tools/slice2_smoke.gd"


func _init() -> void:
	var cfg: Dictionary = _parse_args()
	var total_runs: int = int(cfg["runs"])
	var suite_filter: String = String(cfg["suite"])
	var json_mode: bool = bool(cfg["json"])

	var pass_runs: int = 0
	var fail_runs: int = 0
	var check_outcomes: Dictionary = {}
	var run_summaries: Array[Dictionary] = []

	for i: int in range(total_runs):
		var res: Dictionary = _execute_single_run(i + 1, total_runs, suite_filter, json_mode)
		run_summaries.append(res)
		if bool(res["ok"]):
			pass_runs += 1
		else:
			fail_runs += 1
		_record_outcomes(check_outcomes, res["failed_lines"])

	var flaky_checks: Array[String] = _collect_flaky_checks(check_outcomes, total_runs)
	var all_ok: bool = (fail_runs == 0) and flaky_checks.is_empty()
	_emit_final_report(
		total_runs, pass_runs, fail_runs, suite_filter, flaky_checks, run_summaries, json_mode
	)
	quit(0 if all_ok else 1)


func _parse_args() -> Dictionary:
	var runs: int = DEFAULT_RUNS
	var suite: String = ""
	var json_mode: bool = false
	var raw_args: PackedStringArray = OS.get_cmdline_user_args()
	if raw_args.is_empty():
		raw_args = OS.get_cmdline_args()
	var idx: int = 0
	while idx < raw_args.size():
		var arg: String = raw_args[idx]
		if arg == "--json":
			json_mode = true
		elif arg == "--runs" and idx + 1 < raw_args.size():
			runs = maxi(1, int(raw_args[idx + 1]))
			idx += 1
		elif arg.begins_with("--runs="):
			runs = maxi(1, int(arg.substr(7)))
		elif arg == "--suite" and idx + 1 < raw_args.size():
			suite = raw_args[idx + 1].strip_edges()
			idx += 1
		elif arg.begins_with("--suite="):
			suite = arg.substr(8).strip_edges()
		idx += 1
	return {"runs": runs, "suite": suite, "json": json_mode}


func _smoke_args(suite_filter: String) -> PackedStringArray:
	var project_path: String = ProjectSettings.globalize_path("res://")
	var args: PackedStringArray = PackedStringArray([
		"--path", project_path, "--headless", "--fixed-fps", "60", "--script", SMOKE
	])
	if not suite_filter.is_empty():
		args.append("--")
		args.append("--suite")
		args.append(suite_filter)
	return args


func _execute_single_run(run_idx: int, total_runs: int,
		suite_filter: String, quiet: bool) -> Dictionary:
	var args: PackedStringArray = _smoke_args(suite_filter)

	var output: Array = []
	var t0_ms: int = Time.get_ticks_msec()
	var exit_code: int = OS.execute(OS.get_executable_path(), args, output, true)
	var elapsed_ms: int = Time.get_ticks_msec() - t0_ms

	var stdout_text: String = String(output[0]) if not output.is_empty() else ""
	var parsed: Dictionary = _parse_smoke_output(stdout_text)
	var check_count: int = int(parsed["check_count"])
	var failed_lines: Array[String] = parsed["failed_lines"]
	var count_ok: bool = true
	if suite_filter.is_empty() and check_count > 0:
		count_ok = (check_count == int(load(SMOKE).EXPECTED_CHECKS))
	var ok: bool = (exit_code == 0) and failed_lines.is_empty() and count_ok

	if not quiet:
		var status_tag: String = "PASS" if ok else "FAIL"
		print(
			"[SOAK %d/%d] %s | checks=%d | exit=%d | %d ms"
			% [run_idx, total_runs, status_tag, check_count, exit_code, elapsed_ms]
		)
		if not ok:
			for failed_line in failed_lines:
				print("    %s" % failed_line)
	return {
		"run": run_idx,
		"ok": ok,
		"exit_code": exit_code,
		"check_count": check_count,
		"elapsed_ms": elapsed_ms,
		"failed_lines": failed_lines
	}


func _parse_smoke_output(text: String) -> Dictionary:
	var failed_lines: Array[String] = []
	var check_count: int = 0
	var lines: PackedStringArray = text.split("
", false)
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if not line.begins_with("OK") and (line.begins_with("FAIL") or line.begins_with("FALLO")):
			failed_lines.append(line)
		var extracted: int = _extract_check_total(line)
		if extracted > check_count:
			check_count = extracted
	return {"check_count": check_count, "failed_lines": failed_lines}


func _extract_check_total(line: String) -> int:
	if line.find("checks") < 0 and line.find("comprobaciones") < 0 and line.find("PASS") < 0:
		return 0
	var tokens: PackedStringArray = line.split(" ", false)
	for tok: String in tokens:
		var clean: String = tok.strip_edges().trim_suffix(",").trim_suffix(".")
		if clean.find("/") > 0:
			var parts: PackedStringArray = clean.split("/")
			if parts.size() == 2 and parts[1].is_valid_int():
				return int(parts[1])
		elif clean.is_valid_int():
			var val: int = int(clean)
			if val >= 10:
				return val
	return 0


func _record_outcomes(outcomes: Dictionary, failed_lines: Array) -> void:
	for item: Variant in failed_lines:
		var key: String = String(item)
		outcomes[key] = int(outcomes.get(key, 0)) + 1


func _collect_flaky_checks(outcomes: Dictionary, total_runs: int) -> Array[String]:
	var result: Array[String] = []
	for key: Variant in outcomes.keys():
		var label: String = String(key)
		var fail_count: int = int(outcomes[key])
		result.append("%s (failed %d/%d runs)" % [label, fail_count, total_runs])
	result.sort()
	return result


func _emit_final_report(
	total_runs: int,
	pass_runs: int,
	fail_runs: int,
	suite_filter: String,
	flaky_checks: Array[String],
	run_summaries: Array[Dictionary],
	json_mode: bool
) -> void:
	var max_ms: int = 0
	for entry: Dictionary in run_summaries:
		max_ms = maxi(max_ms, int(entry["elapsed_ms"]))
	if json_mode:
		var payload: Dictionary = {
			"runs": total_runs,
			"passed_runs": pass_runs,
			"failed_runs": fail_runs,
			"suite": suite_filter if not suite_filter.is_empty() else "all",
			"max_run_ms": max_ms,
			"flaky_checks": flaky_checks,
			"passed": (fail_runs == 0) and flaky_checks.is_empty()
		}
		print(JSON.stringify(payload))
		return
	print("=== SMOKE SOAK SUMMARY ===")
	print(
		"Runs: %d | Passed: %d | Failed: %d | Max duration: %d ms"
		% [total_runs, pass_runs, fail_runs, max_ms]
	)
	if flaky_checks.is_empty():
		print("Flaky checks: 0 (100% deterministic across all runs)")
	else:
		print("Flaky checks detected (%d):" % flaky_checks.size())
		for msg: String in flaky_checks:
			print("  - " + msg)
