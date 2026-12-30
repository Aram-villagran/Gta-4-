extends RefCounted
## Material único de toda la arquitectura del corredor: un solo pipeline y un solo
## juego de texturas para calles, muros, vidrio, metal y luminarias.

const SHADER := preload("res://shaders/world/corridor_world.gdshader")
const ALBEDO := "res://assets/pbr/world_albedo_rough.res"
const NORMAL := "res://assets/pbr/world_normal_ao.res"

static var _shared: ShaderMaterial = null


static func shared() -> ShaderMaterial:
	if _shared == null:
		_shared = ShaderMaterial.new()
		_shared.shader = SHADER
		_shared.set_shader_parameter(&"albedo_rough", load(ALBEDO))
		_shared.set_shader_parameter(&"normal_ao", load(NORMAL))
	return _shared


## 0 de día, 1 de noche: enciende ventanas, lámparas, neones y charcos de luz.
static func set_night(amount: float) -> void:
	shared().set_shader_parameter(&"night", amount)


static func set_wetness(amount: float) -> void:
	shared().set_shader_parameter(&"wetness", amount)
