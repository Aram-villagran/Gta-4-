extends SceneTree
## Hornea el corredor completo a assets/corridor. Una celda por cuadro, en ventana:
##   godot --path liberty_godot --resolution 640x360 --script res://tools/bake_corridor.gd -- [--rows=-28,25]
## Con --rows solo rehace esas filas, world.res se rehace siempre salvo con --cells-only.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Cells := preload("res://tools/bake_corridor_cells.gd")
const Split := preload("res://tools/bake_corridor_split.gd")
const NearData := preload("res://scripts/corridor/stream/near_data.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Terrain := preload("res://scripts/corridor/ground/terrain_forge.gd")
const Tapete := preload("res://scripts/corridor/ground/tapete.gd")
const Catalog := preload("res://scripts/corridor/props/catalogo.gd")
const Star := preload("res://scripts/corridor/pieces/estrella.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")

const DIR := "res://assets/corridor/"
const COLS := Vector2i(-3, 2)
const ROWS := Vector2i(-28, 25)
const FLOOR_THICK := 4.0
## Ancla fuera del mapa: la estrella nunca se colapsa.
const NEVER := Vector2(1.0e6, 1.0e6)
const NEAR_LIMIT := 45000
const MID_LIMIT := 2500

var _rows := ROWS
var _cells_only := false
var _queue: Array[Vector2i] = []
var _bytes := 0
var _worst := [0, 0]
var _total := [0, 0]
var _started := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rows="):
			var pair := arg.trim_prefix("--rows=").split_floats(",")
			_rows = Vector2i(int(pair[0]), int(pair[1]))
		elif arg == "--cells-only":
			_cells_only = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "cells"))
	for row in range(_rows.x, _rows.y + 1):
		for col in range(COLS.x, COLS.y + 1):
			_queue.append(Vector2i(col, row))
	_started = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	if not _queue.is_empty():
		_bake_cell(_queue.pop_back())
		return false
	if not _cells_only:
		_bake_world()
	print("HORNEADO en %.1f s: %.1f MB escritos, vértices cercanos %d (peor %d), medios %d (peor %d)" % [
		(Time.get_ticks_msec() - _started) / 1000.0, _bytes / 1048576.0, _total[0], _worst[0], _total[1], _worst[1]])
	return true


func _bake_cell(cell: Vector2i) -> void:
	var near := Forge.new()
	Cells.build(near, cell, 0)
	var mid := Forge.new()
	Cells.build(mid, cell, 1)
	_note(cell, 1, mid.vertex_count(), MID_LIMIT)
	var pack := NearData.new()
	var parts := Split.quarters(near, Map.cell_rect(cell).get_center())
	pack.store(parts)
	_note(cell, 0, Split.vertex_count(parts), NEAR_LIMIT)
	_save(pack, "cells/n_%d_%d.res" % [cell.x, cell.y])
	_save(Cells.data(cell, mid.commit()), "cells/c_%d_%d.res" % [cell.x, cell.y])


func _note(cell: Vector2i, lod: int, count: int, limit: int) -> void:
	_total[lod] += count
	_worst[lod] = maxi(_worst[lod], count)
	if count > limit:
		print("EXCESO celda %s lod%d: %d vértices" % [cell, lod, count])


func _save(resource: Resource, file: String) -> void:
	var error := ResourceSaver.save(resource, DIR + file, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("No se pudo guardar %s: %s" % [file, error_string(error)])
		return
	_bytes += FileAccess.get_file_as_bytes(DIR + file).size()


func _bake_world() -> void:
	var out := WorldData.new()
	out.skyline = _skyline()
	var far := Forge.new()
	Terrain.build_far(far)
	out.far = far.commit()
	for i: int in Tapete.tramos().size():
		var casas := Forge.new()
		Tapete.build(casas, Tapete.tramos()[i], i)
		out.tapete.append(casas.commit())
		print("TAPETE %d: %d vértices" % [i, casas.vertex_count()])
	var map := Rect2(-Map.X_LIMIT, ROWS.x * Map.CELL, Map.X_LIMIT * 2.0, (ROWS.y - ROWS.x + 1) * Map.CELL)
	for r: Rect2 in Layout.subtract([map] as Array[Rect2], [Layout.LAKE, Map.CHANNEL] as Array[Rect2]):
		Layout.push_box(out.floor_boxes, r, 0.0, FLOOR_THICK)
	for prop: StringName in Catalog.PROPS:
		for lod in 2:
			var forge := Forge.new()
			Catalog.build(forge, prop, lod)
			if lod == 0:
				out.prop_near[prop] = Split.with_shadow(forge.commit())
			else:
				out.prop_mid[prop] = forge.commit()
	print("MUNDO: lejano %d vértices, piso %d cajas" % [far.vertex_count(), out.floor_boxes.size() / 7])
	_save(out, "world.res")


## Todas las celdas en lod2 en una sola malla. UV2 guarda el centro de la celda para que
## el shader colapse las que el streamer ya dibuja.
func _skyline() -> ArrayMesh:
	var forge := Forge.new()
	var anchors := PackedVector2Array()
	for row in range(ROWS.x, ROWS.y + 1):
		for col in range(COLS.x, COLS.y + 1):
			Cells.build(forge, Vector2i(col, row), 2)
			_fill(anchors, forge.vertex_count(), Map.cell_rect(Vector2i(col, row)).get_center())
	forge.at(Map.SITES[&"estrella"][0], Map.SITES[&"estrella"][1])
	Star.build(forge, 2)
	_fill(anchors, forge.vertex_count(), NEVER)
	var arrays := forge.commit().surface_get_arrays(0)
	arrays[Mesh.ARRAY_TEX_UV2] = anchors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Forge.FORMAT)
	print("HORIZONTE: %d vértices, caja %s" % [forge.vertex_count(), mesh.get_aabb()])
	return mesh


func _fill(anchors: PackedVector2Array, count: int, value: Vector2) -> void:
	var from := anchors.size()
	anchors.resize(count)
	for i in range(from, count):
		anchors[i] = value
