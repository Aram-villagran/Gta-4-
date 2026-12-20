extends RefCounted
## Coche propio sobre un suelo propio, en alto y lejos de la calle, para medir una
## explosión: uno del tráfico puede estar roto, hundido o rodeado de otros cuerpos.
## load() en tiempo de ejecución: explosion.gd y sedan.tscn usan autoloads.
const SEDAN := "res://scenes/vehicle/sedan.tscn"
const EXPLOSION := "res://scripts/combat/explosion.gd"
const HEIGHT := 300.0  # por encima de cualquier edificio
const FLOOR_SIZE := Vector3(20.0, 1.0, 20.0)


## Cuántas veces emite el coche vehicle_damaged al detonar una carga en su centro.
static func count_emissions(tree: SceneTree, district: Node3D, signals: Node, origin: Vector3) -> int:
	var ground := _make_floor(Vector3(origin.x, HEIGHT, origin.z))
	var car: VehicleBody3D = load(SEDAN).instantiate()
	car.position = ground.position + Vector3.UP * 1.5
	car.set_meta(&"force_rigid", true)  # PhysicsBubble no lo congela
	tree.root.add_child(ground)
	tree.root.add_child(car)
	for _i in 3:  # la consulta de la onda solo ve cuerpos ya sincronizados con el espacio
		await tree.physics_frame
	var hits: Array[float] = []
	var count := func(vehicle, damage: float) -> void:
		if vehicle == car:
			hits.append(damage)
	signals.vehicle_damaged.connect(count)
	load(EXPLOSION).apply_blast(district, car.global_position, 2.0, 10.0, null)
	signals.vehicle_damaged.disconnect(count)
	car.queue_free()
	ground.queue_free()
	return hits.size()


static func _make_floor(position: Vector3) -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	ground.add_child(shape)
	ground.position = position
	return ground
