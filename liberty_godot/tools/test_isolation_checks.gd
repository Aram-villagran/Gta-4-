extends SceneTree
## Comprobaciones unitarias de TestIsolation (Issue #41): exclusión de nodos
## propios, congelado de lo que aparece durante la espera, idempotencia,
## nodos liberados en caliente, restauración exacta y release_all(). Uso:
##   godot --headless --path liberty_godot --script res://tools/test_isolation_checks.gd

const Isolation := preload("res://tools/test_isolation.gd")
const BG_LAYER := 5

var _checks: int = 0
var _fails: int = 0


func _initialize() -> void:
	print("== LIBERTY · TestIsolation ==")
	await process_frame  # hasta el primer frame root no está en el árbol y los grupos salen vacíos
	_check_exclusion()
	_check_late_spawns()
	_check_restore()
	_check_release_all()
	print("RESULTADO TEST_ISOLATION: %d comprobaciones, %d fallos." % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("  OK %s" % label)
	else:
		_fails += 1
		print("  FALLO %s" % label)


func _body(group: StringName, parent: Node) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.add_to_group(group)
	parent.add_child(body)
	return body


func _check_exclusion() -> void:
	var own := _body(&"vehicles", root)
	var bone := _body(&"pedestrians", own)
	var bg := _body(&"vehicles", root)
	var iso: RefCounted = Isolation.new(self)
	iso.exclude(own)
	iso.freeze()
	_check(own.process_mode == Node.PROCESS_MODE_INHERIT and own.collision_layer == 1,
		"no congela el nodo excluido")
	_check(bone.process_mode == Node.PROCESS_MODE_INHERIT, "ni a sus hijos (huesos del ragdoll)")
	_check(bg.process_mode == Node.PROCESS_MODE_DISABLED and bg.collision_layer == 0,
		"congela el tráfico de fondo y le quita la capa")
	iso.release()
	own.free()
	bg.free()


func _check_late_spawns() -> void:
	var bg := _body(&"vehicles", root)
	var iso: RefCounted = Isolation.new(self)
	iso.freeze()
	_check(iso.frozen_count() == 1, "freeze() congela lo que hay al empezar")
	var late := _body(&"pedestrians", root)
	iso.freeze()
	_check(late.process_mode == Node.PROCESS_MODE_DISABLED and iso.frozen_count() == 2,
		"freeze() en la espera congela lo que la ciudad generó después")
	iso.freeze()
	_check(iso.frozen_count() == 2, "freeze() es idempotente")
	late.free()
	_check(iso.frozen_count() == 1, "un nodo liberado en caliente deja de contar")
	iso.release()
	_check(iso.frozen_count() == 0, "release() no falla con nodos ya liberados")
	bg.free()


func _check_restore() -> void:
	var bg := _body(&"vehicles", root)
	bg.collision_layer = BG_LAYER
	bg.process_mode = Node.PROCESS_MODE_ALWAYS
	var off := _body(&"pedestrians", root)
	off.process_mode = Node.PROCESS_MODE_DISABLED
	var iso: RefCounted = Isolation.new(self)
	iso.freeze()
	_check(iso.frozen_count() == 1 and off.collision_layer == 1,
		"no toca los nodos que ya estaban DISABLED")
	iso.release()
	_check(bg.process_mode == Node.PROCESS_MODE_ALWAYS, "restaura el process_mode original (ALWAYS)")
	_check(bg.collision_layer == BG_LAYER, "restaura la capa de colisión original (5)")
	_check(off.process_mode == Node.PROCESS_MODE_DISABLED, "el nodo ya DISABLED sigue igual")
	bg.free()
	off.free()


func _check_release_all() -> void:
	var bg := _body(&"vehicles", root)
	var iso: RefCounted = Isolation.new(self)
	iso.freeze()
	_check(Isolation.release_all() == 1, "release_all() devuelve los nodos que seguían congelados")
	_check(bg.process_mode == Node.PROCESS_MODE_INHERIT and bg.collision_layer == 1,
		"release_all() los restaura")
	_check(Isolation.release_all() == 0 and iso.frozen_count() == 0,
		"una segunda llamada no encuentra nada pendiente")
	bg.free()
