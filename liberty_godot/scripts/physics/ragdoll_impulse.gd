extends RefCounted
## Transferencia de impulso a ragdoll activo, en O(1) y sin asignaciones:
##   dv = eta * m_p * v_p / m_bone
##   dw = I^-1 ((r_hit - x_cm) x eta * m_p * v_p)
## ambos con tope para que PhysicalBone3D no explote. Incluye el vector de
## lanzamiento de un atropello (restitución frontal, deslizamiento sobre el
## capó y componente vertical según la altura del paragolpes) y un
## controlador PD de equilibrio en so(3):
##   tau = Kp * log(q_target * q_curr^-1) - Kd * w_rel
## que decide entre recuperarse de pie o pasar a ragdoll pasivo.

const MAX_DV := 14.0
const MAX_DW := 22.0
const DEFAULT_ETA := 0.85
## Atropello: masas de referencia y altura del centro de masas del peatón.
const RESTITUTION := 0.25
const PED_MASS := 75.0
const CAR_MASS := 1400.0
const DEFAULT_BUMPER := 0.5
const PED_CM_HEIGHT := 0.95
const SLIDE_GAIN := 0.30
const LIFT_GAIN := 0.35
const MIN_LIFT := 1.0
## Equilibrio PD y umbrales de decisión (rad, rad/s).
const KP := 420.0
const KD := 48.0
const TORQUE_MAX := 900.0
const PASSIVE_TILT := 0.9
const STAND_TILT := 0.30
const STAND_OMEGA := 1.2

enum { BALANCE_ACTIVE = 0, BALANCE_STAND = 1, BALANCE_PASSIVE = 2 }


## Cambio de velocidad lineal del hueso, con tope MAX_DV.
static func linear_dv(eta: float, m_p: float, v_p: Vector3, m_bone: float) -> Vector3:
	return (v_p * (eta * m_p / maxf(m_bone, 0.01))).limit_length(MAX_DV)


## Cambio de velocidad angular del hueso con la inversa del tensor de inercia.
static func angular_dw(eta: float, m_p: float, v_p: Vector3, r_hit: Vector3,
		x_cm: Vector3, inv_inertia: Basis) -> Vector3:
	var j := v_p * (eta * m_p)
	return (inv_inertia * (r_hit - x_cm).cross(j)).limit_length(MAX_DW)


## Inversa de la inercia de una esfera maciza (2/5 m r^2) como Basis diagonal.
static func sphere_inv_inertia(mass: float, radius: float) -> Basis:
	var i := 0.4 * maxf(mass, 0.01) * maxf(radius * radius, 0.0001)
	return Basis.from_scale(Vector3.ONE * (1.0 / i))


## Aplica un impulso lineal J = eta * m_p * v_p en r_hit sobre un hueso. Con
## r_hit en el centro de masas solo cambia la velocidad lineal.
static func apply_hit(bone: PhysicalBone3D, impulse: Vector3, r_hit: Vector3,
		radius: float = 0.25) -> void:
	if bone == null:
		return
	var m := maxf(bone.mass, 0.01)
	var x_cm := bone.global_position
	bone.linear_velocity += linear_dv(1.0, 1.0, impulse, m)
	if not r_hit.is_equal_approx(x_cm):
		bone.angular_velocity += angular_dw(1.0, 1.0, impulse, r_hit, x_cm,
			sphere_inv_inertia(m, radius))


## Vector de lanzamiento de un atropello. `normal` es la dirección de contacto
## coche -> peatón (por defecto, la de avance del coche). Un paragolpes bajo
## respecto al centro de masas hace que el peatón suba y resbale por el capó;
## uno alto (furgón) lo empuja casi en horizontal.
static func vehicle_launch(car_vel: Vector3, normal: Vector3 = Vector3.ZERO,
		bumper_h: float = DEFAULT_BUMPER, cm_h: float = PED_CM_HEIGHT,
		e: float = RESTITUTION) -> Vector3:
	var flat := Vector3(car_vel.x, 0.0, car_vel.z)
	var n := Vector3(normal.x, 0.0, normal.z)
	if n.length_squared() < 0.0001:
		n = flat
	if n.length_squared() < 0.0001:
		return Vector3.ZERO
	n = n.normalized()
	var vn := flat.dot(n)
	if vn <= 0.0:
		return Vector3.ZERO
	var share := CAR_MASS / (CAR_MASS + PED_MASS)
	var wrap := clampf((cm_h - bumper_h) / maxf(cm_h, 0.01), 0.0, 1.0)
	# Parte del empuje frontal se va en subir al capó y deslizar sobre él.
	var frontal := n * ((1.0 + e) * vn * share * (1.0 - 0.5 * wrap))
	var slide := (flat - n * vn) * SLIDE_GAIN
	var lift := maxf(vn * LIFT_GAIN * wrap, MIN_LIFT if wrap > 0.0 else 0.0)
	return frontal + slide + Vector3.UP * lift


## Logaritmo de un cuaternión unitario: vector de rotación (eje * ángulo) por
## el camino más corto.
static func so3_log(q: Quaternion) -> Vector3:
	var v := Vector3(q.x, q.y, q.z)
	var w := q.w
	if w < 0.0:
		v = -v
		w = -w
	var s := v.length()
	if s < 1.0e-6:
		return v * 2.0
	return v * (2.0 * atan2(s, w) / s)


## Par de equilibrio PD en so(3), con tope.
static func balance_torque(q_target: Quaternion, q_curr: Quaternion,
		omega_rel: Vector3, kp: float = KP, kd: float = KD) -> Vector3:
	var err := so3_log(q_target * q_curr.inverse())
	return (err * kp - omega_rel * kd).limit_length(TORQUE_MAX)


## Decide el estado tras el impulso: inclinación y giro pequeños vuelven a
## estar de pie; inclinación grande cede al ragdoll pasivo.
static func balance_state(tilt: float, omega: float) -> int:
	if tilt >= PASSIVE_TILT:
		return BALANCE_PASSIVE
	if tilt <= STAND_TILT and omega <= STAND_OMEGA:
		return BALANCE_STAND
	return BALANCE_ACTIVE


## Giro tras un paso con el par PD (inercia escalar, Euler semi-implícito).
static func balance_omega(q: Quaternion, omega: Vector3, q_target: Quaternion,
		inertia: float, dt: float) -> Vector3:
	return omega + balance_torque(q_target, q, omega) * (dt / maxf(inertia, 0.01))


## Orientación tras integrar el giro `w` durante dt.
static func integrate_rotation(q: Quaternion, w: Vector3, dt: float) -> Quaternion:
	var speed := w.length()
	if speed * dt < 1.0e-8:
		return q
	return (Quaternion(w / speed, speed * dt) * q).normalized()


## Inclinación (rad) entre el eje vertical del cuerpo y el mundo.
static func tilt_of(q: Quaternion) -> float:
	return acos(clampf((q * Vector3.UP).dot(Vector3.UP), -1.0, 1.0))
