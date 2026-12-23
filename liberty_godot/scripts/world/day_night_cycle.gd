extends Node
## Ciclo solar de 8 minutos reales (480 s): 4,5 min de día/atardecer y
## 3,5 min de noche/amanecer, empezando de día. Interpola el sol, la luna,
## el cielo procedural, la niebla y la luz ambiental. Expone `night_factor`
## para que faros, farolas y neones se enciendan al anochecer.

signal phase_changed(night: bool)

const DAY_LENGTH := 480.0
const DUSK_START := 210.0
const NIGHT_START := 270.0
const DAWN_START := 420.0
const DAWN_END := 470.0
## Cambio mínimo del factor solar para reescribir cielo, entorno y luces. Cada
## escritura al ProceduralSkyMaterial recalcula su radiancia en GPU (~2,4 ms en
## la iGPU), así que de día y de noche (factor fijo) no se escribe nada.
const SUN_EPSILON := 0.004

const DAY_SUN_COLOR := Color(1.0, 0.95, 0.84)
const DUSK_SUN_COLOR := Color(1.0, 0.56, 0.3)
const MOON_COLOR := Color(0.62, 0.72, 1.0)

const DAY_TOP := Color(0.22, 0.48, 0.88)
const DAY_HORIZON := Color(0.68, 0.82, 0.94)
const DAY_GROUND_BOTTOM := Color(0.12, 0.13, 0.14)
const DAY_GROUND_HORIZON := Color(0.55, 0.6, 0.66)
const NIGHT_TOP := Color(0.015, 0.02, 0.06)
const NIGHT_HORIZON := Color(0.1, 0.11, 0.18)
const NIGHT_GROUND_BOTTOM := Color(0.01, 0.01, 0.02)
const NIGHT_GROUND_HORIZON := Color(0.08, 0.08, 0.12)
const SUNSET_HORIZON := Color(0.96, 0.5, 0.26)

const DAY_AMBIENT := Color(0.55, 0.62, 0.75)
const NIGHT_AMBIENT := Color(0.34, 0.4, 0.56)
const DAY_FOG := Color(0.62, 0.7, 0.82)
const NIGHT_FOG := Color(0.36, 0.4, 0.52)

var day_length := DAY_LENGTH
var time_of_day := 0.0
var night_factor := 0.0
var night := false

var _sun: DirectionalLight3D = null
var _moon: DirectionalLight3D = null
var _environment: Environment = null
var _sky: ProceduralSkyMaterial = null
## Luces nocturnas por instance_id: {"node": WeakRef, "base": float}.
var _lights: Dictionary = {}
var _emissives: Array[Dictionary] = []
## Factor solar aplicado por última vez; -1 obliga a aplicar en el próximo ciclo.
var _applied_sun := -1.0


func _ready() -> void:
	# Las luces del grupo "night_lights" se registran al entrar al árbol, no
	# con una búsqueda por frame (que asignaba un Array cada cuadro).
	get_tree().node_added.connect(_on_node_added)
	for node in get_tree().get_nodes_in_group(&"night_lights"):
		_on_node_added(node)
	_update_cycle()


func _process(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta, day_length)
	_update_cycle()


## Fija la hora del ciclo (segundos desde el arranque, 0 = día pleno).
func set_time(seconds: float) -> void:
	time_of_day = fmod(seconds, day_length)
	if time_of_day < 0.0:
		time_of_day += day_length
	_applied_sun = -1.0
	_update_cycle()


func is_night() -> bool:
	return night


## Registra una luz que debe encenderse de noche con su energía base. Una luz
## ya registrada (por grupo o por otra llamada) solo actualiza su energía.
func register_light(light: Light3D, base_energy: float) -> void:
	_add_light(light, base_energy)
	_apply_night_sources()


## Luces vivas registradas (diagnóstico y pruebas).
func light_count() -> int:
	return _lights.size()


func _add_light(light: Light3D, base_energy: float) -> void:
	var id := light.get_instance_id()
	if not _lights.has(id):
		light.tree_exiting.connect(_on_light_exiting.bind(id), CONNECT_ONE_SHOT)
	_lights[id] = {"node": weakref(light), "base": base_energy}


## Al salir del árbol se olvida la luz, y si vuelve por el grupo se registra otra vez.
func _on_light_exiting(id: int) -> void:
	_lights.erase(id)


## Registra un material emisivo (farola, neón, cartel) que se atenúa de día. De paso
## olvida los ya liberados: los locales exteriores se montan y se sueltan sin parar.
func register_emissive(material: StandardMaterial3D, base_energy: float) -> void:
	_emissives = _emissives.filter(func(entry: Dictionary) -> bool: return entry["material"].get_ref() != null)
	_emissives.append({"material": weakref(material), "base": base_energy})
	_apply_night_sources()


func _update_cycle() -> void:
	_bind_scene()
	var sun := _sun_factor(time_of_day)
	night_factor = 1.0 - sun
	var night_now := night_factor >= 0.5
	if night_now != night:
		night = night_now
		phase_changed.emit(night)
	if not _needs_apply(sun):
		return
	_applied_sun = sun
	_apply_sky(sun)
	_apply_sun_and_moon(sun)
	_apply_night_sources()


