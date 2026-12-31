extends RefCounted
## Un coche de la reserva que explota no se borra: se queda como chatarra y, cuando ya
## nadie lo ve, recupera su pintura y vuelve a rodar. Sin esto la reserva se encogería.

const META := &"antes_de_arder"
const META_FRAME := &"cuadro_del_incendio"
## Algo más que SCRAP_LIFETIME de VehicleHealth, para que su reloj ya haya vencido.
const COLD_FRAMES := 22 * 60
const COLD_DISTANCE := 60.0


## Se llama con `vehicle_destroyed`, justo antes de que VehicleHealth lo carbonice.
static func remember(car: Node3D) -> void:
	var before := {}
	for mesh in car.find_children("*", "MeshInstance3D", true, false):
		before[mesh] = mesh.material_override
	for light in car.find_children("*", "Light3D", true, false):
		before[light] = light.visible
	car.set_meta(META, before)
	car.set_meta(META_FRAME, Engine.get_physics_frames())
	# Sin referencia, el reloj de la chatarra ya no puede borrar el coche.
	car.get_node(^"VehicleHealth").set_deferred(&"_vehicle_ref", null)


static func is_cold(car: Node3D, distance: float) -> bool:
	return car.has_meta(META) and distance > COLD_DISTANCE \
		and Engine.get_physics_frames() - int(car.get_meta(META_FRAME)) > COLD_FRAMES


## Deja el coche como nuevo, haya ardido o solo esté abollado.
static func restore(car: Node3D) -> void:
	var health := car.get_node_or_null(^"VehicleHealth")
	if health == null:
		return
	if car.has_meta(META):
		_unburn(car, car.get_meta(META))
		car.remove_meta(META)
		car.remove_from_group(&"wrecks")
		health._vehicle_ref = car
		health._exploded = false
	health._player_caused = false
	health.repair()


static func _unburn(car: Node3D, before: Dictionary) -> void:
	for part in before:
		if not is_instance_valid(part):
			continue
		if part is MeshInstance3D:
			part.material_override = before[part]
		else:
			part.visible = before[part]
	car.set_physics_process(true)
	for path: NodePath in [^"VehicleLights", ^"VehicleExtras"]:
		var part := car.get_node_or_null(path)
		if part != null:
			part.set_process(true)
			part.set_physics_process(true)
