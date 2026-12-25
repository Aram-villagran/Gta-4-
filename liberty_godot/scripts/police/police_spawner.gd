extends Node3D
## Sistema policial: instancia patrullas en calles cercanas según el nivel de búsqueda.
## Una patrulla por estrella (máx. 4), recicladas al perder búsqueda.

const PATROL_SCENE := preload("res://scenes/police/police_patrol.tscn")
const CityConfig := preload("res://scripts/world/city_config.gd")
const VehicleSwapEvasion := preload("res://scripts/police/vehicle_swap_evasion.gd")
const SPAWN_MIN_DIST := 40.0
const SPAWN_MAX_DIST := 80.0
const MAX_PATROLS := 4
## Margen de seguridad alrededor de la lámina del puerto y sondas del respaldo.
const HARBOR_MARGIN := 4.0
const FALLBACK_PROBES := 12

var _player_ref = null
var _patrols: Array = []
var _spawn_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 555111
	add_child(VehicleSwapEvasion.new())


func _process(delta: float) -> void:
	if not is_instance_valid(_player_ref):
		_player_ref = get_tree().get_first_node_in_group("player")
		if _player_ref == null:
			return

	_cleanup_patrols()
	_spawn_timer = maxf(_spawn_timer - delta, 0.0)

	var wanted := WantedManager.stars
	if wanted <= 0:
		return

	if _patrols.size() < mini(wanted, MAX_PATROLS) and _spawn_timer <= 0.0:
		_spawn_patrol()
		_spawn_timer = 3.0


func _cleanup_patrols() -> void:
	var alive: Array = []
	for p in _patrols:
		if is_instance_valid(p):
			alive.append(p)
	_patrols = alive


func _spawn_patrol() -> void:
	var pos := _find_spawn_position()
	if pos == Vector3.ZERO:
		return
	var patrol = PATROL_SCENE.instantiate()
	add_child(patrol)
	patrol.global_position = pos + Vector3(0.0, 1.0, 0.0)
	patrol.rotation = Vector3(0.0, _rng.randf_range(-PI, PI), 0.0)
	_patrols.append(patrol)


func _find_spawn_position() -> Vector3:
	var player_pos: Vector3 = _player_ref.global_position
	for i in 10:
		var angle := _rng.randf_range(-PI, PI)
		var dist := _rng.randf_range(SPAWN_MIN_DIST, SPAWN_MAX_DIST)
		var candidate := player_pos + Vector3(cos(angle), 0.0, sin(angle)) * dist
		# La lámina del puerto no tiene suelo: descartar antes de lanzar el rayo.
		if _over_harbor_water(candidate):
			continue
		var space_state = get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(candidate + Vector3(0, 5, 0), candidate + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			if not _over_harbor_water(result.position):
				return result.position
	return _nearest_dry_crossing(player_pos)


## Cruce sin agua más cercano al jugador, con suelo confirmado por raycast.
func _nearest_dry_crossing(player_pos: Vector3) -> Vector3:
	var dry: Array[Vector3] = []
	for point in CityConfig.crossings():
		if not _over_harbor_water(point):
			dry.append(point)
	dry.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(player_pos) < b.distance_squared_to(player_pos))
	var space_state = get_world_3d().direct_space_state
	for i in mini(dry.size(), FALLBACK_PROBES):
		var point := dry[i]
		var query := PhysicsRayQueryParameters3D.create(point + Vector3(0, 5, 0), point + Vector3(0, -10, 0))
		query.collision_mask = 1
		var result = space_state.intersect_ray(query)
		if result and result.position.y > -1.0 and result.position.y < 2.0:
			return result.position
	return Vector3.ZERO


## ¿El punto cae sobre la lámina sin colisión (x 330..470, |z| <= 110)?
func _over_harbor_water(position3: Vector3) -> bool:
	return position3.x >= CityConfig.HARBOR_WATER_X - HARBOR_MARGIN \
		and position3.x <= CityConfig.HARBOR_MAX_X + HARBOR_MARGIN \
		and absf(position3.z) <= CityConfig.HARBOR_HALF_Z + HARBOR_MARGIN