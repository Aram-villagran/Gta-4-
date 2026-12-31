extends Node
## Verificación determinista de los arcos de contactos (Hito 5). Aquí, tablas
## y reglas puras de contact_arc_solver.gd (los sitios, en corridor_world_checks.gd); el módulo montado en el juego
## lo prueban las partes de LIVE. Va al final de slice2_smoke.gd.

const Solver := preload("res://scripts/world/contact_arc_solver.gd")
# Rutas y no preload: compilarlas antes de los autoloads rompe el arranque.
const LIVE: Array[String] = ["res://tools/h5_contact_arcs_live.gd",
	"res://tools/h5_contact_favors_live.gd", "res://tools/h5_contact_lent_live.gd"]

var _tree: SceneTree = null
var _district: Node = null
var _check: Callable = Callable()
var _live = null
var _part := -1


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_district = district
	_check = check_cb


func finished() -> bool:
	return _part == LIVE.size()


func advance(_delta: float) -> void:
	if finished():
		return
	if _part < 0:
		_check_tables()
		_check_rules()
		_check_ladder()
		var mounted := _district.has_node(^"Slice7World/ContactMissions")
		_check.call(mounted, "arcos: el módulo ContactMissions está montado en el distrito")
		if not mounted:
			_part = LIVE.size()
			return
	if _live == null or _live.done:
		_part += 1
		_live = null if finished() else load(LIVE[_part]).new(_tree, _district, _check)
		return
	_live.advance()


func _check_tables() -> void:
	var titles := {}
	var paid := true
	for id: StringName in Solver.CONTACTS:
		var before := 0
		for mission: Dictionary in Solver.MISSIONS[id]:
			titles[mission["title"]] = str(mission["steps"])
			paid = paid and mission["pay"] > before and mission["pay"] >= 250 and mission["pay"] <= 450
			before = mission["pay"]
	_check.call(titles.size() == 12 and Solver.CONTACTS.size() == 4,
		"arcos: 4 contactos con 3 misiones cada uno, ninguna repetida")
	_check.call(paid, "arcos: los pagos suben en cada arco dentro de la escala del 24/7 (250-450 $)")


func _check_rules() -> void:
	var sense := Solver.Sense.new()
	var foot := {"kind": Solver.Step.REACH, "mode": Solver.Mode.FOOT}
	var spots: Array[Vector3] = [Vector3.ZERO, Vector3(50.0, 0.0, 0.0)]
	sense.position = spots[1] + Vector3(2.0, 0.9, 0.0)
	sense.on_foot = true
	var ordered := Solver.reached({}, foot, sense, spots)
	foot["any"] = true
	var free := Solver.reached({}, foot, sense, spots)
	sense.on_foot = false
	sense.driving = true
	_check.call(ordered == -1 and free == 1 and Solver.reached({}, foot, sense, spots) == -1,
		"arcos: el orden de las paradas se respeta salvo en reparto libre, y a pie es a pie")
	var speed: Dictionary = Solver.MISSIONS[&"mecanico"][2]["steps"][0]
	sense.speed_kmh = 90.0
	var kept := Solver.hold(speed, sense, 3.9, 0.1)
	sense.speed_kmh = 60.0
	_check.call(Solver.is_done(speed, sense, kept, 0) and Solver.hold(speed, sense, 3.9, 0.1) == 0.0,
		"arcos: la velocidad se sostiene seguida y se pierde al levantar el pie")
	var heat: Dictionary = Solver.MISSIONS[&"corredor"][2]["steps"][0]
	sense.stars = 1
	var paused := Solver.hold(heat, sense, 20.0, 0.1)
	sense.stars = 2
	_check.call(paused == 20.0 and Solver.hold(heat, sense, 20.0, 0.1) > 20.0,
		"arcos: aguantar Código 2 suma tiempo y no se borra si baja un momento")


func _check_ladder() -> void:
	var rep := 0
	var seen: Array[String] = []
	while not Solver.is_closed(rep):
		seen.append(Solver.open_mission(&"muelle", rep)["title"])
		rep = Solver.reputation_after(rep)
	_check.call(seen.size() == 3 and rep == 100 and Solver.open_mission(&"muelle", rep).is_empty(),
		"arcos: la reputación abre las misiones de una en una y cierra el arco en 100")
	var saved := Solver.sanitize({"mecanico": 60.0, "muelle": 73, "corredor": "roto", "otro": 100})
	_check.call(saved == {&"mecanico": 60, &"comerciante": 0, &"muelle": 60, &"corredor": 0},
		"arcos: un guardado alterado baja cada reputación a un peldaño válido %s" % [saved])
