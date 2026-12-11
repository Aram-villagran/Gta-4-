extends SceneTree
## Banco de pruebas del sedán. Instancia un vehículo nuevo sobre un plano
## rígido para cada medición y reporta reposo, bache, aceleración, frenada,
## giro, balanceo y marcha atrás. Sirve para calibrar engine_force, brake,
## suspensión y dirección.
##
## Uso: godot --headless --path liberty_godot -s res://tools/vehicle_bench.gd

const SEDAN_SCENE := "res://scenes/vehicle/sedan.tscn"
const PATROL_SCENE := "res://scenes/police/police_patrol.tscn"
const START := Vector3(0, 1.0, 0)

var _sedan = null
var _patrol = null
var _fails: Array[String] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	_add_ground()
	await _test_bump()
	await _test_acceleration()
	await _test_braking()
	await _test_yaw()
	await _test_lean()
	await _test_reverse()
	await _test_patrol_brake()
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


## Golpe vertical en reposo: la suspensión debe absorberlo en un solo rebote.
func _test_bump() -> void:
	await _spawn()
	_print_settle()
	var rest: float = _sedan.global_position.y
	_sedan.linear_velocity.y -= 1.5
	var peak := rest
	var rebounds := 0
	var was_above := false
	var settled := -1.0
	for i in 120:
		await physics_frame
		var y: float = _sedan.global_position.y
		peak = maxf(peak, y)
		var above := y - rest > 0.005
		if above and not was_above:
			rebounds += 1
		was_above = above
		if settled < 0.0 and i > 6 and absf(y - rest) <= 0.01:
			settled = float(i) / 60.0
	print("bache: reposo=%.3f pico=+%.3fm rebotes=%d asentado=%.2fs" % [
		rest, peak - rest, rebounds, settled])
	_expect(rebounds <= 1, "el bache deja como mucho un rebote")
	_expect(settled >= 0.0 and settled <= 0.45, "el coche se asienta en 0,45 s")


func _test_acceleration() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	var frames := 0
	var time_to_50 := -1.0
	var time_to_100 := -1.0
	var squat := 0.0
	while frames < 900:
		await physics_frame
		frames += 1
		var speed: float = _sedan.speed_kmh()
		if frames <= 90:
			squat = maxf(squat, _pitch_deg())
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
	print("aceleracion: hundimiento_trasero=%.1f°" % squat)
	_expect(squat <= 3.5, "el hundimiento trasero no pasa de 3,5°")
	_expect(time_to_50 >= 3.4 and time_to_50 <= 3.9, "0-50 km/h en 3,4-3,9 s")
	_expect(time_to_100 >= 9.5 and time_to_100 <= 10.2, "0-100 km/h en 9,5-10,2 s")
	_expect(_sedan.speed_kmh() >= 122.0 and _sedan.speed_kmh() <= 128.0,
		"la velocidad máxima queda entre 122 y 128 km/h")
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


## Arranca hasta `target_kmh` y frena a fondo; devuelve tiempo, distancia,
## picada máxima y vertical del coche.
func _measure_brake(target_kmh: float) -> Dictionary:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	while _sedan.speed_kmh() < target_kmh:
		await physics_frame
	var start: Vector3 = _sedan.global_position
	_sedan.set_input_override(0.0, true, 0.0)
	var frames := 0
	var dive := 0.0
	while _sedan.speed_kmh() > 2.0 and frames < 900:
		await physics_frame
		frames += 1
		dive = maxf(dive, absf(_pitch_deg()))
	return {
		"time": float(frames) / 60.0,
		"dist": start.distance_to(_sedan.global_position),
		"dive": dive,
		"up": _sedan.global_transform.basis.y.y,
	}


func _test_braking() -> void:
	var from50 := await _measure_brake(50.0)
	print("frenada 50→0: tiempo=%.2fs distancia=%.2fm picada=%.1f° up=%.2f" % [
		from50["time"], from50["dist"], from50["dive"], from50["up"]])
	_expect(from50["dist"] >= 7.5 and from50["dist"] <= 9.5,
		"la frenada desde 50 km/h queda entre 7,5 y 9,5 m")
	_expect(from50["time"] <= 1.4, "la frenada desde 50 km/h dura 1,4 s o menos")
	_expect(from50["dive"] <= 4.5, "la picada al frenar no pasa de 4,5°")
	_expect(from50["up"] >= 0.9, "el coche no vuelca al frenar desde 50 km/h")
	var from100 := await _measure_brake(100.0)
	print("frenada 100→0: tiempo=%.2fs distancia=%.2fm picada=%.1f° up=%.2f" % [
		from100["time"], from100["dist"], from100["dive"], from100["up"]])
	_expect(from100["dist"] <= 36.0, "la frenada desde 100 km/h cabe en 36 m")
	_expect(from100["up"] >= 0.9, "el coche no vuelca al frenar desde 100 km/h")


