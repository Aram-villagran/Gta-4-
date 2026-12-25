extends Node3D
## Mete los contratos callejeros en la partida: reparte las ofertas de los
## quioscos, avanza la sesión en cada tick, marca el destino en el mundo y en el
## radar, enseña objetivo y tiempo, y paga una sola vez. Morir y reaparecer anula
## el contrato. También monta el nodo de los encuentros dinámicos.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Solver := preload("res://scripts/world/street_contract_solver.gd")
const Director := preload("res://scripts/world/contract_session_director.gd")
const Board := preload("res://scripts/world/contract_board.gd")
const Encounter := preload("res://scripts/world/street_encounter.gd")
const Props := preload("res://scripts/world/street_race_props.gd")

const KIND_NAMES: Array[String] = [
	"Mensajería contrarreloj", "Entrega de vehículo limpio", "Patrulla de barrio",
	"Recuperación de mercancía", "Reto de sprint"]
const FAIL_TEXT := {
	&"timeout": "se acabó el tiempo",
	&"vehicle_wrecked": "el coche quedó destrozado",
	&"used_vehicle": "era una carrera a pie",
	&"abandoned": "lo has abandonado",
	&"died": "has caído por el camino",
}
## Blanco: ningún otro punto del radar lo usa.
const MAP_COLOR := Color(1.0, 1.0, 1.0)
const BEACON_HEIGHT := 60.0
## Tiempo que queda en pantalla el resultado de un contrato.
const RESULT_S := 6.0
## El de un encuentro es más corto: puede tapar el reloj de un contrato en curso.
const NOTICE_S := 3.0
## Primo con 100: recorre todas las clases del reparto de cada barrio.
const ROLL_STEP := 37

var director: Director = null
var boards: Array[Board] = []
var encounter: Encounter = null
var beacon: Node3D = null
var label: Label = null
var _crate: MeshInstance3D = null
var _roll := 0
var _shown_second := -1
var _result_left := 0.0


func _ready() -> void:
	director = Director.new()
	director.name = "Session"
	add_child(director)
	_build_beacon()
	_build_label()
	for block in Solver.BOARD_BLOCKS:
		var board := Board.new()
		board.name = "ContractBoard%d" % (boards.size() + 1)
		board.runtime = self
		board.position = Solver.yard_point(block)
		add_child(board)
		boards.append(board)
	_refresh_offers()
	encounter = Encounter.new()
	encounter.name = "StreetEncounter"
	encounter.runtime = self
	add_child(encounter)
	GlobalSignals.player_respawned.connect(_on_player_respawned)


## Fuera del árbol no queda ni contrato en marcha ni marca de destino.
func _exit_tree() -> void:
	if is_busy():
		_close("")


func is_busy() -> bool:
	return director.state == Director.SessionState.ACTIVE


func start(contract: Dictionary) -> String:
	if not director.start_contract(contract):
		return "Termina antes el contrato en curso"
	_shown_second = -1
	_result_left = 0.0
	_place_beacon()
	return "Aceptado: " + _goal()


func abandon() -> String:
	return _fail(&"abandoned")


## Aviso suelto, el de un encuentro resuelto. Al acabar vuelve el objetivo.
func announce(text: String) -> void:
	label.text = text
	label.visible = true
	_result_left = NOTICE_S
	_shown_second = -1


func _physics_process(delta: float) -> void:
	if _result_left > 0.0:
		_result_left -= delta
		label.visible = _result_left > 0.0
	if is_busy():
		_step(delta)


func _step(delta: float) -> void:
	var body := get_tree().get_first_node_in_group(&"player") as Node3D
	if body == null or GlobalSignals.is_player_dead:
		return
	var car := get_tree().get_first_node_in_group(&"player_vehicle") as Node3D
	var health := 1.0
	if car != null:
		body = car
		var salud := car.get_node_or_null(^"VehicleHealth")
		if salud != null:
			health = salud.get_health_percent()
	var stop := director.stop_index
	match director.step_contract(delta, body.global_position, car != null, health, WantedManager.stars):
		Director.SessionState.COMPLETED:
			_pay()
		Director.SessionState.FAILED:
			_fail(director.last_fail_reason)
		_:
			if director.stop_index != stop:
				_place_beacon()
			_show_progress(car != null, health)


