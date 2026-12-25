extends "res://scripts/world/breakable_prop.gd"
## Farola de las aceras exteriores que se puede derribar. Mide lo mismo que las
## fijas de chunk_builder.gd y se apaga al caer.

const ChunkBuilder := preload("res://scripts/world/chunk_builder.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")
const HEIGHT := ChunkBuilder.LAMP_HEIGHT
const MASS := 90.0
const SENSOR_RADIUS := 1.8

## Mallas compartidas por todas las farolas. La cabeza lleva el material de su ola
## de encendido y la rota lo tapa con el del tejado.
static var _post_mesh: BoxMesh
static var _head_mesh: BoxMesh

var _head: MeshInstance3D = null


func _ready() -> void:
	super()
	mass = MASS
	if _post_mesh == null:
		_post_mesh = _box(Vector3(0.16, HEIGHT, 0.16), ChunkBuilder.roof_material())
		_head_mesh = _box(Vector3(0.55, 0.16, 0.55), null)
	_add_mesh(_post_mesh, HEIGHT * 0.5)
	_head = _add_mesh(_head_mesh, HEIGHT + 0.12)
	var block := CityConfig.chunk_at(global_position)
	_head.set_surface_override_material(0, ChunkBuilder.lamp_head_material(block.x, block.y))
	var shape := BoxShape3D.new()
	shape.size = _post_mesh.size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, HEIGHT * 0.5, 0.0)
	add_child(collision)
	_build_sensor(SENSOR_RADIUS)


func break_off(impulse: Vector3 = Vector3.ZERO) -> void:
	super(impulse)
	_head.material_override = ChunkBuilder.roof_material()


static func _box(size: Vector3, material: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	return mesh


func _add_mesh(mesh: BoxMesh, height: float) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = Vector3(0.0, height, 0.0)
	add_child(instance)
	return instance
