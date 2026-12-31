extends Node3D
## Fuego en el suelo, de barril, surtidor o molotov: daño de área por pulsos y llamas.
## Son cuatro nodos fijos que se reciclan. Sin pantalla solo corre el daño.

const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const FxPool := preload("res://scripts/visual/fx_pool.gd")
const SELF_PATH := "res://scripts/combat/ground_fire.gd"

const COPIES := 4
const FIRE_TIME := 4.0
const TICK := 0.5
const DAMAGE_PER_SECOND := 9.0
const MOLOTOV_TICK := 0.4
## Un cuerpo grande puede rozar el área con su centro lejos: ese no se quema.
const REACH_MARGIN := 0.8

static var _pool: Array = []
static var _turn := 0

var _host: Node3D = null
var _owner_ref = null
var _by_player := false
var _molotov := false
var _damage := 0.0
var _period := TICK
var _left := 0.0
var _tick := 0.0
var _clock := 0.0
var _sphere := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _seen: Dictionary = {}
var _flames: GPUParticles3D = null
var _lamp: OmniLight3D = null


static func warm_up() -> void:
	_pool.resize(COPIES)
	for slot in COPIES:
		if not is_instance_valid(_pool[slot]):
			_pool[slot] = load(SELF_PATH).new()
			FxPool.shared().add_child(_pool[slot])


## Fuego de barril o surtidor: 4 s a 9 de daño por segundo y una columna de humo.
static func spawn(host: Node3D, center: Vector3, size: float = 2.0) -> void:
	if host == null or not host.is_inside_tree():
		return
	var fire := _take()
	fire._begin(host, center, size, FIRE_TIME)
	fire._set_burn(DAMAGE_PER_SECOND * TICK, TICK, null, false)
	fire._show_flames(0.5)
	FxPool.play(FxPool.SMOKE, center)


## Fuego de molotov: pulsos de `damage` con empujón, atribuidos a `owner`.
static func molotov(host: Node3D, center: Vector3, size: float, duration: float,
		damage: float, owner) -> Node3D:
	if host == null or not host.is_inside_tree():
		return null
	var fire := _take()
	fire._begin(host, center, size, duration)
	fire._set_burn(damage, MOLOTOV_TICK, owner, true)
	fire._show_flames(size * 0.6)
	return fire


static func _take() -> Node3D:
	_turn = (_turn + 1) % COPIES
	if _pool.is_empty() or not is_instance_valid(_pool[_turn]):
		warm_up()
	return _pool[_turn]


func _ready() -> void:
	_query.shape = _sphere
	_query.collision_mask = 1 | 2 | 4  # mundo, vehículos y peatones
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.55, 0.2)
	_lamp.shadow_enabled = false
	_lamp.position = Vector3.UP * 0.6
	_lamp.visible = false
	add_child(_lamp)
	set_process(false)


func _exit_tree() -> void:
	_put_out()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 or not is_instance_valid(_host):
		_put_out()
		return
	_clock += delta
	_lamp.light_energy = 3.0 + 0.8 * sin(_clock * 15.7)
	_tick -= delta
	if _tick <= 0.0:
		_tick += _period
		_burn()


func _begin(host: Node3D, center: Vector3, size: float, duration: float) -> void:
	_put_out()
	_host = host
	_left = duration
	_sphere.radius = size
	global_position = center
	_query.transform = Transform3D(Basis(), center)
	set_process(true)


func _set_burn(damage: float, period: float, owner, is_molotov: bool) -> void:
	_damage = damage
	_period = period
	_owner_ref = owner
	_by_player = owner != null
	_molotov = is_molotov
	# El barril quema en cuanto prende y el molotov espera su primer pulso.
	_tick = period if is_molotov else 0.0


func _show_flames(spread: float) -> void:
	_flames = FxPool.play(FxPool.FLAMES, global_position + Vector3.UP * 0.4)
	if _flames == null:
		return
	(_flames.process_material as ParticleProcessMaterial).emission_sphere_radius = spread
	_lamp.omni_range = _sphere.radius * 2.0
	_lamp.visible = _molotov


func _put_out() -> void:
	set_process(false)
	_lamp.visible = false
	if is_instance_valid(_flames):
		_flames.emitting = false
	_flames = null


## Un pulso de fuego sobre todo lo que siga dentro del área.
func _burn() -> void:
	var space := _host.get_world_3d().direct_space_state
	_seen.clear()
	for result in space.intersect_shape(_query, 32):
		var collider = result.collider
		if not (collider is Node3D) or collider == _host or collider == _owner_ref:
			continue
		# Un cuerpo con varias formas aparece varias veces y se quema una sola.
		var id: int = collider.get_instance_id()
		if _seen.has(id):
			continue
		_seen[id] = true
		if not _molotov and collider.global_position.distance_to(global_position) \
				> _sphere.radius + REACH_MARGIN:
			continue
		# vehicle_damaged lo emite solo VehicleHealth, a través de DamageUtil.
		DamageUtil.apply(collider, _damage, Vector3.UP * 2.0 if _molotov else Vector3.ZERO,
			_by_player)
