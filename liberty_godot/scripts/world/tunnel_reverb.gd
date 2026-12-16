extends Node3D
## Paso subterráneo bajo la avenida central (x = 0) con eco acústico.
## La geometría se genera en coordenadas locales y el nodo se coloca en
## `anchor`. El AudioEffectReverb vive en el bus Master: se crea una sola vez,
## nunca se duplica y se deshabilita al salir del túnel o al liberar el nodo.

const HALF_WIDTH := 5.0                      # 10 m de ancho interior
const INTERIOR_HEIGHT := 4.5
const FLOOR_Y := -8.0
const CEILING_Y := FLOOR_Y + INTERIOR_HEIGHT
const TUNNEL_HALF_LENGTH := 220.0
const RAMP_PLAN_LENGTH := 24.0
const RAMP_THICKNESS := 0.5
const WALL_THICKNESS := 0.5
const LIGHT_SPACING := 20.0
const LAMP_COLOR := Color(1.0, 0.62, 0.28)

const MASTER_BUS := "Master"
const REVERB_ROOM_SIZE := 0.8
const REVERB_DAMPING := 0.3
const REVERB_WET := 0.35
const REVERB_DRY := 0.7

var _anchor := Vector3.ZERO
var _built := false
var _floor_material: StandardMaterial3D
var _wall_material: StandardMaterial3D
var _ceiling_material: StandardMaterial3D
var _ramp_material: StandardMaterial3D
var _lamp_material: StandardMaterial3D

var _effect_index := -1
var _reverb: AudioEffectReverb = null
var _reverb_on := false
var _player_inside := false
var _player: Node3D = null  # jugador cacheado mientras siga vivo

func _init() -> void:
	# El grupo queda disponible incluso antes de entrar al árbol.
	add_to_group("tunnel")

## Coloca el túnel en la escena. Puede llamarse antes o después de add_child:
## la geometría es local, así que mover el nodo mueve todo el conjunto.
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	_anchor = anchor
	position = anchor

func _ready() -> void:
	if not _built:
		_build()

func _build() -> void:
	_built = true
	position = _anchor
	_build_materials()
	_build_shell()
	_build_ramps()
	_build_lights()
	_build_area()

func _build_materials() -> void:
	_floor_material = PbrMaterials.asphalt()
	_wall_material = PbrMaterials.metal()
	_ceiling_material = PbrMaterials.concrete()
	_ramp_material = PbrMaterials.metal()
	_lamp_material = StandardMaterial3D.new()
	_lamp_material.albedo_color = Color(0.12, 0.08, 0.03)
	_lamp_material.roughness = 0.4
	_lamp_material.emission_enabled = true
	_lamp_material.emission = LAMP_COLOR
	_lamp_material.emission_energy_multiplier = 3.0

func _build_shell() -> void:
	var length := TUNNEL_HALF_LENGTH * 2.0
	_add_static_box("TunnelFloor", Vector3(HALF_WIDTH * 2.0, 0.5, length),
		Vector3(0.0, FLOOR_Y - 0.25, 0.0), _floor_material)
	_add_static_box("WallWest", Vector3(WALL_THICKNESS, INTERIOR_HEIGHT, length),
		Vector3(-HALF_WIDTH - WALL_THICKNESS * 0.5,
			FLOOR_Y + INTERIOR_HEIGHT * 0.5, 0.0), _wall_material)
	_add_static_box("WallEast", Vector3(WALL_THICKNESS, INTERIOR_HEIGHT, length),
		Vector3(HALF_WIDTH + WALL_THICKNESS * 0.5,
			FLOOR_Y + INTERIOR_HEIGHT * 0.5, 0.0), _wall_material)
	_add_static_box("TunnelCeiling",
		Vector3(HALF_WIDTH * 2.0 + WALL_THICKNESS * 2.0, 0.5, length),
		Vector3(0.0, CEILING_Y + 0.25, 0.0), _ceiling_material)

func _build_ramps() -> void:
	var drop := -FLOOR_Y
	var pitch := atan2(drop, RAMP_PLAN_LENGTH)
	var slope_length := sqrt(RAMP_PLAN_LENGTH * RAMP_PLAN_LENGTH + drop * drop)
	for side in [-1.0, 1.0]:
		# El extremo sur (z negativo) baja hacia +z; el norte, hacia -z.
		var angle: float = pitch if side < 0.0 else -pitch
		var normal := Vector3(0.0, cos(angle), sin(angle))
		var mid := Vector3(0.0, FLOOR_Y * 0.5,
			side * (TUNNEL_HALF_LENGTH + RAMP_PLAN_LENGTH * 0.5))
		var center := mid - normal * (RAMP_THICKNESS * 0.5)
		var ramp_name := "RampSouth" if side < 0.0 else "RampNorth"
		_add_static_box(ramp_name, Vector3(HALF_WIDTH * 2.0, RAMP_THICKNESS, slope_length),
			center, _ramp_material, Vector3(angle, 0.0, 0.0))

func _build_lights() -> void:
	var index := 0
	var z := -TUNNEL_HALF_LENGTH + LIGHT_SPACING
	while z <= TUNNEL_HALF_LENGTH - LIGHT_SPACING:
		_add_lamp(index, z)
		index += 1
		z += LIGHT_SPACING

