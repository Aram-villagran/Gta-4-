extends Node
## Manos libres (UNARMED): combo jab, cruzado y gancho con fases windup, active
## y recovery más ventana de encadenamiento. Esfera, consulta y búfer nacen en
## _init(): tick() no reserva memoria (una consulta física por golpe). Los dos
## primeros golpes aturden, el gancho derriba y el ragdoll de muerte se amortigua.

const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const MeleeReactions := preload("res://scripts/combat/melee_reactions.gd")
const RagdollSpawner := preload("res://scripts/pedestrian/ragdoll_spawner.gd")

enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY }

## Por golpe: jab, cruzado y gancho.
const DAMAGE: Array[float] = [15.0, 20.0, 32.0]
const PUSH: Array[float] = [3.2, 4.5, 7.5]
const LIFT: Array[float] = [0.0, 0.0, 1.8]
const WINDUP_TIME: Array[float] = [0.10, 0.12, 0.18]
const ACTIVE_TIME: Array[float] = [0.08, 0.08, 0.10]
const RECOVERY_TIME: Array[float] = [0.20, 0.24, 0.40]
const FLOOR_GRACE := 0.1  # la cápsula posada pierde el contacto unos cuadros sueltos
const CHAIN_WINDOW := 0.35  # tras la recuperación aún se encadena el siguiente
const REACH := 1.65
const RADIUS := 0.55
const CONE_DOT := 0.45
const HIT_MASK := 1 | 2 | 4
const MAX_HITS := 8
const ALERT_RADIUS := 14.0
const ALERT_COOLDOWN := 1.5
const DEATH_DAMP := 2.5  # amortiguación lineal del ragdoll al matar (angular, doble)

var swings := 0
var landed := 0
var alerts := 0
var phase_count := PackedInt32Array()  # entradas en IDLE, WINDUP, ACTIVE, RECOVERY

var _shape: SphereShape3D = null
var _query: PhysicsShapeQueryParameters3D = null
var _hit_ids := PackedInt64Array()
var _hit_count := 0
var _player = null
var _weapons: Node = null
var _shield: Node = null
var _witness: Node = null
var _phase := Phase.IDLE
var _step := 0
var _timer := 0.0
var _chain := 0.0
var _queued := false
var _was_pressed := false
var _alert_cd := 0.0
var _air_time := 0.0

func _init() -> void:
	_shape = SphereShape3D.new()
	_shape.radius = RADIUS
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = _shape
	_query.collision_mask = HIT_MASK
	_query.collide_with_areas = false
	_hit_ids.resize(MAX_HITS)
	phase_count.resize(4)

func _ready() -> void:
	_player = get_parent() as CharacterBody3D
	if _player == null:
		return
	var exclude: Array[RID] = [_player.get_rid()]
	_query.exclude = exclude
	_weapons = _player.get_node_or_null(^"WeaponSystem")
	_shield = _player.get_node_or_null(^"HumanShield")

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	_alert_cd = maxf(_alert_cd - delta, 0.0)
	_air_time = 0.0 if _player != null and _player.is_on_floor() else _air_time + delta
	var pressed := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var just_pressed := pressed and not _was_pressed
	_was_pressed = pressed
	if not can_attack():
		if _phase != Phase.IDLE or _chain > 0.0:
			_reset()
		return
	if just_pressed:
		attack()
	_advance(delta)

## Manos libres, a pie, en el suelo, vivo y sin menús ni rehén en brazos.
## El modo puños de MeleeCombat (tecla X) tiene su propio clic.
func can_attack() -> bool:
	if _player == null or not is_instance_valid(_player) or not _player.is_inside_tree() \
			or GlobalSignals.ui_blocking or GlobalSignals.is_player_dead:
		return false
	if GlobalSignals.melee_mode or not _player.active or _player.is_dead():
		return false
	if not _player.is_on_floor() and (_air_time > FLOOR_GRACE or _player.velocity.y > 0.5):
		return false
	if _weapons == null or _weapons.current_slot() != WeaponSlots.UNARMED:
		return false
	return _shield == null or not _shield.is_holding()

## Pide un golpe: arranca el combo, encadena dentro de la ventana o deja el
## siguiente en cola si llega durante un golpe en curso.
func attack() -> bool:
	if not can_attack():
		return false
	if _phase == Phase.IDLE:
		_start(_step + 1 if _chain > 0.0 else 0)
		return true
	if _step < DAMAGE.size() - 1:
		_queued = true
		return true
	return false

func phase() -> int: return _phase
func combo_step() -> int: return _step
func hits_this_swing() -> int: return _hit_count
func is_busy() -> bool: return _phase != Phase.IDLE

