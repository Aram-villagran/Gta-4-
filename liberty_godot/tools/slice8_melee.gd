extends RefCounted
## Rebanada 8, pasos [41c]: combo cuerpo a cuerpo con las manos libres
## (PlayerMelee). Slice8Checks encadena los pasos con sus esperas. Sin preload
## de scripts que tiren de autoloads: los peatones se cargan en tiempo real.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const SPAWNER := "res://scripts/pedestrian/ragdoll_spawner.gd"

var _tree: SceneTree = null
var _player = null
var _ws = null
var _melee = null
var _check: Callable = Callable()
var _victim = null
var _behind = null
var _far = null
var _witness = null
var _doomed = null
var _spawned: Array[Node] = []
var _base_phases := PackedInt32Array()
var _base_swings := 0
var _base_landed := 0
var _base_alerts := 0
var _children := 0
var _floor_wait := 0.0


func setup(tree: SceneTree, player, weapons, check_cb: Callable) -> void:
	_tree = tree
	_player = player
	_ws = weapons
	_check = check_cb
	if _player != null:
		_melee = _player.get_node_or_null("PlayerMelee")


func start_step() -> Variant:
	if _melee != null and not _player.is_on_floor() and _floor_wait < 1.5:
		_floor_wait += 0.1
		return &"retry"  # el paso previo puede dejar al jugador en el aire un instante
	print("[41c] Cuerpo a cuerpo con las manos libres: combo, reacciones y testigos")
	_check.call(_melee != null, "el jugador monta PlayerMelee")
	if _melee == null or _ws == null:
		return null
	_ws.select_slot(WeaponSlots.UNARMED)
	_check.call(_player.is_on_floor(), "el jugador está en el suelo para pelear")
	_victim = _spawn(_front(1.0), true)
	_victim.set("_health", 200.0)
	_behind = _spawn(_front(-1.0), false)
	_far = _spawn(_front(2.0) + _right() * 1.2, false)
	_witness = _spawn(_front(0.0) + _right() * 8.0, true)
	_tree.root.get_node("GlobalSignals").shots_fired_recently = false  # disparos previos harían huir al testigo antes de la pelea
	_base_phases = _melee.phase_count.duplicate()
	_base_swings = _melee.swings
	_base_landed = _melee.landed
	_base_alerts = _melee.alerts
	_check.call(_melee.attack() and _melee.phase() == 1 and _melee.combo_step() == 0,
		"el clic arranca el jab en su fase de preparación (windup)")
	_check.call(_melee.attack(), "un segundo clic durante el jab deja el cruzado en cola")
	return null


func jab_step() -> void:
	if _melee == null or _victim == null:
		return
	_check.call(is_equal_approx(_victim.get("_health"), 185.0),
		"el jab quita 15 de vida (%.0f)" % _victim.get("_health"))
	_check.call(_reacting(_victim, false), "el jab aturde a la víctima (stagger)")
	_check.call(is_equal_approx(_behind.get("_health"), 25.0) and is_equal_approx(_far.get("_health"), 25.0),
		"ni el de atrás ni el de fuera del alcance reciben el golpe")
	_check.call(_melee.hits_this_swing() == 1 and _melee.phase() == 3,
		"el jab conecta una vez y pasa a la recuperación")
	_victim.global_position = _front(1.0)


func cross_step() -> void:
	if _melee == null or _victim == null:
		return
	_check.call(_melee.combo_step() == 1 and is_equal_approx(_victim.get("_health"), 165.0),
		"el cruzado encadenado quita 20 de vida (%.0f)" % _victim.get("_health"))
	_check.call(_reacting(_victim, false), "el cruzado vuelve a aturdir")
	_victim.global_position = _front(1.0)
	_check.call(_melee.attack(), "el clic durante el cruzado deja el gancho en cola")


func hook_step() -> void:
	if _melee == null or _victim == null:
		return
	_check.call(_melee.combo_step() == 2 and is_equal_approx(_victim.get("_health"), 133.0),
		"el gancho remata con 32 de daño (%.0f)" % _victim.get("_health"))
	_check.call(_reacting(_victim, true) and _victim.get_state() != "dead",
		"el gancho derriba a la víctima sin ragdoll (knockdown)")
	_check.call(_melee.alerts > _base_alerts and _witness.get_state() == "flee",
		"la pelea alerta a un testigo a 8 m, que huye")


