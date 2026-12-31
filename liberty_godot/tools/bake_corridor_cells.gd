extends RefCounted
## Auxiliar de bake_corridor.gd: junta calles, terreno, agua, lotes, señales y piezas de
## una celda, y deja sus cajas, oclusores y props listos para el streamer.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Road := preload("res://scripts/corridor/ground/road_forge.gd")
const Terrain := preload("res://scripts/corridor/ground/terrain_forge.gd")
const Water := preload("res://scripts/corridor/ground/water_forge.gd")
const Lots := preload("res://scripts/corridor/lots/lot_forge.gd")
const Open := preload("res://scripts/corridor/ground/explanadas.gd")
const Signs := preload("res://scripts/corridor/pieces/senales.gd")
const Frontera := preload("res://scripts/corridor/ground/frontera.gd")
const Tranvia := preload("res://scripts/corridor/ground/tranvia_calle.gd")
const I10 := preload("res://scripts/corridor/ground/i10.gd")
const Plazas := preload("res://scripts/corridor/ground/ep_plazas.gd")
const Props := preload("res://scripts/corridor/props/prop_layout.gd")
const Armas := preload("res://scripts/corridor/pieces/plaza_armas.gd")
const Jacinto := preload("res://scripts/corridor/pieces/san_jacinto.gd")
const CellData := preload("res://scripts/corridor/stream/cell_data.gd")

const PIECES := "res://scripts/corridor/pieces/%s.gd"
## Sitio -> archivo, función de malla y función de cajas cuando no se llaman igual.
const ALIAS: Dictionary[StringName, Array] = {
	&"caseta_sacramento": ["caseta", &"build", &"build_boxes"],
	&"aduana_mexico": ["aduana", &"build_mexico", &"build_mexico_boxes"],
	&"aduana_cbp": ["aduana", &"build_cbp", &"build_cbp_boxes"],
	&"puente_paso_del_norte": ["puente", &"build", &"build_boxes"],
	&"puente_cordova": ["puente", &"build", &"build_boxes"],
	&"ep_cortez": ["ep_torres", &"cortez", &"cortez_boxes"],
	&"ep_bassett": ["ep_torres", &"bassett", &"bassett_boxes"],
	&"ep_campus_norte": ["ep_campus", &"build_norte", &"norte_boxes"],
}
## Van aparte (estrella) o ya las dibuja el terreno lejano (cerro grande).
const SKIP: Array[StringName] = [&"estrella", &"cerro_grande"]
## Un edificio tapa la vista si pasa de esta altura y de este frente.
const OCC_HEIGHT := 4.3
const OCC_SIDE := 7.0
const OCC_INSET := 0.35
const OCC_MAX := 28
const BOX_FACES: Array[int] = [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]


static func build(forge: Forge, cell: Vector2i, lod: int) -> void:
	for source: GDScript in [Road, Terrain, Water, Open, Frontera, Tranvia, I10, Plazas, Lots, Signs]:
		forge.xf = Transform3D.IDENTITY
		source.call(&"build_cell", forge, cell, lod)
	for site: StringName in sites_in(cell):
		var info := _info(site)
		# En forja propia: varias piezas llaman a at() y pisarían la colocación de la celda.
		var piece := Forge.new()
		(load(PIECES % info[0]) as GDScript).call(info[1], piece, lod)
		forge.append(piece, Transform3D(Basis(Vector3.UP, Map.SITES[site][1]), Map.SITES[site][0]))
	forge.xf = Transform3D.IDENTITY


static func sites_in(cell: Vector2i) -> Array[StringName]:
	var out: Array[StringName] = []
	for site: StringName in Map.SITES:
		if site not in SKIP and Map.cell_at(Map.SITES[site][0].x, Map.SITES[site][0].z) == cell:
			out.append(site)
	return out


static func _info(site: StringName) -> Array:
	return ALIAS.get(site, [String(site), &"build", &"build_boxes"])


