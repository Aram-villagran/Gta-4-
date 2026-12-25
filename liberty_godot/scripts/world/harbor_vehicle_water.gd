extends RefCounted
## Un vehículo dentro del agua del puerto: flotación en cuatro esquinas, motor que se
## inunda, espuma y salida del conductor. Lo crea HarborWater cuando el coche entra.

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

var _forces := Buoyancy4PointSolver.create_force_buffer()
var _engine := EngineSubmersionState.new()
var _body: BodyDamage = null
var _half := DEFAULT_HALF
var _foam: CPUParticles3D = null
var _shore_x := 0.0
var _driver_out := false
var _pinned_here := false


func _init(vehicle: RigidBody3D, shore_x: float) -> void:
	_shore_x = shore_x
	_pinned_here = not vehicle.has_meta(FORCE_RIGID)
	vehicle.set_meta(FORCE_RIGID, true)
	_engine.configure_for_archetype(
		MxFleetIdentity.archetype_of(str(vehicle.get(&"vehicle_class"))))
	var extras := vehicle.get_node_or_null(^"VehicleExtras")
	if extras != null:
		_body = extras.body
		_half = _body.half_extents()
		if _body.water_power <= 0.0:
			_engine.engine_flooded = true
			_engine.flood_level = 1.0
	_foam = _build_foam()
	vehicle.add_child(_foam)


## `progress` va de 0 (acaba de entrar) a 1 (a punto de hundirse).
func float_step(vehicle: RigidBody3D, delta: float, time_s: float, progress: float) -> void:
	var lift := lerpf(BUOYANCY_START, BUOYANCY_END, clampf(progress, 0.0, 1.0))
	var volume := vehicle.mass / Buoyancy4PointSolver.WATER_DENSITY * lift
	var spin := vehicle.angular_velocity
	Buoyancy4PointSolver.accumulate_4point_forces(_forces, vehicle.global_transform,
		vehicle.linear_velocity, spin, _half, volume, time_s, _shore_x)
	var damp := vehicle.mass * _forces[Buoyancy4PointSolver.OutIdx.SUBMERGED_RATIO]
	var heave := vehicle.linear_velocity.y * damp * HEAVE_DAMP
	vehicle.apply_central_force(Vector3(_forces[0], _forces[1] - heave, _forces[2]))
	vehicle.apply_torque(Vector3(_forces[3], _forces[4], _forces[5]) - spin * damp * ROLL_DAMP)
	_flood(vehicle, delta, time_s)
	var depth := _forces[Buoyancy4PointSolver.OutIdx.MAX_CORNER_DEPTH]
	var speed := vehicle.linear_velocity.length()
	_foam.emitting = HarborWaveSolver.compute_wake_intensity(speed, depth) > WAKE_MIN


## Ya hundiéndose: el motor termina de inundarse y el conductor sale antes de que el
## coche desaparezca.
func sink_step(vehicle: RigidBody3D, delta: float, time_s: float) -> void:
	_foam.emitting = false
	_flood(vehicle, delta, time_s)
	if _driver_out or not vehicle.is_in_group(&"player_vehicle"):
		return
	if _engine.should_force_occupant_exit(vehicle.global_transform, time_s, _shore_x):
		_driver_out = true
		GlobalSignals.emit_vehicle_sunk(vehicle)


## El coche volvió a tierra. Un motor inundado sigue muerto hasta repararlo.
func release(vehicle: RigidBody3D) -> void:
	_foam.queue_free()
	if _pinned_here:
		vehicle.remove_meta(FORCE_RIGID)
	if _body != null and not _engine.engine_flooded:
		_body.set_water_power(vehicle, 1.0)


func _flood(vehicle: RigidBody3D, delta: float, time_s: float) -> void:
	if _engine.engine_flooded and _body != null and _body.water_power > 0.0:
		_engine.reset_flood_state()
	var was_flooded := _engine.engine_flooded
	var car := vehicle as VehicleBody3D
	var throttle := 0.0 if car == null or is_zero_approx(car.engine_force) else 1.0
	_engine.step_submersion(vehicle.global_transform, throttle, delta, time_s, _shore_x)
	if _body != null:
		_body.set_water_power(vehicle, _engine.get_water_power_multiplier())
	if _engine.engine_flooded and not was_flooded:
		var nose := vehicle.to_global(Vector3(0.0, 0.5, -_half.z * 0.85))
		ImpactFX.steam(vehicle.get_tree().root, nose)


func _build_foam() -> CPUParticles3D:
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
	foam.emission_box_extents = Vector3(_half.x, 0.05, _half.z)
	foam.direction = Vector3.UP
	foam.spread = 50.0
	foam.initial_velocity_min = 0.8
	foam.initial_velocity_max = 2.0
	return foam