func lethal_step() -> void:
	if _melee == null:
		return
	_check.call(_melee.phase() == 0 and _melee._chain <= 0.0, "tras el gancho el combo se cierra")
	var visual := _victim.get_node_or_null("Visual") as Node3D
	var angle := visual.quaternion.get_angle() if visual != null else 0.0
	_check.call(_reacting(_victim, true) and absf(angle - PI * 0.5) < 0.05,
		"la víctima del gancho queda tendida en el suelo (%.2f rad)" % angle)
	var counts: Array[int] = []
	for i in range(1, 4):
		counts.append(_melee.phase_count[i] - _base_phases[i])
	_check.call(counts == [3, 3, 3], "cada golpe pasa por windup, active y recovery (%s)" % [counts])
	_check.call(_melee.swings - _base_swings == 3 and _melee.landed - _base_landed == 3,
		"tres golpes lanzados y tres conectados")
	_ws.select_slot(WeaponDefs.PISTOL)
	_check.call(not _melee.attack() and _melee.phase() == 0, "con la pistola empuñada no se pega")
	_ws.select_slot(WeaponSlots.UNARMED)
	_victim.global_position = _front(0.0) + _right() * 4.0
	_doomed = _spawn(_front(1.0), true)
	_doomed.set("_health", 10.0)
	_children = _doomed.get_parent().get_child_count()
	_check.call(_melee.attack(), "con las manos libres vuelve a arrancar el jab")


func ragdoll_step() -> void:
	if _doomed == null:
		return
	_check.call(_doomed.get_state() == "dead", "un jab a un peatón malherido lo mata")
	var parent: Node = _doomed.get_parent()
	var bones: Array[Node] = []
	for i in range(_children, parent.get_child_count()):
		var child := parent.get_child(i)
		if String(child.name).contains("Ragdoll"):
			bones.append_array(child.find_children("PhysicalBone_*", "PhysicalBone3D", true, false))
	var damped := not bones.is_empty()
	for bone in bones:
		damped = damped and is_equal_approx((bone as PhysicalBone3D).linear_damp, 2.5) \
			and is_equal_approx((bone as PhysicalBone3D).angular_damp, 5.0)
	_check.call(damped, "el ragdoll de la muerte a puñetazos sale amortiguado (%d huesos)" % bones.size())
	_check.call(is_zero_approx(load(SPAWNER).damp_next), "la amortiguación no pasa al siguiente ragdoll")


func recover_step() -> void:
	if _victim == null:
		return
	var visual := _victim.get_node_or_null("Visual") as Node3D
	_check.call(not _victim.has_meta(&"melee_t") and visual != null and visual.quaternion.get_angle() < 0.01,
		"la víctima se levanta al acabar la caída")
	_check.call(_victim.get_state() == "flee", "y después sale huyendo")
	for node in _spawned:
		if is_instance_valid(node):
			node.queue_free()
	_spawned.clear()
	# La denuncia por agresión no debe dejar policía para las pruebas siguientes.
	for name in ["WitnessSystem", "PoliceEscalation", "EmergencyServices"]:
		var node := _tree.root.find_child(name, true, false)
		if node != null and node.has_method("cancel"): node.cancel()
		if node != null and node.has_method("clear_all"): node.clear_all()
	var wanted := _tree.root.get_node_or_null("WantedManager")
	if wanted != null:
		wanted.clear_wanted()
	for node in _tree.get_nodes_in_group("police") + _tree.get_nodes_in_group("police_officers"):
		if is_instance_valid(node): node.free()


func _reacting(body: Node, knocked: bool) -> bool:
	return body.has_meta(&"melee_t") and bool(body.get_meta(&"melee_k")) == knocked


func _spawn(position: Vector3, active: bool) -> Node:
	var ped: Node3D = (load(PED_SCENE) as PackedScene).instantiate()
	_player.get_parent().add_child(ped)
	ped.global_position = position
	_spawned.append(ped)
	if not active:
		ped.set("_active", false)
		ped.set_physics_process(false)
	return ped


func _front(distance: float) -> Vector3:
	var z: Vector3 = _player.global_transform.basis.z
	return _player.global_position + Vector3(-z.x, 0.0, -z.z).normalized() * distance


func _right() -> Vector3:
	var x: Vector3 = _player.global_transform.basis.x
	return Vector3(x.x, 0.0, x.z).normalized()
