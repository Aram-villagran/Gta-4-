extends Node
## Rebanada 14b (Fase 5C, LOD): SpatialGrid frente a fuerza bruta, cubetas de
## AiScheduler y RenderOptimizer sobre un árbol sintético fuera del distrito.

const SpatialGrid := preload("res://scripts/core/spatial_grid.gd")
const AS := preload("res://scripts/core/ai_scheduler.gd")
const RO := preload("res://scripts/world/render_optimizer.gd")

var _tree: SceneTree = null
var _check: Callable = Callable()
var _made: Array = []
var _started := false
var _done := false

func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb

func finished() -> bool:
	return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	_grid()
	_scheduler()
	_render()
	for i in 2:  # queue_free se vacía al final del frame; el primer process_frame llega antes
		await _tree.process_frame
	var alive := _made.filter(is_instance_valid)
	_check.call(alive.is_empty(), "los %d nodos de la rebanada 14b están liberados (vivos: %d)" % [_made.size(), alive.size()])
	_done = true

## [144] SpatialGrid frente a distancia euclídea XZ por fuerza bruta (etiquetas por paridad).
func _grid() -> void:
	print("[144] 5C: SpatialGrid frente a fuerza bruta")
	var grid := SpatialGrid.new()
	var pts := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 14
	for i in 160:
		pts[i + 1] = Vector2(rng.randf_range(-150.0, 150.0), rng.randf_range(-150.0, 150.0))
	for x in [-64.0, -32.0, 0.0, 32.0, 64.0]:  # bordes y esquinas de celda (32 m)
		for z in [-32.0, 0.0, 32.0]:
			pts[pts.size() + 1] = Vector2(x, z)
			pts[pts.size() + 1] = Vector2(x - 0.001, z + 0.001)
	pts[pts.size() + 1] = Vector2(3, 4)  # a 5 m exactos del origen
	for id in pts:
		grid.register(id, Vector3(pts[id].x, float(id % 7), pts[id].y), &"car" if id % 2 == 0 else &"ped")
	var a := _compare(grid, pts)
	for id in pts.keys():
		if id % 3 == 0:
			pts[id] += Vector2(41.0, -27.0)
			grid.update_pos(id, Vector3(pts[id].x, 0.0, pts[id].y))
		elif id % 11 == 5:
			pts.erase(id)
			grid.unregister(id)
	var b := _compare(grid, pts)
	for key in ["query_radius", "count_in_radius", "first_in_radius", "first_in_radius+exclude"]:
		_check.call(a[key] == 0 and b[key] == 0, "%s coincide con la fuerza bruta en %d casos (bordes de celda, tras update_pos/unregister)" % [key, a["cases"] + b["cases"]])

func _compare(grid, pts: Dictionary) -> Dictionary:
	var out := {"query_radius": 0, "count_in_radius": 0, "first_in_radius": 0, "first_in_radius+exclude": 0, "cases": 0}
	for c in [Vector3.ZERO, Vector3(32, 9, 0), Vector3(-32, 0, -32), Vector3(10.5, 0, -20.25), Vector3(63.999, 0, 0.001), Vector3(-100, 0, 80)]:
		var flat := Vector2(c.x, c.z)
		for r in [0.5, 5.0, 29.0, 31.999, 32.0, 33.0, 64.0, 100.0, 250.0]:
			for tag in [&"", &"car"]:
				out["cases"] += 1
				var brute: Array[int] = []
				for id in pts:
					if (tag == &"" or id % 2 == 0) and pts[id].distance_squared_to(flat) <= r * r:
						brute.append(id)
				var got: Array[int] = grid.query_radius(c, r, tag)
				got.sort()
				brute.sort()
				out["query_radius"] += int(got != brute)
				out["count_in_radius"] += int(grid.count_in_radius(c, r, tag) != brute.size())
				var first: int = grid.first_in_radius(c, r, tag)
				out["first_in_radius"] += int(not _is_nearest(first, brute, pts, flat, 0))
				out["first_in_radius+exclude"] += int(not _is_nearest(grid.first_in_radius(c, r, tag, first), brute, pts, flat, first))
	return out

## ¿`id` es uno de los más cercanos de `ids` (sin `skip`)? 0 solo si no queda ninguno.
func _is_nearest(id: int, ids: Array[int], pts: Dictionary, flat: Vector2, skip: int) -> bool:
	var best := INF
	for other in ids:
		if other != skip:
			best = minf(best, pts[other].distance_squared_to(flat))
	if best == INF:
		return id == 0
	return id != skip and ids.has(id) and pts[id].distance_squared_to(flat) == best

