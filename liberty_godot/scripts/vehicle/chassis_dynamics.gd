extends Node
## Dinámica analítica del chasis: cabeceo, balanceo, asentamiento y vibración
## sobre la carrocería VISUAL (colisionador y ruedas intactos). Cada eje es un
## resorte-amortiguador resuelto en forma cerrada: estable con cualquier delta.
## Solo se anima el jugador y el tráfico dentro de la burbuja física.

const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")
const PhysicsBubble := preload("res://scripts/vehicle/physics_bubble.gd")

## Radio de animación (la burbuja física mide 55 m).
const ACTIVE_RADIUS_SQ := 2025.0
const RECHECK_TICKS := 20
## Topes de la aceleración medida: absorben choques y teletransportes.
const MAX_ACCEL := 22.0
const TELEPORT_SQ := 16.0
## Filtro paso bajo (1/s) sobre la aceleración medida.
const ACCEL_SMOOTH := 14.0
const HEAVE_GAIN := 0.0035
const HEAVE_MAX := 0.045
## Centro de balanceo y cabeceo, en coordenadas del vehículo.
const PIVOT := Vector3(0.0, -0.2, 0.0)
const SETTLE_EPS := 0.0002
## «El tacón»: la carga lateral (m/s²) suelta el tren trasero de forma
## acotada. En recta la carga es ~0 y el multiplicador queda exactamente en 1.
const TACON_LOAD_MIN := 3.2
const TACON_LOAD_SPAN := 4.8
const TACON_GRIP_MIN := 0.74
const TACON_RATE := 9.0

## Arquetipos: frecuencia natural (Hz), amortiguamiento relativo (zeta),
## ganancia (rad por m/s²) y tope (rad) de cabeceo y balanceo; frecuencia
## y zeta del asentamiento; amplitud (m) y frecuencia espacial (ciclos/m)
## de la vibración del firme.
const ARCHETYPES := {
	# Berlina ejecutiva: recorrido largo y blando, cabeceo y balanceo
	# marcados, amortiguación sedosa que filtra el firme.
	"ls400": {
		"pitch_hz": 1.05, "pitch_zeta": 0.42, "pitch_gain": 0.0062, "pitch_max": 0.080,
		"roll_hz": 0.95, "roll_zeta": 0.45, "roll_gain": 0.0105, "roll_max": 0.090,
		"heave_hz": 1.15, "heave_zeta": 0.50, "bump": 0.0030, "bump_freq": 0.55,
	},
	# Gran turismo: firme, recorrido corto, transferencia inmediata y
	# estable a alta velocidad.
	"aston_gt": {
		"pitch_hz": 2.40, "pitch_zeta": 0.74, "pitch_gain": 0.0022, "pitch_max": 0.035,
		"roll_hz": 2.20, "roll_zeta": 0.72, "roll_gain": 0.0036, "roll_max": 0.040,
		"heave_hz": 2.60, "heave_zeta": 0.70, "bump": 0.0055, "bump_freq": 1.40,
	},
	# Compacto: equilibrado, ágil y predecible.
	"corolla": {
		"pitch_hz": 1.60, "pitch_zeta": 0.58, "pitch_gain": 0.0040, "pitch_max": 0.055,
		"roll_hz": 1.50, "roll_zeta": 0.56, "roll_gain": 0.0068, "roll_max": 0.060,
		"heave_hz": 1.70, "heave_zeta": 0.58, "bump": 0.0042, "bump_freq": 0.90,
	},
}

var _body: Node3D = null
var _params: Dictionary = ARCHETYPES["corolla"]
var _model := "corolla"
var _nodes: Array[Node3D] = []
var _bases: Array[Transform3D] = []
var _active := true
var _tick := 0
var _prev_pos := Vector3.ZERO
var _prev_vel := Vector3.ZERO
var _primed := false
var _a_fwd := 0.0
var _a_lat := 0.0
var _a_up := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _roll := 0.0
var _roll_v := 0.0
var _heave := 0.0
var _heave_v := 0.0
var _bump := 0.0
var _distance := 0.0
var _phase := 0.0
var _tacon := 0.0
## Multiplicador de agarre lateral trasero que consume tire_physics.gd: cae
## hasta TACON_GRIP_MIN al entrar fuerte en curva y vuelve a 1.0 al enderezar.
var rear_lat_grip_mult := 1.0


## Crea el nodo "ChassisDynamics" bajo el vehículo (idempotente).
static func attach(body: Node3D) -> Node:
	var existing := body.get_node_or_null("ChassisDynamics")
	if existing != null:
		return existing
	var node = load("res://scripts/vehicle/chassis_dynamics.gd").new()
	node.name = "ChassisDynamics"
	node.configure(str(body.get("vehicle_class")))
	body.add_child(node)
	return node


