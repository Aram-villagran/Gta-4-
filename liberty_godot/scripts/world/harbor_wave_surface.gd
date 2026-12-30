extends MeshInstance3D
## Lámina de agua del puerto con las mismas ondas que mueven a los vehículos.

const WATER_SHADER := preload("res://shaders/world/liberty_harbor_foam.gdshader")
const CELL_M := 2.0
## Altura máxima de la suma de ondas: de ella sale dónde hay cresta con espuma.
const CREST_M := HarborWaveSolver.W1_AMP + HarborWaveSolver.W2_AMP + HarborWaveSolver.W3_AMP

var _material: ShaderMaterial = null


func setup(size: Vector2, shore_x: float) -> void:
	_material = ShaderMaterial.new()
	_material.shader = WATER_SHADER
	_material.set_shader_parameter(&"wave_1", Vector4(HarborWaveSolver.W1_AMP,
		HarborWaveSolver.W1_KX, HarborWaveSolver.W1_KZ, HarborWaveSolver.W1_SPEED))
	_material.set_shader_parameter(&"wave_2", Vector4(HarborWaveSolver.W2_AMP,
		HarborWaveSolver.W2_KX, HarborWaveSolver.W2_KZ, HarborWaveSolver.W2_SPEED))
	_material.set_shader_parameter(&"wave_3", Vector4(HarborWaveSolver.W3_AMP,
		HarborWaveSolver.W3_KX, HarborWaveSolver.W3_KZ, HarborWaveSolver.W3_SPEED))
	_material.set_shader_parameter(&"blend_m", HarborWaveSolver.SEAWALL_BLEND_M)
	_material.set_shader_parameter(&"u_shore_x", shore_x)
	_material.set_shader_parameter(&"half_size", size * 0.5)
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = int(size.x / CELL_M) - 1
	plane.subdivide_depth = int(size.y / CELL_M) - 1
	plane.material = _material
	mesh = plane


func advance(time_s: float) -> void:
	HarborFoamSolver.apply_shader_uniforms(_material, time_s, CREST_M)
