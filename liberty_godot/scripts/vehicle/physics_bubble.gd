class_name PhysicsBubble
extends RefCounted
## Burbuja de física: solo los vehículos cerca del foco (jugador o cámara)
## simulan como cuerpo rígido; el resto queda congelado en modo cinemático y
## avanza analíticamente hacia su waypoint. Hook en traffic_vehicle.gd, justo
## después de `_check_recycle()`:
##   if PhysicsBubble.tick(self, delta): return
## Convive con sim_director.gd: más allá de 80 m él apaga el physics_process y
## es dueño del transform, así que el tramo cinemático real es 55–80 m y el
## reciclado sigue en manos de traffic_vehicle/sim_director.
## Congelado seguro: con FREEZE_MODE_KINEMATIC y ruedas en contacto,
## VehicleBody3D divide por masa inversa 0 y las ruedas dan rpm NaN. Se evita
## anulando velocidades y poniendo collision_mask = 0 mientras dura (las
## ruedas no encuentran suelo; el cuerpo sigue en su capa, visible a rayos y
## empujando a otros). Verificado headless en 240 frames con 2 ciclos.
## Estado en metadatos ("pb_kin", "pb_wake", "pb_speed", "pb_mask").

## Entrada a la burbuja a 55 m y salida a 60 m (histéresis anti-parpadeo).
const BUBBLE_RADIUS_SQ := 3025.0
const EXIT_RADIUS_SQ := 3600.0
## Cada cuántos physics frames se reevalúa la distancia de cada vehículo.
const EVAL_INTERVAL := 4
## Llegada al waypoint (12 m, igual que TURN_DISTANCE) y giro máximo (rad/s).
const WAYPOINT_REACHED_SQ := 144.0
const TURN_RATE := 1.6
## Aceleración con la que la velocidad cinemática converge a la objetivo.
const KIN_ACCEL := 4.0
const DEFAULT_SPEED := 12.0

const META_KIN := &"pb_kin"
const META_WAKE := &"pb_wake"
const META_SPEED := &"pb_speed"
const META_MASK := &"pb_mask"
const META_FORCE := &"force_rigid"

## Fuerza la física rígida en todos los vehículos (benchmark/pruebas).
static var force_rigid := false
## SpatialGrid opcional (ids = instance_id) que acelera wake_in_radius.
static var grid: RefCounted = null

## Contadores del physics frame en curso y del último frame completo.
static var active_count := 0
static var frozen_count := 0
static var last_active_count := 0
static var last_frozen_count := 0
static var _count_frame := -1

## Caché por physics frame del foco y de la amenaza policial.
static var _focus_frame := -1
static var _focus_pos := Vector3.ZERO
static var _has_focus := false
static var _threat := false
static var _player = null
static var _wanted: Node = null  # WantedManager, buscado solo si falta
const CityConfig := preload("res://scripts/world/city_config.gd")
# Barrido lejano (>80 m, coches sin script activo).
const SWEEP_INTERVAL := 15
static var _sweep_tree: SceneTree = null
static var far_frozen := 0


## Punto de entrada por tick. Devuelve true si el vehículo está en modo
## cinemático: el llamador debe saltarse raycasts, fuerzas y su IA.
static func tick(veh, delta: float) -> bool:
	if not (veh is RigidBody3D):
		return false
	var frame := Engine.get_physics_frames()
	if frame != _count_frame:
		_count_frame = frame
		last_active_count = active_count
		last_frozen_count = frozen_count
		active_count = 0
		frozen_count = 0
	# Temporizador de despertar.
	var wake: float = veh.get_meta(META_WAKE, 0.0)
	if wake > 0.0:
		veh.set_meta(META_WAKE, maxf(wake - delta, 0.0))
	# Sin meta (primer tick) el cuerpo es rígido: el valor por defecto basta.
	var kin: bool = veh.get_meta(META_KIN, false)
	# Evaluación repartida entre frames por instance_id; inmediata si despierta.
	if wake > 0.0 or _panicking(veh) \
			or (frame + (veh.get_instance_id() & 0xFFFF)) % EVAL_INTERVAL == 0:
		var rigid := needs_rigid(veh, get_focus_pos(veh.get_tree()))
		if rigid == kin:
			kin = not rigid
			_set_kinematic(veh, kin)
	if not kin:
		active_count += 1
		return false
	frozen_count += 1
	_advance(veh, delta)
	return true


