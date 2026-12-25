extends RefCounted
## [41v] Variedad paramétrica de peatones (NpcAppearance): determinismo por semilla,
## rangos de altura y complexión, materiales compartidos sin fugas, pies en el
## suelo y muerte limpia en ragdoll para las variantes extremas.
const PED_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const CityConfig := preload("res://scripts/world/city_config.gd")
const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const SCAN := 3000
const SHARED_SEEDS := [11, 23, 57, 99]
## Los peatones de prueba esperan en la acera: 1,5 m dentro del borde de la
## manzana y 2,2 m entre ellos, fuera de la calzada por la que circula el tráfico.
const SIDEWALK_INSET := 1.0
const SIDEWALK_SPACING := 2.2
var _traffic := TrafficFreeze.new()
var _tree: SceneTree = null
var _player = null
var _check: Callable = Callable()
var _extremes: Array[int] = []
var _peds: Array = []
var _before := {}
var _ragdolls: Array = []
var _created := 0
var _ground_waited := 0.0
var _rest_waited := 0.0
func setup(tree: SceneTree, player, _weapons, check_cb: Callable) -> void:
	_tree = tree
	_player = player
	_check = check_cb
func steps() -> Array:
	return [[roll_step, 0.0], [spawn_step, 0.7], [ground_check, 0.0], [die_step, 2.0], [motion_check, 2.4], [rest_check, 0.0], [bleed_check, 0.0], [cleanup, 0.0]]
func roll_step() -> void:
	print("[41v] Variedad de NPCs: semilla, rangos, pools, suelo y ragdoll")
	var same := true
	var heights := {}
	var females := 0
	var h_lo := 9.0
	var h_hi := 0.0
	var b_lo := 9.0
	var b_hi := 0.0
	var pick := [0, 0, 0, 0]  # más alto, más bajo, más ancho, más delgado
	for s in SCAN:
		var t: Dictionary = NpcAppearance.roll(s)
		same = same and t == NpcAppearance.roll(s)
		heights[snappedf(t["height"], 0.001)] = true
		females += 1 if t["female"] else 0
		if t["height"] > h_hi:
			h_hi = t["height"]
			pick[0] = s
		if t["height"] < h_lo:
			h_lo = t["height"]
			pick[1] = s
		if t["build"] > b_hi:
			b_hi = t["build"]
			pick[2] = s
		if t["build"] < b_lo:
			b_lo = t["build"]
			pick[3] = s
	_extremes.assign(pick)
	_check.call(same, "la misma semilla da siempre el mismo NPC (%d semillas)" % SCAN)
	_check.call(heights.size() > 100, "semillas distintas dan alturas distintas (%d valores)" % heights.size())
	_check.call(h_lo >= NpcAppearance.HEIGHT_MIN and h_hi <= NpcAppearance.HEIGHT_MAX
		and h_lo < 0.96 and h_hi > 1.04, "altura en [0.93, 1.07] y llega cerca de los extremos (%.3f–%.3f)" % [h_lo, h_hi])
	_check.call(b_lo >= NpcAppearance.BUILD_MIN and b_hi <= NpcAppearance.BUILD_MAX
		and b_lo < 0.92 and b_hi > 1.1, "complexión en [0.88, 1.14] y llega cerca de los extremos (%.3f–%.3f)" % [b_lo, b_hi])
	_check.call(females > SCAN * 0.35 and females < SCAN * 0.45, "siluetas masculina y femenina repartidas (%.0f %% femeninas)" % (100.0 * females / SCAN))
func spawn_step() -> void:
	_traffic.freeze(_tree)  # un coche derribaba NPCs o pisaba ragdolls durante la medición
	if _player == null:
		_check.call(false, "hay jugador para situar a los NPCs de prueba")
		return
	var parent: Node = _player.get_parent()
	_tree.root.get_node("GlobalSignals").shots_fired_recently = false  # disparos previos harían huir a los NPCs
	for child in parent.get_children():
		_before[child.get_instance_id()] = true
	var seeds: Array = _extremes + SHARED_SEEDS
	var spots := _sidewalk_line(seeds.size() + SHARED_SEEDS.size())
	for i in seeds.size():
		_peds.append(_spawn(parent, seeds[i], spots[i]))
	# Repetir semillas ya vistas no puede crear materiales nuevos.
	_created = NpcAppearance.created
	for i in SHARED_SEEDS.size():
		_peds.append(_spawn(parent, SHARED_SEEDS[i], spots[seeds.size() + i]))
	_check.call(NpcAppearance.created == _created,
		"repetir semillas reutiliza los materiales del pool (+%d creados)" % (NpcAppearance.created - _created))
