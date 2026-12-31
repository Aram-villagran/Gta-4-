extends Node3D
## Pool fijo de efectos: 24 emisores de partículas creados al arrancar y reciclados
## por turno. Al nacer con el juego, sus shaders ya están compilados en el primer tiro.
## También sostiene las marcas, las trazadoras y los cuerpos sueltos reutilizables.

const ParticleFX := preload("res://scripts/visual/particle_fx.gd")
const FadingMarks := preload("res://scripts/visual/fading_marks.gd")
const SELF_PATH := "res://scripts/visual/fx_pool.gd"

enum { BULLET, DUST, SPARKS, GLASS, STEAM, BLAST, FLAMES, SMOKE }

## Por tipo: copias, partículas, vida, explosividad, apertura, velocidad mínima y máxima,
## gravedad, escala mínima y máxima, lado del quad, radio de emisión, un solo disparo.
## Seis bolas de fuego: el tope de explosivos encadenados de ExplosiveProp.
const KINDS := [
	[3, 10, 0.3, 0.95, 55.0, 1.8, 4.5, -9.8, 0.08, 0.16, 0.09, 0.0, true],
	[3, 8, 0.45, 0.95, 55.0, 0.56, 1.4, -9.8, 0.18, 0.3, 0.09, 0.0, true],
	[2, 16, 0.25, 0.95, 55.0, 2.4, 6.0, -9.8, 0.06, 0.12, 0.09, 0.0, true],
	[3, 24, 0.5, 0.95, 55.0, 1.6, 4.0, -9.8, 0.05, 0.1, 0.09, 0.0, true],
	[1, 14, 0.9, 0.8, 35.0, 1.0, 2.5, 0.6, 0.3, 0.6, 0.35, 0.0, true],
	[6, 90, 1.3, 1.0, 180.0, 16.0, 27.0, -5.5, 1.0, 2.1, 1.6, 1.0, true],
	[4, 56, 0.9, 0.0, 22.0, 2.5, 5.0, 1.2, 0.8, 1.6, 1.2, 1.0, false],
	[2, 18, 6.0, 0.0, 25.0, 0.4, 0.9, 0.4, 2.2, 3.6, 1.5, 0.5, true],
]
## Color a lo largo de la vida de la partícula, por tipo: instantes y colores.
const RAMPS := [
	[[0.0, 1.0], [Color(1.0, 0.9, 0.35), Color(1.0, 0.9, 0.35, 0.0)]],
	[[0.0, 1.0], [Color(0.55, 0.53, 0.5), Color(0.55, 0.53, 0.5, 0.0)]],
	[[0.0, 1.0], [Color(1.0, 0.72, 0.22), Color(1.0, 0.72, 0.22, 0.0)]],
	[[0.0, 1.0], [Color(0.72, 0.88, 0.95), Color(0.72, 0.88, 0.95, 0.0)]],
	[[0.0, 1.0], [Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)]],
	[[0.0, 0.3, 0.7, 1.0], [Color(1.0, 0.9, 0.3), Color(1.0, 0.5, 0.1),
		Color(0.5, 0.2, 0.1, 0.8), Color(0.1, 0.1, 0.1, 0.0)]],
	[[0.0, 0.4, 1.0], [Color(1.0, 0.85, 0.25), Color(1.0, 0.45, 0.1, 0.9),
		Color(0.25, 0.08, 0.03, 0.0)]],
	[[0.0, 1.0], [Color(0.12, 0.12, 0.12, 0.7), Color(0.18, 0.18, 0.18, 0.0)]],
]
const FLASH_TIME := 0.45
const TRACERS := 32
const TRACER_TIME := 0.04
const SKIDS := 70
const SKID_TIME := 9.0

## Las pruebas sin pantalla lo activan para que el pool emita igual.
static var headless_test_mode := false
static var _shared: Node3D = null

var tracers: FadingMarks = null
var skids: FadingMarks = null
var _emitters: Array[Array] = []
var _next := PackedInt32Array()
var _flashes: Array[OmniLight3D] = []
var _flash_drop := PackedFloat32Array()


## Pool único. Lo crea SfxManager al arrancar y cuelga de él: el mundo vacía la cola de
## llamadas diferidas en su _ready, cuando la raíz todavía rechaza hijos.
static func shared() -> Node3D:
	if not is_instance_valid(_shared):
		_shared = load(SELF_PATH).new()
		_shared.name = "FxPool"
		(Engine.get_main_loop() as SceneTree).root.get_node(^"SfxManager").add_child(_shared)
	return _shared


