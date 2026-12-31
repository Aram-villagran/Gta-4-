extends Node3D
## Subida y bajada del coche: lleva al cuerpo desde el suelo hasta el asiento
## (y al revés) con interpolación suave, sin cambiar la visibilidad de golpe.
## La cámara y el estado de conducción los fija game_manager, aquí solo se
## mueve el personaje y se avisa al rig visual para que acompañe con un clip.

const DURACION_ENTRADA := 1.05
const DURACION_SALIDA := 0.95
## Por encima de esta rapidez la transición se resuelve sin animación.
const VELOCIDAD_MAXIMA := 2.0
## Fracción del tiempo que se dedica a caminar hasta la puerta.
const FASE_PUERTA := 0.62
const ASIENTO := Vector3(-0.37, 0.40, 0.18)
## Del origen del personaje a la coronilla sentado, con holgura.
const CABEZA := 0.55
## Techo del sedán propio, que no lleva la carrocería curva.
const TECHO := 0.55
const PUERTA := Vector3(-1.42, 0.05, 0.35)
const SUELO := Vector3(-1.58, 0.05, 0.42)
## Solo el suelo estático del mundo, jugador y coche se excluyen por RID.
const MASCARA_SUELO := 1
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")

var _jugador: CharacterBody3D
var _visual: Node3D
var _vehiculo: VehicleBody3D = null
var _entrando := false
var _saliendo := false
var _t := 0.0
var _duracion := 0.0
var _origen := Vector3.ZERO
var _origen_yaw := 0.0
var _yaw_coche := 0.0
var _puerta := Vector3.ZERO
var _asiento := Vector3.ZERO
var _suelo := Vector3.ZERO
var _salud_inicial := -1.0
var _conduciendo := false
var _asiento_local := Vector3.ZERO
## Lado de la puerta: 1 = conductor (izquierda), -1 = derecha si aquella está tapada.
var _lado := 1.0


func setup(jugador: CharacterBody3D, visual: Node3D) -> void:
	_jugador = jugador
	_visual = visual


## Lado por el que entró o salió por última vez (1 izquierda, -1 derecha).
func exit_side() -> float:
	return _lado


## El jugador deja el coche sin animación (eyección, explosión, muerte): se
## olvida el asiento para que _seguir_asiento() no lo devuelva al coche.
func cancel_driving() -> void:
	_conduciendo = false
	_entrando = false
	_saliendo = false
	_vehiculo = null
	_rig("set_driving", false)


func busy() -> bool:
	return _entrando or _saliendo


func driving() -> bool:
	return _conduciendo


## Entrada: camina hasta la puerta, se sienta y el cuerpo se oculta al acabar.
func board(vehicle) -> void:
	if _jugador == null or busy() or not is_instance_valid(vehicle):
		return
	if not (vehicle is VehicleBody3D):
		return
	_vehiculo = vehicle as VehicleBody3D
	var rapidez := Vector2(_vehiculo.linear_velocity.x, _vehiculo.linear_velocity.z).length()
	_lado = 1.0
	_preparar_puntos()
	_origen = _jugador.global_position
	_origen_yaw = _jugador.rotation.y
	_salud_inicial = _salud()
	_yaw_coche = _vehiculo.global_rotation.y
	_jugador.velocity = Vector3.ZERO
	_jugador.active = false
	_jugador.set_collision_enabled(false)
	_entrando = true
	_t = 0.0
	_duracion = DURACION_ENTRADA
	if rapidez > VELOCIDAD_MAXIMA:
		_finalizar_entrada()
		return
	_rig("play_state", "enter_car")


## Salida: del asiento a la puerta y al suelo, mirando en el sentido del coche.
func leave(vehicle) -> void:
	if _jugador == null or busy() or not is_instance_valid(vehicle):
		return
	if not (vehicle is VehicleBody3D):
		return
	_vehiculo = vehicle as VehicleBody3D
	_lado = VehicleAccess.exit_side(_vehiculo, _jugador)
	_preparar_puntos()
	_conduciendo = false
	var rapidez := Vector2(_vehiculo.linear_velocity.x, _vehiculo.linear_velocity.z).length()
	_jugador.visible = true
	_jugador.active = false
	_jugador.set_collision_enabled(false)
	_jugador.global_position = _asiento
	_jugador.rotation.y = _vehiculo.global_rotation.y
	_jugador.velocity = Vector3.ZERO
	_origen = _asiento
	_origen_yaw = _jugador.rotation.y
	_saliendo = true
	_t = 0.0
	_duracion = DURACION_SALIDA
	if rapidez > VELOCIDAD_MAXIMA:
		_finalizar_salida()
		return
	_rig("play_state", "exit_car")


func _physics_process(delta: float) -> void:
	if _conduciendo:
		_seguir_asiento()
		return
	if not busy():
		return
	_t += delta
	var p := clampf(_t / _duracion, 0.0, 1.0)
	if _entrando:
		if _debe_cancelar():
			_finalizar_entrada()
			return
		if p < FASE_PUERTA:
			var f := _suave(p / FASE_PUERTA)
			_jugador.global_position = _origen.lerp(_puerta, f)
			_jugador.rotation.y = lerp_angle(_origen_yaw, _yaw_puerta(), f)
		else:
			var f := _suave((p - FASE_PUERTA) / (1.0 - FASE_PUERTA))
			_jugador.global_position = _puerta.lerp(_asiento, f)
			_jugador.rotation.y = lerp_angle(_yaw_puerta(), _yaw_coche, f)
		if p >= 1.0:
			_finalizar_entrada()
		return
	if p < 0.55:
		var f := _suave(p / 0.55)
		_jugador.global_position = _origen.lerp(_puerta, f)
		_jugador.rotation.y = lerp_angle(_origen_yaw, _yaw_puerta(), f)
	else:
		var f := _suave((p - 0.55) / 0.45)
		_jugador.global_position = _puerta.lerp(_suelo, f)
		_jugador.rotation.y = lerp_angle(_yaw_puerta(), _yaw_coche, f)
	if p >= 1.0:
		_finalizar_salida()


