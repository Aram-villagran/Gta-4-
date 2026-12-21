extends Node
## Rig procedural de tercera persona con muelles críticos (sin saltos): mezcla
## reposo-paso-esprint que adelanta el pecho, alabeo de cadera al girar, aire y
## amortiguado al aterrizar, torso hacia donde apunta el cuerpo, retroceso del
## antebrazo y agachado al subir o bajar del coche. Sin rig solo calcula valores.

const Fx := preload("res://scripts/player/player_locomotion_fx.gd")
const MouseLook := preload("res://scripts/player/mouse_look.gd")
const PASO := 1.84
const ESPRINT := 9.0
const OMEGA_MEZCLA := 6.0
const OMEGA_ALABEO := 8.0
const OMEGA_AIRE := 10.0
const OMEGA_AMORTIGUO := 12.0
const OMEGA_TORSION := 10.0
const OMEGA_RETROCESO := 25.0
const OMEGA_POSTURA := 14.0
const ALABEO_MAX := 4.0
const PECHO_MAX := 6.0
const TORSION_MAX := 60.0
const RETROCESO_BRAZO := 8.0
const ACELERACION_PLENA := 8.0
## Tiempo en el aire antes de recoger las piernas: un bordillo no las dobla.
const AIRE_MIN := 0.06
## Caída (m/s) que da el amortiguado pleno al tocar suelo.
const CAIDA_PLENA := 6.0
const TRAS_DISPARO := 0.5


## Aplica las poses antes del retoque de locomoción y del IK.
class Pose extends SkeletonModifier3D:
	var pecho := 0.0
	var alabeo := 0.0
	var aire := 0.0
	var amortiguo := 0.0
	var torsion := 0.0
	var retroceso := 0.0
	var agachado := 0.0
	var eje_frente := Vector3.BACK
	var eje_lado := Vector3.RIGHT
	var eje_giro := Vector3.UP
	var arriba := Vector3.UP
	## pelvis, spine_01, spine_02, spine_03, thigh_l, thigh_r, calf_l, calf_r, lowerarm_r.
	var huesos := PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1, -1])

	func _process_modification_with_delta(_delta: float) -> void:
		var s := get_skeleton()
		if s == null:
			return
		# De la hoja a la raíz, como el retoque: cada hueso lee su pose global antes de que gire su padre.
		Fx.Retoque._girar(s, huesos[8], eje_lado, retroceso)
		var rodilla := deg_to_rad(40.0) * aire + deg_to_rad(25.0) * amortiguo
		var muslo := deg_to_rad(30.0) * aire + deg_to_rad(14.0) * amortiguo
		for k in 2:
			Fx.Retoque._girar(s, huesos[6 + k], eje_lado, rodilla)
			Fx.Retoque._girar(s, huesos[4 + k], eje_lado, -muslo)
		var cabeceo := pecho + deg_to_rad(14.0) * agachado
		for k in 3:
			Fx.Retoque._girar(s, huesos[3 - k], eje_giro, torsion / 3.0)
			Fx.Retoque._girar(s, huesos[3 - k], eje_lado, cabeceo / 3.0)
		Fx.Retoque._girar(s, huesos[0], eje_frente, alabeo)
		_bajar(s, 0.05 * amortiguo + 0.07 * agachado)

	## Baja la pelvis en espacio del padre: el resto del cuerpo la sigue.
	func _bajar(s: Skeleton3D, metros: float) -> void:
		var p := huesos[0]
		if p < 0 or metros < 0.0005:
			return
		var padre := s.get_bone_parent(p)
		var base := s.get_bone_global_pose(padre).basis if padre >= 0 else Basis.IDENTITY
		s.set_bone_pose_position(p, s.get_bone_pose_position(p) + base.inverse() * (arriba * -metros))


