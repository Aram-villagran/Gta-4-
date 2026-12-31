extends Node3D
## Ambulancia de emergencia: furgoneta blanca con paramédicos que reanima a los
## peatones inconscientes. Avanza de forma cinemática (sin ruedas físicas) hasta
## el peatón, despliega dos sanitarios y se marcha al terminar.
## Grupos: "emergency" y "ambulances".

const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const FleetSpecs := preload("res://scripts/vehicles/visual/fleet_specs.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")

const SPEED := 16.0
const REVIVE_TIME := 2.0
const ARRIVE_DISTANCE := 5.0
const LEAVE_TIME := 3.0

const WHEEL_RADIUS := 0.45
const PAINT_COLOR := Color(0.93, 0.95, 0.96)

var _target = null
var _target_pos: Vector3 = Vector3.ZERO
var _has_target := false
var _arrived := false
var _revived := false
var _leaving := false
var _leave_timer := 0.0
var _revive_timer := 0.0
var _strobe_time := 0.0

var _paramedics: Array = []
var _red_light: OmniLight3D = null
var _blue_light: OmniLight3D = null
var _white_material: StandardMaterial3D = null
var _red_material: StandardMaterial3D = null
var _skin_material: StandardMaterial3D = null


func _ready() -> void:
	add_to_group("emergency")
	add_to_group("ambulances")
	_make_materials()
	_build_body()
	_build_lights()


func _physics_process(delta: float) -> void:
	_update_strobe(delta)

	if _leaving:
		_leave_timer -= delta
		if _leave_timer <= 0.0:
			queue_free()
		return

	# El objetivo pudo liberarse o recuperarse sin nuestra intervención: en ese
	# caso la ambulancia abandona la escena tras unos segundos.
	if not _is_target_valid() or not _target.is_downed():
		_begin_leave()
		return

	if not _arrived:
		_move_toward_target(delta)
		return

	if not _revived:
		_revive_timer -= delta
		if _revive_timer <= 0.0:
			_finish_revive()


## Fija al peatón que hay que asistir y calcula el punto de parada a su lado.
func set_target(ped) -> void:
	_target = ped
	_has_target = ped != null and is_instance_valid(ped) and ped is Node3D
	if _has_target:
		_target_pos = (ped as Node3D).global_position + Vector3(2.5, 0.0, 0.0)


## Coloca la ambulancia junto al objetivo y activa la fase de llegada (pruebas).
func arrive_now() -> void:
	if _has_target:
		global_position = _target_pos + Vector3(-2.0, 0.0, 0.0)
	_start_arrival()


## Reanima al peatón de inmediato sin esperar el temporizador (pruebas).
func revive_now() -> bool:
	if not _is_target_valid() or not _target.is_downed():
		return false
	# pedestrian_revived lo emite solo el peatón en revive() (dueño del estado).
	_target.revive()
	_revived = true
	_begin_leave()
	return true


func is_arrived() -> bool:
	return _arrived


func has_revived() -> bool:
	return _revived


func paramedic_count() -> int:
	return _paramedics.size()


func _is_target_valid() -> bool:
	return _has_target and is_instance_valid(_target) \
		and _target is Node3D and _target.has_method("is_downed") \
		and not _target.is_queued_for_deletion()


func _move_toward_target(delta: float) -> void:
	var to_target: Vector3 = _target_pos - global_position
	to_target.y = 0.0
	var distance := to_target.length()
	if distance <= ARRIVE_DISTANCE:
		_start_arrival()
		return
	var direction := to_target / distance
	global_position += direction * SPEED * delta
	# La furgoneta mira hacia donde avanza (el frente local es -Z).
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z),
		delta * 4.0)


func _start_arrival() -> void:
	if _arrived:
		return
	_arrived = true
	_spawn_paramedics()
	_revive_timer = REVIVE_TIME


func _finish_revive() -> void:
	if _is_target_valid() and _target.is_downed():
		_target.revive()  # emite pedestrian_revived el propio peatón
		_revived = true
	_begin_leave()


func _begin_leave() -> void:
	if _leaving:
		return
	_leaving = true
	_leave_timer = LEAVE_TIME


func _spawn_paramedics() -> void:
	if not _paramedics.is_empty():
		return
	var offsets := [Vector3(2.0, 0.0, 1.1), Vector3(-2.0, 0.0, 0.4)]
	for i in offsets.size():
		var medic := Node3D.new()
		medic.name = "Paramedic%d" % (i + 1)
		medic.position = offsets[i]
		add_child(medic)
		_add_box(medic, "Body", Vector3(0.5, 0.95, 0.32),
			Vector3(0.0, 0.55, 0.0), _white_material)
		_add_box(medic, "Head", Vector3(0.3, 0.3, 0.3),
			Vector3(0.0, 1.18, 0.0), _skin_material)
		_add_box(medic, "CrossH", Vector3(0.24, 0.07, 0.03),
			Vector3(0.0, 0.72, -0.17), _red_material)
		_add_box(medic, "CrossV", Vector3(0.07, 0.24, 0.03),
			Vector3(0.0, 0.72, -0.17), _red_material)
		_paramedics.append(medic)


func _update_strobe(delta: float) -> void:
	_strobe_time += delta
	var red_on := int(_strobe_time * 8.0) % 2 == 0
	if _red_light != null:
		_red_light.light_energy = 5.0 if red_on else 0.0
	if _blue_light != null:
		_blue_light.light_energy = 0.0 if red_on else 5.0


func _make_materials() -> void:
	_white_material = StandardMaterial3D.new()
	_white_material.albedo_color = Color(0.93, 0.95, 0.96)
	_white_material.roughness = 0.34
	_white_material.metallic = 0.15

	_red_material = StandardMaterial3D.new()
	_red_material.albedo_color = Color(0.72, 0.05, 0.06)
	_red_material.roughness = 0.42

	_skin_material = StandardMaterial3D.new()
	_skin_material.albedo_color = Color(0.82, 0.65, 0.52)
	_skin_material.roughness = 0.78


func _build_body() -> void:
	var shell := MeshInstance3D.new()
	shell.name = "Body"
	add_child(shell)
	var paint := AutomotiveShader.paint({"color": PAINT_COLOR}, "van_cargo")
	CurvedSkin.mount(self, shell, FleetSpecs.of("ambulance"), paint)
	var index := 0
	for side in [-1.0, 1.0]:
		for axle in [-1.7, 1.7]:
			_add_wheel(index, side * 0.95, axle)
			index += 1

func _add_wheel(index: int, x: float, z: float) -> void:
	var wheel := Node3D.new()
	wheel.name = "Wheel%d" % index
	wheel.position = Vector3(x, WHEEL_RADIUS, z)
	add_child(wheel)
	CurvedSkin.mount_wheel(wheel, WHEEL_RADIUS)

func _build_lights() -> void:
	_red_light = OmniLight3D.new()
	_red_light.name = "RedStrobe"
	_red_light.light_color = Color(1.0, 0.12, 0.1)
	_red_light.light_energy = 5.0
	_red_light.omni_range = 10.0
	_red_light.shadow_enabled = false
	_red_light.position = Vector3(0.8, 2.57, -1.4)
	add_child(_red_light)

	_blue_light = OmniLight3D.new()
	_blue_light.name = "BlueStrobe"
	_blue_light.light_color = Color(0.15, 0.35, 1.0)
	_blue_light.light_energy = 0.0
	_blue_light.omni_range = 10.0
	_blue_light.shadow_enabled = false
	_blue_light.position = Vector3(-0.8, 2.57, -1.4)
	add_child(_blue_light)


func _add_box(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	parent.add_child(instance)
	return instance
