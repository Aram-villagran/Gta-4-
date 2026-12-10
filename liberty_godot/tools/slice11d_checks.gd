extends Node
## Rebanada 11d (Fase 5): los seis fallos de partida real. Locales sin solape y
## con suelo en el umbral, rótulos del 24/7 alineados, escalones bajos, piso
## franco que solo adelanta la hora al dormir, paseo vs. esprint y manos vacías.
const LOCALES := ["Store247", "ModGarage", "LibertyDiner", "PawnShop"]
const WeaponProp := preload("res://scripts/combat/weapon_prop.gd")

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _player = null
var _world = null
var _day_night: Node = null
var _started := false
var _done := false

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player")
	_world = district.get_node_or_null("Slice7World")
	_day_night = tree.root.get_node_or_null("DayNight")

func finished() -> bool:
	return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	_slabs()
	_separation()
	_store_labels()
	_rest_hour()
	await _empty_hands()
	await _step_up()
	_done = true

## [119] Los cuatro locales tienen losa física bajo la puerta, en la capa 1.
func _slabs() -> void:
	print("[119] 5: umbrales con suelo sólido")
	for name in LOCALES:
		var local: Node = _world.get_node_or_null(name) if _world != null else null
		var slab: Node = local.get_node_or_null("ThresholdSlab") if local != null else null
		var shape := slab.get_node_or_null("Shape") as CollisionShape3D if slab != null else null
		_check.call(shape != null and shape.shape is BoxShape3D \
			and slab.collision_layer == 1,
			"%s tiene losa de umbral física" % name)
		if shape == null or local == null:
			continue
		var size: Vector3 = (shape.shape as BoxShape3D).size
		var door: Vector3 = local.to_local(local.call("door_position"))
		var flat := Vector2(door.x - slab.position.x, door.z - slab.position.z)
		_check.call(absf(flat.x) <= size.x * 0.5 and absf(flat.y) <= size.z * 0.5,
			"la losa de %s cubre la puerta" % name)

## [120] El perchero ya no vive encima del taller de pintura.
func _separation() -> void:
	print("[120] 5: perchero separado del taller")
	var wardrobe: Node3D = _world.get_node_or_null("Wardrobe") if _world != null else null
	var paint: Node3D = _tree.get_first_node_in_group("pay_n_spray") as Node3D
	_check.call(wardrobe != null and paint != null, "perchero y taller existen")
	if wardrobe == null or paint == null:
		return
	var gap := Vector2(wardrobe.global_position.x - paint.global_position.x,
		wardrobe.global_position.z - paint.global_position.z).length()
	_check.call(gap > 12.0, "el perchero queda a %.1f m del taller" % gap)

## [121] Los rótulos del 24/7 no se pisan entre sí.
func _store_labels() -> void:
	print("[121] 5: rótulos interiores alineados")
	var store: Node = _world.get_node_or_null("Store247") if _world != null else null
	var room: Node = store.call("interior") as Node if store != null else null
	var open := _label_with(room, "ABIERTO")
	var offers: Array[Node] = []
	if room != null:
		for node in room.find_children("*", "Label3D", true, false):
			if (node as Label3D).text.begins_with("OFERTA"):
				offers.append(node)
	_check.call(open != null and offers.size() == 4, "hay un rótulo por mostrador y ofertas")
	if open == null or offers.is_empty():
		return
	var clear := 99.0
	for offer in offers:
		clear = minf(clear, (open as Label3D).global_position.distance_to(
			(offer as Label3D).global_position))
	_check.call(clear > 1.2, "ABIERTO y OFERTA se separan %.1f m" % clear)

## [122] Entrar no mueve el reloj; dormir en la cama sí.
func _rest_hour() -> void:
	print("[122] 5: la hora cambia al dormir, no al entrar")
	var safe: Node = _world.get_node_or_null("Safehouse") if _world != null else null
	_check.call(safe != null and _day_night != null, "piso franco y ciclo del día existen")
	if safe == null or _day_night == null:
		return
	var before: float = _day_night.get("time_of_day")
	safe.call("enter", _player)
	_check.call(is_equal_approx(float(_day_night.get("time_of_day")), before),
		"cruzar la puerta no cambia la hora")
	var bed: Node = safe.get_node_or_null("Bed")
	_check.call(bed != null and bed.is_in_group("interactables"),
		"la cama del piso franco responde a la interacción")
	if bed == null:
		return
	_check.call(not String(bed.call("get_prompt", _player)).contains("Dormir"),
		"lejos de la cama no invita a dormir")
	bed.call("rest", _player)
	_check.call(is_equal_approx(fmod(before + 120.0, 480.0),
		float(_day_night.get("time_of_day"))), "dormir adelanta 6 horas")

