extends Node3D
## Puerto del borde este: muelle de madera, agua sin colisión y hundimiento
## de vehículos con una fase de flotación. Todo es procedural, sin assets.
## Grupo: "harbor_water". Se instancia con new(), setup(ancla) y add_child().

## Ancla canónica: el borde este del asfalto del distrito (x = 300).
const CANONICAL_ANCHOR := Vector3(300.0, 0.0, 0.0)
## Muelle: de x = 296 a x = 330 y de z = -40 a z = 40, con la cubierta en y = 0.4.
const DOCK_WEST := -4.0
const DOCK_EAST := 30.0
const DOCK_HALF_Z := 40.0
const DOCK_DECK_Y := 0.4
const PLANK_COUNT := 39
## Agua: cubre x = 330 a 470 y z = -110 a 110, con la lámina en y = 0.05.
const WATER_MIN_X := 30.0
const WATER_MAX_X := 170.0
const WATER_HALF_Z := 110.0
const WATER_Y := 0.05
const WATER_DEPTH := 20.0
## Escalera del extremo sur y punto de salida a tierra firme.
const STAIRS_POSITION := Vector3(13.0, -0.6, -40.6)
const EXIT_POSITION := Vector3(-6.0, 1.0, -38.0)
const RETURN_RADIUS := 2.5
## Vehículos: como máximo se vigilan 30; flotan 4 s y se hunden otros 10 s.
const MAX_VEHICLES := 30
const ENTRY_Y := 1.0
const FLOAT_DURATION := 4.0
const SINK_LIFETIME := 10.0
const FLOAT_DAMP := 6.0
const FLOAT_OFFSET := 0.35
const SINK_SPEED := -2.5

var _anchor := CANONICAL_ANCHOR
## id de instancia -> { "t": segundos desde que tocó el agua, "sunk": s desde
## que empezó a hundirse (-1 mientras flota) }.
var _vehicles: Dictionary = {}
var _player: Node3D = null
var _wood: StandardMaterial3D = null

## Guarda el ancla del puerto. El origen se interpreta como el ancla canónica
## para que las pruebas puedan crear el puerto sin cargar la escena completa.
func setup(anchor: Vector3) -> void:
	_anchor = anchor if anchor != Vector3.ZERO else CANONICAL_ANCHOR

func _ready() -> void:
	add_to_group("harbor_water")
	position = _anchor
	_wood = PbrMaterials.wood()
	_build_dock()
	_build_ladder()
	_build_water()

func _physics_process(delta: float) -> void:
	_update_vehicles(delta)
	_update_player()

## Sin timers por vehículo: la entrada del Dictionary cuenta el tiempo.
func _exit_tree() -> void:
	_vehicles.clear()
	_player = null

func _build_dock() -> void:
	var dock := Node3D.new()
	dock.name = "Dock"
	add_child(dock)
	var mid_x := (DOCK_WEST + DOCK_EAST) * 0.5
	var length := DOCK_EAST - DOCK_WEST
	var step := (DOCK_HALF_Z * 2.0 - 2.0) / float(PLANK_COUNT - 1)
	for i in PLANK_COUNT:
		var z := -DOCK_HALF_Z + 1.0 + float(i) * step
		_add_box(dock, "Plank", Vector3(length, 0.12, 2.0),
			Vector3(mid_x, DOCK_DECK_Y - 0.06, z), _wood)
	_add_deck_collision(dock)
	_build_posts(dock)
	_build_railing(dock, mid_x)

