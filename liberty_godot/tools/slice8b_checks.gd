extends Node
## Rebanada 8b: explosivos de barril. Un choque leve no los arma, uno fuerte
## enciende el aviso de 0,30 s, la cadena respeta su desfase y nunca hay más
## de 6 explosiones activas a la vez. Se ejecuta desde tools/slice2_smoke.gd.
## Sin identificadores de autoload: el árbol y load() resuelven todo aquí.

const PROP_SCRIPT := "res://scripts/world/explosive_prop.gd"
const ZONE := Vector3(600.0, 0.0, 600.0)
const SINGLE_POS := Vector3(588.0, 1.2, 586.0)
const CHAIN_FIRST := Vector3(600.0, 1.2, 596.0)
const CHAIN_GAP := 6.0
const CROWD_CENTER := Vector3(610.0, 1.2, 616.0)
const CROWD_GAP := 0.9
const LIGHT_SPEED := 3.33
const HARD_SPEED := 11.11
const PEDESTRIAN_SPEED := 9.0

var _tree: SceneTree = null; var _check: Callable = Callable()
var _steps: Array = []; var _step := 0; var _wait := 0.0
var _clock := 0.0
var _script: Script = null
var _signals: Node = null
var _floor: StaticBody3D = null
var _barrel = null
var _chain: Array = []
var _crowd: Array = []
var _times: Array = []
var _sites: Array = []
var _recording := false
var _sampling := false
var _max_active := 0


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_script = load(PROP_SCRIPT)
	_signals = tree.root.get_node_or_null("GlobalSignals")
	_steps = [
		[_setup_ground, 0.0], [_setup_single, 0.6], [_hit_light, 0.5],
		[_check_light, 0.0], [_hit_pedestrian, 0.4], [_check_pedestrian, 0.0],
		[_hit_hard, 0.45], [_check_hard, 0.0],
		[_setup_chain, 0.1], [_detonate_chain, 1.2], [_check_chain, 0.0],
		[_setup_crowd, 0.1], [_detonate_crowd, 1.8], [_check_crowd, 0.0],
		[_cleanup, 0.0],
	]


func finished() -> bool:
	return not _check.is_null() and _step >= _steps.size() and _wait <= 0.0


func advance(delta: float) -> void:
	if _check.is_null():
		return
	_clock += delta
	if _sampling and _script != null:
		_max_active = maxi(_max_active, int(_script.active_count()))
	_wait -= delta
	if _wait > 0.0:
		return
	while _step < _steps.size():
		var step: Array = _steps[_step]
		_step += 1
		(step[0] as Callable).call()
		_wait = step[1]
		if _wait > 0.0:
			return


## Zona de pruebas aislada: suelo propio lejos del distrito.
func _setup_ground() -> void:
	print("[47] Choque de barril: leve sin aviso y fuerte con aviso")
	_floor = StaticBody3D.new()
	_floor.name = "Slice8bFloor"
	_floor.collision_layer = 1
	_floor.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	_floor.add_child(shape)
	_tree.root.add_child(_floor)
	_floor.global_position = ZONE + Vector3(0.0, -0.5, 0.0)


func _setup_single() -> void:
	_barrel = _spawn(SINGLE_POS)


func _spawn(position3: Vector3):
	var prop = _script.new()
	prop.name = "Slice8bBarrel"
	prop.configure("barrel")
	_tree.root.add_child(prop)
	prop.global_position = position3
	# Congelados: la onda lanza los barriles sueltos y el azar de la física
	# rompería las distancias que mide la cadena.
	prop.freeze = true
	return prop


## Impacto simulado a 12 km/h (3,33 m/s): por debajo del umbral de 15.
func _hit_light() -> void:
	if _barrel == null or not is_instance_valid(_barrel):
		return
	_barrel.linear_velocity = Vector3.ZERO
	var fake := _impactor(LIGHT_SPEED)
	_barrel._on_body_entered(fake)
	fake.free()


func _check_light() -> void:
	var intact: bool = _barrel != null and is_instance_valid(_barrel)
	_check.call(intact and not bool(_barrel.is_armed()),
		"a 12 km/h el barril sigue intacto y desarmado")


## Impacto simulado a 40 km/h (11,11 m/s): por encima del umbral de 35.
func _hit_hard() -> void:
	if _barrel == null or not is_instance_valid(_barrel):
		_check.call(false, "el barril sobrevive al choque leve para probar el fuerte")
		return
	_barrel.linear_velocity = Vector3.ZERO
	var fake := _impactor(HARD_SPEED)
	_barrel._on_body_entered(fake)
	fake.free()
	_check.call(bool(_barrel.is_armed()) and not bool(_barrel.is_destroyed()),
		"a 40 km/h el barril se arma pero no estalla al instante")


