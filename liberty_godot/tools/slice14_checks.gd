extends Node
## Rebanada 14 (Fase 5C, LOD): PhysicsBubble y PedKinematics (SpatialGrid, AiScheduler
## y RenderOptimizer van en la 14b). Coche y peatón sintéticos viven en un SubViewport
## con mundo propio a 600-700 m sobre el jugador: ningún oyente de daño o explosión
## (< 60 m) reacciona.

const PB := preload("res://scripts/vehicle/physics_bubble.gd")
const Niveles := preload("res://scripts/world/sim_levels.gd")
const PK := preload("res://scripts/pedestrian/ped_kinematics.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const CAR_UP := 600.0
const PED_UP := 700.0
const NEAR_UP := 20.0
const CYCLES := 5
const CAR_TOP := Vector3(0.0, 1.4, 0.0)
const PED_V := Vector3(1.5, -1.0, 0.5)
const PED_SRC := "extends CharacterBody3D\nvar _state := \"walk\"\nvar _health := 25.0\nvar HEALTH := 25.0\nfunc get_state() -> String:\n\treturn _state\n"

var _tree: SceneTree = null
var _check: Callable = Callable()
var _signals: Node = null
var _player: Node3D = null
var _vp: SubViewport = null
var _made: Array = []
var _dt := 1.0 / 60.0
var _started := false
var _done := false

func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_signals = tree.root.get_node_or_null("GlobalSignals")

func finished() -> bool:
	return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	_player = _tree.get_first_node_in_group("player") as Node3D
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	_vp = _track(SubViewport.new())
	_vp.own_world_3d = true  # física propia: nada del distrito choca con los cuerpos de prueba
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_tree.root.add_child(_vp)
	if _player == null:
		_check.call(false, "hay jugador como foco de PhysicsBubble y PedKinematics")
	else:
		var saved_force: bool = PB.force_rigid
		PB.force_rigid = false
		PB.install(_tree)
		var car: VehicleBody3D = await _bubble()
		await _wake(car)
		await _preserved(car)
		PB.force_rigid = saved_force
		await _peds()
	print("[147] 5C: limpieza de la rebanada 14")
	_vp.free()
	await _tree.process_frame
	var alive := _made.filter(is_instance_valid)
	_check.call(alive.is_empty(), "los %d nodos creados están liberados (vivos: %d)" % [_made.size(), alive.size()])
	_done = true

## [140] Congelación cinemática fuera de 60 m y ciclos sin NaN.
func _bubble() -> VehicleBody3D:
	print("[140] 5C: PhysicsBubble congela fuera de la burbuja sin NaN")
	_check.call(Niveles.ring_for(59.0, 0) == 0 and Niveles.ring_for(61.0, 0) == 1 and Niveles.ring_for(59.0, 1) == 1, "el anillo completo llega a 60 m, con histéresis al volver")
	var near := _player.global_position + Vector3(0.0, NEAR_UP, 0.0)
	_floor(_far())
	_floor(near)
	var car := _car()
	var mask := car.collision_mask
	var ok := [true, true, true, true]  # congela, avanza, descongela, finito
	for i in CYCLES:
		_place(car, _far() + CAR_TOP)
		ok[0] = ok[0] and await _tick_until(car, true) and car.collision_mask == 0 \
			and car.freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC and car.get_meta(&"pb_mask", -1) == mask
		var start := car.global_position
		ok[1] = ok[1] and await _ticks(car, true)
		var step := car.global_position - start
		ok[1] = ok[1] and step.z < 0.0 and absf(step.x) < 0.001 and absf(step.y) < 0.001
		ok[3] = ok[3] and _finite(car)
		_place(car, near + CAR_TOP)
		ok[2] = ok[2] and await _tick_until(car, false) and not car.freeze and car.collision_mask == mask
		ok[2] = ok[2] and await _ticks(car, false)
		ok[3] = ok[3] and _finite(car)
	_check.call(ok[0], "a %.0f m queda congelado (FREEZE_MODE_KINEMATIC, máscara 0, pb_mask)" % CAR_UP)
	_check.call(ok[1], "congelado, tick() devuelve true y avanza analítico por -Z sin caer")
	_check.call(ok[2], "a %.0f m vuelve a rígido con su máscara %d" % [NEAR_UP, mask])
	_check.call(ok[3], "%d ciclos fuera/dentro sin NaN en posición, rotación, velocidades y ruedas" % CYCLES)
	return car

## [141] Despertar inmediato: wake_vehicle, vehicle_damaged, explosion y wake_in_radius.
func _wake(car: VehicleBody3D) -> void:
	print("[141] 5C: PhysicsBubble despierta al instante por daño y explosión")
	var mask := car.collision_mask
	_place(car, _far() + CAR_TOP)
	var ok: bool = await _tick_until(car, true, true)
	PB.wake_vehicle(car, 0.5)
	_check.call(ok and not car.freeze and car.collision_mask == mask, "wake_vehicle descongela en el mismo frame y devuelve la máscara")
	ok = await _ticks(car, false) and float(car.get_meta(&"pb_wake", 0.0)) > 0.0
	_check.call(ok, "mientras dura el despertar sigue rígido fuera de la burbuja")
	if _signals == null:
		_check.call(false, "GlobalSignals disponible para daño y explosión")
		return
	for mode in ["GlobalSignals.vehicle_damaged", "GlobalSignals.explosion", "wake_in_radius"]:
		ok = await _tick_until(car, true, true)
		car.add_to_group(&"vehicles")  # la explosión y wake_in_radius recorren "vehicles" (PB.grid es null)
		if mode == "wake_in_radius":
			ok = ok and PB.wake_in_radius(car.global_position, 3.0) == 1
		elif mode == "GlobalSignals.explosion":
			_signals.emit_explosion(car.global_position, 2.0, 0.0)
		else:
			_signals.emit_vehicle_damaged(car, 1.0)
		car.remove_from_group(&"vehicles")
		_check.call(ok and not PB.is_body_frozen(car) and not car.freeze, "%s despierta al instante el coche congelado" % mode)

## [142] Física rígida preservada: meta force_rigid, fuera del mapa, global, release().
func _preserved(car: VehicleBody3D) -> void:
	print("[142] 5C: PhysicsBubble preserva la física rígida donde debe")
	var mask := car.collision_mask
	car.set_meta(&"pb_wake", 0.0)
	car.set_meta(&"force_rigid", true)
	_place(car, _far() + CAR_TOP)
	var stayed: bool = not await _tick_until(car, true)
	car.remove_meta(&"force_rigid")
	_check.call(stayed, "la meta force_rigid lo mantiene rígido a %.0f m" % CAR_UP)
	var outside := Vector3(5000.0, _far().y, 5000.0)
	_place(car, outside)
	stayed = not await _tick_until(car, true) and not CityConfig.inside_map(outside)
	_check.call(stayed and PB.needs_rigid(car, PB.get_focus_pos(_tree)), "fuera del mapa (CityConfig.inside_map) no se congela nunca")
	_place(car, _far() + CAR_TOP)
	PB.force_rigid = true
	var forced := PB.needs_rigid(car, PB.get_focus_pos(_tree))
	PB.force_rigid = false
	_check.call(forced and not PB.needs_rigid(car, PB.get_focus_pos(_tree)), "PhysicsBubble.force_rigid fuerza rígido; sin él, lejos toca congelar")
	var ok: bool = await _tick_until(car, true)
	PB.release(car)
	_check.call(ok and not car.freeze and car.collision_mask == mask and not PB.is_body_frozen(car), "release() devuelve física rígida y máscara")

## [143] Peatón: analítico fuera de 60 m; move_and_slide al volver o en pánico.
func _peds() -> void:
	print("[143] 5C: PedKinematics analítico fuera de 60 m")
	_check.call(Niveles.RADIO[0] == 60.0 and Niveles.RADIO[1] == 250.0 and Niveles.RADIO[2] == 750.0, "peatones y coches comparten los anillos de 60, 250 y 750 m")
	var script := GDScript.new()
	script.source_code = PED_SRC
	script.reload()
	var ped: CharacterBody3D = _track(CharacterBody3D.new())
	ped.set_script(script)
	var col: CollisionShape3D = _track(CollisionShape3D.new())
	col.shape = CapsuleShape3D.new()
	ped.add_child(col)
	var pf := _player.global_position + Vector3(0.0, PED_UP, 0.0)
	_floor(pf)
	_vp.add_child(ped)
	ped.global_position = pf + Vector3(0.0, 1.52, 0.0)
	ped.velocity = Vector3(0.0, -3.0, 0.0)
	await _tree.physics_frame
	_check.call(PK.move(ped, _dt) and ped.is_on_floor(), "el primer frame usa move_and_slide y apoya en el suelo")
	var analytic := true
	var exact := true
	for i in 5:
		var before := ped.global_position
		analytic = analytic and not await _ped_step(ped)
		var d := ped.global_position - before
		exact = exact and (d - Vector3(PED_V.x, 0.0, PED_V.z) * _dt).length() < 0.001 and ped.velocity.y == 0.0
	_check.call(analytic, "a %.0f m se mueve en analítico 5 frames seguidos" % PED_UP)
	_check.call(exact, "el avance analítico es velocidad × delta en XZ, sin gravedad")
	await _ped_wakes(ped, col)


func _ped_wakes(ped: CharacterBody3D, col: CollisionShape3D) -> void:
	ped.set("_state", "flee")
	var panic: bool = await _ped_step(ped) and ped.is_on_floor() and not col.disabled
	ped.set("_state", "walk")
	var calm: bool = not await _ped_step(ped)
	_check.call(panic and calm, "en pánico (flee) usa move_and_slide con colisión; calmado vuelve al analítico")
	PK.wake(ped, 0.5)
	var woke: bool = await _ped_step(ped)
	ped.set_meta(&"pk_wake", 0)
	var slept: bool = not await _ped_step(ped)
	_check.call(woke and slept, "PedKinematics.wake fuerza move_and_slide fuera de la burbuja")
	ped.global_position = _player.global_position + Vector3(0.0, NEAR_UP, 0.0)
	_check.call(await _ped_step(ped), "al entrar a %.0f m del jugador vuelve a move_and_slide" % NEAR_UP)

func _ped_step(ped: CharacterBody3D) -> bool:
	await _tree.physics_frame
	ped.velocity = PED_V
	return PK.move(ped, _dt)

func _track(node: Node) -> Node:
	_made.append(node)
	return node

func _far() -> Vector3:
	return _player.global_position + Vector3(0.0, CAR_UP, 0.0)

func _floor(pos: Vector3) -> void:
	var body: StaticBody3D = _track(StaticBody3D.new())
	var shape: CollisionShape3D = _track(CollisionShape3D.new())
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200.0, 1.0, 200.0)
	body.add_child(shape)
	_vp.add_child(body)
	body.global_position = pos

