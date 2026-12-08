extends Node
## Rebanada 11 (Fase 4): escultura final. 4A — cinco perfiles con masa y techo
## propios, caja por clase, reparto de frenada 64/36, ABS pulsante, freno de
## mano, giro visual de ruedas y luces de freno. 4B — fachada y seguridad de
## The Triangle, bebidas, propina, embriaguez, regla "no tocar" y cabina VIP.

const VehicleProfiles := preload("res://scripts/vehicle/vehicle_profiles.gd")
const TirePhysics := preload("res://scripts/vehicle/tire_physics.gd")
const Drivetrain := preload("res://scripts/vehicle/drivetrain.gd")
const ClubTacon := preload("res://scripts/world/club_tacon.gd")

const SEDAN_SCENE := "res://scenes/vehicle/sedan.tscn"
const CLUB_SCENE := "res://scenes/interior/nightclub.tscn"
const CAR_START := Vector3(0.0, 1.0, 250.0)
const BAR_LOCAL := Vector3(-12.0, 0.0, -8.0)

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _player = null
var _money = null
var _wanted = null
var _started := false
var _done := false
var _sedan = null
var _tacon = null
var _club = null
var _interactions = null


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb
	_player = tree.get_first_node_in_group("player")
	_money = tree.root.get_node_or_null("GlobalMoney")
	_wanted = tree.root.get_node_or_null("WantedManager")


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	_profiles()
	_drivetrain_profiles()
	_brake_split()
	_abs_and_handbrake()
	await _sedan_visuals()
	if _sedan != null and is_instance_valid(_sedan):
		_sedan.free()
	await _security_facade()
	await _club_interactions()
	_cleanup()
	_done = true


## [97] Cinco clases con masa, techo y tracción propias.
func _profiles() -> void:
	print("[97] 4A: cinco perfiles con masa, techo y tracción distintos")
	var names: Array = VehicleProfiles.names()
	_check.call(names.size() == 5, "hay cinco clases de vehículo")
	var masses := {}
	var tops := {}
	for key in names:
		masses[VehicleProfiles.mass_kg(key)] = true
		tops[VehicleProfiles.top_speed_kmh(key)] = true
	_check.call(masses.size() == 5, "cada clase declara una masa propia")
	_check.call(tops.size() == 5, "cada clase declara un techo de velocidad propio")
	_check.call(VehicleProfiles.mass_kg("truck") > VehicleProfiles.mass_kg("suv") \
		and VehicleProfiles.mass_kg("suv") > VehicleProfiles.mass_kg("sedan") \
		and VehicleProfiles.mass_kg("sedan") > VehicleProfiles.mass_kg("sports"),
		"la masa crece del deportivo al camión")
	_check.call(VehicleProfiles.top_speed_kmh("sports") > 160.0 \
		and VehicleProfiles.top_speed_kmh("truck") < 100.0,
		"el deportivo supera 160 y el camión no llega a 100")
	_check.call(VehicleProfiles.wheels_drive(null, "suv") \
		and not VehicleProfiles.wheels_drive(null, "sedan"),
		"solo la SUV mueve el eje delantero")


## [98] La caja aplicada cambia las RPM a la misma velocidad.
func _drivetrain_profiles() -> void:
	print("[98] 4A: la caja de cada clase cambia las RPM")
	var truck := Drivetrain.new()
	truck.set_profile(VehicleProfiles.drivetrain_data("truck"))
	var sports := Drivetrain.new()
	sports.set_profile(VehicleProfiles.drivetrain_data("sports"))
	truck.update(0.5, 5.0, 1.0 / 60.0)
	sports.update(0.5, 5.0, 1.0 / 60.0)
	_check.call(absf(truck.rpm - sports.rpm) > 500.0,
		"a 18 km/h el camión gira mucho más alto que el deportivo (%.0f/%.0f)" \
			% [truck.rpm, sports.rpm])
	_check.call(truck.rpm <= 4200.0 and sports.rpm <= 7800.0,
		"cada caja respeta su corte de RPM")


