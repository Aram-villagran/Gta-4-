extends RigidBody3D
## Semáforo de intersección: se mantiene congelado como mobiliario fijo hasta
## que un disparo o un choque lo derriba; entonces cae como cuerpo rígido.

const HEIGHT := 5.2
const MASS := 240.0
const SENSOR_RADIUS := 2.3

var _broken := false
var _sensor: Area3D = null


func _ready() -> void:
	mass = MASS
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	collision_layer = 1
	collision_mask = 1
	linear_damp = 0.15
	angular_damp = 0.4
	add_to_group("traffic_lights")
	_build_geometry()
	_build_sensor()


func _build_geometry() -> void:
	# Poste, brazo y caja comparten el metal fijo; las lentes siguen emisivas.
	var pole_material := PbrMaterials.metal().duplicate() as StandardMaterial3D
	pole_material.albedo_color = Color(0.12, 0.13, 0.14)

	var pole := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.10
	cylinder.bottom_radius = 0.13
	cylinder.height = HEIGHT
	cylinder.material = pole_material
	pole.mesh = cylinder
	pole.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(pole)

	var arm := MeshInstance3D.new()
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(2.4, 0.12, 0.12)
	arm_mesh.material = pole_material
	arm.mesh = arm_mesh
	arm.position = Vector3(1.1, HEIGHT - 0.35, 0.0)
	add_child(arm)

	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(0.34, 0.95, 0.3)
	box_mesh.material = pole_material
	box.mesh = box_mesh
	box.position = Vector3(2.15, HEIGHT - 0.75, 0.0)
	add_child(box)

	var colors: Array[Color] = [
		Color(0.9, 0.1, 0.1), Color(1.0, 0.75, 0.1), Color(0.1, 0.85, 0.3)]
	for i in 3:
		var bulb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		var material := StandardMaterial3D.new()
		material.albedo_color = colors[i]
		material.emission_enabled = true
		material.emission = colors[i]
		material.emission_energy_multiplier = 5.0
		sphere.material = material
		bulb.mesh = sphere
		bulb.position = Vector3(2.15, HEIGHT - 0.45 - i * 0.28, -0.17)
		add_child(bulb)

	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, HEIGHT, 0.4)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(collision)


func _build_sensor() -> void:
	_sensor = Area3D.new()
	_sensor.name = "ImpactSensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 2
	# Solo detecta vehículos: que otras áreas no la detecten a ella.
	_sensor.monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = SENSOR_RADIUS
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, 0.0)
	_sensor.add_child(collision)
	_sensor.body_entered.connect(_on_body_entered)
	add_child(_sensor)


func _on_body_entered(body) -> void:
	if _broken or not body.is_in_group("vehicles"):
		return
	if body.linear_velocity.length() > 3.0:
		call_deferred("break_off", Vector3.ZERO)


func take_damage(_amount: float, impulse: Vector3 = Vector3.ZERO,
		_from_player: bool = false) -> void:
	call_deferred("break_off", impulse)


func break_off(impulse: Vector3 = Vector3.ZERO) -> void:
	if _broken:
		return
	_broken = true
	if _sensor != null:
		_sensor.set_deferred("monitoring", false)
	freeze = false
	collision_layer = 1
	collision_mask = 1
	var hit := impulse if impulse.length() > 0.01 else Vector3(1.0, 0.0, 0.3)
	apply_central_impulse(hit.normalized() * mass * 2.5 + Vector3.UP * mass * 0.4)
	apply_torque_impulse(Vector3(hit.z, 0.0, -hit.x) * mass * 4.0)


func is_broken() -> bool:
	return _broken
