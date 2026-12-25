extends Node
## Verificación determinista del encendido por olas (Hito 5): mide las farolas y las
## bombillas del distrito vivo y las cabezas de farola del streaming. La hora se fija
## o se avanza a mano y vuelve a su valor. Cabe en un cuadro.

const Waves := preload("res://scripts/world/light_waves.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
# Ruta y no preload: compilarlo antes de los autoloads rompe el arranque.
const BUILDER_PATH := "res://scripts/world/chunk_builder.gd"
const DAY := 60.0
const NIGHT := 330.0
const FRAME := 0.1

var _check: Callable = Callable()
var _tree: SceneTree = null
var _cycle: Node = null
var _district: Node = null
var _lamps: Array[Node] = []
var _done := false


func bind(tree: SceneTree, district: Node, check_cb: Callable) -> void:
	_tree = tree
	_check = check_cb
	_district = district
	_lamps = district.find_children("LampLight", "OmniLight3D", true, false)


func finished() -> bool:
	return _done


func advance(_delta: float) -> void:
	if _done:
		return
	_done = true
	_cycle = _tree.root.get_node("DayNight")
	var hour: float = _cycle.time_of_day
	_check_waves()
	_check_frames()
	_check_idle()
	_check_outer_lamps()
	_check_windows()
	_check_core()
	_cycle.set_time(hour)


## Energía de cada farola tras saltar a una hora.
func _levels(hour: float) -> Array[float]:
	_cycle.set_time(hour)
	var out: Array[float] = []
	for lamp: OmniLight3D in _lamps:
		out.append(lamp.light_energy)
	return out


func _check_waves() -> void:
	var full := _levels(NIGHT)
	# La tercera ola aún no ha arrancado y la primera ya terminó.
	var early := Waves.WAVE_GAP * 2.0
	var dusk := _levels(_cycle.LIGHTS_ON + early)
	var paired := true
	for lamp: OmniLight3D in _lamps:
		var bulb := lamp.get_node("../LampBulb") as MeshInstance3D
		var glow := bulb.mesh.surface_get_material(0) as StandardMaterial3D
		var bright := glow.emission_energy_multiplier > 4.0 * Waves.DAY_GLOW + 0.01
		paired = paired and bright == (lamp.light_energy > 0.0)
	_check.call(_lamps.size() > 4 and full.min() > 0.0 and full.count(full[0]) == full.size(),
		"h5 olas: de noche las %d farolas alumbran a su energía" % full.size())
	_check.call(dusk.count(0.0) > 0 and dusk.count(full[0]) > 0,
		"h5 olas: a media transición unas alumbran y otras esperan %s" % [dusk])
	_check.call(paired, "h5 olas: cada bombilla enciende a la vez que la luz de su farola")
	var dawn := _levels(_cycle.LIGHTS_OFF + early)
	var mirrored := true
	for i in dusk.size():
		mirrored = mirrored and is_equal_approx(dawn[i], full[i] - dusk[i])
	_check.call(mirrored, "h5 olas: al amanecer se apagan en el mismo orden %s" % [dawn])
	_check.call(_levels(DAY).max() == 0.0 and not (_lamps[0] as Light3D).visible,
		"h5 olas: saltar al día deja todas apagadas")


## Cuadro a cuadro, sin saltos de hora: el camino de la partida real.
func _check_frames() -> void:
	var full: float = _levels(NIGHT)[0]
	_cycle.set_time(_cycle.LIGHTS_ON - FRAME)
	var light := OmniLight3D.new()
	var glass := StandardMaterial3D.new()
	add_child(light)
	var most := 0
	var before := 0
	for i in ceili(Waves.SPAN / FRAME) + 4:
		_cycle._process(FRAME)
		if i == int(Waves.SPAN / FRAME * 0.5):
			_cycle.register_light(light, 2.0)
			_cycle.register_emissive(glass, 3.0)
		var lit := _lamps.filter(func(lamp: Light3D) -> bool: return lamp.visible).size()
		most = maxi(most, lit - before)
		before = lit
	_check.call(before == _lamps.size() and most * 2 <= before \
		and is_equal_approx((_lamps[0] as Light3D).light_energy, full),
		"h5 olas: cuadro a cuadro encienden las %d, %d como mucho a la vez" % [before, most])
	_check.call(is_equal_approx(light.light_energy, 2.0) \
		and is_equal_approx(glass.emission_energy_multiplier, 3.0),
		"h5 olas: lo registrado a media transición acaba en su energía")
	_cycle.set_time(DAY)
	_check.call(light.light_energy == 0.0 and is_equal_approx(
		glass.emission_energy_multiplier, 3.0 * Waves.DAY_GLOW),
		"h5 olas: y de día vuelve a apagarse")
	light.free()


## Una marca ajena en una farola sobrevive mientras su ola no cambie, aunque otra
## esté encendiendo, y con más razón fuera del crepúsculo.
func _check_idle() -> void:
	var full: float = _levels(NIGHT)[0]
	var ready := _levels(_cycle.LIGHTS_ON + Waves.WAVE_GAP * 2.0).find(full)
	var lamp := _lamps[maxi(ready, 0)] as Light3D
	lamp.light_energy = 99.0
	_cycle._process(FRAME)
	_check.call(ready >= 0 and lamp.light_energy == 99.0,
		"h5 olas: a media transición no se recorren las olas ya encendidas")
	_cycle.set_time(NIGHT)
	lamp.light_energy = 99.0
	for _i in 100:
		_cycle._process(FRAME)
	_check.call(lamp.light_energy == 99.0, "h5 olas: sin transición nadie recorre las luces")


func _check_outer_lamps() -> void:
	var builder: GDScript = load(BUILDER_PATH)
	var glows: Array[float] = []
	_cycle.set_time(_cycle.LIGHTS_ON + Waves.SPAN * 0.5)
	for row in range(-9, 0, 3):
		var batches := {}
		builder.call("fill_batches", -6, row, batches)
		var head: StandardMaterial3D = builder.call("lamp_head_material", -4, row + 2)
		glows.append(head.emission_energy_multiplier if batches.has(head) else -1.0)
	_check.call(glows.min() > 0.0 and glows.max() > glows.min() * 2.0,
		"h5 olas: las farolas exteriores encienden celda a celda, un material por celda %s" % [glows])


## Brillo de una ola con esa energía de noche, a la hora fijada.
func _glow(wave: int, base: float) -> float:
	var level := Waves.wave_level(wave, _cycle.time_of_day - _cycle.LIGHTS_ON, -1.0)
	return snappedf(base * lerpf(Waves.DAY_GLOW, 1.0, level), 0.001)


## Ventanas y neones: el edificio enciende con su celda, no por textura ni por color.
func _check_windows() -> void:
	var builder: GDScript = load(BUILDER_PATH)
	var showcase: Material = load("res://scripts/world/shop_materials.gd").call("showcase")
	var right := true
	var seen := {}
	for method in ["fill_batches", "fill_low_batches"]:
		for col in range(-3, 4, 3):
			var batches := {}
			for row in 3:
				builder.call(method, col, 3 + row, batches)
			var wave := Waves.cell_wave(col + 2, 5)
			# Los lotes también llevan mallas (tambores) y la vitrina, que es de toda la ciudad.
			for key: Resource in batches:
				var material := key as StandardMaterial3D
				if material != null and material != showcase and _cycle._lights.has(material):
					var base := 1.4 if material.emission_texture != null else \
						(3.5 if material.albedo_color.r < 0.1 else 4.0)
					var glow := snappedf(material.emission_energy_multiplier, 0.001)
					right = right and glow == _glow(wave, base)
					seen["%s %.1f %.3f" % [method, base, glow]] = true
	_check.call(right and seen.size() >= 9,
		"h5 olas: ventanas y neones exteriores encienden por celda, también a lo lejos %s" % [seen.keys()])


## El centro son dos celdas de streaming: olas 0 y 3.
func _check_core() -> void:
	# Con la primera ola a medias, las tres primeras dan valores distintos.
	_cycle.set_time(_cycle.LIGHTS_ON + Waves.WAVE_GAP * 1.2)
	var core := {}
	for batch: MultiMeshInstance3D in _district.find_children("StaticBatch_*", "MultiMeshInstance3D", true, false):
		var wall := (batch.multimesh.mesh as BoxMesh).material as StandardMaterial3D
		if wall != null and wall.emission_enabled and wall.emission_texture != null:
			core[snappedf(wall.emission_energy_multiplier, 0.001)] = true
	var paired := true
	var neons := _district.find_children("NeonLight_*", "OmniLight3D", true, false)
	for light: OmniLight3D in neons:
		var block := CityConfig.chunk_at(light.global_position)
		var level := Waves.wave_level(Waves.cell_wave(block.x, block.y),
			_cycle.time_of_day - _cycle.LIGHTS_ON, -1.0)
		paired = paired and is_equal_approx(light.light_energy, 1.8 * level)
	_check.call(core.size() == 2 and core.has(_glow(0, 1.4)) and core.has(_glow(3, 1.4)) \
		and paired and not neons.is_empty(),
		"h5 olas: en el centro, ventanas y %d luces de neón van con su celda %s" % [neons.size(), core.keys()])
