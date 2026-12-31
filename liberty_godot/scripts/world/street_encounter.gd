extends StaticBody3D
## Encuentro dinámico: un único nodo que aparece en la acera de una manzana
## vecina, espera a que el jugador lo resuelva a pie con E y se retira cuando se
## aleja. Paga una vez y no vuelve a salir otro hasta pasar el enfriamiento y la
## distancia de dynamic_encounter_solver.gd. Se consulta una vez por segundo.

const LightFrame := preload("res://scripts/core/light_frame.gd")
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
## Los interiores están enterrados a -200 m: por debajo de esto no hay calle.
const UNDERGROUND_Y := -50.0
## Hueco que necesita el decorado más grande y capa de los vehículos.
const CLEARANCE := Vector3(4.4, 2.0, 3.0)
const VEHICLE_LAYER := 2
const MAP_COLOR := Color(1.0, 1.0, 0.2)
const PROMPTS := {
	Kind.BROKEN_DOWN_MOTORIST: "E — Arrancar el coche averiado ($%d)",
	Kind.STREET_FOOD_RUSH: "E — Reponer el puesto de comida ($%d)",
	Kind.IMPROVISED_SPRINT_CHALLENGE: "E — Aceptar el reto de sprint (base $%d)",
	Kind.LOST_CARGO_CRATE: "E — Recoger la caja perdida ($%d)",
}
const THANKS := {
	Kind.BROKEN_DOWN_MOTORIST: "El motor arranca: +$%d",
	Kind.STREET_FOOD_RUSH: "Puesto abastecido: +$%d",
	Kind.LOST_CARGO_CRATE: "Caja recuperada: +$%d",
}

var runtime = null
var kind: int = Kind.NONE
## Verdadero hasta que se resuelve: después el decorado se queda, sin premio.
var pending := false
var reward := 0
var _prompt := ""
var _roll := 0
var _elapsed := 0.0
## Sitio del último encuentro. Nace lejos para que el primero solo espere el tiempo
## y finito porque el solver trata INF como distancia cero.
var _last_spot := Vector3(0.0, 0.0, 1.0e6)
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
	timer.timeout.connect(LightFrame.run.bind(tick))
	add_child(timer)
	GlobalSignals.player_respawned.connect(clear)


## Un latido por segundo: retira el encuentro lejano o decide si sale otro. Dentro
## de un interior enterrado espera: la calle sigue como el jugador la dejó.
func tick() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or GlobalSignals.is_player_dead:
		return
	var here := player.global_position
	if here.y < UNDERGROUND_Y:
		return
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
	if found["triggered"] and _free_of_vehicles(found["anchor_pos"]):
		open(found["kind"], found["anchor_pos"], found["reward"])


## Un cuerpo sólido que aparece dentro de un coche aparcado lo vuelca.
func _free_of_vehicles(at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = BoxShape3D.new()
	(query.shape as BoxShape3D).size = CLEARANCE
	query.transform.origin = at + Vector3(0.0, CLEARANCE.y * 0.5, 0.0)
	query.collision_mask = VEHICLE_LAYER
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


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
	if kind == Kind.IMPROVISED_SPRINT_CHALLENGE and runtime.is_busy():
		return ""
	return _prompt


## El premio se anuncia en la etiqueta de los contratos y no en el texto devuelto,
## porque a pie el HUD lo pisa en el tick siguiente.
func interact(player) -> String:
	if get_prompt(player) == "":
		return ""
	_settle()
	if kind == Kind.IMPROVISED_SPRINT_CHALLENGE:
		return runtime.start(Contracts.sprint_contract(position, reward, _roll))
	if kind == Kind.LOST_CARGO_CRATE:
		_show_scene(false)
	SfxManager.play_money(global_position)
	GlobalMoney.add(reward)
	runtime.announce(THANKS[kind] % reward)
	return ""
