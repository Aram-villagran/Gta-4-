extends Node
## Comprobaciones de la Rebanada 4 que necesitan varios fotogramas:
## ciclo día/noche de 480 s, mira centrada, explosivos y orientación de
## marcha del sedán. Se ejecutan desde tools/slice2_smoke.gd.

const SEDAN_SCENE := "res://scenes/vehicle/sedan.tscn"
const EXPLOSIVE_SCRIPT := "res://scripts/world/explosive_prop.gd"
## Calle x = 0 al norte del núcleo: el streaming no levanta manzanas sobre las
## calles, así que el sedán arranca sobre asfalto libre y solo mide la marcha.
const CAR_START := Vector3(0.0, 1.0, 250.0)

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _stage := 0
var _time := 0.0
var _done := false

var _prop = null
var _neighbor = null
var _explosion_seen := false
var _explosives_before := 0
var _car = null
var _alive := 0


## Dos fotogramas seguidos con vida y sin interfaz: da margen a que el HUD
## actualice la visibilidad de la mira tras un respawn.
func _alive_streak() -> bool:
	var signals = _tree.root.get_node_or_null("GlobalSignals")
	var ok: bool = signals == null or (not signals.is_player_dead and not signals.ui_blocking)
	_alive = _alive + 1 if ok else 0
	return _alive >= 2


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _done


func advance(delta: float) -> void:
	if _done or _check.is_null():
		return
	_time += delta
	match _stage:
		0:
			_arm_pistol()  # la mira solo aparece con un arma empuñada
			_stage_cycle()
			_next()
		1:
			# La mira solo se comprueba con el jugador vivo y sin interfaz abierta:
			# una muerte puntual del entorno la ocultaría de forma legítima.
			if _alive_streak() or _time >= 5.0:
				_stage_crosshair()
				_next()
		2:
			_stage_explosives()
			_next()
		3:
			if _time >= 0.2:
				_ignite_explosive()
				_time = 0.0
				_next()
		4:
			# Aviso de 0,30 s más 0,20 s de cadena antes de medir el resultado.
			if _time >= 0.9:
				_stage_explosion_result()
				_next()
		_:
			_advance_orientation()


func _advance_orientation() -> void:
	match _stage:
		5:
			_stage_orientation_start()
			_next()
		6:
			if _time >= 3.0:
				_stage_forward_result()
				_next()
		7:
			_stage_reverse_start()
			_next()
		8:
			if _time >= 3.5:
				_stage_reverse_result()
				_done = true


func _next() -> void:
	_stage += 1
	_time = 0.0


func _stage_cycle() -> void:
	print("[13] Ciclo día/noche de 480 s")
	var cycle = _tree.root.get_node_or_null("DayNight")
	_check.call(cycle != null, "autoload DayNight disponible")
	if cycle == null:
		return
	_check.call(is_equal_approx(cycle.day_length, 480.0),
		"el ciclo completo dura 480 s (%.0f)" % cycle.day_length)
	var sun := _tree.get_first_node_in_group("sun") as DirectionalLight3D
	var moon := _tree.get_first_node_in_group("moon") as DirectionalLight3D
	cycle.set_time(0.0)
	_check.call(not cycle.is_night() and sun != null and sun.light_energy > 1.0,
		"a las 0 s es de día y el sol alumbra")
	cycle.set_time(300.0)
	var environment: Environment = _district.get_node("WorldEnvironment").environment
	var lamp := _find_lamp()
	_check.call(cycle.is_night(), "a los 300 s es de noche")
	_check.call(moon != null and moon.light_energy > 0.5, "la luna alumbra de noche")
	_check.call(environment.ambient_light_energy >= 1.0,
		"la luz ambiental nocturna sube (%.2f)" % environment.ambient_light_energy)
	_check.call(lamp != null and lamp.visible and lamp.light_energy > 0.0,
		"las farolas se encienden al anochecer")
	cycle.set_time(0.0)
	_check.call(not cycle.is_night() and sun.light_energy > 1.0,
		"al amanecer vuelve el día")


func _find_lamp() -> OmniLight3D:
	for node in _district.find_children("LampLight", "OmniLight3D", true, false):
		return node as OmniLight3D
	return null


## El jugador empieza con las manos libres (sin mira): empuña la pistola.
func _arm_pistol() -> void:
	var player := _tree.get_first_node_in_group("player")
	var weapons: Node = player.get_node_or_null("WeaponSystem") if player != null else null
	if weapons != null:
		weapons.call("_switch_weapon", 0)


