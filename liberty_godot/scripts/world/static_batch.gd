extends RefCounted
## Agrupa cajas estáticas por material en un MultiMesh: mismo aspecto, unas
## pocas llamadas de dibujo en lugar de una por caja. El cubo de la malla es
## unitario y la escala vive en la transformación de cada instancia, así que
## los materiales triplanar de mundo no cambian de escala de textura.

static var _batches: Dictionary = {}


## Se llama al empezar a construir el distrito; los builders se cargan con
## recarga y los estáticos sobreviven entre ejecuciones del mismo proceso.
static func reset() -> void:
	_batches.clear()


## Registra una caja girada y escalada. Las colisiones se crean aparte, así
## que esto sustituye solo al MeshInstance, nunca al cuerpo físico.
static func add(size: Vector3, position3: Vector3, material: Material,
		rotation3 := Vector3.ZERO) -> void:
	var xform := Transform3D(Basis.from_euler(rotation3).scaled(size), position3)
	if _batches.has(material):
		(_batches[material] as Array).append(xform)
	else:
		_batches[material] = [xform]


## Crea un MultiMeshInstance3D por material registrado y vacía el lote.
static func flush(parent: Node3D, name_prefix := "StaticBatch") -> void:
	var index := 0
	for material in _batches:
		var transforms: Array = _batches[material]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		multimesh.mesh = mesh
		multimesh.instance_count = transforms.size()
		for i in transforms.size():
			multimesh.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.name = "%s_%d" % [name_prefix, index]
		instance.multimesh = multimesh
		parent.add_child(instance)
		index += 1
	_batches.clear()
