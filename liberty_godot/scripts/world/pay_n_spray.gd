extends Node3D
## Taller Pay 'n' Spray: garaje abierto con cartel luminoso. Al aparcar dentro
## un vehículo dañado durante 2 s cobra $150 (según el barrio), lo repara al 100 %,
## lo repinta de un color aleatorio y baja hasta 3 niveles el Código de Despacho.

const VehiclePaint := preload("res://scripts/visual/vehicle_paint.gd")
const DispatchResponseSolver := preload("res://scripts/police/dispatch_response_solver.gd")
const MxDistrictEconomy := preload("res://scripts/world/mx_district_economy.gd")

const COST := 150
const SERVICE_TIME := 2.0
const RETRY_DELAY := 5.0
const GARAGE_WIDTH := 12.0
const GARAGE_DEPTH := 12.0
const WALL_HEIGHT := 4.6
const ZONE_HALF_X := 4.2
const ZONE_HALF_Z := 5.6
const ZONE_MAX_Y := 2.5
## El grupo "vehicles" se reescanea como mucho a este ritmo.
const SEARCH_INTERVAL := 0.25

var _vehicle = null
var _cached_vehicle = null
var _search_timer := 0.0
var _timer := SERVICE_TIME
var _serving := false
var _retry_cooldown := 0.0
var _message := ""
var _message_timer := 0.0
var _status: Label3D = null
var _sign_light: OmniLight3D = null
var _concrete: StandardMaterial3D
var _sign_material: StandardMaterial3D


func _ready() -> void:
	_concrete = PbrMaterials.concrete()
	_sign_material = _material(Color(0.95, 0.72, 0.12), 0.4, 0.1)
	_sign_material.emission_enabled = true
	_sign_material.emission = Color(1.0, 0.72, 0.15)
	_sign_material.emission_energy_multiplier = 3.2
	_build_structure()
	_build_sign()
	var wave: int = DayNight.wave_at(global_position)
	DayNight.register_emissive(_sign_material, 3.2, wave)
	DayNight.register_light(_sign_light, 3.2, wave)


func _physics_process(delta: float) -> void:
	_retry_cooldown = maxf(_retry_cooldown - delta, 0.0)
	_update_message(delta)

	var vehicle = _refresh_vehicle(delta)
	_vehicle = vehicle
	if vehicle == null:
		_serving = false
		_timer = SERVICE_TIME
		_update_status("")
		return

	if not _serving:
		if _retry_cooldown > 0.0:
			return
		_serving = true
		_timer = SERVICE_TIME

	_timer -= delta
	_update_status("Reparando… %.1f s" % maxf(_timer, 0.0))
	if _timer <= 0.0:
		_finish_service(vehicle)


## Texto que el HUD muestra mientras hay un vehículo en el taller. El jugador que
## pasa el hub no hace falta: el servicio depende del coche aparcado.
func get_prompt(_player = null) -> String:
	if _message_timer > 0.0 and _message != "":
		return _message
	if _vehicle == null or not is_instance_valid(_vehicle):
		return ""
	var health = _vehicle.get_node_or_null("VehicleHealth")
	if health == null:
		return ""
	if _serving:
		return "Pay 'n' Spray — reparando… %.1f s" % maxf(_timer, 0.0)
	if _retry_cooldown > 0.0 or not health.is_damaged():
		return ""
	return "Pay 'n' Spray — aparca 2 s para reparar por $%d" % price()


## Tarifa del barrio donde está el taller.
func price() -> int:
	return MxDistrictEconomy.price_at(COST, global_position, MxDistrictEconomy.WORKSHOP)


## El hub exige interact(): aquí el servicio es aparcar y E solo repite el aviso.
func interact(_player = null) -> String:
	return get_prompt()


func is_serving() -> bool:
	return _serving


## Devuelve el vehículo cacheado y solo reescanea el grupo cada
## SEARCH_INTERVAL, o al instante si la referencia cacheada dejó de ser válida.
func _refresh_vehicle(delta: float):
	_search_timer -= delta
	if _cached_vehicle != null and is_instance_valid(_cached_vehicle) \
			and _cached_vehicle.is_in_group(&"player_vehicle") \
			and _search_timer > 0.0:
		return _cached_vehicle
	_search_timer = SEARCH_INTERVAL
	_cached_vehicle = _find_vehicle()
	return _cached_vehicle


## Recorrido único del grupo: AiScheduler reutiliza la lista cacheada del frame.
func _find_vehicle():
	for node in AiScheduler.nodes(&"vehicles"):
		if not is_instance_valid(node):
			continue
		# Solo el coche que conduce el jugador: meter a empujones un coche
		# ajeno en el taller no debe repararlo ni limpiar el reporte policial.
		if not node.is_in_group(&"player_vehicle"):
			continue
		var local: Vector3 = to_local(node.global_position)
		if absf(local.x) > ZONE_HALF_X or absf(local.z) > ZONE_HALF_Z:
			continue
		if local.y < -1.0 or local.y > ZONE_MAX_Y:
			continue
		# Los coches sanos que cruzan el garaje no bloquean el servicio.
		if not _needs_service(node):
			continue
		return node
	return null


