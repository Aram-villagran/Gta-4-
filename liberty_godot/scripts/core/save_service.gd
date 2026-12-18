class_name SaveService
extends RefCounted
## Esqueleto de guardado por secciones. Formato en disco:
## {"version": 1, "sections": {"<save_id>": {...datos de la sección...}}}
## Cada sistema que quiera persistirse registra una sección con su
## `save_id`, un Callable `capture` sin argumentos que devuelve un
## Dictionary serializable en JSON y un Callable `restore` que recibe
## ese Dictionary. Este servicio no conoce el contenido de las secciones.
## Todavía no hay ninguna sección registrada por los sistemas del juego:
## los récords y los ajustes gráficos siguen en sus ficheros propios.

const FORMAT_VERSION := 1
const DEFAULT_PATH := "user://liberty_save.json"
const TMP_SUFFIX := ".tmp"

var _path := DEFAULT_PATH
var _order: Array[String] = []
var _sections: Dictionary = {}


## Registra (o sustituye) una sección. Devuelve false si el id está vacío
## o si alguno de los Callable no es válido.
func register_section(save_id: String, capture: Callable, restore: Callable) -> bool:
	if save_id.is_empty() or not capture.is_valid() or not restore.is_valid():
		return false
	if not _sections.has(save_id):
		_order.append(save_id)
	_sections[save_id] = {"capture": capture, "restore": restore}
	return true


## Elimina una sección registrada. Devuelve false si no existía.
func unregister_section(save_id: String) -> bool:
	if not _sections.has(save_id):
		return false
	_sections.erase(save_id)
	_order.erase(save_id)
	return true


func has_section(save_id: String) -> bool:
	return _sections.has(save_id)


func registered_count() -> int:
	return _order.size()


## Ids de las secciones registradas en el orden de registro.
func section_ids() -> Array[String]:
	return _order.duplicate()


## Captura todas las secciones en el payload versionado. Una sección cuya
## captura no devuelve un Dictionary se guarda como Dictionary vacío.
func capture_all() -> Dictionary:
	var sections: Dictionary = {}
	for save_id in _order:
		var entry: Dictionary = _sections[save_id]
		var capture: Callable = entry["capture"]
		var data = capture.call()
		sections[save_id] = data if typeof(data) == TYPE_DICTIONARY else {}
	return {"version": FORMAT_VERSION, "sections": sections}


## Captura y escribe el payload. Devuelve false si no se pudo escribir.
func save() -> bool:
	return write(capture_all())


## Escribe el payload de forma atómica: primero a `<ruta>.tmp` y después
## renombra sobre el destino, para que una caída a mitad de escritura no
## deje un fichero truncado en la ruta buena.
func write(payload: Dictionary) -> bool:
	var versioned: Dictionary = {
		"version": FORMAT_VERSION,
		"sections": payload.get("sections", {}) if typeof(payload.get("sections")) == TYPE_DICTIONARY else {},
	}
	var tmp_path := _path + TMP_SUFFIX
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(versioned, "\t"))
	file.close()
	var err := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(_path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return false
	return true


## Lee y valida el payload guardado. Devuelve {} si no hay fichero, si el
## JSON no es un objeto, si la versión no coincide o si `sections` no es
## un Dictionary.
func load_data() -> Dictionary:
	if not FileAccess.file_exists(_path):
		return {}
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	if int(parsed.get("version", -1)) != FORMAT_VERSION:
		return {}
	var sections = parsed.get("sections")
	if typeof(sections) != TYPE_DICTIONARY:
		return {}
	return {"version": FORMAT_VERSION, "sections": sections}


## Restaura las secciones registradas que existan en el fichero. Devuelve
## false si no hay payload válido que restaurar.
func restore_all() -> bool:
	var payload := load_data()
	if payload.is_empty():
		return false
	var sections: Dictionary = payload["sections"]
	for save_id in _order:
		if not sections.has(save_id):
			continue
		var data = sections[save_id]
		if typeof(data) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = _sections[save_id]
		var restore: Callable = entry["restore"]
		restore.call(data)
	return true


func has_save() -> bool:
	return FileAccess.file_exists(_path)


## Borra el fichero guardado. Devuelve true si no queda nada en disco.
func erase() -> bool:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	return not FileAccess.file_exists(_path)


## Ruta del fichero. Permite a las pruebas usar un fichero aparte.
func path() -> String:
	return _path


func set_path(new_path: String) -> void:
	_path = new_path
