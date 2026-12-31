extends Node
## IK procedural del jugador sobre el esqueleto Quaternius: manos al volante,
## agarre al apuntar agachado y plantas en el suelo. Usa la familia
## SkeletonModifier3D (TwoBoneIK3D), que exige un nodo de polo por cadena.
## Los objetivos y los polos viven en espacio global, así que el rig puede
## girar, agacharse o sentarse sin recalcular nada.

const RAMPA_BRAZOS := 0.18
const RAMPA_PIES := 0.15
const SEPARACION_VOLANTE := 0.17
const SEPARACION_AGARRE := 0.07
## Corrección vertical máxima por pie: más que esto ya es la zancada del clip,
## no un escalón o una rampa bajo la planta.
const ALCANCE_PIE := 0.2
## Diferencia de altura entre plantas por debajo de la cual ambos pies apoyan.
const ELEVACION_APOYO := 0.06
const PUNTAS := {"l": ["ball_l", "ball_leaf_l"], "r": ["ball_r", "ball_leaf_r"]}

var _jugador: CharacterBody3D
var _rig: Node3D
var _esqueleto: Skeleton3D
var _brazos: TwoBoneIK3D
var _piernas: TwoBoneIK3D
var _mano_l: Node3D
var _mano_r: Node3D
var _polo_mano_l: Node3D
var _polo_mano_r: Node3D
var _pie_l: Node3D
var _pie_r: Node3D
var _polo_pie_l: Node3D
var _polo_pie_r: Node3D
var _volante := false
var _apuntando := false
var _pisar := false
var _corriendo := false
var _influjo_brazos := 0.0
var _influjo_pies := 0.0
var _pies_validos := [false, false]
## Consulta del suelo, reutilizada por los dos pies en cada cuadro.
var _suelo := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)


func setup(jugador: CharacterBody3D, rig: Node3D) -> void:
	_jugador = jugador
	_suelo.exclude = [jugador.get_rid()]
	_rig = rig
	if _rig == null or not is_instance_valid(_rig):
		return
	_esqueleto = _rig.find_child("Skeleton3D", true, false) as Skeleton3D
	if _esqueleto == null:
		return
	_brazos = _crear(["upperarm_l", "lowerarm_l", "hand_l"],
		["upperarm_r", "lowerarm_r", "hand_r"], "IKBrazos")
	_piernas = _crear(["thigh_l", "calf_l", "foot_l"],
		["thigh_r", "calf_r", "foot_r"], "IKPiernas")
	if _brazos == null or _piernas == null:
		return
	_mano_l = _nodo("IKManoIzquierda")
	_mano_r = _nodo("IKManoDerecha")
	_polo_mano_l = _nodo("IKCodoIzquierdo")
	_polo_mano_r = _nodo("IKCodoDerecho")
	_pie_l = _nodo("IKPieIzquierdo")
	_pie_r = _nodo("IKPieDerecho")
	_polo_pie_l = _nodo("IKRodillaIzquierda")
	_polo_pie_r = _nodo("IKRodillaDerecha")
	_asignar(_brazos, 0, _mano_l, _polo_mano_l)
	_asignar(_brazos, 1, _mano_r, _polo_mano_r)
	_asignar(_piernas, 0, _pie_l, _polo_pie_l)
	_asignar(_piernas, 1, _pie_r, _polo_pie_r)
	_poner(_mano_l, _hueso("hand_l"))
	_poner(_mano_r, _hueso("hand_r"))
	_poner(_pie_l, _hueso("foot_l"))
	_poner(_pie_r, _hueso("foot_r"))


## Manos en el volante mientras conduce: se activa y desactiva con la entrada.
func set_driving(activo: bool) -> void: _volante = activo
## Agarre delantero: solo se aplica si el rig está agachado (si apunta de pie,
## el clip completo de apuntado ya lo hace). Así apuntar no pisa a Ctrl.
func set_aiming(activo: bool) -> void: _apuntando = activo
## Plantas al suelo: se desactiva en el aire, nadando o dentro del coche.
func set_grounded(activo: bool) -> void: _pisar = activo
## Con zancada manda el clip: el IK se aparta para no clavar los tobillos al
## suelo ni cruzar las piernas.
func set_running(activo: bool) -> void: _corriendo = activo

