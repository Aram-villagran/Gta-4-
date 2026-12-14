extends Node3D
## Tormentas periódicas: lluvia visual, asfalto mojado, menos agarre en las
## ruedas y peatones que huyen. Grupo "weather_system". Procedural y apto para
## headless: la lluvia vive en un MultiMesh y no crea nodos durante el juego.
## Ciclo automático: 120 s de calma y 25 s de tormenta, por acumulador de delta.
const CYCLE_SECONDS := 120.0
const STORM_SECONDS := 25.0
const FRICTION_MULT := 0.75
## Lluvia: 80 gotas finas alrededor del jugador, radio 30 m y altura 18 m.
const RAIN_DROPS := 80
const RAIN_RADIUS := 30.0
const RAIN_HEIGHT := 18.0
const RAIN_FALL_SPEED := 26.0
const RAIN_DROP_SIZE := Vector3(0.02, 0.6, 0.02)
## Asfalto mojado y revisión periódica de vehículos.
const DISTRICT_SIZE := 600.0
const ASPHALT_Y := 0.02
const WET_SCAN_INTERVAL := 2.0
## Peatones: pánico a 80 m a la redonda, como máximo 40.
const PANIC_RADIUS := 80.0
const MAX_SHELTERING := 40

var _cycle := CYCLE_SECONDS
var _storm_duration := STORM_SECONDS
var _cycle_accum := 0.0
var _storm_remaining := 0.0
var _wet_scan_accum := 0.0
var _storming := false
var _built := false
var _affected_wheels := 0
var _sheltering := 0
var _rain: MultiMeshInstance3D = null
var _rain_drops: Array[Vector3] = []
var _rain_speeds: PackedFloat32Array = PackedFloat32Array()
var _rain_basis := Basis(Vector3(1.0, 0.0, 0.0), 0.1)
var _rng := RandomNumberGenerator.new()
var _wet_asphalt: MeshInstance3D = null
## id de instancia -> WeakRef del vehículo con las ruedas mojadas.
var _wet_vehicles: Dictionary = {}

func _init() -> void:
	# El grupo queda disponible incluso antes de entrar al árbol.
	add_to_group("weather_system")
## Coloca el contenedor en el distrito. Lluvia y asfalto son globales.
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	position = anchor
func _ready() -> void:
	if not _built:
		_build_rain()
		_build_wet_asphalt()
		_built = true
	_apply_storm_state()
func _process(delta: float) -> void:
	if not _built:
		return
	_update_cycle(delta)
	if _storming:
		_update_rain(delta)
func _exit_tree() -> void:
	# Al liberar el sistema, devuelve el agarre original de cada rueda.
	_restore_all_friction()
## Activa o apaga la tormenta. Idempotente. Si se llama antes de _ready, el
## estado se aplica al construir la lluvia.
func set_storm(active: bool) -> void:
	if _storming == active:
		return
	_storming = active
	if active:
		_storm_remaining = _storm_duration
		_cycle_accum = 0.0
		_wet_scan_accum = 0.0
	else:
		_storm_remaining = 0.0
	if _built:
		_apply_storm_state()

func is_storming() -> bool:
	return _storming
## Arranca una tormenta de inmediato (atajo de pruebas y de guion).
func force_storm() -> void:
	set_storm(true)
func storm_time_left() -> float:
	return maxf(_storm_remaining, 0.0) if _storming else 0.0
func cycle_seconds() -> float:
	return _cycle
func storm_duration() -> float:
	return _storm_duration
## Ajusta ciclo y duración para pruebas rápidas (mínimo 0.05 s).
func set_cycle_override(seconds: float) -> void:
	_cycle = maxf(seconds, 0.05)
func set_storm_duration(seconds: float) -> void:
	_storm_duration = maxf(seconds, 0.05)
	_storm_remaining = minf(_storm_remaining, _storm_duration)
func friction_multiplier() -> float:
	return FRICTION_MULT
func affected_wheels() -> int:
	return _affected_wheels
func wet_asphalt_visible() -> bool:
	return _wet_asphalt != null and _wet_asphalt.visible
func rain_visible() -> bool:
	return _rain != null and _rain.visible
func peds_sheltering() -> int:
	return _sheltering
## Aplica el multiplicador de lluvia de cada rueda vía GripModifierStack.
## El multiplicador es idempotente: reaplicar la tormenta no multiplica dos veces.
func apply_friction_to(vehicle) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if not (vehicle is Node3D):
		return
	var node := vehicle as Node3D
	_wet_vehicles[node.get_instance_id()] = weakref(node)
	for child in node.get_children():
		if not (child is VehicleWheel3D):
			continue
		var wheel := child as VehicleWheel3D
		var garage_mult: float = float(wheel.get_meta(GripModifierStack.META_GARAGE, 1.0))
		var base_grip: float = wheel.wheel_friction_slip / maxf(garage_mult, 0.01)
		wheel.wheel_friction_slip = GripModifierStack.set_weather_multiplier(wheel, FRICTION_MULT, base_grip)
	_recount_wheels()
## Devuelve a las ruedas del vehículo su agarre sin el multiplicador de lluvia.
func restore_friction(vehicle) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if not (vehicle is Node3D):
		return
	var node := vehicle as Node3D
	_restore_wheels(node)
	_wet_vehicles.erase(node.get_instance_id())
	_recount_wheels()

func _update_cycle(delta: float) -> void:
	_cycle_accum += delta
	if _storming:
		_storm_remaining -= delta
		_wet_scan_accum += delta
		if _wet_scan_accum >= WET_SCAN_INTERVAL:
			_wet_scan_accum = 0.0
			_apply_all_friction()
		if _storm_remaining <= 0.0:
			set_storm(false)
		return
	if _cycle_accum >= _cycle:
		set_storm(true)
