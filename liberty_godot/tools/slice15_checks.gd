extends Node
## Rebanada 15 (Fase 5D): rumbo de los peatones, locomoción del jugador, chasis analítico,
## contravolante progresivo y pintura PBR automotriz (Fresnel, escama y desgaste sin pases extra).

const CD := preload("res://scripts/vehicle/chassis_dynamics.gd")
const SA := preload("res://scripts/vehicle/steer_assist.gd")
const VP := preload("res://scripts/vehicle/vehicle_profiles.gd")
const AS := preload("res://scripts/vehicle/automotive_shader.gd")
const PA := preload("res://scripts/pedestrian/ped_animator.gd")
const PLF_PATH := "res://scripts/player/player_locomotion_fx.gd"  # usa GlobalSignals: en runtime
## La fábrica se carga en runtime: preload-ea autoloads (ver slice13).
const FACTORY_PATH := "res://scripts/vehicle/traffic_factory.gd"
const ARCH: Array[String] = ["ls400", "aston_gt", "corolla"]
const DT := 1.0 / 60.0

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _made: Array = []
var _started := false
var _done := false

func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb

func finished() -> bool: return _done

func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()

func _run() -> void:
	await _npc()
	_player_loco()
	_chassis()
	_steer()
	await _car_hooks()
	_shader()
	for i in 2:  # queue_free se vacía al final del frame
		await _tree.process_frame
	var alive := _made.filter(is_instance_valid)
	_check.call(alive.is_empty(), "los %d nodos de la rebanada 15 están liberados (vivos: %d)" % [_made.size(), alive.size()])
	_done = true

func _parent() -> Node:
	return _district if _district != null else _tree.root

## [148] PedAnimator: el frente (-Z) del peatón sigue a su velocidad sin girar de golpe.
func _npc() -> void:
	print("[148] 5D: el peatón encara su marcha sin girar de golpe")
	var body := CharacterBody3D.new()
	_parent().add_child(body)
	_made.append(body)
	body.set_physics_process(true)
	var anim: Node = PA.attach(body)
	_check.call(PA.attach(body) == anim, "PedAnimator.attach es idempotente")
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for v in [Vector3(1.4, 0.0, 0.0), Vector3(-1.1, 0.0, 1.1), Vector3(0.0, 0.0, -1.6)]:
		body.velocity = v
		await _tree.physics_frame  # physics_frame llega antes del tick: medimos uno entero
		var before := body.rotation.y
		await _tree.physics_frame
		var step := absf(wrapf(body.rotation.y - before, -PI, PI))
		for i in 60:
			await _tree.physics_frame
		var dot: float = (-body.global_basis.z).dot(v.normalized())
		_check.call(dot > 0.85 and step > 0.0 and step <= PA.TURN_MAX_RATE * dt + 0.001,
			"marcha %s: frente·velocidad = %.3f (> 0,85) y primer paso de giro %.3f rad"
			% [v, dot, step])
	body.velocity = Vector3(0.1, 0.0, 0.1)
	var held := body.rotation.y
	for i in 20:
		await _tree.physics_frame
	_check.call(is_equal_approx(body.rotation.y, held),
		"por debajo de %.1f m/s no gira (no pelea con _face_point)" % PA.TURN_MIN_SPEED)
	var dots := []
	for cb in _tree.get_nodes_in_group("pedestrians"):
		var hv := Vector3(cb.velocity.x, 0.0, cb.velocity.z) if cb is CharacterBody3D else Vector3.ZERO
		if hv.length() > 0.8 and cb.get_node_or_null(PA.NODE_NAME) != null and cb.is_physics_processing():
			dots.append((-cb.global_basis.z).dot(hv.normalized()))
	print("  info peatones del distrito en marcha: %d, frente·velocidad medio %.3f"
		% [dots.size(), dots.reduce(func(s, d): return s + d, 0.0) / maxf(dots.size(), 1)])
	body.queue_free()

