extends Node3D
## Atmósfera por sector: niebla, luz ambiental y tono según el sector y la hora, y
## las partículas de ambient_particles.gd. Un Timer da el paso, no hay trabajo por
## cuadro. El entorno lo escribe DayNight: aquí solo salen factores que cambian a
## velocidad limitada, así que cruzar de barrio, o zigzaguear en la frontera, nunca
## da un salto. Con tormenta o bajo tierra el barrio cede y los factores vuelven a 1.

const LightFrame := preload("res://scripts/core/light_frame.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const Presets := preload("res://scripts/core/graphics_presets.gd")
const AmbientParticles := preload("res://scripts/world/ambient_particles.gd")

const TICK := 0.1
## Cada cuánto se buscan los puestos cercanos y el techo sobre el jugador.
const SCAN_SECONDS := 0.5
## Cambio máximo de cualquier factor por segundo: el mayor salto entre barrios
## tarda unos 5 s.
const MOOD_RATE := 0.16
## Por debajo solo hay subsuelo e interiores. El cauce y la presa quedan arriba.
const UNDERGROUND_Y := -20.0
const ROOF_REACH := 8.0

## Factores sobre los valores de DayNight. `fog` es (día, noche) y de noche no pasa
## de 1,3 para que se siga viendo la calle. `light` nunca baja de 1. `air` es el
## ambiente de ambient_particles.gd.
const NEUTRAL := {"fog": Vector2.ONE, "light": 1.0, "day": Vector3.ONE,
	"night": Vector3.ONE, "air": &""}
const MOODS := {
	# Altiplano: aire seco y limpio, luz un poco cálida sobre la cantera.
	&"chihuahua": {"fog": Vector2(0.8, 0.9), "light": 1.04, "air": &"",
		"day": Vector3(1.03, 1.0, 0.95), "night": Vector3(1.06, 0.99, 0.95)},
	# Desierto: polvo en el aire de día, noche fría y despejada.
	&"carretera": {"fog": Vector2(1.3, 0.8), "light": 1.06, "air": &"industrial",
		"day": Vector3(1.07, 0.99, 0.86), "night": Vector3(0.92, 0.98, 1.08)},
	# Bruma de ciudad grande, más densa y ámbar de noche.
	&"juarez": {"fog": Vector2(1.5, 1.25), "light": 1.0, "air": &"",
		"day": Vector3(1.05, 0.98, 0.88), "night": Vector3(1.14, 0.97, 0.82)},
	&"el_paso": {"fog": Vector2(1.1, 1.1), "light": 1.02, "air": &"",
		"day": Vector3(1.01, 1.0, 0.97), "night": Vector3(0.97, 0.99, 1.05)},
}

## Tinte de crepúsculo de cada sector en MexicanAtmosphereSolver.
const DISTRICTS := {&"chihuahua": "Centro", &"carretera": "Residencial",
	&"juarez": "Industrial", &"el_paso": "Centro"}

var _fog := 1.0
var _light := 1.0
var _tone := Vector3.ONE
var _scan_left := 0.0
var _covered := false
var _player: Node3D = null
var _weather: Node = null
var _particles: AmbientParticles = null
var _roof_ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	_particles = AmbientParticles.new()
	_particles.name = "AmbientParticles"
	add_child(_particles)
	var timer := Timer.new()
	timer.name = "Tick"
	timer.wait_time = TICK
	timer.autostart = true
	timer.timeout.connect(LightFrame.run.bind(tick.bind(TICK)))
	add_child(timer)


## Sin barrio, el entorno queda como lo deja DayNight.
func _exit_tree() -> void:
	_fog = 1.0
	_light = 1.0
	_tone = Vector3.ONE
	if is_instance_valid(DayNight):
		DayNight.set_mood(1.0, 1.0, Color.WHITE)
		DayNight.district = "Centro"


func tick(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var at := _player.global_position
	var zone := &""
	if at.y > UNDERGROUND_Y and not _storming():
		zone = CityConfig.neighborhood_at(at)
	DayNight.district = DISTRICTS.get(zone, "Centro")
	var mood: Dictionary = MOODS.get(zone, NEUTRAL)
	_blend_mood(mood, delta)
	var visible_air := Presets.current != Presets.IDS[0]
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = SCAN_SECONDS
		_covered = _has_roof(at)
		_particles.serve(at, get_tree().get_nodes_in_group(&"food_stands"), visible_air)
	_particles.step(at, mood["air"] if visible_air and not _covered else &"",
		DayNight.night_factor, delta)


func _blend_mood(mood: Dictionary, delta: float) -> void:
	var night: float = DayNight.night_factor
	var step := MOOD_RATE * delta
	var goal_fog: float = lerpf(mood["fog"].x, mood["fog"].y, night)
	var goal_tone: Vector3 = mood["day"].lerp(mood["night"], night)
	if _fog == goal_fog and _light == mood["light"] and _tone == goal_tone:
		return
	_fog = move_toward(_fog, goal_fog, step)
	_light = move_toward(_light, mood["light"], step)
	_tone = _tone.move_toward(goal_tone, step)
	DayNight.set_mood(_fog, _light, Color(_tone.x, _tone.y, _tone.z))


func _storming() -> bool:
	if not is_instance_valid(_weather):
		_weather = get_tree().get_first_node_in_group(&"weather_system")
	return _weather != null and _weather.is_storming()


## ¿Hay techo fijo encima? Un vehículo no cuenta: conducir no es estar en interior.
func _has_roof(at: Vector3) -> bool:
	_roof_ray.from = at + Vector3.UP
	_roof_ray.to = at + Vector3.UP * ROOF_REACH
	return get_world_3d().direct_space_state.intersect_ray(_roof_ray) \
		.get("collider") is StaticBody3D
