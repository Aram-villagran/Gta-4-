extends Node
## Remate de la locomoción del jugador: inclinación del torso al girar a la
## carrera, rapidez amortiguada con histéresis de esprint para la mezcla del rig,
## retroceso de cada disparo en columna, brazo y mano, y pasos ligados al apoyo
## real de cada pie. Cuelga del AnimationDriver. Sin rig (cajas), al volante,
## nadando o muerto se queda quieto sin errores.

const EngineSynth := preload("res://scripts/audio/engine_synth.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")
## El torso alcanza la inclinación plena a la rapidez del esprint.
const RAPIDEZ_PLENA := 9.0
const INCLINACION_MAX := 12.0
## Aceleración lateral (giro × rapidez, m/s²) que equivale a la inclinación plena.
const ACELERACION_PLENA := 8.0
const OMEGA_INCLINACION := 9.0
const OMEGA_RAPIDEZ := 9.0
## Con ω = 30 el golpe toca techo a los 33 ms y a los 0,2 s queda en un 4 %.
const OMEGA_RETROCESO := 30.0
## Por debajo de esta rapidez filtrada el esprint suelta: el rig baja
## Sprint → Jog → Walk por su tabla en vez de saltar de golpe al paseo.
const UMBRAL_SALE := 2.2
## Cabeceo pico en grados por arma (índice de weapon_defs): pistola < rifle < cohete.
const RETROCESO := [3.5, 5.0, 9.0, 7.0, 7.0, 1.5, 1.5, 3.0]
const RETROCESO_TOPE := 14.0
## El pie se arma al subir sobre su altura de reposo y suena al volver a apoyar.
const PIE_ARMA := 0.09
const PIE_APOYA := 0.04
const REFRACTARIO_PIE := 0.18
const Gait := preload("res://scripts/player/locomotion_gait.gd")
const UMBRAL_PASO := 0.35


## Muelle críticamente amortiguado y exacto: desde el reposo no sobreoscila.
class Resorte extends RefCounted:
	var x := 0.0
	var v := 0.0

	func paso(objetivo: float, omega: float, dt: float) -> float:
		var caida := exp(-omega * dt)
		var dx := x - objetivo
		var t := (v + omega * dx) * dt
		v = (v - omega * t) * caida
		x = objetivo + (dx + t) * caida
		return x


## Modificador tras la animación y antes del IK (que así recoloca el agarre):
## reparte la inclinación por la columna y suma el retroceso a columna alta,
## brazo y mano derechos. Los ejes van en espacio del esqueleto.
class Retoque extends SkeletonModifier3D:
	var balanceo := 0.0
	var cabeceo := 0.0
	var torsion := -0.35
	var eje_balanceo := Vector3.BACK
	var eje_cabeceo := Vector3.RIGHT
	var eje_giro := Vector3.UP
	## spine_01, spine_02, spine_03, upperarm_r, hand_r (-1 si falta).
	var huesos := PackedInt32Array([-1, -1, -1, -1, -1])

	func _process_modification_with_delta(_delta: float) -> void:
		var s := get_skeleton()
		if s == null:
			return
		# De la hoja a la raíz: cada hueso lee su pose global antes de que su
		# padre gire, y los hijos ya retocados heredan el giro del padre.
		if absf(cabeceo) > 0.0005:
			_girar(s, huesos[4], eje_cabeceo, cabeceo * 0.6)
			_girar(s, huesos[3], eje_cabeceo, cabeceo * 0.5)
			_girar(s, huesos[2], eje_giro, cabeceo * torsion)
			_girar(s, huesos[2], eje_cabeceo, cabeceo)
		if absf(balanceo) > 0.0005:
			for k in 3:
				_girar(s, huesos[2 - k], eje_balanceo, balanceo / 3.0)

	static func _girar(s: Skeleton3D, hueso: int, eje: Vector3, angulo: float) -> void:
		if hueso < 0:
			return
		var global := s.get_bone_global_pose(hueso).basis.get_rotation_quaternion()
		s.set_bone_pose_rotation(hueso, s.get_bone_pose_rotation(hueso) \
			* Quaternion((global.inverse() * eje).normalized(), angulo))


