extends Node
## Extras compartidos de cualquier vehículo: llantas que revientan, piezas
## desprendibles, eyección por parabrisas, control aéreo y chispas de choque.
## Se monta como hijo con VehicleExtras.attach(vehículo) y no depende de
## autoloads, así también funciona en las pruebas con -s.

signal ejected(direction: Vector3)

const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const CurbAssist := preload("res://scripts/vehicle/curb_assist.gd")
const CrashDamage := preload("res://scripts/vehicle/crash_damage.gd")
const BodyDamage := preload("res://scripts/vehicle/vehicle_body_damage.gd")

const IMPACT_LOSS := 7.0
const PART_LOSS := 12.0
const EJECT_LOSS := 15.0
const EJECT_SPEED := 25.0
## Sin cinturón hay que ir por encima de 90 km/h durante este tiempo.
const EJECT_TIME := 3.0
const PART_COOLDOWN := 0.6
const MAX_DETACHED := 4

var vehicle: VehicleBody3D = null
var _wheels: Array[VehicleWheel3D] = []
var _tires: Array[MeshInstance3D] = []
var _blown: Array[bool] = []
var _parts: Array[Dictionary] = []
var _detached := 0
var _driver = null
var _overspeed_time := 0.0
var _prev_speed := 0.0
var _prev_velocity := Vector3.ZERO
var _crash = CrashDamage.new()
var body := BodyDamage.new()
var _air_time := 0.0
var _part_cooldown := 0.0
var _ejected := false
var _curb := CurbAssist.new()

static func attach(target: Node3D) -> Node:
	var existing: Node = target.get_node_or_null("VehicleExtras")
	if existing != null:
		return existing
	var extras := Node.new()
	extras.name = "VehicleExtras"
	extras.set_script(load("res://scripts/vehicle/vehicle_extras.gd"))
	target.add_child(extras)
	return extras

func _ready() -> void:
	vehicle = get_parent() as VehicleBody3D
	if vehicle == null:
		return
	_curb.configure(vehicle.get(&"vehicle_class"))
	_collect_wheels()
	body.configure(vehicle, _chassis_size())
	_build_parts()
	# Diferido: quien monta el coche aún puede añadirle o fundirle piezas en este cuadro.
	body.prewarm.call_deferred(vehicle)

func _collect_wheels() -> void:
	for wheel_name in ["WheelFrontLeft", "WheelFrontRight",
			"WheelRearLeft", "WheelRearRight"]:
		var wheel := vehicle.get_node_or_null(wheel_name) as VehicleWheel3D
		if wheel == null:
			continue
		_wheels.append(wheel)
		_blown.append(false)
		_tires.append(wheel.get_node_or_null("Tire") as MeshInstance3D)

func _build_parts() -> void:
	var material := _body_material()
	var width := _chassis_size().x
	var length := _chassis_size().z
	# Bajo la chapa curva: a la altura de la caja asomarían como losas planas.
	var lid_y := -0.12 if vehicle.has_node(^"BezierShell") else 0.22
	var specs: Array = [
		["DoorLeft", Vector3(-width * 0.5, -0.02, -0.55), Vector3(0.05, 0.42, 1.25)],
		["DoorRight", Vector3(width * 0.5, -0.02, -0.55), Vector3(0.05, 0.42, 1.25)],
		["Hood", Vector3(0.0, lid_y, -length * 0.5 + 0.62), Vector3(width * 0.86, 0.06, 1.1)],
		["Trunk", Vector3(0.0, lid_y, length * 0.5 - 0.56), Vector3(width * 0.86, 0.06, 0.9)],
	]
	for spec in specs:
		var mesh := BoxMesh.new()
		mesh.size = spec[2]
		mesh.material = material
		var part := MeshInstance3D.new()
		part.name = spec[0]
		part.mesh = mesh
		part.position = spec[1]
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		vehicle.add_child(part)
		_parts.append({"node": part, "size": spec[2], "material": material})

func _body_material() -> Material:
	var chassis := vehicle.get_node_or_null("Chassis") as MeshInstance3D
	if chassis != null and chassis.mesh is BoxMesh:
		return (chassis.mesh as BoxMesh).material
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = Color(0.2, 0.22, 0.25)
	fallback.metallic = 0.5
	fallback.roughness = 0.4
	return fallback

func _chassis_size() -> Vector3:
	var chassis := vehicle.get_node_or_null("Chassis") as MeshInstance3D
	if chassis != null and chassis.mesh is BoxMesh:
		return (chassis.mesh as BoxMesh).size
	return Vector3(1.8, 0.5, 4.0)

