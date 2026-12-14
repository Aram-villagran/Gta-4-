extends Node
## Rebanada 8c: oclusión volumétrica de la cámara y suelo bajo la puerta.
## La esfera de camera_occlusion.gd no deja la lente detrás de una pared
## delgada, ni al rozar una esquina en L, ni al acercarse rápido a un muro; y
## el rayo de vehicle_boarding.gd ignora al jugador que está encima de la puerta.
## Se ejecuta desde tools/slice2_smoke.gd en una zona aislada.

const CameraOcclusion := preload("res://scripts/game/camera_occlusion.gd")
const Boarding := preload("res://scripts/player/vehicle_boarding.gd")
const ZONE := Vector3(-640.0, 0.0, -640.0)
const PIVOT_HEIGHT := 1.6
const THIN := 0.15
const WALL_SIZE := Vector3(6.0, 4.0, THIN)
const WALL_DISTANCE := 1.5
const ARM := 4.0
## La esquina queda a 0,12 m del eje: un rayo pasa limpio, la esfera no.
const GRAZE := 0.12
const FAST_STEP := 0.9
const FAST_FRAMES := 8
const FRAME := 1.0 / 60.0
const FLOOR_TOP := 0.5
## Cápsula baja: el rayo nace por encima de ella y la tocaría si no se excluyera.
const CAPSULE_HEIGHT := 1.2
const DOOR_TOLERANCE := 0.15
const EPS := 0.01

var _tree: SceneTree = null
var _check: Callable = Callable()
var _steps: Array = []
var _step: int = 0
var _wait: float = 0.0
var _bodies: Array[Node] = []
var _player: CharacterBody3D = null
var _car: VehicleBody3D = null
var _boarding: Node3D = null


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_steps = [
		[_setup, 0.2], [_thin_wall, 0.0], [_corner_graze, 0.0],
		[_fast_approach, 0.0], [_door_floor, 0.0], [_cleanup, 0.0],
	]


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
		_wait = float(step[1])
		if _wait > 0.0:
			return


## Pared delgada al frente, pared de esquina a un lado, suelo, coche y jugador.
func _setup() -> void:
	print("[48c] Cámara volumétrica y suelo de la puerta")
	_add_box(ZONE + Vector3(0.0, -0.5 + FLOOR_TOP, 0.0), Vector3(40.0, 1.0, 40.0))
	_add_box(_pivot() + Vector3(0.0, 0.0, WALL_DISTANCE), WALL_SIZE)
	var corner_x: float = 10.0 + WALL_SIZE.x * 0.5 + GRAZE
	_add_box(ZONE + Vector3(corner_x, PIVOT_HEIGHT, WALL_DISTANCE + 10.0), WALL_SIZE)
	_car = VehicleBody3D.new()
	_car.freeze = true
	_add_body(_car, Vector3(14.0, FLOOR_TOP + 0.6, -10.0), Vector3(2.0, 1.2, 4.0))
	_player = CharacterBody3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.height = CAPSULE_HEIGHT
	_attach(_player, capsule, ZONE + Vector3(10.0, FLOOR_TOP + CAPSULE_HEIGHT * 0.5, -10.0))
	_boarding = Boarding.new()
	_tree.root.add_child(_boarding)
	_bodies.append(_boarding)
	_boarding.call("setup", _player, _boarding)
	_boarding.set("_vehiculo", _car)


func _thin_wall() -> void:
	var occlusion: CameraOcclusion = _occlusion()
	var pivot: Vector3 = _pivot()
	var free: float = occlusion.free_length(_space(), pivot, pivot + Vector3.BACK * ARM)
	var face: float = WALL_DISTANCE - THIN * 0.5
	_check.call(free <= face - CameraOcclusion.RADIUS + EPS,
		"pared de 0,15 m: la esfera se detiene antes de la cara (%.2f m)" % free)
	_check.call(free > 0.0, "pared de 0,15 m: el brazo no colapsa al pivote")


func _corner_graze() -> void:
	var pivot: Vector3 = ZONE + Vector3(10.0, PIVOT_HEIGHT, 10.0)
	var desired: Vector3 = pivot + Vector3.BACK * (WALL_DISTANCE + ARM)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pivot, desired, CameraOcclusion.WORLD_MASK)
	_check.call(_space().intersect_ray(ray).is_empty(), "esquina en L: un rayo fino pasa sin tocarla")
	var free: float = _occlusion().free_length(_space(), pivot, desired)
	_check.call(free < pivot.distance_to(desired) - EPS,
		"esquina en L: la esfera roza el canto y recorta (%.2f m)" % free)


## El objetivo avanza de golpe hacia el muro: el recorte nunca va un frame tarde.
func _fast_approach() -> void:
	var occlusion: CameraOcclusion = _occlusion()
	var face_z: float = _pivot().z + WALL_DISTANCE - THIN * 0.5
	var start: Vector3 = _pivot() + Vector3.FORWARD * ARM
	var worst: float = -INF
	for frame in FAST_FRAMES:
		var pivot: Vector3 = start + Vector3.BACK * FAST_STEP * float(frame)
		if pivot.z >= face_z - CameraOcclusion.RADIUS:
			break
		var clear: float = occlusion.free_length(_space(), pivot, pivot + Vector3.BACK * ARM)
		var lens: Vector3 = pivot + Vector3.BACK * occlusion.smoothed(clear, FRAME)
		worst = maxf(worst, lens.z + CameraOcclusion.RADIUS - face_z)
	_check.call(worst <= EPS, "acercamiento rápido: la lente nunca cruza el muro (%.2f m)" % worst)


## El jugador está de pie justo sobre el punto de la puerta.
func _door_floor() -> void:
	var point: Vector3 = Vector3(_player.global_position.x, FLOOR_TOP, _player.global_position.z)
	var height: float = float(_boarding.call("_altura_suelo", point))
	var error: float = absf(point.y + height - FLOOR_TOP)
	_check.call(error < DOOR_TOLERANCE,
		"puerta con jugador encima: Y del suelo (error %.2f m)" % error)


func _cleanup() -> void:
	for body in _bodies:
		if body != null and is_instance_valid(body):
			body.free()
	_bodies.clear()
	_player = null
	_car = null
	_boarding = null


func _occlusion() -> CameraOcclusion:
	var occlusion: CameraOcclusion = CameraOcclusion.new()
	var ignored: Array[Node] = [_player, _car]
	occlusion.set_excluded(ignored)
	return occlusion


func _pivot() -> Vector3:
	return ZONE + Vector3(0.0, PIVOT_HEIGHT, 0.0)


func _space() -> PhysicsDirectSpaceState3D:
	return _tree.root.get_world_3d().direct_space_state


func _add_box(center: Vector3, size: Vector3) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	_add_body(body, center - ZONE, size)


func _add_body(body: CollisionObject3D, offset: Vector3, size: Vector3) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	_attach(body, box, ZONE + offset)


func _attach(body: CollisionObject3D, shape: Shape3D, at: Vector3) -> void:
	body.collision_layer = 1
	body.collision_mask = 0
	var holder: CollisionShape3D = CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	_tree.root.add_child(body)
	(body as Node3D).global_position = at
	_bodies.append(body)
