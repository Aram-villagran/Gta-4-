extends Node3D
## Piso franco: al entrar guarda el coche, cura y limpia la búsqueda. Con la
## policía detrás no se puede usar. Dormir en la cama adelanta seis horas.

const PROMPT_RANGE := 3.0
const HOURS_ADVANCED := 6.0

const GLASS := Color(0.07, 0.10, 0.14)
const NEON := Color(1.0, 0.28, 0.58)
const LAMP := Color(1.0, 0.55, 0.78)

const DOOR_OFFSET := Vector3(0.0, 0.0, 4.0)
const GARAGE_OFFSET := Vector3(7.4, 0.05, 1.0)
const GARAGE_EXIT_OFFSET := Vector3(7.4, 0.05, 6.6)
const FOOT_OFFSET := Vector3(1.6, 0.92, 0.9)
const BED_SCRIPT := preload("res://scripts/world/safehouse_bed.gd")
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const BED_OFFSET := Vector3(5.8, 0.12, -0.45)
const ENTER_MESSAGE := "Piso franco: salud al 100 % y sin reporte policial"

var _anchor := Vector3(-25.0, 0.18, 50.0)
var _built := false
var _open := false
var _last_message := ""
var _stored_vehicle: WeakRef = null
var _brick: StandardMaterial3D
var _trim: StandardMaterial3D
var _metal: StandardMaterial3D
var _glass: StandardMaterial3D
var _neon: StandardMaterial3D


func _enter_tree() -> void:
	add_to_group("safehouse")
	add_to_group("interactables")
	global_position = _anchor


func _ready() -> void:
	_build()


func _exit_tree() -> void:
	# El vehículo pertenece a la escena. Aquí solo se suelta la referencia débil.
	_stored_vehicle = null


## Coloca el piso franco en el mundo. El ancla es el centro de la fachada.
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	position = anchor


