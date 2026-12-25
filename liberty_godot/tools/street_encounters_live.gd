extends "res://tools/street_contracts_live.gd"
## Encuentros dinámicos en vivo: el nodo StreetEncounter del distrito cargado.
## Comparte montaje, tecla E y limpieza con la mitad de los contratos.

const SEDAN_PATH := "res://scenes/vehicle/sedan.tscn"

var _car: Node3D = null


func _plan() -> Array[Callable]:
	return [_scenery, _encounters, _notice, _sprint, _pursuit, _leave, _underground, _first,
		_park, _parked, _timer, _timer_fired]


## Sin cuerpos en ropa interior, y donde hay choque se ve algo contra lo que chocar.
func _scenery() -> void:
	var people := 0
	var walls := 0
	for kind: int in _meet._scenes:
		var scene: Node3D = _meet._scenes[kind]
		people += scene.find_children("*", "Skeleton3D", true, false).size()
		var seen := false
		for mesh: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			seen = seen or (mesh.transform * mesh.get_aabb()).has_point(Vector3(0.0, 0.6, 0.0))
		walls += 0 if seen else 1
	_check.call(_meet._scenes.size() == 4 and people == 0 and walls == 0,
		"encuentros: decorados sin figurantes (%d) ni choques invisibles (%d)" % [people, walls])


## Los tres encuentros de ayuda: se ven, se resuelven con E y pagan una vez.
func _encounters() -> void:
	var spot := Solver.yard_point(Vector2i(4, 3))
	for kind: int in [Meet.BROKEN_DOWN_MOTORIST, Meet.STREET_FOOD_RUSH, Meet.LOST_CARGO_CRATE]:
		_meet.open(kind, spot, 300 + kind)
		var shown: bool = _meet._scenes[kind].is_visible_in_tree() and _meet.is_in_group(MARKERS)
		var prompt := _prompt_at(spot + NEAR + Vector3(0.0, 0.0, 1.0))
		var before: int = _money.money
		_press_e()
		_press_e()
		_check.call(shown and prompt == _meet._prompt and _money.money - before == 300 + kind \
			and not _meet.is_in_group(MARKERS),
			"encuentros: el tipo %d se ve y paga una sola vez (%s)" % [kind, prompt])
		_meet.clear()


## A pie el HUD pisa los avisos: el premio se lee en la etiqueta de los contratos,
## también con un contrato en curso, y después vuelve el objetivo.
func _notice() -> void:
	var spot := Solver.yard_point(Vector2i(4, 3))
	_start(Kind.TIMED_COURIER)
	for busy: bool in [true, false]:
		_meet.open(Meet.BROKEN_DOWN_MOTORIST, spot, 60)
		_prompt_at(spot + NEAR + Vector3(0.0, 0.0, 1.0))
		_press_e()
		_runtime._physics_process(1.0)
		var label: Label = _runtime.label
		var read: bool = label.is_visible_in_tree() and label.text.contains("+$60")
		_runtime._physics_process(2.5)
		var after: bool = label.visible == busy and (not busy or label.text.contains("Mensajería"))
		_check.call(read and after,
			"encuentros: el premio se lee en pantalla y luego se retira (contrato: %s)" % busy)
		_meet.clear()
		if busy:
			_runtime.abandon()


func _sprint() -> void:
	_meet.open(Meet.IMPROVISED_SPRINT_CHALLENGE, Solver.yard_point(Vector2i(4, 3)), 500)
	var offered := _prompt_at(_meet.global_position + NEAR)
	_runtime.start(_runtime.boards[0].offer)
	var silent := _prompt_at(_meet.global_position + NEAR)
	_runtime.abandon()
	_check.call(offered == _meet._prompt and silent != offered,
		"encuentros: con un contrato en curso no se ofrece el reto de sprint")
	_prompt_at(_meet.global_position + NEAR)
	_press_e()
	var racing: bool = _runtime.is_busy() and _runtime.director.active_kind == Kind.STREET_SPRINT \
		and not _meet.pending
	var before: int = _money.money
	_player.global_position = _runtime.beacon.global_position + FEET
	_runtime._physics_process(1.0)
	_check.call(racing and not _runtime.is_busy() and _money.money - before >= 500,
		"encuentros: el reto de sprint es una carrera a pie que paga en la meta ($%d)" % (
			_money.money - before))
	_meet.clear()


