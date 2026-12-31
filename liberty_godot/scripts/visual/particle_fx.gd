extends RefCounted
## Malla y material compartidos para las partículas procedurales. Un
## GPUParticles3D sin `draw_pass_1` no dibuja nada; este helper le pone un
## quad suave orientado a cámara que respeta el color del `color_ramp`.

static var _soft_texture: GradientTexture2D = null
static var _shared_material: StandardMaterial3D = null


## Asigna al emisor un quad del tamaño pedido (metros).
static func apply(particles: GPUParticles3D, size: float = 0.12) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _material()
	particles.draw_pass_1 = quad


## Rampa de color a lo largo de la vida de la partícula.
static func ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


## Humo de cofre progresivo: con `severity` 0 son unos hilos de vapor claro y con
## 1 (o más) una columna negra. Va por escalones para no reescribir el emisor en
## cada cuadro: solo cuando el daño pasa al siguiente.
static func thicken_smoke(smoke: GPUParticles3D, severity: float) -> void:
	var stage := snappedf(clampf(severity, 0.0, 1.0), 0.1)
	var ratio := lerpf(0.6, 1.0, stage)
	if is_equal_approx(smoke.amount_ratio, ratio):
		return
	smoke.amount_ratio = ratio
	# El color multiplica la rampa del emisor, que ya es la del humo negro.
	var tone := lerpf(4.0, 0.3, stage)
	(smoke.process_material as ParticleProcessMaterial).color = Color(tone, tone, tone, lerpf(0.2, 1.0, stage))


static func _material() -> StandardMaterial3D:
	if _shared_material != null:
		return _shared_material
	var material := StandardMaterial3D.new()
	_shared_material = material
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_texture = _texture()
	return material


## Degradado radial blanco → transparente, generado una sola vez.
static func _texture() -> GradientTexture2D:
	if _soft_texture != null:
		return _soft_texture
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(0.55, Color(1, 1, 1, 0.75))
	gradient.set_color(1, Color(1, 1, 1, 0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	_soft_texture = texture
	return texture