func _needs_service(vehicle) -> bool:
	var health = vehicle.get_node_or_null("VehicleHealth")
	return health != null and health.has_method("is_damaged") and health.is_damaged()


func _finish_service(vehicle) -> void:
	_serving = false
	_timer = SERVICE_TIME
	var health = vehicle.get_node_or_null("VehicleHealth") \
		if is_instance_valid(vehicle) else null
	# El jugador pudo bajarse o dejar de ser su coche durante los 2 s: entonces
	# no se cobra ni se toca el vehículo.
	if health == null or not vehicle.is_in_group(&"player_vehicle") \
			or not health.has_method("is_damaged") or not health.is_damaged():
		return
	if not GlobalMoney.spend(price()):
		_retry_cooldown = RETRY_DELAY
		_set_message("Pay 'n' Spray — sin dinero (necesitas $%d)" % price())
		_update_status("Sin dinero")
		return

	if health.has_method("repair"):
		health.repair()
	VehiclePaint.repaint(vehicle, VehiclePaint.random_color())
	WantedManager.set_stars(DispatchResponseSolver.workshop_code(WantedManager.stars))
	_retry_cooldown = 2.0
	_set_message("Pay 'n' Spray — reparado y repintado · -$%d" % price())
	_update_status("¡Listo!")
	SfxManager.play_money(global_position)


func _set_message(text: String) -> void:
	_message = text
	_message_timer = 4.5


func _update_message(delta: float) -> void:
	if _message_timer <= 0.0:
		return
	_message_timer -= delta
	if _message_timer <= 0.0:
		_message = ""


func _update_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _build_structure() -> void:
	var half_depth := GARAGE_DEPTH * 0.5
	# Suelo a ras de acera para que el coche entre sin escalón.
	_add_static_box("GarageFloor", Vector3(GARAGE_WIDTH, 0.2, GARAGE_DEPTH),
		Vector3(0.0, -0.09, 0.0), _concrete)
	_add_static_box("GarageBackWall", Vector3(GARAGE_WIDTH, WALL_HEIGHT, 0.5),
		Vector3(0.0, WALL_HEIGHT * 0.5, -half_depth + 0.25), _concrete)
	for side in [-1.0, 1.0]:
		_add_static_box("GarageSide%d" % int(side),
			Vector3(0.5, WALL_HEIGHT, GARAGE_DEPTH),
			Vector3(side * (GARAGE_WIDTH * 0.5 - 0.25), WALL_HEIGHT * 0.5, 0.0),
			_concrete)
	_add_static_box("GarageRoof", Vector3(GARAGE_WIDTH, 0.4, GARAGE_DEPTH),
		Vector3(0.0, WALL_HEIGHT + 0.2, 0.0), PbrMaterials.roof())

	var light := OmniLight3D.new()
	light.name = "GarageLamp"
	light.light_color = Color(1.0, 0.94, 0.82)
	light.light_energy = 4.0
	light.omni_range = 15.0
	light.position = Vector3(0.0, WALL_HEIGHT - 0.4, 0.0)
	add_child(light)

	var bay := _material(Color(0.85, 0.78, 0.2), 0.6, 0.0)
	for side in [-1.0, 1.0]:
		_add_box("BayLine%d" % int(side), Vector3(0.18, 0.02, GARAGE_DEPTH - 1.5),
			Vector3(side * 2.6, 0.03, 0.0), bay)


func _build_sign() -> void:
	var front := GARAGE_DEPTH * 0.5
	_add_box("SignBoard", Vector3(9.0, 1.7, 0.3),
		Vector3(0.0, WALL_HEIGHT + 1.3, front - 0.15), _sign_material)

	var label := Label3D.new()
	label.name = "SignText"
	label.text = "PAY 'N' SPRAY"
	label.font_size = 64
	label.pixel_size = 0.011
	label.modulate = Color(0.14, 0.09, 0.02)
	label.position = Vector3(0.0, WALL_HEIGHT + 1.3, front + 0.02)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)

	_status = Label3D.new()
	_status.name = "Status"
	_status.font_size = 48
	_status.pixel_size = 0.01
	_status.modulate = Color(1.0, 0.9, 0.55)
	_status.outline_size = 12
	_status.outline_modulate = Color(0.05, 0.03, 0.0)
	_status.position = Vector3(0.0, WALL_HEIGHT - 0.5, front + 0.1)
	_status.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_status)

	_sign_light = OmniLight3D.new()
	_sign_light.light_color = Color(1.0, 0.74, 0.2)
	_sign_light.light_energy = 3.2
	_sign_light.omni_range = 18.0
	_sign_light.shadow_enabled = false
	_sign_light.position = Vector3(0.0, WALL_HEIGHT + 1.2, front + 1.2)
	add_child(_sign_light)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = position3
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _add_static_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
