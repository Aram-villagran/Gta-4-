extends Node
## Armas del jugador: disparo, recarga, zoom y manos libres (UNARMED, por defecto).

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const WeaponADS := preload("res://scripts/combat/weapon_ads.gd")
const WeaponEffects := preload("res://scripts/combat/weapon_effects.gd")
const DamageUtil := preload("res://scripts/combat/damage_util.gd")
const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
const MuzzleFlash := preload("res://scripts/combat/muzzle_flash.gd")
const TracerFX := preload("res://scripts/visual/tracer_fx.gd")
const WeaponProp := preload("res://scripts/combat/weapon_prop.gd")
const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const HEADSHOT_MULT := 2.4
var _weapons: Array[Dictionary] = []
var _current_weapon := WeaponDefs.PISTOL
var _fire_timer := 0.0
var _reloading := false
var _reload_timer := 0.0
var _aiming := false
var _holstered := true  # UNARMED por defecto: manos libres al empezar
var _gravity_unlocked := false
var _ads = WeaponADS.new()
var _player_ref = null
var _camera_ref = null
var _muzzle_flash: GPUParticles3D = null
var _vehicle_cache: Node = null  # coche conducido; se revalida contra el grupo

func _ready() -> void:
	_player_ref = get_parent()
	_weapons = WeaponDefs.build()
	if _player_ref != null and _player_ref.is_in_group("player"):
		add_child(WeaponProp.new())
	_emit_weapon.call_deferred()  # el HUD arranca mostrando las manos libres

func _get_camera():
	if _camera_ref != null and is_instance_valid(_camera_ref): return _camera_ref
	var rig = get_tree().get_first_node_in_group("camera")
	if rig != null: _camera_ref = rig.get_node_or_null("SpringArm3D/Camera3D")
	return _camera_ref

func _player_vehicle():
	if not is_instance_valid(_vehicle_cache) or not _vehicle_cache.is_in_group("player_vehicle"):
		_vehicle_cache = get_tree().get_first_node_in_group("player_vehicle")
	return _vehicle_cache

func _process(delta: float) -> void:
	if _fire_timer > 0.0: _fire_timer -= delta
	if _reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_reloading = false
			_weapons[_current_weapon]["ammo_current"] = _weapons[_current_weapon]["ammo_max"]
			_emit_ammo()
	_handle_input()
	_ads.update(delta, _weapons[_current_weapon], _aiming, _player_vehicle() != null)

func _handle_input() -> void:
	if GlobalSignals.ui_blocking or GlobalSignals.is_player_dead: return
	var slot := WeaponSlots.pressed_slot()
	if slot != WeaponSlots.NONE: select_slot(slot)
	_aiming = not _holstered and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if _holstered: return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
			and _fire_timer <= 0.0 and not _reloading:
		_try_fire()
	if Input.is_key_pressed(KEY_R) and not _reloading:
		_start_reload()

func _unhandled_input(event: InputEvent) -> void:
	# Al conducir la rueda pertenece a la radio; inactivo (muerto o en coche) no hay zoom.
	if _player_vehicle() != null or _player_ref == null \
			or not bool(_player_ref.get("active")):
		return
	if not event is InputEventMouseButton: return
	var button := event as InputEventMouseButton
	if not button.pressed or GlobalSignals.ui_blocking or GlobalSignals.is_player_dead \
			or (button.button_index != MOUSE_BUTTON_WHEEL_UP \
			and button.button_index != MOUSE_BUTTON_WHEEL_DOWN):
		return
	var up := button.button_index == MOUSE_BUTTON_WHEEL_UP
	# Apuntando con mira telescópica la rueda es zoom; si no, cambia de ranura.
	if _aiming and _weapons[_current_weapon].has("zoom"):
		_ads.adjust_zoom(0.8 if up else -0.8)
	else:
		select_slot(WeaponSlots.cycle(current_slot(), -1 if up else 1, _gravity_unlocked))
	get_viewport().set_input_as_handled()

## FOV que pide a la cámara; 0 significa que no manda (en coche).
func fov_target(base_fov: float) -> float:
	return 0.0 if _player_vehicle() != null else _ads.fov_target(base_fov)

func fov_rate() -> float: return _ads.fov_rate()

func effective_spread() -> float:
	return _ads.effective_spread(_weapons[_current_weapon])

