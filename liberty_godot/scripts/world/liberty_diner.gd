extends Node3D
## Liberty Diner: fachada de 8 x 4 x 0,6 m con neón e interior 200 m bajo
## tierra (barra con taburetes, tres mesas, camarera). Menú completo: $25,
## salud al 100 % y un 20 % de resistencia al daño durante 60 s.
const INTERACT_RANGE := 3.0
const INTERIOR_DEPTH := -200.0
const MENU_PRICE := 25
const BUFF_SECONDS := 60.0
const BUFF_FRACTION := 0.2
const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")
const SimClockScript := preload("res://scripts/core/sim_clock.gd")
const SIGN_COLOR := Color(1.0, 0.42, 0.62)
const LAMP_COLOR := Color(1.0, 0.74, 0.48)
const CREAM_COLOR := Color(0.91, 0.87, 0.76)
const DOOR_OFFSET := Vector3(0.0, 0.0, 1.6)
const EXIT_OFFSET := Vector3(1.6, 0.05, 0.8)
const COUNTER_POINT := Vector3(-2.0, 0.0, -2.8)
const INTERIOR_EXIT := Vector3(0.0, 0.1, 4.8)
const TABLE_SPOTS: Array[Vector3] = [
	Vector3(4.6, 0.0, -1.0), Vector3(4.8, 0.0, 2.4), Vector3(-4.6, 0.0, 2.4)]
var _anchor := Vector3.ZERO
var _player = null
var _inside := false
var _built := false
var _interior: Node3D = null
var _last_message := ""
var _buff_ends_sec := 0.0
var _sim_clock = SimClockScript.new()
var _wood: StandardMaterial3D
var _metal: StandardMaterial3D
var _cream: StandardMaterial3D
func _enter_tree() -> void:
	add_to_group("interactables")
	add_to_group("liberty_diner")
	position = _anchor

func _ready() -> void:
	if not GlobalSignals.player_respawned.is_connected(_on_player_respawned):
		GlobalSignals.player_respawned.connect(_on_player_respawned)
	_build()

## Coloca la cafetería en el mundo. El ancla es el centro de la fachada.
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	position = anchor
	_build()
	_interior.position = Vector3(_anchor.x, INTERIOR_DEPTH, _anchor.z)

func _process(delta: float) -> void:
	_sim_clock.tick(delta)

func _build() -> void:
	if _built:
		return
	_built = true
	_wood = PbrMaterials.wood()
	_metal = PbrMaterials.metal()
	_cream = StandardMaterial3D.new()
	_cream.albedo_color = CREAM_COLOR
	_cream.roughness = 0.85
	_build_facade()
	_build_interior()
	_interior.visible = false

func _build_facade() -> void:
	_solid(self, "Facade", Vector3(8.0, 4.0, 0.6), Vector3(0.0, 2.0, 0.0), _cream)
	_solid(self, "Skirt", Vector3(8.2, 0.35, 0.75), Vector3(0.0, 0.17, 0.1), _metal)
	_decor(self, _box(Vector3(1.9, 2.6, 0.12), _metal), Vector3(0.0, 1.3, 0.36))
	_decor(self, _box(Vector3(8.2, 0.16, 1.1), _wood), Vector3(0.0, 3.0, 0.85))
	for side: float in [-1.0, 1.0]:
		_decor(self, _box(Vector3(3.1, 1.3, 0.1), _metal),
			Vector3(side * 2.7, 2.1, 0.34))
	var label := _label(self, "LIBERTY DINER", Vector3(0.0, 3.45, 0.5),
		SIGN_COLOR, 72)
	label.name = "DinerSign"
	label.pixel_size = 0.012
	label.outline_size = 12
	_build_light(self, Vector3(0.0, 3.0, 1.2), SIGN_COLOR, 2.4, 8.0)
	ThresholdSlab.build(self, Vector3(0.0, -0.17, 1.4), Vector3(4.4, 0.3, 2.8))

func _build_interior() -> void:
	_interior = Node3D.new()
	_interior.name = "Interior"
	_interior.top_level = true
	_interior.position = Vector3(_anchor.x, INTERIOR_DEPTH, _anchor.z)
	add_child(_interior)
	_solid(_interior, "Floor", Vector3(16.0, 0.4, 12.0), Vector3(0.0, -0.2, 0.0),
		_wood)
	_solid(_interior, "BackWall", Vector3(16.0, 4.2, 0.4), Vector3(0.0, 2.1, -6.0),
		_cream)
	_solid(_interior, "LeftWall", Vector3(0.4, 4.2, 12.0), Vector3(-8.0, 2.1, 0.0),
		_cream)
	_solid(_interior, "RightWall", Vector3(0.4, 4.2, 12.0), Vector3(8.0, 2.1, 0.0),
		_cream)
	for side: float in [-1.0, 1.0]:
		_solid(_interior, "FrontWall%d" % int(side), Vector3(7.0, 4.2, 0.4),
			Vector3(side * 4.5, 2.1, 6.0), _cream)
	_solid(_interior, "Lintel", Vector3(2.0, 1.6, 0.4), Vector3(0.0, 3.4, 6.0),
		_cream)
	_decor(_interior, _box(Vector3(16.0, 0.3, 12.0), _cream), Vector3(0.0, 4.35, 0.0))
	_solid(_interior, "Bar", Vector3(9.0, 1.1, 1.0), Vector3(-2.0, 0.55, -4.2), _wood)
	_decor(_interior, _box(Vector3(9.3, 0.12, 1.2), _metal), Vector3(-2.0, 1.16, -4.2))
	_decor(_interior, _box(Vector3(8.6, 2.0, 0.35), _wood), Vector3(-2.0, 2.3, -5.7))
	for i: int in 4:
		var x := -5.0 + float(i) * 1.7
		_decor(_interior, _cyl(0.27, 0.12, _wood), Vector3(x, 0.78, -3.0))
		_decor(_interior, _cyl(0.07, 0.78, _metal), Vector3(x, 0.39, -3.0))
	for spot: Vector3 in TABLE_SPOTS:
		_decor(_interior, _cyl(0.85, 0.1, _wood), spot + Vector3(0.0, 0.8, 0.0))
		_decor(_interior, _cyl(0.09, 0.8, _metal), spot + Vector3(0.0, 0.4, 0.0))
	_decor(_interior, _box(Vector3(0.55, 1.45, 0.4), _wood), Vector3(-3.6, 0.73, -3.1))
	_label(_interior, "Camarera", Vector3(-3.6, 1.75, -3.1), SIGN_COLOR, 40)
	_label(_interior, "SALIDA", Vector3(0.0, 2.7, 5.7), Color(0.4, 1.0, 0.5), 48)
	_build_light(_interior, Vector3(-2.0, 3.4, -2.6), LAMP_COLOR, 2.6, 12.0)
	_build_light(_interior, Vector3(4.0, 3.4, 1.8), LAMP_COLOR, 2.2, 12.0)