func _start(step: int) -> void:
	_step = step
	_queued = false
	_chain = 0.0
	_hit_count = 0
	_hit_ids.fill(0)
	swings += 1
	_enter(Phase.WINDUP, WINDUP_TIME[step])

func _enter(next: Phase, duration: float) -> void:
	_phase = next
	_timer = duration
	phase_count[next] += 1

func _advance(delta: float) -> void:
	if _phase == Phase.IDLE:
		_chain = maxf(_chain - delta, 0.0)
		return
	_timer -= delta
	if _timer > 0.0:
		return
	match _phase:
		Phase.WINDUP:
			_enter(Phase.ACTIVE, ACTIVE_TIME[_step])
			_strike()
		Phase.ACTIVE:
			_enter(Phase.RECOVERY, RECOVERY_TIME[_step])
		Phase.RECOVERY:
			var last := _step >= DAMAGE.size() - 1
			if _queued and not last:
				_start(_step + 1)
			else:
				_enter(Phase.IDLE, 0.0)
				_chain = 0.0 if last else CHAIN_WINDOW

func _reset() -> void:
	_phase = Phase.IDLE
	_step = 0
	_chain = 0.0
	_queued = false

## Una consulta por golpe: esfera al frente hasta el alcance, filtro por cono
## frontal y búfer fijo para no golpear dos veces al mismo cuerpo.
func _strike() -> void:
	var origin: Vector3 = _player.global_position
	var basis_z: Vector3 = _player.global_transform.basis.z
	var forward := Vector3(-basis_z.x, 0.0, -basis_z.z).normalized()
	_query.transform = Transform3D(Basis.IDENTITY, origin + forward * (REACH - RADIUS))
	var results: Array[Dictionary] = _player.get_world_3d().direct_space_state.intersect_shape(_query, MAX_HITS)
	var victim: Node = null
	for result in results:
		var body = result.get("collider")
		if not is_instance_valid(body) or not (body is Node3D) or not body.has_method("take_damage"):
			continue
		var id: int = body.get_instance_id()
		if _hit_ids.has(id):
			continue
		var to_target: Vector3 = (body as Node3D).global_position - origin
		to_target.y = 0.0
		var distance := to_target.length()
		var direction := to_target / distance if distance > 0.05 else forward
		if distance > REACH or forward.dot(direction) < CONE_DOT:
			continue
		_hit_ids[_hit_count] = id
		_hit_count += 1
		_hit(body, direction)
		if victim == null and is_instance_valid(body):
			victim = body
	if victim != null:
		_alert(origin, victim)

func _hit(body: Node, direction: Vector3) -> void:
	var velocity := direction * PUSH[_step] + Vector3.UP * LIFT[_step]
	RagdollSpawner.damp_next = DEATH_DAMP
	body.take_damage(DAMAGE[_step], velocity, true)
	RagdollSpawner.damp_next = 0.0
	landed += 1
	if is_instance_valid(body) and not _inactive(body):
		MeleeReactions.apply(body, velocity, _step == DAMAGE.size() - 1)

## Fuera de juego solo si `_active` es un bool en false: ExplosiveProp usa un
## `static var _active` entero (contador) y compararlo con false rompía el golpe.
static func _inactive(node: Object) -> bool:
	var flag = node.get(&"_active")
	return flag is bool and not flag

## Los civiles a menos de 14 m huyen y el más cercano denuncia la agresión.
func _alert(position: Vector3, victim: Node) -> void:
	if _alert_cd > 0.0:
		return
	_alert_cd = ALERT_COOLDOWN
	alerts += 1
	var limit := ALERT_RADIUS * ALERT_RADIUS
	var nearest: Node = null
	var best := limit
	for ped in get_tree().get_nodes_in_group("pedestrians") \
			+ get_tree().get_nodes_in_group("npc_figurants"):
		if ped == victim or not is_instance_valid(ped) or not (ped is Node3D) or _inactive(ped):
			continue
		var d2 := position.distance_squared_to((ped as Node3D).global_position)
		if d2 > limit or not ped.has_method("get_state") or not ped.has_method("trigger_panic"):
			continue
		if d2 < best and ped.get_state() != "dead" and ped.get_state() != "downed":
			best = d2
			nearest = ped
		ped.trigger_panic()
	if nearest == null:
		return
	if _witness == null or not is_instance_valid(_witness):
		_witness = get_tree().root.find_child("WitnessSystem", true, false)
	if _witness != null and _witness.has_method("report_crime"):
		_witness.report_crime(position, nearest, "assault")
