extends Node
## Sistema de armas del jugador: pistola, rifle, lanzacohetes.
## Se adjunta al Player (CharacterBody3D) y maneja input de disparo/recarga.

const WEAPON_PISTOL := 0
const WEAPON_RIFLE := 1
const WEAPON_ROCKET := 2
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

## Plantillas inmutables; la copia mutable de trabajo vive en `_weapons`.
const WEAPON_DEFS: Array[Dictionary] = [
	{  # Pistola
		"name": "Pistola",
		"damage": 22.0,
		"range": 50.0,
		"fire_rate": 0.18,
		"spread": 0.02,
		"ammo_max": 120,
		"ammo_current": 120,
		"reload_time": 1.5,
		"muzzle_velocity": 120.0,
		"projectile_type": "bullet",
		"screen_shake": 0.15,
		"recoil": 0.025
	},
	{  # Rifle de asalto
		"name": "Rifle Asalto",
		"damage": 18.0,
		"range": 100.0,
		"fire_rate": 0.08,
		"spread": 0.035,
		"ammo_max": 180,
		"ammo_current": 180,
		"reload_time": 2.2,
		"muzzle_velocity": 220.0,
		"projectile_type": "bullet",
		"screen_shake": 0.25,
		"recoil": 0.018
	},
	{  # Lanzacohetes
		"name": "Lanzacohetes",
		"damage": 180.0,
		"range": 150.0,
		"fire_rate": 1.8,
		"spread": 0.01,
		"ammo_max": 6,
		"ammo_current": 6,
		"reload_time": 3.5,
		"muzzle_velocity": 45.0,
		"projectile_type": "rocket",
		"explosion_radius": 6.0,
		"screen_shake": 1.2,
		"recoil": 0.08
	}
]

var _weapons: Array[Dictionary] = []
var _current_weapon := WEAPON_PISTOL
var _fire_timer := 0.0
var _reloading := false
var _reload_timer := 0.0
var _aiming := false
var _player_ref = null
var _camera_ref = null
var _muzzle_flash: GPUParticles3D = null


func _ready() -> void:
	_player_ref = get_parent()
	_weapons = WEAPON_DEFS.duplicate(true)


func _get_camera():
	if _camera_ref != null and is_instance_valid(_camera_ref):
		return _camera_ref
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null:
		_camera_ref = rig.get_node_or_null("SpringArm3D/Camera3D")
	return _camera_ref


func _process(delta: float) -> void:
	if _fire_timer > 0.0:
		_fire_timer -= delta

	if _reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_reloading = false
			_weapons[_current_weapon]["ammo_current"] = _weapons[_current_weapon]["ammo_max"]
			emit_signal("ammo_changed", _current_weapon, _weapons[_current_weapon]["ammo_current"], _weapons[_current_weapon]["ammo_max"])

	_handle_input()


func _handle_input() -> void:
	# Cambiar arma (1, 2, 3)
	if Input.is_key_pressed(KEY_1):
		_switch_weapon(WEAPON_PISTOL)
	elif Input.is_key_pressed(KEY_2):
		_switch_weapon(WEAPON_RIFLE)
	elif Input.is_key_pressed(KEY_3):
		_switch_weapon(WEAPON_ROCKET)

	# Apuntar (clic derecho)
	_aiming = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

	# Disparar (clic izquierdo), solo con el ratón capturado (no en menús/trucos)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and _fire_timer <= 0.0 and not _reloading:
		_try_fire()

	# Recargar (R)
	if Input.is_key_pressed(KEY_R) and not _reloading:
		_start_reload()


func _switch_weapon(index: int) -> void:
	if index == _current_weapon or _reloading:
		return
	_current_weapon = index
	_reloading = false
	emit_signal("weapon_changed", _current_weapon, _weapons[_current_weapon]["name"], _weapons[_current_weapon]["ammo_current"], _weapons[_current_weapon]["ammo_max"])


func _try_fire() -> void:
	var data := _weapons[_current_weapon]
	if data["ammo_current"] <= 0:
		_start_reload()
		return

	_fire_timer = data["fire_rate"]
	data["ammo_current"] -= 1
	emit_signal("ammo_changed", _current_weapon, data["ammo_current"], data["ammo_max"])

	# Efecto visual de disparo
	_spawn_muzzle_flash()

	# Raycast o proyectil según tipo
	if data["projectile_type"] == "bullet":
		_fire_bullet(data)
	else:
		_fire_rocket(data)

	# Screen shake y retroceso
	_apply_recoil(data["recoil"])
	GlobalSignals.emit_shot(_player_ref.global_position, _current_weapon)
	SfxManager.play_gunshot(_current_weapon, _player_ref.global_position)


