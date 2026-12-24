extends Node
## Verificación determinista del mobiliario que se rompe en las manzanas
## exteriores, sobre el distrito cargado: huecos libres en toda la ciudad, piezas
## según el barrio, entrada y salida con su manzana y rotura de cada una.

const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const BRIDGE_PATH := "res://scripts/world/outer_prop_bridge.gd"
const BUILDER_PATH := "res://scripts/world/chunk_builder.gd"
const FURNITURE_PATH := "res://scripts/world/block_furniture.gd"
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const EPS := 0.001
## Las pruebas de rotura flotan sobre la ciudad: nada las toca ni las tapa.
const SKY := Vector3(0.0, 300.0, 0.0)
const BREAK_TIME := 0.6

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _done := false
var _step := 0
var _time := 0.0
var _traffic := TrafficFreeze.new()
var _bridge: GDScript = null
var _stream: Node = null
var _sky: Array[Node3D] = []


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(delta: float) -> void:
	_time += delta
	match _step:
		0: _start()
		1: _break_props()
		2: _check_broken_props()


func _next() -> void:
	_step += 1
	_time = 0.0


func _start() -> void:
	_traffic.freeze(_tree)
	_bridge = load(BRIDGE_PATH)
	_stream = _district.get_node_or_null("CityStreaming")
	_check_layout()
	_check_live_blocks()
	_check_streamed_block()
	_next()


## Todas las manzanas exteriores: cada pieza cabe en la acera sin pisar solares,
## mobiliario fijo, farolas de esquina ni el portal del solar principal.
func _check_layout() -> void:
	var bad := 0
	var total := 0
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if CityConfig.is_core(col, row) or CityConfig.is_harbor(col, row):
				continue
			var taken := _taken(col, row)
			var chunk := _mount(col, row)
			for body in chunk.get_children():
				total += 1
				bad += int(not _fits(body, CityConfig.block_center(col, row), taken))
			chunk.free()
	_check.call(bad == 0 and total > 800,
		"hito 4c: %d piezas rompibles caben en la acera sin pisar nada (%d mal)" % [total, bad])


## Manzana de prueba en el aire, con las mismas piezas que la de la calle.
func _mount(col: int, row: int) -> Node3D:
	var chunk := Node3D.new()
	chunk.position = SKY
	_tree.root.add_child(chunk)
	_bridge.call("mount", chunk, col, row)
	return chunk


## Volúmenes ocupados de la manzana, en coordenadas locales.
func _taken(col: int, row: int) -> Array[AABB]:
	var center := CityConfig.block_center(col, row)
	var out: Array[AABB] = [AABB(Vector3(-8.0, 0.0, -18.0), Vector3(2.0, 3.0, 3.0)),
		AABB(Vector3(-17.4, 0.0, -17.4), Vector3(0.4, 5.0, 0.4)),
		AABB(Vector3(17.0, 0.0, 17.0), Vector3(0.4, 5.0, 0.4))]
	for lot: Dictionary in load(BUILDER_PATH).call("lots", col, row):
		var size: Vector3 = lot["size"]
		out.append(AABB((lot["offset"] as Vector3) - Vector3(size.x, 0.0, size.z) * 0.5, size))
	for piece: Dictionary in load(FURNITURE_PATH).call("pieces", col, row):
		var box: Vector3 = piece["size"]
		out.append(AABB((piece["pos"] as Vector3) - center - box * 0.5, box))
	return out


func _fits(body: Node3D, center: Vector3, taken: Array[AABB]) -> bool:
	var half := Vector2(0.6, 0.5) if _kind(body) == &"crate" else Vector2(0.32, 0.32)
	var local := body.position - center
	if maxf(absf(local.x) + half.x, absf(local.z) + half.y) > CityConfig.BLOCK_SIZE * 0.5 + EPS:
		return false
	var box := AABB(local - Vector3(half.x, 0.0, half.y), Vector3(half.x * 2.0, 0.5, half.y * 2.0))
	for other in taken:
		if box.intersects(other):
			return false
	return true


func _kind(body: Node) -> StringName:
	if body.is_in_group("hydrants"):
		return &"hydrant"
	if body.is_in_group("explosives"):
		return &"barrel"
	if body.has_method("break_off"):
		return &"lamp"
	return &"crate" if body is RigidBody3D and not body.is_in_group("vehicles") else &""


func _count(chunk: Node, kind: StringName) -> int:
	var total := 0
	for body in chunk.get_children():
		total += int(_kind(body) == kind)
	return total


