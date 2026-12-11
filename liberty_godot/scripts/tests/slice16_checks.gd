extends Node
## Rebanada 16 (Subfase 5E): balística exterior, impulso de ragdoll activo y
## búsqueda continua. Física pura con tolerancias analíticas, un rayo real de
## oclusión acústica y auditoría estática de tamaño y asignaciones.

const WB := preload("res://scripts/combat/weapon_ballistics.gd")
const RI := preload("res://scripts/physics/ragdoll_impulse.gd")
const WS := preload("res://scripts/ai/wanted_system.gd")
const AO := preload("res://scripts/ai/acoustic_occlusion.gd")
const SOLVERS: Array[String] = [
	"res://scripts/combat/weapon_ballistics.gd",
	"res://scripts/physics/ragdoll_impulse.gd",
	"res://scripts/ai/wanted_system.gd",
]
const HOOKED: Array[String] = [
	"res://scripts/ai/acoustic_occlusion.gd", "res://scripts/pedestrian/vehicle_impact.gd",
	"res://scripts/game/chase_camera.gd", "res://scripts/combat/weapon_prop.gd",
	"res://scripts/police/wanted_manager.gd", "res://scripts/police/police_patrol.gd",
	"res://scripts/police/patrol_tactics_solver.gd", "res://scripts/pedestrian/witness_system.gd",
	"res://scripts/pedestrian/pedestrian_ai.gd", "res://scripts/world/triangle_easter_egg.gd",
]
## Tokens que asignan memoria: arrays/diccionarios literales, lambdas y cadenas.
const ALLOC_TOKENS: Array[String] = ["[]", "{}", "Array(", "Dictionary(", ".map(",
	".filter(", ".any(", ".all(", "Callable(", "func(", "% [", "str(", "\""]
const DT := 1.0 / 120.0

var _tree: SceneTree = null
var _check: Callable = Callable()
var _started := false
var _done := false


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _started or _check.is_null():
		return
	_started = true
	_run()


func _run() -> void:
	_ballistics()
	_recoil()
	_ragdoll()
	_balance()
	_wanted()
	await _acoustics()
	_audit()
	_done = true


func _ballistics() -> void:
	var pool := WB.new()
	var i := pool.spawn(Vector3.ZERO, Vector3(360.0, 0.0, 0.0))
	var t := 0.0
	while t < 0.5 - 0.0001:
		pool.step(DT)
		t += DT
	var drop := -pool.pos[i].y
	var ideal := 0.5 * 9.81 * t * t
	_check.call(absf(drop - ideal) < 0.08 * ideal,
		"caída balística a 0,5 s: %.3f m (vacío %.3f m)" % [drop, ideal])
	var vx := pool.vel[i].x
	_check.call(vx < 360.0 and vx > 250.0 and pool.pos[i].x < 180.0,
		"el arrastre Cd(Ma) frena la bala: %.1f m/s y %.1f m en 0,5 s" % [vx, pool.pos[i].x])
	_check.call(WB.drag_coefficient(1.0) > WB.drag_coefficient(0.5),
		"Cd transónico (%.2f) supera al subsónico (%.2f)" % [WB.drag_coefficient(1.0), WB.drag_coefficient(0.5)])
	var graze := Vector3(300.0, -30.0, 0.0)
	var j := pool.spawn(Vector3(0.0, 0.1, 0.0), graze)
	var bounced := pool.resolve_hit(j, Vector3.ZERO, Vector3.UP, true)
	var out := pool.vel[j]
	_check.call(bounced and out.y > 0.0 and absf(out.length() - graze.length() * (1.0 - WB.KAPPA_E)) < 0.01,
		"rebote rasante a %.0f°: sale a %.1f m/s (1-κe)" % [rad_to_deg(WB.incidence_angle(graze, Vector3.UP)), out.length()])
	var before := pool.count
	var k := pool.spawn(Vector3.ZERO, Vector3(100.0, -300.0, 0.0))
	var stuck := pool.resolve_hit(k, Vector3.ZERO, Vector3.UP, true)
	_check.call(not stuck and pool.count == before and pool.active[k] == 0,
		"impacto casi normal (%.0f°) no rebota y libera la ranura" % rad_to_deg(WB.incidence_angle(Vector3(100.0, -300.0, 0.0), Vector3.UP)))
	_check.call(not pool.resolve_hit(pool.spawn(Vector3.ZERO, graze), Vector3.ZERO, Vector3.UP, false),
		"la misma incidencia rasante sobre hormigón no rebota")
	for n in WB.MAX_PROJECTILES + 8:
		pool.spawn(Vector3.ZERO, Vector3.FORWARD * 300.0)
	_check.call(pool.count == WB.MAX_PROJECTILES and pool.pos.size() == WB.MAX_PROJECTILES,
		"pool fijo: %d balas vivas con %d ranuras" % [pool.count, WB.MAX_PROJECTILES])


