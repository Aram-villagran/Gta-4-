extends Node
## Rig de tercera persona: mezcla, alabeo, salto, IK tras correr, torso al apuntar,
## retroceso y postura al subir o bajar del coche. Al final del smoke, sin tráfico.

const TrafficFreeze := preload("res://tools/traffic_freeze.gd")
const PlayerGuard := preload("res://tools/smoke_player_guard.gd")
# Ruta y no preload: el rig usa GlobalSignals y compilarlo antes rompe el arranque.
const RIG_PATH := "res://scripts/player/third_person_anim_rig.gd"
const DT := 1.0 / 60.0
const CAR_SITE := Vector3(2700.0, 1.0, 2700.0)  # explanada: nada choca con el coche
const SALTO_MAX := 0.05  # cambio máximo de la mezcla o la postura en un fotograma

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _started := false
var _done := false
var _traffic := TrafficFreeze.new()
var _player: CharacterBody3D = null
var _rig: Node = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool: return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	print("[TP] Rig procedural de tercera persona")
	_player = _tree.get_first_node_in_group("player") as CharacterBody3D
	_rig = _player.get_node_or_null(^"ThirdPersonAnimRig") if _player != null else null
	_check.call(_rig != null and bool(_rig.call("tiene_pose")) and _district.get("_vehicle") == null,
		"el jugador va a pie con el rig de tercera persona sobre su esqueleto")
	if _rig != null:
		_traffic.freeze(_tree)
		var rig: Node = load(RIG_PATH).new()
		_blend(rig)
		_lean(rig)
		_jump(rig)
		_aim(rig)
		rig.free()
		# Refugio en alto, con vida y sin búsqueda: el robo anterior deja agentes activos
		# El robo termina a medio subir a un coche ya borrado: al cancelarse, el juego
		# devolvería al jugador a la calle y lo sacaría del refugio.
		while bool(_player.call("is_boarding")):
			await _tree.physics_frame
		var guard := PlayerGuard.new()
		await guard.shelter(_tree, _player)
		await _ik_after_sprint()
		guard.release()
		await _boarding()
		_traffic.thaw()
	_done = true


## Integra `frames` pasos sintéticos y devuelve el mayor salto de `valor` entre fotogramas.
func _pasos(rig: Node, frames: int, rapidez: float, giro: float, suelo: bool, vel_y: float,
		torsion: float, valor: StringName) -> float:
	var salto := 0.0
	var previo := float(rig.call(valor))
	for _i in frames:
		rig.call("integrar", DT, rapidez, giro, suelo, vel_y, torsion, 0.0)
		var ahora := float(rig.call(valor))
		salto = maxf(salto, absf(ahora - previo))
		previo = ahora
	return salto


func _blend(rig: Node) -> void:
	var salto := _pasos(rig, 60, 1.84, 0.0, true, 0.0, 0.0, &"mezcla")
	var paso := float(rig.call("mezcla"))
	_check.call(salto < SALTO_MAX and absf(paso - 1.0) < 0.05,
		"del reposo al paso la mezcla sube a %.2f sin saltos (%.3f)" % [paso, salto])
	salto = _pasos(rig, 60, 9.0, 0.0, true, 0.0, 0.0, &"mezcla")
	var esprint := float(rig.call("mezcla"))
	_check.call(salto < SALTO_MAX and absf(esprint - 2.0) < 0.05,
		"del paso al esprint la mezcla llega a %.2f sin saltos (%.3f)" % [esprint, salto])
	var minimo := 2.0
	salto = 0.0
	for _i in 6:
		salto = maxf(salto, _pasos(rig, 10, 0.0, 0.0, true, 0.0, 0.0, &"mezcla"))
		minimo = minf(minimo, float(rig.call("mezcla")))
	_check.call(salto < 0.1 and minimo > -0.01 and minimo < 0.05,
		"al parar la mezcla baja a %.3f sin saltos ni rebote (%.3f)" % [minimo, salto])


func _lean(rig: Node) -> void:
	_pasos(rig, 40, 9.0, 2.0, true, 0.0, 0.0, &"alabeo")
	var derecha := rad_to_deg(float(rig.call("alabeo")))
	_pasos(rig, 60, 9.0, -2.0, true, 0.0, 0.0, &"alabeo")
	var izquierda := rad_to_deg(float(rig.call("alabeo")))
	_check.call(derecha > 3.0 and izquierda < -3.0,
		"girar a la carrera alabea la cadera hacia el giro (%.1f° / %.1f°)" % [derecha, izquierda])
	_pasos(rig, 60, 9.0, 0.0, true, 0.0, 0.0, &"alabeo")
	var recta := rad_to_deg(float(rig.call("alabeo")))
	_check.call(absf(recta) < 0.1, "en recta el alabeo vuelve a cero (%.2f°)" % recta)


func _jump(rig: Node) -> void:
	var minimo := float(rig.call("mezcla"))
	for k in 60:
		rig.call("integrar", DT, 9.0, 0.0, false, 5.0 - 9.8 * k * DT, 0.0, 0.0)
		minimo = minf(minimo, float(rig.call("mezcla")))
	var aire := float(rig.call("aire"))
	_check.call(aire > 0.9, "en el aire las piernas se recogen (%.2f)" % aire)
	var pico := 0.0
	for _i in 60:
		rig.call("integrar", DT, 9.0, 0.0, true, 0.0, 0.0, 0.0)
		pico = maxf(pico, float(rig.call("amortiguo")))
		minimo = minf(minimo, float(rig.call("mezcla")))
	var resto := float(rig.call("amortiguo"))
	_check.call(pico > 0.5 and resto < 0.02 and float(rig.call("aire")) < 0.05,
		"al aterrizar cadera y rodillas amortiguan (%.2f) y se recuperan (%.3f)" % [pico, resto])
	_check.call(minimo > 1.9, "el esprint sigue en todo el salto (mezcla mínima %.2f)" % minimo)