## [149] Locomoción del jugador: rapidez amortiguada, histéresis de esprint y gancho.
func _player_loco() -> void:
	print("[149] 5D: locomoción del jugador")
	var fx: Node = load(PLF_PATH).new()
	var prev := 0.0
	var monotone := true
	for i in 60:
		var r: float = fx.filtrar(6.0, false, DT)
		monotone = monotone and r >= prev - 0.0001 and r <= 6.0001
		prev = r
	_check.call(monotone and prev > 5.5,
		"la rapidez del rig sube a %.2f m/s sin sobreoscilar (muelle crítico)" % prev)
	for i in 30:
		fx.filtrar(8.0, true, DT)
	var held := true
	var released := false
	for i in 90:
		var r: float = fx.filtrar(0.0, false, DT)
		if r > fx.UMBRAL_SALE:
			held = held and fx.esprint()
		elif not fx.esprint():
			released = true
	_check.call(held and released,
		"el esprint aguanta por encima de %.1f m/s y suelta por debajo (Sprint→Jog→Walk)" % fx.UMBRAL_SALE)
	fx.free()
	var player := _tree.get_first_node_in_group("player")
	var hook: Node = player.find_child("LocomotionFX", true, false) if player != null else null
	_check.call(player != null and hook != null and hook.has_method("filtrar"),
		"el jugador lleva LocomotionFX colgado del AnimationDriver")

## [150] ChassisDynamics: tres arquetipos distinguibles, amortiguados y sin NaN.
func _chassis() -> void:
	print("[150] 5D: dinámica analítica del chasis por arquetipo")
	var stat := {}
	for m in ARCH:
		var c = CD.new()
		c.configure(m)
		var peak := 0.0
		for i in 90:  # 1,5 s de frenada a 1 g
			c.feed(-9.8, 0.0, 0.0, 15.0, DT)
			peak = minf(peak, c.pitch())
		var hold: float = absf(c.pitch())
		var rebound := 0.0
		var finite := true
		for i in 240:  # suelta el freno: rebote y asentamiento
			c.feed(0.0, 0.0, 0.0, 15.0, DT)
			rebound = maxf(rebound, c.pitch())
			finite = finite and is_finite(c.pitch() + c.roll() + c.heave())
		var settled: bool = absf(c.pitch()) < 0.002
		c.reset()
		for i in 120:  # curva a la izquierda a 0,8 g
			c.feed(0.0, -7.8, 0.0, 20.0, DT)
		var p: Dictionary = c.params()
		stat[m] = {"peak": absf(peak), "ratio": rebound / maxf(hold, 0.0001),
			"hz": float(p["pitch_hz"]), "zeta": float(p["pitch_zeta"])}
		_check.call(c.model() == m and peak < -0.005 and finite and settled,
			"%s: la frenada hunde el morro %.2f°, rebota %.2f° y se asienta sin NaN"
			% [m, rad_to_deg(peak), rad_to_deg(rebound)])
		_check.call(c.roll() < -0.005 and c.roll() > -float(p["roll_max"]) - 0.001,
			"%s: en curva a la izquierda se inclina hacia fuera %.2f° (tope %.1f°)"
			% [m, rad_to_deg(c.roll()), rad_to_deg(float(p["roll_max"]))])
		c.free()
	_chassis_ranking(stat["ls400"], stat["corolla"], stat["aston_gt"])

func _chassis_ranking(ls: Dictionary, co: Dictionary, gt: Dictionary) -> void:
	_check.call(ls["peak"] > co["peak"] and co["peak"] > gt["peak"],
		"recorrido de cabeceo ls400 %.2f° > corolla %.2f° > aston_gt %.2f°"
		% [rad_to_deg(ls["peak"]), rad_to_deg(co["peak"]), rad_to_deg(gt["peak"])])
	_check.call(ls["hz"] < co["hz"] and co["hz"] < gt["hz"] and ls["zeta"] < co["zeta"] and co["zeta"] < gt["zeta"],
		"oscilación %.2f/%.2f/%.2f Hz y amortiguamiento %.2f/%.2f/%.2f (ls400/corolla/aston_gt)"
		% [ls["hz"], co["hz"], gt["hz"], ls["zeta"], co["zeta"], gt["zeta"]])
	_check.call(ls["ratio"] > co["ratio"] and co["ratio"] > gt["ratio"],
		"rebote relativo al soltar el freno: ls400 %.0f%% > corolla %.0f%% > aston_gt %.0f%%"
		% [ls["ratio"] * 100.0, co["ratio"] * 100.0, gt["ratio"] * 100.0])
	var rough = CD.new()
	rough.configure("ls400")
	var stable := true
	for i in 60:  # ticks irregulares de 0,25 s, choques y una entrada NaN
		rough.feed(NAN if i == 30 else (20.0 if i % 2 == 0 else -20.0), 15.0, 5.0, 30.0, 0.25)
		stable = stable and is_finite(rough.pitch() + rough.roll() + rough.heave()) and absf(rough.pitch()) < 0.3
	_check.call(stable, "el resorte exacto aguanta dt de 0,25 s, choques y NaN sin divergir")
	rough.free()
	_check.call(CD.params_for("nope") == CD.ARCHETYPES["corolla"] and CD.params_for("sedan") == CD.ARCHETYPES["corolla"],
		"un modelo desconocido o la clase sedan caen al arquetipo corolla")

