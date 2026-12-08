extends Node3D
## Perchero-armario del piso franco: un armario de madera con espejo, dos
## puertas batientes y un perchero lateral. Al pulsar E pasa al siguiente
## aspecto del jugador y devuelve su nombre. La personalización vive en el
## propio jugador ("PlayerCustomization"); si aún no existe, este módulo la
## crea al primer uso para no depender de otro cableado.

const Customization := preload("res://scripts/player/player_customization.gd")
const ThresholdSlab := preload("res://scripts/world/threshold_slab.gd")

const GROUP := "wardrobe"
const RANGE := 2.5
const DOOR_OPEN := 1.2
const LEFT_REST := -0.05
const RIGHT_REST := 0.05
const OPEN_TIME := 0.26
const HOLD_TIME := 0.45
const CLOSE_TIME := 0.3

var _anchor := Vector3.ZERO
var _built := false
var _left_door: Node3D = null
var _right_door: Node3D = null
var _door_tween: Tween = null
var _wood: StandardMaterial3D = null
var _door_material: StandardMaterial3D = null
var _dark_wood: StandardMaterial3D = null
var _brass: StandardMaterial3D = null
var _mirror: StandardMaterial3D = null


func _enter_tree() -> void:
	add_to_group(GROUP)
	add_to_group("interactables")
	position = _anchor


func _ready() -> void:
	_build()


## Coloca el armario con el ancla en el centro de su base, mirando a +Z.
func setup(anchor: Vector3) -> void:
	_anchor = anchor
	position = anchor
	_build()


## "" si el jugador está a más de 2,5 m del armario.
func get_prompt(player: Node = null) -> String:
	var actor := _resolve_player(player)
	if actor == null or _flat_distance(actor) > RANGE:
		return ""
	var custom := _customization(actor, false)
	if custom != null:
		var name := str(custom.call("current_name"))
		if name != "":
			return "E — Vestuario: %s" % name
	return "E — Vestuario"


## Pasa al siguiente aspecto y devuelve su nombre, que el HUD muestra un rato.
func interact(player: Node = null) -> String:
	var actor := _resolve_player(player)
	if actor == null or _flat_distance(actor) > RANGE:
		return ""
	var custom := _customization(actor, true)
	if custom == null:
		return ""
	var name := str(custom.call("next_preset"))
	if name == "":
		return ""
	_swing_doors()
	return name


## Armario construido en código y sin sombras proyectadas.
func _build() -> void:
	if _built:
		return
	_built = true
	_wood = PbrMaterials.wood_uv(1.5)
	_door_material = _tinted(_wood, Color(0.72, 0.6, 0.47))
	_dark_wood = _tinted(_wood, Color(0.5, 0.38, 0.28))
	_brass = _material(Color(0.66, 0.52, 0.28), 0.3, 0.85)
	_mirror = _material(Color(0.55, 0.62, 0.7), 0.12, 0.95)
	_box(self, "Plinth", Vector3(1.3, 0.12, 0.66), Vector3(0.0, 0.06, 0.0),
		_dark_wood)
	_box(self, "Cabinet", Vector3(1.18, 1.98, 0.6), Vector3(0.0, 1.11, 0.0), _wood)
	_box(self, "Cornice", Vector3(1.32, 0.1, 0.7), Vector3(0.0, 2.15, 0.0),
		_dark_wood)
	_build_doors()
	_build_rack()
	_add_label()
	_build_collision()
	# Losa de acera bajo el armario y el tramo de calle donde se planta el jugador.
	ThresholdSlab.build(self, Vector3(0.0, -0.17, 1.0), Vector3(3.2, 0.3, 2.2))


