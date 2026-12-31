extends Node
## Puente entre el controlador y el rig visual: velocidad real de marcha,
## apuntado, recarga, salto/aterrizaje, inclinación al correr y girar, y el IK
## de manos y pies. Si el rig no implementa un método, la llamada se ignora sin
## ruido, así el juego sigue funcionando con cajas.

const MouseLook := preload("res://scripts/player/mouse_look.gd")
const CharacterIK := preload("res://scripts/visual/character_ik.gd")
## Por encima de esta velocidad el torso se inclina: es el esprint.
const UMBRAL_CORRER := 6.2
## Por encima de esta velocidad el rig ya encadena un ciclo de zancada (el clip
## de caminar implica 0,92 m/s): los pies dejan de fijarse al suelo.
const UMBRAL_ZANCADA := 1.2
## El impulso de despegue y la recuperación de aterrizaje son gestos cortos.
const IMPULSO_SALTO := 0.12
const RECUPERACION_ATERRIZAJE := 0.18
const INCLINACION_MAX := 5.0
const BALANCEO_MAX := 5.0
## Segundos de giro que equivalen al balanceo máximo (evita el latigazo).
const GIRO_PARA_BALANCEO := 2.8
const Gait := preload("res://scripts/player/locomotion_gait.gd")

var _jugador: CharacterBody3D
var _visual: Node3D
var _ik: Node = null
var _en_aire := false
var _arma_conectada := false
var _inclinacion := 0.0
var _balanceo := 0.0
var _yaw_previo := 0.0
var _fx := preload("res://scripts/player/player_locomotion_fx.gd").new()


func setup(jugador: CharacterBody3D, visual: Node3D) -> void:
	_jugador = jugador
	_visual = visual
	_montar_ik()
	add_child(_fx)
	_fx.setup(jugador, visual)


## El IK solo se monta si el rig visual real está disponible; con cajas, no.
func _montar_ik() -> void:
	if _visual == null or not _visual.has_method(&"has_rig"):
		return
	if not bool(_visual.call("has_rig")):
		return
	_ik = CharacterIK.new()
	_ik.name = "CharacterIK"
	_jugador.add_child(_ik)
	_ik.setup(_jugador, _visual)
	if not bool(_ik.call(&"listo")):
		_ik.queue_free()
		_ik = null


func _ready() -> void:
	_conectar_arma.call_deferred()


## El arma se crea después que este nodo: se busca una vez en el primer fotograma.
func _conectar_arma() -> void:
	if _arma_conectada or _jugador == null or not is_instance_valid(_jugador):
		return
	var arma := _jugador.get_node_or_null(^"WeaponSystem")
	if arma != null and arma.has_signal("reloading"):
		arma.reloading.connect(_on_reloading)
		_arma_conectada = true


func _physics_process(delta: float) -> void:
	if _jugador == null or not is_instance_valid(_jugador):
		return
	if not _arma_conectada:
		_conectar_arma()
	if _en_vehiculo():
		_cancelar_recarga()
	var velocidad := Vector2(_jugador.velocity.x, _jugador.velocity.z).length()
	var en_zancada := velocidad > UMBRAL_ZANCADA
	# El controlador decide si corre (Shift sin apuntar): el rig alterna entre el
	# clip Walk puro del paseo y la tabla Jog→Sprint de la carrera.
	var corriendo := _jugador.has_method(&"sprinting") and bool(_jugador.call(&"sprinting"))
	_rig(&"set_locomotion", _fx.filtrar(velocidad, corriendo, delta), _fx.esprint())
	_rig(&"set_aiming", MouseLook.aiming)
	var en_suelo := _jugador.is_on_floor()
	_actualizar_ik(en_suelo, en_zancada)
	_inclinar(delta)
	if en_suelo and _en_aire:
		_en_aire = false
		_rig(&"set_landing", RECUPERACION_ATERRIZAJE)
	elif not en_suelo and not _en_aire and _cuerpo_activo() \
			and _jugador.velocity.y > 0.5:
		_en_aire = true
		_rig(&"set_jump_impulse", IMPULSO_SALTO)


## IK: manos al volante sentado, agarre si apunta agachado y plantas al suelo.
## Con cualquier zancada el IK de pies se retira: fijar el tobillo rompería el
## ciclo del clip y estiraría las piernas.
func _actualizar_ik(en_suelo: bool, corriendo: bool) -> void:
	if _ik == null:
		return
	var boarding := _jugador.get_node_or_null(^"VehicleBoarding")
	var conduciendo := boarding != null and bool(boarding.call(&"driving"))
	_ik.call(&"set_driving", conduciendo)
	_ik.call(&"set_aiming", MouseLook.aiming)
	_ik.call(&"set_running", corriendo)
	_ik.call(&"set_grounded", en_suelo and not _en_vehiculo() and _cuerpo_activo())


## Inclinación de 5° al esprintar y balanceo de ±5° al girar, suavizados.
func _inclinar(delta: float) -> void:
	if _visual == null or not is_instance_valid(_visual):
		return
	var rapidez := Vector2(_jugador.velocity.x, _jugador.velocity.z).length()
	var avance := 0.0
	if rapidez > UMBRAL_CORRER and not _en_vehiculo():
		avance = deg_to_rad(INCLINACION_MAX) \
			* clampf((rapidez - UMBRAL_CORRER) / GIRO_PARA_BALANCEO, 0.0, 1.0)
	var giro := wrapf(_visual.rotation.y - _yaw_previo, -PI, PI) / maxf(delta, 0.001)
	_yaw_previo = _visual.rotation.y
	var lateral := deg_to_rad(BALANCEO_MAX) * clampf(giro * 0.35, -1.0, 1.0)
	if rapidez < 1.0 or _en_vehiculo():
		lateral = 0.0
	var suave := 1.0 - exp(-Gait.asentamiento(rapidez, _jugador.is_on_floor()) * delta)
	_inclinacion = lerpf(_inclinacion, -avance, suave)
	_balanceo = lerpf(_balanceo, lateral, suave)
	_visual.rotation.x = _inclinacion
	_visual.rotation.z = _balanceo


## La recarga dura exactamente lo que diga weapon_defs; el rig reparte el clip.
func _on_reloading(_indice: int, duracion: float) -> void:
	_rig(&"set_reloading", duracion)


## ¿Hay una entrada al coche en curso o el jugador ya está sentado al volante?
func _en_vehiculo() -> bool:
	var boarding := _jugador.get_node_or_null(^"VehicleBoarding")
	if boarding == null:
		return false
	return bool(boarding.call(&"busy")) or bool(boarding.call(&"driving"))


## Ni nadando ni muerto: en esos estados no hay salto ni plantas que fijar.
func _cuerpo_activo() -> bool:
	if not _jugador.has_method(&"is_swimming"):
		return true
	return not bool(_jugador.call(&"is_swimming")) and not bool(_jugador.call(&"is_dead"))


## Al subir al coche la recarga se pierde: el cargador a medio meter no cuenta.
func _cancelar_recarga() -> void:
	var arma := _jugador.get_node_or_null(^"WeaponSystem")
	if arma != null and bool(arma.get(&"_reloading")):
		arma.set(&"_reloading", false)


func inclinacion() -> float:
	return _inclinacion


func balanceo() -> float:
	return _balanceo


func _rig(metodo: StringName, a = null, b = null) -> void:
	if _visual == null or not is_instance_valid(_visual) or not _visual.has_method(metodo):
		return
	if b != null:
		_visual.call(metodo, a, b)
	else:
		_visual.call(metodo, a)