## Pico, sobreimpulso y retorno del oscilador asimétrico frente al simétrico.
func _recoil() -> void:
	var osc := WB.RecoilOscillator.new()
	osc.kick(1.0, 0.25)
	var peak := 0.0
	var t_peak := 0.0
	var undershoot := 0.0
	var t_settle := -1.0
	var t := 0.0
	while t < 1.0:
		osc.step(1.0 / 240.0)
		t += 1.0 / 240.0
		if osc.pitch > peak:
			peak = osc.pitch
			t_peak = t
		undershoot = minf(undershoot, osc.pitch)
		if t_settle < 0.0 and t > t_peak and peak > 0.0 and absf(osc.pitch) < 0.05 * peak:
			t_settle = t
	var free_overshoot := exp(-PI * WB.RecoilOscillator.ZETA_KICK / sqrt(1.0 - pow(WB.RecoilOscillator.ZETA_KICK, 2.0)))
	_check.call(WB.RecoilOscillator.ZETA_KICK < WB.RecoilOscillator.ZETA_REC
		and WB.RecoilOscillator.zeta_for(1.0, 1.0) == WB.RecoilOscillator.ZETA_KICK
		and WB.RecoilOscillator.zeta_for(1.0, -1.0) == WB.RecoilOscillator.ZETA_REC,
		"retroceso asimétrico: ζ_kick %.2f al subir, ζ_rec %.2f al volver" % [WB.RecoilOscillator.ZETA_KICK, WB.RecoilOscillator.ZETA_REC])
	_check.call(t_peak < 0.09 and t_settle > t_peak and t_settle - t_peak > t_peak,
		"sube rápido (pico %.3f rad a %.0f ms) y vuelve amortiguado (%.0f ms)" % [peak, t_peak * 1000.0, (t_settle - t_peak) * 1000.0])
	_check.call(-undershoot < 0.05 * peak and free_overshoot > 0.3,
		"sin rebote bajo cero (%.4f rad; con ζ_kick sería %.0f %%)" % [undershoot, free_overshoot * 100.0])
	_check.call(osc.pitch == 0.0 and osc.yaw == 0.0,
		"el oscilador vuelve exacto a reposo (pitch %.5f, yaw %.5f)" % [osc.pitch, osc.yaw])


