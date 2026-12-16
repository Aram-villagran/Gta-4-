extends Node3D
## Interacciones del club: carta de bebidas (1/2/3), propina en pista (T),
## baile privado de 12 s (-2 estrellas) y la regla de seguridad "no tocar"
## (F), que a la segunda falta vuelve hostiles a los guardias.

const DRINK_HOUSE := {"name": "Casa", "cost": 50, "health": 40.0, "drunk": 0.0}
const DRINKS := [
	{"name": "Tónica", "cost": 20, "health": 25.0, "drunk": 0.0},
	{"name": "Trago Doble Liberty", "cost": 45, "health": 50.0, "drunk": 25.0},
	{"name": "Botella VIP", "cost": 120, "health": 100.0, "armor": 50.0, "stars": 1},
]
const TIP_COST := 25
const TIP_STAR_AT := 100
const PRIVATE_TIME := 12.0
const PRIVATE_STARS := 2
const SAFE_RANGE := 5.5
const WARN_LIMIT := 2

var _club = null
var _player = null
var _vip = null
var _stage: Node3D = null
var _label: Label = null
var _money_bags: Array[Node3D] = []
var _drunk := 0.0
var _tips := 0
var _breaches := 0
var _hostile := false
var _glow_base := -1.0


func setup(club, player) -> void:
	_club = club
	_player = player
	if club != null and club.has_method("get_vip"):
		_vip = club.get_vip()
	if club != null and club.has_method("get_stage"):
		_stage = club.get_stage() as Node3D
	_build_label()


func _build_label() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ClubUI"
	add_child(layer)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_label.offset_left = 24.0
	_label.offset_top = -150.0
	_label.offset_bottom = -60.0
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.9))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _select_drink(0)
			KEY_2: _select_drink(1)
			KEY_3: _select_drink(2)
			KEY_T: _tip()
			KEY_F: _breach()


func _process(delta: float) -> void:
	if _drunk > 0.0:
		_drunk = maxf(_drunk - delta, 0.0)
		_update_drunk_effect()
	if _club == null or not is_instance_valid(_club) or not _club.visible:
		if _label != null:
			_label.text = ""
		return
	_update_label()


func _update_label() -> void:
	if _label == null:
		return
	var station: String = _club.get_near_station() if _club.has_method("get_near_station") else ""
	var lines: Array[String] = []
	if station == "bar":
		for i in DRINKS.size():
			lines.append("%d — %s ($%d)" % [i + 1, DRINKS[i]["name"], DRINKS[i]["cost"]])
		lines.append("E — Pedir bebida ($25) · agua gratis sin saldo")
	elif station == "private":
		lines.append("Privado: rutina del reparto · la búsqueda baja un 25 % más rápido")
	elif station != "":
		lines.append("T — Propina ($%d) · F — No tocar" % TIP_COST)
	if _drunk > 0.0:
		lines.append("Embriaguez %.0f s" % ceilf(_drunk))
	if _breaches > 0 and not _hostile:
		lines.append("Aviso %d/%d: mantén las manos quietas" % [_breaches, WARN_LIMIT])
	_label.text = "\n".join(lines)


## Compra directa de una bebida de la carta con 1/2/3, solo en la barra.
func _select_drink(index: int) -> void:
	if _club == null or not _club.visible or _player == null:
		return
	if _club.get_near_station() != "bar":
		return
	var drink: Dictionary = DRINKS[index]
	if GlobalMoney == null or GlobalMoney.money < int(drink["cost"]):
		return
	GlobalMoney.spend(int(drink["cost"]))
	_heal(float(drink.get("health", 0.0)))
	if drink.has("armor"):
		_player.add_armor(float(drink["armor"]))
	if drink.has("stars") and WantedManager != null:
		WantedManager.set_stars(maxi(WantedManager.stars - int(drink["stars"]), 0))
	if float(drink.get("drunk", 0.0)) > 0.0:
		_drunk = maxf(_drunk, float(drink["drunk"]))
		_drunk = minf(_drunk + 6.0, 60.0)


func _heal(amount: float) -> void:
	if _player != null and _player.has_method("heal"):
		_player.heal(amount)


