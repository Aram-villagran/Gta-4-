extends SceneTree
## T5 (Issue #31): con una patrulla acercándose al cruce con la sirena,
## el coordinador activa la preempción en el registro y el semáforo debe
## leer esa fase: primero todo rojo y después verde para el eje de la patrulla.
## Uso: godot --headless --path liberty_godot --script res://tools/traffic_preemption_checks.gd

const TRAFFIC_LIGHT_SCRIPT := preload("res://scripts/world/traffic_light.gd")

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	_run()


func _run() -> void:
	var light = TRAFFIC_LIGHT_SCRIPT.new()
	light.position = Vector3.ZERO
	root.add_child(light)
	await physics_frame
	await physics_frame
	var ns_red_before: bool = bool(light.is_red_for(Vector3.FORWARD))
	var ew_red_before: bool = bool(light.is_red_for(Vector3.RIGHT))
	_check(ns_red_before != ew_red_before, "sin preempción manda el ciclo propio (un solo eje en rojo)")
	_check(not bool(light.is_broken()), "semáforo sano al montar la prueba")
	var registry: IntersectionApproachRegistry = IntersectionApproachRegistry.new(0.25)
	var coordinator: EmergencyPreemptionCoordinator = EmergencyPreemptionCoordinator.new()
	light.bind_preemption_registry(registry)
	_check(not registry.is_preemption_active(), "sin patrulla no hay preempción activa")
	# Patrulla a 30 m por el este, avanzando hacia el cruce (eje EW).
	var patrol_pos := Vector3(30.0, 0.0, 0.0)
	var patrol_fwd := Vector3(-1.0, 0.0, 0.0)
	coordinator.update_intersection(registry, Vector3.ZERO, [patrol_pos], [patrol_fwd], 0.016)
	_check(registry.is_preemption_active(), "la patrulla activa la preempción")
	_check(bool(light.is_red_for(Vector3.FORWARD)) and bool(light.is_red_for(Vector3.RIGHT)), "all-red: ambos ejes en rojo durante el despeje")
	_check(str(light.light_phase()) == "red", "la lente muestra rojo en el despeje")
	# El despeje pasa y el registro da verde al eje de la patrulla (EW).
	coordinator.update_intersection(registry, Vector3.ZERO, [patrol_pos], [patrol_fwd], 0.30)
	_check(registry.is_axis_green(IntersectionApproachRegistry.Axis.EAST_WEST), "el registro da verde EW a la patrulla")
	_check(not bool(light.is_red_for(Vector3.RIGHT)), "is_red_for(EW) pasa a verde con la patrulla")
	_check(bool(light.is_red_for(Vector3.FORWARD)), "is_red_for(NS) pasa a rojo con la patrulla")
	_check(str(light.light_phase()) == "red", "este semáforo (eje NS) sigue en rojo")
	# La patrulla se aleja: la preempción cesa y el semáforo vuelve a su ciclo.
	coordinator.update_intersection(registry, Vector3.ZERO, [Vector3(500.0, 0.0, 0.0)], [patrol_fwd], 0.016)
	_check(not registry.is_preemption_active(), "al alejarse la patrulla cesa la preempción")
	_check(bool(light.is_red_for(Vector3.FORWARD)) == ns_red_before, "is_red_for(NS) vuelve a su ciclo")
	_check(bool(light.is_red_for(Vector3.RIGHT)) == ew_red_before, "is_red_for(EW) vuelve a su ciclo")
	print("TRAFFIC_PREEMPTION_CHECKS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
