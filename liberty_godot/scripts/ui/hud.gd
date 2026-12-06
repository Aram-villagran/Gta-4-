extends CanvasLayer
## HUD: velocidad, marcha, prompt contextual, salud, chaleco, dinero,
## estrellas de búsqueda y arma/balas actuales.

@onready var _speed: Label = $Speed
@onready var _gear: Label = $Gear
@onready var _prompt: Label = $Prompt
@onready var _health: Label = $Health
@onready var _money: Label = $Money
@onready var _wanted: Label = $Wanted
@onready var _weapon: Label = $Weapon
@onready var _bullet_fill: ColorRect = $BulletTime/Fill
@onready var _bullet_label: Label = $BulletTime/Label
@onready var _crosshair: Control = $Crosshair
@onready var _minimap: Control = $Minimap

var _vehicle = null
var _player = null
var _weapon_system = null
var _eliminated: Control = null


func _ready() -> void:
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_build_eliminated()
	set_vehicle(null)
	set_prompt("")
	_connect_signals()
	_update_money(GlobalMoney.money if GlobalMoney else 100)
	_update_wanted(WantedManager.stars if WantedManager else 0)


func _connect_signals() -> void:
	if GlobalMoney:
		GlobalMoney.money_changed.connect(_update_money)
	if WantedManager:
		GlobalSignals.wanted_level_changed.connect(_update_wanted)


func set_vehicle(vehicle) -> void:
	_vehicle = vehicle
	_speed.visible = vehicle != null
	_gear.visible = vehicle != null
	_minimap.set_vehicle(vehicle)


func set_player(player) -> void:
	_player = player
	if _minimap != null:
		_minimap.set_player(player)
	if player != null:
		var ws = player.get_node_or_null("WeaponSystem")
		if ws:
			_weapon_system = ws
			if ws.has_signal("weapon_changed"):
				ws.weapon_changed.connect(_on_weapon_changed)
			if ws.has_signal("ammo_changed"):
				ws.ammo_changed.connect(_on_ammo_changed)


func set_prompt(text: String) -> void:
	_prompt.text = text


func _update_bullet_time() -> void:
	if BulletTime == null:
		return
	_bullet_fill.anchor_right = clampf(BulletTime.charge, 0.0, 1.0)
	_bullet_label.modulate = Color(1, 1, 1, 1) if BulletTime.active else Color(1, 1, 1, 0.6)


## Letrero rojo centrado que aparece entre la muerte y la reaparición.
func _build_eliminated() -> void:
	_eliminated = Control.new()
	_eliminated.name = "Eliminated"
	_eliminated.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_eliminated.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_eliminated)
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color(0.22, 0.0, 0.0, 0.32)
	_eliminated.add_child(veil)
	var title := Label.new()
	title.text = "ELIMINADO"
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_top = -40.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color(0.85, 0.06, 0.06))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	title.add_theme_constant_override("outline_size", 14)
	_eliminated.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Reapareciendo en el hospital..."
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subtitle.offset_top = 90.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 24)
	subtitle.add_theme_color_override("font_color", Color(0.95, 0.75, 0.75))
	subtitle.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	subtitle.add_theme_constant_override("outline_size", 6)
	_eliminated.add_child(subtitle)
	_eliminated.visible = false


func _update_money(total: int) -> void:
	_money.text = "$%d" % total


func _update_wanted(level: int) -> void:
	if level <= 0:
		_wanted.text = ""
	else:
		_wanted.text = "★".repeat(level) + "☆".repeat(4 - level)


func _on_weapon_changed(_index: int, weapon_name: String, ammo: int, _ammo_max: int) -> void:
	_weapon.text = "%s · %d" % [weapon_name, ammo]


func _on_ammo_changed(_index: int, ammo: int, _ammo_max: int) -> void:
	if _weapon_system:
		_weapon.text = "%s · %d" % [_weapon_system.get_weapon_name(), ammo]


func _process(_delta: float) -> void:
	_update_bullet_time()
	_crosshair.visible = not GlobalSignals.ui_blocking \
		and not GlobalSignals.is_player_dead
	if _eliminated != null:
		_eliminated.visible = GlobalSignals.is_player_dead
	if _player != null and is_instance_valid(_player):
		_health.text = "Salud: %d · Chaleco: %d" % [roundi(_player.health), roundi(_player.armor)]
		if _player.has_method("is_in_cover") and _player.is_in_cover():
			_health.text += " · Cubierto"

	if _vehicle == null or not is_instance_valid(_vehicle):
		return
	_speed.text = "%d km/h" % roundi(_vehicle.speed_kmh())
	var radio = _vehicle.get_node_or_null("VehicleRadio")
	if radio != null and radio.has_method("current_name"):
		var station: String = radio.current_name()
		if station != "" and station != "Radio apagada":
			_speed.text += " · ♪ " + station
	if _vehicle.reversing:
		_gear.text = "R · %d rpm" % roundi(_vehicle.drivetrain.rpm)
	else:
		_gear.text = "Marcha %d · %d rpm" % [_vehicle.drivetrain.gear, roundi(_vehicle.drivetrain.rpm)]
	if _vehicle.drivetrain.is_shifting():
		_gear.text += " · Cambiando"