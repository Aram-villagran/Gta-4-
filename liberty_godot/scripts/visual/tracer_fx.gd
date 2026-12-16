extends RefCounted
## Trazadoras balísticas: una línea fina emisiva de 40 ms entre el arma y el
## punto de impacto. Se dibuja con una malla simple, sin partículas, y se
## autolimita para que un tiroteo no llene la escena de nodos.

const LIFE := 0.04
const MAX_TRACERS := 64
const THICKNESS := 0.018

static var headless_test_mode: bool = false
static var _material: StandardMaterial3D = null
static var _active: Array = []


## Traza desde `from` hasta `to`. En headless solo corre en modo de prueba.
static func spawn(tree: SceneTree, from: Vector3, to: Vector3) -> void:
	if tree == null or (DisplayServer.get_name() == "headless" and not headless_test_mode):
		return
	var length := from.distance_to(to)
	if length < 0.05:
		return
	_trim()
	var line := MeshInstance3D.new()
	line.name = "Tracer"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(THICKNESS, THICKNESS, length)
	mesh.material = _shared_material()
	line.mesh = mesh
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.root.add_child(line)
	line.global_position = from.lerp(to, 0.5)
	line.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var timer := Timer.new()
	timer.wait_time = LIFE
	timer.one_shot = true
	timer.timeout.connect(line.queue_free)
	line.tree_exiting.connect(_on_tracer_exiting.bind(line))
	line.add_child(timer)
	timer.start()
	_active.append(line)


static func _on_tracer_exiting(line: MeshInstance3D) -> void:
	_active.erase(line)


## Mantiene vivo el material compartido entre trazadoras.
static func _shared_material() -> StandardMaterial3D:
	if _material != null:
		return _material
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = Color(1.0, 0.86, 0.45, 0.85)
	_material.emission_enabled = true
	_material.emission = Color(1.0, 0.75, 0.3)
	_material.emission_energy_multiplier = 2.5
	return _material


## Tope de trazadoras simultáneas: libera las más antiguas.
static func _trim() -> void:
	var write_idx := 0
	for node in _active:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			_active[write_idx] = node
			write_idx += 1
	_active.resize(write_idx)
	while _active.size() >= MAX_TRACERS:
		var oldest = _active.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
