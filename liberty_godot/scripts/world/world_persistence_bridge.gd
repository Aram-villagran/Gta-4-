class_name WorldPersistenceBridge
extends RefCounted

static func capture_runtime_snapshot(
	district_name: String,
	player_pos: Vector3,
	player_yaw: float,
	health: float,
	armor: float,
	cash: int,
	dispatch_code: int,
	contracts_done: int,
	garage_fleet: Array,
	contact_arcs: Dictionary
) -> Dictionary:
	return {
		"district": district_name,
		"player_pos": player_pos,
		"player_yaw": player_yaw,
		"health": health,
		"armor": armor,
		"cash": cash,
		"dispatch_code": dispatch_code,
		"contracts_done": contracts_done,
		"garage_fleet": garage_fleet,
		"contact_arcs": contact_arcs
	}

static func extract_player_position(payload: Dictionary) -> Vector3:
	var arr: Variant = payload.get("player_pos", [0.0, 0.18, 0.0])
	if arr is Array and arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3(0.0, 0.18, 0.0)

static func count_completed_contacts(payload: Dictionary) -> int:
	var arcs: Variant = payload.get("contact_arcs", {})
	if not (arcs is Dictionary):
		return 0
	var done := 0
	for k in arcs:
		var item: Variant = arcs[k]
		if item is Dictionary and bool(item.get("completed", false)):
			done += 1
	return done

static func save_live_session(
	manager: SaveSlotManager,
	slot: int,
	snapshot: Dictionary
) -> bool:
	if manager == null:
		return false
	return manager.save_slot(slot, snapshot)

static func restore_live_session(
	manager: SaveSlotManager,
	slot: int
) -> Dictionary:
	if manager == null:
		return {"ok": false, "error": "null_manager", "payload": {}}
	return manager.load_slot(slot)
