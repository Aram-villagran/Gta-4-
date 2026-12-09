extends Node
## Aspecto mojado sincronizado con las tormentas: el asfalto compartido se
## oscurece y pierde rugosidad de forma suave. No toca la física del clima:
## solo lee `is_storming()` de WeatherSystem. El reflejo en pantalla (SSR) ya
## no se enciende al llover: es caro en GPU integrada y el brillo mojado lo
## dan los materiales PBR (asfalto más oscuro y menos rugoso).

const WET_SPEED := 0.8

var _weather: Node = null
var _wet := 0.0


func _process(delta: float) -> void:
	if _weather == null or not is_instance_valid(_weather):
		_weather = get_tree().get_first_node_in_group("weather_system")
	var target := 0.0
	if _weather != null and _weather.has_method("is_storming"):
		if bool(_weather.call("is_storming")):
			target = 1.0
	_wet = move_toward(_wet, target, WET_SPEED * delta)
	PbrMaterials.set_wet(_wet)