func _add_lamp(index: int, z: float) -> void:
	var fixture := MeshInstance3D.new()
	fixture.name = "Luminaria_%d" % index
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.2, 0.12, 0.7)
	mesh.material = _lamp_material
	fixture.mesh = mesh
	fixture.position = Vector3(0.0, CEILING_Y - 0.06, z)
	add_child(fixture)

	var light := OmniLight3D.new()
	light.name = "LuzTunel_%d" % index
	light.position = Vector3(0.0, CEILING_Y - 0.35, z)
	light.light_color = LAMP_COLOR
	light.light_energy = 1.2
	light.omni_range = 10.0
	light.shadow_enabled = false
	add_child(light)

func _build_area() -> void:
	var area := Area3D.new()
	area.name = "ReverbZone"
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALF_WIDTH * 2.0, INTERIOR_HEIGHT, TUNNEL_HALF_LENGTH * 2.0)
	collision.shape = shape
	collision.position = Vector3(0.0, FLOOR_Y + INTERIOR_HEIGHT * 0.5, 0.0)
	area.add_child(collision)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

func _add_static_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material, rotation3 := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	body.rotation = rotation3
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body

func _physics_process(_delta: float) -> void:
	# La comprobación por límites cubre también los teletransportes, que no
	# disparan body_entered si el cuerpo aparece ya dentro del área.
	var player := _find_player()
	if player == null:
		if _player_inside:
			exit(null)
		return
	var inside := is_inside(player.global_position)
	if inside and not _player_inside:
		enter(player)
	elif not inside and _player_inside:
		exit(player)

## Jugador cacheado: el grupo se consulta solo cuando la referencia deja de valer.
func _find_player() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		enter(body)

func _on_body_exited(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	# Un teletransporte puede salir del área sin abandonar el túnel.
	if not is_inside(body.global_position):
		exit(body)

## Activa el eco. El efecto se crea (o se reutiliza) una única vez.
func enter(_player: Node) -> void:
	_player_inside = true
	_set_reverb(true)

## Desactiva el eco sin retirar el efecto del bus.
func exit(_player: Node) -> void:
	_player_inside = false
	_set_reverb(false)

func reverb_active() -> bool:
	return _reverb_on

func reverb_wet() -> float:
	return _reverb.wet if _reverb != null else 0.0

func effect_index() -> int:
	return _effect_index

## El efecto de reverb sigue siendo el que este túnel registró en el bus
## Master (no se duplicó ni lo reemplazó otro sistema).
func effect_valid() -> bool:
	return _effect_valid()

## Comprueba si un punto en coordenadas de mundo está dentro del túnel.
func is_inside(point: Vector3) -> bool:
	return tunnel_bounds().has_point(point)

## Caja envolvente del interior en coordenadas de mundo.
func tunnel_bounds() -> AABB:
	var origin := _origin()
	return AABB(
		origin + Vector3(-HALF_WIDTH, FLOOR_Y, -TUNNEL_HALF_LENGTH),
		Vector3(HALF_WIDTH * 2.0, INTERIOR_HEIGHT, TUNNEL_HALF_LENGTH * 2.0))

## Extremos superiores de ambas rampas: punto de aparición sobre la calle.
func entrance_points() -> Array[Vector3]:
	var origin := _origin()
	var reach := TUNNEL_HALF_LENGTH + RAMP_PLAN_LENGTH
	var points: Array[Vector3] = [
		origin + Vector3(0.0, 1.0, -reach),
		origin + Vector3(0.0, 1.0, reach),
	]
	return points

func _origin() -> Vector3:
	return global_position if is_inside_tree() else _anchor

func _exit_tree() -> void:
	if _reverb_on:
		_set_reverb(false)
	_reverb_on = false

func _set_reverb(active: bool) -> void:
	if _effect_index >= 0 and not _effect_valid():
		# Otro sistema tocó el bus: el índice guardado ya no sirve.
		_effect_index = -1
		_reverb = null
	if active and _effect_index < 0:
		_ensure_reverb()
	if _effect_index < 0:
		_reverb_on = false
		return
	var bus := AudioServer.get_bus_index(MASTER_BUS)
	if bus < 0:
		_reverb_on = false
		return
	AudioServer.set_bus_effect_enabled(bus, _effect_index, active)
	_reverb_on = active

func _effect_valid() -> bool:
	var bus := AudioServer.get_bus_index(MASTER_BUS)
	if bus < 0 or _effect_index < 0:
		return false
	if _effect_index >= AudioServer.get_bus_effect_count(bus):
		return false
	return AudioServer.get_bus_effect(bus, _effect_index) == _reverb

## Añade el reverb al bus Master solo si no existe ya; en caso contrario
## adopta el existente para que nunca haya dos efectos acumulados.
func _ensure_reverb() -> void:
	var bus := AudioServer.get_bus_index(MASTER_BUS)
	if bus < 0:
		return
	for i in AudioServer.get_bus_effect_count(bus):
		var existing := AudioServer.get_bus_effect(bus, i)
		if existing is AudioEffectReverb:
			_reverb = existing as AudioEffectReverb
			_effect_index = i
			_configure_reverb(_reverb)
			return
	var reverb := AudioEffectReverb.new()
	_configure_reverb(reverb)
	AudioServer.add_bus_effect(bus, reverb)
	_reverb = reverb
	_effect_index = AudioServer.get_bus_effect_count(bus) - 1

func _configure_reverb(reverb: AudioEffectReverb) -> void:
	reverb.room_size = REVERB_ROOM_SIZE
	reverb.damping = REVERB_DAMPING
	reverb.wet = REVERB_WET
	reverb.dry = REVERB_DRY