static func warm_up() -> void:
	shared()


static func is_muted() -> bool:
	return DisplayServer.get_name() == "headless" and not headless_test_mode


## Reinicia el siguiente emisor de ese tipo, orientado según `normal`.
static func play(kind: int, at: Vector3, normal := Vector3.UP) -> GPUParticles3D:
	return null if is_muted() else shared()._play(kind, at, normal)


## Bola de fuego con destello de luz que se apaga solo.
static func blast(at: Vector3, energy: float, reach: float) -> void:
	if not is_muted():
		shared()._blast(at, energy, reach)


func _ready() -> void:
	# Los efectos saltan de un sitio a otro: interpolarlos dibujaría el salto.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_next.resize(KINDS.size())
	for kind in KINDS.size():
		var copies: Array[GPUParticles3D] = []
		for _copy in int(KINDS[kind][0]):
			copies.append(_build_emitter(kind))
		_emitters.append(copies)
	for emitter in _emitters[BLAST]:
		_flashes.append(_build_flash(emitter))
	_flash_drop.resize(_flashes.size())
	tracers = _build_marks(BoxMesh.new(), Color(1.0, 0.86, 0.45, 0.85), TRACERS, TRACER_TIME)
	var tread := QuadMesh.new()
	tread.size = Vector2(0.22, 0.52)
	skids = _build_marks(tread, Color(0.02, 0.02, 0.025, 0.55), SKIDS, SKID_TIME)
	set_process(false)


func emitter_count() -> int:
	var total := 0
	for copies in _emitters:
		total += copies.size()
	return total


## Apaga los destellos encendidos. Sin ninguno, el nodo deja de procesar.
func _process(delta: float) -> void:
	var any := false
	for index in _flashes.size():
		var light := _flashes[index]
		if not light.visible:
			continue
		light.light_energy -= _flash_drop[index] * delta
		light.visible = light.light_energy > 0.0
		any = any or light.visible
	set_process(any)


func _play(kind: int, at: Vector3, normal: Vector3) -> GPUParticles3D:
	var turn := _next[kind]
	var emitter: GPUParticles3D = _emitters[kind][turn]
	_next[kind] = (turn + 1) % _emitters[kind].size()
	emitter.global_transform = Transform3D(_aim(normal), at)
	emitter.restart()
	emitter.emitting = true
	return emitter


func _blast(at: Vector3, energy: float, reach: float) -> void:
	var turn := _next[BLAST]
	_play(BLAST, at, Vector3.UP)
	_flashes[turn].light_energy = energy
	_flashes[turn].omni_range = reach
	_flashes[turn].visible = true
	_flash_drop[turn] = energy / FLASH_TIME
	set_process(true)


## Los emisores disparan hacia su +Y: se gira el nodo y no el material compartido.
func _aim(normal: Vector3) -> Basis:
	if normal.y > 0.999:
		return Basis.IDENTITY
	if normal.y < -0.999:
		return Basis(Vector3.RIGHT, PI)
	return Basis(Quaternion(Vector3.UP, normal.normalized()))


func _build_emitter(kind: int) -> GPUParticles3D:
	var spec: Array = KINDS[kind]
	var emitter := GPUParticles3D.new()
	emitter.emitting = false
	emitter.one_shot = spec[12]
	emitter.amount = spec[1]
	emitter.lifetime = spec[2]
	emitter.explosiveness = spec[3]
	emitter.process_material = _build_material(spec, RAMPS[kind])
	ParticleFX.apply(emitter, spec[10])
	add_child(emitter)
	return emitter


func _build_material(spec: Array, colors: Array) -> ParticleProcessMaterial:
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = spec[4]
	material.initial_velocity_min = spec[5]
	material.initial_velocity_max = spec[6]
	material.gravity = Vector3(0.0, spec[7], 0.0)
	material.scale_min = spec[8]
	material.scale_max = spec[9]
	if spec[11] > 0.0:
		material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		material.emission_sphere_radius = spec[11]
	material.color_ramp = ParticleFX.ramp(colors[0], colors[1])
	return material


func _build_flash(emitter: Node3D) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.shadow_enabled = false
	light.visible = false
	emitter.add_child(light)
	return light


func _build_marks(mesh: PrimitiveMesh, tint: Color, copies: int, life: float) -> FadingMarks:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	var marks := FadingMarks.new()
	add_child(marks)
	marks.setup(mesh, copies, life)
	return marks