## El coche arranca o recibe un golpe mientras se sube: se corta la animación.
func _debe_cancelar() -> bool:
	if _vehiculo == null or not is_instance_valid(_vehiculo):
		return true
	var rapidez := Vector2(_vehiculo.linear_velocity.x, _vehiculo.linear_velocity.z).length()
	if rapidez > VELOCIDAD_MAXIMA:
		return true
	return _salud_inicial >= 0.0 and _salud() < _salud_inicial


func _finalizar_entrada() -> void:
	_entrando = false
	if _vehiculo == null or not is_instance_valid(_vehiculo):
		_jugador.global_position = _origen
		_jugador.rotation.y = _origen_yaw
		_jugador.active = true
		_jugador.set_collision_enabled(true)
		return
	_jugador.global_position = _asiento
	_jugador.rotation.y = _yaw_coche
	_jugador.velocity = Vector3.ZERO
	_conduciendo = true
	# Con un rig real el conductor se queda sentado y visible dentro del coche.
	_jugador.visible = _visual != null and _visual.has_method("set_driving")
	_rig("set_driving", true)
	_rig("play_state", "drive")
	# La cámara pasa al coche cuando el cuerpo ya está sentado, sin saltos.
	var camara := get_tree().get_first_node_in_group("camera")
	if camara != null and camara.has_method("set_target"):
		camara.call("set_target", _vehiculo, true)


func _finalizar_salida() -> void:
	_saliendo = false
	_jugador.global_position = _suelo
	_jugador.rotation.y = _yaw_coche
	_jugador.velocity = Vector3.ZERO
	_jugador.active = true
	_jugador.set_collision_enabled(true)
	_rig("set_driving", false)
	_rig("play_state", "idle")
	_vehiculo = null


func _preparar_puntos() -> void:
	var base := _vehiculo.global_transform.basis
	var puerta := Vector3(PUERTA.x * _lado, PUERTA.y, PUERTA.z)
	var suelo := Vector3(SUELO.x * _lado, SUELO.y, SUELO.z)
	_puerta = _vehiculo.global_position + base * puerta + Vector3.UP * _altura_suelo(
		_vehiculo.global_position + base * puerta)
	_asiento = _vehiculo.global_position + base * Vector3(ASIENTO.x, _altura_asiento(), ASIENTO.z) + Vector3.UP * _altura_suelo(
		_vehiculo.global_position + base * Vector3(ASIENTO.x, 0.0, ASIENTO.z))
	_suelo = _vehiculo.global_position + base * suelo + Vector3.UP * _altura_suelo(
		_vehiculo.global_position + base * suelo)
	_asiento_local = _vehiculo.to_local(_asiento)


## Baja el asiento en los coches de techo bajo para que la cabeza quede dentro.
func _altura_asiento() -> float:
	var chapa := _vehiculo.get_node_or_null(NodePath(BezierCarBody.NODE_NAME)) as MeshInstance3D
	var techo := TECHO if chapa == null else (chapa.transform * chapa.get_aabb()).end.y
	return minf(ASIENTO.y, techo - CABEZA)


## Mientras conduce, el cuerpo (y su rig) siguen pegados al asiento del coche.
func _seguir_asiento() -> void:
	if _vehiculo == null or not is_instance_valid(_vehiculo):
		_conduciendo = false
		return
	_jugador.global_position = _vehiculo.to_global(_asiento_local)
	_jugador.rotation.y = _vehiculo.global_rotation.y


## Altura del suelo bajo un punto, para no dejar al jugador flotando ni hundido.
func _altura_suelo(punto: Vector3) -> float:
	var espacio := get_world_3d().direct_space_state if is_inside_tree() else null
	if espacio == null:
		return 0.02
	var consulta := PhysicsRayQueryParameters3D.create(
		punto + Vector3.UP * 1.5, punto - Vector3.UP * 2.0, MASCARA_SUELO)
	consulta.exclude = [_jugador.get_rid(), _vehiculo.get_rid()]
	var golpe := espacio.intersect_ray(consulta)
	if golpe.is_empty():
		return 0.02
	return maxf(0.02, float(golpe["position"].y) - punto.y)


func _yaw_puerta() -> float:
	var hacia := _vehiculo.global_position - _puerta
	hacia.y = 0.0
	return atan2(-hacia.x, -hacia.z)


func _salud() -> float:
	if _vehiculo == null or not is_instance_valid(_vehiculo):
		return -1.0
	var salud := _vehiculo.get_node_or_null("VehicleHealth")
	if salud == null or salud.get("health") == null:
		return -1.0
	return float(salud.get("health"))


func _rig(metodo: String, valor) -> void:
	if _visual != null and is_instance_valid(_visual) and _visual.has_method(metodo):
		_visual.call(metodo, valor)


func _suave(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
