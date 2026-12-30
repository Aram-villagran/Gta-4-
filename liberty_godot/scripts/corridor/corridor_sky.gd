extends RefCounted
## Cielo del corredor: funde los panoramas HDR según la hora. Solo reescribe el
## material cuando el cambio se nota, porque rehacer la radiancia cuesta ~2 ms de GPU.

const SHADER := preload("res://shaders/world/corridor_sky.gdshader")
const DAY := preload("res://assets/hdri/kloofendal_48d_partly_cloudy_puresky.hdr")
const DUSK := preload("res://assets/hdri/qwantani_dusk_2_puresky.hdr")
const NIGHT := preload("res://assets/hdri/qwantani_night_puresky.hdr")

## Vueltas que llevan el sol de cada foto al rumbo del sol del juego (yaw 0.7).
const DAY_TURN := 0.205
const DUSK_TURN := 0.201
const DAY_GAIN := 1.15
const DUSK_GAIN := 0.42
const NIGHT_GAIN := 0.03
const STEP := 0.03

var material := ShaderMaterial.new()
var _applied := Vector3(-1.0, -1.0, -1.0)


func _init() -> void:
	material.shader = SHADER
	material.set_shader_parameter(&"day_map", DAY)
	material.set_shader_parameter(&"dusk_map", DUSK)
	material.set_shader_parameter(&"night_map", NIGHT)
	material.set_shader_parameter(&"day_turn", DAY_TURN)
	material.set_shader_parameter(&"dusk_turn", DUSK_TURN)
	material.set_shader_parameter(&"day_gain", DAY_GAIN)
	material.set_shader_parameter(&"dusk_gain", DUSK_GAIN)
	material.set_shader_parameter(&"night_gain", NIGHT_GAIN)


func install(env: Environment) -> void:
	var sky := Sky.new()
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX


## `sun` va de 0 (noche cerrada) a 1 (pleno día).
func apply(sun: float, overcast := 0.0) -> void:
	var dusk := smoothstep(0.25, 0.95, 4.0 * sun * (1.0 - sun))
	var night := (1.0 - dusk) * (1.0 - smoothstep(0.35, 0.65, sun))
	var wanted := Vector3(dusk, night, overcast)
	if _applied.distance_to(wanted) < STEP and not _settles(wanted):
		return
	_applied = wanted
	material.set_shader_parameter(&"dusk", dusk)
	material.set_shader_parameter(&"night", night)
	material.set_shader_parameter(&"overcast", overcast)


## Los extremos se escriben siempre: si no, el cielo se queda a un paso de la noche.
func _settles(wanted: Vector3) -> bool:
	return wanted != _applied and (wanted.x < 0.001 or wanted.y > 0.999)
