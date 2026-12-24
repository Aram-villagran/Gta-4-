class_name OuterPortalRegistry
extends RefCounted
## Interfono de las manzanas del streaming. chunk_builder.gd ya dibuja el portal en
## la cara norte de las que tienen acceso, pero nadie respondía: aquí se les cuelga
## el mismo FacadeAccess del núcleo, sin hoja propia para no repetir la puerta.
## Vive en el nodo de la manzana, así que se carga y se libera con ella.

const Economy := preload("res://scripts/world/district_economy_solver.gd")
const FacadeAccess := preload("res://scripts/world/facade_access.gd")
const Solver := preload("res://scripts/world/facade_anchor_solver.gd")

const NODE_NAME := "FacadeAccess"
## Centro del portal dibujado: 6 cm por delante del muro y 1,05 m sobre la acera.
const PORTAL_FIT := Vector2(0.06, 0.06)
const PORTAL_HEIGHT := 1.05


## Se llama al levantar una manzana. Si ya trae su interfono, no pone otro.
static func attach(chunk: Node3D, block: Vector2i) -> void:
	if not Economy.has_access(block.x, block.y) or chunk.has_node(NODE_NAME):
		return
	var access := FacadeAccess.new()
	access.name = NODE_NAME
	access.position = Solver.at_face(block, Solver.NORTH, PORTAL_FIT) \
		+ Vector3.UP * PORTAL_HEIGHT
	chunk.add_child(access)
	access.setup(Economy.access_kind(block.x, block.y), 0.0, false)
