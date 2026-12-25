extends RefCounted
## Topes de concreto con franjas amarillas a mitad de cuadra. Solo en travesías
## norte-sur de los barrios residenciales y en calles del centro con comercios a la
## vista: las avenidas este-oeste son la vía rápida (ver road_graph.gd), la avenida
## central x = 0 es la recta larga y las calles del núcleo son pista de pruebas y de
## carrera. Rampa por los cuatro lados: ninguna cara vertical, así que ni la
## suspensión ni curb_assist.gd lo toman por un bordillo. Un solo cuerpo estático y
## una malla compartida para toda la ciudad. Se construye una vez, al arrancar.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Details := preload("res://scripts/world/building_detail_composer.gd")
const RenderOpt := preload("res://scripts/world/render_optimizer.gd")

## Perfil a lo largo de la marcha: rampa de 5 %, meseta y rampa.
const HEIGHT := 0.09
const RAMP := 1.5
const PLATEAU := 0.6
const HALF_LENGTH := RAMP + PLATEAU * 0.5
## Deja 0,4 m de desagüe a cada lado, y los extremos también caen en rampa.
const HALF_WIDTH := CityConfig.STREET_WIDTH * 0.5 - 0.4
const SIDE_RAMP := 0.6
## Avenida central: por debajo va el túnel y por encima, la recta más larga.
const AVENUE_X := 0.0
## Una de cada dos cuadras residenciales lleva tope.
const RESIDENTIAL_CHANCE := 0.5
const HASH_INDEX := 90
const PAINT := Color(0.93, 0.70, 0.07)
const CONCRETE := Color(0.23, 0.23, 0.24)
const STRIPE_WIDTH := 0.6
## Celda (m) en la que se trocea el lote para podarlo por cámara.
const SPLIT_CELL := 200.0


static func build(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "SpeedBumps"
	var shape := ConvexPolygonShape3D.new()
	shape.points = _corners()
	var transforms: Array[Transform3D] = []
	for site in sites():
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = site
		body.add_child(collision)
		transforms.append(Transform3D(Basis(), site))
	parent.add_child(body)
	_draw(body, transforms)


## Centro de cada tope, sobre el eje de su calle y a media cuadra (25 m del cruce).
static func sites() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for east in range(CityConfig.COLS_MIN + 1, CityConfig.COLS_MAX + 1):
		for row in range(CityConfig.ROWS_MIN, CityConfig.ROWS_MAX + 1):
			if _wanted(east, row):
				out.append(CityConfig.block_center(east, row)
					- Vector3(CityConfig.PITCH * 0.5, 0.0, 0.0))
	return out


## ¿Lleva tope la cuadra entre las manzanas (east - 1, row) y (east, row)?
static func _wanted(east: int, row: int) -> bool:
	var west := east - 1
	if CityConfig.is_core(west, row) or CityConfig.is_core(east, row) \
			or is_equal_approx(CityConfig.block_center(east, row).x - CityConfig.PITCH * 0.5, AVENUE_X):
		return false
	var zone := CityConfig.neighborhood(west, row)
	if zone != CityConfig.neighborhood(east, row):
		return false
	if zone == &"residencial":
		return CityConfig.chunk_value(east, row, HASH_INDEX) < RESIDENTIAL_CHANCE
	return zone == &"centro" and Details.is_shopping_street(west, east, row)


## Las ocho esquinas de la pirámide truncada, con la base al ras del asfalto.
static func _corners() -> PackedVector3Array:
	var out := PackedVector3Array()
	for level: Vector3 in [Vector3(HALF_WIDTH, 0.0, HALF_LENGTH),
			Vector3(HALF_WIDTH - SIDE_RAMP, HEIGHT, PLATEAU * 0.5)]:
		for turn: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			out.append(Vector3(level.x * turn.x, level.y, level.z * turn.y))
	return out


static func _draw(body: Node3D, transforms: Array[Transform3D]) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _mesh()
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Paint"
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(instance)
	RenderOpt.split_multimesh_by_cell(instance, SPLIT_CELL, transforms)


## Meseta y cuatro rampas. La U sigue el ancho de la calle: franjas a lo largo.
static func _mesh() -> ArrayMesh:
	var corners := _corners()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(_paint())
	for face: Array in [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		for index: int in [0, 1, 2, 0, 2, 3]:
			var corner := corners[face[index]]
			tool.set_uv(Vector2(corner.x / (STRIPE_WIDTH * 2.0), 0.5))
			tool.add_vertex(corner)
	tool.generate_normals()
	return tool.commit()


## Dos píxeles sin filtrar repetidos: franja amarilla y franja de concreto.
static func _paint() -> StandardMaterial3D:
	var image := Image.create(2, 1, false, Image.FORMAT_RGB8)
	image.set_pixel(0, 0, PAINT)
	image.set_pixel(1, 0, CONCRETE)
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.roughness = 0.8
	return material