## ¿Debe simular como cuerpo rígido? Llamar antes a get_focus_pos en el frame
## para que la caché de foco y amenaza esté al día.
static func needs_rigid(veh, focus_pos: Vector3) -> bool:
	if _pinned(veh) or not _has_focus:
		return true
	var dist_sq: float = veh.global_position.distance_squared_to(focus_pos)
	# Histéresis: el cinemático entra a 55 m, el rígido sale a 60 m.
	var kin: bool = veh.get_meta(META_KIN, false)
	return dist_sq <= (BUBBLE_RADIUS_SQ if kin else EXIT_RADIUS_SQ)


## ¿Lo tiene congelado la burbuja?
static func is_body_frozen(veh) -> bool:
	return is_instance_valid(veh) and veh is RigidBody3D \
		and bool(veh.get_meta(META_KIN, false)) and veh.freeze


## Garantiza que el cuerpo vuelve a la física rígida (máscara, freeze y
## velocidad de avance). Seguro de llamar aunque no esté congelado.
static func release(veh) -> void:
	if not is_instance_valid(veh) or not (veh is RigidBody3D):
		return
	if bool(veh.get_meta(META_KIN, false)) or veh.has_meta(META_MASK):
		_set_kinematic(veh, false)
	veh.set_meta(META_KIN, false)


## Despierta un vehículo (física rígida) durante `duration` segundos.
static func wake_vehicle(veh, duration: float = 3.0) -> void:
	if not is_instance_valid(veh) or not (veh is RigidBody3D):
		return
	veh.set_meta(META_WAKE, maxf(float(veh.get_meta(META_WAKE, 0.0)), duration))
	if veh.get_meta(META_KIN, false):
		_set_kinematic(veh, false)


## Despierta los vehículos a menos de `radius` de `origin` (disparos,
## explosiones, impactos). Usa `grid` si está asignada; si no, el grupo
## "vehicles". Devuelve cuántos despertó.
static func wake_in_radius(origin: Vector3, radius: float,
		duration: float = 3.0) -> int:
	var woken := 0
	if grid != null and grid.has_method(&"query_radius"):
		for id in grid.query_radius(origin, radius):
			var node = instance_from_id(id)
			if node is RigidBody3D:
				wake_vehicle(node, duration)
				woken += 1
		return woken
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 0
	var radius_sq := radius * radius
	for node in tree.get_nodes_in_group(&"vehicles"):
		if node is RigidBody3D \
				and node.global_position.distance_squared_to(origin) <= radius_sq:
			wake_vehicle(node, duration)
			woken += 1
	return woken


## Posición del jugador (sigue al coche cuando conduce) o de la cámara activa,
## cacheada por physics frame. Actualiza también la caché de amenaza.
static func get_focus_pos(tree: SceneTree) -> Vector3:
	var frame := Engine.get_physics_frames()
	if frame == _focus_frame or tree == null:
		return _focus_pos
	_focus_frame = frame
	if not is_instance_valid(_player):
		_player = tree.get_first_node_in_group(&"player")
	_has_focus = true
	if is_instance_valid(_player) and _player is Node3D:
		_focus_pos = _player.global_position
	else:
		var cam := tree.root.get_camera_3d()
		_has_focus = cam != null
		if _has_focus:
			_focus_pos = cam.global_position
	# Amenaza: WantedManager.stars (int) > 0.
	if not is_instance_valid(_wanted): _wanted = tree.root.get_node_or_null(^"WantedManager")
	var stars = _wanted.get(&"stars") if is_instance_valid(_wanted) else null
	_threat = stars is int and stars > 0
	return _focus_pos


## Pone a cero todos los contadores (inicio de una medición de benchmark).
static func reset_counters() -> void:
	active_count = 0
	frozen_count = 0
	last_active_count = 0
	last_frozen_count = 0


## Transición rígido <-> cinemático conservando la velocidad de avance.
static func _set_kinematic(veh, on: bool) -> void:
	veh.set_meta(META_KIN, on)
	var fwd: Vector3 = -veh.global_transform.basis.z
	if on:
		veh.set_meta(META_SPEED, maxf(veh.linear_velocity.dot(fwd), 0.0))
		# Sin velocidades ni máscara: las ruedas no tocan suelo y no hay NaN.
		veh.linear_velocity = Vector3.ZERO
		veh.angular_velocity = Vector3.ZERO
		if not veh.has_meta(META_MASK):
			veh.set_meta(META_MASK, veh.collision_mask)
		veh.collision_mask = 0
		veh.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		var here: Transform3D = veh.global_transform
		veh.freeze = true
		veh.global_transform = here  # sin esto Jolt lo devuelve a donde entró al árbol
	else:
		veh.freeze = false
		if veh.has_meta(META_MASK):
			veh.collision_mask = int(veh.get_meta(META_MASK))
			veh.remove_meta(META_MASK)
		veh.linear_velocity = fwd * float(veh.get_meta(META_SPEED, 0.0))
		veh.angular_velocity = Vector3.ZERO