func objetivos_pies() -> Array: return [_pie_l.global_position, _pie_r.global_position]
func listo() -> bool: return _brazos != null and _piernas != null
func influjo_brazos() -> float: return _influjo_brazos
func influjo_pies() -> float: return _influjo_pies
func modificador_brazos() -> TwoBoneIK3D: return _brazos
func modificador_piernas() -> TwoBoneIK3D: return _piernas


func _process(delta: float) -> void:
	if not listo():
		return
	var modo := _modo_brazos()
	var objetivo_brazos := 1.0 if not modo.is_empty() else 0.0
	_influjo_brazos = move_toward(_influjo_brazos, objetivo_brazos, delta / RAMPA_BRAZOS)
	_brazos.set_influence(_influjo_brazos)
	if not modo.is_empty():
		_mover_brazos(modo)
	var objetivo_pies := 1.0 if _pisar and not _corriendo else 0.0
	_influjo_pies = move_toward(_influjo_pies, objetivo_pies, delta / RAMPA_PIES)
	_piernas.set_influence(_influjo_pies)
	if _influjo_pies > 0.001:
		_mover_pies()
	else:
		_pies_validos.fill(false)


func _modo_brazos() -> String:
	if _volante:
		return "volante"
	if _apuntando and _rig.has_method("current_action") \
			and String(_rig.call("current_action")) == "crouch":
		return "apuntar"
	return ""


## Coloca las manos por delante del pecho: en el volante o en un agarre.
func _mover_brazos(modo: String) -> void:
	var pecho := _hueso("spine_02")
	if not _es_valido(pecho):
		return
	var base := _rig.global_basis
	var adelante := -base.z
	var arriba := base.y
	var derecha := base.x
	var centro: Vector3
	var separacion: float
	if modo == "volante":
		centro = pecho + adelante * 0.42 + arriba * 0.10
		separacion = SEPARACION_VOLANTE
	else:
		centro = pecho + adelante * 0.62 + arriba * 0.16
		separacion = SEPARACION_AGARRE
	var hombro_l := _hueso("upperarm_l")
	var hombro_r := _hueso("upperarm_r")
	if not _es_valido(hombro_l) or not _es_valido(hombro_r):
		return
	_poner(_mano_l, _limitar(centro - derecha * separacion, hombro_l, _largo_brazo("l")))
	_poner(_mano_r, _limitar(centro + derecha * separacion, hombro_r, _largo_brazo("r")))
	# Los codos caen por detrás y hacia fuera del torso, nunca hacia delante.
	var codo := arriba * -1.0 + base.z * 0.55 - derecha * 0.35
	_poner(_polo_mano_l, pecho + codo.normalized() * 1.2)
	_poner(_polo_mano_r, pecho + (codo + derecha * 0.7).normalized() * 1.2)


## Sube o baja solo el pie de apoyo hasta dejar su planta en el suelo. El pie
## que va en el aire conserva la pose del clip: corregirlo estiraba la pierna y
## cruzaba las piernas.
func _mover_pies() -> void:
	var base := _rig.global_basis
	var arriba := base.y
	var adelante := -base.z
	var derecha := base.x
	var cadera := _hueso("pelvis")
	if not _es_valido(cadera):
		return
	var planta_l := _planta("l")
	var planta_r := _planta("r")
	_pies_validos[0] = _pie("l", _pie_l, cadera, arriba, adelante, derecha,
		_es_apoyo(planta_l, planta_r))
	_pies_validos[1] = _pie("r", _pie_r, cadera, arriba, adelante, derecha,
		_es_apoyo(planta_r, planta_l))


## Apoyo = planta a ras de suelo, la más baja o casi (doble apoyo).
func _es_apoyo(planta: Vector3, otra: Vector3) -> bool:
	if not _es_valido(planta): return false
	if not _es_valido(otra): return true
	return planta.y <= otra.y + ELEVACION_APOYO


