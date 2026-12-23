extends StaticBody3D
## Encuentro dinámico: un único nodo que aparece en la acera de una manzana
## vecina, espera a que el jugador lo resuelva a pie con E y se retira cuando se
## aleja. Paga una vez y no vuelve a salir otro hasta pasar el enfriamiento y la
## distancia de dynamic_encounter_solver.gd. Se consulta una vez por segundo.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Solver := preload("res://scripts/world/dynamic_encounter_solver.gd")
const Contracts := preload("res://scripts/world/street_contract_solver.gd")
const NpcInteraction := preload("res://scripts/world/npc_interaction.gd")
const EncounterProps := preload("res://scripts/world/street_encounter_props.gd")
const Kind := Solver.EncounterKind

const TICK_S := 1.0
const ROLL_STEP := 37
const RANGE_SQ := 3.5 * 3.5
const LEAVE_M := 180.0
const MAP_COLOR := Color(1.0, 1.0, 0.2)
const PROMPTS := {
	Kind.BROKEN_DOWN_MOTORIST: "E — Ayudar al conductor averiado ($%d)",
	Kind.STREET_FOOD_RUSH: "E — Echar una mano en el puesto ($%d)",
	Kind.IMPROVISED_SPRINT_CHALLENGE: "E — Aceptar el reto de sprint (base $%d)",
	Kind.LOST_CARGO_CRATE: "E — Recoger la caja perdida ($%d)",
}
const THANKS := {
	Kind.BROKEN_DOWN_MOTORIST: "El motor arranca: el conductor te da $%d",
	Kind.STREET_FOOD_RUSH: "Cola despachada: el puesto te paga $%d",
	Kind.LOST_CARGO_CRATE: "Caja devuelta a su dueño: +$%d",
}

var runtime = null
var kind: int = Kind.NONE
## Verdadero hasta que se resuelve: después el decorado se queda, sin premio.
var pending := false
var reward := 0
var _prompt := ""
var _roll := 0
var _elapsed := 0.0
## Sitio del último encuentro, el primero se mide desde el centro del distrito.
var _last_spot := Vector3.ZERO
var _scenes := {}
var _shape: CollisionShape3D = null


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	set_meta(&"map_color", MAP_COLOR)
	set_meta(&"map_label", "Encuentro")
	add_to_group(&"interactables")
	for id: int in PROMPTS:
		_scenes[id] = EncounterProps.build(id, self)
	_shape = CollisionShape3D.new()
	_shape.shape = BoxShape3D.new()
	_shape.disabled = true
	add_child(_shape)
	var timer := Timer.new()
	timer.wait_time = TICK_S
	timer.autostart = true
	timer.timeout.connect(tick)
	add_child(timer)
	GlobalSignals.player_respawned.connect(clear)


## Un latido por segundo: retira el encuentro lejano o decide si sale otro.
func tick() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or GlobalSignals.is_player_dead:
		return
	var here := player.global_position
	if kind != Kind.NONE:
		if here.distance_to(global_position) > LEAVE_M:
			clear()
		return
	_elapsed += TICK_S
	var gone := here.distance_to(_last_spot)
	var stars: int = WantedManager.stars
	var busy: bool = runtime.is_busy() or _racing()
	if not Solver.can_trigger_encounter(_elapsed, gone, stars, busy):
		return
	_roll += ROLL_STEP
	var found := Solver.evaluate_encounter(CityConfig.neighborhood_at(here), here,
		_elapsed, gone, stars, busy, _roll)
	if found["triggered"]:
		open(found["kind"], found["anchor_pos"], found["reward"])


func _racing() -> bool:
	var race := get_tree().get_first_node_in_group(&"street_race")
	return race != null and race.is_active()


func open(new_kind: int, at: Vector3, new_reward: int) -> void:
	kind = new_kind
	reward = new_reward
	pending = true
	_prompt = PROMPTS[kind] % reward
	position = at
	add_to_group(&"map_markers")
	_show_scene(true)


func clear() -> void:
	if kind == Kind.NONE:
		return
	_settle()
	_show_scene(false)
	kind = Kind.NONE
	_last_spot = position
	_elapsed = 0.0


## Resuelto o retirado: ya no paga ni sale en el radar.
func _settle() -> void:
	pending = false
	if is_in_group(&"map_markers"):
		remove_from_group(&"map_markers")


func _show_scene(value: bool) -> void:
	var scene: Node3D = _scenes[kind]
	scene.visible = value
	scene.process_mode = PROCESS_MODE_INHERIT if value else PROCESS_MODE_DISABLED
	(_shape.shape as BoxShape3D).size = EncounterProps.SOLID[kind]
	_shape.position.y = EncounterProps.SOLID[kind].y * 0.5
	_shape.disabled = not value


## A pie, cerca y sin la policía encima: en plena persecución nadie te atiende.
func get_prompt(player) -> String:
	if not pending or WantedManager.stars > Solver.MAX_ALLOWED_DISPATCH_CODE \
			or not NpcInteraction.player_free(player) \
			or player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	return _prompt


func interact(player) -> String:
	if get_prompt(player) == "":
		return ""
	if kind == Kind.IMPROVISED_SPRINT_CHALLENGE:
		if not runtime.is_busy():
			_settle()
		return runtime.start(Contracts.sprint_contract(position, reward, _roll))
	_settle()
	if kind == Kind.LOST_CARGO_CRATE:
		_show_scene(false)
	SfxManager.play_money(global_position)
	GlobalMoney.add(reward)
	return THANKS[kind] % reward
