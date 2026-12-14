extends RefCounted
## Oclusión volumétrica de la cámara: barre una esfera del pivote a la lente con
## cast_motion. La esfera cubre el plano cercano, así que un rayo que pasa a
## milímetros de una esquina ya no deja la lente dentro del muro.
## Forma, consulta y lista de exclusión se crean una vez; cada tick solo se
## mueven transform y motion.

## Radio de la esfera: cubre el plano cercano sin engancharse en marcos anchos.
const RADIUS := 0.28
## Holgura que se resta a la fracción para no dejar la esfera tangente al muro.
const SKIN := 0.05
## Solo geometría sólida del mundo (capa 1); áreas y sensores quedan fuera.
const WORLD_MASK := 1
## Al salir de una esquina el brazo se alarga suave; al chocar se acorta al instante.
const EXTEND_SMOOTH := 6.0

var _shape: SphereShape3D = SphereShape3D.new()
var _query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
var _exclude: Array[RID] = []
var _length: float = -1.0


func _init() -> void:
	_shape.radius = RADIUS
	_query.shape = _shape
	_query.collision_mask = WORLD_MASK
	_query.collide_with_areas = false
	_query.exclude = _exclude


## Sustituye los cuerpos ignorados (jugador, coche actual) sin crear arrays nuevos.
func set_excluded(bodies: Array[Node]) -> void:
	_exclude.clear()
	for body in bodies:
		if body != null and is_instance_valid(body) and body is CollisionObject3D:
			_exclude.append((body as CollisionObject3D).get_rid())
	_query.exclude = _exclude
	_length = -1.0


## Distancia libre del pivote hacia desired (0..|desired - pivot|).
func free_length(space: PhysicsDirectSpaceState3D, pivot: Vector3, desired: Vector3) -> float:
	var motion: Vector3 = desired - pivot
	var full: float = motion.length()
	if space == null or full <= 0.0:
		return full
	_query.transform = Transform3D(Basis.IDENTITY, pivot)
	_query.motion = motion
	var hit: PackedFloat32Array = space.cast_motion(_query)
	if hit.size() >= 2 and hit[0] < 1.0:
		return full * maxf(0.0, hit[0] - SKIN)
	return full


## Longitud suavizada: recorte inmediato, alargue exponencial.
func smoothed(target: float, delta: float) -> float:
	if _length < 0.0 or target < _length:
		_length = target
	else:
		_length = lerpf(_length, target, 1.0 - exp(-EXTEND_SMOOTH * delta))
	return _length
