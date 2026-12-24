extends Node
## Estado, enlace con el distrito y avance por pasos de la Rebanada 7. Las
## comprobaciones viven en slice7_checks.gd.

const FACTORY := "res://scripts/vehicle/traffic_factory.gd"

var _tree: SceneTree = null
var _check: Callable = Callable()
var _signals: Node = null
var _money: Node = null
var _wanted: Node = null
var _player = null
var _world = null
var _hub = null
var _district = null
var _harbor = null
var _train = null
var _tunnel = null
var _store = null
var _safehouse = null
var _economy = null
var _race = null
var _weather = null
var _mayhem = null
var _records = null
var _parkour = null
var _steps: Array = []
var _step := 0
var _wait := 0.0
var _cars: Array = []
var _water_car = null
var _train_car = null
var _race_car = null
var _slide_car = null
var _driven_car = null
var _money_before := 0
var _days_before := 0.0
var _stars_before := 0


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_district = district
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_money = tree.root.get_node_or_null("GlobalMoney")
	_wanted = tree.root.get_node_or_null("WantedManager")
	_records = tree.root.get_node_or_null("RecordsManager")
	_player = tree.get_first_node_in_group("player")
	_world = district.get_node_or_null("Slice7World")
	if _world != null:
		_bind_modules()
	_parkour = _player.get_node_or_null("Parkour") if _player != null else null
	_calm_police()
	if _player != null:
		_player.active = true
		_player.visible = true
		_player.set_collision_enabled(true)
		_player.global_position = Vector3(0.0, 1.0, 0.0)


func _bind_modules() -> void:
	_harbor = _world.get_node_or_null("HarborWater")
	_train = _world.get_node_or_null("ElevatedTrain")
	_tunnel = _world.get_node_or_null("Tunnel")
	_store = _world.get_node_or_null("GunStore")
	_safehouse = _world.get_node_or_null("Safehouse")
	_economy = _world.get_node_or_null("StreetEconomy")
	_race = _world.get_node_or_null("StreetRace")
	_weather = _world.get_node_or_null("WeatherSystem")
	_mayhem = _world.get_node_or_null("MayhemMode")
	_hub = _world.get_node_or_null("InteractHub")


func finished() -> bool:
	return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0


func advance(delta: float) -> void:
	if _check.is_null():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		(step[0] as Callable).call()
		_wait = step[1]
		if _wait > 0.0:
			return


func _calm_police() -> void:
	_wanted.clear_wanted()
	for node in _tree.get_nodes_in_group("police") + _tree.get_nodes_in_group("police_officers"):
		node.queue_free()
	var spawner = _world.get_parent().get_node_or_null("PoliceSpawner") if _world != null else null
	if spawner != null:
		spawner.set_process(false)


func _make_car(kind: String, position3: Vector3):
	var car = load(FACTORY).create(kind)
	_tree.root.add_child(car)
	car.global_position = position3
	_cars.append(car)
	return car