func _physics_process(delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	_part_cooldown = maxf(_part_cooldown - delta, 0.0)
	# Congelado no hay choques: la burbuja y el director lo mueven por transform y
	# leer esos saltos como impactos lo dejaba sin capó ni puertas.
	if vehicle.freeze:
		reset_impact()
		return
	var speed := vehicle.linear_velocity.length()
	# El choque se evalúa antes de reiniciar _overspeed_time (que usa _on_crash).
	var loss := _prev_speed - speed
	if loss > IMPACT_LOSS and _prev_speed > 6.0:
		_on_crash(loss)
	sample_crash(vehicle.linear_velocity, delta)
	if speed > EJECT_SPEED:
		_overspeed_time += delta
	else:
		_overspeed_time = 0.0
	_prev_speed = speed
	_prev_velocity = vehicle.linear_velocity
	body.step(vehicle, speed, delta)
	_curb.step(vehicle, _wheels, delta)
	_update_air_control(delta)

## Daño estructural real por colisión: delta-v del tick por encima del roce
## leve pasa a VehicleHealth.take_damage(). La atribución queda en false para
## que un choque accidental no sume delitos falsos a la policía.
func sample_crash(velocity: Vector3, delta: float) -> void:
	if vehicle.freeze:
		_crash.reset()
		return
	var damage: float = _crash.step(velocity, delta)
	if damage <= 0.0:
		return
	body.hit(vehicle, _crash.last_change)
	var signals := get_node_or_null(^"/root/GlobalSignals")
	if signals != null and is_instance_valid(_driver):
		signals.call("emit_vehicle_crash", vehicle, _crash.last_delta_v)
	var health := vehicle.get_node_or_null(^"VehicleHealth")
	if health == null or not health.has_method("take_damage"):
		return
	health.call("take_damage", damage, Vector3.ZERO, false)

## W/S inclinan el auto en el aire, A/D lo hacen rodar. Solo al conducir.
func _update_air_control(delta: float) -> void:
	if _driver == null or not is_instance_valid(_driver):
		return
	var grounded := false
	for wheel in _wheels:
		if wheel.is_in_contact():
			grounded = true
			break
	if grounded:
		_air_time = 0.0
		return
	_air_time += delta
	if _air_time < 0.25 or vehicle.linear_velocity.length() < 2.0:
		return
	var pitch := 0.0
	if Input.is_physical_key_pressed(KEY_W):
		pitch -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		pitch += 1.0
	var roll := 0.0
	if Input.is_physical_key_pressed(KEY_A):
		roll += 1.0
	if Input.is_physical_key_pressed(KEY_D):
		roll -= 1.0
	if pitch == 0.0 and roll == 0.0:
		return
	var torque: Vector3 = vehicle.global_transform.basis * Vector3(pitch * 2.2, 0.0, roll * 3.0)
	vehicle.apply_torque_impulse(torque * vehicle.mass * 0.06)

func _on_crash(loss: float) -> void:
	var tree := get_tree()
	if tree != null:
		var point: Vector3 = vehicle.global_position \
			+ vehicle.global_transform.basis * Vector3(0.0, 0.3, -1.6)
		ImpactFX.sparks(tree.root, point, Vector3.UP)
	if loss > PART_LOSS and _part_cooldown <= 0.0:
		_detach_part()
	# Impacto frontal: la velocidad iba mayoritariamente hacia el morro (−Z).
	var forward_share := _prev_velocity.dot(-vehicle.global_transform.basis.z)
	var frontal := _prev_speed > 0.01 and forward_share > _prev_speed * 0.6
	if _driver != null and is_instance_valid(_driver) and not _ejected \
			and _overspeed_time >= EJECT_TIME and frontal and loss > EJECT_LOSS:
		_ejected = true
		emit_signal("ejected", -vehicle.global_transform.basis.z)

func _detach_part() -> void:
	for part in _parts:
		var node: MeshInstance3D = part["node"]
		if not is_instance_valid(node) or not node.visible:
			continue
		if _detached >= MAX_DETACHED:
			return
		_part_cooldown = PART_COOLDOWN
		_detached += 1
		var world: Transform3D = vehicle.global_transform * node.transform
		node.visible = false
		var tree := get_tree()
		if tree != null:
			ImpactFX.debris(tree.root, "Debris" + node.name, world,
				part["size"], part["material"], vehicle.linear_velocity)
		return

func set_driver(driver) -> void:
	_driver = driver
	_overspeed_time = 0.0
	_prev_velocity = Vector3.ZERO
	_prev_speed = 0.0
	_ejected = false


## Recolocar un coche (reciclado de tráfico) no es un choque: la velocidad
## anterior deja de contar para no desprender capó ni puertas al reaparecer.
func reset_impact() -> void:
	_prev_speed = 0.0
	_prev_velocity = Vector3.ZERO
	_overspeed_time = 0.0
	_crash.reset()

func clear_driver() -> void:
	_driver = null

## Reventón por disparo a la rueda. Devuelve true si el punto tocaba una llanta.
func hit_at(point: Vector3) -> bool:
	var best := -1
	var best_distance := 0.8
	for i in _wheels.size():
		var distance: float = point.distance_to(_wheels[i].global_position)
		if distance < best_distance:
			best_distance = distance
			best = i
	if best < 0:
		return false
	blow_tire(best)
	return true

func blow_tire(index: int) -> void:
	if index < 0 or index >= _wheels.size() or _blown[index]:
		return
	_blown[index] = true
	var wheel := _wheels[index]
	wheel.wheel_friction_slip *= 0.32
	wheel.suspension_stiffness *= 0.65
	var tire := _tires[index]
	if tire != null:
		tire.scale = Vector3(1.08, 0.62, 1.08)
	var tree := get_tree()
	if tree != null:
		ImpactFX.sparks(tree.root, wheel.global_position, Vector3.UP)
		ImpactFX.steam(tree.root, wheel.global_position)

func blow_random_tire() -> int:
	var intact: Array[int] = []
	for i in _blown.size():
		if not _blown[i]:
			intact.append(i)
	if intact.is_empty():
		return -1
	var index: int = intact[randi() % intact.size()]
	blow_tire(index)
	return index

## Tirón de dirección hacia el lado de las llantas reventadas (+ izquierda).
func steer_bias() -> float:
	var bias := 0.0
	for i in _wheels.size():
		if _blown[i]:
			bias += 0.32 if _wheels[i].position.x < 0.0 else -0.32
	return clampf(bias - body.steer_pull, -0.6, 0.6)

func repair_body() -> void:
	body.repair(vehicle)

func blown_count() -> int:
	var count := 0
	for value in _blown:
		if value:
			count += 1
	return count

func is_blown(index: int) -> bool:
	return index >= 0 and index < _blown.size() and _blown[index]

func detached_parts() -> int:
	return _detached
