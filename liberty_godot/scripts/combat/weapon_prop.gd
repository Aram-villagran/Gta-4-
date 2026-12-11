extends Node3D
## Arma visible en la mano derecha: tres mallas ligeras (pistola, rifle y
## lanzacohetes) colgadas del hueso hand_r del esqueleto Quaternius. El
## WeaponSystem lo crea como hijo suyo y aquí se busca el rig de forma
## perezosa, porque en el primer fotograma puede no existir todavía.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")

## Medido en headless con el rig del jugador: en reposo el +Y de hand_r sigue
## el antebrazo y los dedos (producto escalar 0,998); con el clip
## Pistol_Aim_Neutral ese +Y apunta al frente (-0,961 en Z) y el +Z del hueso
## queda vertical (0,961 en Y). El cañón de las mallas va por el -Z del pivote
## y su arriba por +Y, así que la base gira los ejes del hueso a [X, +Z, -Y].
const BONE_ROT := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
## La muñeca está en el origen del hueso y la palma, 6 cm hacia los dedos.
const BONE_OFFSET := Vector3(0.0, 0.06, 0.0)
## El arma levanta el cañón más que la vista con el retroceso (oscilador 2.º orden).
const RECOIL_PROP_GAIN := 1.8
## Rifle, escopeta y francotirador comparten la malla larga.
const RIFLE_INDICES: Array[int] = [
	WeaponDefs.RIFLE, WeaponDefs.SHOTGUN, WeaponDefs.SNIPER,
]

var _player: Node3D = null
var _weapons: Node = null
var _skeleton: Skeleton3D = null
var _attachment: BoneAttachment3D = null
var _pivot: Node3D = null
var _groups: Array[Node3D] = []
var _metal: StandardMaterial3D
var _polymer: StandardMaterial3D
var _detail: StandardMaterial3D
var _camera: Node = null
var _aim_pitch := 0.0


func _ready() -> void:
	_metal = _material(Color(0.09, 0.10, 0.12), 0.35, 0.85)
	_polymer = _material(Color(0.30, 0.19, 0.10), 0.70, 0.0)
	_detail = _material(Color(0.56, 0.57, 0.60), 0.25, 0.95)
	_pivot = Node3D.new()
	_pivot.name = "WeaponPivot"
	_pivot.transform = Transform3D(BONE_ROT, BONE_OFFSET)
	_groups = [_build_pistol(), _build_rifle(), _build_launcher()]
	for group in _groups:
		_pivot.add_child(group)


func _process(delta: float) -> void:
	if not _attach():
		return
	var armed := _weapons == null or not _weapons.has_method("is_armed") \
		or bool(_weapons.call("is_armed"))
	var group := _group_for(_current_index()) if armed else null
	for node in _groups:
		node.visible = node == group
	_pivot.visible = group != null
	_update_aim_pitch(delta)


