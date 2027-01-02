extends Node
## Atmósfera por sector (Hito 5) medida en la partida viva, con los pasos dados a mano
## salvo el último, que espera al Timer. Devuelve jugador, hora, clima y preset.

const Air := preload("res://scripts/world/ambient_particles.gd")
const Presets := preload("res://scripts/core/graphics_presets.gd")
const DAY := 60.0
const NIGHT := 330.0
const TICK := 0.1
const SETTLE := 10.0
## Una calle por sector.
const PLACES := {&"chihuahua": Vector3(16.0, 0.0, 5440.0), &"carretera": Vector3(0.0, 0.0, 600.0),
	&"juarez": Vector3(0.0, 0.0, -3500.0), &"el_paso": Vector3(0.0, 0.0, -5600.0)}

var _check: Callable = Callable()
var _tree: SceneTree = null
var _cycle: Node = null
var _env: Environment = null
var _air: Node3D = null
var _player: Node3D = null
var _weather: Node = null
var _before: Array = []
var _live := -1.0
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_env = district.get_node("WorldEnvironment").environment


func finished() -> bool:
	return _done


func advance(delta: float) -> void:
	if _done:
		return
	if _live >= 0.0:
		_wait_live(delta)
		return
	_cycle = _tree.root.get_node("DayNight")
	_player = _tree.get_first_node_in_group(&"player")
	_weather = _tree.get_first_node_in_group(&"weather_system")
	_air = _tree.root.find_child("DistrictAtmosphere", true, false)
	_check.call(_air != null, "h5 atmósfera: el módulo está montado en la partida")
	_done = _air == null
	if _done:
		return
	_before = [_player.global_position, _player.process_mode, _cycle.time_of_day,
		_weather.is_storming(), Presets.current]
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	_weather.set_storm(false)
	Presets.apply(null, null, Presets.DEFAULT)
	_check_moods()
	_check_border()
	_check_yielding()
	_check_particles()
	_check_steam()
	# El paso siguiente lo da el Timer: el barrio debe volver a teñir el entorno solo.
	_go(&"chihuahua", 0.0)
	_cycle.set_time(NIGHT)
	_cycle.set_mood(1.0, 1.0, Color.WHITE)
	_live = 0.0


func _wait_live(delta: float) -> void:
	_live += delta
	if _is_base(1.0) and _live < 5.0:
		return
	_check.call(not _is_base(1.0), "h5 atmósfera: el temporizador lleva el barrio al entorno sin ayuda")
	_player.global_position = _before[0]
	_player.process_mode = _before[1]
	_cycle.set_time(_before[2])
	_weather.set_storm(_before[3])
	Presets.apply(null, null, _before[4])
	_done = true


func _go(zone: StringName, seconds: float, height := 1.0) -> void:
	_player.global_position = PLACES[zone] + Vector3.UP * height
	_run(seconds)


func _run(seconds: float) -> void:
	for _i in roundi(seconds / TICK):
		_air.tick(TICK)


## ¿El entorno está como lo deja DayNight sin sector? Los valores salen de su propio código.
func _is_base(night: float) -> bool:
	return is_equal_approx(_env.fog_density, lerpf(_cycle.FOG_DENSITY.x, _cycle.FOG_DENSITY.y, night)) \
		and is_equal_approx(_env.ambient_light_energy, lerpf(0.45, 1.05, night))


func _particles(emitter_name: String) -> GPUParticles3D:
	return _air.get_node("AmbientParticles/" + emitter_name)


func _check_moods() -> void:
	for hour: float in [DAY, NIGHT]:
		_cycle.set_time(hour)
		var clear: float = lerpf(_cycle.FOG_DENSITY.x, _cycle.FOG_DENSITY.y, _cycle.night_factor)
		var fog: Array[float] = []
		var readable := true
		for zone: StringName in PLACES:
			_go(zone, SETTLE)
			fog.append(snappedf(_env.fog_density / clear, 0.001))
			readable = readable and fog[-1] <= lerpf(1.5, 1.3, _cycle.night_factor) + 0.001 \
				and _env.ambient_light_energy >= lerpf(0.45, 1.05, _cycle.night_factor) - 0.001
		var different := fog[0] != fog[1] and fog[1] != fog[2] and fog[2] != fog[3] and fog[0] != fog[3]
		_check.call(different and fog.max() == fog[2],
			"h5 atmósfera: cada sector tiene su niebla y Juárez la más densa (%d s: %s)" % [hour, fog])
		_check.call(readable, "h5 atmósfera: la calle se lee en los 4 sectores (%d s)" % hour)


