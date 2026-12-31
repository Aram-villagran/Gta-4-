extends VehicleBody3D
## Patrulla policial: persigue, corta el paso y despliega oficiales a pie.

const VehicleMotion := preload("res://scripts/vehicle/vehicle_motion.gd")
const VehicleFX := preload("res://scripts/visual/vehicle_fx.gd")
const RoadGraph := preload("res://scripts/world/road_graph.gd")
const RoadGraphIndex := preload("res://scripts/world/road_graph_index.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const OfficerDeployer := preload("res://scripts/police/officer_deployer.gd")
const PatrolDriver := preload("res://scripts/police/patrol_driver.gd")
const PatrolTactics := preload("res://scripts/police/patrol_tactics_solver.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")
const WHEEL_RADIUS := 0.33
const WHEELBASE := 2.60
const TRACK_WIDTH := 1.55
const MAX_STEER := 0.62
const STEER_RATE := 3.0
const STEER_FADE_SPEED := 60.0
const STEER_FADE_MIN := 0.4
const ENGINE_FORCE_FACTOR := 0.7
const MAX_ENGINE_FORCE := 9000.0
const MAX_BRAKE_FORCE := 300.0
const BRAKE_FRONT_SHARE := 0.62
const REVERSE_FORCE := 2500.0
const REVERSE_SPEED_LIMIT := 5.0
const PARK_BRAKE := 900.0

const CHASE_SPEED := 24.0  # ~86 km/h
const PIT_RANGE := 14.0
const DEPLOY_RANGE := 20.0
const DEPLOY_COOLDOWN := 12.0
const SAFE_PATROL_SPEED := 12.0
## Por debajo de esta distancia se persigue en línea recta, sin callejero.
const PURSUIT_RANGE := 28.0
const LOS_RANGE := 90.0
const LOS_INTERVAL := 0.25
## Tras perder la vista este tiempo, patrulla la zona donde se le vio.
const LOST_PATROL_TIME := 8.0
## Adelanto con el que las patrullas cazadoras buscan cortar el paso.
const PREDICT_TIME := 2.5
const HUNTER_STARS := 3
const STUCK_TIME := 3.0
const STUCK_SPEED := 1.5
const REVERSE_TIME := 1.4
const ROUTE_REFRESH := 0.5
const PATROL_REFRESH := 6.0
const CROSS_REACHED := 12.0
const PATROL_PLAYER_CLEARANCE := 40.0
const PATROL_NEAR_OTHER := 40.0
const PATROL_REACH := 250.0

var _steer := 0.0
var _steer_input := 0.0
var _throttle := 0.0
var _braking := false
var _player_ref = null
var _deploy_timer := 0.0
var _officers_deployed := 0
var _max_officers := 2
var _override := false
## Lo conduce el jugador (game_manager): la IA se apaga, ver patrol_driver.gd.
var controlled := false:
	set(v):
		controlled = v
		PatrolDriver.on_control(self, v)
var _aim_point: Vector3 = Vector3.ZERO

var _route_target: Vector3 = Vector3.ZERO
var _route_timer := 0.0
var _patrol_target: Vector3 = Vector3.ZERO
var _patrol_timer := 0.0
var _last_known: Vector3 = Vector3.ZERO
var _los_timer := 0.0
var _has_los := false
var _lost_timer := 0.0
var _stuck_timer := 0.0
var _tactics := PatrolTactics.new()
var _reverse_timer := 0.0
var _reverse_steer := 0.0
var _hunter := false

@onready var _front_left: VehicleWheel3D = $WheelFrontLeft
@onready var _front_right: VehicleWheel3D = $WheelFrontRight
@onready var _rear_left: VehicleWheel3D = $WheelRearLeft
@onready var _rear_right: VehicleWheel3D = $WheelRearRight
@onready var _tires: Array[MeshInstance3D] = [
	$WheelFrontLeft/Tire, $WheelFrontRight/Tire, $WheelRearLeft/Tire, $WheelRearRight/Tire]


func _ready() -> void:
	add_to_group("police")
	add_to_group("vehicles")
	$Chassis.material_override = AutomotiveShader.paint({"color": Color(0.08, 0.1, 0.18)}, "police")
	VehicleFX.attach(self)


func _physics_process(delta: float) -> void:
	if controlled: PatrolDriver.read(self)
	if _override:
		var manual_speed := linear_velocity.dot(-global_transform.basis.z)
		_drive(manual_speed, delta)
		_apply_steering(delta)
		VehicleMotion.spin_tires(_tires, manual_speed, WHEEL_RADIUS, delta)
		return
	if not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player")
		if _player_ref == null: return
		_last_known = _player_ref.global_position
		_hunter = get_instance_id() % 2 == 0
	_deploy_timer = maxf(_deploy_timer - delta, 0.0)
	_update_senses(delta)
	var forward_speed := linear_velocity.dot(-global_transform.basis.z)
	_update_ai(forward_speed, delta)
	_drive(forward_speed, delta)
	_apply_steering(delta)
	VehicleMotion.spin_tires(_tires, forward_speed, WHEEL_RADIUS, delta)


## Línea de vista con raycast hasta 90 m, muestreada cuatro veces por segundo.
func _update_senses(delta: float) -> void:
	_los_timer -= delta
	if _los_timer > 0.0: return
	_los_timer = LOS_INTERVAL
	_has_los = _sees_player()
	_lost_timer = 0.0 if _has_los else _lost_timer + LOS_INTERVAL
	if _has_los:
		_last_known = _player_ref.global_position
		WantedManager.saw(_last_known, WantedManager.current_signature())


func _sees_player() -> bool:
	var from := global_position + Vector3.UP * 1.2
	var to: Vector3 = _player_ref.global_position + Vector3.UP * 1.0
	if from.distance_to(to) > LOS_RANGE: return false
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or to.distance_to(hit["position"]) < 1.2


func _update_ai(forward_speed: float, delta: float) -> void:
	var stars := WantedManager.stars
	var dist: float = (_player_ref.global_position if _has_los else WantedManager.search_center()).distance_to(global_position)
	var player_in_vehicle: bool = not _player_ref.visible
	_braking = false
	_aim_point = _chase_point(stars, delta)
	var forward := -global_transform.basis.z
	var dir_xz := Vector2(_route_target.x - global_position.x, _route_target.z - global_position.z)
	if dir_xz.length_squared() < 0.0001:
		dir_xz = Vector2(forward.x, forward.z)
	dir_xz = dir_xz.normalized()
	var pv := PatrolTactics.body_velocity(_player_ref)
	# Táctica O(1): rumbo, objetivo y próximo cruce del grafo (ya calculado).
	var mode := _tactics.step_patrol_tactics(global_position, dir_xz, _aim_point, Vector2(pv.x, pv.z), _route_target, SAFE_PATROL_SPEED, maxi(stars, WantedManager.heat_model.alert_level()))
	if mode != PatrolTactics.PATROL_CRUISE: _aim_point = _tactics.desired_pos
	var to_aim: Vector3 = _aim_point - global_position
	var angle := wrapf(atan2(to_aim.x, to_aim.z) - atan2(forward.x, forward.z), -PI, PI)
	_steer_input = clampf(angle / MAX_STEER, -1.0, 1.0)
	# La táctica manda la velocidad: el bloqueo puede frenar por debajo del crucero.
	var target_speed := _tactics.desired_speed_mps
	if dist < PIT_RANGE and player_in_vehicle and stars > 0 and _has_los and WantedManager.recognized():
		target_speed = maxf(target_speed, CHASE_SPEED * 1.2)
	_throttle = clampf((target_speed - forward_speed) * 0.1, 0.0, 1.0)
	if dist < DEPLOY_RANGE and _deploy_timer <= 0.0 and _officers_deployed < _max_officers \
			and not player_in_vehicle and stars > 0 and not GlobalSignals.is_player_dead and _has_los and WantedManager.recognized():
		_deploy_officers()
		_deploy_timer = DEPLOY_COOLDOWN
	_update_stuck(delta, forward_speed)
	if _reverse_timer > 0.0:
		_throttle = 0.0
		_braking = true
		_steer_input = _reverse_steer
	elif dist < 3.0 or (absf(angle) > 0.8 and forward_speed > 10.0):
		_braking = true
		_throttle = 0.0


## Punto al que apunta la patrulla: jugador, última posición o ronda.
func _chase_point(stars: int, delta: float) -> Vector3:
	var investigating := WantedManager.investigating()
	if stars <= 0 and not investigating:
		_update_patrol(delta)
		return _patrol_target
	if not _has_los and _lost_timer >= LOST_PATROL_TIME and not investigating:
		return _dry_point(AiScheduler.nearest_crossing(_last_known))
	var target: Vector3 = _dry_point(WantedManager.search_center() if investigating or WantedManager.recognized() else _last_known)
	if _has_los and WantedManager.recognized():
		target = _dry_point(_player_ref.global_position)
		if stars >= HUNTER_STARS and _hunter:
			target = _dry_point(target + PatrolTactics.body_velocity(_player_ref) * PREDICT_TIME)
	if target.distance_to(global_position) < PIT_RANGE and _has_los and not _player_ref.visible:
		target += _player_ref.global_transform.basis.x * 2.2
	_route_timer -= delta
	if _route_timer <= 0.0:
		_route_timer = ROUTE_REFRESH
		_route_target = _dry_point(RoadGraph.next_corner(global_position, target))
	return target if target.distance_to(global_position) <= PURSUIT_RANGE else _route_target


## Ronda normal: un cruce lejos del jugador y de las demás patrullas.
func _update_patrol(delta: float) -> void:
	_patrol_timer -= delta
	if _patrol_timer > 0.0 and global_position.distance_to(_patrol_target) > CROSS_REACHED: return
	_patrol_timer = PATROL_REFRESH * randf_range(0.75, 1.25)
	_patrol_target = _pick_crossing()
	_route_target = _patrol_target


func _pick_crossing() -> Vector3:
	var best := RoadGraph.nearest_crossing(global_position)
	var best_score := -INF
	for cross in RoadGraphIndex.ring_crossings(RoadGraph.graph(), global_position, 0.0, PATROL_REACH):
		var score := global_position.distance_to(cross)
		if cross.distance_to(WantedManager.search_center()) < PATROL_PLAYER_CLEARANCE:
			score -= 120.0
		for other in AiScheduler.nodes(&"police"):
			if other != self and other is Node3D \
					and cross.distance_to(other.global_position) < PATROL_NEAR_OTHER:
				score -= 60.0
		if score > best_score:
			best_score = score
			best = cross
	return best


## Punto seco: si cae al agua, el cruce más cercano.
func _dry_point(point: Vector3) -> Vector3:
	return RoadGraph.nearest_crossing(point) if CityConfig.over_water(point, 2.0) else point


## Sale de la reserva como recién llegada (police_spawner.gd).
func start_shift() -> void:
	_override = false
	_officers_deployed = 0
	_player_ref = null
	_has_los = false
	_lost_timer = 0.0


## 3 s con gas puesto y sin avanzar disparan una reversa corta con contravolante.
func _update_stuck(delta: float, forward_speed: float) -> void:
	if _reverse_timer > 0.0:
		_reverse_timer -= delta
		if _reverse_timer <= 0.0: _stuck_timer = 0.0
		return
	var moving := _throttle <= 0.05 or forward_speed > STUCK_SPEED
	_stuck_timer = 0.0 if moving else _stuck_timer + delta
	if _stuck_timer < STUCK_TIME: return
	_stuck_timer = 0.0
	_reverse_timer = REVERSE_TIME
	_reverse_steer = -signf(_steer_input) if absf(_steer_input) > 0.15 else 1.0
	_route_timer = 0.0


## Un oficial por tick (ver officer_deployer.gd) para no sumar dos _ready.
func _deploy_officers() -> void:
	OfficerDeployer.deploy(self, _player_ref)
	_officers_deployed += OfficerDeployer.SIDE_OFFSETS.size()


func _drive(forward_speed: float, delta: float) -> void:
	engine_force = 0.0
	var brake_force := 0.0
	if _braking and forward_speed > 0.6:
		brake_force = MAX_BRAKE_FORCE
	elif _braking and forward_speed > -REVERSE_SPEED_LIMIT:
		engine_force = REVERSE_FORCE
	elif _braking:
		brake_force = PARK_BRAKE
	elif _throttle > 0.0:
		# Jolt empuja +Z con fuerza positiva, se niega para avanzar hacia -Z.
		engine_force = -MAX_ENGINE_FORCE * ENGINE_FORCE_FACTOR * _throttle
	elif absf(forward_speed) < 1.0 or (_override and not controlled):
		brake_force = PARK_BRAKE

	VehicleMotion.apply_brakes(_front_left, _front_right, _rear_left, _rear_right,
			brake_force, BRAKE_FRONT_SHARE)


func _apply_steering(delta: float) -> void:
	var speed := linear_velocity.dot(-global_transform.basis.z)
	var fade := VehicleMotion.steer_fade(speed, STEER_FADE_SPEED, STEER_FADE_MIN)
	_steer = move_toward(_steer, _steer_input * MAX_STEER * fade, STEER_RATE * delta)
	VehicleMotion.apply_ackermann(_front_left, _front_right, _steer, WHEELBASE, TRACK_WIDTH)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


## Entrada programática para el banco de pruebas.
func set_input_override(throttle: float, braking: bool, steer: float) -> void:
	_override = true
	_throttle = clampf(throttle, 0.0, 1.0)
	_braking = braking
	_steer_input = clampf(steer, -1.0, 1.0)


func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if from_player: WantedManager.add_crime("police_shot")