## Avance analítico: gira con límite hacia el waypoint y avanza a la velocidad
## objetivo manteniendo la altura. Sin raíces ni asignaciones de memoria.
static func _advance(veh, delta: float) -> void:
	var xf: Transform3D = veh.global_transform
	var target = veh.get(&"ai_target_speed")
	var target_speed: float = target if target is float else DEFAULT_SPEED
	var speed := move_toward(float(veh.get_meta(META_SPEED, 0.0)), target_speed, KIN_ACCEL * delta)
	veh.set_meta(META_SPEED, speed)
	# Rumbo actual: -Z es el frente, así que yaw = atan2(z.x, z.z).
	var yaw := atan2(xf.basis.z.x, xf.basis.z.z)
	var wp = veh.get(&"_target_waypoint")
	if wp is Vector3:
		var dx: float = wp.x - xf.origin.x
		var dz: float = wp.z - xf.origin.z
		if dx * dx + dz * dz < WAYPOINT_REACHED_SQ:
			if veh.has_method(&"_pick_random_waypoint"):
				veh._pick_random_waypoint()
		else:
			var step := TURN_RATE * delta
			yaw += clampf(wrapf(atan2(-dx, -dz) - yaw, -PI, PI), -step, step)
	xf.basis = Basis(Vector3.UP, yaw)
	xf.origin += xf.basis.z * (-speed * delta)
	veh.global_transform = xf
	# Congelado no se mueve solo: la velocidad solo informa (atascos de sim_director).
	veh.linear_velocity = xf.basis.z * -speed


## Rígido sin importar la distancia: forzado, jugador, despierto o patrulla en amenaza.
static func _pinned(veh) -> bool:
	if force_rigid or veh.get_meta(META_FORCE, false):
		return true
	if _flag(veh, &"controlled") or _flag(veh, &"_override") \
			or veh.is_in_group(&"player_vehicle"):
		return true
	if float(veh.get_meta(META_WAKE, 0.0)) > 0.0 or _panicking(veh):
		return true
	# Fuera del mapa solo hay objetos de prueba (misma regla que sim_director).
	if not CityConfig.inside_map(veh.global_position):
		return true
	return _threat and (veh.is_in_group(&"police") or veh.is_in_group(&"police_vehicle"))


## Instala (una vez por árbol) el barrido lejano y los despertares globales.
static func install(tree: SceneTree) -> void:
	if tree == null or _sweep_tree == tree:
		return
	_sweep_tree = tree
	tree.physics_frame.connect(_sweep)
	var signals := tree.root.get_node_or_null(^"GlobalSignals")
	if signals == null:
		return
	signals.explosion.connect(func(pos: Vector3, radius: float, _dmg: float) -> void:
		wake_in_radius(pos, radius * 2.0)
		PedKinematics.wake_in_radius(pos, radius * 2.0))
	signals.vehicle_damaged.connect(func(veh, _dmg: float) -> void: wake_vehicle(veh))


## Más allá de 80 m sim_director apaga el script pero el cuerpo seguía en el
## solver con sus 4 ruedas: aquí se congela. Al volver, tick() lo gestiona.
static func _sweep() -> void:
	if Engine.get_physics_frames() % SWEEP_INTERVAL != 0 or _sweep_tree == null:
		return
	var step := float(SWEEP_INTERVAL) / float(Engine.physics_ticks_per_second)
	far_frozen = 0
	get_focus_pos(_sweep_tree)
	for veh in _sweep_tree.get_nodes_in_group(&"traffic"):
		if not (veh is RigidBody3D) or veh.is_physics_processing():
			continue
		var wake: float = veh.get_meta(META_WAKE, 0.0)
		if wake > 0.0:
			veh.set_meta(META_WAKE, maxf(wake - step, 0.0))
		if veh.get_meta(META_KIN, false):
			far_frozen += 1
		elif not _pinned(veh):
			_set_kinematic(veh, true)
			far_frozen += 1


## Pánico de traffic_vehicle (disparos < 40 m o take_damage) = despertar.
static func _panicking(veh) -> bool:
	var panic = veh.get(&"_panic_timer")
	return panic is float and panic > 0.0


## Lee una propiedad booleana opcional sin romper si no existe.
static func _flag(veh, prop: StringName) -> bool:
	var value = veh.get(prop)
	return value is bool and value
