extends RefCounted
## Malla y material compartidos para las partículas procedurales. Un
## GPUParticles3D sin `draw_pass_1` no dibuja nada; este helper le pone un
## quad suave orientado a cámara que respeta el color del `color_ramp`.

static var _soft_texture: GradientTexture2D = null


## Asigna al emisor un quad del tamaño pedido (metros).
static func apply(particles: GPUParticles3D, size: float = 0.12) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _material()
	particles.draw_pass_1 = quad


static func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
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