## Elevación procedural del arma según el pitch de la cámara: sube y baja con
## la vista sin tocar el rig, en O(1) y sin asignaciones.
func _update_aim_pitch(delta: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = get_tree().get_first_node_in_group("camera")
	var target := 0.0
	if _camera != null and _camera.has_method("pitch_degrees"):
		target = clampf(float(_camera.call("pitch_degrees")) * 0.012, -0.9, 0.9)
	_aim_pitch = lerpf(_aim_pitch, target, 1.0 - exp(-11.0 * delta))
	var kick := float(_camera.call("recoil_pitch")) if _camera != null and _camera.has_method("recoil_pitch") else 0.0
	_pivot.transform = Transform3D(Basis(Vector3.RIGHT, _aim_pitch + kick * RECOIL_PROP_GAIN) * BONE_ROT,
		BONE_OFFSET)


## Cuelga el pivote del hueso hand_r. Idempotente: si ya está enganchado no
## hace nada, y si el esqueleto cambia vuelve a engancharlo en el siguiente.
func _attach() -> bool:
	if _attachment != null and is_instance_valid(_attachment):
		return true
	_attachment = null
	_player = _resolve_player()
	if _player == null:
		return false
	_weapons = _find_weapons()
	_skeleton = _player.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton == null:
		return false
	_attachment = BoneAttachment3D.new()
	_attachment.name = "WeaponBone"
	_skeleton.add_child(_attachment)
	_attachment.bone_name = "hand_r"
	_attachment.add_child(_pivot)
	return true


## El prop cuelga del WeaponSystem, hijo del Player; sirve cualquiera de los dos.
func _resolve_player() -> Node3D:
	var node := get_parent()
	while node != null:
		if node.is_in_group("player"):
			return node as Node3D
		node = node.get_parent()
	return get_tree().get_first_node_in_group("player") as Node3D


func _find_weapons() -> Node:
	var node := get_parent()
	if node != null and node.has_method("current_index"):
		return node
	return _player.get_node_or_null("WeaponSystem") if _player != null else null


func _current_index() -> int:
	if _weapons != null and _weapons.has_method("current_index"):
		return int(_weapons.call("current_index"))
	return WeaponDefs.PISTOL


## Índice de arma → malla: granadas, molotov y pulso dejan la mano vacía.
func _group_for(index: int) -> Node3D:
	if index == WeaponDefs.PISTOL:
		return _groups[0]
	if index in RIFLE_INDICES:
		return _groups[1]
	if index == WeaponDefs.ROCKET:
		return _groups[2]
	return null


## Al salir del árbol libera el enganche que vive bajo el esqueleto ajeno.
func _exit_tree() -> void:
	if is_instance_valid(_attachment):
		_attachment.queue_free()
	elif is_instance_valid(_pivot) and _pivot.get_parent() == null:
		_pivot.free()
	_attachment = null
	_skeleton = null
	_player = null
	_pivot = null
	_groups.clear()


func _build_pistol() -> Node3D:
	var gun := Node3D.new()
	gun.name = "MallaPistola"
	_box(gun, Vector3(0.038, 0.05, 0.22), Vector3(0, 0.025, -0.07), _metal)
	_box(gun, Vector3(0.032, 0.09, 0.055), Vector3(0, -0.04, 0.02), _polymer)
	_box(gun, Vector3(0.014, 0.016, 0.04), Vector3(0, 0.058, -0.17), _detail)
	_tube(gun, 0.011, 0.011, 0.07, Vector3(0, 0.025, -0.21), _detail)
	return gun


func _build_rifle() -> Node3D:
	var gun := Node3D.new()
	gun.name = "MallaRifle"
	_box(gun, Vector3(0.05, 0.09, 0.26), Vector3(0, 0.005, 0.20), _polymer)
	_box(gun, Vector3(0.058, 0.10, 0.34), Vector3(0, 0.02, -0.05), _metal)
	_box(gun, Vector3(0.04, 0.12, 0.07), Vector3(0, -0.075, 0.02), _metal)
	_box(gun, Vector3(0.034, 0.09, 0.055), Vector3(0, -0.075, 0.13), _polymer)
	_box(gun, Vector3(0.04, 0.055, 0.20), Vector3(0, 0.03, -0.32), _polymer)
	_tube(gun, 0.013, 0.013, 0.34, Vector3(0, 0.045, -0.44), _metal)
	_box(gun, Vector3(0.012, 0.03, 0.03), Vector3(0, 0.085, -0.20), _detail)
	return gun


func _build_launcher() -> Node3D:
	var gun := Node3D.new()
	gun.name = "MallaLanzacohetes"
	_tube(gun, 0.05, 0.05, 0.85, Vector3(0, 0.03, -0.20), _metal)
	_tube(gun, 0.078, 0.052, 0.12, Vector3(0, 0.03, -0.69), _metal)
	_box(gun, Vector3(0.035, 0.10, 0.05), Vector3(0, -0.07, -0.03), _polymer)
	_box(gun, Vector3(0.03, 0.05, 0.16), Vector3(0, 0.10, -0.05), _polymer)
	_box(gun, Vector3(0.055, 0.07, 0.04), Vector3(0, 0.03, 0.23), _detail)
	_box(gun, Vector3(0.02, 0.035, 0.10), Vector3(0.055, 0.03, -0.48), _detail)
	return gun


func _part(parent: Node3D, mesh: Mesh, pos: Vector3,
		rot := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation_degrees = rot
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, pos: Vector3,
		material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	return _part(parent, mesh, pos)


## Cilindro tumbado: su eje +Y local queda sobre el eje del cañón (-Z).
func _tube(parent: Node3D, top: float, bottom: float, height: float,
		pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.material = material
	return _part(parent, mesh, pos, Vector3(90, 0, 0))


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat
