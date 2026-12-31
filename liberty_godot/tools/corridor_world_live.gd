extends Node
## Parte con física y nodos de corridor_world_checks.gd: un coche en cada cuerpo de agua,
## guardado en disco y puerta de servicio de The Triangle.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const HarborWater := preload("res://scripts/world/harbor_water.gd")
const Slice7 := preload("res://scripts/world/slice7_bootstrap.gd")
const Triangle := preload("res://scripts/world/triangle_easter_egg.gd")
const Reparto := preload("res://scripts/corridor/lots/reparto.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const SAVE_DIR := "user://pruebas_corredor"
const NAMES: Array[String] = ["El Rejón", "Río Bravo"]
## Con 4 s de flote más la caída, a los 3 s sigue arriba y a los 7 s ya se hundió.
const FLOAT_AT := 3.0
const SUNK_AT := 7.0

var check := Callable()
var done := false

var _water: Node3D = null
var _cars: Array[RigidBody3D] = []
var _time := 0.0
var _floated := false


func _ready() -> void:
	_saves()
	_door()
	_water = HarborWater.new()
	add_child(_water)
	for i in Map.WATER_RECT.size():
		_cars.append(_drop_car(i))


func _physics_process(delta: float) -> void:
	_time += delta
	if not _floated and _time >= FLOAT_AT:
		_floated = true
		for i in _cars.size():
			_check_afloat(i)
	if not done and _time >= SUNK_AT:
		done = true
		for i in _cars.size():
			_check_sunk(i)


func _drop_car(volume: int) -> RigidBody3D:
	var middle := Map.WATER_RECT[volume].get_center()
	var car: RigidBody3D = load("res://scenes/vehicle/sedan.tscn").instantiate()
	car.position = Vector3(middle.x, Map.WATER_LEVEL[volume] + 0.5, middle.y)
	add_child(car)
	return car


func _check_afloat(i: int) -> void:
	var depth := Map.WATER_LEVEL[i] - _cars[i].global_position.y
	check.call(_water.floating_time(_cars[i]) > 0.0, "%s: no detecta el coche" % NAMES[i])
	check.call(absf(depth) < 1.2, "%s: no flota, a %.2f m del nivel" % [NAMES[i], depth])
	print("AGUA %s: flota %.2f m bajo el nivel" % [NAMES[i], depth])


## La toma de aire queda sobre el agua mientras flota: el motor se ahoga al hundirse.
func _check_sunk(i: int) -> void:
	var y := _cars[i].global_position.y
	check.call(_water.is_sunk(_cars[i]) and y < Map.WATER_LEVEL[i] - 1.0,
		"%s: el coche no se hundió, y=%.2f" % [NAMES[i], y])
	var extras := _cars[i].get_node_or_null(^"VehicleExtras")
	check.call(extras != null and is_zero_approx(extras.body.water_power),
		"%s: el motor no se ahoga" % NAMES[i])


func _saves() -> void:
	var manager := SaveSlotManager.new()
	manager.base_dir = SAVE_DIR
	add_child(manager)
	var spots: Array[Vector3] = [Vector3(0, 0.2, 5440), Vector3(0, 0.2, -3500), Vector3(0, 0.2, -5800)]
	check.call(SaveSlotSerializer.MAX_SLOTS == 3, "deben ser 3 ranuras")
	for slot in spots.size():
		manager.delete_slot(slot)
		check.call(manager.save_slot(slot, {"player_pos": spots[slot], "cash": 100 + slot}), "no guarda %d" % slot)
	for slot in spots.size():
		var data: Dictionary = manager.load_slot(slot)
		var pos: Array = data["payload"].get("player_pos", [0.0, 0.0, 0.0])
		check.call(data["ok"] and data["payload"]["cash"] == 100 + slot
			and is_equal_approx(pos[2], spots[slot].z), "ranura %d no vuelve igual: %s" % [slot, data])
	_corrupt(manager)
	_old_map(manager)
	for slot in spots.size():
		manager.delete_slot(slot)


func _corrupt(manager: SaveSlotManager) -> void:
	var path := manager.slot_path(1)
	var text := FileAccess.get_file_as_string(path)
	check.call((JSON.parse_string(text)["sha256"] as String).length() == 64, "sin SHA-256")
	_write(path, text.replace("101", "999999"))
	var data := manager.load_slot(1)
	check.call(not data["ok"] and data["error"] == "sha256_mismatch", "acepta dinero alterado: %s" % data)


## Una partida del mapa viejo se rechaza, sigue en disco y no se pierde al guardar encima.
func _old_map(manager: SaveSlotManager) -> void:
	var path := manager.slot_path(2)
	var old := JSON.stringify({"schema_version": 1, "sha256": "x", "payload": {}})
	_write(path, old)
	var data := manager.load_slot(2)
	check.call(not data["ok"] and data["error"] == "old_map", "partida vieja sin rechazar: %s" % data)
	check.call(FileAccess.get_file_as_string(path) == old, "cargar altera la partida vieja")
	manager.save_slot(2, {"cash": 1})
	var kept := "%s.mapa_anterior" % path
	check.call(FileAccess.get_file_as_string(kept) == old, "guardar encima pierde la partida vieja")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(kept))


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _door() -> void:
	var anchors := Slice7.MODULES.filter(func(row: Array) -> bool: return row[0] == "TriangleServiceDoor")
	check.call(anchors.size() == 1, "The Triangle debe tener un solo acceso")
	var at: Vector3 = anchors[0][2]
	check.call(Map.sector_at(at.z) == Map.Sector.JUAREZ, "el acceso no está en Juárez")
	check.call(not CityConfig.on_street(at, 0.0) and _on_parking(at), "el acceso no da a un predio abierto")
	var door := Triangle.new()
	door.setup(at)
	add_child(door)
	check.call(door.find_children("*", "Label3D", true, false).is_empty(), "el acceso lleva rótulo")
	var lamp := door.get_node_or_null(^"ServiceLamp") as OmniLight3D
	check.call(lamp != null and lamp.light_energy < 1.0, "falta la lámpara tenue")
	var visitor := Node3D.new()
	add_child(visitor)
	visitor.global_position = at + Vector3(-1.5, 0.0, 0.0)
	check.call(door.get_prompt(visitor) == Triangle.PROMPT_HINT, "la puerta no responde de cerca")
	visitor.global_position = at + Vector3(-20.0, 0.0, 0.0)
	check.call(door.get_prompt(visitor).is_empty(), "la puerta llama desde lejos")


## La puerta queda en el borde de un estacionamiento: se mira medio metro hacia dentro.
func _on_parking(at: Vector3) -> bool:
	var inside := at + Vector3(-0.8, 0.0, 0.0)
	for block: Dictionary in Blocks.all():
		if not (block["curb"] as Rect2).has_point(Vector2(at.x, at.z)):
			continue
		for lot: Dictionary in Reparto.predios(block):
			var local: Vector3 = (lot["xf"] as Transform3D).affine_inverse() * inside
			if local.x >= 0.0 and local.x <= lot["ancho"] and local.z <= 0.0 and -local.z <= lot["fondo"]:
				print("ACCESO tipo de predio: ", lot["tipo"])
				return str(lot["tipo"]) == "estacionamiento"
	return false