## Zigzag en una frontera: dos pasos al otro lado y uno de vuelta.
func _check_border() -> void:
	_cycle.set_time(DAY)
	_go(&"chihuahua", SETTLE)
	var start := _env.fog_density
	var worst := 0.0
	for i in 90:
		var before := _env.fog_density
		_go(&"juarez" if i % 3 > 0 else &"chihuahua", TICK)
		worst = maxf(worst, absf(_env.fog_density - before))
	_check.call(_env.fog_density > start * 1.1 and worst < _cycle.FOG_DENSITY.x * 0.02,
		"h5 atmósfera: zigzaguear en la frontera no da saltos (%.6f de %.6f)" % [worst, _env.fog_density - start])


func _check_yielding() -> void:
	_weather.set_storm(true)
	_go(&"carretera", SETTLE)
	_check.call(_is_base(0.0) and not _particles("Polvo").emitting,
		"h5 atmósfera: con tormenta el barrio cede la niebla y el polvo")
	_weather.set_storm(false)
	_run(SETTLE)
	var outside := not _is_base(0.0) and _particles("Polvo").emitting
	_go(&"carretera", SETTLE, -200.0)
	_check.call(outside and _is_base(0.0) and not _particles("Polvo").emitting,
		"h5 atmósfera: en un interior subterráneo no hay barrio ni polvo")
	_go(&"carretera", SETTLE)
	var parent := _air.get_parent()
	parent.remove_child(_air)
	_check.call(_is_base(0.0), "h5 atmósfera: al desmontarse, el entorno queda como estaba")
	parent.add_child(_air)


func _check_particles() -> void:
	var emitters := _air.find_children("*", "GPUParticles3D", true, false)
	var alive: int = emitters.reduce(func(sum: int, emitter: Node) -> int: return sum + emitter.amount, 0)
	_check.call(emitters.size() == 1 + Air.STEAMERS and emitters.size() <= Air.MAX_EMITTERS and alive <= Air.MAX_PARTICLES,
		"h5 atmósfera: presupuesto de %d emisores y %d partículas" % [emitters.size(), alive])
	_go(&"chihuahua", SETTLE)
	var calm := not _particles("Polvo").emitting
	_go(&"carretera", 1.0)
	var rising := _particles("Polvo").amount_ratio
	_run(SETTLE)
	_check.call(calm and rising > 0.05 and rising < 0.95 and _particles("Polvo").amount_ratio == 1.0 \
		and _particles("Polvo").global_position.distance_to(_player.global_position) < 2.0,
		"h5 atmósfera: el polvo entra poco a poco en la carretera (%.2f) y sigue al jugador" % rising)
	var roof := StaticBody3D.new()
	roof.add_child(CollisionShape3D.new())
	(roof.get_child(0) as CollisionShape3D).shape = BoxShape3D.new()
	roof.position = _player.global_position + Vector3.UP * 4.0
	add_child(roof)
	_run(SETTLE)
	_check.call(not _particles("Polvo").emitting, "h5 atmósfera: bajo techo a ras de calle no hay polvo")
	roof.free()
	_run(SETTLE)
	var back := _particles("Polvo").emitting
	Presets.apply(null, null, Presets.IDS[0])
	_run(SETTLE)
	_check.call(back and not _particles("Polvo").emitting, "h5 atmósfera: el preset más bajo apaga el polvo")
	Presets.apply(null, null, Presets.DEFAULT)


func _check_steam() -> void:
	var stands := _tree.get_nodes_in_group(&"food_stands")
	var steam := _particles("Vapor")
	var served := 0
	for stand: Node3D in stands:
		_player.global_position = stand.global_position + Vector3(3.0, 1.0, 0.0)
		_run(1.0)
		served += int(steam.emitting and steam.global_position.distance_to(stand.global_position) < 1.5)
	Presets.apply(null, null, Presets.IDS[0])
	_run(1.0)
	_check.call(not steam.emitting, "h5 atmósfera: y también el vapor")
	Presets.apply(null, null, Presets.DEFAULT)
	_player.global_position.x += Air.MAX_DISTANCE
	_run(1.0)
	_check.call(stands.size() >= 2 and served == stands.size() and not steam.emitting,
		"h5 atmósfera: el vapor sale de los %d puestos de comida y a 40 m se apaga" % served)
