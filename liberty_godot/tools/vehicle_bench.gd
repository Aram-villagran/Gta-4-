extends SceneTree
## Banco de pruebas del sedán. Instancia un vehículo nuevo sobre un plano
## rígido para cada medición y reporta reposo, aceleración, frenada, giro y
## marcha atrás. Sirve para calibrar engine_force, brake y suspensión.
##
## Uso: godot --headless --path liberty_godot -s res://tools/vehicle_bench.gd

const SEDAN_SCENE := "res://scenes/vehicle/sedan.tscn"
const START := Vector3(0, 1.0, 0)

var _sedan = null
var _fails: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_add_ground()
	await _spawn()
	_print_settle()
	await _test_acceleration()
	await _test_braking()
	await _test_steering()
	await _test_reverse()
	quit(1 if not _fails.is_empty() else 0)


func _spawn() -> void:
	if _sedan != null:
		_sedan.queue_free()
		await _wait(4)
	_sedan = load(SEDAN_SCENE).instantiate()
	_sedan.position = START
	root.add_child(_sedan)
	_sedan.controlled = true
	await _wait(150)


func _print_settle() -> void:
	var contact := 0
	for wheel in _sedan.get_children():
		if wheel is VehicleWheel3D and wheel.is_in_contact():
			contact += 1
	print("reposo: altura=%.3f ruedas_en_contacto=%d" % [_sedan.global_position.y, contact])


func _test_acceleration() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	var frames := 0
	var time_to_50 := -1.0
	var time_to_100 := -1.0
	while frames < 900:
		await physics_frame
		frames += 1
		var speed: float = _sedan.speed_kmh()
		if frames % 120 == 0:
			print("  t=%.0fs v=%.0fkm/h fuerza=%.0fN marcha=%d rpm=%d" % [
				float(frames) / 60.0, speed, _sedan.engine_force,
				_sedan.drivetrain.gear, roundi(_sedan.drivetrain.rpm)])
		if time_to_50 < 0.0 and speed >= 50.0:
			time_to_50 = float(frames) / 60.0
		if time_to_100 < 0.0 and speed >= 100.0:
			time_to_100 = float(frames) / 60.0
	print("aceleracion: 0-50=%.2fs 0-100=%.2fs maxima=%.1fkm/h marcha=%d rpm=%d" % [
		time_to_50, time_to_100, _sedan.speed_kmh(), _sedan.drivetrain.gear,
		roundi(_sedan.drivetrain.rpm)])
	_report_gearbox()


## Valida que la caja subió 1ª→4ª, que las RPM caen al cambiar y que el par
## real de cada relación es estrictamente menor en la marcha siguiente.
func _report_gearbox() -> void:
	var drivetrain = _sedan.drivetrain
	var sequence := ""
	var rpm_ok := true
	var torque_ok := true
	var previous_torque := 0.0
	for shift in drivetrain.shifts:
		sequence += "%d>%d " % [shift["from"], shift["to"]]
		if float(shift["rpm_after"]) >= float(shift["rpm_before"]):
			rpm_ok = false
		if previous_torque > 0.0 and float(shift["torque_after"]) >= previous_torque:
			torque_ok = false
		previous_torque = float(shift["torque_after"])
	var ratios: Array[String] = []
	for g in range(1, 5):
		ratios.append("%.2f" % drivetrain.torque_multiplier(g))
	print("caja: cambios=%d down=%d secuencia=%s par_por_marcha=%s" % [
		drivetrain.upshifts, drivetrain.downshifts, sequence.strip_edges(),
		", ".join(ratios)])
	_expect(drivetrain.upshifts >= 3, "la caja sube al menos tres marchas")
	_expect(sequence.begins_with("1>2 2>3 3>4"), "la secuencia es 1ª→2ª→3ª→4ª")
	_expect(rpm_ok, "las RPM caen en cada cambio ascendente")
	_expect(torque_ok, "el multiplicador de par baja con cada marcha")
	_expect(drivetrain.gear >= 4, "la conducción termina en 4ª o superior")


func _expect(condition: bool, label: String) -> void:
	print("  OK   " + label if condition else "  FALLO " + label)
	if not condition:
		_fails.append(label)


func _test_braking() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	while _sedan.speed_kmh() < 50.0:
		await physics_frame
	_sedan.set_input_override(0.0, true, 0.0)
	var start: Vector3 = _sedan.global_position
	var frames := 0
	while _sedan.speed_kmh() > 2.0 and frames < 600:
		await physics_frame
		frames += 1
	print("frenada: desde_50kmh=%.2fs distancia=%.2fm desaceleracion=%.1fm/s2" % [
		float(frames) / 60.0, start.distance_to(_sedan.global_position),
		13.9 / maxf(float(frames) / 60.0, 0.001)])


func _test_steering() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	while _sedan.speed_kmh() < 40.0:
		await physics_frame
	var start_yaw: float = _sedan.rotation.y
	_sedan.set_input_override(0.35, false, 1.0)
	await _wait(120)
	print("giro: 2s a 35%% gas y volante completo yaw=%.2frad velocidad=%.1fkm/h" % [
		absf(angle_difference(start_yaw, _sedan.rotation.y)), _sedan.speed_kmh()])


func _test_reverse() -> void:
	await _spawn()
	_sedan.set_input_override(0.0, true, 0.0)
	await _wait(240)
	var fwd: float = _sedan.linear_velocity.dot(-_sedan.global_transform.basis.z)
	print("reversa: velocidad=%.1fkm/h tras_4s=%.2fm yaw=%.2frad" % [
		fwd * 3.6,
		START.distance_to(_sedan.global_position), _sedan.rotation.y])


func _wait(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _add_ground() -> void:
	var ground := StaticBody3D.new()
	ground.position = Vector3(0, -0.5, 0)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4000, 1, 4000)
	mesh.mesh = box
	ground.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	collision.shape = shape
	ground.add_child(collision)
	root.add_child(ground)
