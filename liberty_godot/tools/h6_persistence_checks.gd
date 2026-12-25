class_name H6PersistenceChecks
extends RefCounted

const TEST_SAVE_DIR := "user://test_h6_saves"

static func run_all() -> Array[String]:
	var failures: Array[String] = []
	var mgr := SaveSlotManager.new()
	mgr.base_dir = TEST_SAVE_DIR
	_cleanup_all_slots(mgr)
	_check_three_slots_and_contacts_roundtrip(mgr, failures)
	_check_tamper_detection_and_bak_recovery(mgr, failures)
	_check_schema_mismatch_and_nan_sanitization(mgr, failures)
	_check_signature_survives_json(failures)
	_cleanup_all_slots(mgr)
	mgr.free()
	return failures

static func _cleanup_all_slots(mgr: SaveSlotManager) -> void:
	for s in range(SaveSlotSerializer.MAX_SLOTS):
		mgr.delete_slot(s)

static func _sample_snapshot(cash_val: int, stage_nacho: int) -> Dictionary:
	var garage := [
		{"archetype": 3, "color_idx": 2, "armor_level": 2, "engine_level": 3, "hp_ratio": 0.95},
		{"archetype": 1, "color_idx": 5, "armor_level": 1, "engine_level": 1, "hp_ratio": 1.0}
	]
	var arcs := {
		"nacho": {"stage": stage_nacho, "reputation": 65, "completed": stage_nacho >= 3},
		"comerciante": {"stage": 1, "reputation": 25, "completed": false},
		"muelle": {"stage": 0, "reputation": 0, "completed": false},
		"corredor": {"stage": 2, "reputation": 50, "completed": false}
	}
	return WorldPersistenceBridge.capture_runtime_snapshot(
		"Industrial", Vector3(125.0, 0.18, 325.0), 1.57, 88.0, 50.0, cash_val, 0, 4, garage, arcs
	)

static func _check_three_slots_and_contacts_roundtrip(
	mgr: SaveSlotManager,
	failures: Array[String]
) -> void:
	for s in range(3):
		var snap := _sample_snapshot(1200 + s * 500, s + 1)
		if not WorldPersistenceBridge.save_live_session(mgr, s, snap):
			failures.append("FALLO guardado en slot %d" % s)
	var summaries := mgr.list_slot_summaries()
	if summaries.size() != 3 or int(summaries[2].get("cash", 0)) != 2200:
		failures.append("FALLO resumen de los 3 slots")
	var loaded := WorldPersistenceBridge.restore_live_session(mgr, 2)
	if not bool(loaded.get("ok", false)):
		failures.append("FALLO carga slot 2")
		return
	var payload: Dictionary = loaded["payload"]
	if WorldPersistenceBridge.count_completed_contacts(payload) != 1:
		failures.append("FALLO persistencia progreso de contactos")
	var fleet: Array = payload.get("garage_fleet", [])
	if fleet.size() != 2 or int(fleet[0].get("archetype", -1)) != 3:
		failures.append("FALLO persistencia de vehiculos en garaje")

static func _check_tamper_detection_and_bak_recovery(
	mgr: SaveSlotManager,
	failures: Array[String]
) -> void:
	var v1 := _sample_snapshot(1500, 1)
	var v2 := _sample_snapshot(3400, 2)
	mgr.save_slot(1, v1)
	mgr.save_slot(1, v2)
	var pri_path := mgr.slot_path(1)
	var f_read := FileAccess.open(pri_path, FileAccess.READ)
	var raw := f_read.get_as_text()
	f_read.close()
	var tampered := raw.replace("3400", "999999")
	var f_write := FileAccess.open(pri_path, FileAccess.WRITE)
	f_write.store_string(tampered)
	f_write.close()
	var recovered := mgr.load_slot(1)
	if not bool(recovered.get("ok", false)) or not bool(recovered.get("recovered_from_backup", false)):
		failures.append("FALLO recuperacion automatica desde .bak tras alteracion SHA-256")
	var payload: Dictionary = recovered.get("payload", {})
	if int(payload.get("cash", 0)) != 1500:
		failures.append("FALLO datos recuperados de .bak no coinciden con respaldo sano")

static func _check_schema_mismatch_and_nan_sanitization(
	mgr: SaveSlotManager,
	failures: Array[String]
) -> void:
	var bad_schema := '{"schema_version": 999, "sha256": "abc", "payload": {}}'
	var check := SaveSlotSerializer.unpack_and_verify(bad_schema)
	if bool(check.get("ok", true)) or str(check.get("error", "")) != "schema_mismatch":
		failures.append("FALLO rechazo de schema_version incompatible")
	var nan_snap := {"player_pos": Vector3(NAN, INF, -NAN), "cash": -500, "dispatch_code": 99}
	if not mgr.save_slot(0, nan_snap):
		failures.append("FALLO guardado con sanitizacion NAN/INF")
	var loaded := mgr.load_slot(0)
	var pos := WorldPersistenceBridge.extract_player_position(loaded.get("payload", {}))
	if is_nan(pos.x) or is_inf(pos.y) or int(loaded["payload"]["cash"]) != 0:
		failures.append("FALLO sanitizacion de valores extremos al recargar")

## Un cero negativo o el redondeo del JSON no pueden invalidar la firma.
static func _check_signature_survives_json(failures: Array[String]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var rejected := 0
	for i in 5000:
		var yaw := -0.0 if i == 0 else rng.randf_range(-PI, PI)
		var at := Vector3(rng.randf_range(-450.0, 550.0), -0.0, rng.randf_range(-500.0, 550.0))
		var text := SaveSlotSerializer.pack_envelope(0, {"player_yaw": yaw, "player_pos": at, "health": absf(at.x) * 0.1})
		if not bool(SaveSlotSerializer.unpack_and_verify(text)["ok"]):
			rejected += 1
	if rejected > 0:
		failures.append("FALLO %d de 5000 partidas ilegibles tras pasar por JSON" % rejected)
