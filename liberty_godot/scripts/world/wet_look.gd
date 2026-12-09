extends Node
## Aspecto mojado sincronizado con las tormentas y la hora: el asfalto
## compartido se oscurece, pierde rugosidad y gana especular (Fresnel) de forma
## suave, y la pintura de los coches (AutomotiveShader) recibe la misma lluvia
## y noche. No toca la física del clima: solo lee `is_storming()` de
## WeatherSystem y `night_factor` de DayNight. El reflejo en pantalla (SSR) no
## se enciende al llover: es caro en GPU integrada y el brillo mojado lo dan
## los materiales PBR. Solo escribe en los materiales cuando el valor cambia
## un paso visible, para no tocar uniforms cada fotograma.

const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")

const WET_SPEED := 0.8
## Paso mínimo que justifica reescribir materiales (1/64 de la escala).
const PUSH_STEP := 1.0 / 64.0

var _weather: Node = null
var _wet := 0.0
var _pushed_wet := -1.0
var _pushed_night := -1.0


func _process(delta: float) -> void:
	if _weather == null or not is_instance_valid(_weather):
		_weather = get_tree().get_first_node_in_group("weather_system")
	var target := 0.0
	if _weather != null and _weather.has_method("is_storming"):
		if bool(_weather.call("is_storming")):
			target = 1.0
	_wet = move_toward(_wet, target, WET_SPEED * delta)
	var night := _night_factor()
	var settled := _wet == target and (_wet == 0.0 or _wet == 1.0)
	if absf(_wet - _pushed_wet) < PUSH_STEP and absf(night - _pushed_night) < PUSH_STEP \
			and not (settled and _wet != _pushed_wet):
		return
	_pushed_wet = _wet
	_pushed_night = night
	PbrMaterials.set_wet(_wet, night)
	AutomotiveShader.set_environment(_wet, night)


func _night_factor() -> float:
	var day_night := get_node_or_null("/root/DayNight")
	if day_night == null:
		return 0.0
	return clampf(float(day_night.get("night_factor")), 0.0, 1.0)


## Humedad actual (0 seco, 1 encharcado).
func wetness() -> float:
	return _wet