static func data(cell: Vector2i, mid: ArrayMesh) -> CellData:
	var out := CellData.new()
	out.mid = mid
	var lots := Lots.boxes_cell(cell)
	for source: GDScript in [Road, Terrain, Water, Open, Frontera, Tranvia, I10, Plazas, Signs]:
		out.boxes.append_array(source.call(&"boxes_cell", cell))
	out.boxes.append_array(lots)
	for site: StringName in sites_in(cell):
		var info := _info(site)
		var local: PackedFloat32Array = (load(PIECES % info[0]) as GDScript).call(info[2])
		out.boxes.append_array(_placed(local, Map.SITES[site][0], Map.SITES[site][1]))
	_occluders(out, lots)
	_props(out, cell)
	return out


static func _placed(local: PackedFloat32Array, origin: Vector3, yaw: float) -> PackedFloat32Array:
	var out := local.duplicate()
	for i: int in range(0, local.size(), 7):
		var p := origin + Vector3(local[i], local[i + 1], local[i + 2]).rotated(Vector3.UP, yaw)
		out[i] = p.x
		out[i + 1] = p.y
		out[i + 2] = p.z
		out[i + 6] = local[i + 6] + yaw
	return out


## Los edificios más voluminosos de la celda, metidos un poco para no tapar su propia fachada.
static func _occluders(out: CellData, lots: PackedFloat32Array) -> void:
	var picked: Array[Array] = []
	for i: int in range(0, lots.size(), 7):
		var size := Vector3(lots[i + 3], lots[i + 4], lots[i + 5])
		if size.y >= OCC_HEIGHT and minf(size.x, size.z) >= OCC_SIDE:
			picked.append([size.y * maxf(size.x, size.z), i])
	picked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for entry: Array in picked.slice(0, OCC_MAX):
		var i: int = entry[1]
		var base := out.occluder_verts.size()
		var half := Vector3(lots[i + 3], lots[i + 4], lots[i + 5]) * 0.5 - Vector3.ONE * OCC_INSET
		var xf := Transform3D(Basis(Vector3.UP, lots[i + 6]), Vector3(lots[i], lots[i + 1], lots[i + 2]))
		for k: int in 8:
			out.occluder_verts.append(xf * (half * Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)))
		for face: int in BOX_FACES:
			out.occluder_indices.append(base + face)


static func _props(out: CellData, cell: Vector2i) -> void:
	var source := Props.placements(cell)
	for prop: StringName in source:
		var raw := source[prop]
		var buffer := PackedFloat32Array()
		for i: int in range(0, raw.size(), 5):
			var y := _plaza_height(prop, raw[i], raw[i + 1], raw[i + 2])
			var b := Basis(Vector3.UP, raw[i + 3]).scaled(Vector3.ONE * raw[i + 4])
			buffer.append_array([b.x.x, b.y.x, b.z.x, raw[i], b.x.y, b.y.y, b.z.y, y, b.x.z, b.y.z, b.z.z, raw[i + 2]])
		out.props[prop] = buffer


## prop_layout pone el mobiliario de las plazas a la altura de la banqueta. El piso de la
## plaza va 2 cm arriba, y en Plaza de Armas las palmas y 16 faroles nacen en jardinera.
static func _plaza_height(prop: StringName, x: float, y: float, z: float) -> float:
	for key: StringName in [&"farol", &"palma", &"banca", &"arbol"]:
		if Props.ANCLAS[key] != prop:
			continue
		if _anchor_index(Armas.anchors(), key, x, z, Map.SITES[&"plaza_armas"][0]) >= 0:
			var bed := key == &"palma" or (key == &"farol"
					and _anchor_index(Armas.anchors(), key, x, z, Map.SITES[&"plaza_armas"][0]) < 16)
			return 0.35 if bed else 0.17
		if _anchor_index(Jacinto.anchors(), key, x, z, Map.SITES[&"san_jacinto"][0]) >= 0:
			return 0.17
	return y


static func _anchor_index(anchors: Dictionary, key: StringName, x: float, z: float, origin: Vector3) -> int:
	if absf(x - origin.x) > 80.0 or absf(z - origin.z) > 80.0:
		return -1
	var list: PackedFloat32Array = anchors.get(key, PackedFloat32Array())
	for i: int in range(0, list.size(), 3):
		if absf(origin.x + list[i] - x) < 0.05 and absf(origin.z + list[i + 1] - z) < 0.05:
			return i / 3
	return -1
