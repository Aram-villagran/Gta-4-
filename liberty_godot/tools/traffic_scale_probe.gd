extends SceneTree

## Headless scalability probe for traffic indexing, signal approach registry,
## and LOD tier assignment across N = 10, 40, 100, 200 vehicles (Audit Eje D).

const SAMPLE_COUNTS: Array[int] = [10, 40, 100, 200]
const TICKS_PER_SAMPLE: int = 120


func _init() -> void:
	var results: Array[Dictionary] = []
	for count: int in SAMPLE_COUNTS:
		var metrics: Dictionary = _run_scale_step(count)
		results.append(metrics)
		print(
			"[TrafficScaleProbe] N=%d avg_tick_us=%.2f full=%d simp=%d" % [
				count,
				float(metrics["avg_tick_us"]),
				int(metrics["last_full"]),
				int(metrics["last_simp"]),
			]
		)
	var summary: Dictionary = {
		"probe": "traffic_scale",
		"ticks_per_sample": TICKS_PER_SAMPLE,
		"samples": results,
	}
	print("PERF_JSON:" + JSON.stringify(summary))
	quit(0)


func _run_scale_step(vehicle_count: int) -> Dictionary:
	var index: LaneLeaderIndex = LaneLeaderIndex.new()
	var registry: IntersectionApproachRegistry = IntersectionApproachRegistry.new()
	var lod: TrafficLodTierSolver = TrafficLodTierSolver.new()
	index.reserve(vehicle_count)

	var total_usec: int = 0
	for tick: int in range(TICKS_PER_SAMPLE):
		var t0: int = Time.get_ticks_usec()
		_simulate_single_tick(index, registry, lod, vehicle_count, tick)
		total_usec += Time.get_ticks_usec() - t0

	var avg_us: float = float(total_usec) / float(TICKS_PER_SAMPLE)
	return {
		"n": vehicle_count,
		"avg_tick_us": snappedf(avg_us, 0.01),
		"last_full": lod.get_used_full(),
		"last_simp": lod.get_used_simplified(),
	}


func _simulate_single_tick(
	index: LaneLeaderIndex,
	registry: IntersectionApproachRegistry,
	lod: TrafficLodTierSolver,
	vehicle_count: int,
	tick: int
) -> void:
	index.begin_frame(vehicle_count)
	registry.begin_tick()
	lod.begin_frame(40, 60)
	var shift: float = float(tick) * 0.25
	for i: int in range(vehicle_count):
		var lane: int = i % 8
		var s_pos: float = fmod(float(i) * 14.5 + shift, 400.0)
		index.set_entry(i, lane, s_pos)
		var dist: float = 12.0 + float(i) * 1.4
		var tier: int = lod.evaluate_tier(dist, TrafficLodTierSolver.Tier.SIMPLIFIED, false)
		if tier == TrafficLodTierSolver.Tier.FULL and s_pos > 340.0:
			registry.register_approach(i, lane % 2)
	index.build(400.0)
	registry.step(0.0166667)
