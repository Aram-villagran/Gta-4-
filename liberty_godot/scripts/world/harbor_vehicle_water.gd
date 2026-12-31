extends RefCounted
## Plaza para un vehículo dentro del agua: flotación en cuatro esquinas, motor que se
## inunda, espuma y salida del conductor. HarborWater crea unas cuantas y las reutiliza.

const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const MxFleetIdentity := preload("res://scripts/vehicle/mx_fleet_identity.gd")
const BodyDamage := preload("res://scripts/vehicle/vehicle_body_damage.gd")
const DEFAULT_HALF := Vector3(0.95, 0.72, 2.25)
## Volumen desplazado, en múltiplos del que iguala el peso: el coche entra flotando
## alto y se va asentando, pese lo que pese.
const BUOYANCY_START := 2.2
const BUOYANCY_END := 1.3
## Freno extra por unidad de masa: con el del solver el coche rebotaba como una boya.
const HEAVE_DAMP := 4.0
const ROLL_DAMP := 1.5
const WAKE_MIN := 0.1
## A flote manda la física: con esta marca ni la burbuja congela el coche ni el
## director de simulación lo devuelve a su carril.
const FORCE_RIGID := &"force_rigid"

var busy := false
var vehicle: RigidBody3D = null
var volume := HarborWaveSolver.DRY
## Segundos desde que tocó el agua, los que lleva sin apoyar ruedas y los que lleva
## hundiéndose (-1 mientras flota).
var time := 0.0
var afloat := 0.0
var sunk := -1.0
## Espuma de la plaza: vive con HarborWater y sigue al coche.
var foam: CPUParticles3D = null

var _forces := Buoyancy4PointSolver.create_force_buffer()
var _engine := EngineSubmersionState.new()
var _body: BodyDamage = null
var _half := DEFAULT_HALF
var _wheels: Array[VehicleWheel3D] = []
var _driver_out := false
var _pinned_here := false


func enter(car: RigidBody3D, in_volume: int) -> void:
	busy = true
	vehicle = car
	volume = in_volume
	time = 0.0
	afloat = 0.0
	sunk = -1.0
	_driver_out = false
	_pinned_here = not car.has_meta(FORCE_RIGID)
	car.set_meta(FORCE_RIGID, true)
	_wheels.clear()
	for child in car.get_children():
		if child is VehicleWheel3D:
			_wheels.append(child)
	_engine.reset_flood_state()
	_engine.configure_for_archetype(
		MxFleetIdentity.archetype_of(str(car.get(&"vehicle_class"))))
	var extras := car.get_node_or_null(^"VehicleExtras")
	_body = extras.body if extras != null else null
	_half = _body.half_extents() if _body != null else DEFAULT_HALF
	foam.emission_box_extents = Vector3(_half.x, 0.05, _half.z)
	if _body != null and _body.water_power <= 0.0:
		_engine.engine_flooded = true
		_engine.flood_level = 1.0


## Vadeando: alguna rueda toca el fondo.
func is_wading() -> bool:
	for wheel in _wheels:
		if wheel.is_in_contact():
			return true
	return false


## `progress` va de 0 (acaba de entrar) a 1 (a punto de hundirse).
func float_step(delta: float, time_s: float, progress: float) -> void:
	if not vehicle.can_process():  # apagado por el simulador
		return
	var lift := lerpf(BUOYANCY_START, BUOYANCY_END, clampf(progress, 0.0, 1.0))
	var displaced := vehicle.mass / Buoyancy4PointSolver.WATER_DENSITY * lift
	var spin := vehicle.angular_velocity
	Buoyancy4PointSolver.accumulate_4point_forces(_forces, vehicle.global_transform,
		vehicle.linear_velocity, spin, _half, displaced, time_s, volume)
	var damp := vehicle.mass * _forces[Buoyancy4PointSolver.OutIdx.SUBMERGED_RATIO]
	var heave := vehicle.linear_velocity.y * damp * HEAVE_DAMP
	vehicle.apply_central_force(Vector3(_forces[0], _forces[1] - heave, _forces[2]))
	vehicle.apply_torque(Vector3(_forces[3], _forces[4], _forces[5]) - spin * damp * ROLL_DAMP)
	_flood(delta, time_s)
	var depth := _forces[Buoyancy4PointSolver.OutIdx.MAX_CORNER_DEPTH]
	var speed := vehicle.linear_velocity.length()
	foam.global_transform = vehicle.global_transform
	foam.emitting = HarborWaveSolver.compute_wake_intensity(speed, depth) > WAKE_MIN


## Ya hundiéndose: el motor termina de inundarse y el conductor sale antes de que el
## coche desaparezca.
func sink_step(delta: float, time_s: float) -> void:
	foam.emitting = false
	_flood(delta, time_s)
	if _driver_out or not vehicle.is_in_group(&"player_vehicle"):
		return
	if _engine.should_force_occupant_exit(vehicle.global_transform, time_s, volume):
		_driver_out = true
		GlobalSignals.emit_vehicle_sunk(vehicle)


## El coche volvió a tierra. Un motor inundado sigue muerto hasta repararlo.
func release() -> void:
	if _pinned_here:
		vehicle.remove_meta(FORCE_RIGID)
	if _body != null and not _engine.engine_flooded:
		_body.set_water_power(vehicle, 1.0)
	clear()


## Deja la plaza libre para el siguiente coche.
func clear() -> void:
	busy = false
	vehicle = null
	_body = null
	_wheels.clear()
	if is_instance_valid(foam):
		foam.emitting = false


func _flood(delta: float, time_s: float) -> void:
	if _engine.engine_flooded and _body != null and _body.water_power > 0.0:
		_engine.reset_flood_state()
	var was_flooded := _engine.engine_flooded
	var car := vehicle as VehicleBody3D
	var throttle := 0.0 if car == null or is_zero_approx(car.engine_force) else 1.0
	_engine.step_submersion(vehicle.global_transform, throttle, delta, time_s, volume)
	if _body != null:
		_body.set_water_power(vehicle, _engine.get_water_power_multiplier())
	if _engine.engine_flooded and not was_flooded:
		var nose := vehicle.to_global(Vector3(0.0, 0.5, -_half.z * 0.85))
		ImpactFX.steam(nose)


static func build_foam() -> CPUParticles3D:
	var drop := SphereMesh.new()
	drop.radius = 0.09
	drop.height = 0.18
	drop.radial_segments = 6
	drop.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.92, 0.97, 1.0, 0.7)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = material
	var foam := CPUParticles3D.new()
	foam.name = "WaterFoam"
	foam.mesh = drop
	foam.emitting = false
	foam.local_coords = false
	foam.amount = 28
	foam.lifetime = 0.9
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(DEFAULT_HALF.x, 0.05, DEFAULT_HALF.z)
	foam.direction = Vector3.UP
	foam.spread = 50.0
	foam.initial_velocity_min = 0.8
	foam.initial_velocity_max = 2.0
	return foam