func _check_hard() -> void:
	var gone: bool = _barrel == null or not is_instance_valid(_barrel)
	if not gone:
		gone = bool(_barrel.is_destroyed())
	_check.call(gone, "0,30 s después del aviso el barril ha explotado")


func _impactor(speed: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.linear_velocity = Vector3(speed, 0.0, 0.0)
	body.add_to_group("vehicles")
	return body


## Peatón falso a 32 km/h (9 m/s): por encima de 15 y por debajo de 35.
func _walker(speed: float) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.velocity = Vector3(speed, 0.0, 0.0)
	return body


## Empujón simulado de un peatón a 32 km/h sobre el barril aún intacto.
func _hit_pedestrian() -> void:
	if _barrel == null or not is_instance_valid(_barrel):
		return
	_barrel.linear_velocity = Vector3.ZERO
	var walker := _walker(PEDESTRIAN_SPEED)
	_barrel._on_body_entered(walker)
	walker.free()


## Un empujón a pie no es choque de vehículo: solo empuje, sin daño ni aviso.
func _check_pedestrian() -> void:
	var intact: bool = _barrel != null and is_instance_valid(_barrel)
	var healthy: bool = intact and float(_barrel.health) >= float(_barrel.max_health)
	_check.call(healthy and not bool(_barrel.is_armed()),
		"un empujón a pie (32 km/h) no daña ni arma el barril")


func _setup_chain() -> void:
	print("[48] Cadena de 3 barriles con 0,20 s entre eslabones")
	_chain.clear()
	_times.clear()
	_sites.clear()
	for i in range(3):
		var site: Vector3 = CHAIN_FIRST + Vector3(0.0, 0.0, CHAIN_GAP * i)
		_sites.append(site)
		_chain.append(_spawn(site))
	_recording = true
	if _signals != null and not _signals.is_connected("explosion", _on_explosion):
		_signals.connect("explosion", _on_explosion)


func _detonate_chain() -> void:
	if _chain.size() == 3 and is_instance_valid(_chain[0]):
		_chain[0].detonate()


## Las explosiones del mundo no cuentan: solo los tres barriles de la cadena.
func _on_explosion(position3: Vector3, _radius: float, _damage: float) -> void:
	if not _recording:
		return
	for i in _sites.size():
		if position3.distance_to(_sites[i]) < 0.5:
			_times.append(_clock)
			return


func _check_chain() -> void:
	_recording = false
	if _signals != null and _signals.is_connected("explosion", _on_explosion):
		_signals.disconnect("explosion", _on_explosion)
	_check.call(_times.size() == 3,
		"los 3 barriles en línea estallan en cadena (%d)" % _times.size())
	var min_gap := 0.0
	for i in range(1, _times.size()):
		var gap: float = float(_times[i]) - float(_times[i - 1])
		if i == 1 or gap < min_gap:
			min_gap = gap
	# Margen de 0,03 s: el aviso arranca en el fotograma del armado y con la
	# suite cargada un delta de fotograma descuenta 0,02 s del desfase medido.
	_check.call(_times.size() == 3 and min_gap >= 0.17,
		"los eslabones respetan el desfase de 0,20 s (mínimo %.3f s)" % min_gap)


func _setup_crowd() -> void:
	print("[49] Tope de 6 explosiones activas a la vez")
	_crowd.clear()
	for ix in range(3):
		for iz in range(3):
			var offset := Vector3(CROWD_GAP * (ix - 1), 0.0, CROWD_GAP * (iz - 1))
			_crowd.append(_spawn(CROWD_CENTER + offset))
	_max_active = 0
	_sampling = true


func _detonate_crowd() -> void:
	if _crowd.size() == 9 and is_instance_valid(_crowd[0]):
		_crowd[0].detonate()


func _check_crowd() -> void:
	_sampling = false
	_check.call(_max_active <= 6,
		"nunca hay más de 6 explosiones activas (%d)" % _max_active)
	_check.call(_max_active >= 2,
		"la reacción encadena varias explosiones a la vez (%d)" % _max_active)


func _cleanup() -> void:
	_recording = false
	_sampling = false
	if _signals != null and _signals.is_connected("explosion", _on_explosion):
		_signals.disconnect("explosion", _on_explosion)
	_free_nodes(_chain)
	_free_nodes(_crowd)
	_chain.clear()
	_crowd.clear()
	_times.clear()
	if _barrel != null and is_instance_valid(_barrel):
		_barrel.free()
	_barrel = null
	if _floor != null and is_instance_valid(_floor):
		_floor.free()
	_floor = null


func _free_nodes(nodes: Array) -> void:
	for node in nodes:
		if node != null and is_instance_valid(node):
			node.free()
