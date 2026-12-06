extends RefCounted
## Fogonazo del arma: crea o reutiliza el emisor de partículas y lo ancla a la
## cámara en primera persona. Se usa desde scripts/combat/weapon_system.gd.

const ParticleFX := preload("res://scripts/visual/particle_fx.gd")


static func update(existing, camera) -> GPUParticles3D:
	var flash: GPUParticles3D = existing
	if flash == null:
		flash = _build()
	if camera != null and flash.get_parent() != camera:
		if flash.get_parent() != null:
			flash.get_parent().remove_child(flash)
		camera.add_child(flash)
		flash.position = Vector3(0.0, -0.05, -0.6)
	flash.restart()
	return flash


static func _build() -> GPUParticles3D:
	var flash := GPUParticles3D.new()
	flash.name = "MuzzleFlash"
	flash.one_shot = true
	flash.lifetime = 0.05
	flash.explosiveness = 1.0
	flash.amount = 8
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 0, -1)
	mat.spread = 15.0
	mat.initial_velocity_min = 3.0
	mat.initial_velocity_max = 5.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.9, 0.4, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.1, 0.0))
	mat.color_ramp = _ramp_texture(ramp)
	flash.process_material = mat
	ParticleFX.apply(flash, 0.16)
	return flash


static func _ramp_texture(gradient: Gradient) -> GradientTexture1D:
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex
