extends Node3D
## Taller clandestino: fachada de neón, interior oculto bajo el mundo y tres mejoras
## de $200 (según el barrio) por coche: motor, goma y blindaje del player_vehicle.
const PROMPT_RANGE := 3.0
const COST := 200
const INTERIOR_Y := -200.0
const VehicleAccess := preload("res://scripts/vehicle/vehicle_access.gd")
const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")
const TORQUE_BOOST := 1.15
const GRIP_BOOST := 1.10
const ARMOR_HEALTH := 200.0
const DOOR_OFFSET := Vector3(0.0, 1.0, 1.2)
const ENTRY_OFFSET := Vector3(0.0, 1.0, 5.0)
const MxDistrictEconomy := preload("res://scripts/world/mx_district_economy.gd")
const NEON := Color(0.2, 1.0, 0.45)
const LAMP := Color(1.0, 0.9, 0.72)
const NAMES := {"motor": "motor reforzado", "goma": "gomas de competición",
	"blindaje": "blindaje"}
var _anchor := Vector3.ZERO
var _has_anchor := false
var _built := false
var _inside := false
var _interior: Node3D = null
var _return_position := Vector3.ZERO
static var _upgrades: Dictionary = {}  # por coche y compartidas entre talleres: no se apilan
static var _pending_armor: Dictionary = {}
var _concrete: StandardMaterial3D
var _metal: StandardMaterial3D
var _neon: StandardMaterial3D
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	_has_anchor = true
	position = anchor
	if is_inside_tree():
		_build()
	if _interior != null:
		_interior.global_position = Vector3(anchor.x, INTERIOR_Y, anchor.z)
func _enter_tree() -> void:
	add_to_group("interactables")
	add_to_group("mod_garage")
func _on_car_child(_child: Node, _car_id: int) -> void:
	_apply_pending_armor()
func _ready() -> void:
	GlobalSignals.player_respawned.connect(_on_player_respawned)
	if _has_anchor:
		_build()
## Texto del HUD: de lejos no se ofrece la entrada y dentro solo se puede salir.
func get_prompt(player = null) -> String:
	_apply_pending_armor()
	if _inside:
		return "E — Salir del taller clandestino"
	var actor = _resolve_player(player)
	if actor == null or not (actor is Node3D):
		return ""
	var offset: Vector3 = actor.global_position - door_position()
	offset.y = 0.0
	if offset.length() > PROMPT_RANGE:
		return ""
	return "E — Entrar al taller clandestino"
