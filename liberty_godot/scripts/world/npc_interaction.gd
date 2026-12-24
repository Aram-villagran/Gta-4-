extends Node3D
## Interacción contextual con el peatón más cercano, a través del hub de la
## Rebanada 7 (grupo "interactables"). Desarmado se charla con él (se detiene y
## mira al jugador); con un arma en la mano se le intimida y huye.
## Solo cuentan peatones que pasean tranquilos: nunca uno que tambalea o está
## en el suelo tras un golpe (stagger/knockdown), que huye, que está caído o
## muerto, ni el que ya está hablando. Tampoco hay aviso si el jugador conduce,
## sube o baja de un coche o está muerto.
## El nodo se coloca sobre el peatón elegido para que el hub lo compare por
## distancia con los comercios. La lista de peatones se cachea y solo se
## renueva cuando cambia el tamaño del grupo: sin asignaciones por frame.

const NpcTalk := preload("res://scripts/pedestrian/npc_talk.gd")
const MeleeReactions := preload("res://scripts/combat/melee_reactions.gd")

const GROUP := &"pedestrians"
const FIGURANTS := &"npc_figurants"  # los de banqueta (npc_street_life.gd)
const RANGE := 2.2
const MAX_RISE := 1.5
const PROMPT_TALK := "E — Hablar"
const PROMPT_THREATEN := "E — Intimidar"
const THREAT_MESSAGE := "El peatón sale corriendo asustado"
const LINES := [
	"«¿Qué onda? Ando con prisa, compa.»",
	"«No he visto nada, ¿eh? Nada.»",
	"«Cuidado por aquí de noche.»",
	"«¿Y tú qué me ves?»",
]

var _peds: Array[Node] = []
var _count := -1
var _line := -1


func _ready() -> void:
	add_to_group(&"interactables")


## ¿Se puede hablar con este peatón ahora mismo?
static func eligible(npc) -> bool:
	if not is_instance_valid(npc) or not npc.is_inside_tree() or not npc.has_method(&"get_state"):
		return false
	if not npc.visible or not npc.is_physics_processing():
		return false
	if MeleeReactions.is_reacting(npc) or NpcTalk.is_talking(npc):
		return false
	return npc.call(&"get_state") == "walk"


## ¿Está el jugador a pie y en condiciones de interactuar?
static func player_free(player) -> bool:
	if not is_instance_valid(player) or GlobalSignals.is_player_dead:
		return false
	if player.get(&"active") != true:
		return false  # conduce, sube o baja de un coche
	return not (player.has_method(&"is_boarding") and player.call(&"is_boarding") == true)


func get_prompt(player) -> String:
	var npc := nearest(player)
	if npc == null:
		return ""
	global_position = npc.global_position
	return PROMPT_THREATEN if _armed(player) else PROMPT_TALK


func interact(player) -> String:
	var npc := nearest(player)
	if npc == null:
		return ""
	if _armed(player):
		npc.call(&"trigger_panic")
		return THREAT_MESSAGE
	NpcTalk.begin(npc, player)
	_line = (_line + 1) % LINES.size()
	return LINES[_line]


## Peatón elegible más cercano dentro del alcance, o null.
func nearest(player) -> Node3D:
	if not player_free(player):
		return null
	var tree := get_tree()
	var count := tree.get_node_count_in_group(GROUP) + tree.get_node_count_in_group(FIGURANTS)
	if count != _count:
		_count = count
		_peds = tree.get_nodes_in_group(GROUP) + tree.get_nodes_in_group(FIGURANTS)
	var origin: Vector3 = player.global_position
	var best: Node3D = null
	var best_d := RANGE * RANGE
	for ped in _peds:
		if not is_instance_valid(ped):
			_count = -1  # alguien salió del grupo: se renueva en la próxima consulta
			continue
		var body := ped as Node3D
		var d := body.global_position - origin
		if absf(d.y) > MAX_RISE:
			continue
		var d2 := d.x * d.x + d.z * d.z
		if d2 < best_d and eligible(body):
			best_d = d2
			best = body
	return best


func _armed(player) -> bool:
	var ws = player.get_node_or_null(^"WeaponSystem")
	return ws != null and ws.has_method(&"is_armed") and ws.call(&"is_armed") == true