func _ragdoll() -> void:
	var m_p := 0.008
	var v_p := Vector3(0.0, 0.0, -380.0)
	var dv := RI.linear_dv(0.85, m_p, v_p, 4.5)
	_check.call((dv * 4.5 - v_p * (0.85 * m_p)).length() < 1.0e-4,
		"conservación del momento: m_bone·Δv = η·m_p·v_p (%.3f kg·m/s)" % (dv.length() * 4.5))
	var huge := RI.linear_dv(1.0, 1400.0, Vector3(30.0, 0.0, 0.0), 1.0)
	_check.call(huge.length() <= RI.MAX_DV + 0.001, "Δv con tope: %.1f m/s" % huge.length())
	var inv := RI.sphere_inv_inertia(4.5, 0.25)
	var r := Vector3(0.0, 0.2, 0.0)
	var dw := RI.angular_dw(0.85, m_p, v_p, r, Vector3.ZERO, inv)
	var manual := inv * r.cross(v_p * (0.85 * m_p))
	_check.call((dw - manual).length() < 1.0e-4 and RI.angular_dw(1.0, m_p, v_p, r, r, inv) == Vector3.ZERO,
		"Δω = I⁻¹((r−x_cm)×J): %.2f rad/s; impacto en el centro de masas sin giro" % dw.length())
	_check.call(RI.angular_dw(1.0, 1400.0, Vector3(30.0, 0.0, 0.0), r, Vector3.ZERO, inv).length() <= RI.MAX_DW + 0.001,
		"Δω con tope (%.0f rad/s)" % RI.MAX_DW)
	var hit := RI.vehicle_launch(Vector3(0.0, 0.0, -12.0))
	_check.call(hit.z < -8.0 and hit.y >= RI.MIN_LIFT and absf(hit.x) < 0.001,
		"atropello frontal a 43 km/h: sale a (%.1f, %.1f, %.1f) m/s" % [hit.x, hit.y, hit.z])
	var side := RI.vehicle_launch(Vector3(4.0, 0.0, -12.0), Vector3(0.0, 0.0, -1.0))
	_check.call(absf(side.x - 4.0 * RI.SLIDE_GAIN) < 0.001, "componente tangencial: resbala por el capó (%.2f m/s)" % side.x)
	var van := RI.vehicle_launch(Vector3(0.0, 0.0, -12.0), Vector3.ZERO, 1.1)
	_check.call(van.y == 0.0 and absf(van.z) > absf(hit.z),
		"paragolpes alto (furgón): empuje horizontal %.1f m/s sin subir" % absf(van.z))
	_check.call(RI.vehicle_launch(Vector3(0.0, 0.0, 12.0), Vector3(0.0, 0.0, -1.0)) == Vector3.ZERO,
		"un coche que se aleja no lanza al peatón")


## Equilibrio PD en so(3): un empujón pequeño se recupera; uno grande cede.
func _balance() -> void:
	var tilted := Quaternion(Vector3.RIGHT, 0.25)
	var torque := RI.balance_torque(Quaternion.IDENTITY, tilted, Vector3.ZERO)
	_check.call(torque.x < 0.0 and absf(torque.x + 0.25 * RI.KP) < 1.0,
		"par PD = Kp·log(q_t⊗q⁻¹): %.0f N·m hacia la vertical" % torque.x)
	var q := tilted
	var w := Vector3.ZERO
	for n in 240:
		w = RI.balance_omega(q, w, Quaternion.IDENTITY, 12.0, DT)
		q = RI.integrate_rotation(q, w, DT)
	_check.call(RI.tilt_of(q) < 0.03 and RI.balance_state(RI.tilt_of(q), w.length()) == RI.BALANCE_STAND,
		"recupera el equilibrio en 2 s (inclinación %.3f rad)" % RI.tilt_of(q))
	_check.call(RI.balance_state(1.2, 0.0) == RI.BALANCE_PASSIVE and RI.balance_state(0.5, 3.0) == RI.BALANCE_ACTIVE,
		"inclinación ≥ %.1f rad pasa a ragdoll pasivo" % RI.PASSIVE_TILT)


func _wanted() -> void:
	var heat := WS.new()
	heat.add_threat(20.0)
	var one := heat.alert_level()
	heat.add_threat(40.0)
	var three := heat.alert_level()
	heat.add_threat(500.0)
	_check.call(one == 1 and three == 3 and heat.heat == WS.H_MAX and heat.alert_level() == 5,
		"escalada continua: 1 → 3 → 5 estrellas de calor (H = %.1f)" % heat.heat)
	var t := 0.0
	while t < WS.TAU_GRACE - 0.1:
		heat.step(0.1, false)
		t += 0.1
	_check.call(heat.heat == WS.H_MAX, "sin decaimiento durante la gracia (%.1f s)" % t)
	for n in 350:
		heat.step(0.1, false)
	var expect := WS.H_MAX * exp(-WS.LAMBDA * 35.0)
	_check.call(absf(heat.heat - expect) < 0.08, "decae −λH tras la gracia: %.2f (esperado %.2f)" % [heat.heat, expect])
	var held := heat.heat
	heat.step(5.0, true)
	heat.step(5.0, false)
	_check.call(heat.heat == held and heat.unseen == 5.0, "con LOS policial el calor se congela y la gracia se reinicia")
	_check.call(absf(WS.visual_detection(WS.R0, 0.0, 0.0) - 1.0) < 0.001
		and absf(WS.visual_detection(WS.R0 * 2.0, 0.0, 0.0) - 0.25) < 0.001
		and WS.visual_detection(10.0, WS.PHI_MAX, 0.0) == 0.0
		and WS.visual_detection(WS.R0, 0.6, 8.0) > WS.visual_detection(WS.R0, 0.6, 0.0),
		"detección visual O(1): 1/d², lóbulo cos^γ y velocidad del objetivo")
	_check.call(WS.allows_night_access(0.8, 0, true) and not WS.allows_night_access(0.8, 1, true)
		and not WS.allows_night_access(0.3, 0, true) and not WS.allows_night_access(0.8, 0, false),
		"The Triangle: solo de noche, sin estrellas y desarmado")
	var wm := _tree.root.get_node_or_null("WantedManager")
	_check.call(wm != null and wm.get("heat_model") != null, "WantedManager posee el modelo de calor continuo")


