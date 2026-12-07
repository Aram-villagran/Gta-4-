extends RefCounted
## Occluders de caja para el distrito. Los occluders de caja no necesitan
## horneado: se registran al vuelo y solo sirven para occlusion culling, así
## que no dibujan nada ni generan colisiones.

## Añade una caja opaca de oclusión al padre, la posiciona y la rota, y la
## devuelve para que el builder pueda ajustarla después si hace falta.
static func add_box(parent: Node3D, size: Vector3, position3: Vector3,
		rotation3 := Vector3.ZERO) -> OccluderInstance3D:
	var box := BoxOccluder3D.new()
	box.size = size
	var occluder := OccluderInstance3D.new()
	occluder.occluder = box
	occluder.position = position3
	occluder.rotation = rotation3
	parent.add_child(occluder)
	return occluder
