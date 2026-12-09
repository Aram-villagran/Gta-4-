extends Node
## Audio del jugador a pie: pasos ligados a la velocidad real, salto,
## aterrizaje, daño recibido y recarga del arma. Se cuelga del Player y se
## configura solo; sin tarjeta de sonido no crea ni reproduce nada.

const EngineSynth := preload("res://scripts/audio/engine_synth.gd")
## Metros recorridos entre pasos según la marcha.
const ZANCADA_CAMINAR := 1.8
const ZANCADA_CORRER := 2.5
const ZANCADA_AGACHADO := 1.3
const UMBRAL_CORRER := 6.2
const UMBRAL_PASO := 0.35
const VELOCIDAD_MAXIMA := 9.0
const CAIDA_MAXIMA := 14.0
## De la cápsula (centro del cuerpo) al suelo.
const PIES_ALTURA := 0.85
const UMBRAL_DANO := 1.0
const SUAVIZADO := 9.0

var _jugador: CharacterBody3D = null
var _stance: Node = null
var _arma_conectada := false
var _activo := false
var _en_aire := false
var _caida := 0.0
var _distancia := 0.0
var _intensidad := 0.0
var _salud := 0.0
var pasos_sincronizados := false ## LocomotionFX los dispara al apoyar cada pie.


func _ready() -> void:
	name = "PlayerAudio"
	if not EngineSynth.is_audio_available():
		set_physics_process(false)
		return
	var padre := get_parent()
	if not padre is CharacterBody3D:
		set_physics_process(false)
		return
	_jugador = padre as CharacterBody3D
	_stance = _jugador.get("_stance") as Node
	_salud = float(_jugador.get("health"))
	_activo = true
	_conectar_arma.call_deferred()


func _physics_process(delta: float) -> void:
	if not _activo or not is_instance_valid(_jugador):
		return
	if not _arma_conectada:
		_conectar_arma()
	_vigilar_dano()
	if not _cuerpo_activo():
		_distancia = ZANCADA_CAMINAR
		_en_aire = false
		_caida = 0.0
		return
	var velocidad := Vector2(_jugador.velocity.x, _jugador.velocity.z).length()
	_intensidad = lerpf(_intensidad,
		clampf(velocidad / VELOCIDAD_MAXIMA, 0.0, 1.0),
		1.0 - exp(-SUAVIZADO * delta))
	_actualizar_aire()
	_actualizar_pasos(velocidad, delta)


## El arma se construye después que este nodo: se busca hasta encontrarla.
func _conectar_arma() -> void:
	if _arma_conectada or not is_instance_valid(_jugador):
		return
	var arma := _jugador.get_node_or_null("WeaponSystem")
	if arma != null and arma.has_signal("reloading"):
		arma.reloading.connect(_al_recargar)
		_arma_conectada = true


## Golpe seco al bajar la salud, sea por bala, explosión o caída.
func _vigilar_dano() -> void:
	var salud := float(_jugador.get("health"))
	if salud < _salud - UMBRAL_DANO:
		SfxManager.play_hurt(_jugador.global_position)
	_salud = salud


func _al_recargar(_indice: int, _duracion: float) -> void:
	if _activo and _cuerpo_activo():
		SfxManager.play_reload(_jugador.global_position)


## Cada paso se cobra por distancia recorrida: la cadencia sale de la
## velocidad real y no de un temporizador fijo.
func _actualizar_pasos(velocidad: float, delta: float) -> void:
	var zancada := _zancada(velocidad)
	if not _jugador.is_on_floor() or velocidad < UMBRAL_PASO or pasos_sincronizados:
		_distancia = zancada
		return
	_distancia += velocidad * delta
	if _distancia >= zancada:
		_distancia -= zancada
		SfxManager.play_footstep(_tipo_paso(velocidad), _pies(), _intensidad)


## Salto al despegar y aterrizaje al tocar suelo, con golpe según la caída.
func _actualizar_aire() -> void:
	if _jugador.is_on_floor():
		if _en_aire:
			SfxManager.play_land(_pies(), clampf(_caida / CAIDA_MAXIMA, 0.15, 1.0))
			_en_aire = false
			_distancia = 0.0
		_caida = 0.0
		return
	_caida = maxf(_caida, -_jugador.velocity.y)
	if not _en_aire:
		if _jugador.velocity.y > 0.5:
			SfxManager.play_jump(_pies())
		_en_aire = true


func _zancada(velocidad: float) -> float:
	if _agachado():
		return ZANCADA_AGACHADO
	return ZANCADA_CORRER if velocidad > UMBRAL_CORRER else ZANCADA_CAMINAR


func _tipo_paso(velocidad: float) -> String:
	if _agachado():
		return "crouch"
	return "run" if velocidad > UMBRAL_CORRER else "walk"


## La cobertura de C y el agachado de Ctrl comparten un paso bajo y suave.
func _agachado() -> bool:
	if not is_instance_valid(_jugador):
		return false
	if bool(_jugador.call("is_in_cover")):
		return true
	return _stance != null and is_instance_valid(_stance) \
		and bool(_stance.call("crouching"))


func _cuerpo_activo() -> bool:
	if not bool(_jugador.get("active")) or GlobalSignals.ui_blocking:
		return false
	if bool(_jugador.call("is_dead")) or bool(_jugador.call("is_swimming")):
		return false
	var boarding := _jugador.get_node_or_null("VehicleBoarding")
	if boarding == null:
		return true
	return not bool(boarding.call("busy")) and not bool(boarding.call("driving"))


## Los pasos suenan en el suelo, no en el centro de la cápsula.
func _pies() -> Vector3:
	return _jugador.global_position - Vector3.UP * PIES_ALTURA
