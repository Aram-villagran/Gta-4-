extends SceneTree
## Comprueba el HUD del corredor: unidades a ambos lados del límite, aviso de
## bajar del vehículo y calles, agua e iconos del minimapa.
## Uso: godot --headless --path liberty_godot --script res://tools/corridor_hud_checks.gd

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const SpeedUnits := preload("res://scripts/ui/speed_units.gd")
const ExitPrompt := preload("res://scripts/ui/exit_prompt.gd")
const Roads := preload("res://scripts/ui/minimap_roads.gd")
const Icon := preload("res://scripts/ui/minimap_icon.gd")
const DELTA := 1.0 / 60.0


class FakeCar extends Node3D:
	var kmh := 100.0

	func speed_kmh() -> float:
		return kmh


class FakeGun extends Node:
	var _aiming := true

	func effective_spread() -> float:
		return 0.02


var _failures := 0
var _hud: Node = null
var _car: FakeCar = null
var _contract: Node3D = null
var _shop: Node3D = null
var _frame := 0


func _initialize() -> void:
	_check_units()
	_check_exit_prompt()
	_check_roads()


## Los autocargados existen a partir del primer cuadro.
func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_mount()
	elif _frame == 4:
		_check_hud_crossing()
		_check_center()
		_check_minimap()
		print("RESULTADO: %d fallos" % _failures)
		_hud.free()
		_car.free()
		_contract.free()
		_shop.free()
		quit(mini(_failures, 1))
	return false


func _check(ok: bool, text: String) -> void:
	print(("ok: " if ok else "FALLO: ") + text)
	if not ok:
		_failures += 1


func _check_units() -> void:
	var north := CorridorMap.Z_BORDER - 1.0
	var south := CorridorMap.Z_BORDER + 1.0
	_check(is_equal_approx(SpeedUnits.value(1.0, north), 0.621371), "1 km/h = 0.621371 mph")
	_check(is_equal_approx(SpeedUnits.value(1.0, south), 1.0), "al sur no se convierte")
	_check(SpeedUnits.text(100.0, CorridorMap.Z_BORDER) == "100 km/h", "la línea misma marca km/h")
	_check(SpeedUnits.text(100.0, north) == "62 mph", "100 km/h son 62 mph")


func _run(prompt: ExitPrompt, seconds: float, kmh: float) -> bool:
	var shown := false
	for i in roundi(seconds / DELTA):
		shown = prompt.step(DELTA, kmh)
	return shown


func _check_exit_prompt() -> void:
	var prompt := ExitPrompt.new()
	prompt.board()
	_check(_run(prompt, 1.0, 0.0), "aviso visible al subir")
	_check(not _run(prompt, ExitPrompt.SHOW_TIME, 0.0), "aviso oculto tras unos segundos")
	_check(not _run(prompt, 0.1, 5.1), "aviso oculto a más de 5 km/h")
	_check(not _run(prompt, 0.1, -20.0), "aviso oculto en reversa rápida")
	_check(not _run(prompt, 1.0, 3.0), "aviso oculto en tráfico lento")
	_check(_run(prompt, 0.5, 0.0), "aviso visible al detenerse")
	_check(not _run(prompt, ExitPrompt.SHOW_TIME, 0.0), "aviso oculto si sigue detenido")


func _check_roads() -> void:
	var count: Array[int] = [0, 0, 0, 0]
	for road in CorridorMap.ROADS:
		var line := Roads.ends(road)
		var middle := (line[0] + line[1]) * 0.5
		if CorridorMap.road_rect(road, 1.0).has_point(middle) and road[4] in Roads.DRAW_ORDER:
			count[CorridorMap.sector_at(middle.y)] += 1
	for sector in count.size():
		_check(count[sector] > 0, "minimapa: %d vialidades en %s" % [count[sector],
			CorridorMap.SECTOR_NAMES[sector]])
	var total: int = count[0] + count[1] + count[2] + count[3]
	_check(total == CorridorMap.ROADS.size(), "minimapa: %d de %d vialidades" % [total,
		CorridorMap.ROADS.size()])


func _mount() -> void:
	_hud = load("res://scenes/ui/hud.tscn").instantiate()
	_car = FakeCar.new()
	_contract = _marker("Contratos", Vector3(0.0, 0.0, 6000.0))
	_shop = _marker("Store247", Vector3(0.0, 0.0, 6000.0))
	root.add_child(_car)
	root.add_child(_hud)
	_car.position = Vector3(0.0, 0.0, CorridorMap.Z_BORDER - 50.0)
	_hud.set_vehicle(_car)


func _marker(label: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	node.add_to_group(&"map_markers")
	node.set_meta(&"map_label", label)
	root.add_child(node)
	return node


func _speed_at(z: float) -> String:
	_car.position.z = z
	_hud._process(1.0)
	return _hud._speed.text


func _check_hud_crossing() -> void:
	var line := CorridorMap.Z_BORDER
	_check(_speed_at(line + 40.0) == "100 km/h", "HUD en Juárez: " + _hud._speed.text)
	_check(_speed_at(line - 40.0) == "62 mph", "HUD al cruzar al norte: " + _hud._speed.text)
	_check(_speed_at(line + 40.0) == "100 km/h", "HUD al regresar: " + _hud._speed.text)


func _check_center() -> void:
	var middle := Rect2(320.0, 180.0, 640.0, 360.0)
	_check(not middle.intersects(_hud.get_node(^"BulletTime").get_global_rect()),
		"tiempo bala fuera del centro")
	_check(not _hud._weapon.visible or _hud._weapon.text != "Manos libres", "sin texto Manos libres")
	var dot: Control = _hud.get_node(^"Crosshair/Dot")
	_check(not dot.is_visible_in_tree(), "sin apuntar no hay retícula")
	var gun := FakeGun.new()
	_hud._weapon_system = gun
	_hud._process(DELTA)
	_check(dot.is_visible_in_tree() and dot.size.x > 0.0, "al apuntar sale la retícula")
	_check(_hud._outline.size.x > dot.size.x, "la retícula lleva borde oscuro")
	_hud._weapon_system = null
	gun.free()


func _check_minimap() -> void:
	var map: Control = _hud.get_node(^"Minimap")
	_car.position = Vector3(16.0, 0.0, 5440.0)
	_car.rotation.y = PI * 0.5
	map._fresh = true
	map._refresh = 0.0
	map._process(DELTA)
	var center: Vector2 = map.size * 0.5
	_check((map._map * Vector2(16.0, 5440.0)).distance_to(center) < 0.1, "el jugador queda al centro")
	var ahead: Vector2 = map._map * Vector2(16.0 - 50.0, 5440.0) - center
	_check(absf(ahead.x) < 0.1 and ahead.y < -10.0, "el mapa gira: el frente queda arriba")
	var kinds: Array[int] = []
	for icon in map._markers:
		if icon.visible:
			kinds.append(icon._kind)
			_check(icon.position.distance_to(center) <= map._radius, "icono dentro del aro")
	_check(kinds == [Icon.Kind.CONTRATO], "contrato lejano en el borde y tienda lejana oculta")
