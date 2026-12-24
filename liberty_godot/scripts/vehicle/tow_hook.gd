extends Node
## Grúa con gancho magnético: G engancha el vehículo o barril más cercano
## detrás de la grúa mediante un PinJoint3D y dibuja un cable de acero.
## G de nuevo lo suelta; si el objeto se aleja demasiado, se suelta solo.

const RANGE := 9.0
const BREAK_DISTANCE := 26.0
const CABLE_COLOR := Color(0.72, 0.74, 0.78)

var vehicle: VehicleBody3D = null
var _joint: PinJoint3D = null
var _target = null
var _cable: MeshInstance3D = null
var _immediate: ImmediateMesh = null


func _ready() -> void:
	vehicle = get_parent() as VehicleBody3D
	_build_hook_mesh()
	_build_cable()


func _build_hook_mesh() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.7, 0.35, 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.16, 0.17, 0.2)
	material.metallic = 0.8
	material.roughness = 0.3
	material.emission_enabled = true
	material.emission = Color(0.3, 0.6, 1.0)
	material.emission_energy_multiplier = 0.8
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Magnet"
	instance.mesh = mesh
	instance.position = Vector3(0.0, 0.55, 2.5)
	vehicle.add_child.call_deferred(instance)


func _build_cable() -> void:
	_immediate = ImmediateMesh.new()
	_cable = MeshInstance3D.new()
	_cable.name = "TowCable"
	_cable.mesh = _immediate
	_cable.top_level = true
	_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = CABLE_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cable.material_override = material
	get_tree().root.add_child.call_deferred(_cable)


func _unhandled_input(event: InputEvent) -> void:
	if GlobalSignals.is_ui_blocking():
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.controlled:
		return
	if (event as InputEventKey).physical_keycode != KEY_G:
		return
	toggle()
	get_viewport().set_input_as_handled()


func toggle() -> bool:
	if is_hooked():
		release()
		return false
	return try_hook()


func try_hook() -> bool:
	release()
	if vehicle == null or not is_instance_valid(vehicle):
		return false
	var hook_point := _hook_point()
	var best = null
	var best_distance := RANGE
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node == vehicle or not is_instance_valid(node):
			continue
		var distance: float = hook_point.distance_to(node.global_position)
		if distance < best_distance and _behind(node.global_position):
			best_distance = distance
			best = node
	if best == null:
		for node in get_tree().get_nodes_in_group("explosives"):
			if not is_instance_valid(node):
				continue
			var distance: float = hook_point.distance_to(node.global_position)
			if distance < best_distance and _behind(node.global_position):
				best_distance = distance
				best = node
	if best == null:
		return false
	_attach(best)
	return true


func _behind(world_position: Vector3) -> bool:
	var local: Vector3 = vehicle.to_local(world_position)
	return local.z > -1.0


func _attach(target) -> void:
	_target = target
	# Un barril exterior cuelga de su manzana y se liberaría con ella al alejarse.
	# Armado no se toca: sacarlo del árbol anularía la cuenta atrás.
	if target.is_in_group("explosives") and not target.is_armed():
		(target as Node).reparent(vehicle.get_parent())
	_joint = PinJoint3D.new()
	_joint.name = "TowJoint"
	get_tree().root.add_child(_joint)
	_joint.global_position = _hook_point()
	_joint.node_a = vehicle.get_path()
	_joint.node_b = (target as Node).get_path()


func release() -> void:
	if _joint != null and is_instance_valid(_joint):
		_joint.queue_free()
	_joint = null
	_target = null
	if _immediate != null:
		_immediate.clear_surfaces()


func is_hooked() -> bool:
	return _target != null and is_instance_valid(_target)


func _exit_tree() -> void:
	release()
	if _cable != null and is_instance_valid(_cable):
		_cable.queue_free()
		_cable = null


func hooked_target():
	return _target if is_hooked() else null


func _hook_point() -> Vector3:
	return vehicle.global_transform * Vector3(0.0, 0.55, 2.5)


func _physics_process(_delta: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	if _joint != null and not is_hooked():
		release()
	elif is_hooked() and _hook_point().distance_to(_target.global_position) > BREAK_DISTANCE:
		release()
	_update_cable()


func _update_cable() -> void:
	if _immediate == null or not _cable.is_inside_tree():
		return
	_immediate.clear_surfaces()
	if not is_hooked():
		return
	_immediate.surface_begin(Mesh.PRIMITIVE_LINES)
	_immediate.surface_add_vertex(_hook_point())
	_immediate.surface_add_vertex(_target.global_position)
	_immediate.surface_end()
