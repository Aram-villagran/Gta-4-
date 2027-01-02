extends RefCounted
## Luces de señal de un coche según lo que hace de verdad: freno pisado (o IA
## frenando), marcha atrás engranada, direccional antes de girar e intermitentes
## si va averiado. Solo modula la emisión de los materiales que le dan: no crea
## luces ni nodos. La comparten vehicle_visuals.gd (coches de la fábrica) y
## visual/vehicle_lights.gd (sedán del jugador y patrullas).

const TAIL_IDLE := 0.25
## El rojo casi no tiene luminancia: con menos no pasa del umbral del resplandor.
const TAIL_BRAKE := 6.0
const REVERSE_ENERGY := 2.4
const INDICATOR_ENERGY := 4.0
## Medio ciclo del intermitente: 75 destellos por minuto, como uno real.
const BLINK_TIME := 0.4
## La intención de giro cambia despacio: se relee diez veces por segundo.
const TURN_INTERVAL := 0.1
## Giro pendiente (rad) que enciende la direccional y el que ya cuenta como recto.
const TURN_ON := 0.5
const TURN_OFF := 0.2
## Volante del jugador (rad) a partir del cual se marca su giro.
const STEER_ON := 0.35
## Desde este ángulo es una vuelta en U: el lado depende de centímetros.
const U_TURN := 2.8
const STOPPED := 0.5
## Freno mínimo en la rueda y permanencia de la luz, para que la IA que regula la
## velocidad a toques no la haga parpadear.
const WHEEL_BRAKE := 0.5
const BRAKE_HOLD := 0.25
## Por debajo de esta salud el coche va averiado: intermitentes, nunca un giro.
const HAZARD_HEALTH := 50.0

enum Blink { NONE, LEFT, RIGHT, HAZARD }

var braking := false
var reversing := false
var blink := Blink.NONE

var _body: VehicleBody3D = null
var _front: VehicleWheel3D = null
var _rear: VehicleWheel3D = null
var _health: Node = null
var _tail: StandardMaterial3D = null
var _reverse: StandardMaterial3D = null
var _left: StandardMaterial3D = null
var _right: StandardMaterial3D = null
## Mallas curvas con las lámparas dentro: se encienden por instancia.
var _nodes: Array[GeometryInstance3D] = []
var _brake_hold := 0.0
var _turn_wait := 0.0
var _clock := 0.0
var _lit := false


## Materiales de las lámparas (null si el coche no la lleva).
func set_lamps(tail: StandardMaterial3D, reverse: StandardMaterial3D = null,
		left: StandardMaterial3D = null, right: StandardMaterial3D = null) -> void:
	_tail = tail
	_reverse = reverse
	_left = left
	_right = right


func set_lamp_nodes(nodes: Array[GeometryInstance3D]) -> void:
	_nodes = nodes


## Con el coche ya montado: aquí se buscan sus ruedas y su salud.
func bind(body: VehicleBody3D) -> void:
	_body = body
	_front = body.get_node_or_null(^"WheelFrontLeft") as VehicleWheel3D
	_rear = body.get_node_or_null(^"WheelRearLeft") as VehicleWheel3D
	_health = body.get_node_or_null(^"VehicleHealth")


## Un paso por tick. Sin su script de conducción activo (coche que SimDirector
## lleva por datos a más de 80 m, chatarra, atrezo) o sin nadie al volante queda
## todo apagado y aquí solo se compara.
func step(delta: float) -> void:
	var driven: bool = _body.get(&"controlled") == true
	if not _body.is_physics_processing() or not (driven or _ai_at_wheel()):
		_brake_hold = 0.0
		_show(false, false, Blink.NONE, false)
		return
	var speed := _body.linear_velocity.dot(-_body.global_transform.basis.z)
	# Sigue engranada mientras ruede hacia atrás: en el tope de velocidad de la
	# reversa el motor corta y vuelve a empujar en cada tick.
	var back := not _body.freeze and (_body.engine_force > 0.0 \
		or (reversing and is_zero_approx(_body.engine_force) and speed < -STOPPED))
	_brake_hold = BRAKE_HOLD if _on_brake(driven, speed) else maxf(_brake_hold - delta, 0.0)
	var mode := blink
	_turn_wait -= delta
	if (_left != null or not _nodes.is_empty()) and _turn_wait <= 0.0:
		_turn_wait = TURN_INTERVAL
		mode = _blink_mode(driven, speed)
	_clock = fmod(_clock + delta, BLINK_TIME * 2.0) if mode == blink else 0.0
	_show(_brake_hold > 0.0 and not back, back, mode,
		mode != Blink.NONE and _clock < BLINK_TIME)