## Manzanas que el streaming tiene cargadas: un hidrante cada una, y farola o
## barril y cajas según el barrio.
func _check_live_blocks() -> void:
	var chunks: Dictionary = _stream.get("_chunks")
	var wrong := 0
	for key: Vector2i in chunks:
		var zone := CityConfig.neighborhood(key.x, key.y)
		var heavy := zone == &"industrial" or zone == &"puerto"
		var slot := int(_bridge.call("free_slot", key.x, key.y) != Vector3.INF)
		var root: Node = chunks[key]
		wrong += int(_count(root, &"hydrant") != 1 or _count(root, &"barrel") != (slot if heavy else 0) \
			or _count(root, &"lamp") != (0 if heavy else slot) or _count(root, &"crate") != (2 if heavy else 0))
	_check.call(wrong == 0 and not chunks.is_empty(),
		"hito 4c: las %d manzanas cargadas llevan hidrante y lo propio de su barrio (%d mal)" % [chunks.size(), wrong])


## Una manzana lejana entra y sale por la vía del streaming.
func _check_streamed_block() -> void:
	var chunks: Dictionary = _stream.get("_chunks")
	var key := Vector2i(CityConfig.COLS_MIN, CityConfig.ROWS_MAX)
	if chunks.has(key):
		key = Vector2i(CityConfig.COLS_MAX, CityConfig.ROWS_MIN)
	_stream.call("_spawn", key)
	var root: Node = chunks[key]
	var mounted := _count(root, &"hydrant")
	_stream.call("_refresh")
	_check.call(mounted == 1 and root.is_queued_for_deletion() and not chunks.has(key),
		"hito 4c: las piezas entran y salen con su manzana")


## Primera manzana de la fila con una pieza en el hueco del perfil.
func _mount_with_slot(row: int) -> Node3D:
	for col in range(CityConfig.COLS_MIN, CityConfig.COLS_MAX + 1):
		if _bridge.call("free_slot", col, row) != Vector3.INF:
			return _mount(col, row)
	return Node3D.new()


## Al norte hay farolas y al sur, barriles y cajas.
func _break_props() -> void:
	_sky = [_mount_with_slot(CityConfig.ROWS_MIN), _mount_with_slot(CityConfig.ROWS_MAX)]
	var armed := 0
	for body in _sky[0].get_children() + _sky[1].get_children():
		match _kind(body):
			&"hydrant":
				body.call("take_damage", 10.0)
			&"lamp":
				_ram(body)
			&"barrel":
				_tow_barrel(body)
				body.call("take_damage", 100.0)
				armed += int(body.call("is_armed"))
				body.free()  # antes de que estalle: la onda alteraría lo demás
	_check.call(armed == 1, "hito 4c: el barril exterior se arma con los disparos")
	_next()


## La grúa se lleva el barril: si siguiera colgando de su manzana, el streaming lo
## borraría a medio remolque.
func _tow_barrel(barrel: Node3D) -> void:
	var tow: Node3D = load(FACTORY_PATH).create("tow")
	tow.position = barrel.global_position + Vector3(0.0, 0.0, -5.0)
	_tree.root.add_child(tow)
	var hook: Node = tow.get_node("TowHook")
	hook.call("try_hook")
	_check.call(hook.call("hooked_target") == barrel and barrel.get_parent() == tow.get_parent(),
		"hito 4c: el barril remolcado deja de depender de su manzana")
	tow.free()


## Un cuerpo de vehículo lanzado contra la farola: la derriba el sensor real.
func _ram(lamp: Node3D) -> void:
	var ram := RigidBody3D.new()
	ram.add_to_group("vehicles")
	ram.collision_layer = 2
	ram.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	ram.add_child(shape)
	ram.position = lamp.position + Vector3(4.0, 1.0, 0.0)
	_sky[0].add_child(ram)
	ram.linear_velocity = Vector3(-9.0, 0.0, 0.0)


func _check_broken_props() -> void:
	if _time < BREAK_TIME:
		return
	var dark := 0
	var burst := 0
	var loose := 0
	for body in _sky[0].get_children() + _sky[1].get_children():
		match _kind(body):
			&"hydrant":
				burst += int(body.call("is_bursting"))
			&"lamp":
				dark += int(body.call("is_broken") and not body.freeze \
					and body.get("_head").material_override != null)
			&"crate":
				loose += int(body.linear_velocity.y < -1.0)
	_check.call(dark == 1, "hito 4c: un coche derriba la farola y la luz se apaga")
	_check.call(burst == 2, "hito 4c: los hidrantes exteriores revientan de un disparo (%d de 2)" % burst)
	_check.call(loose == 2, "hito 4c: las cajas están sueltas y responden a la física (%d de 2)" % loose)
	for chunk in _sky:
		chunk.free()
	_traffic.thaw()
	_done = true
