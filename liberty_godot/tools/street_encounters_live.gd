extends "res://tools/street_contracts_live.gd"
## Encuentros dinámicos en vivo: el nodo StreetEncounter del distrito cargado.
## Comparte montaje, tecla E y limpieza con la mitad de los contratos.


func _plan() -> Array[Callable]:
	return [_encounters, _sprint, _pursuit, _leave, _timer, _timer_fired]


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


func _sprint() -> void:
	_meet.open(Meet.IMPROVISED_SPRINT_CHALLENGE, Solver.yard_point(Vector2i(4, 3)), 500)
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


## Con todo cumplido, el siguiente lo saca el temporizador del propio nodo.
func _timer() -> void:
	_player.global_position = _runtime.boards[0].global_position + NEAR
	_due()
	_wait(90)


func _timer_fired() -> void:
	_check.call(_meet.kind != Meet.NONE and _meet.pending \
		and Solver.is_open_block(CityConfig.chunk_at(_meet.global_position)),
		"encuentros: el temporizador saca uno en una acera libre cercana (tipo %d)" % _meet.kind)