## Parámetros del arquetipo; los demás modelos del catálogo se derivan de
## su rigidez y amortiguación entre la berlina blanda y el GT firme.
static func params_for(model_id: String) -> Dictionary:
	var key := VehicleCatalog.resolve(model_id)
	if ARCHETYPES.has(key):
		return ARCHETYPES[key]
	if key == "":
		return ARCHETYPES["corolla"]
	var data: Dictionary = VehicleCatalog.MODELS[key]
	var t := clampf((float(data.get("rigidez_suspension", 44.0)) - 38.0) / 20.0, 0.0, 1.0)
	var damp: Dictionary = data.get("amortiguacion", {"compression": 0.26, "relaxation": 0.34})
	var damp_scale := clampf((float(damp["compression"]) + float(damp["relaxation"])) / 0.62, 0.8, 1.25)
	var soft: Dictionary = ARCHETYPES["ls400"]
	var firm: Dictionary = ARCHETYPES["aston_gt"]
	var out := {}
	for field in soft:
		out[field] = lerpf(float(soft[field]), float(firm[field]), t)
	for field in ["pitch_zeta", "roll_zeta", "heave_zeta"]:
		out[field] = clampf(float(out[field]) * damp_scale, 0.3, 0.9)
	return out


## Paso exacto del oscilador x'' = w²(objetivo - x) - 2·zeta·w·x' con el
## objetivo constante durante dt. Devuelve (posición, velocidad).
static func spring_step(x: float, v: float, target: float, omega: float,
		zeta: float, dt: float) -> Vector2:
	var z := clampf(zeta, 0.05, 0.98)
	var e := x - target
	var wd := omega * sqrt(1.0 - z * z)
	var decay := exp(-z * omega * dt)
	var c := cos(wd * dt)
	var s := sin(wd * dt)
	var b := (v + z * omega * e) / wd
	var e1 := decay * (e * c + b * s)
	var v1 := decay * (v * c - (z * omega * b + e * wd) * s)
	return Vector2(target + e1, v1)


func configure(model_id: String) -> void:
	var key := VehicleCatalog.resolve(model_id)
	_model = key if key != "" else "corolla"
	_params = params_for(model_id)
	_phase = float(absi(hash(model_id)) % 628) * 0.01


func model() -> String: return _model
func params() -> Dictionary: return _params
func pitch() -> float: return _pitch
func roll() -> float: return _roll
func heave() -> float: return _heave + _bump
func is_active() -> bool: return _active


func _ready() -> void:
	_body = get_parent() as Node3D
	_phase += float(get_instance_id() % 97) * 0.07
	# Las puertas y el capó de VehicleExtras se crean después en el mismo _ready.
	_collect.call_deferred()


## Mallas y luces hijas directas: la carrocería visual, nunca ruedas ni
## colisionadores, sensores ni partículas.
func _collect() -> void:
	if not is_instance_valid(_body):
		return
	_nodes.clear()
	_bases.clear()
	for child in _body.get_children():
		if child is MeshInstance3D or child is Light3D \
				or (child is Node3D and String(child.name) == "SedanLights"):
			_nodes.append(child)
			_bases.append(child.transform)


