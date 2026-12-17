extends SceneTree
## Prueba el esqueleto SaveService (T4, Issue #38): registro de secciones,
## captura, escritura atómica con formato versionado, carga y restauración.
## Uso: godot --headless --path liberty_godot --script res://tools/save_service_checks.gd

const SaveServiceScript := preload("res://scripts/core/save_service.gd")
const TEST_PATH := "user://liberty_save_service_test.json"

var _passed := 0
var _failed := 0
var _restored: Dictionary = {}


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _init() -> void:
	var service = SaveServiceScript.new()
	service.set_path(TEST_PATH)
	service.erase()
	_check(not service.has_save(), "sin guardado al principio")
	_check(not service.register_section("", func() -> Dictionary: return {}, func(_data: Dictionary) -> void: pass), "rechaza save_id vacío")
	_check(service.register_section("wallet", _capture_wallet, _restore_wallet), "registra sección wallet")
	_check(service.register_section("position", _capture_position, _restore_position), "registra sección position")
	_check(service.section_ids() == ["wallet", "position"], "orden de registro conservado")
	var payload: Dictionary = service.capture_all()
	_check(int(payload.get("version", -1)) == 1, "payload con version 1")
	_check(service.save(), "save() escribe el fichero")
	_check(service.has_save(), "has_save tras save")
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "el temporal atómico no queda en disco")
	var loaded: Dictionary = service.load_data()
	_check(int(loaded.get("version", -1)) == 1, "load_data devuelve version 1")
	var sections: Dictionary = loaded.get("sections", {})
	_check(int((sections.get("wallet", {}) as Dictionary).get("money", -1)) == 250, "wallet.money persiste")
	_check(service.restore_all(), "restore_all restaura")
	_check(int(_restored.get("money", -1)) == 250, "restore recibe wallet")
	_check(str(_restored.get("place", "")) == "diner", "restore recibe position")
	_check(service.unregister_section("wallet"), "unregister wallet")
	_check(not service.has_section("wallet"), "wallet ya no está registrada")
	_write_raw('{"version": 99, "sections": {}}')
	_check(service.load_data().is_empty(), "versión desconocida se rechaza")
	_write_raw("esto no es json")
	_check(service.load_data().is_empty(), "JSON corrupto se rechaza sin romper")
	_check(service.erase(), "erase borra el fichero")
	_check(not service.has_save(), "sin guardado tras erase")
	print("SAVE_SERVICE_CHECKS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _capture_wallet() -> Dictionary:
	return {"money": 250}


func _restore_wallet(data: Dictionary) -> void:
	_restored["money"] = int(data.get("money", -1))


func _capture_position() -> Dictionary:
	return {"place": "diner"}


func _restore_position(data: Dictionary) -> void:
	_restored["place"] = str(data.get("place", ""))


func _write_raw(text: String) -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
