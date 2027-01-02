extends RefCounted
## Predios abiertos del centro de El Paso: estacionamientos detrás de los monumentos y
## jardineras arboladas frente a sus fachadas, para que ninguna manzana quede en losa pelona.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")

const CAJON := 2.8
const HONDO := 5.2
const PASILLO := 7.0
const MARGEN := 2.2
const PISO := Map.CURB + 0.03
const BORDE := 0.42
const AUTOS: Array[StringName] = [&"auto_sedan", &"auto_camioneta", &"auto_van", &"auto_sedan"]
const LOTES: Array[Rect2] = [
	Rect2(14.0, -5590.0, 76.0, 40.0), Rect2(-90.0, -5590.0, 76.0, 40.0),
	Rect2(-264.0, -5118.0, 36.0, 96.0), Rect2(-264.0, -5286.0, 36.0, 98.0),
]
const JARDINERAS: Array[Rect2] = [
	Rect2(16.0, -5480.0, 24.0, 9.0), Rect2(62.0, -5480.0, 24.0, 9.0),
	Rect2(-88.0, -5480.0, 24.0, 9.0), Rect2(-40.0, -5480.0, 24.0, 9.0),
	Rect2(14.0, -5538.0, 6.0, 40.0), Rect2(83.0, -5538.0, 6.0, 40.0), Rect2(-90.0, -5538.0, 6.0, 40.0),
]