var _jugador: CharacterBody3D = null
var _visual: Node3D = null
var _subida: Node = null
var _pose: Pose = null
var _mezcla := Fx.Resorte.new()
var _alabeo := Fx.Resorte.new()
var _aire := Fx.Resorte.new()
var _amortiguo := Fx.Resorte.new()
var _torsion := Fx.Resorte.new()
var _retroceso := Fx.Resorte.new()
var _postura := Fx.Resorte.new()
var _yaw_previo := 0.0
var _en_aire := 0.0
var _caida := 0.0
var _tras_disparo := 0.0


func setup(jugador: CharacterBody3D, visual: Node3D) -> void:
	name = "ThirdPersonAnimRig"
	_jugador = jugador
	_visual = visual
	_subida = jugador.get_node_or_null(^"VehicleBoarding")
	_yaw_previo = _yaw(visual)
	if not GlobalSignals.shots_fired.is_connected(_al_disparar):
		GlobalSignals.shots_fired.connect(_al_disparar)
	if visual == null or not visual.has_method("has_rig") or not bool(visual.call("has_rig")):
		return
	var esqueleto := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if esqueleto == null:
		return
	_pose = Pose.new()
	_pose.name = "PoseTerceraPersona"
	var nombres := ["pelvis", "spine_01", "spine_02", "spine_03", "thigh_l", "thigh_r",
		"calf_l", "calf_r", "lowerarm_r"]
	for k in nombres.size():
		_pose.huesos[k] = esqueleto.find_bone(nombres[k])
	# Ejes del Visual llevados al esqueleto; "arriba" conserva la escala para medir en metros.
	var relativo := (visual.global_transform.affine_inverse() * esqueleto.global_transform).basis
	var giro := relativo.orthonormalized().inverse()
	_pose.eje_frente = (giro * Vector3.BACK).normalized()
	_pose.eje_lado = (giro * Vector3.RIGHT).normalized()
	_pose.eje_giro = (giro * Vector3.UP).normalized()
	_pose.arriba = relativo.inverse() * Vector3.UP
	esqueleto.add_child(_pose)
	esqueleto.move_child(_pose, 0)


func mezcla() -> float: return _mezcla.x
func alabeo() -> float: return _alabeo.x
func aire() -> float: return _aire.x
func amortiguo() -> float: return _amortiguo.x
func torsion() -> float: return _torsion.x
func retroceso_brazo() -> float: return _retroceso.x
func postura() -> float: return _postura.x
func tiene_pose() -> bool: return _pose != null


## Mezcla 0 en reposo, 1 al paso y 2 al esprint, lineal por tramos.
static func mezcla_de(rapidez: float) -> float:
	if rapidez <= PASO:
		return maxf(rapidez, 0.0) / PASO
	return minf(1.0 + (rapidez - PASO) / (ESPRINT - PASO), 2.0)


## Golpe del arma en el antebrazo: sube en ~40 ms y se apaga solo.
func retroceder(grados: float = RETROCESO_BRAZO) -> void:
	_retroceso.v += deg_to_rad(grados) * OMEGA_RETROCESO * exp(1.0)
	_tras_disparo = TRAS_DISPARO


## Un paso del rig con entradas explícitas (las pruebas lo llaman directo):
## giro en rad/s del rumbo, torsión objetivo en rad y postura de subida 0..1.
func integrar(delta: float, rapidez: float, giro: float, en_suelo: bool, vel_y: float,
		torsion_objetivo: float, subida: float) -> void:
	if delta <= 0.0:
		return
	_mezcla.paso(mezcla_de(rapidez), OMEGA_MEZCLA, delta)
	var objetivo := 0.0
	if en_suelo and rapidez > 1.0:
		objetivo = deg_to_rad(ALABEO_MAX) * clampf(giro * rapidez / ACELERACION_PLENA, -1.0, 1.0) \
			* clampf(rapidez / ESPRINT, 0.0, 1.0)
	_alabeo.paso(objetivo, OMEGA_ALABEO, delta)
	_integrar_salto(delta, en_suelo, vel_y)
	var tope := deg_to_rad(TORSION_MAX)
	_torsion.paso(clampf(torsion_objetivo, -tope, tope), OMEGA_TORSION, delta)
	_retroceso.paso(0.0, OMEGA_RETROCESO, delta)
	_postura.paso(clampf(subida, 0.0, 1.0), OMEGA_POSTURA, delta)
	_tras_disparo = maxf(_tras_disparo - delta, 0.0)
	_volcar()


