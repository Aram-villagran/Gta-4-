extends RefCounted
## Vialidad completa de una celda de 250 × 250 m. Cada punto del suelo lo cubre una sola
## superficie: calles y cruceros, manzanas y camellones, y lo que sobra es desierto plano.
## El relieve lo pone `terrain_forge.gd` y el agua `water_forge.gd` en las zonas que
## `road_layout.gd` les reserva.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Surface := preload("res://scripts/corridor/ground/road_surface.gd")
const Paint := preload("res://scripts/corridor/ground/road_paint.gd")
const Figures := preload("res://scripts/corridor/ground/road_blocks.gd")
const Barriers := preload("res://scripts/corridor/ground/road_barriers.gd")


static func build_cell(forge: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	forge.xf = Transform3D.IDENTITY
	Surface.build(forge, area, lod)
	Figures.build(forge, area, lod)
	_desert(forge, area)
	if lod < 2:
		Barriers.build(forge, area, lod)
	if lod == 0:
		Paint.build(forge, area)
	forge.ambient(1.0, 1.0)


## Banquetas, camellones, barreras y defensas. El piso general va en `water_forge.floor_boxes`.
static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var area := Map.cell_rect(cell)
	var out := Figures.boxes(area)
	out.append_array(Barriers.boxes(area))
	return out


static func _desert(forge: Forge, area: Rect2) -> void:
	var taken: Array[Rect2] = [Layout.RING, Layout.LAKE, Map.CHANNEL, Layout.STOP_PAD]
	taken.append(Layout.TOLL_PAD.grow_individual(0.0, Layout.TOLL_TAPER, 0.0, Layout.TOLL_TAPER))
	taken.append_array(Layout.STOP_ACCESS)
	taken.append_array(Layout.wild(area))
	for road: Array in Map.ROADS:
		taken.append(Map.road_rect(road))
	for crossing: Dictionary in Layout.junctions(area):
		taken.append(crossing["rect"])
	for block: Dictionary in Blocks.all():
		taken.append(block["curb"])
	forge.paint(Forge.Layer.SAND, Layout.SAND_TINT, Forge.Mode.TERRAIN).ambient(1.0, 1.0)
	for r: Rect2 in Layout.subtract([area] as Array[Rect2], Layout.clipped(taken, area)):
		Surface.floor_quad(forge, r)
