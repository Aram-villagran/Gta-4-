extends RefCounted
## Marcas de tiempo de corridor_gate y desglose por cuadro. Un cuadro va de un process_frame al
## siguiente: proceso y dibujo del anterior, espera del límite de FPS y física del actual.

const PARTS: PackedStringArray = ["total", "fís.scripts", "motor", "proceso", "dibujo CPU", "resto"]
const HITCH := 16.6


## Primer y último nodo de cada fase: entre ambos queda el tiempo de los scripts.
class Marca extends Node:
	var registro: RefCounted = null
	var fin := false

	func _process(_delta: float) -> void:
		registro.proceso(fin)

	func _physics_process(_delta: float) -> void:
		registro.fisica(fin)


## Sumas desde start(), en ms, para la línea TRAMO.
var suma_proceso := 0.0
var suma_fisica := 0.0
var suma_motor := 0.0
var pasos := 0

var _parts: Array[PackedFloat32Array] = []
var _steps := PackedInt32Array()
var _z := PackedFloat32Array()
var _when := PackedFloat32Array()
var _gpu := PackedFloat32Array()
var _count := 0
var _on := false
var _skip := false
var _car: Node3D = null
var _view := RID()
var _start := 0
var _last := 0
var _phys_start := 0
var _phys_end := 0
var _proc_start := 0
var _draw_start := 0
var _fis := 0
var _motor := 0
var _proc := 0
var _draw := 0
var _frame_steps := 0


func mount(tree: SceneTree) -> void:
	for fin: bool in [false, true]:
		var mark := Marca.new()
		mark.registro = self
		mark.fin = fin
		mark.process_priority = 100000 if fin else -100000
		mark.process_physics_priority = mark.process_priority
		tree.root.add_child(mark)
	tree.process_frame.connect(_boundary)
	RenderingServer.frame_pre_draw.connect(func() -> void: _draw_start = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _draw += Time.get_ticks_usec() - _draw_start)


func fisica(fin: bool) -> void:
	var now := Time.get_ticks_usec()
	if fin:
		_fis += now - _phys_start
		_phys_end = now
		return
	# Segundo paso del mismo cuadro: lo que hubo entre ambos es del motor.
	if _phys_end > 0: _motor += now - _phys_end
	_phys_start = now
	_frame_steps += 1
	pasos += 1


func proceso(fin: bool) -> void:
	var now := Time.get_ticks_usec()
	if fin: _proc += now - _proc_start
	else: _proc_start = now


## Reserva todo antes de medir: durante la medición no se imprime ni se ordena.
func start(car: Node3D, view: RID, seconds: float) -> void:
	var room := int(seconds * 250.0) + 100
	_parts.resize(PARTS.size())
	for i in PARTS.size():
		_parts[i].resize(room)
	for array: Variant in [_steps, _z, _when, _gpu]:
		array.resize(0)
	_steps.resize(room)
	_z.resize(room)
	_when.resize(room)
	_gpu.resize(room)
	_car = car
	_view = view
	_count = 0
	suma_proceso = 0.0
	suma_fisica = 0.0
	suma_motor = 0.0
	pasos = 0
	_start = Time.get_ticks_usec()
	_skip = true
	_on = true


func stop() -> void:
	_on = false


func _boundary() -> void:
	var now := Time.get_ticks_usec()
	if _phys_end > 0: _motor += now - _phys_end
	suma_fisica += _fis / 1000.0
	suma_motor += _motor / 1000.0
	suma_proceso += _proc / 1000.0
	if _on and not _skip and _count < _steps.size(): _store(now)
	_skip = false
	_fis = 0
	_motor = 0
	_proc = 0
	_draw = 0
	_frame_steps = 0
	_phys_end = 0
	_last = now


func _store(now: int) -> void:
	var i := _count
	var total := (now - _last) / 1000.0
	_parts[0][i] = total
	_parts[1][i] = _fis / 1000.0
	_parts[2][i] = _motor / 1000.0
	_parts[3][i] = _proc / 1000.0
	_parts[4][i] = _draw / 1000.0
	_parts[5][i] = total - (_fis + _motor + _proc + _draw) / 1000.0
	_steps[i] = _frame_steps
	_z[i] = _car.global_position.z
	_when[i] = (now - _start) / 1e6
	_gpu[i] = RenderingServer.viewport_get_measured_render_time_gpu(_view)
	_count += 1


func report() -> void:
	if _count < 100: return
	var order: Array = range(_count)
	order.sort_custom(func(a: int, b: int) -> bool: return _parts[0][a] < _parts[0][b])
	var slow := order.slice(_count - ceili(_count * 0.01))
	var groups := {
		"p50": order.slice(int(_count * 0.45), int(_count * 0.55)),
		"1%<=16.6": slow.filter(func(i: int) -> bool: return _parts[0][i] <= HITCH),
		">16.6": order.filter(func(i: int) -> bool: return _parts[0][i] > HITCH),
	}
	_report_parts(groups)
	_report_worst(order)


func _report_parts(groups: Dictionary) -> void:
	var base: Array = groups["p50"]
	for part in PARTS.size():
		var line := "  DESGLOSE %-12s" % PARTS[part]
		for title: String in groups:
			var mean := _mean(part, groups[title])
			line += " | %s %.2f (%+.2f)" % [title, mean, mean - _mean(part, base)]
		print(line)
	for title: String in groups:
		var split := [0, 0, 0]
		for i: int in groups[title]:
			split[mini(_steps[i], 2)] += 1
		print("  PASOS %-9s n=%d | 0: %d | 1: %d | 2+: %d" % [title, groups[title].size(), split[0], split[1], split[2]])


func _mean(part: int, frames: Array) -> float:
	var total := 0.0
	for i: int in frames:
		total += _parts[part][i]
	return total / maxi(frames.size(), 1)


## La GPU llega con retraso: se listan la del cuadro y las de los 3 siguientes, aparte.
func _report_worst(order: Array) -> void:
	for rank in mini(10, _count):
		var i: int = order[_count - 1 - rank]
		var gpu: PackedStringArray = []
		for j in range(i, mini(i + 4, _count)):
			gpu.append("%.1f" % _gpu[j])
		print("  PEOR t%.2f z%.0f pasos %d | total %.2f fís %.2f motor %.2f proc %.2f dibujo %.2f resto %.2f | gpu %s" % [
			_when[i], _z[i], _steps[i], _parts[0][i], _parts[1][i], _parts[2][i], _parts[3][i],
			_parts[4][i], _parts[5][i], "/".join(gpu)])
	var negative := 0
	var covered := 0.0
	for i in _count:
		negative += int(_parts[5][i] < -0.01)
		covered += _parts[0][i]
	print("  COMPROBACIÓN %d cuadros, %d con resto negativo, suman %.2f s, último a %.2f s" % [
		_count, negative, covered / 1000.0, _when[_count - 1]])
