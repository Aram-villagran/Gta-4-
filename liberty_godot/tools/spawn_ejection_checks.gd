extends Node
## Verificación determinista del reciclado de tráfico (anillo 120-180 m, cono
## frontal y alineación al carril) y de la eyección por choque sin ragdoll
## duplicado. Se ejecuta al final de tools/slice2_smoke.gd vía slice_registry.

const TRAFFIC_RESPAWN := "res://scripts/traffic/traffic_respawn.gd"
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const CITY_CONFIG := "res://scripts/world/city_config.gd"
const ROAD_GRAPH := "res://scripts/world/road_graph.gd"
const SEDAN_PATH := "res://scenes/vehicle/sedan.tscn"

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_done = false


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	if _check.is_null() or _tree == null:
		return
	_check_spawn_rules()
	_check_recycle_runtime()
	_check_ejection_ragdoll()


## Reglas puras de validación del anillo y del cono frontal del jugador.
func _check_spawn_rules() -> void:
	var respawn: GDScript = load(TRAFFIC_RESPAWN)
	var origin := Vector3(0.0, 1.0, 0.0)
	var forward := Vector3(0.0, 0.0, -1.0)
	_check.call(not bool(respawn.call("recycle_spawn_allowed",
		origin + Vector3(0.0, 0.0, 100.0), origin, forward, true)),
		"reciclado: rechaza puntos a menos de 120 m del jugador")
	_check.call(not bool(respawn.call("recycle_spawn_allowed",
		origin + Vector3(0.0, 0.0, 200.0), origin, forward, true)),
		"reciclado: rechaza puntos a más de 180 m del jugador")
	_check.call(not bool(respawn.call("recycle_spawn_allowed",
		origin + Vector3(0.0, 0.0, -150.0), origin, forward, true)),
		"reciclado: rechaza el cono frontal si el jugador avanza rápido")
	_check.call(bool(respawn.call("recycle_spawn_allowed",
		origin + Vector3(0.0, 0.0, -150.0), origin, forward, false)),
		"reciclado: sin avance rápido permite cualquier punto del anillo")
	_check.call(bool(respawn.call("recycle_spawn_allowed",
		origin + Vector3(-150.0, 0.0, 20.0), origin, forward, true)),
		"reciclado: acepta y prioriza calles laterales o traseras")


## Reciclado real sobre un coche de tráfico: anillo, cono, carril y rotación.
## Los slices previos pueden dejar al jugador fuera de la red de calles, donde no
## hay carriles candidatos: se mide desde un cruce céntrico y se le devuelve.
func _check_recycle_runtime() -> void:
	var player := _tree.get_first_node_in_group("player") as CharacterBody3D
	if player == null or _district == null:
		_report_missing_recycle()
		return
	var saved_transform := player.global_transform
	var saved_velocity := player.velocity
	# Con un coche conducido el cono usaría su velocidad y no la del jugador.
	var driven := _tree.get_nodes_in_group("player_vehicle")
	for vehicle in driven:
		vehicle.remove_from_group("player_vehicle")
	var forward := Vector3(0.0, 0.0, -1.0)
	var road_graph: GDScript = load(ROAD_GRAPH)
	var street: Vector3 = road_graph.call("nearest_crossing", Vector3.ZERO)
	player.global_position = street + Vector3.UP
	player.velocity = forward * 20.0
	var respawn: GDScript = load(TRAFFIC_RESPAWN)
	var factory: GDScript = load(FACTORY_PATH)
	var car := factory.call("create", "sedan") as VehicleBody3D
	_district.add_child(car)
	var ok := bool(respawn.call("recycle", car, street + forward * 140.0))
	player.global_transform = saved_transform
	player.velocity = saved_velocity
	for vehicle in driven:
		vehicle.add_to_group("player_vehicle")
	_check_recycled_car(car, street, forward, ok)
	car.free()


func _report_missing_recycle() -> void:
	_check.call(false, "reciclado real: coloca el coche en el anillo 120-180 m")
	_check.call(false, "reciclado real: evita el cono frontal del jugador")
	_check.call(false, "reciclado real: alinea el coche al carril")


func _check_recycled_car(car: VehicleBody3D, player_pos: Vector3,
		forward: Vector3, ok: bool) -> void:
	var offset: Vector3 = car.global_position - player_pos
	offset.y = 0.0
	var dist := offset.length()
	_check.call(ok and dist >= 120.0 and dist <= 180.0,
		"reciclado real: coloca el coche en el anillo 120-180 m (%.0f m)" % dist)
	var cone := offset.normalized().dot(forward) if dist > 0.001 else 1.0
	_check.call(ok and cone <= 0.35,
		"reciclado real: evita el cono frontal del jugador (dot %.2f)" % cone)
	var yaw: float = car.global_rotation.y
	_check.call(ok and _lane_aligned(car.global_position, yaw),
		"reciclado real: alinea el coche al carril (yaw %.2f)" % yaw)


## Eyección por choque: no debe añadirse ningún ragdoll extra al árbol.
func _check_ejection_ragdoll() -> void:
	var player := _tree.get_first_node_in_group("player") as CharacterBody3D
	if player == null or _district == null:
		_report_missing_ejection()
		return
	player.call("revive")
	var before := _count_root_ragdolls()
	var car := (load(SEDAN_PATH) as PackedScene).instantiate() as VehicleBody3D
	_district.add_child(car)
	car.freeze = true
	car.global_position = player.global_position + Vector3(2.0, 1.0, 0.0)
	_district.call("_enter_vehicle", car)
	var launch: Vector3 = car.global_position \
		+ car.global_transform.basis * Vector3(0.0, 1.15, -2.3)
	_district.call("_on_ejected", -car.global_transform.basis.z, car)
	var after := _count_root_ragdolls()
	_check.call(after == before,
		"eyección: no deja ningún ragdoll duplicado (%d -> %d)" % [before, after])
	var moved := player.global_position.distance_to(launch) < 1.5
	_check.call(player.active and not bool(player.call("is_dead")) and moved,
		"eyección: el protagonista real sale despedido y sigue vivo")
	car.free()


func _report_missing_ejection() -> void:
	_check.call(false, "eyección: no deja ningún ragdoll duplicado")
	_check.call(false, "eyección: el protagonista real sale despedido y sigue vivo")


func _count_root_ragdolls() -> int:
	var total := 0
	for child in _tree.root.get_children():
		if String(child.name).to_lower().contains("ragdoll"):
			total += 1
	return total


## El coche debe quedar en un carril paralelo al eje de su calle y desplazado
## lateralmente respecto a la línea central (no atravesado en el cruce).
func _lane_aligned(pos: Vector3, yaw: float) -> bool:
	var city: GDScript = load(CITY_CONFIG)
	var lane := 2.0
	var along_x := absf(absf(sin(yaw)) - 1.0) < 0.001
	var along_z := absf(absf(cos(yaw)) - 1.0) < 0.001
	if along_x == along_z:
		return false
	if along_x:
		return absf(_nearest_street(pos.z, city.call("streets_z")) - lane) < 0.05
	return absf(_nearest_street(pos.x, city.call("streets_x")) - lane) < 0.05


func _nearest_street(value: float, streets: Array) -> float:
	var best := INF
	for street in streets:
		best = minf(best, absf(value - float(street)))
	return best
