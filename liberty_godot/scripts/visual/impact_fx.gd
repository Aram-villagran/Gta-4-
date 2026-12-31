extends RefCounted
## Efectos de impacto compartidos: chispas de bala y metal, polvo, vapor, marcas de
## derrape y restos. Todo sale de reservas fijas: ningún impacto crea nodos.

const FxPool := preload("res://scripts/visual/fx_pool.gd")
const LooseBody := preload("res://scripts/visual/loose_body.gd")

const DEBRIS_COPIES := 8
const DEBRIS_TIME := 12.0

static var _tracer_material: StandardMaterial3D
static var _debris: Array = []
static var _debris_turn := 0
static var _ground_ray: PhysicsRayQueryParameters3D = null


## Restos de choque listos antes del primer golpe.
static func warm_up() -> void:
	_debris.resize(DEBRIS_COPIES)
	for turn in DEBRIS_COPIES:
		LooseBody.take(_debris, turn, _build_debris)


## Impacto de bala: chispas amarillas + polvo gris en pared o asfalto.
static func bullet_impact(at: Vector3, normal: Vector3) -> void:
	FxPool.play(FxPool.BULLET, at, normal)
	FxPool.play(FxPool.DUST, at, normal)


## Chispas de choque metal-metal.
static func sparks(at: Vector3, normal: Vector3) -> void:
	FxPool.play(FxPool.SPARKS, at, normal)


## Esquirlas de una luna que revienta.
static func glass(at: Vector3, normal: Vector3) -> void:
	FxPool.play(FxPool.GLASS, at, normal)


## Vapor breve al reventar una llanta.
## shortcut: `_parent` ya no se usa, quitarlo cuando harbor_vehicle_water.gd deje de pasarlo.
static func steam(at: Vector3) -> void:
	FxPool.play(FxPool.STEAM, at)


## Marca de derrape plana sobre el suelo, con desvanecido.
static func skid_mark(world: World3D, at: Vector3, yaw: float) -> void:
	if FxPool.is_muted():
		return
	if _ground_ray == null:
		_ground_ray = PhysicsRayQueryParameters3D.new()
		_ground_ray.collision_mask = 1
	_ground_ray.from = at + Vector3.UP * 2.0
	_ground_ray.to = at - Vector3.UP * 3.0
	var hit := world.direct_space_state.intersect_ray(_ground_ray)
	if hit.is_empty():
		return
	FxPool.shared().skids.stamp(Transform3D(Basis.from_euler(Vector3(-PI * 0.5, yaw, 0.0)),
		(hit.position as Vector3) + Vector3.UP * 0.015))


## Pieza desprendida del vehículo con física temporal.
static func debris(world: Transform3D, size: Vector3, material: Material,
		base_velocity: Vector3) -> RigidBody3D:
	if _debris.is_empty():
		warm_up()
	var body := LooseBody.take(_debris, _debris_turn, _build_debris)
	_debris_turn = (_debris_turn + 1) % DEBRIS_COPIES
	var skin: MeshInstance3D = body.get_child(0)
	skin.scale = size
	skin.material_override = material
	((body.get_child(1) as CollisionShape3D).shape as BoxShape3D).size = size
	body.launch(world, DEBRIS_TIME, base_velocity + world.basis * Vector3(
		randf_range(-2.0, 2.0), randf_range(2.0, 4.0), randf_range(2.0, 5.0)),
		Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)))
	return body


static func _build_debris() -> RigidBody3D:
	var body := LooseBody.new()
	body.mass = 14.0
	body.linear_damp = 0.2
	body.angular_damp = 0.3
	var skin := MeshInstance3D.new()
	skin.mesh = BoxMesh.new()
	body.add_child(skin)
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	body.add_child(collision)
	return body


## Trazo breve de un disparo, con material compartido.
static func tracer(root: Node, from: Vector3, to: Vector3) -> void:
	var line := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	line.mesh = mesh
	if _tracer_material == null:
		_tracer_material = StandardMaterial3D.new()
		_tracer_material.albedo_color = Color(1.0, 0.9, 0.3, 1.0)
		_tracer_material.emission_enabled = true
		_tracer_material.emission = Color(1.0, 0.8, 0.2, 1.0)
		_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.material_override = _tracer_material
	root.add_child(line)
	# Tween del trazo, no del oficial: si lo liberan antes, el trazo se borra igual.
	var tween := line.create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(line.queue_free)
