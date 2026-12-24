extends RefCounted
## Encendido escalonado de las luces y los materiales que registra DayNight. Cada
## fuente pertenece a una ola y las olas cruzan la ciudad en diagonal, manzana a
## manzana: al anochecer se encienden una tras otra y al amanecer se apagan en el
## mismo orden. Solo se recorren las olas que están cambiando. Sin transición, el
## coste por cuadro es una comparación.

const CityConfig := preload("res://scripts/world/city_config.gd")
const ChunkBatchQueue := preload("res://scripts/world/chunk_batch_queue.gd")

const WAVES := 8
## Segundos entre el arranque de dos olas seguidas y lo que tarda una en encender.
const WAVE_GAP := 1.0
const WAVE_FADE := 1.6
const SPAN := WAVE_GAP * float(WAVES - 1) + WAVE_FADE
## Fracción de brillo que conserva de día un material emisivo. Una luz se apaga.
const DAY_GLOW := 0.22

## Por ola: id de instancia -> {"ref": WeakRef, "base": float}.
var _waves: Array[Dictionary] = []
## Id de instancia -> su ola.
var _wave_of: Dictionary = {}
var _levels: Array[float] = []
var _dusk := 0.0
var _dawn := 0.0
var _next_wave := 0


func _init() -> void:
	for wave in WAVES:
		_waves.append({})
		_levels.append(0.0)


## Ola de un punto del mundo: la diagonal de su manzana.
static func wave_at(position3: Vector3) -> int:
	var block := CityConfig.chunk_at(position3)
	return posmod(block.x + block.y, WAVES)


## Ola de lo que se dibuja por lotes (ventanas, neones y farolas exteriores): la de su
## celda, no la de su manzana. Así cada celda conserva un solo material por aspecto y
## el escalonado no añade llamadas de dibujo al streaming.
static func cell_wave(col: int, row: int) -> int:
	var cell := ChunkBatchQueue.cell_of(Vector2i(col, row)) * ChunkBatchQueue.CELL_BLOCKS
	return posmod(cell.x + cell.y, WAVES)


## Nivel 0..1 de una ola a los segundos dados del anochecer y del amanecer (negativos
## si aún no llegan). Función pura de la hora: un salto da siempre el valor correcto.
static func wave_level(wave: int, since_dusk: float, since_dawn: float) -> float:
	var start := float(wave) * WAVE_GAP
	return clampf((since_dusk - start) / WAVE_FADE, 0.0, 1.0) \
		- clampf((since_dawn - start) / WAVE_FADE, 0.0, 1.0)


func advance(since_dusk: float, since_dawn: float) -> void:
	var dusk := clampf(since_dusk, 0.0, SPAN)
	var dawn := clampf(since_dawn, 0.0, SPAN)
	if dusk == _dusk and dawn == _dawn:
		return
	_dusk = dusk
	_dawn = dawn
	for wave in WAVES:
		var level := wave_level(wave, dusk, dawn)
		if level != _levels[wave]:
			_levels[wave] = level
			_apply_wave(wave)


## Sin ola explícita, una luz toma la de su posición.
func add_light(light: Light3D, base: float, wave: int) -> void:
	var id := light.get_instance_id()
	if not _wave_of.has(id):
		light.tree_exiting.connect(_forget.bind(id), CONNECT_ONE_SHOT)
	if wave < 0:
		wave = wave_at(light.global_position if light.is_inside_tree() else light.position)
	_add(light, base, wave)


## Un material no tiene posición: sin ola explícita toma la siguiente, por orden de
## registro.
func add_material(material: StandardMaterial3D, base: float, wave: int) -> void:
	if wave < 0:
		wave = _next_wave
		_next_wave = (_next_wave + 1) % WAVES
	_add(material, base, wave)


func has(source: Object) -> bool:
	return _wave_of.has(source.get_instance_id())


func light_count() -> int:
	var total := 0
	for wave in WAVES:
		for id: int in _waves[wave]:
			total += int(_waves[wave][id]["ref"].get_ref() is Light3D)
	return total


func _add(source: Object, base: float, wave: int) -> void:
	var id := source.get_instance_id()
	_forget(id)
	_prune(wave)
	_wave_of[id] = wave
	_waves[wave][id] = {"ref": weakref(source), "base": base}
	_apply(source, base, _levels[wave])


## Al salir del árbol se olvida la luz, y si vuelve por el grupo se registra otra vez.
func _forget(id: int) -> void:
	if _wave_of.has(id):
		_waves[_wave_of[id]].erase(id)
		_wave_of.erase(id)


func _prune(wave: int) -> void:
	for id: int in _waves[wave].keys():
		if _waves[wave][id]["ref"].get_ref() == null:
			_forget(id)


func _apply_wave(wave: int) -> void:
	for id: int in _waves[wave]:
		var entry: Dictionary = _waves[wave][id]
		_apply(entry["ref"].get_ref(), entry["base"], _levels[wave])


## `source` es nulo si se liberó y aún no se ha podado.
static func _apply(source: Object, base: float, level: float) -> void:
	if source is Light3D:
		(source as Light3D).visible = level > 0.0
		(source as Light3D).light_energy = base * level
	elif source is StandardMaterial3D:
		(source as StandardMaterial3D).emission_energy_multiplier = \
			base * lerpf(DAY_GLOW, 1.0, level)