## Solo se reescribe si el factor solar se movió lo bastante o si llegó a un
## extremo exacto (0 o 1), para que el día y la noche queden en su valor final.
func _needs_apply(sun: float) -> bool:
	if _applied_sun < 0.0 or absf(sun - _applied_sun) >= SUN_EPSILON:
		return true
	return sun != _applied_sun and (sun == 0.0 or sun == 1.0)


## Fracción de luz solar: 1 de día, 0 de noche, con crepúsculos suaves.
func _sun_factor(t: float) -> float:
	if t < DUSK_START:
		return 1.0
	if t < NIGHT_START:
		return 1.0 - smoothstep(DUSK_START, NIGHT_START, t)
	if t < DAWN_START:
		return 0.0
	if t < DAWN_END:
		return smoothstep(DAWN_START, DAWN_END, t)
	return 1.0


func _bind_scene() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if _sun == null or not is_instance_valid(_sun):
		_sun = tree.get_first_node_in_group(&"sun") as DirectionalLight3D
		if _sun != null:
			_applied_sun = -1.0
	if _moon == null or not is_instance_valid(_moon):
		_moon = tree.get_first_node_in_group(&"moon") as DirectionalLight3D
		if _moon != null:
			_applied_sun = -1.0
	if _environment == null:
		var world_env := tree.get_first_node_in_group(&"world_environment") as WorldEnvironment
		if world_env != null:
			_environment = world_env.environment
			_applied_sun = -1.0
	if _environment != null and _sky == null and _environment.sky != null:
		var material := _environment.sky.sky_material
		if material is ProceduralSkyMaterial:
			_sky = material
			_applied_sun = -1.0


## Luces marcadas en la escena con el grupo "night_lights" (los grupos de un
## .tscn ya están puestos cuando el nodo entra al árbol).
func _on_node_added(node: Node) -> void:
	if not node is Light3D or not node.is_in_group(&"night_lights"):
		return
	if _lights.has(node.get_instance_id()):
		return
	_add_light(node as Light3D, (node as Light3D).light_energy)
	_applied_sun = -1.0


func _apply_sky(sun: float) -> void:
	var night_amount := 1.0 - sun
	var sunset := 4.0 * sun * night_amount
	if _sky != null:
		_sky.sky_top_color = DAY_TOP.lerp(NIGHT_TOP, night_amount)
		_sky.sky_horizon_color = DAY_HORIZON.lerp(NIGHT_HORIZON, night_amount) \
			.lerp(SUNSET_HORIZON, sunset * 0.75)
		_sky.ground_bottom_color = DAY_GROUND_BOTTOM.lerp(NIGHT_GROUND_BOTTOM, night_amount)
		_sky.ground_horizon_color = DAY_GROUND_HORIZON.lerp(NIGHT_GROUND_HORIZON, night_amount)
		_sky.sky_energy_multiplier = lerpf(1.0, 0.7, night_amount)
		_sky.ground_energy_multiplier = lerpf(0.9, 0.5, night_amount)
	if _environment == null:
		return
	_environment.ambient_light_color = DAY_AMBIENT.lerp(NIGHT_AMBIENT, night_amount)
	_environment.ambient_light_energy = lerpf(0.45, 1.05, night_amount)
	_environment.fog_light_color = DAY_FOG.lerp(NIGHT_FOG, night_amount)
	_environment.fog_light_energy = lerpf(0.35, 0.7, night_amount)
	_environment.fog_density = lerpf(0.0025, 0.0055, night_amount)
	_environment.volumetric_fog_density = lerpf(0.006, 0.015, night_amount)


func _apply_sun_and_moon(sun: float) -> void:
	if _sun != null and is_instance_valid(_sun):
		var elevation := lerpf(14.0, 58.0, sun)
		_sun.rotation = Vector3(-deg_to_rad(elevation), 0.7, 0.0)
		_sun.light_color = DUSK_SUN_COLOR.lerp(DAY_SUN_COLOR, smoothstep(0.35, 0.9, sun))
		_sun.light_energy = 1.35 * sun
		_sun.shadow_enabled = sun > 0.05
	if _moon != null and is_instance_valid(_moon):
		var night_amount := 1.0 - sun
		_moon.light_color = MOON_COLOR
		_moon.light_energy = 0.9 * night_amount
		# Excluyente con el sol: nunca dos pases de sombra direccional en el crepúsculo.
		_moon.shadow_enabled = sun <= 0.05 and night_amount > 0.05


func _apply_night_sources() -> void:
	for id in _lights.keys():
		var entry: Dictionary = _lights[id]
		var light: Light3D = entry["node"].get_ref()
		if light == null:
			_lights.erase(id)
			continue
		light.visible = night_factor > 0.02
		light.light_energy = entry["base"] * night_factor
	for entry in _emissives:
		var material: StandardMaterial3D = entry["material"].get_ref()
		if material == null:
			continue
		material.emission_energy_multiplier = entry["base"] * lerpf(0.22, 1.0, night_factor)
