extends Node
## Vigila un ragdoll recién lanzado (ragdoll_spawner.gd) y lo deja en reposo
## cuando se asienta: velocidades a cero, amortiguación alta y huesos dormidos
## en el servidor de física. Después se apaga, así que un cuerpo en el suelo no
## cuesta nada por frame. Un coche que lo golpee lo despierta con normalidad.

## Por debajo de esto en todos los huesos durante SETTLE_TIME, el cuerpo está quieto.
## El giro admite el temblor residual de las articulaciones, que es justo lo que se corta.
const SETTLE_SPEED := 0.35
const SETTLE_SPIN := 2.0
const SETTLE_TIME := 0.3
## No se congela en el aire: deja caer al menos este tiempo.
const MIN_AGE := 0.6
## Tope de seguridad: si algo lo mantiene vibrando, se congela igual.
const MAX_AGE := 6.0  # con 4 s, ragdolls sanos que asientan en 3-4 s se congelaban por el tope
const REST_DAMP := 8.0
## Con el cuerpo ya en el suelo, la cabeza y los antebrazos pueden girar sin fin
## entre su articulación y el piso (2-8 rad/s casi sin desplazarse). Pasada la
## caída, la amortiguación angular crece hasta que el cuerpo se duerme: iguala la
## de reposo en BLEED_TIME y sigue subiendo si algo todavía lo mantiene girando.
## Un hueso que aún se desplaza (vuelo, atropello) conserva la suya.
const BLEED_FROM := 1.5
const BLEED_TIME := 1.5
const BLEED_SPEED := 1.0

var bones: Array[PhysicalBone3D] = []
var settled := false
var _age := 0.0
var _calm := 0.0


func _physics_process(delta: float) -> void:
	_age += delta
	if _age > BLEED_FROM:
		_bleed_spin()
	var calm := true
	for bone in bones:
		if bone.linear_velocity.length_squared() > SETTLE_SPEED * SETTLE_SPEED \
				or bone.angular_velocity.length_squared() > SETTLE_SPIN * SETTLE_SPIN:
			calm = false
			break
	_calm = _calm + delta if calm else 0.0
	if (_age >= MIN_AGE and _calm >= SETTLE_TIME) or _age >= MAX_AGE:
		freeze()


func _bleed_spin() -> void:
	var damp := REST_DAMP * (_age - BLEED_FROM) / BLEED_TIME
	for bone in bones:
		if bone.angular_damp < damp and bone.linear_velocity.length_squared() < BLEED_SPEED * BLEED_SPEED:
			bone.angular_damp = damp


## Duerme todos los huesos a la vez: Jolt los mantiene dormidos mientras nada
## despierto los toque.
func freeze() -> void:
	for bone in bones:
		if not is_instance_valid(bone):
			continue
		bone.linear_damp = REST_DAMP
		bone.angular_damp = REST_DAMP
		bone.linear_velocity = Vector3.ZERO
		bone.angular_velocity = Vector3.ZERO
		PhysicsServer3D.body_set_state(bone.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, true)
	settled = true
	set_physics_process(false)