func _aim(rig: Node) -> void:
	_pasos(rig, 30, 9.0, 0.0, true, 0.0, 0.8, &"torsion")
	var torso := float(rig.call("torsion"))
	_check.call(absf(torso - 0.8) < 0.05 and float(rig.call("mezcla")) > 1.9,
		"apuntar a la carrera gira el torso al objetivo (%.2f rad) con las piernas en su ciclo" % torso)
	_pasos(rig, 40, 9.0, 0.0, true, 0.0, 3.0, &"torsion")
	var tope := rad_to_deg(float(rig.call("torsion")))
	_pasos(rig, 90, 9.0, 0.0, true, 0.0, 0.0, &"torsion")
	var suelta := rad_to_deg(float(rig.call("torsion")))
	_check.call(tope < 60.01 and tope > 58.0 and absf(suelta) < 0.5,
		"la torsión se limita a %.1f° y vuelve al soltar (%.2f°)" % [tope, suelta])
	rig.call("retroceder", 8.0)
	var pico := 0.0
	var minimo := 0.0
	for _i in 20:
		rig.call("integrar", DT, 9.0, 0.0, true, 0.0, 0.0, 0.0)
		var r := rad_to_deg(float(rig.call("retroceso_brazo")))
		pico = maxf(pico, r)
		minimo = minf(minimo, r)
	var final := rad_to_deg(float(rig.call("retroceso_brazo")))
	_check.call(pico > 6.0 and final < 0.1 * pico and minimo > -0.01,
		"el retroceso del brazo sube a %.1f° y se apaga suave (%.2f°)" % [pico, final])


## Como [106]: el driver en pausa fija la carrera y luego la parada a mano.
func _ik_after_sprint() -> void:
	var driver: Node = _player.get_node_or_null(^"AnimationDriver")
	var ik: Node = driver.get("_ik") if driver != null else null
	_player.velocity = Vector3.ZERO
	for _i in 240:
		if _player.is_on_floor() and not bool(_player.call("is_boarding")):
			break
		await _tree.physics_frame
	if ik == null or not _player.is_on_floor():
		_check.call(false, "el IK de pies está montado y el jugador en el suelo")
		return
	driver.set_physics_process(false)
	var previa := _player.velocity
	ik.call("set_grounded", true)
	_player.velocity = Vector3(0.0, previa.y, -9.0)
	driver.call("_physics_process", DT)
	await _wait(45)
	var corriendo := float(ik.call("influjo_pies"))
	_player.velocity = Vector3(0.0, previa.y, 0.0)
	driver.call("_physics_process", DT)
	await _wait(45)
	var parado := float(ik.call("influjo_pies"))
	_player.velocity = previa
	driver.set_physics_process(true)
	_check.call(corriendo < 0.05 and parado > 0.5 and (ik.call("objetivos_pies") as Array).size() == 2
		and bool(_rig.call("tiene_pose")),
		"tras el esprint el IK de pies vuelve a plantar con el rig activo (%.2f → %.2f)" % [corriendo, parado])


## Entrada y salida reales con un coche quieto: la postura sigue la ventana de VehicleBoarding.
func _boarding() -> void:
	var casa := _player.global_transform
	var car := VehicleBody3D.new()
	car.freeze = true
	_tree.root.add_child(car)
	car.global_position = CAR_SITE
	_player.global_position = CAR_SITE + Vector3(3.0, 0.0, 0.0)
	_player.call("board_vehicle", car)
	var entrada := await _seguir(func(): return bool(_player.get_node(^"VehicleBoarding").call("driving")))
	await _wait(30)
	var sentado := float(_rig.call("postura"))
	_check.call(entrada.x < SALTO_MAX and entrada.y < 1.2 and sentado > 0.9,
		"subir al coche interpola la postura sin saltos (%.3f) en %.2f s (%.2f)" % [entrada.x, entrada.y, sentado])
	_player.call("leave_vehicle", car)
	var salida := await _seguir(func(): return not bool(_player.call("is_boarding")))
	await _wait(30)
	var de_pie := float(_rig.call("postura"))
	_check.call(salida.x < SALTO_MAX and salida.y < 1.1 and de_pie < 0.05,
		"bajar del coche interpola la postura sin saltos (%.3f) en %.2f s" % [salida.x, salida.y])
	var camara := _tree.get_first_node_in_group("camera")
	if camara != null and camara.has_method("set_target"):
		camara.call("set_target", _player, false)
	car.free()
	_player.global_transform = casa
	_player.velocity = Vector3.ZERO


## Sigue la postura hasta que `listo` se cumple: (mayor salto por fotograma, segundos).
func _seguir(listo: Callable) -> Vector2:
	var salto := 0.0
	var previo := float(_rig.call("postura"))
	var tiempo := 0.0
	while tiempo < 3.0 and not bool(listo.call()):
		await _tree.physics_frame
		tiempo += DT
		var ahora := float(_rig.call("postura"))
		salto = maxf(salto, absf(ahora - previo))
		previo = ahora
	return Vector2(salto, tiempo)


func _wait(frames: int) -> void:
	for _i in frames:
		await _tree.physics_frame
