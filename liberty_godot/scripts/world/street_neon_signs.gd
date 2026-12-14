class_name StreetNeonSigns
extends RefCounted
## Letreros de neón adosados a las fachadas bajas del distrito central.
## Módulo aislado: sin luces, sin cuerpos físicos y sin _process; los paneles
## y tubos se agrupan en MultiMesh con emisión de material para no cargar
## Forward+ en iGPU. Uso: StreetNeonSigns.build(parent).

const CityGrid := preload("res://scripts/world/city_grid.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")

const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const PLATE_Z := 0.04
const PANEL_Z := 0.10
const TUBE_Z := 0.13
const TUBE_R := 0.032

## Plazas del distrito que los letreros deben esquivar, en XZ.
const PLAZAS: Array[Rect2] = [
	Rect2(-38.0, -48.0, 14.0, 12.0),
	Rect2(12.0, 52.0, 14.0, 12.0),
	Rect2(79.0, -64.0, 9.0, 15.0),
]

## Fachadas de cada manzana, por índice: oeste y sur del solar 0, este y norte
## del solar 1. Normal (x,z) hacia la calle; el índice es también el tipo.
const FACE_NORMALS: Array[Vector2] = [
	Vector2(-1.0, 0.0), Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0),
]
const FACE_WEST := 0
const FACE_SOUTH := 1
const FACE_EAST := 2
## En la cara -Z del solar 0 el letrero va 5 m al oeste del eje del solar: con
## el ancho mínimo (16 m) le quedan 3 m de muro libre a cada lado del panel.
const LOW_SOUTH_SHIFT := -5.0

## Tipo de letrero: orientación, texto y tamaño del panel.
const KINDS: Array = [
	{"vertical": false, "text": "OPEN 24H", "w": 3.2, "h": 0.82},
	{"vertical": false, "text": "AUTO PARTS", "w": 3.4, "h": 0.82},
	{"vertical": true, "text": "M\nO\nT\nE\nL", "w": 1.3, "h": 1.7},
	{"vertical": true, "text": "D\nI\nN\nE\nR", "w": 1.3, "h": 1.7},
]

static var _box: BoxMesh
static var _tube: CylinderMesh
static var _metal: StandardMaterial3D
static var _panels: Array[StandardMaterial3D] = []
static var _tubes: Array[StandardMaterial3D] = []
static var _colors: Array[Color] = [
	Color(0.25, 0.92, 1.0),
	Color(1.0, 0.22, 0.78),
	Color(1.0, 0.62, 0.16),
	Color(0.32, 1.0, 0.42),
]

## Crea StreetNeonSigns bajo parent y reparte los letreros por el núcleo.
static func build(parent: Node3D) -> void:
	if parent == null or parent.has_node("StreetNeonSigns"):
		return
	_ensure_resources()
	var root := Node3D.new()
	root.name = "StreetNeonSigns"
	parent.add_child(root)
	var plates: Array[Transform3D] = []
	var panels: Array = [[], [], [], []]
	var tubes: Array = [[], [], [], []]
	var labels: Array = []
	for col in CityGrid.COLS:
		for row in CityGrid.ROWS:
			_place_block(CityGrid.block_center(col, row), col, row,
				plates, panels, tubes, labels)
	_batch(root, "Frames", _box, _metal, plates)
	for color in _colors.size():
		_batch(root, "Panels_%d" % color, _box, _panels[color], panels[color])
		_batch(root, "Tubes_%d" % color, _tube, _tubes[color], tubes[color])
	_add_labels(root, labels)


## Dos letreros por manzana, en fachadas opuestas, esquivando las plazas.
static func _place_block(center: Vector3, col: int, row: int,
		plates: Array[Transform3D], panels: Array, tubes: Array,
		labels: Array) -> void:
	var first := (col * 3 + row) % FACE_NORMALS.size()
	for k in 2:
		var index := (first + k * 2) % FACE_NORMALS.size()
		var kind: Dictionary = KINDS[index]
		var local := facade_center(col, row, index)
		var normal2: Vector2 = FACE_NORMALS[index]
		var wall := Vector3(center.x + local.x, _sign_y(kind, col, row),
			center.z + local.y)
		if _near_plaza(wall, maxf(kind["w"], kind["h"]) * 0.5 + 0.5):
			continue
		_add_sign(wall, Vector3(normal2.x, 0.0, normal2.y), kind,
			(col + row + k) % _colors.size(), plates, panels, tubes, labels)


## Centro local (x,z) del paño `index` sobre la cara real de su solar: la cota
## normal sale de LOT_OFFSETS ± footprint / 2 y la otra, del eje del solar.
static func facade_center(col: int, row: int, index: int) -> Vector2:
	var low: Vector3 = Building.LOT_OFFSETS[FacadeAnchors.LOT_LOW]
	var high: Vector3 = Building.LOT_OFFSETS[FacadeAnchors.LOT_HIGH]
	match index:
		FACE_WEST:
			return Vector2(FacadeAnchors.face(col, row, FacadeAnchors.LOT_LOW, true), low.z)
		FACE_SOUTH:
			return Vector2(low.x + LOW_SOUTH_SHIFT,
				FacadeAnchors.face(col, row, FacadeAnchors.LOT_LOW, false))
		FACE_EAST:
			return Vector2(FacadeAnchors.face(col, row, FacadeAnchors.LOT_HIGH, true), high.z)
	return Vector2(high.x, FacadeAnchors.face(col, row, FacadeAnchors.LOT_HIGH, false))


