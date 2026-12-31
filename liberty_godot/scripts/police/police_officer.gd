extends CharacterBody3D
## Oficial de policía a pie: persigue al jugador y dispara cuando está a tiro.

const CityConfig := preload("res://scripts/world/city_config.gd")
const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")
const MeleeReactions := preload("res://scripts/combat/melee_reactions.gd")
const PlayerCover := preload("res://scripts/combat/player_cover.gd")
const SquadCover := preload("res://scripts/police/squad_cover.gd")
const StreetClothes := preload("res://scripts/pedestrian/npc_street_clothes.gd")

## Velocidad de carrera persiguiendo y de ronda con cero estrellas.
const SPEED := 5.8
const WALK_SPEED := 2.2
const SHOOT_RANGE := 14.0
const LOS_RANGE := 90.0
const LOS_INTERVAL := 0.25
## La evasión se recalcula a ~11 Hz y se reutiliza el vector entre ticks.
const AVOID_INTERVAL := 0.09
const PROBE_ANGLE := TAU / 12.0               # 30° a cada lado de la marcha
const SHOOT_COOLDOWN := 0.9
const DAMAGE := 12.0
const GRAVITY := 9.8
const HEALTH := 60.0
const CORPSE_TIME := 12.0  # segundos que el cuerpo queda en escena antes de liberarse

# Material del trazador compartido por todos los disparos (antes uno nuevo por tiro).
static var _tracer_material: StandardMaterial3D
## Uniforme: &"mx" (México) o &"tx" (Texas). Vale antes o después de entrar al árbol.
@export var country := &"mx": set = set_country
var _player_target = null
var _squad := SquadCover.new()
var _health := HEALTH
var _shoot_timer := 0.0
var _aim_timer := 0.0
var _los_timer := 0.0
var _has_los := false
var _active := true
var _collision_shape: CollisionShape3D = null
var _mesh: Node3D = null
# Consultas compartidas: ni el parámetro de raycast ni las exclusiones se
# instancian por tick (solo se rellenan los mismos objetos).
var _ray_query := PhysicsRayQueryParameters3D.new()
var _ray_exclude: Array[RID] = []
var _no_exclude: Array[RID] = []
var _avoid_timer := 0.0
var _avoid_vector := Vector3.ZERO


func _ready() -> void:
	add_to_group("police_officers")
	add_to_group("peds_hostile")
	_collision_shape = $CollisionShape3D
	_mesh = $Visual
	set_country(country)
	if not GlobalSignals.wanted_level_changed.is_connected(_on_wanted_changed):
		GlobalSignals.wanted_level_changed.connect(_on_wanted_changed)


func set_country(value: StringName) -> void:
	country = value
	if _mesh != null:
		_mesh.set(&"country", value)


func set_player_target(target) -> void:
	_player_target = target


## Hostil solo con amenaza activa, el jugador reconocido y vivo. Así no se
## dispara a ciegas ni se reabre el caso con cero estrellas.
func _is_hostile() -> bool:
	return (WantedManager.threat >= 15.0 or WantedManager.stars > 0) \
		and WantedManager.recognized() and not GlobalSignals.is_player_dead


## Línea de vista a 4 Hz: la misma cadencia ligera que las patrullas.
func _update_senses(delta: float) -> void:
	_los_timer -= delta
	if _los_timer > 0.0:
		return
	_los_timer = LOS_INTERVAL
	if not is_instance_valid(_player_target):
		_player_target = get_tree().get_first_node_in_group("player")
	_has_los = _sees_player()
	if _has_los:
		WantedManager.saw(_player_target.global_position,
			WantedManager.current_signature())


func _sees_player() -> bool:
	if _player_target == null or not is_instance_valid(_player_target):
		return false
	var from := global_position + Vector3.UP * 1.2
	var to: Vector3 = _player_target.global_position + Vector3.UP * 1.0
	if from.distance_to(to) > LOS_RANGE:
		return false
	var hit := _cast(from, to, _no_exclude)
	return hit.is_empty() or to.distance_to(hit["position"]) < 1.2