## [145] AiScheduler: cubetas deterministas y ticks lejanos repartidos.
func _scheduler() -> void:
	print("[145] 5C: AiScheduler, cubetas deterministas")
	_check.call(AS.BUCKETS == 4 and is_equal_approx(sqrt(AS.NEAR_SQ), 45.0), "AiScheduler reparte en 4 cubetas y corre completo dentro de 45 m")
	var nodes: Array = []
	var real := [0, 0, 0, 0]
	var same := true
	for i in 64:
		nodes.append(Node.new())
	for node in nodes:
		var id: int = node.get_instance_id()
		same = same and AS._bucket_of(id) == AS._bucket_of(id) and AS._bucket_of(id) == (id & 0xFFFF) % 4
		real[AS._bucket_of(id)] += 1
		node.free()
	_check.call(same and real.min() > 0, "mismo nodo, misma cubeta en dos llamadas; 64 nodos vivos usan las 4 (%s)" % str(real))
	var synth := [0, 0, 0, 0]
	for id in range(1, 1025):
		synth[AS._bucket_of(id)] += 1
	_check.call(synth == [256, 256, 256, 256], "1024 ids consecutivos: 256 por cubeta")
	var saved := [AS.ticks_near, AS.ticks_far_run, AS.ticks_far_skipped]
	var frame := Engine.get_physics_frames()
	var threat: bool = AS._global_threat()
	var far_ok := true
	var ran := 0
	for id in 100:
		var got := AS.should_tick_far(id, 10000.0)
		far_ok = far_ok and got == AS.should_tick_far(id, 10000.0) and got == (threat or (frame + id) % AS.BUCKETS == 0)
		ran += int(got)
	var near_ok := AS.should_tick_far(7, 100.0) and AS.should_tick_far(7, 10000.0, true)
	AS.ticks_near = saved[0]
	AS.ticks_far_run = saved[1]
	AS.ticks_far_skipped = saved[2]
	_check.call(far_ok, "lejos corre solo si (frame + id) %% 4 == 0, estable en el frame (%d/100)" % ran)
	_check.call(near_ok, "dentro de 45 m o en alerta corre siempre")

## [146] RenderOptimizer: lotes, cuerpos intactos, sombras e idempotencia.
func _render() -> void:
	print("[146] 5C: RenderOptimizer en un árbol sintético")
	var saved: Dictionary = RO.stats()
	var root: Node3D = _track(Node3D.new())
	var box := BoxMesh.new()
	box.size = Vector3(4.0, 4.0, 4.0)
	var mat := StandardMaterial3D.new()
	var body: StaticBody3D = _track(StaticBody3D.new())
	body.transform = Transform3D(Basis(Vector3.UP, 0.3), Vector3(20.0, 0.0, 30.0))
	root.add_child(body)
	var shape: CollisionShape3D = _track(CollisionShape3D.new())
	shape.shape = BoxShape3D.new()
	shape.position = Vector3(0.0, 2.0, 0.0)
	body.add_child(shape)
	var keep := [body.transform, shape.shape, shape.transform]
	var batched := [_mesh(root, box, mat, Vector3(4, 2, 4)), _mesh(root, box, mat, Vector3(12, 2, 4)), _mesh(body, box, mat, Vector3(0, 2, 0)), _mesh(root, box, mat, Vector3(28, 2, 4))]
	var props := [_mesh(root, SphereMesh.new(), null, Vector3(30, 0.5, 30)), _mesh(root, CylinderMesh.new(), null, Vector3(34, 1, 30))]
	var res := RO.optimize_world(root)
	_check.call(res["batches_created"] == 1 and res["meshes_removed"] == 4, "optimize_world crea 1 lote con las 4 mallas que comparten malla y material (%s)" % str(res))
	_check.call(_counts(root) == [4], "un MultiMeshInstance3D con instance_count 4 (%s)" % str(_counts(root)))
	var gone := true
	for m in batched:
		gone = gone and m.get_parent() == null and m.is_queued_for_deletion()
	_check.call(gone and _meshes(root) == 2, "las MeshInstance3D consolidadas salen del árbol; quedan los 2 props")
	_check.call(body.get_parent() == root and body.transform == keep[0] and shape.get_parent() == body and shape.shape == keep[1] and shape.transform == keep[2], "StaticBody3D y CollisionShape3D conservan forma y transform")
	var off := true
	for m in props:
		off = off and m.get_parent() == root and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_check.call(off and res["shadows_disabled"] >= 2, "los props < 3 m quedan con cast_shadow OFF")
	var again := RO.optimize_world(root)
	_check.call(again["batches_created"] == 0 and again["meshes_removed"] == 0 and _counts(root) == [4] and _meshes(root) == 2, "una segunda llamada es idempotente (%s)" % str(again))
	RO._totals = saved
	root.free()

func _counts(root: Node) -> Array:
	return root.find_children("*", "MultiMeshInstance3D", true, false).map(func(n: Node) -> int: return n.multimesh.instance_count)

func _meshes(root: Node) -> int:
	return root.find_children("*", "MeshInstance3D", true, false).size()

func _mesh(parent: Node, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi: MeshInstance3D = _track(MeshInstance3D.new())
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _track(node: Node) -> Node:
	_made.append(node)
	return node
