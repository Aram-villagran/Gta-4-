extends "res://tools/h5_contact_arcs_stage.gd"
## El arco de Doña Lupe entero, jugado en el distrito cargado: sus tres misiones
## encadenadas, su favor, el fallo, el abandono, la muerte y el guardado.

const SAVE_PATH := "user://liberty_contact_arcs_test.json"

var _car: VehicleBody3D = null


func _plan() -> Array[Callable]:
	return [_contacts, _clothes, _walk, _walk_paid, _time_out, _abandon, _death, _clean_run, _van,
		_van_driven, _van_done, _shop, _save]


func _contacts() -> void:
	var ready := true
	for id: StringName in Solver.CONTACTS:
		var near := _stand(id)
		_arcs.tick(0.1)
		var contact = _arcs.contacts[id]
		ready = ready and near.begins_with("E — %s: " % Solver.CONTACTS[id]["name"]) \
			and not _stand(id, 6.0).contains(Solver.CONTACTS[id]["name"]) and contact.visible and contact.is_in_group(&"map_markers") \
			and contact.get_node(^"Visual").has_rig() and not contact.is_in_group(&"pedestrians")
	_check.call(ready, "arcos: cada contacto está en su banqueta, en el minimapa y ofrece su encargo con E")


## La prenda sigue al mismo esqueleto y tapa del tobillo al cuello.
func _clothes() -> void:
	var bare: Array[String] = []
	for id: StringName in Solver.CONTACTS:
		var outfit = _arcs.contacts[id].find_child("Outfit", true, false)
		var box: AABB = outfit.get_aabb() if outfit != null else AABB()
		if outfit == null or outfit.get_node(outfit.skeleton) is not Skeleton3D \
				or box.position.y > 0.05 or box.end.y < 1.35:
			bare.append("%s %s" % [id, box])
	_check.call(bare.is_empty(), "arcos: los cuatro contactos van vestidos de pies a cuello %s" % [bare])


func _walk() -> void:
	_accept(LUPE, 0)
	_check.call(_arcs.active == LUPE and _text().contains("Tres encargos a pie") \
		and _text().contains("1:30") and _arcs.view.marks() == 1,
		"arcos: E acepta y se ven objetivo, tiempo y destino (%s)" % _text().replace("\n", " / "))
	var refusal := _stand(NACHO)
	_press_e()
	_check.call(refusal == "Termina primero el encargo de Doña Lupe" and _arcs.active == LUPE,
		"arcos: con un encargo en curso ningún otro contacto da misión")
	var label: Label = _arcs.view._label
	var writes := 0
	for i in 30:
		label.text = ""
		_arcs.tick(0.1)
		writes += int(label.text != "")
	_check.call(writes >= 2 and writes <= 4, "arcos: el rótulo se redacta una vez por segundo (%d en 3 s)" % writes)
	_go(_arcs.pending[1])
	_player.global_position = _arcs.pending[0] + FEET
	_check.call(_arcs.pending.size() == 3, "arcos: la segunda parada no cuenta antes que la primera")
	_wait(20)


func _walk_paid() -> void:
	_check.call(_arcs.pending.size() == 2, "arcos: la llegada la ve el reloj del juego, sin ayuda de la prueba")
	for i in 5:
		_go(_arcs.pending[0] if _arcs.is_busy() else _player.global_position - FEET)
	_check.call(_money.money == 350 and _reputation(LUPE) == 30 and _arcs.view.marks() == 0 \
		and _text().contains("+$250") and _stand(LUPE).contains("La cobranza"),
		"arcos: cumplir paga una sola vez, sube la reputación y abre la siguiente misión ($%d)" % _money.money)


func _time_out() -> void:
	_accept(LUPE, 0)
	_arcs.tick(200.0)
	_check.call(not _arcs.is_busy() and _money.money == 100 and _text().contains("tiempo") \
		and _stand(LUPE).contains("Tres encargos a pie"),
		"arcos: sin tiempo se falla sin cobrar y el contacto lo vuelve a ofrecer")