func _switch_weapon(index: int) -> void:
	if index < 0 or index >= _weapons.size() or _reloading \
			or (index == _current_weapon and not _holstered):
		return
	if index == WeaponDefs.GRAVITY and not _gravity_unlocked:
		return
	_current_weapon = index
	_reloading = false
	_holstered = false
	_emit_weapon()

## Teclas 1-9 y rueda (weapon_slots.gd). UNARMED: sin apuntar, disparar ni recargar.
func select_slot(slot: int) -> void:
	if slot != WeaponSlots.UNARMED: _switch_weapon(slot)
	elif not _holstered:
		_holstered = true
		_reloading = false
		_aiming = false
		_emit_weapon()

## Ranura activa: UNARMED con las manos libres o el índice del arma empuñada.
func current_slot() -> int: return WeaponSlots.UNARMED if _holstered else _current_weapon

func unlock_gravity() -> void:
	_gravity_unlocked = true
	_switch_weapon(WeaponDefs.GRAVITY)

func is_gravity_unlocked() -> bool: return _gravity_unlocked

func _emit_weapon() -> void:
	var data := _weapons[_current_weapon]
	if _holstered: data = {"name": "Manos libres", "ammo_current": 0, "ammo_max": 0}
	emit_signal("weapon_changed", _current_weapon, data["name"],
		data["ammo_current"], data["ammo_max"])

func _emit_ammo() -> void:
	if _holstered: return
	var data := _weapons[_current_weapon]
	emit_signal("ammo_changed", _current_weapon, data["ammo_current"], data["ammo_max"])

func _try_fire() -> void:
	var data := _weapons[_current_weapon]
	var vehicle = _player_vehicle()
	if GlobalSignals.is_player_dead or _holstered \
			or (vehicle != null and not bool(data.get("drive_by", false))):
		return
	if data["ammo_current"] <= 0:
		_start_reload()
		return
	_fire_timer = data["fire_rate"]
	if data["projectile_type"] != "gravity":
		data["ammo_current"] -= 1
	_emit_ammo()
	_spawn_muzzle_flash()
	match data["projectile_type"]:
		"bullet":
			_fire_bullet(data)
		"rocket":
			_fire_rocket(data)
		"grenade", "molotov":
			_throw_projectile(data)
		"gravity":
			_fire_gravity(data)
	_apply_recoil(data)
	var shot_pos: Vector3 = _player_ref.global_position if vehicle == null else vehicle.global_position
	GlobalSignals.emit_shot(shot_pos, _current_weapon)
	GlobalSignals.emit_player_noise(shot_pos, WeaponDefs.NOISE_RADII[_current_weapon], ThreatRules.shot_delta(WeaponDefs.NOISE_KEYS[_current_weapon]))
	SfxManager.play_gunshot(_current_weapon, shot_pos)

## Punto exacto del mundo bajo el centro de la pantalla (la mira del HUD).
func _center_ray(camera) -> Dictionary:
	var center: Vector2 = camera.get_viewport().get_visible_rect().size * 0.5
	var origin: Vector3 = camera.project_ray_origin(center)
	var vehicle = _player_vehicle()
	if vehicle != null: origin = vehicle.global_position \
		+ vehicle.global_transform.basis * Vector3(0.7, 0.9, 0.0)
	return {"origin": origin, "direction": camera.project_ray_normal(center)}

func _ray_exclude() -> Array:
	var excluded: Array = []
	if _player_ref != null: excluded.append(_player_ref.get_rid())
	var vehicle = _player_vehicle()
	if vehicle != null: excluded.append(vehicle.get_rid())
	return excluded