func _pie(lado: String, objetivo: Node3D, cadera: Vector3, arriba: Vector3,
		adelante: Vector3, derecha: Vector3, apoyo: bool) -> bool:
	var tobillo := _hueso("foot_" + lado)
	var muslo := _hueso("thigh_" + lado)
	if not _es_valido(tobillo) or not _es_valido(muslo):
		return false
	# Sin apoyo el objetivo es el propio tobillo: el IK no arrastra el pie hacia
	# una posición vieja mientras la zancada lo levanta.
	_poner(objetivo, tobillo)
	if not apoyo:
		return false
	var planta := _planta(lado)
	var espacio: PhysicsDirectSpaceState3D = _rig.get_world_3d().direct_space_state
	if espacio == null:
		return false
	_suelo.from = tobillo + arriba * 0.25
	_suelo.to = tobillo - arriba * 0.55
	var golpe: Dictionary = espacio.intersect_ray(_suelo)
	if golpe.is_empty():
		return false
	# Se mueve el pie lo justo para que la planta toque el suelo: se conserva su
	# inclinación del clip y no se aplana el tobillo en el despegue.
	var ajuste := float(golpe["position"].y) - planta.y
	if absf(ajuste) > ALCANCE_PIE:
		return false
	var destino := Vector3(tobillo.x, tobillo.y + ajuste, tobillo.z)
	if destino.distance_to(muslo) > _largo_pierna(lado) * 0.98:
		return false
	_poner(objetivo, destino)
	var lado_signo := -1.0 if lado == "l" else 1.0
	_poner(_polo_pie_l if lado == "l" else _polo_pie_r,
		cadera + (adelante * 1.2 + derecha * lado_signo * 0.15).normalized() * 1.1)
	return true


## Punto más bajo del pie en el mundo: la planta, no el tobillo.
func _planta(lado: String) -> Vector3:
	var baja := _hueso("foot_" + lado)
	if not _es_valido(baja):
		return Vector3.ZERO
	for nombre: String in PUNTAS[lado]:
		var punto := _hueso(nombre)
		if _es_valido(punto) and punto.y < baja.y:
			baja = punto
	return baja


func _largo_brazo(lado: String) -> float:
	var a := _hueso("upperarm_" + lado)
	var b := _hueso("lowerarm_" + lado)
	var c := _hueso("hand_" + lado)
	if not _es_valido(a) or not _es_valido(b) or not _es_valido(c):
		return 0.6
	return a.distance_to(b) + b.distance_to(c)


func _largo_pierna(lado: String) -> float:
	var a := _hueso("thigh_" + lado)
	var b := _hueso("calf_" + lado)
	var c := _hueso("foot_" + lado)
	if not _es_valido(a) or not _es_valido(b) or not _es_valido(c):
		return 0.9
	return a.distance_to(b) + b.distance_to(c)


func _limitar(objetivo: Vector3, hombro: Vector3, largo: float) -> Vector3:
	var hacia := objetivo - hombro
	var distancia := hacia.length()
	if distancia > largo * 0.98 and distancia > 0.001:
		return hombro + hacia / distancia * largo * 0.98
	return objetivo


func _crear(cadena_l: Array, cadena_r: Array, nombre: String) -> TwoBoneIK3D:
	for hueso in cadena_l + cadena_r:
		if _esqueleto.find_bone(String(hueso)) < 0:
			return null
	var ik := TwoBoneIK3D.new()
	ik.name = nombre
	ik.set("setting_count", 2)
	_configurar(ik, 0, cadena_l)
	_configurar(ik, 1, cadena_r)
	_esqueleto.add_child(ik)
	return ik


func _configurar(ik: TwoBoneIK3D, indice: int, cadena: Array) -> void:
	ik.set_root_bone_name(indice, String(cadena[0]))
	ik.set_middle_bone_name(indice, String(cadena[1]))
	ik.set_end_bone_name(indice, String(cadena[2]))


## Objetivo y polo ya son nodos del árbol: el modificador los resuelve por ruta.
func _asignar(ik: TwoBoneIK3D, indice: int, objetivo: Node3D, polo: Node3D) -> void:
	ik.set_target_node(indice, objetivo.get_path())
	ik.set_pole_node(indice, polo.get_path())
	ik.set_influence(0.0)


func _nodo(nombre: String) -> Node3D:
	var nodo := Node3D.new()
	nodo.name = nombre
	nodo.top_level = true
	_rig.add_child(nodo)
	return nodo


func _poner(nodo: Node3D, punto: Vector3) -> void:
	if nodo != null and _es_valido(punto):
		nodo.global_position = punto


func _hueso(nombre: String) -> Vector3:
	var indice := _esqueleto.find_bone(nombre)
	if indice < 0:
		return Vector3.ZERO
	return _esqueleto.global_transform * _esqueleto.get_bone_global_pose(indice).origin


## Una pose válida nunca está exactamente en el origen cuando el jugador no lo
## está; el centinela se descarta comparando con la posición del esqueleto.
func _es_valido(punto: Vector3) -> bool:
	return punto != Vector3.ZERO and punto.is_finite()
