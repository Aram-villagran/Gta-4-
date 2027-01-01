extends "res://scripts/world/breakable_prop.gd"
## Semáforo de intersección: se mantiene congelado como mobiliario fijo hasta
## que un disparo o un choque lo derriba, entonces cae como cuerpo rígido.

const SimClockScript := preload("res://scripts/core/sim_clock.gd")
const HEIGHT := 5.2
const MASS := 240.0
const SENSOR_RADIUS := 2.3
## Centro de la caja de lentes, en el extremo del brazo.
const HEAD := Vector3(2.15, HEIGHT - 0.75, 0.0)
## Ciclo determinista de la fase: 24 s por vuelta. El verde y el ámbar duran
## 10 s y 3 s, el resto (11 s) es rojo, que absorbe el segundo de todo rojo.
const CYCLE := 24.0
const GREEN_TIME := 10.0
const YELLOW_TIME := 3.0
const RED_TIME := CYCLE - GREEN_TIME - YELLOW_TIME
const HALF_CYCLE := CYCLE * 0.5
## Revisión de las lentes: 5 veces por segundo, no cada cuadro.
const REFRESH_INTERVAL := 0.2
const LENS_ON_ENERGY := 5.0
const LENS_OFF_ENERGY := 0.0
const LENS_OFF_DARKEN := 0.82
const LENS_COLORS: Array[Color] = [Color(0.9, 0.1, 0.1), Color(1.0, 0.75, 0.1), Color(0.1, 0.85, 0.3)]
const LENS_RED := 0
const LENS_AMBER := 1
const LENS_GREEN := 2

## Poste, brazo, caja y lentes son de todos: el motor agrupa los iguales en una
## sola orden de dibujo. Cada lente solo cambia de material, encendido o apagado.
static var _frame_parts: Array[PrimitiveMesh] = []
static var _lens_mesh: SphereMesh = null
## Materiales por color: [apagado, encendido].
static var _lens_looks: Array[Array] = []

var _lenses: Array[MeshInstance3D] = []
## Eje (X o Z) al que este semáforo da el verde, deducido de su orientación.
var _controls_x := true
## Desfase en segundos: media vuelta en los cruces de paridad impar.
var _phase_offset := 0.0
var _refresh_timer := 0.0
## Lente encendida ahora mismo (-1: ninguna). Evita resubir materiales sin cambios.
var _shown_lens := -1
var _sim_clock = SimClockScript.new()
## Registro de aproximaciones compartido: solo manda con preempción activa.
var _preemption_registry: IntersectionApproachRegistry = null


func _ready() -> void:
	super()
	mass = MASS
	add_to_group("traffic_lights")
	_setup_cycle()
	_bind_fleet_registry()
	_build_geometry()
	_build_sensor(SENSOR_RADIUS)
	_apply_lens_phase()


func _process(delta: float) -> void:
	_sim_clock.tick(delta)
	if _broken or _lenses.is_empty():
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_INTERVAL
	_apply_lens_phase()


func _build_geometry() -> void:
	if _frame_parts.is_empty():
		_build_shared()
	var spots: Array[Vector3] = [Vector3(0.0, HEIGHT * 0.5, 0.0), Vector3(1.1, HEIGHT - 0.35, 0.0), HEAD]
	for i in spots.size():
		_add_mesh(_frame_parts[i], spots[i])
	_build_lenses()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4, HEIGHT, 0.4)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(collision)


## Poste, brazo y caja comparten el metal fijo. Las lentes siguen emisivas.
static func _build_shared() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.10
	pole.bottom_radius = 0.13
	pole.height = HEIGHT
	var arm := BoxMesh.new()
	arm.size = Vector3(2.4, 0.12, 0.12)
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.95, 0.3)
	_frame_parts = [pole, arm, box]
	var metal := PbrMaterials.metal().duplicate() as StandardMaterial3D
	metal.albedo_color = Color(0.12, 0.13, 0.14)
	for part in _frame_parts:
		part.material = metal
	_lens_mesh = SphereMesh.new()
	_lens_mesh.radius = 0.09
	_lens_mesh.height = 0.18
	for color: Color in LENS_COLORS:
		_lens_looks.append([_lens_look(color, LENS_OFF_ENERGY, true), _lens_look(color, LENS_ON_ENERGY, false)])