func _apply_storm_state() -> void:
	if _rain != null:
		_rain.visible = _storming
	if _wet_asphalt != null:
		_wet_asphalt.visible = _storming
	if _storming:
		_reset_rain(_player_position())
		_apply_all_friction()
		_panic_pedestrians()
	else:
		_restore_all_friction()
		_sheltering = 0

func _build_rain() -> void:
	_rng.seed = 20261206
	var drop_mesh := BoxMesh.new()
	drop_mesh.size = RAIN_DROP_SIZE
	var rain_material := StandardMaterial3D.new()
	rain_material.albedo_color = Color(0.68, 0.78, 0.92, 0.5)
	rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh.material = rain_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = drop_mesh
	multimesh.instance_count = RAIN_DROPS
	_rain = MultiMeshInstance3D.new()
	_rain.name = "RainMultiMesh"
	_rain.multimesh = multimesh
	_rain.top_level = true
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visible = false
	add_child(_rain)
	_rain.global_transform = Transform3D.IDENTITY
	_reset_rain(_player_position())

func _reset_rain(center: Vector3) -> void:
	if _rain == null or _rain.multimesh == null:
		return
	var multimesh := _rain.multimesh
	_rain_drops.clear()
	_rain_speeds.clear()
	for i in RAIN_DROPS:
		var offset := _rain_offset(center)
		var drop := Vector3(offset.x, _rng.randf_range(0.0, RAIN_HEIGHT), offset.z)
		_rain_drops.append(drop)
		_rain_speeds.append(_rng.randf_range(0.75, 1.25))
		multimesh.set_instance_transform(i, Transform3D(_rain_basis, drop))

## Baja cada gota y, al tocar el suelo, la recoloca sobre el jugador.
func _update_rain(delta: float) -> void:
	if _rain == null or _rain.multimesh == null:
		return
	var center := _player_position()
	var multimesh := _rain.multimesh
	for i in _rain_drops.size():
		var drop := _rain_drops[i]
		drop.y -= RAIN_FALL_SPEED * _rain_speeds[i] * delta
		if drop.y < 0.0:
			var offset := _rain_offset(center)
			drop = Vector3(offset.x, RAIN_HEIGHT, offset.z)
		_rain_drops[i] = drop
		multimesh.set_instance_transform(i, Transform3D(_rain_basis, drop))
## Punto aleatorio dentro del círculo de lluvia, a la altura del jugador.
func _rain_offset(center: Vector3) -> Vector3:
	var angle := _rng.randf_range(0.0, TAU)
	var radius := sqrt(_rng.randf()) * RAIN_RADIUS
	return Vector3(center.x + cos(angle) * radius, 0.0, center.z + sin(angle) * radius)
func _build_wet_asphalt() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(DISTRICT_SIZE, DISTRICT_SIZE)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.05, 0.08, 0.13, 0.25)
	material.metallic = 0.4
	material.roughness = 0.15
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plane.material = material
	_wet_asphalt = MeshInstance3D.new()
	_wet_asphalt.name = "WetAsphalt"
	_wet_asphalt.mesh = plane
	_wet_asphalt.top_level = true
	_wet_asphalt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wet_asphalt.visible = false
	add_child(_wet_asphalt)
	_wet_asphalt.global_transform = Transform3D(Basis(), Vector3(0.0, ASPHALT_Y, 0.0))
func _apply_all_friction() -> void:
	if not is_inside_tree():
		return
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		apply_friction_to(vehicle)
func _restore_all_friction() -> void:
	for key in _wet_vehicles.keys():
		var vehicle := _ref_vehicle(_wet_vehicles[key])
		if vehicle != null:
			_restore_wheels(vehicle)
	_wet_vehicles.clear()
	_affected_wheels = 0
func _restore_wheels(vehicle: Node3D) -> void:
	for child in vehicle.get_children():
		if not (child is VehicleWheel3D):
			continue
		var wheel := child as VehicleWheel3D
		wheel.wheel_friction_slip = GripModifierStack.set_weather_multiplier(wheel, 1.0, wheel.wheel_friction_slip)
## Recuenta las ruedas mojadas y descarta vehículos ya liberados.
func _recount_wheels() -> void:
	var total := 0
	for key in _wet_vehicles.keys():
		var vehicle := _ref_vehicle(_wet_vehicles[key])
		if vehicle == null:
			_wet_vehicles.erase(key)
			continue
		for child in vehicle.get_children():
			if child is VehicleWheel3D and child.has_meta(GripModifierStack.META_WEATHER) \
					and not is_equal_approx(float(child.get_meta(GripModifierStack.META_WEATHER, 1.0)), 1.0):
				total += 1
	_affected_wheels = total
func _ref_vehicle(ref) -> Node3D:
	if ref is WeakRef:
		var obj: Object = (ref as WeakRef).get_ref()
		if obj != null and is_instance_valid(obj) and obj is Node3D:
			return obj as Node3D
	return null

## Hace huir a los peatones cercanos, con un tope para no recorrer sin fin.
func _panic_pedestrians() -> void:
	_sheltering = 0
	if not is_inside_tree():
		return
	var center := _player_position()
	var max_sq := PANIC_RADIUS * PANIC_RADIUS
	for ped in get_tree().get_nodes_in_group("pedestrians"):
		if _sheltering >= MAX_SHELTERING:
			break
		if not (ped is Node3D):
			continue
		var body := ped as Node3D
		if body.global_position.distance_squared_to(center) > max_sq:
			continue
		if ped.has_method("trigger_panic"):
			ped.trigger_panic()
			_sheltering += 1
func _player_position() -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player")
	if player is Node3D:
		return (player as Node3D).global_position
	return Vector3.ZERO
