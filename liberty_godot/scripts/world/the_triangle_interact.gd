extends Node3D
## The Triangle: interacciones jugables desarmado. Barra (bebida de $25 o agua
## gratis: +25 de salud con el gesto del camarero del reparto) y privados (asiento
## de $100 con cámara ambiental y búsqueda que decae un 25 % más rápido). Todo se
## apaga al sacar un arma o al cortarse la fiesta. Sin asignaciones por cuadro.

const TriangleCast := preload("res://scripts/world/the_triangle_cast.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")

const BAR := Vector3(-12.0, 0.0, -8.0)
const PRIVATE := Vector3(12.0, 0.0, -8.0)
const RANGE := 3.0
const DRINK_COST := 25
const DRINK_HEAL := 25.0
const SERVE_TIME := 1.4
const COOLDOWN := 4.0
const PRIVATE_COST := 100
const REFUGE_RATE := 1.25
## Pausa al sentarse para que la tecla con la que se llegó no lo levante.
const SIT_GRACE := 0.35
const SEAT := Vector3(12.0, 0.42, -10.25)
const DANCER_SPOT := Vector3(12.0, 0.3, -9.15)
const BARTENDER_SPOT := Vector3(-12.0, 0.0, -9.5)
const GLASS_FROM := Vector3(-12.0, 1.25, -8.9)
## Altura y fondo de la barra donde el vaso queda frente al jugador.
const COUNTER := Vector2(1.2, -7.6)
const SERVE_CLIP := &"rig/Idle_Talking"
const PROMPT_DRINK := "E — Pedir bebida ($25)"
const PROMPT_WATER := "E — Pedir agua (gratis)"
const PROMPT_PRIVATE := "E — Sentarse en privado ($100)"
const PROMPT_NO_FUNDS := "Privado: necesitas $100"
const PROMPT_SEATED := "E / WASD — Levantarse"

var _club: Node3D = null; var _zone: Node = null; var _cast: Node = null; var _vip: Node = null
var _player = null; var _weapons: Node = null; var _bartender_anim: AnimationPlayer = null
var _money: Node = null; var _wanted: Node = null
var _camera: Camera3D = null; var _previous_camera: Camera3D = null
var _glass: MeshInstance3D = null; var _glass_to := Vector3.ZERO
var _cooldown := 0.0; var _serve := 0.0; var _prompt := ""
var _seated := false; var _seated_time := 0.0; var _stand_spot := Vector3.ZERO
var _dancer: Node3D = null; var _dancer_pos := Vector3.ZERO; var _dancer_yaw := 0.0


func setup(club: Node3D, zone: Node, cast: Node, vip: Node, bar_zone: Node3D) -> void:
	name = "TheTriangleInteract"
	_club = club; _zone = zone; _cast = cast; _vip = vip
	_money = get_node_or_null("/root/GlobalMoney"); _wanted = get_node_or_null("/root/WantedManager")
	_camera = vip.get_node_or_null("PrivateDanceCamera") as Camera3D
	_dancer = vip.get("_dancer") as Node3D
	# El camarero es el cliente del reparto que está tras la barra.
	for i in cast.npc_count():
		if cast.npc(i).position.distance_squared_to(BARTENDER_SPOT) < 0.01:
			_bartender_anim = cast.anim(i)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.045; mesh.bottom_radius = 0.035; mesh.height = 0.14
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.9, 1.0, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	_glass = MeshInstance3D.new()
	_glass.name = "ServedGlass"
	_glass.mesh = mesh
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glass.visible = false
	(bar_zone if bar_zone != null else self).add_child(_glass)


func _player_node():
	if _player == null or not is_instance_valid(_player):
		_player = _club.get("_player_ref") if _club != null else null
		_weapons = _player.get_node_or_null("WeaponSystem") if _player != null else null
	return _player


## Barra y privados solo existen desarmado y con la fiesta en marcha.
func can_use() -> bool:
	if _player_node() == null or _zone.in_brawl() or not _cast.is_partying():
		return false
	return _weapons == null or _weapons.current_slot() == WeaponSlots.UNARMED


## Estación cercana ("bar", "private" o "") para una posición local del club.
func station(local_pos: Vector3) -> String:
	_prompt = ""
	if _seated:
		_prompt = PROMPT_SEATED
		return "private"
	if not can_use():
		return ""
	if local_pos.distance_squared_to(BAR) < RANGE * RANGE:
		_prompt = PROMPT_DRINK if _has_money(DRINK_COST) else PROMPT_WATER
		return "bar"
	if local_pos.distance_squared_to(PRIVATE) < RANGE * RANGE:
		_prompt = PROMPT_PRIVATE if _has_money(PRIVATE_COST) else PROMPT_NO_FUNDS
		return "private"
	return ""