## [151] SteerAssist: contravolante progresivo y sensibilidad según velocidad.
func _steer() -> void:
	print("[151] 5D: contravolante progresivo y dirección según velocidad")
	for m in ARCH:
		var p: Dictionary = VP.handling(m)
		var ct: float = SA.counter_target(0.30, 1.2, 60.0, 0.0, false, p)
		var yielded: float = SA.counter_target(0.30, 1.2, 60.0, -1.0, false, p)
		var brake: float = SA.counter_target(0.30, 1.2, 60.0, 0.0, true, p)
		var slow: float = SA.counter_target(0.30, 1.2, 10.0, 0.0, false, p)
		var grip: float = SA.counter_target(0.03, 0.0, 60.0, 0.0, false, p)
		_check.call(ct < -0.05 and ct >= -float(p["counter_max"]) - 0.0001,
			"%s: un derrape de 0,30 rad a 60 km/h pide contravolante %.3f rad (tope %.2f)"
			% [m, ct, float(p["counter_max"])])
		_check.call(absf(yielded) < absf(ct) * 0.5 and absf(brake) < absf(ct) * 0.5,
			"%s: cede al contravolante del jugador (%.3f) y al freno de mano (%.3f)" % [m, yielded, brake])
		_check.call(slow == 0.0 and grip == 0.0,
			"%s: sin intervención a 10 km/h ni con agarre (deriva 0,03 rad)" % m)
		var lo: float = SA.expo_for(20.0, p)
		var hi: float = SA.expo_for(140.0, p)
		_check.call(hi > lo and SA.expo_curve(0.5, hi) < SA.expo_curve(0.5, lo) and is_equal_approx(SA.expo_curve(1.0, hi), 1.0),
			"%s: a 140 km/h media dirección gira %.2f frente a %.2f a 20 km/h (tope intacto)"
			% [m, SA.expo_curve(0.5, hi), SA.expo_curve(0.5, lo)])
	var body := VehicleBody3D.new()
	body.freeze = true
	_parent().add_child(body)
	_made.append(body)
	body.set("vehicle_class", "corolla")
	body.linear_velocity = Vector3(4.0, 0.0, -15.0)  # avanza a 56 km/h derrapando de lado
	var assist = SA.new()
	var shaped := 0.0
	for i in 90:
		shaped = assist.shape(body, 0.5, DT)
	_check.call(assist.counter_angle < -0.02 and shaped > 0.2 and shaped < 0.5,
		"shape() en un coche real: contravolante %.3f rad y media dirección suavizada a %.2f"
		% [assist.counter_angle, shaped])
	body.queue_free()

## [152] Ganchos: tráfico de catálogo con ChassisDynamics y SteerAssist.
func _car_hooks() -> void:
	print("[152] 5D: chasis y dirección enganchados al tráfico")
	var factory = load(FACTORY_PATH)
	var car = factory.create("ls400", 0.6) if factory != null else null
	_check.call(car is VehicleBody3D, "la fábrica crea un ls400 con acabado de barrio 0,6")
	if car == null:
		return
	_parent().add_child(car)
	_made.append(car)
	for i in 2:  # ChassisDynamics recoge las mallas en diferido
		await _tree.process_frame
	var chassis = car.get_node_or_null("ChassisDynamics")
	var nodes: Array = chassis.get("_nodes") if chassis != null else []
	_check.call(chassis != null and chassis.model() == "ls400" and nodes.size() >= 3,
		"el coche monta ChassisDynamics ls400 sobre %d nodos visuales" % nodes.size())
	_check.call(CD.attach(car) == chassis, "ChassisDynamics.attach es idempotente")
	var collider_ok := true
	for node in nodes:
		collider_ok = collider_ok and not (node is CollisionShape3D or node is VehicleWheel3D)
	_check.call(collider_ok, "la suspensión visual no mueve colisionadores ni ruedas")
	_check.call(car.get("_assist") != null, "el tráfico conduce con SteerAssist")
	_car_paint(car)
	car.queue_free()

