extends RefCounted
## Marcas viales de toda la ciudad ampliada. El núcleo 4 × 3 ya tiene las suyas
## en district_builder.gd, así que aquí solo se dibuja lo que queda fuera de él
## y del agua del puerto. Todo se funde en dos MultiMesh por celda: uno para las líneas
## discontinuas y otro para los pasos de cebra, sin colisión ni occluders.

const CityConfig := preload("res://scripts/world/city_config.gd")
const RenderOpt := preload("res://scripts/world/render_optimizer.gd")

## Altura de la pintura: el asfalto queda a y = 0 y las marcas a 0.02.
const MARK_Y := 0.02
const MARK_HEIGHT := 0.02
## Línea discontinua de eje: 3 m de largo y 0.22 m de ancho cada 7 m, igual que
## en el núcleo, y sin pintar a menos de 10 m de una bocacalle.
const LANE_STEP := 7.0
const LANE_LENGTH := 3.0
const LANE_WIDTH := 0.22
## Paso de cebra: 5 franjas de 0.7 × 3.0 m cada 2.4 m, a 8.6 m del centro del
## cruce (misma disposición que district_builder.gd).
const CROSSWALK_BARS := 5
const CROSSWALK_WIDTH := 0.7
const CROSSWALK_LENGTH := 3.0
const CROSSWALK_GAP := 1.7
const CROSSWALK_OFFSET := 8.6
## Celda (m) en la que se trocean las marcas para podarlas por cámara.
const SPLIT_CELL := 200.0
## Pintura hueso mate del distrito, para que el empalme no se note.
const PAINT_COLOR := Color(0.82, 0.82, 0.78)


static func build(parent: Node3D) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = PAINT_COLOR
	paint.roughness = 0.55
	paint.metallic = 0.0
	paint.emission_enabled = false
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = paint
	var lines := _lane_transforms()
	var stripes := _crosswalk_transforms()
	_add_split(parent, _batch("LaneMarkings", mesh, lines), lines)
	_add_split(parent, _batch("Crosswalks", mesh, stripes), stripes)


## Un lote único de 1 km nunca sale del frustum: se reparte por celdas.
static func _add_split(parent: Node3D, instance: MultiMeshInstance3D,
		transforms: Array[Transform3D]) -> void:
	parent.add_child(instance)
	RenderOpt.split_multimesh_by_cell(instance, SPLIT_CELL, transforms)


## Recorre las 21 calles verticales y las 21 horizontales. En cada una coloca
## un segmento cada 8 m, con el primer centro a medio paso del borde, y descarta
## los que pisan el rectángulo del núcleo o la lámina del puerto.
static func _lane_transforms() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var span_x := _street_span_x()
	var span_z := _street_span_z()
	var count_x := int(round((span_x.y - span_x.x) / LANE_STEP))
	var count_z := int(round((span_z.y - span_z.x) / LANE_STEP))
	var lane_size := Vector3(LANE_WIDTH, MARK_HEIGHT, LANE_LENGTH)
	for x in CityConfig.streets_x():
		for k in count_z:
			var z := span_z.x + LANE_STEP * (float(k) + 0.5)
			if not _near_cross(z, true) and _lane_clear(x, z, true):
				out.append(_flat(Vector3(x, MARK_Y, z), lane_size, 0.0))
	for z in CityConfig.streets_z():
		for k in count_x:
			var x := span_x.x + LANE_STEP * (float(k) + 0.5)
			if not _near_cross(x, false) and _lane_clear(x, z, false):
				out.append(_flat(Vector3(x, MARK_Y, z), lane_size, PI * 0.5))
	return out


## Igual que el núcleo: nada de pintura a menos de 10 m de una bocacalle.
static func _near_cross(value: float, along_z: bool) -> bool:
	for street in (CityConfig.streets_z() if along_z else CityConfig.streets_x()):
		if absf(value - street) < 10.0:
			return true
	return false


