extends Node
## Verificación determinista del daño por colisión vehicular y de los umbrales
## de los barriles explosivos. Se ejecuta desde tools/slice2_smoke.gd a través
## de tools/slice_registry.gd, sin esperas ni física real. Sin identificadores
## de autoload: el árbol y load() resuelven todo aquí.

const CrashDamage := preload("res://scripts/vehicle/crash_damage.gd")
const SEDAN_PATH := "res://scenes/vehicle/sedan.tscn"
const PROP_SCRIPT := "res://scripts/world/explosive_prop.gd"
const FAR := Vector3(900.0, 1.0, 900.0)

var _tree: SceneTree = null
var _check: Callable = Callable()
var _done := false


func bind(tree: SceneTree, _district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_done = false


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	if _check.is_null() or _tree == null:
		return
	_check_curve()
	_check_cooldown()
	_check_sedan_health()
	_check_explosive_touch()


## Curva de daño: el roce no cuenta, el choque moderado resta poco y el fuerte
## destruye o deja el coche crítico.
func _check_curve() -> void:
	_check.call(CrashDamage.damage_for(4.0) == 0.0,
		"roce de 4 m/s: sin daño (umbral 5 m/s)")
	var moderate: float = CrashDamage.damage_for(12.0)
	_check.call(moderate > 20.0 and moderate < 100.0,
		"choque de 12 m/s: daño moderado (%.0f)" % moderate)
	var strong: float = CrashDamage.damage_for(35.0)
	_check.call(strong >= 100.0,
		"choque de 35 m/s: destruye o deja crítico (%.0f)" % strong)


## Cooldown: un roce de varios ticks no acumula daño infinito.
func _check_cooldown() -> void:
	var tracker := CrashDamage.new()
	tracker.step(Vector3.ZERO, 0.016)
	var first: float = tracker.step(Vector3(35.0, 0.0, 0.0), 0.016)
	var second: float = tracker.step(Vector3(0.0, 0.0, 0.0), 0.016)
	var later: float = tracker.step(Vector3(35.0, 0.0, 0.0), 0.30)
	_check.call(first > 0.0 and second == 0.0 and later > 0.0,
		"cooldown de 0,25 s: el tick siguiente no vuelve a restar salud")


## Sedán real: el roce deja VehicleHealth intacto y el choque fuerte resta
## salud a través de VehicleHealth.take_damage().
func _check_sedan_health() -> void:
	var packed := load(SEDAN_PATH) as PackedScene
	if packed == null:
		_check.call(false, "sedan.tscn carga para probar el daño real")
		_check.call(false, "el sedán real recibe daño por colisión")
		return
	var car := packed.instantiate() as VehicleBody3D
	_tree.root.add_child(car)
	car.global_position = FAR
	var health := car.get_node_or_null(^"VehicleHealth")
	var extras := car.get_node_or_null(^"VehicleExtras")
	if health == null or extras == null:
		_check.call(false, "el sedán real expone VehicleHealth y VehicleExtras")
		_check.call(false, "el sedán real recibe daño por colisión")
		car.free()
		return
	extras.call("sample_crash", Vector3.ZERO, 0.016)
	var before: float = float(health.get("health"))
	extras.call("sample_crash", Vector3(3.5, 0.0, 0.0), 0.016)
	_check.call(is_equal_approx(float(health.get("health")), before),
		"roce de 3,5 m/s: VehicleHealth intacto (%.0f)" % before)
	extras.call("sample_crash", Vector3.ZERO, 0.016)
	extras.call("sample_crash", Vector3(35.0, 0.0, 0.0), 0.016)
	var after: float = float(health.get("health"))
	_check.call(after <= before - 50.0,
		"choque de 35 m/s: salud %.0f → %.0f" % [before, after])
	car.free()


## Toques contra un barril explosivo: por debajo del umbral nuevo no hay daño
## ni detonación; por encima se arma el aviso.
func _check_explosive_touch() -> void:
	var prop := (load(PROP_SCRIPT) as Script).new() as RigidBody3D
	prop.name = "CrashCheckBarrel"
	prop.call("configure", "barrel")
	_tree.root.add_child(prop)
	prop.global_position = FAR + Vector3(20.0, 0.0, 0.0)
	prop.freeze = true
	_hit_barrel(prop, 15.0)
	_check.call(not bool(prop.call("is_armed")) and _barrel_intact(prop),
		"barril: toque a 15 km/h no lo daña ni lo detona")
	_hit_barrel(prop, 25.0)
	_check.call(not bool(prop.call("is_armed")) and _barrel_intact(prop),
		"barril: roce a 25 km/h sigue bajo el umbral de 28")
	_hit_barrel(prop, 70.0)
	_check.call(bool(prop.call("is_armed")),
		"barril: impacto a 70 km/h arma la detonación")
	prop.free()


## Impacto simulado de un vehículo a `kmh` sin depender de la física.
func _hit_barrel(prop: RigidBody3D, kmh: float) -> void:
	prop.linear_velocity = Vector3.ZERO
	var fake := RigidBody3D.new()
	fake.linear_velocity = Vector3(kmh / 3.6, 0.0, 0.0)
	fake.add_to_group("vehicles")
	prop.call("_on_body_entered", fake)
	fake.free()


func _barrel_intact(prop: RigidBody3D) -> bool:
	return is_equal_approx(float(prop.get("health")), float(prop.get("max_health")))
