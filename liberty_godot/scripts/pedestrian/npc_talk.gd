extends RefCounted
## Charla breve con un peatón: se detiene, encara al jugador y espera unos
## segundos antes de seguir su camino. Vive en metas del cuerpo (como las
## reacciones cuerpo a cuerpo) y PedestrianAI la atiende con un hook de una
## línea. Se corta en cuanto el peatón deja de pasear (huye, cae o muere) o
## recibe un golpe: esos estados mandan sobre la conversación.

const TALK := &"talk_t"
const WHO := &"talk_p"
const DURATION := 2.5
## Velocidad (1/s) con la que el peatón se gira hacia el jugador.
const TURN_RATE := 6.0
const GRAVITY := 9.8


static func begin(npc: Node, player: Node3D, duration := DURATION) -> void:
	npc.set_meta(TALK, duration)
	npc.set_meta(WHO, player)


static func is_talking(npc: Node) -> bool:
	return npc.has_meta(TALK)


static func end(npc: Node) -> void:
	if npc.has_meta(TALK):
		npc.remove_meta(TALK)
	if npc.has_meta(WHO):
		npc.remove_meta(WHO)


## Tick desde PedestrianAI: true mientras la charla retiene al peatón.
static func tick(npc: CharacterBody3D, delta: float) -> bool:
	var left: float = float(npc.get_meta(TALK)) - delta
	if left <= 0.0 or npc.has_meta(&"melee_t") or npc.call(&"get_state") != "walk":
		end(npc)
		return false
	npc.set_meta(TALK, left)
	var player = npc.get_meta(WHO, null)
	if is_instance_valid(player):
		var to: Vector3 = (player as Node3D).global_position - npc.global_position
		if to.x * to.x + to.z * to.z > 0.0001:
			npc.rotation.y = lerp_angle(npc.rotation.y, atan2(-to.x, -to.z),
				1.0 - exp(-TURN_RATE * delta))
	npc.velocity.x = 0.0
	npc.velocity.z = 0.0
	if npc.is_on_floor():
		npc.velocity.y = -0.5
	else:
		npc.velocity.y -= GRAVITY * delta
	npc.move_and_slide()
	return true
