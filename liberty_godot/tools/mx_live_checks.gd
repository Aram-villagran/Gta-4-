extends Node
## Base de las suites mx_*: aparta el tráfico, guarda y devuelve el estado del jugador
## y ofrece coches de la calle como los que crea la partida. Cada suite define run().

# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _traffic := TrafficFreeze.new()
var _player: CharacterBody3D = null
var _money: Node = null
var _wanted: Node = null
var _world: Node = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started:
		return
	_started = true
	_player = _tree.get_first_node_in_group("player")
	_money = _tree.root.get_node("GlobalMoney")
	_wanted = _tree.root.get_node("WantedManager")
	_world = _district.get_node("Slice7World")
	if _player.is_dead():
		_player._respawn()
	var home := _player.global_transform
	var cash: int = _money.money
	_traffic.freeze(_tree)
	_wanted.clear_wanted()
	await run()
	_wanted.clear_wanted()
	_money.money = cash
	_money.money_changed.emit(cash)
	_player.global_transform = home
	_player.velocity = Vector3.ZERO
	_traffic.thaw()
	_done = true


## Comprobaciones de la suite. La base solo prepara y limpia.
func run() -> void:
	await _tree.physics_frame


## Coche de la calle, como los que crea world_spawner, con un dueño que no reacciona.
func _street_car(kind: String, hood: StringName, at: Vector3) -> VehicleBody3D:
	var car: VehicleBody3D = load(FACTORY_PATH).create(kind)
	car.set_meta(&"neighborhood", hood)
	car.position = at
	_district.add_child(car)
	car.get_node("TheftReaction").set_reaction("none")
	return car


## Sube sin animación. Los testigos dependen del azar: el robo no deja búsqueda.
func _board(car: VehicleBody3D) -> void:
	_player.global_position = car.global_position + Vector3(-2.0, 0.0, 0.0)
	_district._enter_vehicle(car)
	_player.get_node("VehicleBoarding")._finalizar_entrada()
	_player.global_position = car.global_position
	_wanted.clear_wanted()


func _leave(car: VehicleBody3D) -> void:
	_district._release_driven_vehicle(car, 0.0, car.global_position + Vector3(-3.0, 0.0, 0.0), Vector3.ZERO)
	_player.active = true


## Coche que no estaba en `before`: el que la ciudad ha puesto en su lugar.
func _new_car(before: Array[Node], old: Node) -> VehicleBody3D:
	for node in _district.get_children():
		if node is VehicleBody3D and node != old and not before.has(node):
			return node
	return null


## ¿Está en el anillo de reciclado, a 120-180 m del jugador?
func _ring(car: Node3D) -> bool:
	var gap := car.global_position - _player.global_position
	return absf(Vector2(gap.x, gap.z).length() - 150.0) <= 30.5


func _dollars(text: String) -> int:
	return int(text.get_slice("$", 1))
