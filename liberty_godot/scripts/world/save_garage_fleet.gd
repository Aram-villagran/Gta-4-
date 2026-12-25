extends RefCounted
## Coche guardado en el piso franco, de nodo a registro y de vuelta.
## shortcut: el esquema no guarda gomas ni coches sin arquetipo (patrulla, grúa),
## ampliar garage_fleet cuando deban conservarse.

const Fleet := preload("res://scripts/vehicle/mx_fleet_identity.gd")
const TrafficFactory := preload("res://scripts/vehicle/traffic_factory.gd")
const VehiclePaint := preload("res://scripts/visual/vehicle_paint.gd")
const ModGarage := preload("res://scripts/world/mod_garage.gd")
const OWN_SCENE := "res://scenes/vehicle/sedan.tscn"
const OWN_ARCHETYPE := 5
const NO_PAINT := 15
const PARKED_RANGE := 1.0


static func capture(house: Node) -> Array[Dictionary]:
	var fleet: Array[Dictionary] = []
	var car := parked_car(house)
	var archetype := archetype_of(car)
	if archetype < 0:
		return fleet
	var applied: Dictionary = ModGarage._upgrades.get(car.get_instance_id(), {})
	var health := car.get_node_or_null(^"VehicleHealth")
	fleet.append({
		"archetype": archetype,
		"color_idx": _color_index(car),
		"armor_level": int(applied.has("blindaje")),
		"engine_level": int(applied.has("motor")),
		"hp_ratio": health.health / health.max_health if health != null else 1.0,
	})
	return fleet


## El coche guardado, solo si sigue dentro: el piso recuerda también el que ya salió.
static func parked_car(house: Node) -> VehicleBody3D:
	if house == null:
		return null
	var car := house.stored_vehicle() as VehicleBody3D
	if car == null or car.global_position.distance_to(house.garage_position()) > PARKED_RANGE:
		return null
	return car


static func archetype_of(car: VehicleBody3D) -> int:
	if car == null:
		return -1
	if car.scene_file_path == OWN_SCENE:
		return OWN_ARCHETYPE
	var kind = car.get(&"vehicle_class")
	return Fleet.archetype_of(String(kind)) if kind != null else -1


## El sedán propio nunca se borra ni se duplica: sale a la calle o vuelve dentro.
static func restore(house: Node, fleet: Array) -> void:
	if house == null:
		return
	var current := parked_car(house)
	var own := not fleet.is_empty() and int(fleet[0]["archetype"]) == OWN_ARCHETYPE
	if current != null and archetype_of(current) != OWN_ARCHETYPE:
		current.queue_free()
	elif current != null and not own:
		house.release_vehicle()
	if fleet.is_empty():
		return
	var item: Dictionary = fleet[0]
	var car := _own_car(house, current) if own else _street_car(house, int(item["archetype"]))
	house._park_vehicle(car)
	house._stored_vehicle = weakref(car)
	_dress(house, car, item)


static func _own_car(house: Node, current: VehicleBody3D) -> VehicleBody3D:
	if archetype_of(current) == OWN_ARCHETYPE:
		return current
	for car: VehicleBody3D in house.get_tree().root.find_children("*", "VehicleBody3D", true, false):
		if car.scene_file_path == OWN_SCENE and not car.is_in_group(&"wrecks") \
				and not car.is_queued_for_deletion():
			return car
	var fresh: VehicleBody3D = load(OWN_SCENE).instantiate()
	house.get_parent().add_child(fresh)
	return fresh


static func _street_car(house: Node, archetype: int) -> VehicleBody3D:
	var car := TrafficFactory.create(Fleet.MODELS[archetype].keys()[0])
	house.get_parent().add_child(car)
	return car


static func _dress(house: Node, car: VehicleBody3D, item: Dictionary) -> void:
	var color := int(item["color_idx"])
	if color < VehiclePaint.PALETTE.size():
		VehiclePaint.repaint(car, VehiclePaint.PALETTE[color])
	var workshop := house.get_tree().get_first_node_in_group(&"mod_garage")
	var id := car.get_instance_id()
	var applied: Dictionary = ModGarage._upgrades.get(id, {})
	if workshop != null and int(item["engine_level"]) > 0 and not applied.has("motor"):
		workshop._install_motor(car, applied)
		applied["motor"] = true
	if workshop != null and int(item["armor_level"]) > 0 and not applied.has("blindaje"):
		workshop._install_armor(car, id, applied)
		applied["blindaje"] = true
	if not applied.is_empty():
		ModGarage._upgrades[id] = applied
	var health := car.get_node_or_null(^"VehicleHealth")
	if health != null:
		health.health = health.max_health * float(item["hp_ratio"])


static func _color_index(car: VehicleBody3D) -> int:
	var paint := str(car.get_meta(&"paint_id", ""))
	for i in VehiclePaint.PALETTE.size():
		if VehiclePaint.PALETTE[i].to_html(false) == paint:
			return i
	return NO_PAINT