## Cubierta sólida: el jugador y los vehículos pueden circular sobre el muelle.
func _add_deck_collision(dock: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "DockCollision"
	var shape := BoxShape3D.new()
	shape.size = Vector3(DOCK_EAST - DOCK_WEST, 0.4, DOCK_HALF_Z * 2.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = Vector3((DOCK_WEST + DOCK_EAST) * 0.5, DOCK_DECK_Y - 0.2, 0.0)
	dock.add_child(body)

func _build_posts(dock: Node3D) -> void:
	for i in 7:
		var z := -36.0 + float(i) * 12.0
		for x in [DOCK_WEST + 0.4, DOCK_EAST - 0.4]:
			_add_box(dock, "Post", Vector3(0.36, 3.2, 0.36),
				Vector3(x, DOCK_DECK_Y - 1.4, z), _wood)

func _build_railing(dock: Node3D, mid_x: float) -> void:
	var rail_x := DOCK_EAST - 0.35
	var rail_y := DOCK_DECK_Y + 1.1
	for i in 10:
		var z := -38.0 + float(i) * (76.0 / 9.0)
		_add_box(dock, "RailPost", Vector3(0.12, 1.1, 0.12),
			Vector3(rail_x, DOCK_DECK_Y + 0.55, z), _wood)
	for i in 5:
		var x := DOCK_WEST + 1.5 + float(i) * 7.75
		_add_box(dock, "RailPost", Vector3(0.12, 1.1, 0.12),
			Vector3(x, DOCK_DECK_Y + 0.55, DOCK_HALF_Z - 0.35), _wood)
	_add_box(dock, "RailTop", Vector3(0.14, 0.1, DOCK_HALF_Z * 2.0 - 0.4),
		Vector3(rail_x, rail_y, 0.0), _wood)
	_add_box(dock, "RailEnd", Vector3(DOCK_EAST - DOCK_WEST - 0.4, 0.1, 0.14),
		Vector3(mid_x, rail_y, DOCK_HALF_Z - 0.35), _wood)

func _build_ladder() -> void:
	var ladder := Node3D.new()
	ladder.name = "Ladder"
	add_child(ladder)
	var x := (DOCK_WEST + DOCK_EAST) * 0.5
	for side in [-0.55, 0.55]:
		_add_box(ladder, "LadderRail", Vector3(0.09, 2.2, 0.09),
			Vector3(x + side, -0.65, STAIRS_POSITION.z), _wood)
	for i in 7:
		var y := 0.15 - float(i) * 0.3
		_add_box(ladder, "LadderRung", Vector3(1.2, 0.07, 0.22),
			Vector3(x, y, STAIRS_POSITION.z), _wood)

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(WATER_MAX_X - WATER_MIN_X, WATER_HALF_Z * 2.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.05, 0.23, 0.36, 0.62)
	material.roughness = 0.06
	material.metallic = 0.15
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	plane.material = material
	var surface := MeshInstance3D.new()
	surface.name = "WaterSurface"
	surface.mesh = plane
	surface.position = Vector3((WATER_MIN_X + WATER_MAX_X) * 0.5, WATER_Y, 0.0)
	add_child(surface)

func _add_box(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	parent.add_child(instance)

func _update_vehicles(delta: float) -> void:
	var vehicles := AiScheduler.nodes(&"vehicles")
	for i in mini(vehicles.size(), MAX_VEHICLES):
		var vehicle = vehicles[i]
		if not is_instance_valid(vehicle) or not (vehicle is RigidBody3D):
			continue
		var id: int = vehicle.get_instance_id()
		if _vehicles.size() < MAX_VEHICLES and not _vehicles.has(id) \
				and _enters_water(vehicle):
			_vehicles[id] = {"t": 0.0, "sunk": -1.0}
		if _vehicles.has(id):
			_advance_vehicle(vehicle, id, delta)
	_clean_entries()

func _enters_water(vehicle: RigidBody3D) -> bool:
	return _inside_xz(vehicle.global_position) \
		and vehicle.global_position.y < ENTRY_Y

func _advance_vehicle(vehicle: RigidBody3D, id: int, delta: float) -> void:
	var entry: Dictionary = _vehicles[id]
	entry["t"] = float(entry["t"]) + delta
	var sunk := float(entry["sunk"])
	if sunk >= 0.0:
		entry["sunk"] = sunk + delta
		if float(entry["sunk"]) >= SINK_LIFETIME:
			_vehicles.erase(id)
			# Si seguía conducido, lo expulsa (ruta "vehículo destruido": visible,
			# activo, con colisión) antes de borrarlo; si no, queda encerrado en un
			# nodo libre (softlock, WORLD-4).
			if vehicle.is_in_group(&"player_vehicle"):
				GlobalSignals.emit_vehicle_sunk(vehicle)
			vehicle.queue_free()
		return
	if float(entry["t"]) >= FLOAT_DURATION:
		entry["sunk"] = 0.0
		_sink(vehicle)
		return
	_float(vehicle, float(entry["t"]))

## Flotación: sin gravedad, mucho rozamiento y un empuje suave hacia la lámina.
func _float(vehicle: RigidBody3D, elapsed: float) -> void:
	vehicle.gravity_scale = 0.0
	vehicle.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	vehicle.linear_damp = FLOAT_DAMP
	vehicle.angular_damp = 3.0
	var target := water_surface_y() + FLOAT_OFFSET
	var lift := clampf((target - vehicle.global_position.y) * 2.0, -1.2, 1.2)
	vehicle.linear_velocity.y = lerpf(vehicle.linear_velocity.y, lift, 0.2)
	var phase := float(vehicle.get_instance_id() % 97) * 0.25
	vehicle.angular_velocity.x = sin(elapsed * 1.3 + phase) * 0.12
	vehicle.angular_velocity.z = cos(elapsed * 0.9 + phase) * 0.10

## Hundimiento: sin colisión, con gravedad y velocidad descendente.
func _sink(vehicle: RigidBody3D) -> void:
	vehicle.collision_layer = 0
	vehicle.collision_mask = 0
	vehicle.gravity_scale = 1.0
	vehicle.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	vehicle.linear_damp = 0.0
	vehicle.angular_damp = 0.6
	vehicle.linear_velocity = Vector3(0.0, SINK_SPEED, 0.0)
	vehicle.angular_velocity = Vector3.ZERO

func _clean_entries() -> void:
	for id in _vehicles.keys():
		if not is_instance_valid(instance_from_id(id)):
			_vehicles.erase(id)

func _update_player() -> void:
	var player := _find_player()
	if player == null:
		return
	if is_in_water(player) and not GlobalSignals.is_player_dead:
		_set_swimming(player, true)
		if player.global_position.distance_to(stairs_position()) < RETURN_RADIUS:
			return_to_dock(player)
	elif _is_swimming(player):
		_set_swimming(player, false)

func _find_player() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player

func _is_swimming(player: Node) -> bool:
	return player.has_method("is_swimming") and bool(player.call("is_swimming"))

func _set_swimming(player: Node, value: bool) -> void:
	if player.has_method("is_swimming") and _is_swimming(player) != value:
		player.set("swimming", value)

func _inside_xz(position3: Vector3) -> bool:
	var local := position3 - _anchor
	return local.x >= WATER_MIN_X and local.x <= WATER_MAX_X \
		and local.z >= -WATER_HALF_Z and local.z <= WATER_HALF_Z

func is_in_water(node) -> bool:
	if node == null or not (node is Node3D) or not is_instance_valid(node):
		return false
	var position3: Vector3 = node.global_position
	return _inside_xz(position3) and position3.y <= water_surface_y()

func floating_time(node) -> float:
	if node == null or not (node is Node3D) or not is_instance_valid(node):
		return -1.0
	var entry = _vehicles.get(node.get_instance_id())
	if entry != null:
		return float(entry["t"])
	return 0.0 if is_in_water(node) else -1.0

func is_sunk(vehicle) -> bool:
	if vehicle == null or not (vehicle is Node3D) or not is_instance_valid(vehicle):
		return false
	var entry = _vehicles.get(vehicle.get_instance_id())
	return entry != null and float(entry["sunk"]) >= 0.0

func sunk_count() -> int:
	var total := 0
	for id in _vehicles:
		var entry: Dictionary = _vehicles[id]
		if float(entry["sunk"]) >= 0.0 and is_instance_valid(instance_from_id(id)):
			total += 1
	return total

func is_player_swimming() -> bool:
	var player := _find_player()
	return player != null and _is_swimming(player)

## Saca al jugador del agua y lo deja en tierra firme, junto al muelle.
func return_to_dock(player) -> bool:
	if player == null or not (player is Node3D) or not is_instance_valid(player):
		return false
	player.global_position = swim_exit_position()
	_set_swimming(player, false)
	return true

func water_surface_y() -> float:
	return _anchor.y + WATER_Y

func stairs_position() -> Vector3:
	return _anchor + STAIRS_POSITION

func swim_exit_position() -> Vector3:
	return _anchor + EXIT_POSITION

func water_bounds() -> AABB:
	var size := Vector3(WATER_MAX_X - WATER_MIN_X, WATER_DEPTH, WATER_HALF_Z * 2.0)
	var corner := _anchor + Vector3(WATER_MIN_X, WATER_Y - WATER_DEPTH, -WATER_HALF_Z)
	return AABB(corner, size)
