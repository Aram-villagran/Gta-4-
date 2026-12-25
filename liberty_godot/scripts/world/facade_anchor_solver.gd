class_name FacadeAnchorSolver
extends RefCounted
## Sitio de un local en una manzana del streaming, siempre sobre su acera: contra
## la fachada que se levanta ahí o en el patio libre del suroeste. La rejilla es la
## de CityConfig y la cara real del solar, la de FacadeAnchors. Se consulta al
## montar un local, nunca por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")

## Caras de calle con sitio para un local: la -Z del solar 0 y la +Z del solar 1.
const NORTH := -1
const SOUTH := 1


## Punto centrado en el muro de esa cara. `fit` es [contacto, alcance], igual que
## en FacadeAnchors.snap().
static func at_face(block: Vector2i, side: int, fit: Vector2) -> Vector3:
	var lot := FacadeAnchors.LOT_HIGH if side == SOUTH else FacadeAnchors.LOT_LOW
	var curb := CityConfig.block_center(block.x, block.y) + Vector3(
		Building.LOT_OFFSETS[lot].x, CityConfig.SIDEWALK_HEIGHT, side * FacadeAnchors.CURB)
	return FacadeAnchors.snap(curb, fit.x, fit.y)


## Punto del patio que dejan libre los dos solares (x < 2, z > 1), donde el núcleo
## tiene el Pay 'n' Spray y el piso franco.
static func in_yard(block: Vector2i, local: Vector2) -> Vector3:
	return CityConfig.block_center(block.x, block.y) \
		+ Vector3(local.x, CityConfig.SIDEWALK_HEIGHT, local.y)
