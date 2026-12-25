extends RigidBody3D
## Mobiliario urbano que se derriba: congelado como objeto fijo hasta que un
## disparo, una explosión o un choque lo suelta y cae como cuerpo rígido. Quien
## lo use aporta la geometría. Es la base de semáforos y farolas.

## Rapidez del vehículo (m/s) a partir de la que el choque lo derriba.
const BREAK_SPEED := 3.0

var _broken := false
var _sensor: Area3D = null


func _ready() -> void:
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	collision_layer = 1
	collision_mask = 1
	linear_damp = 0.15
	angular_damp = 0.4


## Zona al pie del objeto que nota al vehículo justo antes del impacto.
func _build_sensor(radius: float) -> void:
	_sensor = Area3D.new()
	_sensor.name = "ImpactSensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 2
	# Solo detecta vehículos: que otras áreas no la detecten a ella.
	_sensor.monitorable = false
	var shape := SphereShape3D.new()
	shape.radius = radius
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 1.0, 0.0)
	_sensor.add_child(collision)
	_sensor.body_entered.connect(_on_body_entered)
	add_child(_sensor)


func _on_body_entered(body) -> void:
	if _broken or not body.is_in_group("vehicles"):
		return
	if body.linear_velocity.length() > BREAK_SPEED:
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
