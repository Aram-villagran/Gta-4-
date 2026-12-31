extends Resource
## Parte ligera de una celda horneada: todo menos la malla cercana, que va en su propio
## archivo porque es la única que entra y sale de memoria mientras se juega.

@export var mid: ArrayMesh
## Colisión: tramos de 7 con centro, tamaño y giro en coordenadas de mundo.
@export var boxes: PackedFloat32Array
@export var occluder_verts: PackedVector3Array
@export var occluder_indices: PackedInt32Array
## Nombre del prop -> buffer de MultiMesh (12 flotantes por instancia).
@export var props: Dictionary[StringName, PackedFloat32Array]
