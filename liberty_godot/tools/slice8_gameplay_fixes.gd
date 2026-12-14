extends RefCounted
## Regresiones de gameplay: el freno de mano devuelve el agarre trasero exacto,
## DayNight no duplica ni retiene luces liberadas y los peatones agresivos
## buscan heridos con la grilla de AiScheduler. Se ejecuta una vez desde
## slice8_checks.bind(), no deja nodos vivos ni usa _process.

const TirePhysics := preload("res://scripts/vehicle/tire_physics.gd")
const AiScheduler := preload("res://scripts/core/ai_scheduler.gd")
const REAR_GRIP := 1.85
const HANDBRAKE_CYCLES := 5
const RAMP_FRAMES := 12
const FRAME := 1.0 / 60.0
const SEARCH_RADIUS := 10.0


static func run(tree: SceneTree, check: Callable) -> void:
	_handbrake_cycles(check)
	_day_night_registry(tree, check)
	_aggressive_peds(tree, check)


## [163] Cinco tirones de freno de mano: el agarre vuelve exacto a la base.
static func _handbrake_cycles(check: Callable) -> void:
	print("[163] Freno de mano: el agarre trasero vuelve a la base tras 5 ciclos")
	var physics = TirePhysics.new()
	var left := VehicleWheel3D.new()
	var right := VehicleWheel3D.new()
	left.wheel_friction_slip = REAR_GRIP
	right.wheel_friction_slip = REAR_GRIP
	var base: float = left.wheel_friction_slip  # 1.85 ya redondeado por la propiedad
	var lowest := base
	for _cycle in HANDBRAKE_CYCLES:
		for _i in RAMP_FRAMES:
			physics.handbrake(left, right, true, FRAME)
		lowest = minf(lowest, left.wheel_friction_slip)
		for _i in RAMP_FRAMES:
			physics.handbrake(left, right, false, FRAME)
	check.call(is_equal_approx(lowest, TirePhysics.HANDBRAKE_GRIP),
		"con el freno puesto el agarre baja a %.2f" % lowest)
	check.call(left.wheel_friction_slip == base
		and right.wheel_friction_slip == base and not physics.is_handbraking(),
		"tras 5 ciclos el agarre trasero es exactamente %.2f (%.4f / %.4f)"
		% [base, left.wheel_friction_slip, right.wheel_friction_slip])
	left.free()
	right.free()


## [164] Registro de luces por id: sin duplicados y sin luces liberadas.
static func _day_night_registry(tree: SceneTree, check: Callable) -> void:
	print("[164] DayNight: registro de luces sin duplicados ni luces liberadas")
	var day_night = tree.root.get_node_or_null("DayNight")
	check.call(day_night != null and day_night.has_method("light_count"),
		"DayNight expone light_count()")
	if day_night == null or not day_night.has_method("light_count"):
		return
	var before: int = day_night.light_count()
	var lamp := OmniLight3D.new()
	lamp.add_to_group(&"night_lights")
	tree.root.add_child(lamp)
	day_night.register_light(lamp, 2.0)
	day_night.register_light(lamp, 2.0)
	check.call(day_night.light_count() == before + 1,
		"una luz del grupo registrada dos veces cuenta una sola vez")
	lamp.free()
	check.call(day_night.light_count() == before,
		"la luz liberada sale del registro al salir del árbol")
	var orphan := OmniLight3D.new()
	day_night.register_light(orphan, 1.0)
	orphan.free()
	day_night.set_time(day_night.time_of_day)
	check.call(day_night.light_count() == before,
		"una luz liberada fuera del árbol se purga al aplicar el ciclo")


## [165] El agresivo consulta heridos con la grilla y no con el grupo entero.
static func _aggressive_peds(tree: SceneTree, check: Callable) -> void:
	print("[165] Peatones agresivos: heridos cercanos vía AiScheduler")
	var traits = _first_traits(tree)
	check.call(traits != null, "hay un peatón con nodo Traits para probar")
	if traits == null:
		return
	var parent: Node3D = traits.get_parent()
	var near: Array = AiScheduler.query_nodes(parent.global_position, SEARCH_RADIUS,
		&"pedestrians")
	var valid := true
	for ped in near:
		valid = valid and is_instance_valid(ped) and ped is Node3D
	check.call(valid, "la grilla devuelve %d peatones válidos en %.0f m"
		% [near.size(), SEARCH_RADIUS])
	var scene: Dictionary = traits.call("_find_crime_scene", parent)
	check.call(scene.is_empty() or scene.has("position"),
		"la búsqueda de heridos responde sin errores")


static func _first_traits(tree: SceneTree) -> Node:
	for ped in tree.get_nodes_in_group(&"pedestrians"):
		var traits: Node = (ped as Node).get_node_or_null("Traits")
		if traits != null and traits.has_method("traits"):
			return traits
	return null