func _car_paint(car: Node3D) -> void:
	var shell := car.get_node_or_null("Chassis") as MeshInstance3D
	var paint: Material = shell.get_active_material(0) if shell != null and shell.mesh != null else null
	_check.call(paint is ShaderMaterial and (paint as ShaderMaterial).shader == AS.shader(),
		"la carrocería usa la pintura automotriz compartida")
	var surfaces := 0
	var painted := 0
	var passes := 0
	for mi in car.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in (mesh.get_surface_count() if mesh != null else 0):
			surfaces += 1
			var mat := (mi as MeshInstance3D).get_active_material(s)
			painted += 1 if mat is ShaderMaterial and (mat as ShaderMaterial).shader == AS.shader() else 0
			passes += 1 if mat != null and mat.next_pass != null else 0
	print("  info superficies del ls400 (≈ draw calls): %d, %d con pintura automotriz" % [surfaces, painted])
	_check.call(painted >= 1 and passes == 0,
		"la pintura sustituye 1:1 el material de %d paneles y ninguna superficie lleva next_pass" % painted)

## [153] AutomotiveShader: compila, comparte material y no añade pases.
func _shader() -> void:
	print("[153] 5D: pintura PBR automotriz y asfalto mojado")
	var names: Array = AS.shader().get_shader_uniform_list().map(func(u): return String(u["name"]))
	var wanted := ["u_base_color", "u_clearcoat", "u_flake_strength", "wear", "wetness", "night"]
	_check.call(wanted.all(func(n): return names.has(n)),
		"el shader automotriz compila con %d uniforms (laca, escama, desgaste, lluvia, noche)" % names.size())
	var code: String = AS.shader().code
	_check.call(not code.contains("ALPHA") and not code.contains("hint_screen_texture") and not code.contains("hint_depth_texture"),
		"opaco y sin leer pantalla ni profundidad: sin pases extra ni SSR")
	var base := {"color": Color(0.55, 0.1, 0.12), "finish": 1.0}
	var a: ShaderMaterial = AS.paint(base, "aston_gt")
	var b: ShaderMaterial = AS.paint(base.duplicate(), "aston_gt")
	var c: ShaderMaterial = AS.paint(base, "corolla")
	var worn: ShaderMaterial = AS.paint({"color": base["color"], "finish": 0.4}, "aston_gt")
	_check.call(a == b and a.next_pass == null and a.shader == c.shader,
		"coches iguales comparten material, sin next_pass y un único Shader (%d pinturas en caché)" % AS.cache_size())
	_check.call(float(a.get_shader_parameter("u_flake_strength")) > float(c.get_shader_parameter("u_flake_strength")),
		"el aston_gt lleva más escama metálica que el corolla")
	_check.call(float(worn.get_shader_parameter("wear")) > 0.8 and float(a.get_shader_parameter("wear")) == 0.0
		and float(worn.get_shader_parameter("u_roughness")) > float(a.get_shader_parameter("u_roughness"))
		and float(worn.get_shader_parameter("u_clearcoat")) < float(a.get_shader_parameter("u_clearcoat")),
		"el desgaste del barrio (finish 0,4) sube la rugosidad y apaga la laca")
	var prev := Vector2(AS.wetness(), AS.night())
	AS.set_environment(1.0, 1.0)
	_check.call(float(a.get_shader_parameter("wetness")) == 1.0 and float(worn.get_shader_parameter("night")) == 1.0,
		"lluvia y noche llegan a todas las pinturas de la caché")
	AS.set_environment(prev.x, prev.y)
	_asphalt()

func _asphalt() -> void:
	var asphalt := PbrMaterials.asphalt()
	var keep := Vector2(PbrMaterials._wet_amount, PbrMaterials._night_amount)
	var spec := []
	for state in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0)]:
		PbrMaterials.set_wet(state.x, state.y)
		spec.append(asphalt.metallic_specular)
	PbrMaterials.set_wet(keep.x, keep.y)
	_check.call(spec[1] > spec[0] + 0.2 and spec[2] > spec[1] and is_equal_approx(spec[3], spec[0]),
		"asfalto: especular %.2f seco, %.2f con lluvia, %.2f lluvia de noche y vuelve a %.2f"
		% [spec[0], spec[1], spec[2], spec[3]])
	if _tree.root.find_child("WetLook", true, false) != null and _tree.root.has_node("DayNight"):
		var nf := float(_tree.root.get_node("DayNight").get("night_factor"))
		_check.call(absf(AS.night() - nf) <= 1.0 / 32.0 and asphalt.next_pass == null,
			"WetLook lleva la noche (%.2f, DayNight %.2f) a la pintura sin pases extra" % [AS.night(), nf])
