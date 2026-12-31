class_name PedKinematics
extends RefCounted
## Cinemática LOD de peatones: sustituto drop-in de move_and_slide().
## Dentro de la burbuja del jugador (o en huida, herido, hostil o despierto)
## se usa move_and_slide() normal, fuera, integración analítica en XZ sin
## colisiones ni gravedad. Uso en pedestrian_ai.gd: PedKinematics.move(self, delta)

const Niveles := preload("res://scripts/world/sim_levels.gd")
## Por debajo de esta normal Y un contacto no cuenta como suelo.
const FLOOR_NORMAL_Y := 0.7
## Más allá, quien solo pasea resuelve colisiones un tick sí y otro no.
const ALTERNATE := 25.0
## Meta con el physics frame hasta el que el peatón va en física completa.
const META_WAKE := &"pk_wake"
## Meta interna: frame * 2 + 1 si ese frame fue completo.
const META_STATE := &"pk_st"
const ROLES_PATH := ^"Roles"
const CityConfig := preload("res://scripts/world/city_config.gd")

## Estado por peatón que su dueño reserva una vez (pedestrian_ai._pk): evita
## get_meta/set_meta y get_node_or_null en cada physics frame. Sin él, move()
## cae en las metas (compatibilidad con slice14 y llamadas sueltas).
class State:
	var st: int = -4
	var roles: Node = null
	## Hijos al buscar "Roles": theft_reaction lo añade en caliente, y solo
	## entonces cambia get_child_count() y se repite la búsqueda.
	var hijos: int = -1

## Contadores para benchmark (acumulados, reset_counters() los pone a cero).
static var full_count := 0
static var analytic_count := 0

## Caché de la posición del jugador por physics frame.
static var _cache_frame := -1
static var _player: Node3D = null
static var _player_pos := Vector3.ZERO
static var _has_player := false


## Mueve al peatón. Devuelve true si se usó move_and_slide() completo.
static func move(ped: CharacterBody3D, delta: float, state: State = null) -> bool:
	var frame := Engine.get_physics_frames()
	_refresh_player(ped, frame)
	var st: int = state.st if state != null else int(ped.get_meta(META_STATE, -4))
	var full := _needs_full(ped, frame, st, state)
	if state != null: state.st = frame * 2 + int(full)
	else: ped.set_meta(META_STATE, frame * 2 + int(full))
	if full:
		full_count += 1
		ped.move_and_slide()
		return true
	analytic_count += 1
	# Analítico: Y fija, sin gravedad acumulada ni colisiones.
	var v := ped.velocity
	v.y = 0.0
	ped.velocity = v
	ped.global_position += Vector3(v.x * delta, 0.0, v.z * delta)
	return false


## Fuerza física completa durante `duration` segundos.
static func wake(ped: Node, duration := 3.0) -> void:
	if not is_instance_valid(ped):
		return
	var until := Engine.get_physics_frames() \
		+ ceili(duration * Engine.physics_ticks_per_second)
	if until > int(ped.get_meta(META_WAKE, 0)):
		ped.set_meta(META_WAKE, until)


## Despierta a los peatones en un radio. Con `grid` (spatial_grid.gd) se
## asume que sus ids son instance ids, si no, recorre el grupo "pedestrians".
static func wake_in_radius(origin: Vector3, radius: float, duration := 3.0,
		grid: RefCounted = null) -> int:
	var woken := 0
	if grid != null and grid.has_method("query_radius"):
		for id in grid.call(&"query_radius", origin, radius):
			var ped := instance_from_id(id) as Node3D
			if ped != null and ped.is_in_group("pedestrians"):
				wake(ped, duration)
				woken += 1
		return woken
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return 0
	var radius_sq := radius * radius
	for ped in loop.get_nodes_in_group("pedestrians"):
		if ped is Node3D and ped.global_position.distance_squared_to(origin) <= radius_sq:
			wake(ped, duration)
			woken += 1
	return woken


static func reset_counters() -> void:
	full_count = 0
	analytic_count = 0


static func _needs_full(ped: CharacterBody3D, frame: int, st: int, state: State) -> bool:
	if not _has_player:
		return true
	# Primer frame o tras un hueco (downed, reciclado): refresca colisiones.
	if (st >> 1) != frame - 1:
		return true
	var was_full := (st & 1) == 1
	var limit := Niveles.RADIO[0] - (0.0 if was_full else Niveles.HISTERESIS)
	var d2 := ped.global_position.distance_squared_to(_player_pos)
	if d2 < limit * limit:
		return d2 < ALTERNATE * ALTERNATE or (frame + ped.get_instance_id()) % 2 == 0 \
			or ped.call(&"get_state") != "walk"
	if frame < int(ped.get_meta(META_WAKE, 0)):
		return true
	# Fuera del mapa solo hay objetos de prueba (misma regla que sim_director).
	if not CityConfig.inside_map(ped.global_position):
		return true
	# Huida/pánico ("flee") o cualquier estado distinto de "walk".
	if ped.call(&"get_state") != "walk":
		return true
	# Herido: menos vida que la máxima.
	var hp = ped.get(&"_health")
	var hp_max = ped.get(&"HEALTH")
	if hp != null and hp_max != null and hp < hp_max:
		return true
	# Combate: rol hostil (pandillero o camorrista).
	var roles := _roles(ped, state)
	if roles != null and roles.get(&"_hostile") == true:
		return true
	# Transición completo -> analítico: solo con contactos limpios de suelo,
	# para que get_slide_collision() rancio no contenga muros ni vehículos.
	return was_full and _dirty_contacts(ped)


## true si el peatón no pisa suelo o toca un muro o un vehículo.
static func _dirty_contacts(ped: CharacterBody3D) -> bool:
	if not ped.is_on_floor():
		return true
	for i in ped.get_slide_collision_count():
		var col := ped.get_slide_collision(i)
		if col.get_normal().y < FLOOR_NORMAL_Y:
			return true
		var other := col.get_collider() as Node
		if other != null and other.is_in_group("vehicles"):
			return true
	return false


## Nodo "Roles" cacheado en `state`, se busca de nuevo solo si cambian los hijos.
static func _roles(ped: Node, state: State) -> Node:
	if state == null: return ped.get_node_or_null(ROLES_PATH)
	var hijos: int = ped.get_child_count()
	if hijos != state.hijos or (state.roles != null and not is_instance_valid(state.roles)):
		state.hijos = hijos
		state.roles = ped.get_node_or_null(ROLES_PATH)
	return state.roles


static func _refresh_player(ped: Node, frame: int) -> void:
	if frame == _cache_frame:
		return
	_cache_frame = frame
	if not is_instance_valid(_player):
		_player = ped.get_tree().get_first_node_in_group("player") as Node3D
	_has_player = is_instance_valid(_player)
	if _has_player:
		_player_pos = _player.global_position
