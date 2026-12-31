extends RefCounted
## Suelo firme antes de colocar un cuerpo: el mapa carga por celdas y, sin esto, quien
## aparece lejos cae por el hueco de una celda sin colisión.


## Traslado largo (cargar partida, reaparecer): deja listas malla y colisión del destino.
static func settle(tree: SceneTree, point: Vector3) -> void:
	_ask(tree, &"settle_at", point)


## Traslado corto: solo la colisión de las celdas a menos de 60 m.
static func solid(tree: SceneTree, point: Vector3) -> void:
	_ask(tree, &"ensure_ground", point)


static func _ask(tree: SceneTree, method: StringName, point: Vector3) -> void:
	var stream := tree.root.find_child("CityStreaming", true, false)
	if stream != null and stream.has_method(method):
		stream.call(method, point)
