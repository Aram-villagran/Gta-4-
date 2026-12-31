extends MultiMeshInstance3D
## Reserva fija de marcas iguales que se desvanecen (derrapes, trazadoras): un solo
## MultiMesh y una sola llamada de dibujo, sin crear nodos por disparo.

const HIDDEN := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var _left := PackedFloat32Array()
var _next := 0
var _life := 1.0


## `mesh` debe traer material con `vertex_color_use_as_albedo` para poder apagarse.
func setup(mesh: Mesh, copies: int, life: float) -> void:
	_life = life
	_left.resize(copies)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = copies
	for index in copies:
		multimesh.set_instance_transform(index, HIDDEN)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	set_process(false)


## Pone la marca siguiente. Con la reserva llena se recicla la más vieja.
func stamp(world: Transform3D) -> void:
	multimesh.set_instance_transform(_next, world)
	multimesh.set_instance_color(_next, Color.WHITE)
	_left[_next] = _life
	_next = (_next + 1) % _left.size()
	visible = true
	set_process(true)


func live_count() -> int:
	var live := 0
	for left in _left:
		live += int(left > 0.0)
	return live


func _process(delta: float) -> void:
	var any := false
	for index in _left.size():
		if _left[index] <= 0.0:
			continue
		_left[index] -= delta
		if _left[index] <= 0.0:
			multimesh.set_instance_transform(index, HIDDEN)
			continue
		any = true
		if _left[index] < _life * 0.5:
			multimesh.set_instance_color(index, Color(1.0, 1.0, 1.0, _left[index] / (_life * 0.5)))
	if not any:
		visible = false
		set_process(false)