## Integra un tick con aceleraciones locales (avance, lateral hacia +X,
## vertical) en m/s². Es pura: las pruebas la llaman sin árbol de escena.
## `combo` (0..1) fuerza «el tacón» al frenar y acelerar a la vez.
func feed(a_fwd: float, a_lat: float, a_up: float, speed: float, dt: float,
		combo: float = 0.0) -> void:
	if dt <= 0.0:
		return
	var k := 1.0 - exp(-ACCEL_SMOOTH * dt)
	_a_fwd = lerpf(_a_fwd, clampf(a_fwd, -MAX_ACCEL, MAX_ACCEL), k)
	_a_lat = lerpf(_a_lat, clampf(a_lat, -MAX_ACCEL, MAX_ACCEL), k)
	_a_up = lerpf(_a_up, clampf(a_up, -MAX_ACCEL, MAX_ACCEL), k)
	# El tacón: carga lateral fuerte o freno+gas sueltan el eje trasero.
	var tacon_goal := clampf((absf(_a_lat) - TACON_LOAD_MIN) / TACON_LOAD_SPAN, 0.0, 1.0)
	tacon_goal = maxf(tacon_goal, combo)
	_tacon = lerpf(_tacon, tacon_goal, 1.0 - exp(-TACON_RATE * dt))
	rear_lat_grip_mult = lerpf(1.0, TACON_GRIP_MIN, _tacon)
	var p := _params
	# Frenar (a_fwd < 0) hunde el morro; acelerar lo levanta.
	var pt := clampf(_a_fwd * float(p["pitch_gain"]), -float(p["pitch_max"]), float(p["pitch_max"]))
	# Girar a la izquierda (a_lat < 0) carga el lado derecho, el exterior.
	var rt := clampf(_a_lat * float(p["roll_gain"]), -float(p["roll_max"]), float(p["roll_max"]))
	var ht := clampf(-_a_up * HEAVE_GAIN, -HEAVE_MAX, HEAVE_MAX)
	var s := spring_step(_pitch, _pitch_v, pt, TAU * float(p["pitch_hz"]), float(p["pitch_zeta"]), dt)
	_pitch = s.x
	_pitch_v = s.y
	s = spring_step(_roll, _roll_v, rt, TAU * float(p["roll_hz"]), float(p["roll_zeta"]), dt)
	_roll = s.x
	_roll_v = s.y
	s = spring_step(_heave, _heave_v, ht, TAU * float(p["heave_hz"]), float(p["heave_zeta"]), dt)
	_heave = s.x
	_heave_v = s.y
	_feed_bump(speed, dt)
	if not (is_finite(_pitch) and is_finite(_roll) and is_finite(_heave) and is_finite(_bump)):
		reset()


## Vibración del firme: dos senos en función de la distancia recorrida.
func _feed_bump(speed: float, dt: float) -> void:
	_distance = fmod(_distance + speed * dt, 10000.0)
	var amp := float(_params["bump"]) * clampf(speed / 14.0, 0.0, 1.0)
	var arg := _distance * float(_params["bump_freq"]) * TAU + _phase
	_bump = amp * (sin(arg) + 0.45 * sin(arg * 2.31 + 1.7))


## Vuelve a la pose base sin inercia.
func reset() -> void:
	_a_fwd = 0.0
	_a_lat = 0.0
	_a_up = 0.0
	_pitch = 0.0
	_pitch_v = 0.0
	_roll = 0.0
	_roll_v = 0.0
	_heave = 0.0
	_heave_v = 0.0
	_bump = 0.0
	_tacon = 0.0
	rear_lat_grip_mult = 1.0
	_primed = false


## Transformación visual actual, pivotada en el centro de balanceo.
func offset_transform() -> Transform3D:
	var rot := Basis.from_euler(Vector3(_pitch, 0.0, _roll))
	var lift := Vector3(0.0, _heave + _bump, 0.0)
	return Transform3D(rot, PIVOT + lift - rot * PIVOT)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_body) or delta <= 0.0:
		return
	_tick += 1
	if _tick % RECHECK_TICKS == 0:
		var near := _is_near()
		if near != _active:
			_active = near
			reset()
			_apply()
	if not _active:
		return
	var pos := _body.global_position
	var vel := (pos - _prev_pos) / delta
	var rigid := _body as RigidBody3D
	if rigid != null and not rigid.freeze:
		vel = rigid.linear_velocity
	if not _primed or (pos - _prev_pos).length_squared() > TELEPORT_SQ:
		_prev_pos = pos
		_prev_vel = vel
		_primed = true
		return
	var accel := (vel - _prev_vel) / delta
	_prev_pos = pos
	_prev_vel = vel
	var local := _body.global_transform.basis.orthonormalized().transposed() * accel
	var speed := vel.length()
	# Freno y gas a la vez (pie izquierdo) también dispara el tacón.
	var thr = _body.get("_throttle")
	var combo := 1.0 if thr != null and float(thr) > 0.25 \
		and _body.get("_braking") == true else 0.0
	feed(-local.z, local.x, local.y, speed, delta, combo)
	if speed < 0.05 and _settled():
		return
	_apply()


func _settled() -> bool:
	return absf(_pitch) + absf(_roll) + absf(_heave) + absf(_bump) < SETTLE_EPS \
		and absf(_pitch_v) + absf(_roll_v) + absf(_heave_v) < SETTLE_EPS


## El coche del jugador siempre; el resto, dentro del radio de la burbuja.
func _is_near() -> bool:
	if _body.get("controlled") == true:
		return true
	var focus := PhysicsBubble.get_focus_pos(get_tree())
	return _body.global_position.distance_squared_to(focus) < ACTIVE_RADIUS_SQ


func _apply() -> void:
	var offset := offset_transform()
	for i in _nodes.size():
		var node := _nodes[i]
		if is_instance_valid(node):
			node.transform = offset * _bases[i]