func interact(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null or not (actor is Node3D):
		return "No hay jugador"
	return _leave(actor) if _inside else _enter(actor)
## Las mejoras se aplican al coche que entra: E debe abrir el taller en vez de
## bajarse del vehículo.
func requires_vehicle() -> bool:
	return not _inside and _current_vehicle() != null
func inside() -> bool:
	return _inside
func interior() -> Node3D:
	return _interior
func door_position() -> Vector3:
	return _anchor + DOOR_OFFSET
func price() -> int: return MxDistrictEconomy.price_at(COST, _anchor, MxDistrictEconomy.WORKSHOP)
## Mejoras aplicadas al coche actual, por tipo. Vacío si no hay coche.
func upgrades() -> Dictionary:
	_apply_pending_armor()
	var car = _current_vehicle()
	var car_id: int = car.get_instance_id() if car != null else 0
	return (_upgrades.get(car_id, {}) as Dictionary).duplicate()
## Instala una mejora ("motor", "goma" o "blindaje"): price() una vez por coche.
func apply_upgrade(kind: String, player = null) -> String:
	_apply_pending_armor()
	if not NAMES.has(kind):
		return "Mejora desconocida: %s" % kind
	var car = _current_vehicle()
	if car == null:
		return "Necesitas el coche dentro del taller"
	var car_id: int = car.get_instance_id()
	var applied: Dictionary = _upgrades.get(car_id, {})
	if applied.has(kind):
		return "Ese coche ya lleva %s" % NAMES[kind]
	var wheels: Array[VehicleWheel3D] = []
	for child in car.get_children():
		if child is VehicleWheel3D:
			wheels.append(child as VehicleWheel3D)
	if kind == "goma" and wheels.is_empty():
		return "Ese coche no tiene ruedas que mejorar"
	if not GlobalMoney.spend(price()):
		return "Sin dinero: %s cuesta $%d" % [NAMES[kind], price()]
	if kind == "motor":
		_install_motor(car, applied)
	elif kind == "goma":
		_install_grip(wheels, applied)
	else:
		_install_armor(car, car_id, applied)
	applied[kind] = true
	_upgrades[car_id] = applied
	var at: Vector3 = player.global_position if player is Node3D else car.global_position
	SfxManager.play_money(at)
	return "Mejora instalada: %s · -$%d" % [NAMES[kind], price()]
func _enter(actor) -> String:
	if not _built:
		return "El taller aún no está listo"
	# Quien llega conduciendo vuelve junto a la puerta del coche, no dentro de él.
	var car = _current_vehicle()
	_return_position = actor.global_position if car == null else car.to_global(
		VehicleAccess.DOOR_PROBE * Vector3(VehicleAccess.exit_side(car, actor), 1.0, 1.0))
	actor.global_position = _interior.global_position + ENTRY_OFFSET
	actor.visible = true
	actor.active = true
	actor.velocity = Vector3.ZERO
	if actor.has_method("set_collision_enabled"):
		actor.set_collision_enabled(true)
	_inside = true
	_interior.visible = true
	set_process(true)
	return "Entras al taller clandestino"
func _on_player_respawned() -> void:
	_inside = false
	if _interior != null: _interior.visible = false
func _leave(actor) -> String:
	actor.global_position = _return_position
	actor.velocity = Vector3.ZERO
	_inside = false
	_interior.visible = false
	set_process(false)
	return "Sales del taller clandestino"

func _install_motor(car, applied: Dictionary) -> void:
	var drivetrain = car.get("drivetrain")
	if drivetrain != null and drivetrain.has_method("set_profile"):
		var data := _drivetrain_data(drivetrain)
		if not data.is_empty():
			var boosted: float = float(data["torque"]) * TORQUE_BOOST
			data["torque"] = boosted
			drivetrain.set_profile(data)
			applied["torque"] = boosted
			return
	if "engine_force" in car:
		var force: float = float(car.engine_force) * TORQUE_BOOST
		car.engine_force = force
		applied["engine_force"] = force

## Copia el perfil vigente: set_profile conserva lo ausente, pero las relaciones
## se duplican para no vaciar la caja al limpiar el array original.
func _drivetrain_data(drivetrain) -> Dictionary:
	var torque = drivetrain.get("_peak_torque")
	if torque == null:
		return {}
	var raw_gears = drivetrain.get("_ratios")
	return {
		"gears": raw_gears.duplicate() if raw_gears is Array else [],
		"final": float(drivetrain.get("_final_drive")),
		"torque": float(torque),
		"peak_rpm": float(drivetrain.get("_peak_rpm")),
		"max_rpm": float(drivetrain.get("_max_rpm")),
		"upshift": float(drivetrain.get("_upshift_rpm")),
		"downshift": float(drivetrain.get("_downshift_rpm"))}

func _install_grip(wheels: Array[VehicleWheel3D], applied: Dictionary) -> void:
	for wheel in wheels:
		var weather_mult: float = float(wheel.get_meta(GripModifierStack.META_WEATHER, 1.0))
		var base_grip: float = wheel.wheel_friction_slip / maxf(weather_mult, 0.01)
		wheel.wheel_friction_slip = GripModifierStack.set_garage_multiplier(wheel, GRIP_BOOST, base_grip)
	applied["grip"] = GRIP_BOOST

func _install_armor(car, car_id: int, applied: Dictionary) -> void:
	var health = car.get_node_or_null("VehicleHealth")
	if health == null:
		_pending_armor[car_id] = true
		var cb := _on_car_child.bind(car_id)
		if car is Node and not (car as Node).child_entered_tree.is_connected(cb):
			(car as Node).child_entered_tree.connect(cb)
		return
	health.max_health = ARMOR_HEALTH
	_pending_armor.erase(car_id)
	applied["max_health"] = ARMOR_HEALTH
## Aplica el blindaje pendiente en cuanto el coche expone su VehicleHealth.
func _apply_pending_armor() -> void:
	for id in _pending_armor.keys():
		var car = instance_from_id(int(id))
		if car == null or not is_instance_valid(car) or not (car is Node):
			_pending_armor.erase(id)
			continue
		var health = car.get_node_or_null("VehicleHealth")
		if health != null:
			health.max_health = ARMOR_HEALTH
			_pending_armor.erase(id)
			var cb := _on_car_child.bind(int(id))
			if (car as Node).child_entered_tree.is_connected(cb):
				(car as Node).child_entered_tree.disconnect(cb)
func _first_in_group(group: String):
	return get_tree().get_first_node_in_group(group) if is_inside_tree() else null
func _current_vehicle():
	return _first_in_group("player_vehicle")
func _resolve_player(player = null):
	if player != null and is_instance_valid(player):
		return player
	return _first_in_group("player")
func _build() -> void:
	if _built:
		return
	_built = true
	_concrete = PbrMaterials.concrete()
	_metal = PbrMaterials.metal()
	_neon = StandardMaterial3D.new()
	_neon.albedo_color = NEON
	_neon.emission_enabled = true
	_neon.emission = NEON
	_neon.emission_energy_multiplier = 2.5
	_build_facade()
	_build_interior()
	_interior.visible = false
	set_process(false)

func _build_facade() -> void:
	_add_static("Facade", Vector3(9.0, 4.0, 0.6), Vector3(0.0, 2.0, 0.0),
		_concrete, self)
	_add_static("DoorGlow", Vector3(2.4, 2.9, 0.08),
		Vector3(0.0, 1.45, 0.34), _neon, self)
	_add_label("TALLER CLANDESTINO", Vector3(0.0, 3.4, 0.34), 64, self)
	ThresholdSlab.build(self, Vector3(0.0, -0.17, 1.6), Vector3(5.5, 0.3, 3.4))
	_add_light(self, Vector3(0.0, 3.2, 1.4), NEON, 2.6)
func _build_interior() -> void:
	_interior = Node3D.new()
	add_child(_interior)
	_interior.global_position = Vector3(_anchor.x, INTERIOR_Y, _anchor.z)
	var shell := [
		["Floor", Vector3(12.0, 0.2, 14.0), Vector3(0.0, -0.1, 0.0)],
		["BackWall", Vector3(12.0, 4.0, 0.4), Vector3(0.0, 2.0, -7.0)],
		["Roof", Vector3(12.0, 0.3, 14.0), Vector3(0.0, 4.15, 0.0)],
		["Lift", Vector3(5.0, 0.3, 6.0), Vector3(0.0, 0.15, -1.5)],
	]
	for piece in shell:
		_add_static(piece[0], piece[1], piece[2], _concrete, _interior)
	for side in [-1.0, 1.0]:
		_add_static("Side%d" % int(side), Vector3(0.4, 4.0, 14.0),
			Vector3(side * 6.0, 2.0, 0.0), _concrete, _interior)
		_add_static("Front%d" % int(side), Vector3(4.5, 4.0, 0.4),
			Vector3(side * 3.75, 2.0, 7.0), _concrete, _interior)
	var stations := ["MOTOR", "GOMA", "BLINDAJE"]
	for i in stations.size():
		var x: float = -4.5 + float(i) * 4.5
		_add_static("Station%d" % i, Vector3(1.4, 0.9, 1.2),
			Vector3(x, 0.45, -6.1), _metal, _interior)
		_add_static("StationTop%d" % i, Vector3(1.4, 0.06, 1.2),
			Vector3(x, 0.93, -6.1), _neon, _interior)
		_add_label("%s\n$%d" % [stations[i], price()], Vector3(x, 1.7, -5.45), 44, _interior)
	_add_label("SALIDA", Vector3(0.0, 2.8, 6.5), 56, _interior)
	for lamp in [Vector3(-3.5, 3.6, -3.0), Vector3(3.5, 3.6, -3.0),
			Vector3(0.0, 3.6, 3.5)]:
		_add_light(_interior, lamp, LAMP, 3.0)
func _add_static(box_name: String, size: Vector3, position3: Vector3,
		material: Material, parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	parent.add_child(body)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
func _add_label(text: String, position3: Vector3, size: int, parent: Node3D) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.01
	label.modulate = NEON
	label.outline_size = 8
	label.outline_modulate = Color(0.0, 0.05, 0.02, 1.0)
	label.position = position3
	parent.add_child(label)
func _add_light(parent: Node3D, position3: Vector3, color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 12.0
	light.shadow_enabled = false
	light.position = position3
	parent.add_child(light)