## Giro a 40 km/h con volante a fondo durante 2 s: yaw total en radianes.
func _test_yaw() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	while _sedan.speed_kmh() < 40.0:
		await physics_frame
	var previous: float = _sedan.rotation.y
	var yaw := 0.0
	_sedan.set_input_override(0.35, false, 1.0)
	for _i in 120:
		await physics_frame
		yaw += absf(angle_difference(previous, _sedan.rotation.y))
		previous = _sedan.rotation.y
	print("giro: 2s a 35%% gas y volante completo yaw=%.2frad velocidad=%.1fkm/h" % [
		yaw, _sedan.speed_kmh()])
	_expect(yaw >= 2.22 and yaw <= 2.35, "el giro a 40 km/h abre al menos 2,22 rad en 2 s")


## Volante a fondo durante 3 s a 60 km/h: balanceo y estabilidad.
func _test_lean() -> void:
	await _spawn()
	_sedan.set_input_override(1.0, false, 0.0)
	while _sedan.speed_kmh() < 60.0:
		await physics_frame
	var max_roll := 0.0
	_sedan.set_input_override(0.35, false, 1.0)
	for _i in 180:
		await physics_frame
		max_roll = maxf(max_roll, absf(_roll_deg()))
	var up: float = _sedan.global_transform.basis.y.y
	print("balanceo: max=%.1f° up=%.2f velocidad=%.1fkm/h" % [
		max_roll, up, _sedan.speed_kmh()])
	_expect(max_roll <= 7.0, "el balanceo no pasa de 7° a 60 km/h")
	_expect(up >= 0.9, "el coche no vuelca con el volante a fondo")


func _test_reverse() -> void:
	await _spawn()
	_sedan.set_input_override(0.0, true, 0.0)
	await _wait(240)
	var fwd: float = _sedan.linear_velocity.dot(-_sedan.global_transform.basis.z)
	print("reversa: velocidad=%.1fkm/h tras_4s=%.2fm yaw=%.2frad" % [
		fwd * 3.6, START.distance_to(_sedan.global_position), _sedan.rotation.y])
	_expect(fwd * 3.6 <= -25.0 and fwd * 3.6 >= -30.0,
		"la reversa llega a -25/-30 km/h en 4 s")


## Misma frenada de 50→0 sobre la patrulla: no debe volcar.
func _test_patrol_brake() -> void:
	_patrol = load(PATROL_SCENE).instantiate()
	_patrol.position = Vector3(60.0, 1.0, 0.0)
	root.add_child(_patrol)
	await _wait(150)
	_patrol.set_input_override(1.0, false, 0.0)
	while _patrol.speed_kmh() < 50.0:
		await physics_frame
	var start: Vector3 = _patrol.global_position
	_patrol.set_input_override(0.0, true, 0.0)
	var frames := 0
	var min_up := 1.0
	while _patrol.speed_kmh() > 2.0 and frames < 900:
		await physics_frame
		frames += 1
		min_up = minf(min_up, _patrol.global_transform.basis.y.y)
	print("patrulla 50→0: tiempo=%.2fs distancia=%.2fm up_min=%.2f" % [
		float(frames) / 60.0, start.distance_to(_patrol.global_position), min_up])
	_expect(min_up >= 0.9, "la patrulla no vuelca al frenar desde 50 km/h")
	_patrol.queue_free()
	_patrol = null


func _pitch_deg() -> float:
	var fwd: Vector3 = -_sedan.global_transform.basis.z
	return rad_to_deg(atan2(fwd.y, Vector2(fwd.x, fwd.z).length()))


func _roll_deg() -> float:
	var basis: Basis = _sedan.global_transform.basis
	return rad_to_deg(atan2(basis.x.y, basis.y.y))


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