var _jugador: CharacterBody3D = null
var _visual: Node3D = null
var _esqueleto: Skeleton3D = null
var _retoque: Retoque = null
var _audio: Node = null
var _subida: Node = null
var _audio_ok := false
var _rapidez := Resorte.new()
var _inclinacion := Resorte.new()
var _retroceso := Resorte.new()
var _esprint := false
var _yaw_previo := 0.0
var _pies := PackedInt32Array([-1, -1])
var _reposo := PackedFloat32Array([0.0, 0.0])
var _espera := PackedFloat32Array([0.0, 0.0])
var _armados := 0
var _espera_paso := 0.0
var _aire := 0.0
var _sincroniza := false
var _pasos := 0


func setup(jugador: CharacterBody3D, visual: Node3D) -> void:
	name = "LocomotionFX"
	_jugador = jugador
	_visual = visual
	_audio_ok = EngineSynth.is_audio_available()
	if not GlobalSignals.shots_fired.is_connected(_al_disparar):
		GlobalSignals.shots_fired.connect(_al_disparar)
	if visual == null or not visual.has_method("has_rig") or not bool(visual.call("has_rig")):
		return
	_yaw_previo = _yaw()
	_esqueleto = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if _esqueleto == null:
		return
	_retoque = Retoque.new()
	_retoque.name = "RetoqueLocomocion"
	var nombres := ["spine_01", "spine_02", "spine_03", "upperarm_r", "hand_r"]
	for k in nombres.size():
		_retoque.huesos[k] = _esqueleto.find_bone(nombres[k])
	# Ejes del Visual (frente -Z, derecha +X) llevados al espacio del esqueleto.
	var relativo := (visual.global_transform.affine_inverse() \
		* _esqueleto.global_transform).basis.orthonormalized().inverse()
	_retoque.eje_balanceo = (relativo * Vector3.BACK).normalized()
	_retoque.eje_cabeceo = (relativo * Vector3.RIGHT).normalized()
	_retoque.eje_giro = (relativo * Vector3.UP).normalized()
	_esqueleto.add_child(_retoque)
	_esqueleto.move_child(_retoque, 0)
	for k in 2:
		_pies[k] = _esqueleto.find_bone(["foot_l", "foot_r"][k])
		if _pies[k] >= 0:
			_reposo[k] = _esqueleto.get_bone_global_rest(_pies[k]).origin.y


## Rapidez amortiguada para la mezcla del rig; actualiza también el esprint.
func filtrar(velocidad: float, corriendo: bool, delta: float) -> float:
	_rapidez.x = maxf(_rapidez.paso(velocidad, OMEGA_RAPIDEZ, maxf(delta, 0.0)), 0.0)
	_esprint = corriendo or (_esprint and _rapidez.x > UMBRAL_SALE)
	return _rapidez.x


## Esprint con histéresis: entra al instante y sale al bajar de UMBRAL_SALE.
func esprint() -> bool: return _esprint
func rapidez() -> float: return _rapidez.x
func inclinacion_torso() -> float: return _inclinacion.x
func retroceso() -> float: return _retroceso.x
func pasos_detectados() -> int: return _pasos
func sincronizando() -> bool: return _sincroniza


func _physics_process(delta: float) -> void:
	if _jugador == null or not is_instance_valid(_jugador) or delta <= 0.0:
		return
	var a_pie := _a_pie()
	var velocidad := Vector2(_jugador.velocity.x, _jugador.velocity.z).length()
	_inclinar(delta, velocidad, a_pie)
	_retroceso.paso(0.0, OMEGA_RETROCESO, delta)
	_retroceso.x = clampf(_retroceso.x, -deg_to_rad(RETROCESO_TOPE), deg_to_rad(RETROCESO_TOPE))
	if not a_pie:
		_retroceso.x = 0.0
		_retroceso.v = 0.0
	if _retoque != null:
		_retoque.balanceo = _inclinacion.x
		_retoque.cabeceo = _retroceso.x
	_seguir_pasos(delta, velocidad, a_pie)


## Inclinación hacia el interior de la curva: giro real del Visual × rapidez.
func _inclinar(delta: float, velocidad: float, a_pie: bool) -> void:
	var yaw := _yaw()
	var giro := wrapf(yaw - _yaw_previo, -PI, PI) / delta
	_yaw_previo = yaw
	var objetivo := 0.0
	if a_pie and velocidad > 1.0 and _retoque != null:
		objetivo = deg_to_rad(INCLINACION_MAX) \
			* clampf(giro * velocidad / ACELERACION_PLENA, -1.0, 1.0) \
			* clampf(velocidad / RAPIDEZ_PLENA, 0.0, 1.0)
	_inclinacion.paso(objetivo, OMEGA_INCLINACION, delta)