func _stage_crosshair() -> void:
	print("[14] Mira centrada, blanca y con borde")
	var hud := _district.get_node_or_null("HUD")
	var crosshair: Control = hud.get_node_or_null("Crosshair") if hud != null else null
	_check.call(crosshair != null and crosshair.visible, "la mira está presente y visible")
	if crosshair == null:
		return
	var screen_center: Vector2 = _tree.root.get_visible_rect().size * 0.5
	var center: Vector2 = crosshair.get_global_rect().get_center()
	_check.call(center.distance_to(screen_center) <= 1.0,
		"el punto coincide con el centro exacto de la pantalla")
	var dot: ColorRect = crosshair.get_node_or_null("Dot")
	var outline: ColorRect = crosshair.get_node_or_null("Outline")
	_check.call(dot != null and dot.color.r > 0.95 and dot.color.g > 0.95
		and dot.color.b > 0.95, "el punto central es blanco")
	_check.call(outline != null and outline.color.a >= 0.5,
		"el borde negro envuelve al punto")


func _stage_explosives() -> void:
	print("[15] Barriles explosivos y surtidores")
	var props: Array = _tree.get_nodes_in_group("explosives")
	_explosives_before = props.size()
	_check.call(props.size() >= 12, "el distrito reparte explosivos (%d)" % props.size())
	if props.is_empty():
		return
	var signals = _tree.root.get_node_or_null("GlobalSignals")
	if signals != null:
		signals.explosion.connect(_on_explosion, CONNECT_ONE_SHOT)
	_prop = props[0]
	# Barril de apoyo junto al primero para medir la onda expansiva.
	var script: Script = load(EXPLOSIVE_SCRIPT)
	_neighbor = script.new()
	_neighbor.name = "ChainBarrel"
	_neighbor.configure("barrel")
	_district.add_child(_neighbor)
	_neighbor.global_position = _prop.global_position + Vector3(2.0, 0.0, 0.0)


## Detona tras un paso de física para que el vecino ya esté registrado.
func _ignite_explosive() -> void:
	if _prop != null and is_instance_valid(_prop):
		_prop.take_damage(999.0)


func _on_explosion(_position: Vector3, _radius: float, _damage: float) -> void:
	_explosion_seen = true


func _stage_explosion_result() -> void:
	if _explosives_before == 0:
		_check.call(false, "explosión provocada por disparo")
		return
	_check.call(not is_instance_valid(_prop), "el explosivo desaparece al detonar")
	_check.call(_explosion_seen, "la explosión emite su señal global")
	_check.call(not is_instance_valid(_neighbor)
		or (_neighbor as Node).get("_destroyed") == true,
		"la onda expansiva alcanza otros explosivos")


func _stage_orientation_start() -> void:
	print("[16] Avance, reversa y luces del sedán")
	var scene: PackedScene = load(SEDAN_SCENE)
	if scene == null:
		_check.call(false, "la escena del sedán carga")
		return
	_car = scene.instantiate()
	_district.add_child(_car)
	_car.global_position = CAR_START
	_car.rotation = Vector3.ZERO
	_car.controlled = true
	_car.set_input_override(1.0, false, 0.0)


func _stage_forward_result() -> void:
	if _car == null or not is_instance_valid(_car):
		_check.call(false, "el sedán de prueba sigue activo")
		return
	var forward_speed: float = _car.linear_velocity.dot(-_car.global_transform.basis.z)
	_check.call(forward_speed > 3.0,
		"W acelera hacia -Z, el frente del auto (%.1f m/s)" % forward_speed)
	_check.call(not _car.reversing, "con W la transmisión va en marcha adelante")


func _stage_reverse_start() -> void:
	if _car == null or not is_instance_valid(_car):
		return
	_car.set_input_override(0.0, true, 0.0)


func _stage_reverse_result() -> void:
	if _car == null or not is_instance_valid(_car):
		_check.call(false, "el sedán sigue activo para la reversa")
		return
	var forward_speed: float = _car.linear_velocity.dot(-_car.global_transform.basis.z)
	_check.call(forward_speed < -1.0, "S frena y engrana reversa (%.1f m/s)" % forward_speed)
	_check.call(_car.reversing, "la transmisión marca marcha atrás")
	var lights = _car.get_node_or_null("VehicleLights")
	_check.call(_has_reverse_lights(lights), "las luces blancas de reversa se encienden")
	_car._apply_pedals(-9.0, 0.0)
	_check.call(_car.reversing, "pasado el límite de reversa la marcha sigue siendo atrás")
	_car.clear_input_override()
	_car.controlled = false
	_car.queue_free()


## Las luces de reversa viven en la zaga del coche y son blancas.
func _has_reverse_lights(lights: Node) -> bool:
	if lights == null:
		return false
	for child in lights.get_children():
		if not (child is MeshInstance3D) or not child.visible:
			continue
		var mesh = (child as MeshInstance3D).mesh
		if not (mesh is BoxMesh) or not ((child as Node3D).position.z > 1.0):
			continue
		var material = mesh.material
		if material is StandardMaterial3D:
			var emission: Color = material.emission
			if emission.r > 0.9 and emission.g > 0.9 and emission.b > 0.8:
				return true
	return false