## [99] Reparto 64/36 del pedal de freno.
func _brake_split() -> void:
	print("[99] 4A: reparto de frenada 64/36")
	var physics = TirePhysics.new()
	var split: Vector2 = physics.brakes(30.0, false, 1000.0, false, 1.0 / 60.0)
	_check.call(is_equal_approx(split.x, 640.0) and is_equal_approx(split.y, 360.0),
		"el 64 %% va delante y el 36 %% detrás (%.0f/%.0f)" % [split.x, split.y])
	_check.call(is_equal_approx(split.x + split.y, 1000.0),
		"el reparto conserva la fuerza total")


## [100] ABS pulsante por encima de 55 km/h y rampa del freno de mano.
func _abs_and_handbrake() -> void:
	print("[100] 4A: ABS pulsante y freno de mano con rampa")
	var physics = TirePhysics.new()
	var released := 0
	for _i in 30:
		var split: Vector2 = physics.brakes(96.0, true, 3000.0, true, 1.0 / 60.0)
		if split.x + split.y < 1500.0 and physics.abs_releasing():
			released += 1
	_check.call(released >= 2, "el ABS libera presión a 96 km/h (%d frames)" % released)
	var low: Vector2 = physics.brakes(30.0, true, 3000.0, true, 1.0 / 60.0)
	_check.call(is_equal_approx(low.x, 1920.0) and not physics.abs_releasing(),
		"por debajo de 55 km/h no hay pulsación")
	var left := VehicleWheel3D.new()
	var right := VehicleWheel3D.new()
	for wheel in [left, right]:
		wheel.wheel_friction_slip = 1.85
	for _i in 12:
		physics.handbrake(left, right, true, 1.0 / 60.0)
	_check.call(left.wheel_friction_slip < 1.4 and physics.is_handbraking(),
		"el freno de mano baja el agarre trasero a %.2f" % left.wheel_friction_slip)
	for _i in 12:
		physics.handbrake(left, right, false, 1.0 / 60.0)
	_check.call(not physics.is_handbraking(), "al soltarlo la rampa termina")
	left.free()
	right.free()


## [101] Ruedas que giran con la velocidad y pilotos que se encienden con S.
func _sedan_visuals() -> void:
	print("[101] 4A: giro visual de ruedas y luces de freno con S")
	var scene: PackedScene = load(SEDAN_SCENE)
	if scene == null:
		_check.call(false, "la escena del sedán carga")
		return
	_sedan = scene.instantiate()
	_district.add_child(_sedan)
	_sedan.global_position = CAR_START
	_sedan.rotation = Vector3.ZERO
	_sedan.controlled = true
	await _wait(40)
	var tire: MeshInstance3D = _sedan.get_node("WheelFrontLeft/Tire")
	var before: Quaternion = tire.quaternion
	_sedan.set_input_override(1.0, false, 0.0)
	await _wait(90)
	_check.call(absf(before.angle_to(tire.quaternion)) > 0.2,
		"las ruedas giran al acelerar")
	_check.call(_sedan.linear_velocity.length() > 2.0,
		"el sedán arranca con el perfil de fábrica")
	var lights = _sedan.get_node_or_null("VehicleLights")
	var tails: Array = lights.get("_tail_materials") if lights != null else []
	var idle := float(tails[0].emission_energy_multiplier) if tails.size() > 0 else 0.0
	_sedan.set_input_override(0.0, true, 0.0)
	await _wait(4)
	var lit := float(tails[0].emission_energy_multiplier) if tails.size() > 0 else 0.0
	_check.call(lit > idle * 2.0, "los pilotos se encienden con S (%.1f→%.1f)" % [idle, lit])
	_sedan.clear_input_override()


