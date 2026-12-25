extends RefCounted
## [41s] Golpe desarmado sin cierres: al aire, contra un peatón y contra un barril
## explosivo, cuyo `static var _active` es un contador entero (antes rompía `_hit`).
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const EXPLOSIVE := "res://scripts/world/explosive_prop.gd"


class FlagOff extends RefCounted:
	var _active := false


class FlagCount extends RefCounted:
	var _active := 3


var _tree: SceneTree = null
var _player = null
var _ws = null
var _melee = null
var _check: Callable = Callable()
var _ped = null
var _barrel = null
var _swings := 0
var _landed := 0
var _health := 0.0


func setup(tree: SceneTree, player, weapons, check_cb: Callable) -> void:
	_tree = tree
	_player = player
	_ws = weapons
	_check = check_cb
	if player != null:
		_melee = player.get_node_or_null("PlayerMelee")


func steps() -> Array:
	return [[air_step, 0.8], [air_check, 0.3], [npc_step, 0.45], [npc_check, 0.3],
		[prop_step, 0.7], [prop_check, 0.1], [cleanup, 0.0]]


func air_step() -> void:
	print("[41s] Golpe desarmado seguro: al aire, contra un peatón y contra un barril")
	if _melee == null or _ws == null:
		_check.call(false, "el jugador monta PlayerMelee y WeaponSystem")
		return
	_ws.select_slot(WeaponSlots.UNARMED)
	_check.call(_ws.current_slot() == WeaponSlots.UNARMED, "el jugador está desarmado (UNARMED)")
	_flicker()
	_mark()
	_check.call(_melee.attack(), "un clic con la mano vacía arranca el golpe al aire")


## Un cuadro sin contacto, como los que da la cápsula posada, no quita el golpe. Saltar sí.
func _flicker() -> void:
	var spot: Vector3 = _player.global_position
	var speed: Vector3 = _player.velocity
	_player.global_position = spot + Vector3.UP * 0.6
	_player.velocity = Vector3.ZERO
	_player.move_and_slide()
	var airborne: bool = not _player.is_on_floor()
	var grace: bool = _melee.can_attack()
	_player.velocity = Vector3.UP * 4.0
	var jumping: bool = _melee.can_attack()
	_player.global_position = spot
	_player.velocity = Vector3.DOWN
	_player.move_and_slide()
	_player.velocity = speed
	_check.call(airborne and grace and not jumping,
		"un cuadro sin suelo no corta el golpe y saltando no se pega (%s %s %s)" % [airborne, grace, jumping])


func air_check() -> void:
	if _melee == null:
		return
	_check.call(_melee.phase() == 0 and _melee.swings - _swings == 1,
		"el golpe al aire recorre windup, active y recovery y vuelve a reposo")
	_check.call(_melee.landed == _landed, "sin nada al frente el golpe no conecta con nadie")
	_ped = (load(PED_SCENE) as PackedScene).instantiate()
	_player.get_parent().add_child(_ped)
	_ped.global_position = _front(1.0)
	_ped.set_physics_process(false)  # sin IA: huía por disparos de pasos previos y salía del alcance


func npc_step() -> void:
	if _melee == null or _ped == null:
		return
	_health = float(_ped.get("_health"))
	_ped.global_position = _front(1.0)  # el jugador pudo asentarse o girar desde air_check
	_mark()
	_check.call(_melee.attack(), "el golpe desarmado contra un peatón arranca")


func npc_check() -> void:
	if _melee == null or _ped == null:
		return
	_check.call(is_instance_valid(_ped) and _melee.landed - _landed == 1,
		"el puñetazo conecta con el peatón sin cerrar el juego")
	_check.call(is_instance_valid(_ped) and float(_ped.get("_health")) < _health,
		"el peatón recibe daño (%.0f → %.0f)" % [_health, float(_ped.get("_health"))])
	_check.call(is_instance_valid(_ped) and _ped.has_meta(&"melee_t"), "y reacciona con stagger")
	_ped.queue_free()
	_ped = null
	_barrel = (load(EXPLOSIVE) as Script).new()
	_barrel.name = "MeleeSafeBarrel"
	_barrel.configure("barrel")
	_barrel.freeze = true
	_player.get_parent().add_child(_barrel)
	_barrel.global_position = _front(1.0)
	_barrel.health = 1000.0


func prop_step() -> void:
	if _melee == null or _barrel == null:
		return
	_mark()
	_check.call(_melee.attack(), "el golpe desarmado contra un barril explosivo arranca")


func prop_check() -> void:
	if _melee == null or _barrel == null:
		return
	_check.call(_melee.landed - _landed >= 1 and _melee.phase() == 0,
		"el puñetazo al barril conecta y el golpe termina sin error (_active entero, +%d, fase %d)" % [_melee.landed - _landed, _melee.phase()])
	_check.call(is_instance_valid(_barrel) and _barrel.health < 1000.0, "el barril recibe el daño")
	# PlayerMelee usa autoloads: se consulta por la instancia montada, no por preload.
	_check.call(_melee._inactive(FlagOff.new()) and not _melee._inactive(FlagCount.new())
		and not _melee._inactive(_player),
		"solo un `_active` booleano en false marca un cuerpo fuera de juego")


func cleanup() -> void:
	for node in [_ped, _barrel]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_ped = null
	_barrel = null
	# La agresión al peatón no debe dejar policía ni estrellas para las pruebas siguientes.
	for name in ["WitnessSystem", "PoliceEscalation", "EmergencyServices"]:
		var node := _tree.root.find_child(name, true, false)
		if node != null and node.has_method("cancel"): node.cancel()
		if node != null and node.has_method("clear_all"): node.clear_all()
	var wanted := _tree.root.get_node_or_null("WantedManager")
	if wanted != null:
		wanted.clear_wanted()
	for node in _tree.get_nodes_in_group("police") + _tree.get_nodes_in_group("police_officers"):
		if is_instance_valid(node): node.free()


func _mark() -> void:
	_swings = _melee.swings
	_landed = _melee.landed


func _front(distance: float) -> Vector3:
	var z: Vector3 = _player.global_transform.basis.z
	return _player.global_position + Vector3(-z.x, 0.0, -z.z).normalized() * distance
