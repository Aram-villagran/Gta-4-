extends Node3D
## Agacharse con Ctrl: transición de 0,25 s, 45 % de la velocidad de caminar,
## sin correr y sin poder levantarse si hay un techo bajo. C sigue siendo la
## cobertura de player_controller; este estado es independiente.

const FRACCION_VELOCIDAD := 0.45
const ALTURA_AGACHADO := 0.5
## Rapidez del suavizado: llega al 95 % en 0,25 s.
const RITMO := 12.0
const AVISO_SEGUNDOS := 1.4
const MASCARA := 1

var _jugador: CharacterBody3D
var _visual: Node3D
var _velocidad_caminar := 5.5
var _base_visual_y := 0.0
var _agachado := false
var _blend := 0.0
var _shape: ShapeCast3D
var _aviso: Label3D
var _aviso_t := 0.0


func setup(jugador: CharacterBody3D, visual: Node3D, velocidad_caminar := 5.5) -> void:
	_jugador = jugador
	_visual = visual
	_velocidad_caminar = velocidad_caminar
	if _visual != null:
		_base_visual_y = _visual.position.y
	_shape = ShapeCast3D.new()
	var esfera := SphereShape3D.new()
	esfera.radius = 0.32
	_shape.shape = esfera
	_shape.position = Vector3(0.0, 1.72, 0.0)
	_shape.target_position = Vector3(0.0, 0.02, 0.0)
	_shape.collision_mask = MASCARA
	_shape.collide_with_areas = false
	add_child(_shape)
	_shape.add_exception(_jugador)
	_aviso = Label3D.new()
	_aviso.text = "Sin espacio para levantarse"
	_aviso.font_size = 40
	_aviso.pixel_size = 0.0035
	_aviso.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_aviso.position = Vector3(0.0, 2.05, 0.0)
	_aviso.modulate = Color(1.0, 0.82, 0.35)
	_aviso.visible = false
	add_child(_aviso)


func toggle() -> void:
	if _jugador == null:
		return
	if _agachado and not _puede_levantarse():
		_mostrar_aviso()
		return
	_agachado = not _agachado
	_rig("set_crouched", _agachado)
	_rig("play_state", "crouch" if _agachado else "idle")


func crouching() -> bool:
	return _agachado


## Velocidad objetivo agachado: 45 % de la de caminar, y nunca la de correr.
func speed() -> float:
	return _velocidad_caminar * FRACCION_VELOCIDAD


func notice_visible() -> bool:
	return _aviso != null and _aviso.visible


func _physics_process(delta: float) -> void:
	_blend = lerpf(_blend, 1.0 if _agachado else 0.0, 1.0 - exp(-RITMO * delta))
	_aplicar_altura()
	if _aviso_t > 0.0:
		_aviso_t -= delta
		if _aviso_t <= 0.0:
			_aviso.visible = false


## La cobertura de C manda sobre la malla; si está activa, no se toca la altura.
func _aplicar_altura() -> void:
	if _visual == null or not is_instance_valid(_visual):
		return
	if _jugador != null and bool(_jugador.get("_crouched")):
		return
	_visual.position.y = _base_visual_y - ALTURA_AGACHADO * _blend


func _puede_levantarse() -> bool:
	if _shape == null or not is_inside_tree():
		return true
	_shape.force_shapecast_update()
	return not _shape.is_colliding()


func _mostrar_aviso() -> void:
	_aviso_t = AVISO_SEGUNDOS
	_aviso.visible = true


func _rig(metodo: String, valor) -> void:
	if _visual != null and is_instance_valid(_visual) and _visual.has_method(metodo):
		_visual.call(metodo, valor)
