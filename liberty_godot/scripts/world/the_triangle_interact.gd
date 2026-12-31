extends Node3D
## The Triangle: la barra, solo desarmado. Bebida de $25 o agua gratis, +25 de salud con
## el gesto del cantinero del reparto. Se apaga al sacar un arma o al cortarse la fiesta.
## Sin asignaciones por cuadro.

const TriangleCast := preload("res://scripts/world/the_triangle_cast.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")

const BAR := Vector3(-12.0, 0.0, -8.0)
const RANGE := 3.0
const DRINK_COST := 25
const DRINK_HEAL := 25.0
const SERVE_TIME := 1.4
const COOLDOWN := 4.0
const BARTENDER_SPOT := Vector3(-12.0, 0.0, -9.5)
const GLASS_FROM := Vector3(-12.0, 1.25, -8.9)
## Altura y fondo de la barra donde el vaso queda frente al jugador.
const COUNTER := Vector2(1.2, -7.6)
const SERVE_CLIP := &"rig/Idle_Talking"
const PROMPT_DRINK := "E — Pedir bebida ($25)"
const PROMPT_WATER := "E — Pedir agua (gratis)"

var _club: Node3D = null
var _zone: Node = null
var _cast: Node = null
var _player = null
var _weapons: Node = null
var _bartender_anim: AnimationPlayer = null
var _money: Node = null
var _glass: MeshInstance3D = null
var _glass_to := Vector3.ZERO
var _cooldown := 0.0
var _serve := 0.0
var _prompt := ""


func setup(club: Node3D, zone: Node, cast: Node, bar_zone: Node3D) -> void:
	name = "TheTriangleInteract"
	_club = club
	_zone = zone
	_cast = cast
	_money = get_node_or_null("/root/GlobalMoney")
	# El cantinero es el cliente del reparto que está tras la barra.
	for i in cast.npc_count():
		if cast.npc(i).position.distance_squared_to(BARTENDER_SPOT) < 0.01:
			_bartender_anim = cast.anim(i)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.045
	mesh.bottom_radius = 0.035
	mesh.height = 0.14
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


## La barra solo atiende desarmado y con la fiesta en marcha.
func can_use() -> bool:
	if _player_node() == null or _zone.in_brawl() or not _cast.is_partying():
		return false
	return _weapons == null or _weapons.current_slot() == WeaponSlots.UNARMED


## Estación cercana ("bar" o "") para una posición local del club.
func station(local_pos: Vector3) -> String:
	_prompt = ""
	if not can_use():
		return ""
	if local_pos.distance_squared_to(BAR) < RANGE * RANGE:
		_prompt = PROMPT_DRINK if _has_money(DRINK_COST) else PROMPT_WATER
		return "bar"
	return ""


## Bebida de $25 (o agua gratis sin saldo): +25 de salud, gesto y enfriamiento.
func order_drink() -> bool:
	if _cooldown > 0.0 or not can_use():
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


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(_cooldown - delta, 0.0)
	if _zone == null or not _zone.is_awake():
		return
	if _serve > 0.0:
		_serve = maxf(_serve - delta, 0.0)
		_glass.position = GLASS_FROM.lerp(_glass_to, clampf(1.0 - _serve / SERVE_TIME, 0.0, 1.0))
		if _serve <= 0.0:
			_glass.visible = false
			if _bartender_anim != null and _cast.is_partying():
				_bartender_anim.play(TriangleCast.IDLE, 0.2)


func _has_money(amount: int) -> bool:
	return _money != null and _money.money >= amount


func prompt() -> String:
	return _prompt


func is_serving() -> bool:
	return _serve > 0.0


func cooldown_left() -> float:
	return _cooldown


func glass() -> MeshInstance3D:
	return _glass