## Bebida de $25 (o agua gratis sin saldo): +25 de salud, gesto y enfriamiento.
func order_drink() -> bool:
	if _cooldown > 0.0 or _seated or not can_use():
		return false
	if _has_money(DRINK_COST):
		_money.spend(DRINK_COST)
	if _player.has_method("heal"):
		_player.heal(DRINK_HEAL)
	_cooldown = COOLDOWN
	_serve = SERVE_TIME
	var local: Vector3 = _club.to_local(_player.global_position)
	_glass_to = Vector3(clampf(local.x, -15.5, -8.5), COUNTER.x, COUNTER.y)
	_glass.position = GLASS_FROM
	_glass.visible = true
	if _bartender_anim != null:
		_bartender_anim.play(SERVE_CLIP, 0.2)
	return true


## E en el privado: se sienta si está de pie y se levanta si ya está sentado.
func toggle_private() -> bool:
	return stand_up() if _seated else sit_private()


func sit_private() -> bool:
	if _seated or not can_use() or not _has_money(PRIVATE_COST):
		return false
	_money.spend(PRIVATE_COST)
	_seated = true
	_seated_time = 0.0
	_stand_spot = _player.global_position
	_place_player(false, _club.to_global(SEAT))
	_player.rotation.y = _club.global_rotation.y + PI
	if _dancer != null and is_instance_valid(_dancer):
		_dancer_pos = _dancer.position
		_dancer_yaw = _dancer.rotation.y
		_dancer.position = DANCER_SPOT
		_dancer.rotation.y = 0.0
	_vip._set_dancer(true)
	_vip._open_curtains()
	_previous_camera = get_viewport().get_camera_3d()
	if _camera != null:
		_camera.make_current()
	if _wanted != null: _wanted.set_refuge_rate(REFUGE_RATE)
	return true


## Se levanta limpio: cuerpo, cámara, bailarina y cortinas vuelven a su sitio.
func stand_up() -> bool:
	if not _seated:
		return false
	_seated = false
	if _wanted != null: _wanted.set_refuge_rate(0.0)
	if _player_node() != null:
		_place_player(true, _stand_spot)
	if _dancer != null and is_instance_valid(_dancer):
		_dancer.position = _dancer_pos
		_dancer.rotation.y = _dancer_yaw
	_vip._set_dancer(false)
	_vip._close_curtains()
	if _previous_camera != null and is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	_previous_camera = null
	return true


## Cuerpo quieto y sin colisión en el asiento; libre otra vez al levantarse.
func _place_player(free: bool, spot: Vector3) -> void:
	_player.active = free
	_player.velocity = Vector3.ZERO
	if _player.has_method("set_collision_enabled"):
		_player.set_collision_enabled(free)
	_player.global_position = spot
	var visual: Node = _player.get_node_or_null("Visual")
	if visual != null and visual.has_method("set_driving"):
		visual.set_driving(not free)


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
	if _zone == null or not _zone.is_awake():
		if _seated:
			stand_up()
		return
	if _serve > 0.0:
		_serve = maxf(_serve - delta, 0.0)
		_glass.position = GLASS_FROM.lerp(_glass_to, clampf(1.0 - _serve / SERVE_TIME, 0.0, 1.0))
		if _serve <= 0.0:
			_glass.visible = false
			if _bartender_anim != null and _cast.is_partying():
				_bartender_anim.play(TriangleCast.IDLE, 0.2)
	if _seated:
		_seated_time += delta
		_check_seated()


## Sentado: un arma desenfundada le levanta y corta la fiesta; WASD le levanta.
func _check_seated() -> void:
	if _player_node() == null:
		stand_up()
		return
	var armed: bool = _weapons != null and _weapons.current_slot() != WeaponSlots.UNARMED
	if armed or _zone.in_brawl() or not _cast.is_partying():
		stand_up()
		if armed:
			_zone.trigger_brawl()
		return
	if _seated_time >= SIT_GRACE and (Input.is_physical_key_pressed(KEY_W)
			or Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_S)
			or Input.is_physical_key_pressed(KEY_D)):
		stand_up()


func _has_money(amount: int) -> bool: return _money != null and _money.money >= amount
func prompt() -> String: return _prompt
func is_seated() -> bool: return _seated
func is_serving() -> bool: return _serve > 0.0
func cooldown_left() -> float: return _cooldown
func glass() -> MeshInstance3D: return _glass
func private_camera() -> Camera3D: return _camera
