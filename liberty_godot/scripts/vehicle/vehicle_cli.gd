extends Node
## Consola de arranque de vehículos del jugador (fase 5B).
## Lee `--car=<alias>` de los argumentos de usuario (`... -- --car=aston`) y
## sustituye uno de los sedanes iniciales de district_01.tscn por el modelo
## pedido. Sin `--car` no toca la escena ni altera el arranque normal. El
## arranque es diferido y seguro: world_spawner.gd debe llamar a
## apply_deferred_startup() cuando el mundo ya esté montado, porque el jugador
## y el ancla pueden no existir todavía en _ready.

const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

const ARG_PREFIX := "--car="
## Altura de aparición que usa el tráfico; los sedanes de escena están a 0.95.
const START_HEIGHT := 1.0
## Respaldo junto al jugador: delante y a la derecha (~5.7 m en total).
const SPAWN_AHEAD := 4.5
const SPAWN_RIGHT := 3.5

var _parsed := false
var _has_request := false
var _raw_alias := ""
var _requested := ""
var _startup_done := false
var _startup_result: Node = null


## Devuelve el id canónico pedido por consola, o "" si no hay `--car` o el
## alias no existe. No modifica la escena.
func requested_model() -> String:
	_parse_args()
	return _requested


## Sustituye el vehículo inicial por el modelo pedido. Idempotente: llamarla
## dos veces devuelve la misma instancia y nunca duplica el coche.
func apply_startup() -> Node:
	_parse_args()
	if not _has_request:
		return null
	if _startup_done:
		return _startup_result if is_instance_valid(_startup_result) else null
	if _requested.is_empty():
		_warn_unknown(_raw_alias)
		_startup_done = true
		return null
	if not is_inside_tree():
		return null
	var anchor := _find_anchor()
	if anchor != null:
		_startup_result = _replace_at(anchor, _requested)
	else:
		_startup_result = spawn_model_near_player(_requested)
	_startup_done = true
	if _startup_result != null:
		print("[LIBERTY] coche inicial: ", _requested)
	return _startup_result


## Arranque diferido seguro para engancharlo desde world_spawner.gd:
## `var cli := CliScript.new(); add_child(cli); cli.apply_deferred_startup()`,
## con CliScript = preload("res://scripts/vehicle/vehicle_cli.gd").
## Usa call_deferred, así que el jugador y los sedanes ya estarán en el árbol.
func apply_deferred_startup() -> void:
	call_deferred("_apply_deferred")


## Crea el modelo cerca del jugador y lo devuelve. Respaldo cuando no queda
## ningún vehículo ancla en la escena.
func spawn_model_near_player(model_id: String) -> Node:
	var canonical := VehicleCatalog.resolve(model_id.to_lower())
	if canonical.is_empty():
		_warn_unknown(model_id)
		return null
	if not is_inside_tree():
		return null
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_tree().root
	var vehicle := TrafficFactory.create(canonical)
	vehicle.name = "PlayerCar"
	parent.add_child(vehicle)
	_prepare_player_car(vehicle)
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		vehicle.global_position = Vector3(0.0, START_HEIGHT, 0.0)
		vehicle.reset_physics_interpolation()
		return vehicle
	var yaw := player.global_rotation.y
	var offset := Basis(Vector3.UP, yaw) * Vector3(SPAWN_RIGHT, 0.0, -SPAWN_AHEAD)
	var pos := player.global_position + offset
	pos.y = maxf(pos.y, START_HEIGHT)
	vehicle.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	vehicle.reset_physics_interpolation()
	return vehicle


# --- Internos ---

## El coche inicial no es tráfico: queda aparcado y no dispara la reacción de
## robo ni el crimen de vehículo robado al entrar.
func _prepare_player_car(vehicle) -> void:
	vehicle.remove_from_group("traffic")
	vehicle.set("controlled", false)
	vehicle.set("ai_target_speed", 0.0)


func _apply_deferred() -> void:
	apply_startup()


## Busca el sedán inicial por nombre y, si no está, el vehículo más cercano al
## jugador que no sea suyo ni un siniestro.
func _find_anchor() -> Node3D:
	var scene := get_tree().current_scene
	if scene != null:
		for anchor_name in ["SedanA", "SedanB"]:
			var node: Node = scene.get_node_or_null(anchor_name)
			if node == null:
				node = scene.find_child(anchor_name, true, false)
			if node is Node3D and not node.is_in_group("player_vehicle"):
				return node as Node3D
	return _nearest_vehicle()


func _nearest_vehicle() -> Node3D:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group("vehicles"):
		if not (node is Node3D):
			continue
		if node.is_in_group("player_vehicle") or node.is_in_group("wrecks"):
			continue
		var distance := 0.0
		if player != null:
			distance = player.global_position.distance_squared_to(node.global_position)
		if distance < best_distance:
			best_distance = distance
			best = node as Node3D
	return best


## Coloca el coche nuevo en la transformada del ancla y retira el ancla antes
## de añadirlo, para no dejar nunca dos cuerpos superpuestos.
func _replace_at(anchor: Node3D, model_id: String) -> Node:
	var parent := anchor.get_parent()
	if parent == null:
		return spawn_model_near_player(model_id)
	var xform := anchor.global_transform
	parent.remove_child(anchor)
	anchor.queue_free()
	var vehicle := TrafficFactory.create(model_id)
	vehicle.name = "PlayerCar"
	parent.add_child(vehicle)
	_prepare_player_car(vehicle)
	var pos := xform.origin
	pos.y = maxf(pos.y, START_HEIGHT)
	vehicle.global_transform = Transform3D(xform.basis, pos)
	vehicle.reset_physics_interpolation()
	return vehicle


## Lee `--car=` una sola vez. OS.get_cmdline_user_args() solo devuelve lo que
## va después de `--` en la línea de comandos.
func _parse_args() -> void:
	if _parsed:
		return
	_parsed = true
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if not text.begins_with(ARG_PREFIX):
			continue
		_has_request = true
		_raw_alias = text.substr(ARG_PREFIX.length()).strip_edges()
		if not _raw_alias.is_empty():
			_requested = VehicleCatalog.resolve(_raw_alias.to_lower())
		break


func _warn_unknown(alias: String) -> void:
	print("[LIBERTY] coche desconocido: '", alias, "'. Válidos: ",
		", ".join(PackedStringArray(VehicleCatalog.ids())))
