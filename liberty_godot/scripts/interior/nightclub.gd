extends Node3D
## Club Nocturno "The Triangle": interior interactivo con pista de baile,
## barra, NPCs bailando y zona VIP para restaurar salud/chaleco o bajar estrella.
## Se instancia como escena separada; el GameManager la muestra/oculta al entrar/salir.

const ClubMusic := preload("res://scripts/interior/club_music.gd")
const ClubStage := preload("res://scripts/interior/club_stage.gd")
const ClubVip := preload("res://scripts/interior/club_vip.gd")
const ClubInteractions := preload("res://scripts/interior/club_interactions.gd")

const VIP_COST_HEALTH := 50
const VIP_PRIVATE_COST := 100
const INTERACT_RANGE := 3.0

var _player_ref = null
var _bar_position := Vector3(-12.0, 0.0, -8.0)
var _vip_position := Vector3(12.0, 0.0, -8.0)
var _exit_position := Vector3(0.0, 0.0, 12.0)
var _prompt := ""
var _near_station := ""
var _music: Node = null
var _stage: Node = null
var _vip: Node = null
var _interactions: Node = null

@onready var _hud_prompt = null


func _ready() -> void:
	_build_interior()
	_build_dancers()
	_stage = ClubStage.new()
	add_child(_stage)
	_vip = ClubVip.new()
	add_child(_vip)
	_music = ClubMusic.new()
	_music.name = "ClubMusic"
	add_child(_music)
	_interactions = ClubInteractions.new()
	_interactions.name = "ClubInteractions"
	add_child(_interactions)


func set_music_active(value: bool) -> void:
	if _music != null:
		_music.set_active(value)


func setup(player) -> void:
	_player_ref = player
	if _vip != null:
		_vip.setup_player(player)
	if _interactions != null:
		_interactions.setup(self, player)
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

	if p.distance_to(_station_world(_bar_position)) < INTERACT_RANGE:
		_near_station = "bar"
		_prompt = "E — Comprar bebida (+salud, $%d)" % VIP_COST_HEALTH
	elif p.distance_to(_station_world(_vip_position)) < INTERACT_RANGE:
		_near_station = "vip"
		_prompt = "E — Cabina VIP: baile privado ($%d) · salud y chaleco al 100%% · -1 estrella" \
			% VIP_PRIVATE_COST
	elif p.distance_to(_station_world(_exit_position)) < INTERACT_RANGE:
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
			_buy_health()
		"vip":
			_buy_vip()
		"exit":
			GlobalSignals.emit_exit_interior()


func get_near_station() -> String:
	return _near_station


func _buy_health() -> void:
	if has_money(VIP_COST_HEALTH):
		_spend(VIP_COST_HEALTH)
		if _player_ref.has_method("heal"):
			_player_ref.heal(40.0)


func _buy_vip() -> void:
	if _vip != null:
		_vip.start_private_dance()


func has_money(amount: int) -> bool:
	return GlobalMoney != null and GlobalMoney.money >= amount


func _spend(amount: int) -> void:
	if GlobalMoney != null:
		GlobalMoney.spend(amount)


func _build_interior() -> void:
	# Suelo
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var floor_mesh := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(40, 0.4, 30)
	mesh.material = PbrMaterials.concrete()
	floor_mesh.mesh = mesh
	floor_body.add_child(floor_mesh)
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = mesh.size
	floor_col.shape = floor_shape
	floor_body.add_child(floor_col)
	floor_body.position = Vector3(0, -0.2, 0)
	add_child(floor_body)

	# Paredes (4)
	_add_wall(Vector3(0, 4, -15), Vector3(40, 8, 0.5))
	_add_wall(Vector3(0, 4, 15), Vector3(40, 8, 0.5))
	_add_wall(Vector3(-20, 4, 0), Vector3(0.5, 8, 30))
	_add_wall(Vector3(20, 4, 0), Vector3(0.5, 8, 30))

	# Pista de baile (discoteca iluminada)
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

	# Luces de discoteca
	for i in 4:
		var light := OmniLight3D.new()
		var colors := [Color(1, 0.2, 0.6), Color(0.2, 0.6, 1), Color(1, 0.8, 0.2), Color(0.6, 0.2, 1)]
		light.light_color = colors[i]
		light.light_energy = 3.0
		light.omni_range = 14.0
		light.position = Vector3(-6 + i * 4, 5, 2)
		light.shadow_enabled = false
		add_child(light)

	# Barra
	_add_box("BarCounter", Vector3(8, 1.1, 1.5), Vector3(-12, 0.55, -8),
		PbrMaterials.wood())
	_add_neon_sign("Bar", Vector3(-12, 3.0, -8.5), Color(1, 0.4, 0.7))

	# Zona VIP (separada visualmente)
	_add_box("VIPPlatform", Vector3(8, 0.3, 6), Vector3(12, 0.15, -8),
		PbrMaterials.concrete())
	_add_neon_sign("VIP", Vector3(12, 3.0, -8.5), Color(1, 0.8, 0.2))

	# Salida
	_add_neon_sign("EXIT", Vector3(0, 3.0, 14), Color(0.2, 1, 0.3))


func _add_wall(position3: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = PbrMaterials.plaster()
	mesh.mesh = box
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = position3
	add_child(body)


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


func _build_dancers() -> void:
	# 8 NPCs bailando en la pista
	for i in 8:
		var dancer := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.3
		capsule.height = 1.7
		var mat := StandardMaterial3D.new()
		var colors := [Color(0.9, 0.3, 0.5), Color(0.3, 0.5, 0.9), Color(0.9, 0.8, 0.2), Color(0.5, 0.9, 0.4)]
		mat.albedo_color = colors[i % colors.size()]
		mat.emission_enabled = true
		mat.emission = colors[i % colors.size()]
		mat.emission_energy_multiplier = 0.3
		capsule.material = mat
		dancer.mesh = capsule
		dancer.position = Vector3(randf_range(-7, 7), 1.0, randf_range(-2, 7))
		add_child(dancer)
		# Animación de baile con tween
		var tween := create_tween().set_loops()
		var base_y := dancer.position.y
		tween.tween_property(dancer, "position:y", base_y + 0.15, 0.4)
		tween.tween_property(dancer, "position:y", base_y, 0.4)
		tween.parallel().tween_property(dancer, "rotation:y", dancer.rotation.y + PI, 0.8)


func get_exit_position() -> Vector3:
	return _exit_position


func get_stage() -> Node:
	return _stage


func get_vip() -> Node:
	return _vip