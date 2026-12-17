extends SceneTree
## Prueba el esqueleto SaveService (T4, Issue #38): registro de secciones,
## captura, escritura atómica con formato versionado, carga y restauración,
## más bordes adversariales (JSON corrupto, versión futura, secciones
## ausentes o inválidas y temporales .tmp huérfanos). Todo usa la ruta
## temporal aislada TEST_PATH y la borra al empezar y al terminar cada caso.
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
	_test_basic_flow()
	_test_corrupt_json()
	_test_future_version()
	_test_missing_sections()
	_test_tmp_cleanup_and_atomic_write()
	print("SAVE_SERVICE_CHECKS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_basic_flow() -> void:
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
	_clean_test_files()


func _test_corrupt_json() -> void:
	var service = _make_service()
	_check(service.register_section("wallet", _capture_wallet, _restore_wallet), "corrupt: registra wallet")
	_check(service.save(), "corrupt: guardado válido previo")
	_restored["money"] = 777
	_write_raw('{"version":1,"sections":')
	var loaded: Dictionary = service.load_data()
	_check(loaded.is_empty(), "corrupt: JSON truncado devuelve estado vacío controlado")
	_check(not service.restore_all(), "corrupt: restore_all devuelve false sin romper")
	_check(int(_restored.get("money", -1)) == 777, "corrupt: el estado previo en memoria queda intacto")
	_check(service.has_section("wallet") and service.registered_count() == 1, "corrupt: el registro de secciones queda intacto")
	var captured: Dictionary = service.capture_all()
	var captured_sections: Dictionary = captured.get("sections", {})
	_check(int((captured_sections.get("wallet", {}) as Dictionary).get("money", -1)) == 250, "corrupt: capturar sigue funcionando tras el fallo")
	_check(service.erase(), "corrupt: erase limpia el fichero corrupto")
	_clean_test_files()
	_check(not service.has_save(), "corrupt: sin guardado al terminar el caso")


func _test_future_version() -> void:
	var service = _make_service()
	_check(service.register_section("demo", _capture_demo, _restore_demo), "future: registra demo")
	_restored["demo_calls"] = 0
	_write_raw('{"version":999,"sections":{"demo":{"ok":true}}}')
	var loaded: Dictionary = service.load_data()
	_check(loaded.is_empty(), "future: version 999 se rechaza al cargar")
	_check(not service.restore_all(), "future: restore_all devuelve false")
	_check(int(_restored.get("demo_calls", -1)) == 0, "future: ninguna sección futura se restaura")
	_check(not _restored.has("demo_ok"), "future: el restore de demo nunca se invocó")
	_check(service.has_save(), "future: el fichero rechazado no se borra al cargar")
	_check(service.erase(), "future: erase limpia el fichero futuro")
	_clean_test_files()
	_check(not service.has_save(), "future: sin guardado al terminar el caso")


func _test_missing_sections() -> void:
	var service = _make_service()
	_check(service.register_section("A", _capture_a, _restore_a), "missing: registra A")
	_check(service.register_section("B", _capture_b, _restore_b), "missing: registra B")
	_check(service.save(), "missing: guardado inicial con A y B")
	_restored.clear()
	_write_raw('{"version":1,"sections":{"A":{"value":11}}}')
	var loaded: Dictionary = service.load_data()
	var sections: Dictionary = loaded.get("sections", {})
	_check(int(loaded.get("version", -1)) == 1 and sections.has("A") and not sections.has("B"), "missing: carga válida solo con A")
	_check(service.restore_all(), "missing: restore_all con solo A")
	_check(int(_restored.get("a", -1)) == 11, "missing: A se restaura bien")
	_check(not _restored.has("b"), "missing: B ausente no se restaura ni rompe")
	_restored.clear()
	_write_raw('{"version":1,"sections":{}}')
	var loaded_empty: Dictionary = service.load_data()
	_check((loaded_empty.get("sections", {}) as Dictionary).is_empty(), "missing: sections vacío carga como payload válido")
	service.restore_all()
	_check(not _restored.has("a") and not _restored.has("b"), "missing: sections vacío no invoca ningún restore")
	_restored.clear()
	_write_raw('{"version":1,"sections":{"A":{"value":11},"B":[1,2,3]}}')
	_check(service.restore_all(), "missing: restore_all salta el tipo inválido de B")
	_check(int(_restored.get("a", -1)) == 11 and not _restored.has("b"), "missing: A bien y B inválido ignorado sin tipos raros")
	_check(service.erase(), "missing: erase limpia al terminar")
	_clean_test_files()
	_check(not service.has_save(), "missing: sin guardado al terminar el caso")


func _test_tmp_cleanup_and_atomic_write() -> void:
	var service = _make_service()
	_check(service.register_section("wallet", _capture_wallet, _restore_wallet), "tmp: registra wallet")
	_check(service.save(), "tmp: primer guardado válido")
	_write_tmp_raw('{"version":1,"sections":{"wallet":{"money":999')
	_check(FileAccess.file_exists(TEST_PATH + ".tmp"), "tmp: el huérfano existe antes de guardar")
	var loaded_before: Dictionary = service.load_data()
	var sections_before: Dictionary = loaded_before.get("sections", {})
	_check(int((sections_before.get("wallet", {}) as Dictionary).get("money", -1)) == 250, "tmp: el huérfano no afecta a la carga del destino")
	_check(service.save(), "tmp: guardado exitoso con huérfano previo")
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "tmp: no queda ningún .tmp huérfano tras guardar")
	var loaded_after: Dictionary = service.load_data()
	var sections_after: Dictionary = loaded_after.get("sections", {})
	_check(int(loaded_after.get("version", -1)) == 1, "tmp: el destino final es JSON válido version 1")
	_check(int((sections_after.get("wallet", {}) as Dictionary).get("money", -1)) == 250, "tmp: el destino final contiene el JSON completo")
	_check(service.erase(), "tmp: erase limpia al terminar")
	_clean_test_files()
	_check(not service.has_save(), "tmp: sin guardado al terminar el caso")


func _make_service():
	_clean_test_files()
	var service = SaveServiceScript.new()
	service.set_path(TEST_PATH)
	return service


func _clean_test_files() -> void:
	_remove_if_exists(TEST_PATH)
	_remove_if_exists(TEST_PATH + ".tmp")


func _remove_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _capture_wallet() -> Dictionary:
	return {"money": 250}


func _restore_wallet(data: Dictionary) -> void:
	_restored["money"] = int(data.get("money", -1))


func _capture_position() -> Dictionary:
	return {"place": "diner"}


func _restore_position(data: Dictionary) -> void:
	_restored["place"] = str(data.get("place", ""))


func _capture_a() -> Dictionary:
	return {"value": 11}


func _restore_a(data: Dictionary) -> void:
	_restored["a"] = int(data.get("value", -1))


func _capture_b() -> Dictionary:
	return {"value": 22}


func _restore_b(data: Dictionary) -> void:
	_restored["b"] = int(data.get("value", -1))


func _capture_demo() -> Dictionary:
	return {"ok": true}


func _restore_demo(data: Dictionary) -> void:
	_restored["demo_calls"] = int(_restored.get("demo_calls", 0)) + 1
	_restored["demo_ok"] = bool(data.get("ok", false))


func _write_raw(text: String) -> void:
	_write_text(TEST_PATH, text)


func _write_tmp_raw(text: String) -> void:
	_write_text(TEST_PATH + ".tmp", text)


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
