extends Node3D
## Modo FRENESÍ: icono de lanzacohetes de neón que entrega 90 s de arma con
## munición infinita. Solo los coches reventados por el jugador suman puntos.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")

const DURATION := 90.0
const RESPONSE_DELAY := 10.0
const COLLECT_RANGE := 2.5
const ICON_OFFSET := Vector3(0.0, 2.2, 0.0)
const DAMAGE_PER_VEHICLE := 3
const MONEY_PER_VEHICLE := 150

var _anchor := Vector3.ZERO
var _icon: Node3D = null
var _icon_time := 0.0
var _duration := DURATION
var _time_left := 0.0
var _active := false
var _respawn_timer := 0.0
var _score := 0
var _money_earned := 0
var _player_ref = null
var _previous_weapon := WeaponDefs.PISTOL


func _enter_tree() -> void:
	add_to_group("mayhem_mode")
	add_to_group("interactables")
	global_position = _anchor


func _ready() -> void:
	_build_icon()


func _exit_tree() -> void:
	# Sin fugas: la señal global deja de apuntar a este nodo.
	_disconnect_reward()
	_player_ref = null


## Coloca el modo en el distrito; el ancla queda justo bajo el icono.
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	_anchor = anchor
	position = anchor


func _process(delta: float) -> void:
	_animate_icon(delta)
	if _active:
		_tick_mayhem(delta)
	elif _respawn_timer > 0.0:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_respawn_timer = 0.0
			_set_icon_visible(true)


## Punto del mundo donde flota el icono, sin contar el vaivén visual.
func icon_position() -> Vector3:
	return _anchor + ICON_OFFSET


func _in_range(actor) -> bool:
	return actor.global_position.distance_to(icon_position()) <= COLLECT_RANGE


# --- API pública del modo -------------------------------------------------

## Recoge el icono si el jugador está cerca y arranca el frenesí.
func collect(player) -> String:
	if _active:
		return "El frenesí ya está en marcha"
	var actor = _resolve_player(player)
	if actor == null or not _in_range(actor):
		return "Acércate al icono del frenesí"
	if _respawn_timer > 0.0:
		return "El frenesí reaparecerá pronto"
	_start_mayhem(actor)
	return "¡FRENESÍ! %d s de lanzacohetes y munición infinita" % int(_duration)


## Texto que muestra el hub genérico de interacción.
func get_prompt(player = null) -> String:
	if _active:
		return "FRENESÍ en marcha — %d s" % int(ceil(_time_left))
	if _respawn_timer > 0.0:
		return ""
	var actor = _resolve_player(player)
	if actor == null or not _in_range(actor):
		return ""
	return "E — Activar frenesí (lanzacohetes, %d s)" % int(_duration)


## Alias que usa el hub genérico de interacción.
func interact(player = null) -> String:
	return collect(player)


func is_active() -> bool: return _active

func time_left() -> float: return maxf(_time_left, 0.0) if _active else 0.0

func rocket_equipped() -> bool:
	var weapons = _weapon_system() if _active else null
	return weapons != null and int(weapons._current_weapon) == WeaponDefs.ROCKET


func score() -> int: return _score

func money_earned() -> int: return _money_earned

func icon() -> Node3D: return _icon

func icon_visible() -> bool: return _icon != null and _icon.visible


## Ajusta la duración (pruebas): acorta también un frenesí ya en marcha.
func set_duration(seconds: float) -> void:
	_duration = maxf(seconds, 0.0)
	if _active:
		_time_left = minf(_time_left, _duration)


## Termina el frenesí antes de tiempo y devuelve el arma anterior.
func end_mayhem() -> void: _finish_mayhem()


# --- Lógica interna -------------------------------------------------------

func _start_mayhem(actor) -> void:
	_player_ref = actor
	_score = 0
	_money_earned = 0
	_active = true
	_time_left = _duration
	_respawn_timer = 0.0
	var weapons = _weapon_system()
	if weapons != null:
		_previous_weapon = int(weapons._current_weapon)
		# Limpia cualquier recarga pendiente para que el cambio no se descarte.
		weapons.refill_ammo()
		weapons._switch_weapon(WeaponDefs.ROCKET)
	else:
		_previous_weapon = WeaponDefs.PISTOL
	_set_icon_visible(false)
	if not GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.connect(_on_vehicle_destroyed)