static func _lens_look(color: Color, energy: float, off: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color.darkened(LENS_OFF_DARKEN) if off else color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _add_mesh(mesh: PrimitiveMesh, position3: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position3
	add_child(instance)
	return instance


## Lentes de la cara delantera (-Z local) para el eje que regula.
func _build_lenses() -> void:
	_lenses = _add_lens_column(Vector3(0.0, 0.0, -0.17), Vector3.ONE)


## Tres lentes de arriba abajo: 0 rojo, 1 ámbar y 2 verde.
func _add_lens_column(offset: Vector3, stretch: Vector3) -> Array[MeshInstance3D]:
	var lenses: Array[MeshInstance3D] = []
	for i in _lens_looks.size():
		var lens := _add_mesh(_lens_mesh, HEAD + offset + Vector3.UP * (0.3 - i * 0.28))
		lens.scale = stretch
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.material_override = _lens_looks[i][0]
		lenses.append(lens)
	return lenses


# --- Fase y regulación -----------------------------------------------------

## Fija qué eje manda este semáforo (la calle a la que miran las lentes) y el
## desfase: media vuelta en las celdas de 10 m con paridad impar.
func _setup_cycle() -> void:
	# Las lentes miran hacia el -Z local, la dirección dominante de esa mirada
	# marca el eje regulado (X o Z).
	var facing := -global_transform.basis.z
	_controls_x = absf(facing.x) > absf(facing.z)
	var cell := int(round(position.x / 10.0)) + int(round(position.z / 10.0))
	_phase_offset = HALF_CYCLE if cell % 2 != 0 else 0.0


## Posición dentro del ciclo, en segundos [0, CYCLE). Determinista: sale del
## SimClock acumulado por delta y del desfase fijo, sin reloj de pared ni azar.
func _cycle_position() -> float:
	return fposmod(_sim_clock.now_sec + _phase_offset, CYCLE)


## Enlaza el registro de aproximaciones de la flota. Sin enlace (o sin
## preempción activa en él) el semáforo sigue su ciclo propio.
func bind_preemption_registry(registry: IntersectionApproachRegistry) -> void:
	_preemption_registry = registry


func _bind_fleet_registry() -> void:
	var fleet = get_tree().get_first_node_in_group("traffic_fleet")
	if fleet != null and fleet.has_method("approach_registry"):
		bind_preemption_registry(fleet.call("approach_registry"))


## Fase que impone la preempción de emergencia para el eje de este
## semáforo, o "" si no hay preempción activa que mande.
func _preempted_phase() -> String:
	if _preemption_registry == null or not _preemption_registry.is_preemption_active():
		return ""
	var phase := _preemption_registry.get_phase()
	if phase == IntersectionApproachRegistry.SignalPhase.ALL_RED_CLEARANCE:
		return "red"
	var own_axis: int = IntersectionApproachRegistry.Axis.EAST_WEST if _controls_x else IntersectionApproachRegistry.Axis.NORTH_SOUTH
	if phase == IntersectionApproachRegistry.SignalPhase.NS_YELLOW or phase == IntersectionApproachRegistry.SignalPhase.EW_YELLOW:
		var yellow_axis: int = IntersectionApproachRegistry.Axis.NORTH_SOUTH if phase == IntersectionApproachRegistry.SignalPhase.NS_YELLOW else IntersectionApproachRegistry.Axis.EAST_WEST
		return "yellow" if own_axis == yellow_axis else "red"
	return "green" if _preemption_registry.is_axis_green(own_axis) else "red"


## Fase de la lente encendida en este semáforo para el eje que regula.
func light_phase() -> String:
	var preempted := _preempted_phase()
	if not preempted.is_empty():
		return preempted
	var t := _cycle_position()
	if t < GREEN_TIME:
		return "green"
	if t < GREEN_TIME + YELLOW_TIME:
		return "yellow"
	return "red"


## Segundos que le quedan a la fase actual (verde 10, ámbar 3, rojo 11).
func phase_time_left() -> float:
	var t := _cycle_position()
	if t < GREEN_TIME:
		return GREEN_TIME - t
	if t < GREEN_TIME + YELLOW_TIME:
		return GREEN_TIME + YELLOW_TIME - t
	return RED_TIME - (t - GREEN_TIME - YELLOW_TIME)


## ¿Está en rojo el eje horizontal dominante de `direction`? La altura se
## ignora. Un semáforo derribado devuelve false: ya no regula nada.
func is_red_for(direction: Vector3) -> bool:
	if _broken:
		return false
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return false
	var along_x := absf(flat.x) > absf(flat.z)
	if _preemption_registry != null and _preemption_registry.is_preemption_active():
		var axis: int = IntersectionApproachRegistry.Axis.EAST_WEST if along_x else IntersectionApproachRegistry.Axis.NORTH_SOUTH
		return not _preemption_registry.is_axis_green(axis)
	var own_red := light_phase() == "red"
	if along_x == _controls_x:
		return own_red
	# El eje complementario está en rojo justo cuando el propio no lo está,
	# así que siempre hay exactamente un eje con rojo.
	return not own_red


## Enciende solo la lente de la fase actual, las demás quedan casi apagadas.
## No se registran en DayNight porque este ciclo las reescribe cada cuadro y
## pisaría la fase, un semáforo debe leerse igual de día y de noche.
func _apply_lens_phase() -> void:
	var lit := _lens_for(light_phase())
	if lit == _shown_lens:
		return
	_shown_lens = lit
	_light_lens(_lenses, lit)


func _lens_for(phase: String) -> int:
	if phase == "green":
		return LENS_GREEN
	return LENS_AMBER if phase == "yellow" else LENS_RED


func _light_lens(lenses: Array[MeshInstance3D], lit: int) -> void:
	for i in lenses.size():
		var look: StandardMaterial3D = _lens_looks[i][1 if i == lit else 0]
		var active := i == lit
		look.albedo_color = LENS_COLORS[i] if active else LENS_COLORS[i].darkened(LENS_OFF_DARKEN)
		look.emission_energy_multiplier = LENS_ON_ENERGY if active else LENS_OFF_ENERGY
		lenses[i].material_override = look
