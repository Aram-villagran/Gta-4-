extends RefCounted
## Cuentas e informe de stream_probe.gd: resumen de cada vuelta y veredicto 2B.
## Además del render vigila fugas: los nodos huérfanos no pueden crecer entre
## vueltas aunque el streaming cargue y descargue manzanas en cada una.

const MEMORY_TOLERANCE := 40.0
const P99_LIMIT := 16.7
const MAX_LIMIT := 33.0


static func lap_row(frames: PackedFloat64Array, process_sum: float,
		physics_sum: float) -> Dictionary:
	var count := frames.size()
	var divisor := maxf(float(count), 1.0)
	var sorted := frames.duplicate()
	sorted.sort()
	var total := 0.0
	for frame in frames:
		total += frame
	return {
		"medio": total / divisor,
		"p99": sorted[clampi(int(ceil(count * 0.99)) - 1, 0, count - 1)] if count > 0 else 0.0,
		"max": sorted[count - 1] if count > 0 else 0.0,
		"dibujos": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objetos": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"ram": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"nodos": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"huerfanos": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"proceso": process_sum / divisor,
		"fisica": physics_sum / divisor,
	}


static func line(row: Dictionary) -> String:
	return "vuelta %d | medio %.2f ms (%.0f fps) | p99 %.2f | máx %.2f | %d dibujos | %d objetos | VRAM %.0f MB | RAM %.0f MB | %d nodos | %d huérfanos | proceso %.2f ms | física %.2f ms | %d manzanas | %d apariciones" % [
		row["lap"], row["medio"], 1000.0 / maxf(float(row["medio"]), 0.001),
		row["p99"], row["max"], row["dibujos"], row["objetos"], row["vram"],
		row["ram"], row["nodos"], row["huerfanos"], row["proceso"], row["fisica"],
		row["manzanas"], row["apariciones"]]


static func verdict(rows: Array[Dictionary]) -> void:
	var stable := _memory_stable(rows)
	var all_ok := stable
	for row in rows:
		var ok := _frame_ok(row)
		all_ok = all_ok and ok
		print("%s vuelta %d | p99 %.2f ms (tope %.1f) | máx %.2f ms (tope %.0f) | apariciones %d" % [
			"CUMPLE   " if ok else "NO CUMPLE", row["lap"], row["p99"], P99_LIMIT,
			row["max"], MAX_LIMIT, row["apariciones"]])
		print("           %.0f m recorridos, %d manzanas | %d chunks nuevos, el más cercano a %.0f m | %d nuevos en el frustum" % [
			row["distancia"], row["manzanas"], row["nuevos"],
			-1.0 if float(row["dist_min"]) == INF else float(row["dist_min"]),
			row["frustum"]])
	print("== veredicto 2B: %s" % ("CUMPLE" if all_ok else "NO CUMPLE"))


static func _frame_ok(row: Dictionary) -> bool:
	return float(row["p99"]) <= P99_LIMIT and float(row["max"]) <= MAX_LIMIT \
		and int(row["apariciones"]) == 0


static func _memory_stable(rows: Array[Dictionary]) -> bool:
	var first := rows[0]
	var last := rows[rows.size() - 1]
	var ram := float(last["ram"]) - float(first["ram"])
	var vram := float(last["vram"]) - float(first["vram"])
	var orphans := int(last["huerfanos"]) - int(first["huerfanos"])
	var stable := ram <= MEMORY_TOLERANCE and vram <= MEMORY_TOLERANCE and orphans <= 0
	print("== memoria: vuelta %d − vuelta 1: RAM %+.1f MB | VRAM %+.1f MB (tope %.0f MB) | huérfanos %+d → %s" % [
		int(last["lap"]), ram, vram, MEMORY_TOLERANCE, orphans,
		"estable" if stable else "FALLO"])
	return stable