## Rumbo global del Visual: el cuerpo gira con el ratón y el Visual hacia la marcha.
func _yaw() -> float:
	if _visual == null or not is_instance_valid(_visual):
		return 0.0
	var z := _visual.global_basis.z
	return atan2(z.x, z.z)


## Golpe corto al disparar a pie con arma en mano o apuntando.
func _al_disparar(posicion: Vector3, arma: int) -> void:
	if _retoque == null or not _a_pie() \
			or posicion.distance_squared_to(_jugador.global_position) > 0.25:
		return
	var sistema := _jugador.get_node_or_null(^"WeaponSystem")
	if sistema != null and not bool(sistema.call(&"is_armed")) and not MouseLook.aiming:
		return
	var pico := deg_to_rad(float(RETROCESO[clampi(arma, 0, RETROCESO.size() - 1)]))
	_retroceso.v += pico * OMEGA_RETROCESO * exp(1.0)


## Pasos al apoyar cada pie mientras corre el árbol de locomoción; si no, los
## devuelve al cómputo por distancia de PlayerAudio.
func _seguir_pasos(delta: float, velocidad: float, a_pie: bool) -> void:
	_espera_paso = maxf(_espera_paso - delta, _aterrizaje(delta))
	_espera[0] = maxf(_espera[0] - delta, 0.0)
	_espera[1] = maxf(_espera[1] - delta, 0.0)
	var vale: bool = _esqueleto != null and _pies[0] >= 0 and _pies[1] >= 0 and a_pie \
		and bool(_jugador.get(&"active")) and not GlobalSignals.ui_blocking \
		and _visual.call(&"current_action") == ""
	_sincronizar(vale)
	if not vale:
		_armados = 0
		return
	var apoya := _jugador.is_on_floor() and maxf(velocidad, _rapidez.x) > UMBRAL_PASO
	for k in 2:
		var alto := _esqueleto.get_bone_global_pose(_pies[k]).origin.y - _reposo[k]
		if alto > PIE_ARMA:
			_armados |= 1 << k
		elif (_armados & (1 << k)) != 0 and alto < PIE_APOYA and _espera[k] <= 0.0:
			_armados &= ~(1 << k)
			if apoya and _espera_paso <= 0.0:
				_pisar(k, velocidad)


## Cuenta el tiempo en el aire; al tocar suelo tras un salto real devuelve el
## silencio que deja sonar solo el aterrizaje de PlayerAudio.
func _aterrizaje(delta: float) -> float:
	if not _jugador.is_on_floor():
		_aire += delta
		return 0.0
	var silencio := Gait.silencio_tras_aire(_aire)
	_aire = 0.0
	return silencio


func _pisar(k: int, velocidad: float) -> void:
	_espera[k] = REFRACTARIO_PIE
	_espera_paso = Gait.hueco_paso(velocidad)
	_pasos += 1
	if not _sincroniza:
		return
	var punto := _esqueleto.global_transform * _esqueleto.get_bone_global_pose(_pies[k]).origin
	SfxManager.play_footstep(String(_audio.call(&"_tipo_paso", velocidad)), punto,
		float(_audio.get(&"_intensidad")))


## Toma o suelta los pasos de PlayerAudio; al soltarlos reinicia su zancada para
## que no suene un paso doble justo después del último apoyo.
func _sincronizar(vale: bool) -> void:
	if vale and _audio_ok and _audio == null:
		_audio = _jugador.get_node_or_null(^"PlayerAudio")
	var sincroniza := vale and _audio_ok and _audio != null and is_instance_valid(_audio)
	if sincroniza == _sincroniza:
		return
	_sincroniza = sincroniza
	if _audio == null or not is_instance_valid(_audio):
		return
	_audio.set(&"pasos_sincronizados", sincroniza)
	if sincroniza:
		_armados = 0
	else:
		_audio.set(&"_distancia", 0.0)


## Ni al volante ni subiendo, ni nadando ni muerto.
func _a_pie() -> bool:
	if _jugador == null or not is_instance_valid(_jugador):
		return false
	if _jugador.has_method(&"is_dead") and (bool(_jugador.call(&"is_dead")) \
			or bool(_jugador.call(&"is_swimming"))):
		return false
	if _subida == null:
		_subida = _jugador.get_node_or_null(^"VehicleBoarding")
	if _subida == null:
		return true
	return not bool(_subida.call(&"busy")) and not bool(_subida.call(&"driving"))