## Raycast con el parámetro compartido: rellena y reutiliza `_ray_query`.
func _cast(from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	_ray_query.from = from
	_ray_query.to = to
	_ray_query.collision_mask = 1
	_ray_query.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(_ray_query)


## Desagro público: suelta el objetivo y exige el enfriamiento completo antes
## del siguiente disparo. Se llama al morir el jugador y al borrarse la búsqueda.
func reset_combat() -> void:
	_shoot_timer = SHOOT_COOLDOWN
	_aim_timer = 0.0
	_player_target = null


func _on_wanted_changed(level: int) -> void:
	if level <= 0:
		reset_combat()


## Quieto en su sitio, frenando y con gravedad: sin persecución ni disparos.
func _stand_guard(delta: float) -> void:
	var brake := 12.0 * delta
	velocity.x = move_toward(velocity.x, 0.0, brake)
	velocity.z = move_toward(velocity.z, 0.0, brake)
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


func _physics_process(delta: float) -> void:
	if not _active:
		return
	if has_meta(&"melee_t") and MeleeReactions.tick(self, delta): return  # golpe recibido
	_update_senses(delta)
	if not _is_hostile():
		_stand_guard(delta)
		return
	if not is_instance_valid(_player_target):
		_player_target = get_tree().get_first_node_in_group("player")
		if _player_target == null:
			return

	_shoot_timer = maxf(_shoot_timer - delta, 0.0)
	_aim_timer = maxf(_aim_timer - delta, 0.0)

	var focus: Vector3 = _player_target.global_position if _has_los else WantedManager.search_center()
	var to_target: Vector3 = focus - global_position
	to_target.y = 0.0
	var dist: float = to_target.length()
	var target_vel := _chase_velocity(to_target, dist, delta)
	velocity.x = target_vel.x
	velocity.z = target_vel.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()

	# Orientar hacia el objetivo
	if dist > 0.5:
		rotation.y = atan2(-to_target.x, -to_target.z)

	# Disparar
	if _has_los and dist <= SHOOT_RANGE and _shoot_timer <= 0.0 and _aim_timer <= 0.0:
		_shoot_at_target()


## Movimiento: mantener distancia media de tiro, apartándose de obstáculos.
func _chase_velocity(to_target: Vector3, dist: float, delta: float) -> Vector3:
	var seen = _player_target if _has_los else null
	if _squad.step(self, seen, WantedManager.stars, SHOOT_RANGE, SPEED, delta):
		return _squad.velocity
	var direction := to_target.normalized() if dist > 0.01 else Vector3.ZERO
	var speed := WALK_SPEED if WantedManager.stars <= 0 else SPEED
	var target_vel := Vector3.ZERO
	if dist > SHOOT_RANGE * 0.7:
		target_vel = direction * speed
	elif dist < SHOOT_RANGE * 0.3:
		target_vel = -direction * speed
	target_vel += _avoid_step(direction, delta) * speed
	# La bahía no tiene suelo: el oficial se detiene en el borde del muelle.
	if CityConfig.over_water(global_position + target_vel * delta, 0.5):
		return Vector3.ZERO
	return target_vel


## Evasión con throttle: recalcula a ~11 Hz y reutiliza el vector entre ticks.
func _avoid_step(direction: Vector3, delta: float) -> Vector3:
	_avoid_timer -= delta
	if _avoid_timer <= 0.0:
		_avoid_timer = AVOID_INTERVAL
		_avoid_vector = _avoidance(direction)
	return _avoid_vector


## Raycasts laterales a ±30°: si hay una pared al paso, se abre al otro lado.
func _avoidance(direction: Vector3) -> Vector3:
	if direction.length() < 0.1:
		return Vector3.ZERO
	_ray_exclude.resize(1)
	_ray_exclude[0] = get_rid()
	if _player_target is CollisionObject3D:
		_ray_exclude.resize(2)
		_ray_exclude[1] = _player_target.get_rid()
	var from := global_position + Vector3.UP * 1.0
	var right := Vector3(-direction.z, 0.0, direction.x)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var probe: Vector3 = direction.rotated(Vector3.UP, side * PROBE_ANGLE) * 2.5
		if not _cast(from, from + probe, _ray_exclude).is_empty():
			return right * -side
	return Vector3.ZERO


func _shoot_at_target() -> void:
	_shoot_timer = SHOOT_COOLDOWN
	var from := global_position + Vector3(0, 1.2, 0)
	var to: Vector3 = _player_target.global_position + Vector3(0, 1.0, 0)
	var dir: Vector3 = (to - from).normalized()
	if WantedManager.stars >= 4 and not _squad.line_clear(self, from, to):
		return  # Un compañero cruza la línea de tiro

	# Verificar línea de visión
	var result := _cast(from, to, _no_exclude)

	if not result.is_empty() and result.collider != _player_target:
		return  # Obstáculo en medio

	# Aplicar daño al jugador (si tiene método). El disparo es de la policía:
	# marcar `from_player` convertiría el impacto en un delito del propio jugador.
	if _player_target.has_method("take_damage"):
		PlayerCover.shoot(_player_target, DAMAGE, dir * 4.0, from)

	# Efecto de disparo
	SfxManager.play_gunshot(0, from)
	_spawn_shot_tracer(from, to)


func _spawn_shot_tracer(from: Vector3, to: Vector3) -> void:
	var line := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	line.mesh = mesh
	if _tracer_material == null:
		_tracer_material = StandardMaterial3D.new()
		_tracer_material.albedo_color = Color(1.0, 0.9, 0.3, 1.0)
		_tracer_material.emission_enabled = true
		_tracer_material.emission = Color(1.0, 0.8, 0.2, 1.0)
		_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override = _tracer_material
	get_tree().root.add_child(line)
	# Tween del trazo, no del oficial: si lo liberan antes, el trazo se borra igual.
	var tween := line.create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(line.queue_free)


func take_damage(amount: float, impulse: Vector3 = Vector3.ZERO, from_player: bool = false) -> void:
	if not _active:
		return
	_health -= amount
	if from_player:
		WantedManager.add_crime("police_shot")
	if _health <= 0.0:
		_die(impulse, from_player)


## Muerte por el jugador: delito `police_killed` (+40 en ThreatRules).
func _die(impulse: Vector3, from_player: bool = false) -> void:
	if from_player:
		WantedManager.add_crime("police_killed")
	_active = false
	set_physics_process(false)
	# Un agente muerto no cuenta como policía cerca (WantedManager) ni como
	# hostil, y se libera cuando acaba su ragdoll.
	remove_from_group("police_officers")
	remove_from_group("peds_hostile")
	get_tree().create_timer(CORPSE_TIME, false).timeout.connect(queue_free)
	if _collision_shape:
		_collision_shape.disabled = true
	if _mesh:
		_mesh.visible = false
	collision_layer = 0
	collision_mask = 0

	var ragdoll := RagdollSpawner.spawn(get_parent(), global_transform, null, impulse, 12.0, 0)
	if _mesh != null and ragdoll != null:
		StreetClothes.mirror(_mesh, ragdoll)