## Piernas recogidas en el aire; al tocar suelo, golpe al amortiguado según la caída.
func _integrar_salto(delta: float, en_suelo: bool, vel_y: float) -> void:
	if en_suelo:
		if _en_aire > AIRE_MIN:
			var pico := clampf(_caida / CAIDA_PLENA, 0.25, 1.0)
			_amortiguo.v += pico * OMEGA_AMORTIGUO * exp(1.0)
		_en_aire = 0.0
		_caida = 0.0
	else:
		_en_aire += delta
		_caida = maxf(_caida, -vel_y)
	_aire.paso(1.0 if _en_aire > AIRE_MIN else 0.0, OMEGA_AIRE, delta)
	_amortiguo.paso(0.0, OMEGA_AMORTIGUO, delta)


func _volcar() -> void:
	if _pose == null:
		return
	_pose.pecho = deg_to_rad(PECHO_MAX) * maxf(_mezcla.x - 0.5, 0.0) / 1.5
	_pose.alabeo = _alabeo.x
	_pose.aire = _aire.x
	_pose.amortiguo = _amortiguo.x
	_pose.torsion = _torsion.x
	_pose.retroceso = _retroceso.x
	_pose.agachado = sin(PI * clampf(_postura.x, 0.0, 1.0))


## Recoge el estado real del jugador; corre también mientras sube al coche,
## cuando el controlador ya no procesa.
func _physics_process(delta: float) -> void:
	if _jugador == null or not is_instance_valid(_jugador) or delta <= 0.0:
		return
	var yaw := _yaw(_visual)
	var giro := wrapf(yaw - _yaw_previo, -PI, PI) / delta
	_yaw_previo = yaw
	var subida := _fase_subida()
	if not _a_pie() or subida > 0.0:
		integrar(delta, 0.0, 0.0, true, 0.0, 0.0, subida)
		return
	var rapidez := Vector2(_jugador.velocity.x, _jugador.velocity.z).length()
	var objetivo := 0.0
	if MouseLook.aiming or _tras_disparo > 0.0:
		objetivo = wrapf(_yaw(_jugador) - yaw, -PI, PI)
	integrar(delta, rapidez, giro, _jugador.is_on_floor(), _jugador.velocity.y, objetivo, subida)


## Avance de la subida (0 a pie, 1 sentado) dentro de la ventana de VehicleBoarding.
func _fase_subida() -> float:
	if _subida == null or not is_instance_valid(_subida):
		return 0.0
	if bool(_subida.call(&"driving")):
		return 1.0
	if not bool(_subida.call(&"busy")):
		return 0.0
	var duracion := float(_subida.get(&"_duracion"))
	var p := clampf(float(_subida.get(&"_t")) / duracion, 0.0, 1.0) if duracion > 0.0 else 1.0
	return p if bool(_subida.get(&"_entrando")) else 1.0 - p


func _a_pie() -> bool:
	return not (_jugador.has_method(&"is_dead") and (bool(_jugador.call(&"is_dead")) \
		or bool(_jugador.call(&"is_swimming"))))


static func _yaw(nodo: Node3D) -> float:
	if nodo == null or not is_instance_valid(nodo):
		return 0.0
	var z := nodo.global_basis.z
	return atan2(z.x, z.z)


func _al_disparar(posicion: Vector3, _arma: int) -> void:
	if _jugador == null or not is_instance_valid(_jugador) or not _a_pie() \
			or _fase_subida() > 0.0 or posicion.distance_squared_to(_jugador.global_position) > 0.25:
		return
	retroceder()
