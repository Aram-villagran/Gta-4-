extends Node3D
## Partículas ambientales ligeras: polvo en Industrial, brisa marina en Puerto y
## vapor en los puestos de comida (grupo "food_stands"). Es un juego fijo de
## emisores que se crea una vez y acompaña al jugador: nada nace ni se libera
## durante la partida. Lo mueve district_atmosphere_director.gd con su Timer.

const ParticleFX := preload("res://scripts/visual/particle_fx.gd")

## Presupuesto: emisores, partículas vivas a la vez y distancia al jugador.
const MAX_EMITTERS := 4
const MAX_PARTICLES := 160
const MAX_DISTANCE := 40.0
## Media caja (m) de los emisores que siguen al jugador, centrada a esa altura.
const BOX := Vector3(13.0, 1.2, 13.0)
const BOX_RISE := 0.9
## Boca del vapor sobre la base del puesto: justo encima del mostrador.
const STEAM_RISE := 1.1
## Dos bastan: ningún punto de la ciudad tiene tres puestos a MAX_DISTANCE.
const STEAMERS := 2
## Segundos que tarda un ambiente en aparecer o irse al cambiar de barrio.
const FADE_SECONDS := 3.0
## Brillo de noche: el material no recibe luz y de noche parecería encendido.
const NIGHT_DIM := 0.4

## La brisa son trazos finos tendidos sobre su velocidad. El mar queda al este.
const DUST := {"name": "Polvo", "amount": 72, "life": 6.0, "size": Vector2(2.4, 1.1),
	"color": Color(0.86, 0.72, 0.50, 0.20), "box": BOX, "streak": false,
	"wind": Vector3(1.0, 0.06, 0.35), "spread": 12.0, "speed": Vector2(0.8, 2.2)}
const BREEZE := {"name": "Brisa", "amount": 56, "life": 2.4, "size": Vector2(0.04, 1.8),
	"color": Color(0.88, 0.95, 1.0, 0.55), "box": BOX, "streak": true,
	"wind": Vector3(-1.0, 0.0, 0.2), "spread": 4.0, "speed": Vector2(4.0, 7.0)}
const STEAM := {"name": "Vapor", "amount": 14, "life": 1.8, "size": Vector2(0.42, 0.42),
	"color": Color(0.95, 0.95, 0.97, 0.3), "box": Vector3(0.35, 0.02, 0.2), "streak": false,
	"wind": Vector3(0.12, 1.0, 0.05), "spread": 12.0, "speed": Vector2(0.45, 0.8)}

var _dust: GPUParticles3D = null
var _breeze: GPUParticles3D = null
var _steam: Array[GPUParticles3D] = []
var _dust_level := 0.0
var _breeze_level := 0.0
var _night := -1.0


func _ready() -> void:
	_dust = _make(DUST)
	_breeze = _make(BREEZE)
	for _i in STEAMERS:
		_steam.append(_make(STEAM))


## Un paso del ambiente. `zone` es el barrio cuyo aire se ve, o "" si no toca.
func step(at: Vector3, zone: StringName, night: float, delta: float) -> void:
	_dust_level = _drive(_dust, _dust_level, zone == &"industrial", at, delta)
	_breeze_level = _drive(_breeze, _breeze_level, zone == &"puerto", at, delta)
	if absf(night - _night) >= 0.02 or (night != _night and (night == 0.0 or night == 1.0)):
		_night = night
		_dim(lerpf(1.0, NIGHT_DIM, night))


## Lleva el vapor a los puestos más cercanos dentro de MAX_DISTANCE.
func serve(at: Vector3, stands: Array[Node], allowed: bool) -> void:
	var taken: Node3D = null
	for emitter in _steam:
		var stand := _nearest(at, stands, taken) if allowed else null
		taken = stand
		emitter.emitting = stand != null
		if stand != null:
			emitter.global_position = stand.global_position + Vector3.UP * STEAM_RISE


static func _nearest(at: Vector3, stands: Array[Node], except: Node3D) -> Node3D:
	var best: Node3D = null
	var best_distance := MAX_DISTANCE
	for node in stands:
		if node == except or not node is Node3D:
			continue
		var distance := at.distance_to((node as Node3D).global_position)
		if distance < best_distance:
			best_distance = distance
			best = node as Node3D
	return best


## Las partículas viven en el mundo: mover el emisor solo cambia dónde nacen.
func _drive(emitter: GPUParticles3D, level: float, wanted: bool, at: Vector3,
		delta: float) -> float:
	var next := move_toward(level, 1.0 if wanted else 0.0, delta / FADE_SECONDS)
	if wanted:
		emitter.global_position = at + Vector3.UP * BOX_RISE
	if next != level:
		emitter.amount_ratio = next
		emitter.emitting = next > 0.0
	return next


func _dim(brightness: float) -> void:
	for emitter: GPUParticles3D in get_children():
		var quad := emitter.draw_pass_1 as QuadMesh
		(quad.material as StandardMaterial3D).albedo_color = \
			Color(brightness, brightness, brightness)


func _make(spec: Dictionary) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.name = spec["name"]
	emitter.emitting = false
	emitter.amount = spec["amount"]
	emitter.lifetime = spec["life"]
	emitter.local_coords = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.process_material = _process_material(spec)
	ParticleFX.apply(emitter)
	var quad := emitter.draw_pass_1 as QuadMesh
	quad.size = spec["size"]
	var look := quad.material as StandardMaterial3D
	if spec["streak"]:
		look.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		emitter.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	# Se desvanecen al pegarse a la cámara: ni tapan la vista ni llenan la pantalla.
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 1.0
	look.distance_fade_max_distance = 4.0
	var reach: Vector3 = spec["box"] + Vector3.ONE * float(spec["life"]) * float(spec["speed"].y)
	emitter.visibility_aabb = AABB(-reach, reach * 2.0)
	add_child(emitter)
	return emitter


static func _process_material(spec: Dictionary) -> ParticleProcessMaterial:
	var material := ParticleProcessMaterial.new()
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	material.emission_box_extents = spec["box"]
	material.direction = spec["wind"]
	material.spread = spec["spread"]
	material.initial_velocity_min = spec["speed"].x
	material.initial_velocity_max = spec["speed"].y
	material.gravity = Vector3.ZERO
	material.scale_min = 0.6
	material.scale_max = 1.5
	var color: Color = spec["color"]
	var clear := Color(color, 0.0)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	ramp.colors = PackedColorArray([clear, color, color, clear])
	var texture := GradientTexture1D.new()
	texture.gradient = ramp
	material.color_ramp = texture
	return material