func _tick_mayhem(delta: float) -> void:
	_time_left -= delta
	# Munición infinita: el cargador se rellena antes de que pueda agotarse.
	var weapons = _weapon_system()
	if weapons != null:
		weapons.refill_ammo()
	if _time_left <= 0.0:
		_time_left = 0.0
		_finish_mayhem()


func _finish_mayhem() -> void:
	if not _active:
		return
	_active = false
	_time_left = 0.0
	_disconnect_reward()
	var weapons = _weapon_system()
	if weapons != null:
		var target: int = _previous_weapon
		if target == WeaponDefs.ROCKET:
			target = WeaponDefs.PISTOL
		# Sin recarga activa para que _switch_weapon no ignore el cambio.
		weapons.refill_ammo()
		weapons._switch_weapon(target)
	_previous_weapon = WeaponDefs.PISTOL
	_player_ref = null
	_respawn_timer = RESPONSE_DELAY


func _on_vehicle_destroyed(vehicle) -> void:
	if not _active:
		return
	# Los accidentes del tráfico y el daño en cadena no pagan: solo cuenta lo
	# que el jugador reventó (VehicleHealth deja la marca antes de emitir).
	if vehicle == null or not bool(vehicle.get_meta("player_caused", false)):
		return
	_score += DAMAGE_PER_VEHICLE
	_money_earned += MONEY_PER_VEHICLE
	GlobalMoney.add(MONEY_PER_VEHICLE)


func _disconnect_reward() -> void:
	if GlobalSignals.vehicle_destroyed.is_connected(_on_vehicle_destroyed):
		GlobalSignals.vehicle_destroyed.disconnect(_on_vehicle_destroyed)


func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if is_inside_tree():
		return get_tree().get_first_node_in_group("player")
	return null


func _weapon_system():
	if _player_ref == null or not is_instance_valid(_player_ref):
		return null
	return _player_ref.get_node_or_null("WeaponSystem")


# --- Icono procedural -----------------------------------------------------

func _animate_icon(delta: float) -> void:
	if _icon == null:
		return
	_icon_time += delta
	_icon.rotation.y += delta * 0.9
	_icon.position = ICON_OFFSET + Vector3(0.0, sin(_icon_time * 1.8) * 0.14, 0.0)


func _set_icon_visible(value: bool) -> void:
	if _icon != null:
		_icon.visible = value


func _build_icon() -> void:
	_icon = Node3D.new()
	_icon.name = "MayhemIcon"
	_icon.position = ICON_OFFSET
	add_child(_icon)

	var shell := _material(Color(0.12, 0.14, 0.12), 0.45, 0.8)
	var neon := _neon_material(Color(0.25, 1.0, 0.45), 3.0)
	var hot := _neon_material(Color(1.0, 0.18, 0.12), 2.4)

	var body := BoxMesh.new()
	body.size = Vector3(1.0, 0.28, 0.28)
	body.material = shell
	_add_mesh("LauncherBody", body, Vector3.ZERO)
	_add_mesh("LauncherTube", _tube_mesh(0.13, 1.5, neon),
		Vector3(0.0, 0.02, 0.18), true)
	_add_mesh("Muzzle", _tube_mesh(0.18, 0.16, hot),
		Vector3(0.0, 0.02, 0.95), true)

	var label := Label3D.new()
	label.name = "Label"
	label.text = "FRENESÍ"
	label.font_size = 72
	label.pixel_size = 0.006
	label.modulate = Color(1.0, 0.4, 0.25)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 0.95, 0.0)
	_icon.add_child(label)

	var light := OmniLight3D.new()
	light.name = "Glow"
	light.light_color = Color(1.0, 0.16, 0.1)
	light.light_energy = 2.6
	light.omni_range = 9.0
	light.position = Vector3(0.0, 0.25, 0.4)
	_icon.add_child(light)


func _add_mesh(node_name: String, mesh: Mesh, position3: Vector3,
		along_z: bool = false) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if along_z:
		instance.rotation.x = PI * 0.5
	_icon.add_child(instance)


func _tube_mesh(radius: float, height: float, material: Material) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	return mesh


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := _material(color, 0.35, 0.2)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material