func _fire_bullet(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera: return
	var ray := _center_ray(camera)
	var from: Vector3 = ray["origin"]
	var direction: Vector3 = ray["direction"]
	var spread: float = 0.0 if _player_vehicle() != null else _ads.effective_spread(data)
	var pellets: int = int(data.get("pellets", 1))
	var space_state = _player_ref.get_world_3d().direct_space_state
	for i in pellets:
		var shot: Vector3 = direction
		shot = shot.rotated(Vector3.UP, randf_range(-spread, spread))
		shot = shot.rotated(Vector3.RIGHT, randf_range(-spread, spread)).normalized()
		var query := PhysicsRayQueryParameters3D.create(
			from, from + shot * float(data["range"]))
		query.collision_mask = 1 | 2 | 4
		query.exclude = _ray_exclude()
		var result = space_state.intersect_ray(query)
		var impact: Vector3 = result.position if result else from + shot * float(data["range"])
		TracerFX.spawn(get_tree(), from + shot * 0.6, impact)
		if result:
			_hit_target(result.collider, result.position, result.normal, shot, data)

func _hit_target(collider, hit_pos: Vector3, normal: Vector3,
		direction: Vector3, data: Dictionary) -> void:
	ImpactFX.bullet_impact(get_tree().root, hit_pos, normal)
	var damage: float = data["damage"]
	var head_target: bool = collider.is_in_group("pedestrians") \
		or collider.is_in_group("npc_figurants") or collider.is_in_group("police_officers")
	var headshot: bool = head_target and hit_pos.y > collider.global_position.y + 0.72
	if headshot:
		damage *= HEADSHOT_MULT
	var impulse: Vector3 = direction * float(data.get("impulse", 12.0))
	if collider is RigidBody3D:
		(collider as RigidBody3D).apply_impulse(impulse, hit_pos - collider.global_position)
	if DamageUtil.apply(collider, damage, impulse, true):
		var killed: bool = collider.has_method("get_state") \
			and collider.call("get_state") == "dead"
		hit_confirmed.emit(headshot or killed)
		# vehicle_damaged lo emite solo VehicleHealth vía DamageUtil.
		if collider.is_in_group("vehicles"):
			_hit_tire(collider, hit_pos)

## Un disparo que pasa cerca de una llanta la revienta.
func _hit_tire(collider, hit_pos: Vector3) -> void:
	var extras = collider.get_node_or_null("VehicleExtras")
	if extras != null and extras.has_method("hit_at"): extras.hit_at(hit_pos)

func _fire_rocket(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera: return
	var rocket_scene := preload("res://scenes/combat/rocket_projectile.tscn")
	var rocket := rocket_scene.instantiate()
	get_tree().root.add_child(rocket)
	var ray := _center_ray(camera)
	var direction: Vector3 = ray["direction"]
	rocket.global_position = ray["origin"] + direction * 1.5
	if absf(direction.dot(Vector3.UP)) < 0.99:
		rocket.look_at(rocket.global_position + direction, Vector3.UP)
	else:
		rocket.global_rotation = camera.global_rotation
	rocket.initialize(data["damage"], data["explosion_radius"], data["muzzle_velocity"], _player_ref)

func _throw_projectile(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera: return
	var ray := _center_ray(camera)
	var direction: Vector3 = ray["direction"]
	var origin: Vector3 = ray["origin"] + direction * 1.0
	if data["projectile_type"] == "grenade":
		WeaponEffects.throw_grenade(_player_ref, origin, direction,
			data["damage"], data["explosion_radius"], _player_ref)
	else:
		WeaponEffects.throw_molotov(_player_ref, origin, direction, _player_ref,
			data["damage"], data["explosion_radius"])

func _fire_gravity(data: Dictionary) -> void:
	var camera = _get_camera()
	if not camera: return
	var ray := _center_ray(camera)
	WeaponEffects.gravity_pulse(_player_ref, ray["origin"], ray["direction"],
		data["explosion_radius"], _player_ref)

func _spawn_muzzle_flash() -> void: _muzzle_flash = MuzzleFlash.update(_muzzle_flash, _get_camera())

func _apply_recoil(data: Dictionary) -> void:
	_ads.apply_recoil(data, get_tree().get_first_node_in_group("camera"),
		_get_camera())

func _start_reload() -> void:
	var data := _weapons[_current_weapon]
	if _holstered or data["projectile_type"] == "gravity" or data["ammo_current"] >= data["ammo_max"]: return
	_reloading = true
	_reload_timer = data["reload_time"]
	emit_signal("reloading", _current_weapon, data["reload_time"])

func refill_ammo() -> void:
	for weapon in _weapons:
		weapon["ammo_current"] = weapon["ammo_max"]
	_reloading = false
	_emit_ammo()

func get_current_weapon_data() -> Dictionary:
	return _weapons[_current_weapon].duplicate(true)

func get_weapon_name() -> String: return _weapons[_current_weapon]["name"]

func current_index() -> int: return _current_weapon

## Arma en la mano: con las manos vacías no hay mira ni disparo (HUD lo lee).
func is_armed() -> bool: return not _holstered

signal weapon_changed(weapon_index: int, name: String, ammo: int, ammo_max: int)
signal ammo_changed(weapon_index: int, ammo: int, ammo_max: int)
signal reloading(weapon_index: int, time: float)
## Un disparo confirmado contra algo dañable; rojo si fue a la cabeza.
signal hit_confirmed(headshot: bool)