static func build_cell(f: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	f.xf = Transform3D.IDENTITY
	for lote: Rect2 in LOTES:
		if not area.has_point(lote.get_center()):
			continue
		f.paint(Forge.Layer.ASPHALT, Color(0.86, 0.86, 0.86)).ambient(0.95, 0.95)
		_plano(f, lote, PISO)
		if lod == 0:
			f.paint(Forge.Layer.SMOOTH, Color(0.88, 0.86, 0.78), Forge.Mode.PAINT)
			for c: Vector3 in _cajones(lote):
				_plano(f, Rect2(c.x - CAJON * 0.5 - 0.05, c.y - HONDO * 0.5, 0.1, HONDO), PISO + 0.012)
	for j: Rect2 in JARDINERAS:
		if not area.has_point(j.get_center()):
			continue
		f.paint(Forge.Layer.DIRT, Color(0.55, 0.78, 0.40)).ambient(0.9, 0.95)
		_plano(f, j.grow(-0.3), Map.CURB + BORDE - 0.06)
		if lod == 0:
			f.paint(Forge.Layer.CONCRETE, Color(0.92, 0.86, 0.76)).ambient(0.7, 1.0)
			_borde(f, j)


static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var area := Map.cell_rect(cell)
	for j: Rect2 in JARDINERAS:
		if area.has_point(j.get_center()):
			Layout.push_box(out, j, Map.CURB + BORDE, BORDE + 0.1)
	for lote: Rect2 in LOTES:
		for c: Vector3 in _ocupados(lote):
			if area.has_point(Vector2(c.x, c.y)):
				Layout.push_box(out, Rect2(c.x - 0.9, c.y - 2.3, 1.8, 4.6), 1.6, 1.6)
	return out


static func reparte(pon: Callable, area: Rect2) -> void:
	for lote: Rect2 in LOTES:
		if not area.intersects(lote):
			continue
		for c: Vector3 in _ocupados(lote):
			pon.call(AUTOS[int(Layout.chance(c.y, c.x) * 99.0) % 4], Vector3(c.x, PISO, c.y), 0.0 if c.z > 0.0 else PI)
		pon.call(&"farol_colonial", Vector3(lote.get_center().x, Map.CURB, lote.position.y + 0.8), 0.0)
		pon.call(&"farol_colonial", Vector3(lote.get_center().x, Map.CURB, lote.end.y - 0.8), 0.0)
	for j: Rect2 in JARDINERAS:
		if not area.intersects(j):
			continue
		var c := j.get_center()
		var eje := Vector2(1.0, 0.0) if j.size.x > j.size.y else Vector2(0.0, 1.0)
		var medio := maxf(j.size.x, j.size.y) * 0.5
		for s: float in [-0.7, 0.0, 0.7]:
			var p := c + eje * medio * s
			pon.call(&"encino_urbano", Vector3(p.x, Map.CURB + BORDE - 0.1, p.y), s * 4.0)
		if j.size.x > j.size.y:
			pon.call(&"banca", Vector3(c.x - 5.0, Map.CURB, j.end.y + 0.9), 0.0)
			pon.call(&"banca", Vector3(c.x + 5.0, Map.CURB, j.end.y + 0.9), 0.0)
			pon.call(&"bote", Vector3(c.x, Map.CURB, j.end.y + 0.8), 0.0)


## Mobiliario ligero de las jardineras y sus andadores: bancas, botes, faroles y matas.
static func furniture() -> Dictionary[StringName, PackedFloat32Array]:
	var out: Dictionary[StringName, PackedFloat32Array] = {}
	for j: Rect2 in JARDINERAS:
		_furnish(out, j)
	return out


static func _furnish(out: Dictionary[StringName, PackedFloat32Array], j: Rect2) -> void:
	if j.size.x > j.size.y:
		_furnish_long(out, j)
	else:
		_furnish_tall(out, j)


## Jardineras horizontales: bancas y botes al norte, faroles a los lados y matas adentro.
static func _furnish_long(out: Dictionary[StringName, PackedFloat32Array], j: Rect2) -> void:
	var c := j.get_center()
	for s: float in [-1.0, 1.0]:
		_add(out, &"banca", c.x + s * 5.0, j.position.y - 0.9, 0.0)
		_add(out, &"bote", c.x + s * 8.5, j.position.y - 0.9, 0.0)
		_add(out, &"farol_colonial", c.x + s * (j.size.x * 0.5 + 0.9), c.y, 0.0)
		for k: float in [-1.0, 1.0]:
			_add(out, &"gobernadora", c.x + s * (j.size.x * 0.5 - 1.0), c.y + k * 3.3, 0.0)


## Jardineras verticales: bancas y botes a los costados, faroles y matas en los extremos.
static func _furnish_tall(out: Dictionary[StringName, PackedFloat32Array], j: Rect2) -> void:
	var c := j.get_center()
	for s: float in [-1.0, 1.0]:
		var x := c.x + s * (j.size.x * 0.5 + 0.9)
		_add(out, &"banca", x, c.y, -s * PI * 0.5)
		_add(out, &"bote", x, c.y + s * 3.2, 0.0)
		for k: float in [-1.0, 1.0]:
			_add(out, &"farol_colonial", x, c.y + k * (j.size.y * 0.5 - 0.9), 0.0)
			_add(out, &"gobernadora", c.x + s * (j.size.x * 0.5 - 1.0), c.y + k * (j.size.y * 0.5 - 1.2), 0.0)
	for k: float in [-1.0, 1.0]:
		_add(out, &"bote", c.x, c.y + k * (j.size.y * 0.5 + 0.9), 0.0)
		_add(out, &"gobernadora", c.x, c.y + k * (j.size.y * 0.5 - 1.2), 0.0)


static func _add(out: Dictionary[StringName, PackedFloat32Array], prop: StringName, x: float, z: float, yaw: float) -> void:
	var list: PackedFloat32Array = out.get(prop, PackedFloat32Array())
	list.append_array([x, z, yaw])
	out[prop] = list


## Centro (x, z) y sentido de cada cajón. Las hileras van a lo largo de x, por pares.
static func _cajones(lote: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	var util := lote.grow(-MARGEN)
	var z := util.position.y + HONDO * 0.5
	var sentido := 1.0
	while z + HONDO * 0.5 <= util.end.y:
		for k: int in floori(util.size.x / CAJON):
			out.append(Vector3(util.position.x + (k + 0.5) * CAJON, z, sentido))
		z += HONDO + (PASILLO if sentido > 0.0 else 0.0)
		sentido = -sentido
	return out


static func _ocupados(lote: Rect2) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c: Vector3 in _cajones(lote):
		if Layout.chance(c.x, c.y) < 0.5:
			out.append(c)
	return out


static func _plano(f: Forge, r: Rect2, y: float) -> void:
	f.quad(Vector3(r.position.x, y, r.end.y), Vector3(r.end.x, y, r.end.y), Vector3(r.end.x, y, r.position.y), Vector3(r.position.x, y, r.position.y))


static func _borde(f: Forge, j: Rect2) -> void:
	var c := j.get_center()
	var y := Map.CURB + BORDE * 0.5
	for s: float in [-0.5, 0.5]:
		f.box(Vector3(c.x, y, c.y + s * j.size.y), Vector3(j.size.x + 0.3, BORDE, 0.3), "b")
		f.box(Vector3(c.x + s * j.size.x, y, c.y), Vector3(0.3, BORDE, j.size.y), "b")
