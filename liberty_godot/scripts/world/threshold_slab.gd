extends RefCounted
## Losa de umbral de los locales entrables: un cuerpo estático con colisión de
## caja y una malla de acera bajo la puerta y el tramo de calle inmediato. El
## jugador que se acerca a pie nunca encuentra un hueco: la losa queda en la
## capa 1, la que escanea su máscara de movimiento.

## Capa del jugador (mask 1): la losa se colisiona aunque no escanee nada.
const LAYER := 1


## Crea la losa centrada en `center`, en coordenadas locales de `parent`, con
## una caja de `size`. Devuelve el cuerpo para que el local pueda inspeccionarla.
static func build(parent: Node3D, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "ThresholdSlab"
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.position = center
	parent.add_child(body)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := BoxMesh.new()
	box.size = size
	box.material = PbrMaterials.sidewalk()
	mesh_instance.mesh = box
	body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body
