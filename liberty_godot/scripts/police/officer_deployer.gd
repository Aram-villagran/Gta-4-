extends RefCounted
## Despliegue escalonado de oficiales a pie: uno por tick de física.
## El _ready de cada oficial (rig, modelo y animación) cuesta ~6 ms; crear los
## dos en el mismo cuadro sumaba ~12 ms de golpe.

const OFFICER_SCENE := preload("res://scenes/police/police_officer.tscn")
## Desplazamiento lateral de cada oficial respecto a la patrulla.
const SIDE_OFFSETS: Array[float] = [-1.8, 1.8]


## Baja el oficial `slot` junto a la patrulla y deja el siguiente para el
## próximo tick. Si la patrulla desaparece entretanto, no baja nadie más.
static func deploy(patrol: Node3D, target, slot: int = 0) -> void:
	if slot >= SIDE_OFFSETS.size() or not is_instance_valid(patrol) or not patrol.is_inside_tree():
		return
	var officer := spawn_at(patrol.get_parent(), target, Vector3.ZERO)
	var offset := patrol.global_transform.basis * Vector3(SIDE_OFFSETS[slot], 0.3, 0.0)
	officer.global_position = patrol.global_position + offset
	if slot + 1 < SIDE_OFFSETS.size():
		patrol.get_tree().physics_frame.connect(
			func() -> void: deploy(patrol, target, slot + 1), CONNECT_ONE_SHOT)


## Crea un oficial bajo parent en local_position con el objetivo ya fijado:
## se añade al árbol después, así solo dispara una vez dentro.
static func spawn_at(parent: Node, target, local_position: Vector3,
		officer_name := "") -> Node3D:
	var officer: Node3D = OFFICER_SCENE.instantiate()
	if not officer_name.is_empty():
		officer.name = officer_name
	officer.position = local_position
	if target != null and officer.has_method("set_player_target"):
		officer.set_player_target(target)
	parent.add_child(officer)
	return officer