## [102] Fachada de The Triangle y guardias con colisión.
func _security_facade() -> void:
	print("[102] 4B: fachada y seguridad de The Triangle")
	_tacon = ClubTacon.new()
	_district.add_child(_tacon)
	_tacon.setup(Vector3(25.0, 0.18, -17.0))
	await _wait(2)
	_check.call(_tacon.is_in_group("club_security"), "la seguridad se registra en su grupo")
	_check.call(_tacon.guard_count() == 2, "hay dos guardias en la puerta")
	_check.call(_tacon.has_node("VelvetPost-1") and _tacon.has_node("VelvetPost1"),
		"los postes de terciopelo tienen colisión propia")
	var sign_label := _tacon.get_node_or_null("TaconSign") as Label3D
	_check.call(sign_label != null and sign_label.text == "THE TRIANGLE",
		"el cartel anuncia THE TRIANGLE")
	_tacon.provoke()
	_check.call(_tacon.is_hostile(), "provocado, la seguridad responde")
	_tacon.calm()
	_check.call(not _tacon.is_hostile(), "al alejarse, la seguridad se calma")


## [103] Bebidas, embriaguez, propina, regla de seguridad y cabina VIP.
func _club_interactions() -> void:
	print("[103] 4B: bebidas, propina, regla de seguridad y cabina VIP")
	var scene: PackedScene = load(CLUB_SCENE)
	if scene == null:
		_check.call(false, "la escena del club carga")
		return
	_club = scene.instantiate()
	_tree.root.add_child(_club)
	_club.setup(_player)
	_interactions = _club.get_node_or_null("ClubInteractions")
	_check.call(_interactions != null and _interactions.drink_count() == 3,
		"la carta tiene tres bebidas")
	_club.global_position = Vector3.ZERO
	_player.global_position = BAR_LOCAL
	await _idle(3)
	_check.call(_club.get_near_station() == "bar", "el jugador está en la barra")
	var money := 500
	_money.money = money
	_player.health = 40.0
	_interactions.call("_select_drink", 0)
	_check.call(_money.money == money - 20 and _player.health > 60.0,
		"la tónica cuesta $20 y cura 25")
	_interactions.call("_select_drink", 1)
	_check.call(_interactions.is_drunk(), "el trago doble emborracha")
	_wanted.set_stars(2)
	var armor_before: float = _player.armor
	_interactions.call("_select_drink", 2)
	_check.call(_money.money == money - 185 \
		and _player.armor >= armor_before + 50.0 and _wanted.stars == 1,
		"la botella VIP da chaleco y quita una estrella")
	_money.money = money
	_wanted.set_stars(2)
	var stage := _club.get_stage() as Node3D
	_player.global_position = stage.global_position + Vector3(0.0, 0.0, 2.0)
	await _idle(3)
	for _i in 3:
		_interactions.call("_tip")
	_check.call(_interactions.tips_total() == 75, "tres propinas suman $75")
	_interactions.call("_tip")
	_check.call(_interactions.tips_total() == 0 and _wanted.stars == 1,
		"a los $100 de propina baja una estrella")
	var health: float = _player.health
	_wanted.set_stars(0)
	_interactions.call("_breach")
	_check.call(_interactions.breaches() == 1 and not _interactions.is_security_hostile(),
		"el primer aviso no rompe la calma")
	_interactions.call("_breach")
	_check.call(_interactions.is_security_hostile() and _player.health < health,
		"la segunda falta vuelve hostil a la seguridad")
	var hostile_guard := false
	for guard in get_tree().get_nodes_in_group("club_security"):
		if guard.has_method("is_hostile") and guard.is_hostile():
			hostile_guard = true
	_check.call(hostile_guard, "los guardias de la puerta se suman a la expulsión")
	_money.money = money
	_interactions.start_vip_dance()
	_check.call(_club.get_vip().is_dancing() and _money.money == money - 100,
		"la cabina VIP cobra $100 y arranca el baile privado")
	_wanted.set_stars(3)
	_club.get_vip().call("_restore_player", 2)
	_check.call(_wanted.stars == 1, "el baile privado quita dos estrellas")
	var previous = _club.get_vip().get("_previous_camera")
	if previous != null and is_instance_valid(previous):
		previous.make_current()


func _wait(frames: int) -> void:
	for _i in frames:
		await _tree.physics_frame


func _idle(frames: int) -> void:
	for _i in frames:
		await _tree.process_frame


func _cleanup() -> void:
	if _club != null and is_instance_valid(_club):
		_club.free()
	if _tacon != null and is_instance_valid(_tacon):
		_tacon.free()
	if _sedan != null and is_instance_valid(_sedan):
		_sedan.free()
