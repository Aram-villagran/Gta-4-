extends Node
## Precalentamiento del arranque: la chapa de los coches ya está guardada antes del primer
## choque, y ni los disparos ni las explosiones crean nodos en plena partida.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const RestShapes := preload("res://scripts/vehicle/rest_shapes.gd")
const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
const FxPool := preload("res://scripts/visual/fx_pool.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const EXPLOSION := "res://scripts/combat/explosion.gd"
const IMPACT := "res://scripts/visual/impact_fx.gd"
const TRACER := "res://scripts/visual/tracer_fx.gd"
const STEP := 1.0 / 60.0
const EMITTERS := 24
const VOICES := 24

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _created: Array[String] = []


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[PWM] Precalentamiento de chapa y efectos")
	if _tree.get_first_node_in_group("player") == null:  # sin mapa nadie la ha calentado
		BezierCarBody.prewarm()
	_cache_filled()
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	await _first_crash()
	await _effects()
	freeze.thaw()
	_done = true


## Panel curvo y piezas de cada modelo: las dos mallas que un choque puede abollar.
func _shared_meshes() -> Array[Mesh]:
	var meshes: Array[Mesh] = []
	for built: Array in CurvedSkin._meshes.values():
		meshes.append(built[0])
		meshes.append(built[1])
	return meshes


func _cache_filled() -> void:
	var meshes := _shared_meshes()
	var missing := meshes.filter(func(mesh: Mesh) -> bool: return not RestShapes._cache.has(mesh))
	_check.call(meshes.size() >= 2 * BezierBodyProfile.ARCHETYPE_COUNT and missing.is_empty(),
		"toda carrocería compartida ya tiene su forma en reposo guardada (%d, faltan %d)" \
		% [meshes.size(), missing.size()])
	var wrong := meshes.filter(func(mesh: ArrayMesh) -> bool: return not _same_as_gpu(mesh))
	_check.call(wrong.is_empty(),
		"lo guardado coincide con lo que devolvería la GPU (%d distintas)" % wrong.size())


func _boxes_match() -> void:
	RestShapes.of(BoxMesh.new())  # las carrocerías curvas ya no traen cajas a la vista
	var sizes := RestShapes._cache.keys().filter(
		func(key: Variant) -> bool: return key is Vector3)
	var wrong := sizes.filter(_box_differs)
	_check.call(not sizes.is_empty() and wrong.is_empty(),
		"las cajas se guardan por tamaño e igual que en la GPU (%d, %d distintas)" \
		% [sizes.size(), wrong.size()])


func _box_differs(size: Vector3) -> bool:
	var box := BoxMesh.new()
	box.size = size
	return not _same_as_gpu(RestShapes.subdivided(box), size)


func _same_as_gpu(mesh: Mesh, key: Variant = mesh) -> bool:
	var saved: Array = RestShapes._cache.get(key, [])
	if saved.size() != mesh.get_surface_count():
		return false
	for i in saved.size():
		var gpu := mesh.surface_get_arrays(i)
		for channel in Mesh.ARRAY_MAX:
			# Con normales, Godot inventa la tangente al subir: en la CPU no existe.
			if channel != Mesh.ARRAY_TANGENT and (saved[i][channel] == null) != (gpu[channel] == null):
				return false
		if saved[i][Mesh.ARRAY_INDEX] != gpu[Mesh.ARRAY_INDEX] \
			or not _close(saved[i][Mesh.ARRAY_VERTEX], gpu[Mesh.ARRAY_VERTEX]) \
			or not _close(saved[i][Mesh.ARRAY_NORMAL], gpu[Mesh.ARRAY_NORMAL]):
			return false
	return true


## La GPU guarda las normales comprimidas: iguales salvo redondeo.
func _close(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i].distance_squared_to(b[i]) > 0.0001:
			return false
	return true


func _first_crash() -> void:
	var stage := Stage.new(_tree)
	var camera := _tree.root.get_camera_3d()
	var near := stage.place(Camera3D.new(), Vector3(6.0, Stage.CAR_Y + 3.0, 15.0)) as Camera3D
	near.make_current()
	var car := stage.spawn(Vector3(0.0, Stage.CAR_Y, 0.0))
	car.set_physics_process(false)
	for i in 2:  # la chapa se guarda en una llamada diferida
		await _tree.process_frame
	_boxes_match()
	var shell: MeshInstance3D = car.get_node(NodePath(BezierCarBody.NODE_NAME))
	var original := shell.mesh
	var read := RestShapes._cache.size()
	var extras: Node = car.get_node(^"VehicleExtras")
	# Lejos del jugador la burbuja pudo congelarlo en la espera, y así no registra choques.
	PhysicsBubble.release(car)
	extras.reset_impact()
	extras.sample_crash(car.global_basis * Vector3(0.0, 0.0, -20.0), STEP)
	extras.sample_crash(Vector3.ZERO, STEP)
	_check.call(shell.mesh != original and RestShapes._cache.size() == read,
		"el primer choque abolla la chapa sin leer ninguna malla de la GPU")
	await _freeze_in_place(car)
	if is_instance_valid(camera):
		camera.make_current()
	stage.clear()


## Colocado tras entrar al árbol, como el tráfico que ya circuló: Jolt lo devolvía al origen.
func _freeze_in_place(car: Node3D) -> void:
	var here := car.global_position
	PhysicsBubble._set_kinematic(car, true)
	for i in 3:
		await _tree.physics_frame
	_check.call(car.global_position.distance_to(here) < 0.5,
		"congelar un coche lejano no lo mueve de sitio")


## Una ráfaga completa sale del pool: ni un nodo nuevo en todo el árbol.
func _effects() -> void:
	var pool: Node3D = FxPool.shared()
	_check.call(pool.emitter_count() == EMITTERS, "hay %d emisores listos" % pool.emitter_count())
	if AudioServer.get_driver_name() != "Dummy":  # sin tarjeta no se crean voces
		var voices: Array = _tree.root.get_node(^"SfxManager")._pool
		_check.call(voices.size() == VOICES, "hay %d voces de audio listas" % voices.size())
	FxPool.headless_test_mode = true
	_tree.node_added.connect(_on_node_added)
	for shot in 30:
		var at := Vector3(shot, 2.0, 0.0)
		load(IMPACT).bullet_impact(at, Vector3.UP)
		load(IMPACT).sparks(at, Vector3.UP)
		load(IMPACT).glass(at, Vector3.RIGHT)
		load(TRACER).spawn(Vector3.ZERO, at)
		load(EXPLOSION).spawn_effect(pool, at, 6.0)
	_check.call(pool.tracers.live_count() > 0, "las trazadoras se dibujan")
	# Dos cuadros: lo diferido también cuenta.
	for i in 2:
		await _tree.process_frame
	_tree.node_added.disconnect(_on_node_added)
	FxPool.headless_test_mode = false
	_check.call(_created.is_empty(), "30 tiros y 30 explosiones no crean nodos %s" % [_created.slice(0, 4)])


func _on_node_added(node: Node) -> void:
	if node is GPUParticles3D or node is Light3D or node is MeshInstance3D or node is AudioStreamPlayer3D:
		_created.append(str(node.get_path()))
