extends RefCounted
## Reacciones a los golpes de cuerpo a cuerpo sin ragdoll: retroceso con
## aturdimiento (stagger) y caída (knockdown). El estado vive en metadatos del
## cuerpo golpeado y lo avanza un gancho de una línea en su _physics_process,
## que cede la IA mientras dura la reacción. El ragdoll queda solo para la
## muerte. Sin dependencias de autoloads: lo pueden cargar las pruebas.

const STAGGER_TIME := 0.55
const KNOCKDOWN_TIME := 1.6
## Inclinación al encajar un golpe (rad) y tiempo hasta quedar tendido. Ambas van
## hacia donde empuja el golpe, sea cual sea el rumbo que PedAnimator le dé.
const STAGGER_LEAN := 0.35
const FALL_TIME := 0.2
## Frenado horizontal del retroceso (1/s) y gravedad propia de la reacción.
const DRAG := 9.0
const GRAVITY := 9.8
const KEYS: Array[StringName] = [&"melee_t", &"melee_d", &"melee_k", &"melee_v", &"melee_a"]


## Arranca la reacción. Ignora lo que no sea un personaje y a quien ya está
## tendido; un golpe menor no convierte una caída en un simple aturdimiento.
static func apply(body: Node, velocity: Vector3, knockdown: bool) -> bool:
	if not (body is CharacterBody3D):
		return false
	if body.has_method("is_downed") and body.is_downed():
		return false
	if not knockdown and is_knocked(body):
		return false
	var duration := KNOCKDOWN_TIME if knockdown else STAGGER_TIME
	body.set_meta(&"melee_t", duration)
	body.set_meta(&"melee_d", duration)
	body.set_meta(&"melee_k", knockdown)
	body.set_meta(&"melee_v", velocity)
	var push := Vector3(velocity.x, 0.0, velocity.z)
	body.set_meta(&"melee_a", Vector3.UP.cross(push.normalized()) if push.length() > 0.01 else Vector3.RIGHT)
	body.remove_meta(&"talk_t"); body.remove_meta(&"talk_p")  # un golpe corta la charla (NpcTalk)
	return true


static func is_reacting(body: Node) -> bool:
	return body.has_meta(&"melee_t")


static func is_knocked(body: Node) -> bool:
	return body.has_meta(&"melee_t") and bool(body.get_meta(&"melee_k"))


static func is_staggered(body: Node) -> bool:
	return body.has_meta(&"melee_t") and not bool(body.get_meta(&"melee_k"))


## Gancho del _physics_process del golpeado: devuelve true mientras la
## reacción manda (la IA no debe correr ese frame). Sin reservas de memoria.
static func tick(body: CharacterBody3D, delta: float) -> bool:
	var left: float = float(body.get_meta(&"melee_t")) - delta
	if left <= 0.0:
		finish(body)
		return false
	var duration: float = body.get_meta(&"melee_d")
	var knocked: bool = body.get_meta(&"melee_k")
	var velocity: Vector3 = body.get_meta(&"melee_v")
	var keep := exp(-DRAG * delta)
	velocity.x *= keep
	velocity.z *= keep
	if body.is_on_floor() and velocity.y <= 0.0:
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	body.velocity = velocity
	body.move_and_slide()
	body.set_meta(&"melee_v", body.velocity)
	body.set_meta(&"melee_t", left)
	var visual := body.get_node_or_null(^"Visual") as Node3D
	if visual != null:
		var angle := PI * 0.5 * minf((duration - left) / FALL_TIME, 1.0) if knocked \
			else STAGGER_LEAN * left / duration
		var axis: Vector3 = body.global_basis.transposed() * (body.get_meta(&"melee_a") as Vector3)
		visual.quaternion = Quaternion(axis.normalized(), angle)
	return true


## Termina la reacción: el cuerpo se levanta y, si es un civil, sale huyendo.
static func finish(body: Node) -> void:
	for key in KEYS:
		body.remove_meta(key)
	var visual := body.get_node_or_null(^"Visual") as Node3D
	if visual != null:
		visual.quaternion = Quaternion.IDENTITY
	if body is CharacterBody3D:
		(body as CharacterBody3D).velocity = Vector3.ZERO
	if body.has_method("trigger_panic"):
		body.trigger_panic()
