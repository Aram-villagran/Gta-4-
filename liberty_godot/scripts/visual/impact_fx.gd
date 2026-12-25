extends RefCounted
## Efectos de impacto compartidos: chispas de bala y metal, polvo y marcas
## de derrape en el asfalto. Todo procedural, sin texturas externas.

const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

const MAX_SKID_MARKS := 70
const SKID_FADE_TIME := 9.0

static var headless_test_mode: bool = false
static var _marks: Array = []


## Impacto de bala: chispas amarillas + polvo gris en pared o asfalto.
static func bullet_impact(parent: Node, position3: Vector3, normal: Vector3) -> void:
	_emit(parent, position3, normal, Color(1.0, 0.9, 0.35), 10, 4.5, 0.08, 0.16, 0.3)
	_emit(parent, position3, normal, Color(0.55, 0.53, 0.5), 8, 1.4, 0.18, 0.3, 0.45)


## Chispas de choque metal-metal.
static func sparks(parent: Node, position3: Vector3, normal: Vector3) -> void:
	_emit(parent, position3, normal, Color(1.0, 0.72, 0.22), 16, 6.0, 0.06, 0.12, 0.25)


## Esquirlas de una luna que revienta.
static func glass(parent: Node, position3: Vector3, normal: Vector3) -> void:
	_emit(parent, position3, normal, Color(0.72, 0.88, 0.95), 24, 4.0, 0.05, 0.1, 0.5)


## Marca de derrape plana sobre el suelo, con desvanecido.
static func skid_mark(tree: SceneTree, position3: Vector3, yaw: float) -> void:
	if tree == null or (DisplayServer.get_name() == "headless" and not headless_test_mode):
		return
	var space = tree.root.world_3d.direct_space_state
	var from := position3 + Vector3.UP * 2.0
	var to := position3 - Vector3.UP * 3.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return

	_trim_marks()
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.02, 0.02, 0.025, 0.55)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.52)
	quad.material = material
	var mark := MeshInstance3D.new()
	mark.mesh = quad
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.root.add_child(mark)
	mark.global_position = (hit.position as Vector3) + Vector3.UP * 0.015
	mark.rotation = Vector3(-PI * 0.5, yaw, 0.0)
	_marks.append(mark)

	var tween := mark.create_tween()
	tween.tween_interval(SKID_FADE_TIME * 0.5)
	tween.tween_property(material, "albedo_color", Color(0.02, 0.02, 0.025, 0.0),
		SKID_FADE_TIME * 0.5)
	tween.tween_callback(mark.queue_free)


static func _trim_marks() -> void:
	var alive: Array = []
	for mark in _marks:
		if is_instance_valid(mark):
			alive.append(mark)
	_marks = alive
	while _marks.size() >= MAX_SKID_MARKS:
		var oldest = _marks.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()


static func _emit(parent: Node, position3: Vector3, normal: Vector3, color: Color,
		amount: int, speed: float, scale_min: float, scale_max: float,
		lifetime: float) -> void:
	if DisplayServer.get_name() == "headless" and not headless_test_mode:
		return
	if parent == null or not parent.is_inside_tree():
		return
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.lifetime = lifetime
	particles.explosiveness = 0.95
	particles.amount = amount

	var mat := ParticleProcessMaterial.new()
	mat.direction = normal
	mat.spread = 55.0
	mat.initial_velocity_min = speed * 0.4
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, -9.8, 0)
	mat.scale_min = scale_min
	mat.scale_max = scale_max
	mat.color_ramp = _fade_ramp(color)
	particles.process_material = mat
	ParticleFX.apply(particles, 0.09 * maxf(scale_max, 1.0))

	parent.add_child(particles)
	particles.global_position = position3
	var timer := Timer.new()
	timer.wait_time = lifetime + 0.6
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free.bind())
	particles.add_child(timer)
	timer.start()


## Rampa que va del color opaco a transparente durante la vida de la partícula.
static func _fade_ramp(color: Color) -> GradientTexture1D:
	var ramp := Gradient.new()
	ramp.set_color(0, color)
	ramp.set_color(1, Color(color.r, color.g, color.b, 0.0))
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	return texture


## Pieza desprendida del vehículo con física temporal.
static func debris(parent: Node, debris_name: String, world: Transform3D,
		size: Vector3, material: Material, base_velocity: Vector3) -> void:
	if parent == null:
		return
	var body := RigidBody3D.new()
	body.name = debris_name
	body.mass = 14.0
	body.linear_damp = 0.2
	body.angular_damp = 0.3
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	# Antes de entrar en escena: si no, el resto pasa un tick en el origen del mundo y
	# lanza por los aires a quien esté allí.
	body.transform = world
	parent.add_child(body)
	body.linear_velocity = base_velocity + world.basis * Vector3(
		randf_range(-2.0, 2.0), randf_range(2.0, 4.0), randf_range(2.0, 5.0))
	body.angular_velocity = Vector3(
		randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
	var timer := Timer.new()
	timer.wait_time = 12.0
	timer.one_shot = true
	timer.timeout.connect(body.queue_free)
	body.add_child(timer)
	timer.start()


## Vapor breve al reventar una llanta.
static func steam(parent: Node, position3: Vector3) -> void:
	if parent == null:
		return
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.amount = 14
	particles.lifetime = 0.9
	particles.explosiveness = 0.8
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = 35.0
	material.initial_velocity_min = 1.0
	material.initial_velocity_max = 2.5
	material.gravity = Vector3(0.0, 0.6, 0.0)
	material.scale_min = 0.3
	material.scale_max = 0.6
	particles.process_material = material
	ParticleFX.apply(particles, 0.35)
	parent.add_child(particles)
	particles.global_position = position3
	var timer := Timer.new()
	timer.wait_time = 1.6
	timer.one_shot = true
	timer.timeout.connect(particles.queue_free)
	particles.add_child(timer)
	timer.start()
