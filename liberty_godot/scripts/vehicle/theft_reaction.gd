extends Node
## Reacción del conductor civil cuando le roban el coche: se queda quieto,
## arranca en pánico o baja a pelear. Se añade como hijo de los vehículos de
## tráfico con el nombre "TheftReaction". Nunca impide subir al coche: el
## jugador siempre puede robarlo; esto solo describe la respuesta del dueño.

const ROLE_NONE := "none"
const ROLE_PANIC := "panic"
const ROLE_FIGHT := "fight"
const ROLES := [ROLE_NONE, ROLE_PANIC, ROLE_FIGHT]
const MESSAGES := {
	"none": "El conductor ni se inmuta",
	"panic": "El conductor huye en pánico",
	"fight": "El dueño baja a pelear",
}
## Segundos que el coche arranca solo en pánico y fuerza aplicada a las ruedas.
const PANIC_TIME := 2.5
const PANIC_FORCE := 8000.0
## Puerta del conductor, en coordenadas locales del vehículo.
const DOOR_OFFSET := Vector3(-2.2, 1.2, 0.5)
const PEDESTRIAN_SCENE := "res://scenes/pedestrian/pedestrian.tscn"
const ROLES_SCRIPT := "res://scripts/pedestrian/pedestrian_roles.gd"

var _role := ROLE_NONE
var _role_set := false
var _used := false
var _panic_timer := 0.0
var _brawler: Node = null


func _ready() -> void:
	add_to_group("theft_reactions")
	# Si nadie fijó la reacción antes de entrar al árbol, se sortea aquí.
	if not _role_set:
		_role = _roll_role()
		_role_set = true


## Reparto: 45 % sin reacción, 30 % pánico y 25 % pelea.
func _roll_role() -> String:
	var roll := randf()
	if roll < 0.45:
		return ROLE_NONE
	if roll < 0.75:
		return ROLE_PANIC
	return ROLE_FIGHT


# --- API pública -----------------------------------------------------------

func set_reaction(kind: String) -> void:
	if not ROLES.has(kind):
		return
	_role = kind
	_role_set = true


func reaction() -> String:
	return _role


## Texto breve para el HUD con lo que hace el dueño del coche.
func message() -> String:
	return MESSAGES.get(_role, MESSAGES[ROLE_NONE])


func is_panicking() -> bool:
	return _panic_timer > 0.0


func brawler_spawned() -> bool:
	return _brawler != null and is_instance_valid(_brawler)


func brawler() -> Node:
	return _brawler


func was_used() -> bool:
	return _used


## Primera entrada al coche: emite el aviso de robo y arranca la reacción.
## Devuelve true si el dueño respondió (pánico o pelea) y false si se quedó
## quieto o si ya se había usado antes. No cancela nunca el robo.
func intercept(player) -> bool:
	if _used:
		return false
	_used = true
	GlobalSignals.emit_theft_attempt(get_parent())
	if _role == ROLE_PANIC:
		_panic_timer = PANIC_TIME
		return true
	if _role == ROLE_FIGHT:
		_spawn_brawler(player)
		return true
	return false


# --- Pánico al volante -----------------------------------------------------

## El padre procesa antes que este hijo, así que la fuerza puesta aquí gana
## durante el arranque en pánico. Al agotarse se suelta solo si nadie conduce.
func _physics_process(delta: float) -> void:
	if _panic_timer <= 0.0:
		return
	var vehicle := get_parent()
	if not (vehicle is VehicleBody3D) or not is_instance_valid(vehicle):
		_panic_timer = 0.0
		return
	vehicle.engine_force = PANIC_FORCE
	vehicle.brake = 0.0
	_panic_timer = maxf(_panic_timer - delta, 0.0)
	if _panic_timer <= 0.0 and not bool(vehicle.get("controlled")):
		vehicle.engine_force = 0.0


# --- Pelea ----------------------------------------------------------------

## Instancia un peatón hostil junto a la puerta del conductor y le añade el
## script de roles. Tolera que el vehículo no esté en un nodo padre válido.
func _spawn_brawler(player) -> Node:
	if _brawler != null and is_instance_valid(_brawler):
		return _brawler
	var packed = load(PEDESTRIAN_SCENE)
	if packed == null or not (packed is PackedScene):
		return null
	var brawler: Node = (packed as PackedScene).instantiate()
	if brawler == null:
		return null
	var host := _host_node()
	if host == null:
		brawler.free()
		return null
	host.add_child(brawler)
	_place_brawler(brawler, player)
	_attach_roles(brawler)
	brawler.add_to_group("brawlers")
	_brawler = brawler
	return brawler


## El peatón nace en el mundo del vehículo; si el padre no sirve, se usa la
## escena actual y, en último caso, la raíz del árbol.
func _host_node() -> Node:
	var vehicle := get_parent()
	if vehicle != null and is_instance_valid(vehicle):
		var host := vehicle.get_parent()
		if host != null:
			return host
	if not is_inside_tree():
		return null
	if get_tree().current_scene != null:
		return get_tree().current_scene
	return get_tree().root


## Coloca al peatón junto a la puerta del conductor y lo gira hacia el ladrón.
func _place_brawler(brawler: Node, player) -> void:
	if not (brawler is Node3D):
		return
	var body := brawler as Node3D
	var reference: Node3D = null
	var parent := get_parent()
	if parent is Node3D and is_instance_valid(parent):
		reference = parent as Node3D
	elif player is Node3D and is_instance_valid(player):
		reference = player as Node3D
	if reference == null:
		return
	body.global_position = reference.global_position \
			+ reference.global_transform.basis * DOOR_OFFSET
	_face_player(body, player)


func _face_player(brawler: Node3D, player) -> void:
	if not is_instance_valid(player) or not (player is Node3D):
		return
	var target := player as Node3D
	var offset: Vector3 = target.global_position - brawler.global_position
	offset.y = 0.0
	if offset.length_squared() < 0.01:
		return
	brawler.rotation.y = atan2(-offset.x, -offset.z)


## Añade el nodo "Roles" con el script de peatones y lo marca como camorrista.
## Se carga en tiempo de ejecución porque otro sistema crea ese script.
func _attach_roles(brawler: Node) -> void:
	var role_script = load(ROLES_SCRIPT)
	if role_script == null:
		return
	var roles := Node.new()
	roles.name = "Roles"
	roles.set_script(role_script)
	brawler.add_child(roles)
	if roles.has_method("set_role"):
		roles.call("set_role", "brawler")
	if roles.has_method("become_hostile"):
		roles.call("become_hostile")
