extends RigidBody3D
## Semáforo de intersección: se mantiene congelado como mobiliario fijo hasta
## que un disparo o un choque lo derriba; entonces cae como cuerpo rígido.

const SimClockScript := preload("res://scripts/core/sim_clock.gd")
const HEIGHT := 5.2
const MASS := 240.0
const SENSOR_RADIUS := 2.3

## Ciclo determinista de la fase: 24 s por vuelta. El verde y el ámbar duran
## 10 s y 3 s; el resto (11 s) es rojo, que absorbe el segundo de todo rojo.
const CYCLE := 24.0
const GREEN_TIME := 10.0
const YELLOW_TIME := 3.0
const RED_TIME := CYCLE - GREEN_TIME - YELLOW_TIME
const HALF_CYCLE := CYCLE * 0.5
## Revisión de las lentes: 5 veces por segundo, no cada cuadro.
const REFRESH_INTERVAL := 0.2
const LENS_ON_ENERGY := 5.0
const LENS_OFF_ENERGY := 0.12
const LENS_RED := 0
const LENS_AMBER := 1
const LENS_GREEN := 2

var _broken := false
var _sensor: Area3D = null
var _lens_materials: Array[StandardMaterial3D] = []
var _lens_bulbs: Array[MeshInstance3D] = []
## Eje (X o Z) al que este semáforo da el verde, deducido de su orientación.
var _controls_x := true
## Desfase en segundos: media vuelta en los cruces de paridad impar.
var _phase_offset := 0.0
var _refresh_timer := 0.0
## Lente encendida ahora mismo (-1: ninguna). Evita resubir materiales sin cambios.
var _shown_lens := -1
var _sim_clock = SimClockScript.new()
## Registro de aproximaciones compartido: solo manda con preempción activa.
var _preemption_registry: IntersectionApproachRegistry = null


func _ready() -> void:
	mass = MASS
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	collision_layer = 1
	collision_mask = 1
	linear_damp = 0.15
	angular_damp = 0.4
	add_to_group("traffic_lights")
	_setup_cycle()
	_bind_fleet_registry()
	_build_geometry()
	_build_sensor()
	_apply_lens_phase()


func _process(delta: float) -> void:
	_sim_clock.tick(delta)
	if _broken or _lens_materials.is_empty():
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_INTERVAL
	_apply_lens_phase()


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
		# Orden: 0 rojo, 1 ámbar, 2 verde (de arriba abajo).
		_lens_materials.append(material)
		_lens_bulbs.append(bulb)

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


# --- Fase y regulación -----------------------------------------------------

## Fija qué eje manda este semáforo (la calle a la que miran las lentes) y el
## desfase: media vuelta en las celdas de 10 m con paridad impar.
func _setup_cycle() -> void:
	# Las lentes miran hacia el -Z local; la dirección dominante de esa mirada
	# marca el eje regulado (X o Z).
	var facing := -global_transform.basis.z
	_controls_x = absf(facing.x) > absf(facing.z)
	var cell := int(round(position.x / 10.0)) + int(round(position.z / 10.0))
	_phase_offset = HALF_CYCLE if cell % 2 != 0 else 0.0


## Posición dentro del ciclo, en segundos [0, CYCLE). Determinista: sale del
## SimClock acumulado por delta y del desfase fijo, sin reloj de pared ni azar.
func _cycle_position() -> float:
	return fposmod(_sim_clock.now_sec + _phase_offset, CYCLE)


## Enlaza el registro de aproximaciones de la flota. Sin enlace (o sin
## preempción activa en él) el semáforo sigue su ciclo propio.
func bind_preemption_registry(registry: IntersectionApproachRegistry) -> void:
	_preemption_registry = registry


func _bind_fleet_registry() -> void:
	var fleet = get_tree().get_first_node_in_group("traffic_fleet")
	if fleet != null and fleet.has_method("approach_registry"):
		bind_preemption_registry(fleet.call("approach_registry"))


## Fase que impone la preempción de emergencia para el eje de este
## semáforo, o "" si no hay preempción activa que mande.
func _preempted_phase() -> String:
	if _preemption_registry == null or not _preemption_registry.is_preemption_active():
		return ""
	var phase := _preemption_registry.get_phase()
	if phase == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE:
		return "red"
	var own_axis: int = IntersectionApproachRegistry.Axis.EAST_WEST if _controls_x else IntersectionApproachRegistry.Axis.NORTH_SOUTH
	if phase == IntersectionApproachRegistry.SignalPhase.NS_YELLOW or phase == IntersectionApproachRegistry.SignalPhase.EW_YELLOW:
		var yellow_axis: int = IntersectionApproachRegistry.Axis.NORTH_SOUTH if phase == IntersectionApproachRegistry.SignalPhase.NS_YELLOW else IntersectionApproachRegistry.Axis.EAST_WEST
		return "yellow" if own_axis == yellow_axis else "red"
	return "green" if _preemption_registry.is_axis_green(own_axis) else "red"


## Fase de la lente encendida en este semáforo para el eje que regula.
func light_phase() -> String:
	var preempted := _preempted_phase()
	if not preempted.is_empty():
		return preempted
	var t := _cycle_position()
	if t < GREEN_TIME:
		return "green"
	if t < GREEN_TIME + YELLOW_TIME:
		return "yellow"
	return "red"


## Segundos que le quedan a la fase actual (verde 10, ámbar 3, rojo 11).
func phase_time_left() -> float:
	var t := _cycle_position()
	if t < GREEN_TIME:
		return GREEN_TIME - t
	if t < GREEN_TIME + YELLOW_TIME:
		return GREEN_TIME + YELLOW_TIME - t
	return RED_TIME - (t - GREEN_TIME - YELLOW_TIME)


## ¿Está en rojo el eje horizontal dominante de `direction`? La altura se
## ignora. Un semáforo derribado devuelve false: ya no regula nada.
func is_red_for(direction: Vector3) -> bool:
	if _broken:
		return false
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return false
	var along_x := absf(flat.x) > absf(flat.z)
	if _preemption_registry != null and _preemption_registry.is_preemption_active():
		var axis: int = IntersectionApproachRegistry.Axis.EAST_WEST if along_x else IntersectionApproachRegistry.Axis.NORTH_SOUTH
		return not _preemption_registry.is_axis_green(axis)
	var own_red := light_phase() == "red"
	if along_x == _controls_x:
		return own_red
	# El eje complementario está en rojo justo cuando el propio no lo está,
	# así que siempre hay exactamente un eje con rojo.
	return not own_red


## Enciende solo la lente de la fase actual; las demás quedan casi apagadas.
## No se registran en DayNight porque este ciclo las reescribe cada cuadro y
## pisaría la fase; un semáforo debe leerse igual de día y de noche.
func _apply_lens_phase() -> void:
	var phase := light_phase()
	var lit := LENS_RED
	if phase == "green":
		lit = LENS_GREEN
	elif phase == "yellow":
		lit = LENS_AMBER
	if lit == _shown_lens:
		return
	_shown_lens = lit
	for i in _lens_materials.size():
		_lens_materials[i].emission_energy_multiplier = \
			LENS_ON_ENERGY if i == lit else LENS_OFF_ENERGY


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
