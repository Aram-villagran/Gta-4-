extends Node3D
## Cabinas VIP privadas de The Triangle: cortinas, neón y un baile privado de
## $100 con cámara dedicada que restaura salud y chaleco y baja una estrella.

const COST := 100
const DANCE_TIME := 6.0
const BOOTH_X: Array[float] = [9.6, 12.0, 14.4]
const BOOTH_Z := -9.6

var _player = null
var _camera: Camera3D = null
var _dancer: Node3D = null
var _curtain_left: MeshInstance3D = null
var _curtain_right: MeshInstance3D = null
var _neon: Array[OmniLight3D] = []
var _dancing := false
var _previous_camera: Camera3D = null


func _ready() -> void:
	name = "VIPCabins"
	_build_booths()
	_build_dancer()
	_build_camera()


func setup_player(player) -> void:
	_player = player


func _build_booths() -> void:
	var curtain_material := StandardMaterial3D.new()
	curtain_material.albedo_color = Color(0.42, 0.05, 0.18)
	curtain_material.roughness = 0.85
	for i in BOOTH_X.size():
		var center := Vector3(BOOTH_X[i], 0.0, BOOTH_Z)
		_add_box("Booth%dWallBack" % i, Vector3(2.4, 3.4, 0.12),
			center + Vector3(0.0, 1.7, -1.3), Color(0.08, 0.03, 0.09))
		_add_box("Booth%dWallLeft" % i, Vector3(0.12, 3.4, 2.6),
			center + Vector3(-1.2, 1.7, 0.0), Color(0.06, 0.02, 0.08))
		_add_box("Booth%dWallRight" % i, Vector3(0.12, 3.4, 2.6),
			center + Vector3(1.2, 1.7, 0.0), Color(0.06, 0.02, 0.08))
		_add_box("Booth%dSeat" % i, Vector3(1.9, 0.45, 0.7),
			center + Vector3(0.0, 0.25, -0.75), Color(0.35, 0.05, 0.18))

		var neon := OmniLight3D.new()
		neon.light_color = Color(1.0, 0.2, 0.65)
		neon.light_energy = 2.6
		neon.omni_range = 3.5
		neon.shadow_enabled = false
		neon.position = center + Vector3(0.0, 2.3, -0.4)
		add_child(neon)
		_neon.append(neon)

		var strip := MeshInstance3D.new()
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(2.1, 0.06, 0.06)
		var strip_material := StandardMaterial3D.new()
		strip_material.emission_enabled = true
		strip_material.emission = Color(1.0, 0.15, 0.6)
		strip_material.emission_energy_multiplier = 4.0
		strip_mesh.material = strip_material
		strip.mesh = strip_mesh
		strip.position = center + Vector3(0.0, 2.85, 1.15)
		add_child(strip)

		var left := _make_curtain(curtain_material)
		left.position = center + Vector3(-0.58, 1.7, 1.35)
		add_child(left)
		var right := _make_curtain(curtain_material)
		right.position = center + Vector3(0.58, 1.7, 1.35)
		add_child(right)
		# La cabina central es la del baile privado: sus cortinas se abren.
		if i == 1:
			_curtain_left = left
			_curtain_right = right


func _make_curtain(material: Material) -> MeshInstance3D:
	var curtain := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.1, 3.2, 0.06)
	mesh.material = material
	curtain.mesh = mesh
	return curtain


func _build_dancer() -> void:
	_dancer = Node3D.new()
	_dancer.name = "PrivateDancer"
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.28
	capsule.height = 1.6
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.9, 0.25, 0.55)
	material.emission_enabled = true
	material.emission = Color(0.9, 0.2, 0.5)
	material.emission_energy_multiplier = 0.6
	capsule.material = material
	body.mesh = capsule
	_dancer.add_child(body)
	_dancer.position = Vector3(12.0, 0.95, -9.6)
	_dancer.visible = false
	add_child(_dancer)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "PrivateDanceCamera"
	_camera.fov = 58.0
	_camera.position = Vector3(12.0, 2.1, -6.6)
	_camera.rotation = Vector3(deg_to_rad(-8.0), 0.0, 0.0)
	_camera.current = false
	add_child(_camera)


func can_dance() -> bool:
	return not _dancing and GlobalMoney != null and GlobalMoney.money >= COST


func start_private_dance() -> bool:
	if _dancing:
		return false
	if GlobalMoney == null or GlobalMoney.money < COST:
		return false
	GlobalMoney.spend(COST)
	_dancing = true
	_previous_camera = get_viewport().get_camera_3d()
	_dancer.visible = true
	_open_curtains()
	_choreograph()
	_camera.make_current()
	await get_tree().create_timer(DANCE_TIME).timeout
	if not is_inside_tree():
		_dancing = false
		return false
	_close_curtains()
	_dancer.visible = false
	_restore_player()
	if _previous_camera != null and is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	_dancing = false
	return true


func _choreograph() -> void:
	var base := _dancer.position
	var tween := _dancer.create_tween().set_loops(3)
	tween.tween_property(_dancer, "rotation:y", _dancer.rotation.y + PI * 2.0, 2.0)
	tween.parallel().tween_property(_dancer, "position:y", base.y + 0.35, 1.0)
	tween.parallel().tween_property(_dancer, "rotation:z", deg_to_rad(12.0), 1.0)
	tween.tween_property(_dancer, "position:y", base.y, 1.0)
	tween.parallel().tween_property(_dancer, "rotation:z", deg_to_rad(-12.0), 1.0)


func _open_curtains() -> void:
	_move_curtains(1.55)


func _close_curtains() -> void:
	_move_curtains(0.58)


func _move_curtains(offset: float) -> void:
	var center_x := BOOTH_X[1]
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_curtain_left, "position:x", center_x - offset, 0.7)
	tween.tween_property(_curtain_right, "position:x", center_x + offset, 0.7)


## Separación real de las cortinas centrales respecto al eje de la cabina.
func curtain_offset() -> float:
	if _curtain_left == null:
		return 0.0
	return absf(_curtain_left.position.x - BOOTH_X[1])


func _restore_player() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _player.has_method("heal"):
		_player.heal(1000.0)
	if _player.has_method("add_armor"):
		_player.add_armor(1000.0)
	if WantedManager != null:
		WantedManager.set_stars(maxi(WantedManager.stars - 1, 0))


func is_dancing() -> bool:
	return _dancing


func booth_count() -> int:
	return BOOTH_X.size()


## Dos cortinas por cabina.
func curtain_count() -> int:
	return BOOTH_X.size() * 2


func _add_box(box_name: String, size: Vector3, position3: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.7
	mesh.material = material
	mesh_instance.mesh = mesh
	body.add_child(mesh_instance)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)
