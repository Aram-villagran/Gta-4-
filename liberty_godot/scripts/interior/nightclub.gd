extends Node3D
## Interior de The Triangle: bar con pista de baile, barra y salón de mesas. Se instancia
## como escena aparte, el GameManager la muestra al entrar y la duerme al salir.

const ClubMusic := preload("res://scripts/interior/club_music.gd")
const TriangleLayout := preload("res://scripts/world/the_triangle_layout.gd")
const TriangleCast := preload("res://scripts/world/the_triangle_cast.gd")
const TriangleZone := preload("res://scripts/world/the_triangle_zone.gd")
const TriangleInteract := preload("res://scripts/world/the_triangle_interact.gd")

const INTERACT_RANGE := 3.0

var _player_ref = null
var _bar_position := Vector3(-12.0, 0.0, -8.0)
var _exit_position := Vector3(0.0, 0.0, 12.0)
var _prompt := ""
var _near_station := ""
var _music: Node = null
var _triangle: Node = null

@onready var _hud_prompt = null


func _ready() -> void:
	_build_interior()
	_music = ClubMusic.new()
	_music.name = "ClubMusic"
	add_child(_music)
	_build_triangle()


func set_music_active(value: bool) -> void:
	if _music != null:
		_music.set_active(value)


func setup(player) -> void:
	_player_ref = player
	var scene := get_tree().current_scene
	if scene != null:
		_hud_prompt = scene.get_node_or_null("HUD")
	if _hud_prompt == null:
		_hud_prompt = get_tree().root.find_child("HUD", true, false)


func _process(_delta: float) -> void:
	if _player_ref == null or not is_instance_valid(_player_ref):
		return
	if not visible:
		return

	var p: Vector3 = _player_ref.global_position
	_near_station = ""
	_prompt = ""

	# La barra la decide The Triangle (desarmado y con fiesta).
	_near_station = _triangle.station(to_local(p))
	_prompt = _triangle.prompt()
	if _near_station == "" and p.distance_to(_station_world(_exit_position)) < INTERACT_RANGE:
		_near_station = "exit"
		_prompt = "E — Salir del club"

	if _hud_prompt and _hud_prompt.has_method("set_prompt"):
		_hud_prompt.set_prompt(_prompt)


func _station_world(local_pos: Vector3) -> Vector3:
	return global_position + local_pos


func interact() -> void:
	if _player_ref == null:
		return
	match _near_station:
		"bar":
			_triangle.order_drink()
		"exit":
			GlobalSignals.emit_exit_interior()


func get_near_station() -> String:
	return _near_station


func _build_interior() -> void:
	_add_box("Floor", Vector3(40, 0.4, 30), Vector3(0, -0.2, 0), PbrMaterials.concrete())
	for wall: Array in [[Vector3(0, 4, -15), Vector3(40, 8, 0.5)],
			[Vector3(0, 4, 15), Vector3(40, 8, 0.5)],
			[Vector3(-20, 4, 0), Vector3(0.5, 8, 30)], [Vector3(20, 4, 0), Vector3(0.5, 8, 30)]]:
		_add_box("Wall", wall[1], wall[0], PbrMaterials.plaster())
	_build_dance_floor()
	_add_box("BarCounter", Vector3(8, 1.1, 1.5), Vector3(-12, 0.55, -8), PbrMaterials.wood())
	_add_neon_sign("Bar", Vector3(-12, 3.0, -8.5), Color(1, 0.6, 0.3))
	_add_box("LoungePlatform", Vector3(8, 0.3, 6), Vector3(12, 0.15, -8), PbrMaterials.concrete())
	_add_neon_sign("Salón", Vector3(12, 3.0, -8.5), Color(1, 0.8, 0.2))
	_add_neon_sign("Salida", Vector3(0, 3.0, 14), Color(0.2, 1, 0.3))


func _build_dance_floor() -> void:
	var dance_floor := MeshInstance3D.new()
	var dance_mesh := BoxMesh.new()
	dance_mesh.size = Vector3(16, 0.05, 10)
	var dance_mat := StandardMaterial3D.new()
	dance_mat.albedo_color = Color(0.1, 0.05, 0.15, 1)
	dance_mat.emission_enabled = true
	dance_mat.emission = Color(0.6, 0.2, 0.9, 1)
	dance_mat.emission_energy_multiplier = 0.8
	dance_mesh.material = dance_mat
	dance_floor.mesh = dance_mesh
	dance_floor.position = Vector3(0, 0.03, 2)
	add_child(dance_floor)
	var colors := [Color(1, 0.2, 0.6), Color(0.2, 0.6, 1), Color(1, 0.8, 0.2), Color(0.6, 0.2, 1)]
	for i in colors.size():
		var light := OmniLight3D.new()
		light.light_color = colors[i]
		light.light_energy = 3.0
		light.omni_range = 14.0
		light.position = Vector3(-6 + i * 4, 5, 2)
		light.shadow_enabled = false
		add_child(light)


func _add_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = position3
	add_child(body)


func _add_neon_sign(text: String, position3: Vector3, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color(0, 0, 0, 1)
	label.position = position3
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 2.0
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.position = position3 + Vector3(0, -0.5, 0)
	add_child(light)


## The Triangle: decorado por zonas, reparto con el rig y activación por distancia.
func _build_triangle() -> void:
	var layout := TriangleLayout.new()
	add_child(layout)
	layout.build()
	var cast := TriangleCast.new()
	add_child(cast)
	cast.build()
	var zone := TriangleZone.new()
	add_child(zone)
	zone.setup(self, cast, layout)
	_triangle = TriangleInteract.new()
	add_child(_triangle)
	_triangle.setup(self, zone, cast, layout.zone("Bar"))


func get_exit_position() -> Vector3:
	return _exit_position


func get_triangle_interact() -> Node:
	return _triangle
