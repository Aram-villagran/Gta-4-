extends Control
## Retroalimentación de daño del jugador: destello rojo en los bordes de la
## pantalla, arco direccional hacia el atacante y pulso persistente cuando la
## salud baja de 35. Se dibuja por código: sin Timer, sin partículas y sin
## texturas externas (el viñeteado es un gradiente radial procedural).

## Duración del arco direccional, en segundos.
const ARC_TIME := 0.6
## Media apertura del arco respecto a la dirección del golpe, en radianes.
const ARC_SPAN := 0.30
const ARC_SEGMENTS := 16
## Distancia mínima del arco a los bordes de la pantalla, en píxeles.
const ARC_MARGIN := 72.0

## Velocidad de desvanecimiento del destello (1/s).
const FLASH_DECAY := 6.5
## Daño que satura el destello; por debajo crece de forma proporcional.
const FLASH_FULL_DAMAGE := 40.0
const FLASH_MIN := 0.12

const LOW_HEALTH := 35.0
const PULSE_HZ := 1.15
const PULSE_BASE := 0.08
const PULSE_SWING := 0.16

## El impulso empuja al jugador, así que el atacante está en el lado opuesto.
## Se deja como constante para invertirlo con una sola línea si la señal
## player_damaged pasara la dirección hacia el atacante en vez del impulso.
const IMPULSE_TOWARD_PLAYER := true

var _player = null
var _signal_hooked := false
var _vignette: TextureRect = null
var _flash := 0.0
var _arc_screen := Vector2.ZERO
var _arc_time := 0.0
var _time := 0.0
var _last_total_health := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_vignette()


func set_player(player) -> void:
	_player = player
	_last_total_health = -1.0


## Lo llama el HUD al conectar GlobalSignals.player_damaged. Mientras la señal
## no exista, el daño se detecta comparando salud y chaleco entre fotogramas.
func set_signal_hooked(hooked: bool) -> void:
	_signal_hooked = hooked


## Destello y arco para un golpe concreto. `direction` es el impulso recibido.
func show_damage(amount: float, direction: Vector3 = Vector3.ZERO) -> void:
	if amount <= 0.0:
		return
	_flash = maxf(_flash, clampf(amount / FLASH_FULL_DAMAGE, FLASH_MIN, 1.0))
	_arc_screen = _screen_direction(direction)
	if _arc_screen == Vector2.ZERO:
		_arc_time = 0.0
	else:
		_arc_time = ARC_TIME
	queue_redraw()


## Viñeteado rojo: gradiente radial transparente en el centro y opaco en los
## bordes; la opacidad global la fija `_process` según el daño.
func _build_vignette() -> void:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.34, 0.62, 0.84, 1.0])
	ramp.colors = PackedColorArray([
		Color(0.95, 0.06, 0.03, 0.0),
		Color(0.95, 0.06, 0.03, 0.0),
		Color(0.95, 0.08, 0.04, 0.22),
		Color(0.98, 0.10, 0.05, 0.66),
		Color(1.0, 0.18, 0.10, 1.0),
	])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 1.0)
	_vignette = TextureRect.new()
	_vignette.name = "Vignette"
	_vignette.texture = texture
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.anchor_right = 1.0
	_vignette.anchor_bottom = 1.0
	_vignette.offset_right = 0.0
	_vignette.offset_bottom = 0.0
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate = Color(1, 1, 1, 0)
	add_child(_vignette)


func _process(delta: float) -> void:
	_time += delta
	_flash = lerpf(_flash, 0.0, 1.0 - exp(-FLASH_DECAY * delta))
	if _arc_time > 0.0:
		_arc_time = maxf(_arc_time - delta, 0.0)
		queue_redraw()
	if not _signal_hooked:
		_watch_health()
	var level: float = maxf(_flash, _low_health_level())
	if _vignette != null:
		_vignette.modulate.a = clampf(level, 0.0, 1.0)


## Sin la señal player_damaged, la bajada de salud + chaleco dispara el
## destello (sin arco, porque no hay dirección conocida).
func _watch_health() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var total := _read_float("health")
	if total < 0.0:
		return
	total += maxf(_read_float("armor"), 0.0)
	if _last_total_health < 0.0:
		_last_total_health = total
		return
	var lost := _last_total_health - total
	_last_total_health = total
	if lost > 0.5:
		show_damage(lost, Vector3.ZERO)


## Pulso suave y continuo por debajo de 35 de salud: crece según lo baja que esté.
func _low_health_level() -> float:
	if _player == null or not is_instance_valid(_player):
		return 0.0
	var health := _read_float("health")
	if health <= 0.0 or health >= LOW_HEALTH:
		return 0.0
	var falta := clampf((LOW_HEALTH - health) / LOW_HEALTH, 0.0, 1.0)
	var pulso := 0.5 + 0.5 * sin(_time * TAU * PULSE_HZ)
	return falta * (PULSE_BASE + PULSE_SWING * pulso)


func _read_float(property: String) -> float:
	var value = _player.get(property)
	if value is float or value is int:
		return float(value)
	return -1.0


## Dirección en pantalla del atacante: 0 arriba, +x derecha, +y abajo.
func _screen_direction(impulse: Vector3) -> Vector2:
	var toward_attacker: Vector3 = (-impulse) if IMPULSE_TOWARD_PLAYER else impulse
	var flat := Vector3(toward_attacker.x, 0.0, toward_attacker.z)
	if flat.length_squared() < 0.0004:
		return Vector2.ZERO
	flat = flat.normalized()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector2.ZERO
	var forward := -camera.global_basis.z
	var right := camera.global_basis.x
	forward.y = 0.0
	right.y = 0.0
	if forward.length_squared() < 0.0004 or right.length_squared() < 0.0004:
		return Vector2.ZERO
	forward = forward.normalized()
	right = right.normalized()
	var screen := Vector2(flat.dot(right), -flat.dot(forward))
	if screen.length_squared() < 0.0004:
		return Vector2.ZERO
	return screen.normalized()


## Arco que abraza el borde de la pantalla por el lado del atacante, con una
## punta que apunta hacia él. La opacidad se desvanece en 0,6 s.
func _draw() -> void:
	if _arc_time <= 0.0 or _arc_screen == Vector2.ZERO:
		return
	var fade := clampf(_arc_time / ARC_TIME, 0.0, 1.0)
	fade *= fade
	var center := size * 0.5
	var reach := center - Vector2.ONE * ARC_MARGIN
	if reach.x <= 8.0 or reach.y <= 8.0:
		return
	var mid_angle := atan2(_arc_screen.y, _arc_screen.x)
	var points := PackedVector2Array()
	for i in ARC_SEGMENTS + 1:
		var angle := mid_angle + lerpf(-ARC_SPAN, ARC_SPAN, float(i) / float(ARC_SEGMENTS))
		points.append(center + Vector2(cos(angle), sin(angle)) * reach)
	draw_polyline(points, Color(1.0, 0.05, 0.03, 0.25 * fade), 17.0, true)
	draw_polyline(points, Color(1.0, 0.22, 0.16, 0.92 * fade), 5.0, true)
	var mid: Vector2 = points[ARC_SEGMENTS >> 1]
	var side := Vector2(-_arc_screen.y, _arc_screen.x)
	var tip := mid + _arc_screen * 24.0
	var arrow := PackedVector2Array([
		tip,
		mid + side * 11.0 - _arc_screen * 3.0,
		mid - side * 11.0 - _arc_screen * 3.0,
	])
	draw_colored_polygon(arrow, Color(1.0, 0.28, 0.2, 0.95 * fade))