## Un paso de cebra por cada cruce utilizable, con una fila de franjas en cada
## lado (norte/sur y este/oeste), igual que el patrón del distrito. Cada fila
## lleva cinco franjas repartidas a ambos lados de la línea de 8.6 m.
static func _crosswalk_transforms() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var bar_size := Vector3(CROSSWALK_WIDTH, MARK_HEIGHT, CROSSWALK_LENGTH)
	var pitch := CROSSWALK_WIDTH + CROSSWALK_GAP
	var half_bars := float(CROSSWALK_BARS - 1) * 0.5
	var core := _core_rect()
	var harbor := _harbor_rect()
	for point in CityConfig.crossings():
		var flat := Vector2(point.x, point.z)
		if _overlaps(core, flat, flat) or _overlaps(harbor, flat, flat):
			continue
		for side in [-1.0, 1.0]:
			for bar in CROSSWALK_BARS:
				var offset := (float(bar) - half_bars) * pitch
				# Franjas sobre la calle vertical: largo en Z, repartidas en X.
				out.append(_flat(Vector3(
					point.x + offset, MARK_Y, point.z + side * CROSSWALK_OFFSET),
					bar_size, 0.0))
				# Franjas sobre la calle horizontal: giradas 90°, largo en X.
				out.append(_flat(Vector3(
					point.x + side * CROSSWALK_OFFSET, MARK_Y, point.z + offset),
					bar_size, PI * 0.5))
	return out


## Caja unidad escalada en local y girada sobre el eje vertical: el mismo
## BoxMesh sirve para todas las marcas y solo cambia la transformación.
static func _flat(position3: Vector3, size: Vector3, angle: float) -> Transform3D:
	var basis := Basis(Vector3.UP, angle) * Basis.from_scale(size)
	return Transform3D(basis, position3)


## ¿La caja de la marca (no solo su centro) queda fuera del núcleo y del agua?
static func _lane_clear(x: float, z: float, along_z: bool) -> bool:
	var half_x := LANE_WIDTH * 0.5
	var half_z := LANE_WIDTH * 0.5
	if along_z:
		half_z = LANE_LENGTH * 0.5
	else:
		half_x = LANE_LENGTH * 0.5
	var lo := Vector2(x - half_x, z - half_z)
	var hi := Vector2(x + half_x, z + half_z)
	return not _overlaps(_core_rect(), lo, hi) \
		and not _overlaps(_harbor_rect(), lo, hi)


static func _overlaps(rect: Rect2, lo: Vector2, hi: Vector2) -> bool:
	return hi.x >= rect.position.x and lo.x <= rect.end.x \
		and hi.y >= rect.position.y and lo.y <= rect.end.y


## Rectángulo del núcleo 4 × 3: x -100..100 y z -75..75.
static func _core_rect() -> Rect2:
	var x0 := CityConfig.STREET_X0 + float(CityConfig.CORE_COL_MIN) * CityConfig.PITCH
	var x1 := CityConfig.STREET_X0 + float(CityConfig.CORE_COL_MAX + 1) * CityConfig.PITCH
	var z0 := CityConfig.STREET_Z0 + float(CityConfig.CORE_ROW_MIN) * CityConfig.PITCH
	var z1 := CityConfig.STREET_Z0 + float(CityConfig.CORE_ROW_MAX + 1) * CityConfig.PITCH
	return Rect2(Vector2(x0, z0), Vector2(x1 - x0, z1 - z0))


## Lámina y muelle del puerto: x 296..470 y |z| ≤ 110.
static func _harbor_rect() -> Rect2:
	return Rect2(
		Vector2(CityConfig.HARBOR_MIN_X, -CityConfig.HARBOR_HALF_Z),
		Vector2(
			CityConfig.HARBOR_MAX_X - CityConfig.HARBOR_MIN_X,
			CityConfig.HARBOR_HALF_Z * 2.0))


## Límites de las calles en X, de STREET_X0 + COLS_MIN * PITCH al este.
static func _street_span_x() -> Vector2:
	return Vector2(
		CityConfig.STREET_X0 + float(CityConfig.COLS_MIN) * CityConfig.PITCH,
		CityConfig.STREET_X0 + float(CityConfig.COLS_MAX + 1) * CityConfig.PITCH)


## Límites de las calles en Z, de STREET_Z0 + ROWS_MIN * PITCH al sur.
static func _street_span_z() -> Vector2:
	return Vector2(
		CityConfig.STREET_Z0 + float(CityConfig.ROWS_MIN) * CityConfig.PITCH,
		CityConfig.STREET_Z0 + float(CityConfig.ROWS_MAX + 1) * CityConfig.PITCH)


## Un MultiMeshInstance3D con todas las transformaciones ya volcadas.
static func _batch(batch_name: String, mesh: Mesh,
		transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in transforms.size():
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.name = batch_name
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