## Punto exacto del mundo bajo el centro de la pantalla (la mira del HUD).
func _center_ray(camera) -> Dictionary:
	var center: Vector2 = camera.get_viewport().get_visible_rect().size * 0.5
	return {
		"origin": camera.project_ray_origin(center),
		"direction": camera.project_ray_normal(center),
	}


func _fire_bullet(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera:
		return

	var ray := _center_ray(camera)
	var from: Vector3 = ray["origin"]
	var direction: Vector3 = ray["direction"]

	# Aplicar spread
	var spread: float = data["spread"]
	direction = direction.rotated(Vector3.UP, randf_range(-spread, spread))
	direction = direction.rotated(Vector3.RIGHT, randf_range(-spread, spread))
	direction = direction.normalized()

	var to: Vector3 = from + direction * float(data["range"])

	var space_state = _player_ref.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1 | 2 | 4  # world, vehicles, pedestrians
	query.exclude = [_player_ref.get_rid()] if _player_ref else []

	var result = space_state.intersect_ray(query)
	if result:
		var collider = result.collider
		var hit_pos = result.position

		# Efecto de impacto
		_spawn_impact_effect(hit_pos, result.normal)

		# Aplicar daño (el enrutador resuelve VehicleHealth, peatones, etc.)
		var impulse: Vector3 = direction * 12.0
		if DamageUtil.apply(collider, data["damage"], impulse, true):
			if collider.is_in_group("vehicles"):
				GlobalSignals.emit_vehicle_damaged(collider, data["damage"])


func _fire_rocket(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera:
		return

	var rocket_scene := preload("res://scenes/combat/rocket_projectile.tscn")
	var rocket := rocket_scene.instantiate()
	# Hay que entrar en el árbol antes de tocar transformaciones globales.
	get_tree().root.add_child(rocket)
	var ray := _center_ray(camera)
	var direction: Vector3 = ray["direction"]
	rocket.global_position = ray["origin"] + direction * 1.5
	if absf(direction.dot(Vector3.UP)) < 0.99:
		rocket.look_at(rocket.global_position + direction, Vector3.UP)
	else:
		rocket.global_rotation = camera.global_rotation
	rocket.initialize(data["damage"], data["explosion_radius"], data["muzzle_velocity"], _player_ref)


func _spawn_muzzle_flash() -> void:
	if _muzzle_flash == null:
		_muzzle_flash = GPUParticles3D.new()
		_muzzle_flash.name = "MuzzleFlash"
		_muzzle_flash.one_shot = true
		_muzzle_flash.lifetime = 0.05
		_muzzle_flash.explosiveness = 1.0
		_muzzle_flash.amount = 8
		var mat := ParticleProcessMaterial.new()
		mat.direction = Vector3(0, 0, -1)
		mat.spread = 15.0
		mat.initial_velocity_min = 3.0
		mat.initial_velocity_max = 5.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
		ramp.set_color(1, Color(1.0, 0.3, 0.1, 0.0))
		mat.color_ramp = _ramp_texture(ramp)
		_muzzle_flash.process_material = mat
		ParticleFX.apply(_muzzle_flash, 0.16)
		if _get_camera():
			_get_camera().add_child(_muzzle_flash)
			_muzzle_flash.position = Vector3(0.0, -0.05, -0.6)

	_muzzle_flash.restart()


func _spawn_impact_effect(position3: Vector3, normal: Vector3) -> void:
	ImpactFX.bullet_impact(get_tree().root, position3, normal)


func _apply_recoil(amount: float) -> void:
	var camera = _get_camera()
	if camera:
		var shake := randf_range(-amount, amount)
		camera.rotate_x(shake * 0.5)
		camera.rotate_y(shake * 0.3)


func _start_reload() -> void:
	var data := _weapons[_current_weapon]
	if data["ammo_current"] >= data["ammo_max"]:
		return
	_reloading = true
	_reload_timer = data["reload_time"]
	emit_signal("reloading", _current_weapon, data["reload_time"])


func refill_ammo() -> void:
	for weapon in _weapons:
		weapon["ammo_current"] = weapon["ammo_max"]
	_reloading = false
	emit_signal("ammo_changed", _current_weapon,
		_weapons[_current_weapon]["ammo_current"], _weapons[_current_weapon]["ammo_max"])


func get_current_weapon_data() -> Dictionary:
	return _weapons[_current_weapon].duplicate(true)


func get_weapon_name() -> String:
	return _weapons[_current_weapon]["name"]


signal weapon_changed(weapon_index: int, name: String, ammo: int, ammo_max: int)
signal ammo_changed(weapon_index: int, ammo: int, ammo_max: int)
signal reloading(weapon_index: int, time: float)

static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
