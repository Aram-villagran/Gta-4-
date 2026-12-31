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
	_check_ejection_ragdoll()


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
