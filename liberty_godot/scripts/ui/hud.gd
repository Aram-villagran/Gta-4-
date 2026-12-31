extends CanvasLayer
## HUD: velocidad, marcha, prompt contextual, salud, chaleco, dinero,
## indicador táctico minimalista y arma/balas actuales.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const Builders := preload("res://scripts/ui/hud_builders.gd")
const SpeedUnits := preload("res://scripts/ui/speed_units.gd")

@onready var _speed: Label = $Speed
@onready var _gear: Label = $Gear
@onready var _prompt: Label = $Prompt
@onready var _health: Label = $Health
@onready var _money: Label = $Money
@onready var _weapon: Label = $Weapon
@onready var _bullet_fill: ColorRect = $BulletTime/Track/Fill
@onready var _bullet: Control = $BulletTime
@onready var _crosshair: Control = $Crosshair
@onready var _dot: ColorRect = $Crosshair/Dot
@onready var _outline: ColorRect = $Crosshair/Outline
@onready var _minimap: Control = $Minimap
@onready var _damage_feedback: Control = $DamageFeedback

## Radio mínimo de la mira y bonus en píxeles al moverse y por disparo.
const CROSSHAIR_MIN := 3.0
const MOVE_SPREAD_PX := 12.0
const SHOT_SPREAD_PX := 6.0
const SHOT_KICK_DECAY := 60.0
const HITMARKER_TIME := 0.12
const TEXT_INTERVAL := 0.07
const TICK_DIRS: Array[Vector2] = [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
## Barra de tiempo bala: tenue en reposo, plena mientras se usa o se recarga.
const BULLET_IDLE := Color(1, 1, 1, 0.55)

var _vehicle = null
## Caja de cambios del coche conducido, o null si no tiene (patrulleros de la
## policía): se cachea al subir para no preguntar por ella en cada frame.
var _drivetrain = null
## Radio del coche (car_radio_system.gd), una sola para todos, null a pie.
var _radio = null
var _text_accum := 0.0
var _player = null
var _weapon_system = null
var _eliminated: Control = null
var _ticks: Array[ColorRect] = []
var _halos: Array[ColorRect] = []
var _marks: Array[ColorRect] = []
var _radius := 4.0
var _shot_kick := 0.0
var _last_ammo := -1
var _hitmarker: Control = null
var _hit_timer := 0.0


func _ready() -> void:
	_build_crosshair()
	_build_hitmarker()
	_eliminated = Builders.eliminated(self)
	Builders.threat_indicator(self)
	_weapon.visible = false
	set_vehicle(null)
	set_prompt("")
	_connect_signals()
	_update_money(GlobalMoney.money if GlobalMoney else 100)


func _connect_signals() -> void:
	if GlobalMoney:
		GlobalMoney.money_changed.connect(_update_money)
	var hooked: bool = GlobalSignals.has_signal("player_damaged")
	if hooked:
		GlobalSignals.connect("player_damaged", _on_player_damaged)
	_damage_feedback.set_signal_hooked(hooked)


## Daño recibido: `direction` es el impulso del golpe, así que la
## retroalimentación coloca el arco en el lado del atacante.
func _on_player_damaged(amount: float, direction: Vector3) -> void:
	_damage_feedback.show_damage(amount, direction)


func set_vehicle(vehicle) -> void:
	_vehicle = vehicle
	_drivetrain = vehicle.get(&"drivetrain") if vehicle != null else null
	_radio = get_tree().get_first_node_in_group(&"car_radio") if vehicle != null else null
	_speed.visible = vehicle != null
	_gear.visible = _drivetrain != null
	_minimap.set_vehicle(vehicle)


func set_player(player) -> void:
	_player = player
	if _minimap != null:
		_minimap.set_player(player)
	if _damage_feedback != null:
		_damage_feedback.set_player(player)
	if player != null:
		var ws = player.get_node_or_null("WeaponSystem")
		if ws:
			_weapon_system = ws
			if ws.has_signal("weapon_changed"):
				ws.weapon_changed.connect(_on_weapon_changed)
			if ws.has_signal("ammo_changed"):
				ws.ammo_changed.connect(_on_ammo_changed)
			if ws.has_signal("hit_confirmed"):
				ws.hit_confirmed.connect(_on_hit_confirmed)


func set_prompt(text: String) -> void:
	_prompt.text = text


func _update_bullet_time() -> void:
	if BulletTime == null:
		return
	_bullet_fill.anchor_right = clampf(BulletTime.charge, 0.0, 1.0)
	_bullet.modulate = Color.WHITE if BulletTime.active or BulletTime.charge < 1.0 \
		else BULLET_IDLE


func _update_money(total: int) -> void:
	_money.text = "$%d" % total


func _on_weapon_changed(_index: int, weapon_name: String, ammo: int, ammo_max: int) -> void:
	_weapon.visible = _armed()
	_weapon.text = weapon_name if ammo_max <= 0 else "%s · %d" % [weapon_name, ammo]
	_last_ammo = ammo


## Recargar o rellenar munición no abre la mira: solo lo hace un disparo.
func _on_ammo_changed(_index: int, ammo: int, _ammo_max: int) -> void:
	_weapon.visible = _armed()
	if _weapon_system:
		_weapon.text = "%s · %d" % [_weapon_system.get_weapon_name(), ammo]
	if _last_ammo >= 0 and ammo < _last_ammo:
		_shot_kick = minf(_shot_kick + SHOT_SPREAD_PX, 18.0)
	_last_ammo = ammo


## Cuatro marcas alrededor de la mira, rojas si el disparo dio en la cabeza.
func _build_crosshair() -> void:
	for i in 4:
		var vertical := i < 2
		var halo := ColorRect.new()
		halo.color = Color(0, 0, 0, 0.85)
		halo.size = Vector2(2, 8) if vertical else Vector2(8, 2)
		halo.size += Vector2(2, 2)
		halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(halo)
		_halos.append(halo)
		var tick := ColorRect.new()
		tick.color = Color(1, 1, 1, 0.95)
		tick.size = Vector2(2, 8) if vertical else Vector2(8, 2)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(tick)
		_ticks.append(tick)


func _build_hitmarker() -> void:
	_hitmarker = Control.new()
	_hitmarker.name = "Hitmarker"
	_hitmarker.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hitmarker.visible = false
	add_child(_hitmarker)
	for corner in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		var mark := ColorRect.new()
		mark.size = Vector2(10.0, 2.0)
		mark.pivot_offset = Vector2(5.0, 1.0)
		mark.position = corner * 9.0 - mark.size * 0.5
		mark.rotation = corner.angle()
		mark.color = Color(1, 1, 1, 1)
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hitmarker.add_child(mark)
		_marks.append(mark)


func _on_hit_confirmed(headshot: bool) -> void:
	var color := Color(1.0, 0.22, 0.18, 1.0) if headshot else Color(1, 1, 1, 1)
	for mark in _marks:
		mark.color = color
	_hitmarker.visible = true
	_hit_timer = HITMARKER_TIME
	SfxManager.play_hitmarker()


## Mira honesta: radio = tan(dispersión) / tan(FOV/2) × (alto / 2).
func _update_crosshair(delta: float) -> void:
	_shot_kick = maxf(_shot_kick - SHOT_KICK_DECAY * delta, 0.0)
	var camera := get_viewport().get_camera_3d()
	var target := CROSSHAIR_MIN
	if camera != null and _weapon_system != null and is_instance_valid(_weapon_system):
		# Desde el coche el drive-by sale al centro exacto: sin dispersión.
		var spread: float = 0.0 if _vehicle != null \
			else _weapon_system.effective_spread()
		var half_height := get_viewport().get_visible_rect().size.y * 0.5
		target = tan(spread) / tan(deg_to_rad(camera.fov) * 0.5) * half_height
		if _vehicle == null and _player != null and is_instance_valid(_player) \
				and Vector2(_player.velocity.x, _player.velocity.z).length() > 0.5:
			target += MOVE_SPREAD_PX
	target = maxf(target + _shot_kick, CROSSHAIR_MIN)
	_radius = lerpf(_radius, target, 1.0 - exp(-18.0 * delta))
	var center: Vector2 = _crosshair.size * 0.5
	# Sin apuntar ni disparar el centro de la pantalla queda despejado.
	var open := _shot_kick > 0.0 or _aiming()
	_dot.visible = open
	_outline.visible = open
	for i in 4:
		_ticks[i].visible = open
		_halos[i].visible = open
		var offset: Vector2 = TICK_DIRS[i] * _radius - _ticks[i].size * 0.5
		_ticks[i].position = center + offset
		_halos[i].position = center + offset - Vector2(1, 1)


## Con las manos vacías no hay mira: no se puede apuntar ni disparar.
func _armed() -> bool:
	return _weapon_system == null or not _weapon_system.has_method("is_armed") \
		or bool(_weapon_system.is_armed())


func _aiming() -> bool:
	return _weapon_system != null and is_instance_valid(_weapon_system) \
		and _weapon_system.get(&"_aiming") == true


func _process(delta: float) -> void:
	_update_bullet_time()
	_update_crosshair(delta)
	_crosshair.visible = not GlobalSignals.ui_blocking \
		and not GlobalSignals.is_player_dead and _armed()
	if _hitmarker != null:
		_hit_timer = maxf(_hit_timer - delta, 0.0)
		_hitmarker.visible = _hit_timer > 0.0 and not GlobalSignals.is_player_dead
	if _eliminated != null:
		_eliminated.visible = GlobalSignals.is_player_dead
	_text_accum += delta
	if _text_accum >= TEXT_INTERVAL and (LightFrame.now() or _text_accum > 0.2):
		_text_accum = 0.0
		_update_texts()


## Textos a ~14 Hz, solo se asigna .text si cambia lo formateado.
func _update_texts() -> void:
	if _player != null and is_instance_valid(_player):
		var health := "Salud: %d · Chaleco: %d" % [roundi(_player.health), roundi(_player.armor)]
		if _player.has_method("is_in_cover") and _player.is_in_cover():
			health += " · Cubierto"
		if health != _health.text:
			_health.text = health
	if _vehicle == null or not is_instance_valid(_vehicle) or not _vehicle.has_method(&"speed_kmh"):
		return
	var speed := SpeedUnits.text(_vehicle.speed_kmh(), _vehicle.global_position.z)
	if _radio != null and is_instance_valid(_radio) and _radio.has_method("current_name"):
		var station: String = _radio.current_name()
		if station != "" and station != "Radio apagada":
			speed += " · ♪ " + station
	if speed != _speed.text:
		_speed.text = speed
	if _drivetrain == null:
		return
	var gear := "R · %d rpm" % roundi(_drivetrain.rpm) \
		if "reversing" in _vehicle and _vehicle.reversing \
		else "Marcha %d · %d rpm" % [_drivetrain.gear, roundi(_drivetrain.rpm)]
	if _drivetrain.is_shifting():
		gear += " · Cambiando"
	if gear != _gear.text:
		_gear.text = gear
