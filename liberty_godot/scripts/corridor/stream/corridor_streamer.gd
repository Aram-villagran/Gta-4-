extends Node3D
## Streaming del corredor horneado por tools/bake_corridor.gd. Las mallas medias, cajas y
## props de las 324 celdas caben en memoria y se cargan al arrancar. Solo la malla cercana
## entra y sale, pedida en otro hilo con 2.5 s de ventaja según la velocidad de la cámara.
##   < 220 m: malla cercana con sombras   220 a 1200 m: media sin sombras   más: horizonte

const Map := preload("res://scripts/corridor/corridor_map.gd")
const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")
const NearData := preload("res://scripts/corridor/stream/near_data.gd")
const WorldData := preload("res://scripts/corridor/stream/world_data.gd")
const CollisionRing := preload("res://scripts/corridor/stream/collision_ring.gd")
const PropField := preload("res://scripts/corridor/stream/prop_field.gd")
const Backdrop := preload("res://scripts/corridor/stream/backdrop.gd")

const DIR := "res://assets/corridor/"
const COLS := Map.COL_MAX - Map.COL_MIN + 1
const ROWS := Map.ROW_MAX - Map.ROW_MIN + 1
const NEAR := 220.0
## Se suelta más lejos de lo que se pide para no recargar al ir y venir.
const NEAR_RELEASE := 330.0
const MID := 1200.0
const SOLID := 120.0
const SOLID_RELEASE := 200.0
const LOOKAHEAD := 2.5
## Cada cuadro revisa una parte de la rejilla: la vuelta completa toma 9 cuadros.
const LightFrame := preload("res://scripts/core/light_frame.gd")
const VISITS := COLS * ROWS / 9
## Instancias por celda: la malla cercana viene en cuartos.
const PARTS := 4
## Un salto así en un cuadro es un traslado, no movimiento.
const TELEPORT := 60.0

enum Near { NONE, LOADING, READY }
enum Shown { NOTHING, FAR, CLOSE }

## Dueño de las mallas de props y del horizonte: el RenderingServer solo guarda sus RID.
var _world: WorldData = null
var _cells: Array[CellData] = []
var _mid: Array[RID] = []
var _near: Array[RID] = []
var _occluders: Array[RID] = []
var _props: Array[PropField] = []
var _near_data: Array[NearData] = []
var _paths := PackedStringArray()
var _state := PackedByteArray()
var _shown := PackedByteArray()
var _loading := PackedInt32Array()
var _solid: CollisionRing = null
var _backdrop: Backdrop = null
var _focus := Vector3.ZERO
var _ahead := Vector3.ZERO
var _velocity := Vector3.ZERO
var _cursor := 0
var _ready_count := 0
var _busy := true


func _ready() -> void:
	_world = load(DIR + "world.res")
	_backdrop = Backdrop.new(self, _world)
	_state.resize(COLS * ROWS)
	_shown.resize(COLS * ROWS)
	_near_data.resize(COLS * ROWS)
	for i in COLS * ROWS:
		_add_cell(i)
	_solid = CollisionRing.new(self, _cells, _world.floor_boxes)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	settle_at(player.global_position if player != null else Map.SPAWN)


func _add_cell(i: int) -> void:
	var name_part := "%d_%d.res" % [Map.COL_MIN + i % COLS, Map.ROW_MIN + i / COLS]
	var cell: CellData = load(DIR + "cells/c_" + name_part)
	var scenario := get_world_3d().scenario
	_cells.append(cell)
	_paths.append(DIR + "cells/n_" + name_part)
	_mid.append(_instance(cell.mid.get_rid(), false))
	for k in PARTS:
		_near.append(_instance(RID(), true))
	_props.append(PropField.new(cell, _world, scenario))
	if cell.occluder_verts.is_empty():
		return
	var occluder := RenderingServer.occluder_create()
	RenderingServer.occluder_set_mesh(occluder, cell.occluder_verts, cell.occluder_indices)
	_occluders.append(occluder)
	_occluders.append(RenderingServer.instance_create2(occluder, scenario))