## Texto del HUD: invita a entrar desde la puerta o a comer/salir desde dentro.
func get_prompt(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return ""
	if _inside:
		if _near(actor, _interior_point(INTERIOR_EXIT)):
			return "E — Salir del Liberty Diner"
		if _near(actor, _interior_point(COUNTER_POINT)):
			return "E — Menú completo ($%d)" % MENU_PRICE
		return ""
	return "E — Entrar al Liberty Diner" if _near(actor, door_position()) else ""

## Entrada genérica del hub: entra, come en la barra o sale del local.
func interact(player = null) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "Sin cliente"
	if not _inside:
		return _enter(actor)
	if _near(actor, _interior_point(COUNTER_POINT)):
		return eat(actor)
	return _leave(actor)

## Menú completo: $25, salud al 100 % y resistencia al daño durante 60 s.
func eat(player) -> String:
	var actor = _resolve_player(player)
	if actor == null:
		return "Sin cliente"
	if not _inside:
		return "Entra al Liberty Diner para pedir"
	if not _near(actor, _interior_point(COUNTER_POINT)):
		return "Acércate a la barra"
	if GlobalMoney == null or not GlobalMoney.spend(MENU_PRICE):
		return "Menú completo · sin dinero ($%d)" % MENU_PRICE
	if actor.has_method("heal"):
		actor.heal(100.0)
	if actor.has_method("add_damage_reduction"):
		actor.add_damage_reduction(BUFF_FRACTION, BUFF_SECONDS)
	_player = actor
	_buff_ends_sec = _sim_clock.now_sec + BUFF_SECONDS
	_last_message = "Menú completo: salud al 100 % y -20 % de daño durante 60 s"
	return _last_message

## Al reaparecer el jugador en el hospital ya no está dentro (T17).
func _on_player_respawned() -> void:
	_inside = false
	if _interior != null:
		_interior.visible = false

func inside() -> bool: return _inside

func interior() -> Node3D: return _interior

func door_position() -> Vector3: return _anchor + DOOR_OFFSET

func buff_remaining() -> float:
	if _player == null or not is_instance_valid(_player):
		return 0.0
	if _player.has_method("damage_reduction") and _player.damage_reduction() <= 0.0:
		return 0.0
	return maxf(_buff_ends_sec - _sim_clock.now_sec, 0.0)

func _enter(actor) -> String:
	_player = actor
	_inside = true
	_interior.visible = true
	if actor is Node3D:
		actor.global_position = _interior_point(INTERIOR_EXIT)
		_clear_velocity(actor)
	_last_message = "Liberty Diner: barra al fondo y mesas junto a la entrada"
	return _last_message

func _leave(actor) -> String:
	_inside = false
	_interior.visible = false
	if actor is Node3D:
		actor.global_position = door_position() + EXIT_OFFSET
		_clear_velocity(actor)
	_last_message = "Sales del Liberty Diner"
	return _last_message

func _clear_velocity(actor: Node) -> void:
	if "velocity" in actor:
		actor.set("velocity", Vector3.ZERO)

func _resolve_player(player):
	if player != null and is_instance_valid(player):
		return player
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")

func _near(actor, point: Vector3) -> bool:
	if not (actor is Node3D):
		return false
	return (actor as Node3D).global_position.distance_to(point) <= INTERACT_RANGE

func _interior_point(local_pos: Vector3) -> Vector3:
	return Vector3(_anchor.x + local_pos.x, INTERIOR_DEPTH + local_pos.y,
		_anchor.z + local_pos.z)

func _solid(parent: Node3D, node_name: String, size: Vector3, at: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = at
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body

func _decor(parent: Node3D, mesh: PrimitiveMesh, at: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func _box(size: Vector3, material: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	return mesh

func _cyl(radius: float, height: float, material: Material) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	return mesh

func _label(parent: Node3D, text: String, at: Vector3, color: Color,
		size: int) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color(0.05, 0.03, 0.04, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at
	parent.add_child(label)
	return label

func _build_light(parent: Node3D, at: Vector3, color: Color, energy: float,
		range_m: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.shadow_enabled = false
	light.position = at
	parent.add_child(light)
	return light