func _abandon() -> void:
	_accept(LUPE, 0)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_BACKSPACE
	key.pressed = true
	_tree.root.push_input(key)
	_check.call(not _arcs.is_busy() and _arcs.view.marks() == 0 and _reputation(LUPE) == 0 \
		and _text().contains("abandonado"), "arcos: Retroceso abandona el encargo y apaga el destino")


func _death() -> void:
	_accept(LUPE, 0)
	_signals.set("is_player_dead", true)
	_arcs.tick(0.1)
	_signals.set("is_player_dead", false)
	_check.call(not _arcs.is_busy() and _money.money == 100 and _text().contains("Has caído"),
		"arcos: morir anula el encargo sin pagar")


func _clean_run() -> void:
	_wanted.set_stars(1)
	_accept(LUPE, 30)
	var refused: bool = not _arcs.is_busy()
	_wanted.set_stars(0)
	_accept(LUPE, 30)
	_wanted.set_stars(1)
	_arcs.tick(0.1)
	var failed: bool = not _arcs.is_busy() and _text().contains("fichó")
	_wanted.set_stars(0)
	_accept(LUPE, 30)
	_go(_arcs.pending[0])
	_go_home(LUPE)
	_check.call(refused and failed and _money.money == 400 and _reputation(LUPE) == 60,
		"arcos: la cobranza no admite búsqueda y paga al volver en Código 0")


func _van() -> void:
	_accept(LUPE, 60)
	_car = _arcs.pool.lent(ERRAND)
	_check.call(_car.vehicle_class == "van_cargo" and not _car.is_in_group(&"traffic") \
		and _car.has_meta(&"parked") and _arcs.view.marks() == 4,
		"arcos: Doña Lupe presta una furgoneta aparcada y enciende los cuatro repartos")
	_go(_arcs.pending[0] + Vector3(60.0, 0.0, 0.0))  # más lejos perdería la furgoneta
	_player.global_position = _arcs.pending[0] + FEET
	_car.global_position.x -= 60.0
	_arcs.tick(0.1)
	_go_home(LUPE)
	_board(_car)


func _van_driven() -> void:
	var on_foot: int = _arcs.pending.size()
	for i in [2, 0, 1, 0]:
		_drive(_car, _arcs.pending[i])
	var delivered: bool = _arcs.step == 1
	_drive(_car, _arcs.pending[0])
	_check.call(on_foot == 4 and delivered and _money.money == 550 and _arcs.arc_closed(LUPE),
		"arcos: el reparto cuenta en cualquier orden, solo con la furgoneta, y cierra el arco")
	_wait(BOARDING)


func _van_done() -> void:
	_check.call(_player.active and _district.get("_vehicle") == null \
		and not _car.is_in_group(&"vehicles") and not _car.controlled \
		and _car.has_meta(&"parked"),
		"arcos: al entregar el vehículo el jugador se baja, queda aparcado y ya no puede llevárselo")


func _shop() -> void:
	_set_money(100)
	_player.health = 40.0
	_player.armor = 0.0
	var offer := _stand(LUPE)
	_press_e()
	var cured: bool = _player.health == _player.MAX_HEALTH and _money.money == 90
	_press_e()
	_check.call(offer.contains("te cura") and cured and _player.armor == _player.MAX_ARMOR \
		and _money.money == 40, "arcos: favor de Doña Lupe, curación completa por $10 y chaleco por $50")


## Guardar con el arco cerrado y otro a medias, empezar de cero y cargar.
func _save() -> void:
	_arcs.restore_state({"comerciante": 100, "corredor": 30})
	var service := SaveService.new()
	service.set_path(SAVE_PATH)
	var registered: bool = _arcs.register_save(service) and service.save()
	_accept(NACHO, 0)
	var blank: bool = not _arcs.arc_closed(LUPE) and _arcs.is_busy()
	_player.health = 50.0
	_check.call(registered and blank and service.restore_all() and service.erase() \
		and not _arcs.is_busy() and _arcs.arc_closed(LUPE) and _reputation(VALE) == 30 \
		and _stand(LUPE).contains("te cura") and _stand(VALE).contains("La nocturna"),
		"arcos: guardar y cargar conserva reputación, favor y misión abierta")
