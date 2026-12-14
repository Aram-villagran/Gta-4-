extends Node
## Activación de The Triangle por distancia cuadrada: lejos del jugador, reparto,
## decorado y escenario quedan ocultos y sin procesar. Al despertar aplica la
## regla de la casa: se entra libre aun con estrellas, enfundando a UNARMED (al
## salir se devuelve el arma), y la policía espera en el perímetro frente a la
## puerta. Sacar un arma o empezar
## una pelea dentro corta la fiesta: huyen los clientes, los guardias van a por
## el jugador, vuelve la búsqueda y entran dos agentes, uno por cuadro.

const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const OfficerDeployer := preload("res://scripts/police/officer_deployer.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")

const WAKE_SQ := 45.0 * 45.0
## Punto de espera de la policía, en la acera frente a la puerta.
const PERIMETER_OFFSET := Vector3(0.0, 0.0, -7.0)
const OFFICER_SPOTS: Array[Vector3] = [Vector3(-1.5, 1.0, 11.5), Vector3(1.5, 1.0, 11.5)]
const MAX_STARS := 5

var _club: Node3D = null
var _cast: Node3D = null
var _layout: Node3D = null
var _stage: Node3D = null
var _player: Node3D = null
var _weapons: Node = null
var _melee: Node = null
var _awake := false
var _brawl := false
var _swings := 0
var _prev_slot := WeaponSlots.UNARMED
var _pending_officers := 0
var _officers: Array[Node3D] = []
var _refuge := Vector3.ZERO


func setup(club: Node3D, cast: Node3D, layout: Node3D, stage: Node3D) -> void:
	name = "TheTriangleZone"
	_club = club
	_cast = cast
	_layout = layout
	_stage = stage
	_apply(false)


func _process(_delta: float) -> void:
	if _club == null:
		return
	if _player == null or not is_instance_valid(_player):
		_bind_player()
		if _player == null:
			return
	var near := _player.global_position.distance_squared_to(_club.global_position) <= WAKE_SQ
	if near != _awake:
		_set_awake(near)
	if not _awake:
		return
	if _pending_officers > 0:
		_spawn_officer()
	if not _brawl and _provoked():
		trigger_brawl()


func _bind_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	_weapons = null
	_melee = null
	if _player != null:
		_weapons = _player.get_node_or_null("WeaponSystem")
		_melee = _player.get_node_or_null("PlayerMelee")


func _provoked() -> bool:
	if _weapons != null and _weapons.current_slot() != WeaponSlots.UNARMED:
		return true
	return _melee != null and int(_melee.get("swings")) > _swings


func _set_awake(awake: bool) -> void:
	_awake = awake
	if awake:
		if _weapons != null:
			_prev_slot = _weapons.current_slot()
			_weapons.select_slot(WeaponSlots.UNARMED)
		_swings = int(_melee.get("swings")) if _melee != null else 0
		_refuge = _door() + PERIMETER_OFFSET
		WantedManager.set_refuge(true, _refuge)
	else:
		WantedManager.set_refuge(false)
		_restore_slot()
		_clear_officers()
		_brawl = false
		_pending_officers = 0
		if _cast != null:
			_cast.reset_party()
		if _club.has_method("set_music_active") and _club.is_processing():
			_club.set_music_active(true)
	_apply(awake)


## Muestra u oculta todo lo pesado; deshabilitar el escenario pausa sus tweens.
func _apply(awake: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
	for node: Node3D in [_cast, _layout, _stage]:
		if node == null:
			continue
		node.visible = awake
		node.process_mode = mode
	if _cast != null:
		_cast.set_awake(awake)


func _door() -> Vector3:
	var entrance := get_tree().get_first_node_in_group("club_entrance") as Node3D
	return entrance.global_position if entrance != null else FacadeAnchors.club_entrance()


## Corta la fiesta y avisa a seguridad y policía.
func trigger_brawl() -> void:
	if _brawl:
		return
	_brawl = true
	if _cast != null:
		_cast.panic(_player)
	if _club.has_method("set_music_active"):
		_club.set_music_active(false)
	WantedManager.set_refuge(false)
	WantedManager.add_crime("assault")
	WantedManager.set_stars(mini(WantedManager.stars + 1, MAX_STARS))
	if _player != null:
		WantedManager.saw(_player.global_position, WantedManager.current_signature())
	for guard in get_tree().get_nodes_in_group("club_security"):
		if guard.has_method("provoke"):
			guard.provoke()
	var interactions := _club.get_node_or_null("ClubInteractions")
	if interactions != null:
		interactions.set("_hostile", true)
	_pending_officers = OFFICER_SPOTS.size()


## Un agente por cuadro: cada instancia cuesta unos 6 ms.
func _spawn_officer() -> void:
	_pending_officers -= 1
	var index := OFFICER_SPOTS.size() - 1 - _pending_officers
	var officer := OfficerDeployer.spawn_at(_club, _player, OFFICER_SPOTS[index],
		"TriangleOfficer%d" % index)
	if officer != null:
		_officers.append(officer)


func _clear_officers() -> void:
	for officer in _officers:
		if is_instance_valid(officer):
			officer.queue_free()
	_officers.clear()


## Devuelve el arma enfundada en la puerta si el jugador no sacó otra dentro.
func _restore_slot() -> void:
	if _weapons != null and is_instance_valid(_weapons) and _prev_slot != WeaponSlots.UNARMED \
			and _weapons.current_slot() == WeaponSlots.UNARMED:
		_weapons.select_slot(_prev_slot)
	_prev_slot = WeaponSlots.UNARMED


func _exit_tree() -> void:
	if _awake:
		WantedManager.set_refuge(false)
		_restore_slot()


func is_awake() -> bool:
	return _awake


func in_brawl() -> bool:
	return _brawl


func police_inside() -> int:
	var count := 0
	for officer in _officers:
		if is_instance_valid(officer) and not officer.is_queued_for_deletion():
			count += 1
	return count


func refuge_point() -> Vector3:
	return _refuge