func _pay() -> void:
	var amount := director.last_payout
	var text := "%s: completado, +$%d" % [KIND_NAMES[director.active_kind], amount]
	SfxManager.play_money(director.stops.back())
	_close(text)
	GlobalMoney.add(amount)
	preload("res://scripts/world/save_session.gd").contract_paid(self)


func _fail(reason: StringName) -> String:
	var text := "%s: fallido, %s" % [KIND_NAMES[director.active_kind], FAIL_TEXT[reason]]
	_close(text)
	return text


func _on_player_respawned() -> void:
	if is_busy():
		_fail(&"died")


## Fin del contrato, sea cual sea: la sesión vuelve a reposo antes de cobrar,
## así que no se puede pagar dos veces.
func _close(text: String) -> void:
	director.reset_session()
	beacon.visible = false
	beacon.remove_from_group(&"map_markers")
	label.text = text
	label.visible = text != ""
	_result_left = RESULT_S
	_refresh_offers()


func _refresh_offers() -> void:
	for i in boards.size():
		_roll += ROLL_STEP
		var board := boards[i]
		board.offer = Solver.generate_contract(CityConfig.NEIGHBORHOODS[i], board.position, _roll)
		board.prompt = "E — %s (base $%d)" % [
			KIND_NAMES[board.offer["kind"]], board.offer["base_payout"]]


## Qué hay que hacer ahora mismo, según la clase y la parada.
func _goal() -> String:
	var stop: Vector3 = director.stops[director.stop_index]
	var barrio := String(CityConfig.neighborhood_at(stop)).capitalize()
	match director.active_kind:
		Solver.ContractKind.TIMED_COURIER:
			return "lleva el paquete a %s" % barrio
		Solver.ContractKind.CLEAN_VEHICLE_DELIVERY:
			return "entrega un coche sin golpes en %s" % barrio
		Solver.ContractKind.DISTRICT_PATROL_ESCORT:
			return "patrulla %s, control %d de %d" % [
				barrio, director.stop_index + 1, director.stops.size()]
		Solver.ContractKind.STREET_RECOVERY:
			return "recoge a pie la caja en %s" % barrio if director.stop_index == 0 \
				else "devuelve la caja al punto de contratos"
	return "corre a pie hasta la meta"


## Objetivo y tiempo restante. El texto se rehace una vez por segundo.
func _show_progress(driving: bool, health: float) -> void:
	var second := ceili(director.remaining_time_s)
	if second == _shown_second or _result_left > 0.0:
		return
	_shown_second = second
	var text := "%s: %s · %d:%02d" % [
		KIND_NAMES[director.active_kind], _goal(), second / 60, second % 60]
	if director.active_kind == Solver.ContractKind.CLEAN_VEHICLE_DELIVERY:
		text += " · coche al %d %%" % roundi(health * 100.0) if driving else " · súbete a un coche"
	label.text = text
	label.visible = true


func _place_beacon() -> void:
	beacon.position = director.stops[director.stop_index]
	beacon.visible = true
	beacon.add_to_group(&"map_markers")
	_crate.visible = director.active_kind == Solver.ContractKind.STREET_RECOVERY \
		and director.stop_index == 0


## Columna de luz más alta que los edificios, para verla desde otra calle.
func _build_beacon() -> void:
	beacon = Node3D.new()
	beacon.name = "ContractBeacon"
	beacon.visible = false
	beacon.set_meta(&"map_color", MAP_COLOR)
	beacon.set_meta(&"map_label", "Destino")
	add_child(beacon)
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	light.albedo_color = Color(MAP_COLOR, 0.3)
	Props.add_box(beacon, "Beam", Vector3(1.2, BEACON_HEIGHT, 1.2),
		Vector3(0.0, BEACON_HEIGHT * 0.5, 0.0), light).cast_shadow = \
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Props.add_label(beacon, "DESTINO", Vector3(0.0, 3.2, 0.0), 64, MAP_COLOR)
	_crate = Props.add_box(beacon, "Crate", Vector3(0.9, 0.9, 0.9),
		Vector3(0.0, 0.45, 0.0), PbrMaterials.wood())


func _build_label() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ContractUI"
	add_child(layer)
	label = Label.new()
	label.visible = false
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 24.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", MAP_COLOR)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", 6)
	layer.add_child(label)