func ground_check() -> Variant:
	_traffic.freeze(_tree)
	if _peds.is_empty(): return null
	var feet_ok := true
	var floor_ok := true
	var pooled := true
	var shape_ok := true
	var worst := 0.0
	var shape: Shape3D = _peds[0].get_node("CollisionShape3D").shape
	for ped in _peds:
		var model := ped.get_node("Visual/Model") as Node3D
		var foot := _lowest(model)
		var gap := absf(foot - (ped.global_position.y - 0.9))
		worst = maxf(worst, gap)
		feet_ok = feet_ok and gap < 0.06
		var ground := _floor_y(ped.global_position)
		floor_ok = floor_ok and ped.is_on_floor() and absf(foot - ground) < 0.12
		pooled = pooled and NpcAppearance.is_pooled(ped.get_node("Visual").get_body_material())
		shape_ok = shape_ok and ped.get_node("CollisionShape3D").shape == shape
	if (not feet_ok or not floor_ok) and _ground_waited < 1.0:  # 0,25 s no bastaba si uno aterrizaba tarde
		_ground_waited += 0.1
		return &"retry"
	_check.call(feet_ok, "los pies de todas las variantes apoyan en la base de la cápsula (peor %.3f m)" % worst)
	_check.call(floor_ok, "y los NPCs extremos y normales están de pie sobre el suelo")
	_check.call(pooled, "el cuerpo de cada NPC usa un material del pool compartido")
	_check.call(shape_ok, "la cápsula de colisión sigue siendo el recurso compartido de la escena")
	var n := _extremes.size() + SHARED_SEEDS.size()
	var shared := true
	for i in SHARED_SEEDS.size():
		shared = shared and _materials(_peds[_extremes.size() + i]) == _materials(_peds[n + i])
	_check.call(shared, "NPCs con la misma semilla comparten las mismas instancias de material")
	_check.call(NpcAppearance.pool_size() <= 2 * NpcAppearance.SKIN.size() * NpcAppearance.CLOTH.size()
		+ 2 * NpcAppearance.HAIR.size(), "el pool está acotado por las combinaciones posibles (%d)" % NpcAppearance.pool_size())
	_body_check()
	return null
func _body_check() -> void:
	var tall: Node3D = _peds[0]
	var broad: Node3D = _peds[2]
	var body: Vector2 = tall.get_meta(&"npc_body")
	var model := tall.get_node("Visual/Model") as Node3D
	_check.call(absf(model.scale.y / model.scale.x - body.x / body.y) < 0.001
		and (broad.get_node("Visual/Model") as Node3D).scale.x > (_peds[3].get_node("Visual/Model") as Node3D).scale.x,
		"la altura escala el modelo en Y y la complexión en X/Z")
func die_step() -> void:
	_traffic.freeze(_tree)
	for i in range(_extremes.size(), _peds.size()):  # los vivos caminando junto a los ragdolls los harían temblar
		_peds[i].set_physics_process(false)
	for i in _extremes.size():
		var ped = _peds[i]
		var known := {}
		for child in ped.get_parent().get_children():
			known[child.get_instance_id()] = true
		var c: Vector2i = CityConfig.chunk_at(ped.global_position)
		var inward: Vector3 = (CityConfig.block_center(c.x, c.y) - ped.global_position) * Vector3(1.0, 0.0, 1.0)
		ped.die(Vector3(-inward.z, 0.0, inward.x).normalized() * 0.15, false)
		for child in ped.get_parent().get_children():
			if not known.has(child.get_instance_id()) and child.has_node("RagdollRest"):
				_ragdolls.append([ped, child])
	_check.call(_ragdolls.size() == _extremes.size(), "cada variante extrema deja su ragdoll al morir")
	var dressed := true
	var scaled := true
	for pair in _ragdolls:
		var ped: Node3D = pair[0]
		var ragdoll: Node3D = pair[1]
		dressed = dressed and _materials(ped) == _materials(ragdoll)
		var ratio: float = (ragdoll.get_node("Model") as Node3D).scale.y \
			/ (ped.get_node("Visual/Model") as Node3D).scale.y
		scaled = scaled and absf(ratio - 1.0) < 0.02
	_check.call(dressed, "el ragdoll conserva silueta y materiales del pool del peatón")
	_check.call(scaled, "y su misma altura (escala uniforme, física estable)")
func motion_check() -> void:
	_traffic.freeze(_tree)
	var finite := true
	var above := true
	var fast := 0.0
	for pair in _ragdolls:
		var ragdoll: Node3D = pair[1]
		for bone in ragdoll.get_node("RagdollRest").bones:
			var p: Vector3 = bone.global_position
			finite = finite and p.is_finite()
			above = above and p.y > _floor_y(p) - 0.1  # su propio suelo: la calzada queda 18 cm bajo la acera
			fast = maxf(fast, bone.linear_velocity.length())
	_check.call(finite, "ningún hueso de los ragdolls extremos acaba en NaN")
	_check.call(above, "ni atraviesa el suelo")
	_check.call(fast < 1.7, "ni vibra: a los 2 s ningún hueso pasa de 1,7 m/s (máx. %.2f)" % fast)