func _build_doors() -> void:
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.name = "Door%d" % int(side)
		pivot.position = Vector3(side * 0.59, 1.11, 0.31)
		add_child(pivot)
		_box(pivot, "Panel", Vector3(0.56, 1.86, 0.05), Vector3(-side * 0.28, 0.0, 0.0),
			_door_material)
		_box(pivot, "Handle", Vector3(0.035, 0.2, 0.05),
			Vector3(-side * 0.5, -0.02, 0.05), _brass)
		if side < 0.0:
			_box(pivot, "MirrorPanel", Vector3(0.36, 0.8, 0.02),
				Vector3(0.28, 0.32, 0.04), _mirror)
			_left_door = pivot
		else:
			_right_door = pivot
	_left_door.rotation.y = LEFT_REST
	_right_door.rotation.y = RIGHT_REST


## Perchero lateral: poste, barra y tres perchas de alambre.
func _build_rack() -> void:
	_box(self, "CoatPost", Vector3(0.07, 1.84, 0.07), Vector3(0.86, 0.92, 0.0),
		_dark_wood)
	_box(self, "CoatRail", Vector3(0.42, 0.05, 0.05), Vector3(1.02, 1.8, 0.0),
		_brass)
	for index in 3:
		var x := 0.9 + index * 0.13
		_box(self, "HangerHook%d" % index, Vector3(0.03, 0.1, 0.03),
			Vector3(x, 1.72, 0.0), _brass)
		_box(self, "HangerBar%d" % index, Vector3(0.03, 0.03, 0.24),
			Vector3(x, 1.64, 0.0), _wood)


func _add_label() -> void:
	var label := Label3D.new()
	label.name = "WardrobeSign"
	label.text = "VESTUARIO"
	label.font_size = 56
	label.pixel_size = 0.006
	label.modulate = Color(0.98, 0.9, 0.78)
	label.outline_size = 9
	label.outline_modulate = Color(0.1, 0.06, 0.04, 1.0)
	label.position = Vector3(0.0, 2.34, 0.1)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "CabinetBody"
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.3, 2.15, 0.68)
	var collision := CollisionShape3D.new()
	collision.name = "CabinetShape"
	collision.shape = shape
	collision.position = Vector3(0.0, 1.08, 0.0)
	body.add_child(collision)


## El armario se abre al cambiar de aspecto y se vuelve a cerrar solo.
func _swing_doors() -> void:
	if _left_door == null or _right_door == null:
		return
	if _door_tween != null and _door_tween.is_valid():
		_door_tween.kill()
	_door_tween = create_tween()
	_door_tween.set_parallel(true)
	_door_tween.tween_property(_left_door, "rotation:y", DOOR_OPEN, OPEN_TIME)
	_door_tween.tween_property(_right_door, "rotation:y", -DOOR_OPEN, OPEN_TIME)
	_door_tween.set_parallel(false)
	_door_tween.tween_interval(HOLD_TIME)
	_door_tween.set_parallel(true)
	_door_tween.tween_property(_left_door, "rotation:y", LEFT_REST, CLOSE_TIME)
	_door_tween.tween_property(_right_door, "rotation:y", RIGHT_REST, CLOSE_TIME)


## Reutiliza la personalización del jugador o la crea al primer uso.
func _customization(actor: Node, create: bool) -> Node:
	var existing := actor.get_node_or_null("PlayerCustomization")
	if existing != null and existing.has_method("next_preset"):
		return existing
	if not create or existing != null:
		return null
	var node: Node = Customization.new()
	node.name = "PlayerCustomization"
	actor.add_child(node)
	if node.has_method("setup"):
		node.call("setup", actor)
	return node


func _resolve_player(player: Node) -> Node:
	if player != null and is_instance_valid(player):
		return player
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group("player")


func _flat_distance(actor: Node) -> float:
	var body := actor as Node3D
	if body == null:
		return INF
	var offset := body.global_position - global_position
	offset.y = 0.0
	return offset.length()


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _tinted(source: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	var material := source.duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
	material.albedo_color = Color(tint.r, tint.g, tint.b, 1.0)
	return material


func _box(parent: Node3D, box_name: String, size: Vector3, at: Vector3,
		material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