## Altura del centro del panel: siempre dentro de 3,6..5,5 m.
static func _sign_y(kind: Dictionary, col: int, row: int) -> float:
	if bool(kind["vertical"]):
		return 4.5
	return 4.4 if (col + row) % 2 == 0 else 4.95


## Añade marco, panel, cuatro tubos y la etiqueta de un letrero.
static func _add_sign(wall: Vector3, normal: Vector3, kind: Dictionary,
		color: int, plates: Array[Transform3D], panels: Array, tubes: Array,
		labels: Array) -> void:
	var w: float = kind["w"]
	var h: float = kind["h"]
	var basis := Basis(Vector3.UP, atan2(normal.x, normal.z))
	plates.append(_xform(basis, wall + normal * PLATE_Z,
		Vector3(w + 0.14, h + 0.14, 0.08)))
	panels[color].append(_xform(basis, wall + normal * PANEL_Z,
		Vector3(w, h, 0.03)))
	var half := Vector2(w * 0.5, h * 0.5)
	for side in [-1.0, 1.0]:
		tubes[color].append(_tube_transform(basis, wall + normal * TUBE_Z,
			Vector3(half.x * side, 0.0, 0.0), Vector3(TUBE_R, h, TUBE_R), false))
		tubes[color].append(_tube_transform(basis, wall + normal * TUBE_Z,
			Vector3(0.0, half.y * side, 0.0), Vector3(TUBE_R, w, TUBE_R), true))
	labels.append([wall + normal * (PANEL_Z + 0.05), basis, kind, color])


## Batea las transformaciones en un MultiMeshInstance3D sin sombras.
static func _batch(root: Node3D, batch_name: String, mesh: Mesh,
		material: Material, transforms: Array) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = batch_name
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = SHADOW_OFF
	root.add_child(node)


## Letras emisivas: Label3D también con la sombra apagada.
static func _add_labels(root: Node3D, labels: Array) -> void:
	for data in labels:
		var kind: Dictionary = data[2]
		var label := Label3D.new()
		label.text = String(kind["text"])
		label.font = ThemeDB.fallback_font
		label.font_size = 48 if bool(kind["vertical"]) else 64
		label.pixel_size = 0.005 if bool(kind["vertical"]) else 0.0065
		label.outline_size = 12
		label.outline_modulate = _colors[data[3]]
		label.cast_shadow = SHADOW_OFF
		label.transform = Transform3D(data[1], data[0])
		root.add_child(label)


## Materiales y mallas compartidos: cuatro colores de neón y un metal.
static func _ensure_resources() -> void:
	if _box != null:
		return
	_box = BoxMesh.new()
	_box.size = Vector3.ONE
	_tube = CylinderMesh.new()
	_tube.height = 1.0
	_tube.top_radius = 1.0
	_tube.bottom_radius = 1.0
	_tube.radial_segments = 6
	_metal = StandardMaterial3D.new()
	_metal.albedo_color = Color(0.16, 0.17, 0.20)
	_metal.metallic = 0.85
	_metal.roughness = 0.32
	for color in _colors:
		var panel := StandardMaterial3D.new()
		panel.albedo_color = color.darkened(0.72)
		panel.emission_enabled = true
		panel.emission = color
		panel.emission_energy_multiplier = 2.2
		panel.roughness = 0.45
		_panels.append(panel)
		var tube := StandardMaterial3D.new()
		tube.albedo_color = Color(0.03, 0.03, 0.04)
		tube.emission_enabled = true
		tube.emission = color
		tube.emission_energy_multiplier = 5.0
		tube.roughness = 0.25
		_tubes.append(tube)


## Transformación de una caja unitaria escalada a size.
static func _xform(basis: Basis, position3: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(basis * Basis.from_scale(size), position3)


## Tubo unitario: vertical, o girado 90° sobre la normal para el horizontal.
static func _tube_transform(basis: Basis, position3: Vector3, offset: Vector3,
		size: Vector3, horizontal: bool) -> Transform3D:
	var b := basis
	if horizontal:
		b = b * Basis(Vector3.BACK, PI * 0.5)
	return Transform3D(b * Basis.from_scale(size), position3 + basis * offset)


## ¿El letrero cae sobre alguna plaza? Se compara su huella en XZ.
static func _near_plaza(point: Vector3, radius: float) -> bool:
	var flat := Vector2(point.x, point.z)
	for plaza in PLAZAS:
		if plaza.grow(radius).has_point(flat):
			return true
	return false