func rest_check() -> Variant:
	var calm := true
	var age := 0.0
	for pair in _ragdolls:
		var rest = pair[1].get_node("RagdollRest")
		if not rest.settled:
			return &"retry"  # MAX_AGE congela al rezagado, así que la espera acaba
		calm = calm and rest._age < rest.MAX_AGE
		age = maxf(age, rest._age)
	_check.call(calm, "todos se asientan solos antes del tope de seguridad (sin temblor, %.1f s)" % age)
	return null
## La cabeza que gira sin fin contra el suelo se frena. El hueso que aún vuela, no.
func bleed_check() -> void:
	var rest = load("res://scripts/pedestrian/ragdoll_rest.gd").new()
	var resting := PhysicalBone3D.new()
	var flying := PhysicalBone3D.new()
	for bone: PhysicalBone3D in [resting, flying]:
		bone.angular_damp = 1.5
		rest.bones.append(bone)
	resting.angular_velocity = Vector3(0.0, 6.0, 0.0)
	flying.linear_velocity = Vector3(4.0, 0.0, 0.0)
	rest._age = rest.MAX_AGE * 0.5
	rest._physics_process(0.0)
	_check.call(resting.angular_damp > 3.0 and is_equal_approx(flying.angular_damp, 1.5),
		"el ragdoll apoyado disipa el giro residual y el que vuela conserva el suyo (%.1f, %.1f)" % [resting.angular_damp, flying.angular_damp])
	for node: Node in [rest, resting, flying]:
		node.free()
func cleanup() -> void:
	_traffic.thaw()
	if _player == null:
		return
	for child in _player.get_parent().get_children():
		if not _before.has(child.get_instance_id()):
			child.queue_free()
	_peds.clear()
	_ragdolls.clear()
	_before.clear()
	for name in ["WitnessSystem", "PoliceEscalation", "EmergencyServices"]:
		var node := _tree.root.find_child(name, true, false)
		if node != null and node.has_method("cancel"): node.cancel()
		if node != null and node.has_method("clear_all"): node.clear_all()
	var wanted := _tree.root.get_node_or_null("WantedManager")
	if wanted != null:
		wanted.clear_wanted()
func _spawn(parent: Node, seed_id: int, spot: Vector3) -> Node3D:
	var ped := (load(PED_SCENE) as PackedScene).instantiate() as Node3D
	ped.set_meta(&"npc_seed", seed_id)
	ped.position = spot
	parent.add_child(ped)
	return ped
## Fila determinista sobre la acera sur (z_local = +16.0, franja libre de 4 m
## entre z = +14.0 del edificio y z = +18.0 del bordillo) de la manzana del
## nÃºcleo mÃ¡s prÃ³xima al jugador, siempre dentro de NEAR_SQ (45 m).
func _sidewalk_line(count: int) -> Array[Vector3]:
	var p: Vector3 = _player.global_position
	var raw: Vector2i = CityConfig.chunk_at(p)
	var col := clampi(raw.x, CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX)
	var row := clampi(raw.y, CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX)
	var center: Vector3 = CityConfig.block_center(col, row)
	var z_line: float = center.z + CityConfig.BLOCK_SIZE * 0.5 - 2.0
	var span := 2.0 * float(count - 1)
	var x0: float = center.x - span * 0.5
	var out: Array[Vector3] = []
	for i in count:
		var spot := Vector3(x0 + 2.0 * float(i), 0.0, z_line)
		spot.y = _floor_y(spot) + 0.905
		out.append(spot)
	return out
## Los materiales override de todas las mallas del modelo, en orden.
func _materials(owner: Node) -> Array:
	var model := owner.get_node_or_null("Model") if owner.has_node("Model") else owner.get_node("Visual/Model")
	var out := []
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		for i in (mesh as MeshInstance3D).get_surface_override_material_count():
			out.append(mesh.get_surface_override_material(i))
	return out
func _lowest(model: Node3D) -> float:
	var low := INF
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		low = minf(low, ((mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb()).position.y)
	return low
func _floor_y(at: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	var probe := Vector3(at.x, CityConfig.ROAD_Y + CityConfig.SIDEWALK_HEIGHT, at.z)
	var query := PhysicsRayQueryParameters3D.create(probe + Vector3.UP * 2.0, probe + Vector3.DOWN * 2.0, 1)
	var hit := space.intersect_ray(query)
	return hit["position"].y if not hit.is_empty() else probe.y