func _instance(base: RID, shadows: bool) -> RID:
	var out := RenderingServer.instance_create2(base, get_world_3d().scenario)
	RenderingServer.instance_geometry_set_material_override(out, WorldMaterial.shared().get_rid())
	RenderingServer.instance_geometry_set_cast_shadows_setting(out,
		RenderingServer.SHADOW_CASTING_SETTING_ON if shadows else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_set_visible(out, false)
	return out


func _process(delta: float) -> void:
	_backdrop.sync()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var here := camera.global_position
	var moved := here - _focus
	_focus = here
	if moved.length_squared() > TELEPORT * TELEPORT:
		settle_at(here)
		return
	_velocity = _velocity.lerp(moved / maxf(delta, 0.001), 1.0 - exp(-4.0 * delta))
	_ahead = here + _velocity * LOOKAHEAD
	if not LightFrame.now():
		return
	for n in VISITS:
		_visit(_cursor)
		_cursor = (_cursor + 1) % (COLS * ROWS)
	_poll()
	_busy = _solid.step() or not _loading.is_empty()


## Distancia en planta de un punto al rectángulo de la celda.
func _distance(i: int, p: Vector3) -> float:
	var x := maxf(absf(p.x - (Map.COL_MIN + i % COLS + 0.5) * Map.CELL) - Map.CELL * 0.5, 0.0)
	var z := maxf(absf(p.z - (Map.ROW_MIN + i / COLS + 0.5) * Map.CELL) - Map.CELL * 0.5, 0.0)
	return sqrt(x * x + z * z)


func _visit(i: int) -> void:
	var now := _distance(i, _focus)
	var soon := minf(now, _distance(i, _ahead))
	if soon < NEAR and _state[i] == Near.NONE:
		if ResourceLoader.load_threaded_request(_paths[i], "Resource") == OK:
			_state[i] = Near.LOADING
			_loading.append(i)
	elif soon > NEAR_RELEASE and _state[i] == Near.READY:
		_release(i)
	if soon < SOLID:
		_solid.want(i)
	elif soon > SOLID_RELEASE:
		_solid.drop(i)
	_show(i, now)


func _show(i: int, now: float) -> void:
	var near := now < NEAR and _state[i] == Near.READY
	var shown := Shown.CLOSE if near else (Shown.FAR if now < MID else Shown.NOTHING)
	_props[i].update(now)
	if shown == _shown[i]:
		return
	_shown[i] = shown
	RenderingServer.instance_set_visible(_mid[i], shown == Shown.FAR)
	for k in PARTS:
		RenderingServer.instance_set_visible(_near[i * PARTS + k], near)


## Recoge a lo mucho una malla por cuadro: la subida a la GPU ya la hizo el hilo de carga.
func _poll() -> void:
	for k in _loading.size():
		var i := _loading[k]
		var status := ResourceLoader.load_threaded_get_status(_paths[i])
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_loading.remove_at(k)
		_accept(i, ResourceLoader.load_threaded_get(_paths[i]) as NearData)
		return


func _accept(i: int, data: NearData) -> void:
	if data == null:
		push_error("Celda sin malla cercana: " + _paths[i])
		return
	_near_data[i] = data
	for k in data.parts.size():
		RenderingServer.instance_set_base(_near[i * PARTS + k], data.parts[k].get_rid())
	_state[i] = Near.READY
	_ready_count += 1
	_show(i, _distance(i, _focus))


func _release(i: int) -> void:
	for k in PARTS:
		RenderingServer.instance_set_base(_near[i * PARTS + k], RID())
	_near_data[i] = null
	_state[i] = Near.NONE
	_ready_count -= 1


## Deja listo de inmediato el entorno de un punto: arranque, carga de partida, traslados.
func settle_at(point: Vector3) -> void:
	_focus = point
	_ahead = point
	_velocity = Vector3.ZERO
	for i in COLS * ROWS:
		_visit(i)
	ensure_ground(point)
	while not _loading.is_empty():
		var i := _loading[_loading.size() - 1]
		_loading.remove_at(_loading.size() - 1)
		_accept(i, ResourceLoader.load_threaded_get(_paths[i]) as NearData)
	_busy = false


## Colisión síncrona de las celdas a menos de 60 m del punto. Al volver, un cuerpo puede
## aparecer ahí sin atravesar banquetas ni edificios.
func ensure_ground(point: Vector3) -> void:
	# Primero se sueltan las lejanas: los cuerpos del anillo son contados.
	for i in COLS * ROWS:
		if minf(_distance(i, point), _distance(i, _focus)) > SOLID_RELEASE:
			_solid.drop(i)
	for i in COLS * ROWS:
		if _distance(i, point) < 60.0:
			_solid.finish(i)


func has_ground(point: Vector3) -> bool:
	var cell := Map.cell_at(point.x, point.z)
	return _solid.is_ready(_index(cell.x, cell.y))


func is_settled() -> bool:
	return not _busy


func loaded_chunk_count() -> int:
	return _ready_count


func has_chunk(col: int, row: int) -> bool:
	if col < Map.COL_MIN or col > Map.COL_MAX or row < Map.ROW_MIN or row > Map.ROW_MAX:
		return false
	return _state[_index(col, row)] == Near.READY


func center_chunk() -> Vector2i:
	return Map.cell_at(_focus.x, _focus.z)


func _index(col: int, row: int) -> int:
	return (row - Map.ROW_MIN) * COLS + col - Map.COL_MIN


func _exit_tree() -> void:
	for i in _loading:
		ResourceLoader.load_threaded_get(_paths[i])
	_loading.clear()
	for list: Array[RID] in [_near, _mid, _occluders]:
		for rid in list:
			RenderingServer.free_rid(rid)
		list.clear()
	for field in _props:
		field.free_all()
	_solid.free_all()
	_backdrop.free_all()
	_near_data.clear()