func _car() -> VehicleBody3D:
	var car: VehicleBody3D = _track(VehicleBody3D.new())
	car.mass = 1200.0
	var col: CollisionShape3D = _track(CollisionShape3D.new())
	col.shape = BoxShape3D.new()
	col.shape.size = Vector3(1.8, 0.8, 4.0)
	car.add_child(col)
	for i in 4:
		var wheel: VehicleWheel3D = _track(VehicleWheel3D.new())
		wheel.position = Vector3(-0.8 if i % 2 == 0 else 0.8, -0.3, -1.3 if i < 2 else 1.3)
		wheel.wheel_radius = 0.35
		wheel.use_as_traction = i >= 2
		car.add_child(wheel)
	_vp.add_child(car)
	return car

func _place(car: RigidBody3D, pos: Vector3) -> void:
	car.global_transform = Transform3D(Basis.IDENTITY, pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

## tick() en physics frames seguidos hasta `frozen` (máx. 8; evalúa cada 4 frames).
func _tick_until(car: RigidBody3D, frozen: bool, clear_wake := false) -> bool:
	if clear_wake:
		car.set_meta(&"pb_wake", 0.0)
	for i in 8:
		await _tree.physics_frame
		PB.tick(car, _dt)
		if PB.is_body_frozen(car) == frozen:
			return true
	return false

## Tres physics frames seguidos: ¿tick() devolvió siempre `kin`?
func _ticks(car: RigidBody3D, kin: bool) -> bool:
	var ok := true
	for k in 3:
		await _tree.physics_frame
		ok = ok and PB.tick(car, _dt) == kin
	return ok

func _finite(car: VehicleBody3D) -> bool:
	var xf := car.global_transform
	var ok := xf.origin.is_finite() and xf.basis.x.is_finite() and xf.basis.y.is_finite() and xf.basis.z.is_finite() \
		and car.rotation.is_finite() and car.linear_velocity.is_finite() and car.angular_velocity.is_finite()
	for w in car.get_children():
		if w is VehicleWheel3D:
			ok = ok and is_finite(w.get_rpm()) and is_finite(w.get_skidinfo()) and w.global_position.is_finite()
	return ok
