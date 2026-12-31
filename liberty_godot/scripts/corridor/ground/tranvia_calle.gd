extends RefCounted
## Tranvía histórico sobre el camellón de El Paso Street: vía embebida, catenaria y dos
## coches detenidos en sus paradas. En los cruces los rieles quedan a ras del pavimento.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Vias := preload("res://scripts/corridor/pieces/ep_vias.gd")

const Z0 := -6085.0
const Z1 := -5020.0
const COCHES: Array[Array] = [[-5215.0, Color(0.16, 0.42, 0.34)], [-5825.0, Color(0.62, 0.22, 0.16)]]


## Verdadero junto al camellón que ocupa la vía: ahí el alumbrado pasa a las banquetas.
static func ocupa(x: float, z: float) -> bool:
	return absf(x) < 13.0 and z > Z0 and z < Z1


static func _tramo(area: Rect2) -> Vector2:
	if not area.has_point(Vector2(0.0, area.get_center().y)):
		return Vector2.ZERO
	return Vector2(maxf(area.position.y, Z0), minf(area.end.y, Z1))


static func build_cell(f: Forge, cell: Vector2i, lod: int) -> void:
	var t := _tramo(Map.cell_rect(cell))
	if t.y <= t.x or lod == 2:
		return
	f.xf = Transform3D.IDENTITY
	if lod == 0:
		var hasta := t.x
		for cuerpo: Vector2 in _camellones(t):
			Vias.via_calle(f, 0.0, hasta, cuerpo.x, 0.014)
			Vias.via_calle(f, 0.0, cuerpo.x, cuerpo.y, Map.CURB + 0.03)
			Vias.catenaria(f, 0.0, cuerpo.x, cuerpo.y)
			hasta = cuerpo.y
		Vias.via_calle(f, 0.0, hasta, t.y, 0.014)
	for coche: Array in COCHES:
		if coche[0] >= t.x and coche[0] < t.y:
			Vias.tranvia(f, Vector3(0.0, Map.CURB, coche[0]), coche[1], lod)


static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var t := _tramo(Map.cell_rect(cell))
	for coche: Array in COCHES:
		if coche[0] >= t.x and coche[0] < t.y:
			Layout.push_box(out, Rect2(-1.3, coche[0] - 7.0, 2.6, 14.0), 3.3, 3.4)
	return out


static func _camellones(t: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in Map.ROADS.size():
		if Map.ROADS[i][5] != "El Paso Street":
			continue
		for span: PackedFloat32Array in Layout.spans(i):
			var b := Layout.body(span)
			b = Vector2(maxf(b.x, t.x), minf(b.y, t.y))
			if b.y - b.x > 4.0:
				out.append(b)
	out.sort()
	return out
