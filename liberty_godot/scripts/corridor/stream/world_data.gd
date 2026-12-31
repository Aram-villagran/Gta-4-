extends Resource
## Lo que se dibuja o pisa siempre: horizonte, terreno lejano, piso general y las mallas
## compartidas de los props.

@export var skyline: ArrayMesh
@export var far: ArrayMesh
## Colonias fuera del límite jugable, un tramo por malla.
@export var tapete: Array[ArrayMesh]
## Piso con tope en y = 0 salvo en agua, en pocas cajas enormes: nunca se descarga.
@export var floor_boxes: PackedFloat32Array
@export var prop_near: Dictionary[StringName, ArrayMesh]
@export var prop_mid: Dictionary[StringName, ArrayMesh]
