class_name SaveSlotSerializer
extends RefCounted

const Map := preload("res://scripts/corridor/corridor_map.gd")

## 1 = mapa anterior: sus coordenadas no existen en el corredor y se rechaza sin tocarla.
const SCHEMA_VERSION := 2
const MAX_SLOTS := 3
const HASH_SALT := "LIBERTY_MX_SAVE_V1_2026"
const MAX_GARAGE_VEHICLES := 8

## Cuatro decimales y sin cero negativo: un valor que cambiara al pasar por
## JSON rompería la firma y dejaría la partida ilegible.
static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return snappedf(value, 0.0001) + 0.0

static func sanitize_slot(slot: int) -> int:
	return clampi(slot, 0, MAX_SLOTS - 1)

static func sanitize_vec3_array(raw_pos: Variant) -> Array[float]:
	var x := 0.0
	var y := 0.18
	var z := 0.0
	if raw_pos is Vector3:
		x = sanitize_float(raw_pos.x, 0.0)
		y = sanitize_float(raw_pos.y, 0.18)
		z = sanitize_float(raw_pos.z, 0.0)
	elif raw_pos is Array and raw_pos.size() >= 3:
		x = sanitize_float(float(raw_pos[0]), 0.0)
		y = sanitize_float(float(raw_pos[1]), 0.18)
		z = sanitize_float(float(raw_pos[2]), 0.0)
	return [clampf(x, -Map.X_LIMIT, Map.X_LIMIT), clampf(y, -5.0, 120.0),
		clampf(z, Map.Z_NORTH, Map.Z_SOUTH)]

static func sanitize_garage_list(raw_list: Variant) -> Array[Dictionary]:
	var clean: Array[Dictionary] = []
	if not (raw_list is Array):
		return clean
	var limit := mini(raw_list.size(), MAX_GARAGE_VEHICLES)
	for i in range(limit):
		var item: Variant = raw_list[i]
		if not (item is Dictionary):
			continue
		clean.append({
			"archetype": clampi(int(item.get("archetype", 0)), 0, 5),  # 5 = sedán propio
			"color_idx": clampi(int(item.get("color_idx", 0)), 0, 15),
			"armor_level": clampi(int(item.get("armor_level", 0)), 0, 3),
			"engine_level": clampi(int(item.get("engine_level", 0)), 0, 3),
			"hp_ratio": clampf(sanitize_float(float(item.get("hp_ratio", 1.0)), 1.0), 0.05, 1.0)
		})
	return clean

static func sanitize_contact_arcs(raw_arcs: Variant) -> Dictionary:
	var clean: Dictionary = {}
	if not (raw_arcs is Dictionary):
		return clean
	var keys: Array = raw_arcs.keys()
	keys.sort()
	for k in keys:
		var key_str := str(k)
		var entry: Variant = raw_arcs[k]
		if entry is Dictionary:
			clean[key_str] = {
				"stage": clampi(int(entry.get("stage", 0)), 0, 10),
				"reputation": clampi(int(entry.get("reputation", 0)), 0, 100),
				"completed": bool(entry.get("completed", false))
			}
	return clean

static func build_clean_payload(slot: int, raw: Dictionary) -> Dictionary:
	var s := sanitize_slot(slot)
	return {
		"schema_version": SCHEMA_VERSION,
		"slot_index": s,
		"district": str(raw.get("district", "chihuahua")),
		"player_pos": sanitize_vec3_array(raw.get("player_pos", Vector3(0.0, 0.18, 0.0))),
		"player_yaw": sanitize_float(float(raw.get("player_yaw", 0.0)), 0.0),
		"health": clampf(sanitize_float(float(raw.get("health", 100.0)), 100.0), 1.0, 100.0),
		"armor": clampf(sanitize_float(float(raw.get("armor", 0.0)), 0.0), 0.0, 100.0),
		"cash": maxi(0, int(raw.get("cash", 500))),
		"dispatch_code": clampi(int(raw.get("dispatch_code", 0)), 0, 6),
		"contracts_done": maxi(0, int(raw.get("contracts_done", 0))),
		"garage_fleet": sanitize_garage_list(raw.get("garage_fleet", [])),
		"contact_arcs": sanitize_contact_arcs(raw.get("contact_arcs", {}))
	}

static func compute_sha256(canonical_payload_json: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((HASH_SALT + "|" + canonical_payload_json).to_utf8_buffer())
	return ctx.finish().hex_encode()

static func pack_envelope(slot: int, raw_state: Dictionary) -> String:
	var payload := build_clean_payload(slot, raw_state)
	var payload_json := JSON.stringify(payload, "", true)
	var digest := compute_sha256(payload_json)
	var envelope := {
		"schema_version": SCHEMA_VERSION,
		"sha256": digest,
		"payload": payload
	}
	return JSON.stringify(envelope, "	", true)

static func unpack_and_verify(raw_text: String) -> Dictionary:
	if raw_text.strip_edges().is_empty():
		return {"ok": false, "error": "empty_file", "payload": {}}
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return {"ok": false, "error": "malformed_json", "payload": {}}
	var env: Dictionary = parsed
	var version := int(env.get("schema_version", -1))
	if version != SCHEMA_VERSION:
		var old := version > 0 and version < SCHEMA_VERSION
		return {"ok": false, "error": "old_map" if old else "schema_mismatch", "payload": {}}
	var raw_payload: Variant = env.get("payload", null)
	if not (raw_payload is Dictionary):
		return {"ok": false, "error": "missing_payload", "payload": {}}
	var slot := int(raw_payload.get("slot_index", 0))
	var clean := build_clean_payload(slot, raw_payload)
	var canonical := JSON.stringify(clean, "", true)
	var expected := compute_sha256(canonical)
	var actual := str(env.get("sha256", ""))
	if actual.is_empty() or actual != expected:
		return {"ok": false, "error": "sha256_mismatch", "payload": {}}
	return {"ok": true, "error": "", "payload": clean}
