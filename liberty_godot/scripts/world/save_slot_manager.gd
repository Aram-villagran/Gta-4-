class_name SaveSlotManager
extends Node

@export var base_dir: String = "user://saves"

var active_slot: int = 0
var last_error: String = ""
## Contratos cobrados en esta partida. Viaja en el guardado.
var contracts_done: int = 0
## false = las tres ranuras ya tenían partida al arrancar: no se escribe en
## ninguna hasta que el jugador elija una, para no pisar un guardado viejo.
var bound: bool = false

func _ready() -> void:
	claim_free_slot()

## Una ranura con archivo dañado cuenta como ocupada: aún puede rescatarse a mano.
func claim_free_slot() -> void:
	bound = false
	for s in range(SaveSlotSerializer.MAX_SLOTS):
		if not FileAccess.file_exists(slot_path(s)) and not FileAccess.file_exists(backup_path(s)):
			active_slot = s
			bound = true
			return

func slot_path(slot: int) -> String:
	var s := SaveSlotSerializer.sanitize_slot(slot)
	return "%s/slot_%d.json" % [base_dir, s]

func backup_path(slot: int) -> String:
	return "%s.bak" % slot_path(slot)

func temp_path(slot: int) -> String:
	return "%s.tmp" % slot_path(slot)

func _ensure_save_dir() -> bool:
	var abs_dir := ProjectSettings.globalize_path(base_dir)
	var err := DirAccess.make_dir_recursive_absolute(abs_dir)
	return err == OK or err == ERR_ALREADY_EXISTS

func _read_text_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var txt := f.get_as_text()
	f.close()
	return txt

func _write_text_file(path: String, content: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(content)
	f.flush()
	f.close()
	return true

## false = no se pudo poner a salvo lo que hay, y entonces no se debe sobrescribir.
func _rotate_valid_primary_to_backup(slot: int) -> bool:
	var primary := slot_path(slot)
	var existing := _read_text_file(primary)
	if existing.is_empty():
		return true
	var check := SaveSlotSerializer.unpack_and_verify(existing)
	if bool(check.get("ok", false)):
		return _write_text_file(backup_path(slot), existing)
	if check["error"] == "old_map":
		# Se aparta con otro nombre: guardar encima no debe destruir la partida anterior.
		return _write_text_file("%s.mapa_anterior" % primary, existing)
	return true

func save_slot(slot: int, raw_state: Dictionary) -> bool:
	var s := SaveSlotSerializer.sanitize_slot(slot)
	if not _ensure_save_dir():
		last_error = "mkdir_failed"
		return false
	var encoded := SaveSlotSerializer.pack_envelope(s, raw_state)
	var tmp := temp_path(s)
	if not _write_text_file(tmp, encoded):
		last_error = "tmp_write_failed"
		return false
	if not _rotate_valid_primary_to_backup(s):
		last_error = "backup_failed"
		return false
	var primary := slot_path(s)
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_pri := ProjectSettings.globalize_path(primary)
	if FileAccess.file_exists(primary):
		DirAccess.remove_absolute(abs_pri)
	var ren := DirAccess.rename_absolute(abs_tmp, abs_pri)
	if ren != OK:
		last_error = "rename_failed"
		return false
	active_slot = s
	bound = true
	last_error = ""
	return true

func load_slot(slot: int) -> Dictionary:
	var s := SaveSlotSerializer.sanitize_slot(slot)
	var primary_txt := _read_text_file(slot_path(s))
	var res := SaveSlotSerializer.unpack_and_verify(primary_txt)
	if bool(res.get("ok", false)):
		active_slot = s
		bound = true
		last_error = ""
		res["recovered_from_backup"] = false
		return res
	var bak_txt := _read_text_file(backup_path(s))
	var bak_res := SaveSlotSerializer.unpack_and_verify(bak_txt)
	if bool(bak_res.get("ok", false)):
		_write_text_file(slot_path(s), bak_txt)
		active_slot = s
		bound = true
		last_error = "recovered_from_backup"
		bak_res["recovered_from_backup"] = true
		return bak_res
	last_error = str(res.get("error", "no_valid_save"))
	return {"ok": false, "error": last_error, "recovered_from_backup": false, "payload": {}}

func delete_slot(slot: int) -> bool:
	var s := SaveSlotSerializer.sanitize_slot(slot)
	var paths := [slot_path(s), backup_path(s), temp_path(s)]
	for p in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return true

func list_slot_summaries() -> Array[Dictionary]:
	# load_slot() cambia la ranura activa: listar no debe redirigir el guardado.
	var keep := [active_slot, bound, last_error]
	var list: Array[Dictionary] = []
	for s in range(SaveSlotSerializer.MAX_SLOTS):
		var loaded := load_slot(s)
		if not bool(loaded.get("ok", false)):
			list.append({"slot": s, "occupied": false, "error": str(loaded["error"])})
			continue
		var p: Dictionary = loaded["payload"]
		var fleet: Array = p.get("garage_fleet", [])
		var arcs: Dictionary = p.get("contact_arcs", {})
		list.append({
			"slot": s,
			"occupied": true,
			"district": str(p.get("district", "chihuahua")),
			"cash": int(p.get("cash", 0)),
			"garage_count": fleet.size(),
			"contact_count": arcs.size(),
			"recovered_from_backup": bool(loaded.get("recovered_from_backup", false))
		})
	active_slot = keep[0]
	bound = keep[1]
	last_error = keep[2]
	return list