func _pursuit() -> void:
	_meet.open(Meet.LOST_CARGO_CRATE, Solver.yard_point(Vector2i(4, 3)), 660)
	var spot: Vector3 = _meet.global_position + NEAR
	var calm := _prompt_at(spot)
	_wanted.set_stars(2)
	var chased := _prompt_at(spot)
	_meet.clear()
	_due()
	_meet.tick()
	var none_chased: bool = _meet.kind == Meet.NONE
	_wanted.set_stars(0)
	var race = _tree.get_first_node_in_group(&"street_race")
	race.set("_active", true)
	_meet.tick()
	race.set("_active", false)
	_check.call(calm != "" and chased != calm and none_chased and _meet.kind == Meet.NONE,
		"encuentros: en persecución o en carrera ni salen ni se resuelven")


## Enfriamiento cumplido y último encuentro lejos.
func _due() -> void:
	_meet._elapsed = Encounters.MIN_COOLDOWN_S
	_meet._last_spot = _player.global_position + Vector3(400.0, 0.0, 0.0)


func _leave() -> void:
	_meet.open(Meet.STREET_FOOD_RUSH, Solver.yard_point(Vector2i(4, 3)), 470)
	_player.global_position = _meet.global_position + FEET + Vector3(-100.0, 0.0, 0.0)
	_meet.tick()
	var kept: bool = _meet.kind == Meet.STREET_FOOD_RUSH
	_player.global_position.x -= 100.0
	_meet.tick()
	var gone: bool = _meet.kind == Meet.NONE and not _meet.is_in_group(MARKERS)
	_meet.tick()
	_check.call(kept and gone and _meet.kind == Meet.NONE,
		"encuentros: se retira a más de 180 m y no sale otro sin enfriamiento")


## Dentro de una tienda enterrada, el encuentro de la calle espera y no sale otro.
func _underground() -> void:
	var spot := Solver.yard_point(Vector2i(4, 3))
	_meet.open(Meet.LOST_CARGO_CRATE, spot, 120)
	_player.global_position = spot + Vector3(20.0, -200.0, 0.0)
	_meet.tick()
	var kept: bool = _meet.pending
	_meet.clear()
	_due()
	_meet.tick()
	_check.call(kept and _meet.kind == Meet.NONE,
		"encuentros: entrar en un interior enterrado ni lo borra ni saca otro")
	_player.global_position = spot + NEAR
	_meet._elapsed = 0.0  # que el temporizador no saque otro mientras _park espera


## Partida nueva sin salir del núcleo: al primero le basta el tiempo.
func _first() -> void:
	var other = _meet.get_script().new()
	other.runtime = _runtime
	_tree.root.add_child(other)
	_player.global_position = FEET
	other.tick()
	var early: bool = other.kind != Meet.NONE
	other._elapsed = Encounters.MIN_COOLDOWN_S
	other.tick()
	_check.call(not early and other.kind != Meet.NONE,
		"encuentros: el primero sale en el núcleo a los 75 s, sin alejarse 180 m")
	other.free()


## Sedán real aparcado en la acera donde tocaría el siguiente encuentro.
func _park() -> void:
	_player.global_position = _runtime.boards[0].global_position + NEAR
	_car = load(SEDAN_PATH).instantiate()
	_car.set("freeze", true)
	_tree.root.add_child(_car)
	_car.global_position = Vector3(1.7, 0.6, 0.0) + Encounters.compute_encounter_anchor(
		_player.global_position, _meet._roll + _meet.ROLL_STEP)
	_wait(5)


func _parked() -> void:
	_due()
	_meet.tick()
	var blocked: bool = _meet.kind == Meet.NONE
	_meet.tick()
	_check.call(blocked and _meet.kind != Meet.NONE,
		"encuentros: no aparece dentro de un coche aparcado y prueba en otra acera")
	_meet.clear()
	_car.free()


## Con todo cumplido, el siguiente lo saca el temporizador del propio nodo.
func _timer() -> void:
	_player.global_position = _runtime.boards[0].global_position + NEAR
	_due()
	_wait(90)


func _timer_fired() -> void:
	_check.call(_meet.kind != Meet.NONE and _meet.pending \
		and Solver.is_open_block(CityConfig.chunk_at(_meet.global_position)),
		"encuentros: el temporizador saca uno en una acera libre cercana (tipo %d)" % _meet.kind)