## Texto del HUD: solo invita a entrar si el jugador está junto a la puerta.
func get_prompt(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null or not (actor is Node3D):
		return ""
	var offset: Vector3 = actor.global_position - door_position()
	offset.y = 0.0
	if offset.length() > PROMPT_RANGE:
		return ""
	if WantedManager != null and WantedManager.stars > 0:
		return "E — Piso franco cerrado: te buscan"
	return "E — Entrar al piso franco"


## Entrada genérica usada por el hub de interacción.
func interact(player = null) -> String:
	return enter(player)


## Aparcar en el refugio exige llegar conduciendo: E no debe bajarse antes.
func requires_vehicle() -> bool:
	return _driven_vehicle() != null


## Entra al piso franco: aparca el coche, cura y limpia las estrellas de
## búsqueda. La hora solo cambia al dormir en la cama. Devuelve el mensaje.
func enter(player) -> String:
	var actor = _resolve_player(player)
	# Borrar seis estrellas entrando a pie es un exploit: con búsqueda activa
	# ni se aparca el coche ni se cura al jugador.
	if WantedManager != null and WantedManager.stars > 0:
		_last_message = "La policía te sigue: no puedes esconderte ahora"
		return _last_message
	var vehicle = _driven_vehicle()
	if vehicle != null:
		var previous := stored_vehicle() as Node3D
		if previous != null and previous != vehicle \
				and previous.global_position.distance_to(garage_position()) < 1.0:
			release_vehicle()  # solo cabe uno
		_park_vehicle(vehicle)
		_stored_vehicle = weakref(vehicle)
		if actor != null:
			_place_on_foot(actor)
	if actor != null and actor.has_method("heal"):
		actor.heal(100.0)
	WantedManager.set_stars(0)
	_open = true
	preload("res://scripts/world/save_session.gd").autosave(self)
	_last_message = ENTER_MESSAGE
	return _last_message


## Saca el coche guardado del garaje y lo deja libre para conducir.
func release_vehicle() -> Node:
	var vehicle := stored_vehicle()
	if vehicle == null:
		return null
	_stored_vehicle = null
	if vehicle is Node3D:
		vehicle.global_position = garage_exit_position()
	VehicleAccess.take(vehicle)
	VehicleAccess.release(vehicle)
	return vehicle


func garage_position() -> Vector3:
	return _anchor + GARAGE_OFFSET


func garage_exit_position() -> Vector3:
	return _anchor + GARAGE_EXIT_OFFSET


func door_position() -> Vector3:
	return _anchor + DOOR_OFFSET


func stored_vehicle() -> Node:
	var vehicle: Node = _stored_vehicle.get_ref() if _stored_vehicle != null else null
	if vehicle != null and is_instance_valid(vehicle):
		return vehicle
	_stored_vehicle = null
	return null


## El piso queda abierto para el jugador tras la primera entrada.
func is_open() -> bool:
	return _open


## Seis horas de descanso en la cama del piso franco.
func hours_advanced() -> float:
	return HOURS_ADVANCED


func last_message() -> String:
	return _last_message


func _driven_vehicle():
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player_vehicle")


func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")


func _park_vehicle(vehicle) -> void:
	vehicle.global_position = garage_position()
	vehicle.linear_velocity = Vector3.ZERO
	vehicle.angular_velocity = Vector3.ZERO
	VehicleAccess.store(vehicle)


func _place_on_foot(actor) -> void:
	if not (actor is Node3D):
		return
	actor.global_position = door_position() + FOOT_OFFSET
	_set_if_has(actor, "velocity", Vector3.ZERO)
	_set_if_has(actor, "visible", true)
	_set_if_has(actor, "active", true)
	if actor.has_method("set_collision_enabled"):
		actor.set_collision_enabled(true)


func _set_if_has(target: Object, property_name: String, value) -> void:
	if target != null and is_instance_valid(target) and property_name in target:
		target.set(property_name, value)


func _build() -> void:
	if _built:
		return
	_built = true
	_brick = PbrMaterials.brick()
	_trim = PbrMaterials.roof()
	_metal = PbrMaterials.metal()
	_glass = _material(GLASS, 0.18, 0.35)
	_neon = _material(NEON, 0.30, 0.0)
	_neon.emission_enabled = true
	_neon.emission = NEON
	_neon.emission_energy_multiplier = 3.5
	_build_body()
	_build_door()
	_build_garage()
	_build_sign()
	# La cama vive en la cochera abierta, al alcance del jugador a pie.
	var bed := BED_SCRIPT.new()
	bed.name = "Bed"
	bed.position = BED_OFFSET
	add_child(bed)
	DayNight.register_emissive(_neon, 3.5, DayNight.wave_at(global_position))


func _build_body() -> void:
	_box("Slab", Vector3(10.0, 0.2, 8.0), Vector3(0.0, 0.1, 0.0),
		PbrMaterials.concrete())
	_box("BackWall", Vector3(10.0, 6.0, 0.3), Vector3(0.0, 3.0, -3.85), _brick)
	_box("LeftWall", Vector3(0.3, 6.0, 8.0), Vector3(-4.85, 3.0, 0.0), _brick)
	_box("RightWall", Vector3(0.3, 6.0, 8.0), Vector3(4.85, 3.0, 0.0), _brick)
	# Fachada partida en dos lienzos y dintel para dejar el hueco de la puerta.
	_box("FrontLeft", Vector3(4.2, 6.0, 0.3), Vector3(-2.9, 3.0, 3.85), _brick)
	_box("FrontRight", Vector3(4.2, 6.0, 0.3), Vector3(2.9, 3.0, 3.85), _brick)
	_box("Lintel", Vector3(1.6, 3.6, 0.3), Vector3(0.0, 4.2, 3.85), _brick)
	_box("Roof", Vector3(10.4, 0.25, 8.4), Vector3(0.0, 6.1, 0.0), _trim)
	_box("Cornice", Vector3(10.6, 0.3, 0.4), Vector3(0.0, 5.85, 4.05), _trim)
	for side in [-1.0, 1.0]:
		_box("Window%d" % int(side), Vector3(1.8, 1.5, 0.12),
			Vector3(side * 2.9, 3.6, 3.92), _glass)
		_box("Sill%d" % int(side), Vector3(2.1, 0.12, 0.3),
			Vector3(side * 2.9, 2.8, 3.98), _trim)


func _build_door() -> void:
	_box("DoorHeader", Vector3(1.9, 0.16, 0.35), Vector3(0.0, 2.45, 3.90), _trim)
	for side in [-1.0, 1.0]:
		_box("DoorFrame%d" % int(side), Vector3(0.16, 2.5, 0.35),
			Vector3(side * 0.87, 1.25, 3.90), _trim)
	_box("Door", Vector3(1.55, 2.4, 0.12), Vector3(0.0, 1.2, 3.96), _metal)
	_box("DoorHandle", Vector3(0.08, 0.28, 0.08), Vector3(0.55, 1.15, 4.04), _trim)
	_box("Step", Vector3(1.9, 0.18, 0.7), Vector3(0.0, 0.09, 4.35), _trim)
	_box("PorchLamp", Vector3(0.4, 0.18, 0.2), Vector3(0.0, 2.75, 4.08), _neon)


func _build_garage() -> void:
	_box("GarageFloor", Vector3(4.6, 0.12, 5.4), Vector3(7.4, 0.06, 1.0),
		PbrMaterials.concrete())
	_box("GarageBack", Vector3(4.6, 3.2, 0.25), Vector3(7.4, 1.6, -1.65), _brick)
	_box("GarageSide", Vector3(0.25, 3.2, 5.4), Vector3(9.65, 1.6, 1.0), _brick)
	_box("GarageRoof", Vector3(4.9, 0.2, 5.7), Vector3(7.4, 3.25, 1.0), _trim)
	# Puerta corredera recogida a la derecha: el hueco queda libre para el coche.
	_box("ShutterRoll", Vector3(4.4, 0.45, 0.3), Vector3(7.4, 3.0, 3.78), _metal)
	_box("ShutterPanel", Vector3(0.9, 2.7, 0.14), Vector3(9.15, 1.35, 3.82), _metal)
	for side in [-1.0, 1.0]:
		_box("ShutterRail%d" % int(side), Vector3(0.1, 3.0, 0.1),
			Vector3(7.4 + side * 2.2, 1.5, 3.72), _metal)
	_box("GarageLamp", Vector3(0.5, 0.12, 0.3), Vector3(7.4, 3.1, 2.5), _neon)
	var light := OmniLight3D.new()
	light.name = "GarageLight"
	light.light_color = LAMP
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.position = Vector3(7.4, 2.9, 2.4)
	add_child(light)
	DayNight.register_light(light, 1.6, DayNight.wave_at(global_position))


func _build_sign() -> void:
	_box("SignBoard", Vector3(3.6, 0.9, 0.18), Vector3(0.0, 5.15, 4.12), _neon)
	_box("SignNeonBar", Vector3(3.8, 0.1, 0.1), Vector3(0.0, 4.62, 4.20), _neon)
	var label := Label3D.new()
	label.name = "SignLabel"
	label.text = "PISO FRANCO"
	label.font_size = 52
	label.pixel_size = 0.011
	label.modulate = Color(1.0, 0.85, 0.95)
	label.outline_size = 10
	label.outline_modulate = Color(0.15, 0.02, 0.08)
	label.position = Vector3(0.0, 5.15, 4.24)
	add_child(label)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _box(box_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	add_child(instance)
	return instance