## Propina en la pista: $25, billetes físicos y -1 estrella a los $100.
func _tip() -> void:
	if _club == null or not _club.visible or _player == null:
		return
	if _dist_to_stage() > SAFE_RANGE * 1.6:
		return
	if GlobalMoney == null or GlobalMoney.money < TIP_COST:
		return
	GlobalMoney.spend(TIP_COST)
	_tips += TIP_COST
	_throw_money()
	if _tips >= TIP_STAR_AT and WantedManager != null:
		_tips = 0
		WantedManager.set_stars(maxi(WantedManager.stars - 1, 0))


## Regla de seguridad: el primer F avisa, el segundo vuelve hostiles a todos.
func _breach() -> void:
	if _club == null or not _club.visible or _player == null:
		return
	if _dist_to_stage() > SAFE_RANGE:
		return
	_breaches += 1
	if _breaches < WARN_LIMIT:
		return
	_hostile = true
	if WantedManager != null:
		WantedManager.set_stars(maxi(WantedManager.stars, 1))
	var guard = get_tree().get_first_node_in_group("club_security")
	if guard != null and guard.has_method("provoke"):
		guard.call("provoke")
	_player.take_damage(12.0, Vector3.ZERO, false)


func _dist_to_stage() -> float:
	var center: Vector3 = global_position
	if _stage != null and is_instance_valid(_stage):
		center = _stage.global_position
	return _player.global_position.distance_to(center)


## Billetes que caen en la tarima; se limpian solos y tienen tope.
func _throw_money() -> void:
	var parent := get_tree().root
	for i in 6:
		var bill := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.16, 0.004, 0.07)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.15, 0.55, 0.25)
		material.emission_enabled = true
		material.emission = Color(0.1, 0.4, 0.18)
		material.emission_energy_multiplier = 0.4
		mesh.material = material
		bill.mesh = mesh
		parent.add_child(bill)
		var origin: Vector3 = _player.global_position + Vector3(
			randf_range(-0.3, 0.3), 1.3, randf_range(-0.3, 0.3))
		bill.global_position = origin
		bill.rotation = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0)
		var tween := bill.create_tween()
		tween.set_parallel(true)
		tween.tween_property(bill, "global_position",
			origin + Vector3(randf_range(-1.4, 1.4), -1.1, randf_range(-1.4, 1.4)), 1.0)
		tween.tween_property(bill, "rotation", bill.rotation + Vector3(2.0, 3.0, 0.0), 1.0)
		tween.chain().tween_callback(bill.queue_free)
		_money_bags.append(bill)
	_trim_bills()


func _trim_bills() -> void:
	var write_idx := 0
	for item in _money_bags:
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			_money_bags[write_idx] = item
			write_idx += 1
	_money_bags.resize(write_idx)
	while _money_bags.size() > 24:
		var old: Node3D = _money_bags.pop_front() as Node3D
		if is_instance_valid(old):
			old.queue_free()


## Tambaleo de cámara y brillo extra mientras dura la embriaguez.
func _update_drunk_effect() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _drunk > 0.0:
		var t := Time.get_ticks_msec() * 0.001
		camera.h_offset = sin(t * 2.3) * 0.035 * minf(_drunk / 25.0, 1.0)
		camera.v_offset = sin(t * 1.7 + 1.2) * 0.025 * minf(_drunk / 25.0, 1.0)
		_set_glow(1.25)
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		_set_glow(_glow_base if _glow_base >= 0.0 else 1.0)


func _set_glow(intensity: float) -> void:
	var world := get_tree().get_first_node_in_group("world_environment")
	if world == null:
		return
	var env: Environment = world.environment if world.get("environment") != null else null
	if env == null or env.glow_enabled == false:
		return
	if _glow_base < 0.0:
		_glow_base = env.glow_intensity
	env.glow_intensity = maxf(_glow_base, intensity)


func drink_count() -> int:
	return DRINKS.size()


func is_drunk() -> bool:
	return _drunk > 0.0


func tips_total() -> int:
	return _tips


func is_security_hostile() -> bool:
	return _hostile


func breaches() -> int:
	return _breaches


## Baile privado largo con recompensa doble; respeta la ruta de slice5 si se
## llama sin argumentos desde el club.
func start_vip_dance() -> void:
	if _vip != null and _vip.has_method("start_private_dance"):
		_vip.start_private_dance(PRIVATE_TIME, PRIVATE_STARS)