## ¿Lo conduce la IA ahora mismo? Un coche aparcado por el jugador o una patrulla
## que abandonó siguen en su grupo, pero sin nadie que pise el freno.
func _ai_at_wheel() -> bool:
	if _body.is_in_group(&"traffic"):
		return not _body.has_meta(&"parked")
	return _body.is_in_group(&"police") and _body.get(&"_override") != true


## El jugador frena con el pedal: ni el freno de mano ni el que retiene el coche al
## ralentí encienden nada. La IA frena también sin bandera (semáforo en rojo) y,
## congelada en la burbuja de física, solo ajusta su velocidad a la objetivo.
func _on_brake(driven: bool, speed: float) -> bool:
	if driven or not _body.freeze:
		return _body.get(&"_braking") == true \
			or (not driven and _rear != null and _rear.brake > WHEEL_BRAKE)
	var target: Variant = _body.get(&"ai_target_speed")
	return target is float and float(target) < maxf(speed - STOPPED, 0.1)


## Hacia dónde va a girar. La IA decide el cruce antes de llegar (_next_waypoint,
## ver turn_planner.gd) y en recta dirige a _aim, en su carril: el lado sale del
## mismo ángulo con el que mueve el volante.
func _blink_mode(driven: bool, speed: float) -> Blink:
	if _health != null and float(_health.get(&"health")) < HAZARD_HEALTH:
		return Blink.HAZARD
	if driven:
		return Blink.NONE if absf(_front.steering) < STEER_ON else _side(_front.steering)
	# La patrulla no planea cruces: no hay giro que anunciar.
	if _body.get(&"_state") == "panic" or _body.get(&"_next_waypoint") == null:
		return Blink.NONE
	var next: Vector3 = _body.get(&"_next_waypoint")
	var planned := next != Vector3.INF
	if not planned:
		next = _body.get(&"_aim")  # el nodo cae en el centro de la calle, no en el carril
	if not next.is_finite(): return Blink.NONE  # sin ruta todavía
	var to := next - _body.global_position
	var forward := -_body.global_transform.basis.z
	var angle := wrapf(atan2(to.x, to.z) - atan2(forward.x, forward.z), -PI, PI)
	# La vuelta en U no se anuncia hasta parar: rodando aún puede salir por el otro lado.
	if planned and absf(angle) > U_TURN and speed > STOPPED:
		return Blink.NONE
	var turning := blink == Blink.LEFT or blink == Blink.RIGHT
	return Blink.NONE if absf(angle) < (TURN_OFF if turning else TURN_ON) else _side(angle)


## Positivo es izquierda, igual que VehicleWheel3D.steering.
func _side(angle: float) -> Blink:
	return Blink.LEFT if angle > 0.0 else Blink.RIGHT


func _show(brake_on: bool, back: bool, mode: Blink, lit: bool) -> void:
	if brake_on == braking and back == reversing and mode == blink and lit == _lit:
		return
	braking = brake_on
	reversing = back
	blink = mode
	_lit = lit
	var lamps := Vector4(TAIL_BRAKE if braking else TAIL_IDLE,
		REVERSE_ENERGY if reversing else 0.0,
		INDICATOR_ENERGY if lit and mode != Blink.RIGHT else 0.0,
		INDICATOR_ENERGY if lit and mode != Blink.LEFT else 0.0)
	for node in _nodes:
		node.set_instance_shader_parameter(&"u_lamps", lamps)
	_glow(_tail, lamps.x)
	_glow(_reverse, lamps.y)
	_glow(_left, lamps.z)
	_glow(_right, lamps.w)


## Godot resube el material en cada escritura aunque el valor no cambie.
func _glow(material: StandardMaterial3D, energy: float) -> void:
	if material != null and not is_equal_approx(material.emission_energy_multiplier, energy):
		material.emission_energy_multiplier = energy
