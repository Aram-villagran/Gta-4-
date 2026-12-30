extends Node
## Precalentamiento del arranque: la chapa de los coches ya está guardada antes del primer
## choque, y la explosión de calentamiento no deja nodos, señales ni estrellas.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const Stage := preload("res://tools/h5_vehicle_stage.gd")
const BodyDamage := preload("res://scripts/vehicle/vehicle_body_damage.gd")
const MeshKit := preload("res://scripts/vehicle/vehicle_mesh_kit.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")
# Ruta y no preload: compilarla antes de los autoloads rompe el arranque.
const EXPLOSION := "res://scripts/combat/explosion.gd"
const STEP := 1.0 / 60.0
## El efecto se borra a los 2 s. Margen para una máquina cargada.
const CLEANUP_S := 6.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _blasts := 0
var _wanted: Node = null
var _host: Node3D = null
var _signals: Node = null
var _boom: GDScript = null
var _spawned: Array[Node] = []


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_wanted = tree.root.get_node(^"WantedManager")
	_host = tree.get_first_node_in_group("player") as Node3D
	_signals = tree.root.get_node(^"GlobalSignals")
	_boom = load(EXPLOSION)
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if not _started and _check.is_valid():
		_started = true
		_run()


func _run() -> void:
	print("[PWM] Precalentamiento de chapa y explosión")
	_cache_filled()
	var freeze := TrafficFreeze.new()
	freeze.freeze(_tree)
	await _first_crash()
	await _explosion()
	freeze.thaw()
	_done = true


func _shared_meshes() -> Array:
	return BezierCarBody._meshes.values() + MeshKit._shared.values()


func _cache_filled() -> void:
	var meshes := _shared_meshes()
	var missing := meshes.filter(func(mesh: Mesh) -> bool: return not BodyDamage._rest_cache.has(mesh))
	_check.call(BezierCarBody._meshes.size() >= BezierBodyProfile.ARCHETYPE_COUNT \
		and not MeshKit._shared.is_empty() and missing.is_empty(),
		"toda carrocería compartida ya tiene su forma en reposo guardada (%d, faltan %d)" \
		% [meshes.size(), missing.size()])
	var wrong := meshes.filter(func(mesh: ArrayMesh) -> bool: return not _same_as_gpu(mesh))
	_check.call(wrong.is_empty(),
		"lo guardado coincide con lo que devolvería la GPU (%d distintas)" % wrong.size())


func _boxes_match() -> void:
	var sizes := BodyDamage._rest_cache.keys().filter(
		func(key: Variant) -> bool: return key is Vector3)
	var wrong := sizes.filter(_box_differs)
	_check.call(not sizes.is_empty() and wrong.is_empty(),
		"las cajas se guardan por tamaño e igual que en la GPU (%d, %d distintas)" \
		% [sizes.size(), wrong.size()])


func _box_differs(size: Vector3) -> bool:
	var box := BoxMesh.new()
	box.size = size
	return not _same_as_gpu(BodyDamage._subdivided(box), size)


func _same_as_gpu(mesh: Mesh, key: Variant = mesh) -> bool:
	var saved: Array = BodyDamage._rest_cache.get(key, [])
	if saved.size() != mesh.get_surface_count():
		return false
	for i in saved.size():
		var gpu := mesh.surface_get_arrays(i)
		for channel in Mesh.ARRAY_MAX:
			if (saved[i][channel] == null) != (gpu[channel] == null):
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
	var read := BodyDamage._rest_cache.size()
	var extras: Node = car.get_node(^"VehicleExtras")
	# Lejos del jugador la burbuja pudo congelarlo en la espera, y así no registra choques.
	PhysicsBubble.release(car)
	extras.reset_impact()
	extras.sample_crash(car.global_basis * Vector3(0.0, 0.0, -20.0), STEP)
	extras.sample_crash(Vector3.ZERO, STEP)
	_check.call(shell.mesh != original and BodyDamage._rest_cache.size() == read,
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


func _explosion() -> void:
	var stars: int = _wanted.stars
	_signals.explosion.connect(_on_blast)
	_tree.root.child_entered_tree.connect(_on_spawned)
	_boom.headless_test_mode = true
	_boom.prewarm(_host)
	# Dos cuadros: el primero puede llegar antes de que corran las llamadas diferidas.
	for i in 2:
		await _tree.process_frame
	_boom.headless_test_mode = false
	_check.call(_spawned.size() >= 2 and _boom._fire != null and _boom._puff != null,
		"el precalentamiento lanza el efecto y conserva sus materiales")
	_tree.root.child_entered_tree.disconnect(_on_spawned)
	var waited := 0.0
	while waited < CLEANUP_S and _alive() > 0:
		await _tree.create_timer(0.2, false).timeout
		waited += 0.2
	_check.call(_alive() == 0, "la explosión de calentamiento no deja nodos (%d)" % _alive())
	_signals.explosion.disconnect(_on_blast)
	_check.call(_blasts == 0 \
		and _wanted.stars == stars,
		"ni avisa de una explosión ni cambia las estrellas")


func _alive() -> int:
	return _spawned.filter(func(node: Variant) -> bool: return is_instance_valid(node)).size()


func _on_spawned(node: Node) -> void:
	if node is GPUParticles3D or node is OmniLight3D:
		_spawned.append(node)


func _on_blast(_at: Vector3, _radius: float, _damage: float) -> void:
	_blasts += 1