func _acoustics() -> void:
	var l0 := WS.source_level_for_radius(70.0)
	_check.call(absf((WS.acoustic_level(l0, 10.0) - WS.acoustic_level(l0, 20.0)) - 6.0206) < 0.001,
		"nivel acústico: −6,02 dB al doblar la distancia")
	_check.call(WS.hears(l0, 69.0) and not WS.hears(l0, 71.0)
		and WS.hears(l0, 24.0, WS.WALL_DB) and not WS.hears(l0, 26.0, WS.WALL_DB),
		"un muro (−%.0f dB) reduce el radio de escucha de 70 m a %.1f m" % [WS.WALL_DB, WS.audible_radius(l0, WS.WALL_DB)])
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 6.0, 6.0)
	shape.shape = box
	wall.add_child(shape)
	_tree.root.add_child(wall)
	wall.global_position = Vector3(0.0, 800.0, 0.0)
	for n in 2:
		await _tree.physics_frame
	var space := wall.get_world_3d().direct_space_state
	var occ := AO.occlusion_db(space, Vector3(-10.0, 800.0, 0.0), Vector3(10.0, 800.0, 0.0))
	var open := AO.occlusion_db(space, Vector3(-10.0, 810.0, 0.0), Vector3(10.0, 810.0, 0.0))
	_check.call(occ == WS.WALL_DB and open == 0.0, "rayo de oclusión real: muro %.0f dB, campo abierto %.0f dB" % [occ, open])
	wall.queue_free()


## Tamaño y asignaciones: los solvers 5E < 220 líneas sin tokens que asignen
## memoria, todos los ganchos ≤ 300, y cero objetos nuevos en 600 ticks.
func _audit() -> void:
	for path in SOLVERS:
		var lines := _code_lines(path)
		var bad := ""
		for line in lines:
			for token in ALLOC_TOKENS:
				if line.contains(token):
					bad = line.strip_edges()
		_check.call(_line_count(path) < 220 and bad.is_empty(),
			"%s: %d líneas, 0 asignaciones en caliente %s" % [path.get_file(), _line_count(path), bad])
	for path in HOOKED:
		_check.call(_line_count(path) <= 300, "%s ≤ 300 líneas (%d)" % [path.get_file(), _line_count(path)])
	var pool := WB.new()
	var osc := WB.RecoilOscillator.new()
	var heat := WS.new()
	pool.spawn(Vector3.ZERO, Vector3(300.0, 5.0, 0.0))
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for n in 600:
		pool.step(DT)
		osc.kick(0.01, 0.0)
		osc.step(DT)
		heat.add_incident(0.001)
		heat.step(DT, false)
	_check.call(Performance.get_monitor(Performance.OBJECT_COUNT) == objects,
		"600 ticks de balística, retroceso y calor sin objetos nuevos")


func _line_count(path: String) -> int:
	var text := FileAccess.get_file_as_string(path)
	return text.count("\n") + (0 if text.ends_with("\n") else 1)


## Solo cuerpos de función (líneas indentadas) y sin comentarios: los miembros
## se reservan una vez en _init() y no cuentan como asignación en caliente.
func _code_lines(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var code := line.split("#")[0]
		if code.begins_with("\t") and not code.strip_edges().is_empty():
			out.append(code)
	return out
