extends Node
## Aspecto mojado sincronizado con las tormentas: el asfalto compartido se
## oscurece y pierde rugosidad de forma suave, y el reflejo en pantalla (SSR)
## solo se enciende mientras llueve. No toca la física del clima: solo lee
## `is_storming()` de WeatherSystem.

const WET_SPEED := 0.8

var _weather: Node = null
var _environment: Environment = null
var _wet := 0.0


func _ready() -> void:
	var world_env := get_tree().get_first_node_in_group("world_environment")
	if world_env is WorldEnvironment:
		_environment = world_env.environment


func _process(delta: float) -> void:
	if _weather == null or not is_instance_valid(_weather):
		_weather = get_tree().get_first_node_in_group("weather_system")
	var target := 0.0
	if _weather != null and _weather.has_method("is_storming"):
		if bool(_weather.call("is_storming")):
			target = 1.0
	_wet = move_toward(_wet, target, WET_SPEED * delta)
	PbrMaterials.set_wet(_wet)
	if _environment != null:
		_environment.ssr_enabled = _wet > 0.05