## [123] La tecla 1 deja las manos libres; elegir arma la devuelve a la mano.
func _empty_hands() -> void:
	print("[123] 5: manos vacías y arma en la mano derecha")
	var weapons: Node = _player.get_node_or_null("WeaponSystem") if _player != null else null
	_check.call(weapons != null and weapons.has_method("is_armed"),
		"el jugador lleva el sistema de armas")
	if weapons == null:
		return
	var prop: Node3D = null
	for node in weapons.get_children():
		if node.get_script() == WeaponProp:
			prop = node as Node3D
	_check.call(prop != null, "el sistema de armas monta su malla 3D")
	var bone := _player.find_child("WeaponBone", true, false) as BoneAttachment3D
	_check.call(bone != null and bone.bone_name == "hand_r",
		"la malla cuelga del hueso de la mano derecha")
	var pivot: Node3D = bone.get_node_or_null("WeaponPivot") if bone != null else null
	weapons.call("_switch_weapon", int(weapons.call("current_index")))
	await _esperar(3)
	_check.call(bool(weapons.call("is_armed")) and pivot != null and pivot.visible,
		"empuñada, el arma se ve sujeta en la mano")
	weapons.call("select_slot", -1)  # ranura UNARMED (tecla 1)
	await _esperar(3)
	_check.call(not bool(weapons.call("is_armed")) \
		and (pivot == null or not pivot.visible),
		"la ranura de manos libres deja la mano vacía y sin malla")
	weapons.call("_switch_weapon", int(weapons.call("current_index")))
	await _esperar(3)
	_check.call(bool(weapons.call("is_armed")) and pivot != null and pivot.visible,
		"volver a elegir el arma la pone de nuevo en la mano")


## [124] Andando sube una banqueta de 0,18 m y no trepa una pared de 1,2 m.
func _step_up() -> void:
	print("[124] 5: paso automático de escalones bajos")
	if _player == null:
		_check.call(false, "hay jugador para probar el escalón")
		return
	var previa: Vector3 = _player.global_position
	var yaw: float = _player.rotation.y
	var suelo := _caja(Vector3(900.0, 2.5, 900.0), Vector3(8.0, 1.0, 8.0))
	var banqueta := _caja(Vector3(900.0, 3.09, 900.0), Vector3(8.0, 0.18, 1.2))
	var pared := _caja(Vector3(900.0, 3.6, 897.4), Vector3(8.0, 1.2, 0.6))
	_player.global_position = Vector3(900.0, 4.4, 901.4)
	_player.rotation.y = 0.0
	_player.velocity = Vector3.ZERO
	await _esperar_suelo()
	var base: float = _player.global_position.y
	var z0: float = _player.global_position.z
	_pulsar_w(true)
	await _esperar(75)
	var alto: float = _player.global_position.y
	var avance: float = z0 - _player.global_position.z
	_check.call(avance > 0.5,
		"la prueba empuja al jugador hacia el escalón (%.2f m)" % avance)
	_check.call(alto > base + 0.12 and alto < base + 0.3,
		"andando sube la banqueta de 0,18 m (y %.2f → %.2f)" % [base, alto])
	await _esperar(70)
	var tope: float = _player.global_position.y
	_check.call(tope < alto + 0.1, "la pared de 1,2 m no se trepa (y %.2f)" % tope)
	_pulsar_w(false)
	_player.global_position = previa
	_player.rotation.y = yaw
	_player.velocity = Vector3.ZERO
	suelo.free(); banqueta.free(); pared.free()


## Espera a que el cuerpo aterrice: la suite puede dejarlo en el aire.
func _esperar_suelo() -> void:
	await _esperar(3)
	for _i in 90:
		if bool(_player.call("is_on_floor")):
			return
		await _esperar(1)


## Caja estática en la capa del jugador: solo colisión, la prueba no dibuja.
func _caja(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	_tree.root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	return body


func _pulsar_w(activo: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = activo
	Input.parse_input_event(event)


func _esperar(frames: int) -> void:
	for _i in frames:
		await _tree.process_frame


func _label_with(room: Node, text: String) -> Label3D:
	if room == null:
		return null
	for node in room.find_children("*", "Label3D", true, false):
		if (node as Label3D).text.begins_with(text):
			return node as Label3D
	return null
