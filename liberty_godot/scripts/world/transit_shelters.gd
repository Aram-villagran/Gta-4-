extends RefCounted
## Seis parabuses urbanos estilizados sobre aceras del distrito.
##
## Las anclas pedidas se proyectan a la acera más cercana: las que tienen un
## edificio detrás se apoyan en su fachada real (anchors()) y las demás quedan
## a 8,1 m del eje de la calle, 1,1 m dentro de la manzana, para que ninguna
## estructura pise la calzada ni el interior de un edificio. La boca de cada
## parada mira a esa calle. Mallas y materiales se comparten entre las seis, los postes no
## tienen colisión y no se usa ningún proceso por frame.

const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const SIDEWALK_Y := 0.18
## Puntos pedidos por diseño; el ancla segura resultante va justo debajo.
const REQUESTS: Array[Vector3] = [
	Vector3(-63.0, SIDEWALK_Y, 12.0),  # x -68 pisaba el 24/7 (x -82..-68).
	Vector3(-12.0, SIDEWALK_Y, 72.0),
	Vector3(48.0, SIDEWALK_Y, -14.0),
	Vector3(92.0, SIDEWALK_Y, 42.0),
	Vector3(-84.0, SIDEWALK_Y, -58.0),
	Vector3(12.0, SIDEWALK_Y, -78.0),
]
const ANCHORS: Array[Vector3] = [
	Vector3(-63.0, SIDEWALK_Y, 16.9),
	Vector3(-12.0, SIDEWALK_Y, 66.9),
	Vector3(41.9, SIDEWALK_Y, -14.0),
	Vector3(91.9, SIDEWALK_Y, 42.0),
	Vector3(-84.0, SIDEWALK_Y, -66.9),
	Vector3(12.0, SIDEWALK_Y, -83.1),
]
## 0 = mira a +Z, PI/2 = +X, PI = -Z: siempre hacia la calle adyacente.
const YAWS: Array[float] = [0.0, 0.0, PI * 0.5, PI * 0.5, PI, 0.0]
## Paradas con un edificio detrás: su losa se retranquea hasta la fachada real
## del solar (FacadeAnchors), sin pasar nunca del bordillo. Las demás se quedan
## en el borde de acera porque no tienen fachada a la espalda.
const FACE_SNAP: Array[bool] = [true, true, false, false, true, false]
## Medio fondo de la losa (2,2 m): contacto con la fachada y alcance a la calle.
const PAD_HALF_DEPTH := 2.2 * 0.5

static var _meshes: Dictionary = {}
static var _mats: Dictionary = {}
static var _anchors: Array[Vector3] = []


static func build(parent: Node3D) -> void:
	if parent == null or parent.get_node_or_null(^"TransitShelters") != null:
		return
	var root := Node3D.new()
	root.name = "TransitShelters"
	root.add_to_group(&"transit_shelters")
	parent.add_child(root)
	for index in anchors().size():
		_add_shelter(root, index)


## Anclas finales: las de FACE_SNAP apoyadas en su fachada real. Se calculan
## una vez y se reutilizan (constructor, props y pruebas).
static func anchors() -> Array[Vector3]:
	if _anchors.is_empty():
		for index in ANCHORS.size():
			var anchor: Vector3 = ANCHORS[index]
			if FACE_SNAP[index]:
				anchor = FacadeAnchors.snap(anchor, PAD_HALF_DEPTH, PAD_HALF_DEPTH)
			_anchors.append(anchor)
	return _anchors


static func _add_shelter(root: Node3D, index: int) -> void:
	var stop := Node3D.new()
	stop.name = "Shelter_%02d" % (index + 1)
	stop.position = anchors()[index]
	stop.rotation.y = YAWS[index]
	stop.set_meta(&"requested", REQUESTS[index])
	stop.add_to_group(&"transit_shelter")
	root.add_child(stop)
	_box(stop, "pad", Vector3(4.5, 0.06, 2.2), Vector3(0.0, 0.03, 0.0), "concrete")
	for sx in [-1.9, 1.9]:
		for sz in [-0.9, 0.9]:
			_box(stop, "post", Vector3(0.09, 2.6, 0.09),
				Vector3(sx, 1.3, sz), "metal")
	_box(stop, "roof", Vector3(4.4, 0.12, 2.2), Vector3(0.0, 2.6, 0.0),
		"roof", Vector3(deg_to_rad(5.0), 0.0, 0.0))
	_box(stop, "fascia", Vector3(4.2, 0.08, 0.06), Vector3(0.0, 2.46, 1.02),
		"route")
	_bench(stop)
	_panel(stop)
	_sign(stop)
	_light(stop)
	_collide(stop)


static func _bench(stop: Node3D) -> void:
	var bench := Node3D.new()
	bench.name = "Bench"
	stop.add_child(bench)
	_box(bench, "seat", Vector3(2.7, 0.1, 0.55), Vector3(0.0, 0.55, -0.55), "wood")
	_box(bench, "back", Vector3(2.7, 0.5, 0.09), Vector3(0.0, 0.85, -0.82), "wood")
	for sx in [-1.05, 1.05]:
		_box(bench, "leg", Vector3(0.1, 0.55, 0.5), Vector3(sx, 0.275, -0.55),
			"metal")


static func _panel(stop: Node3D) -> void:
	_box(stop, "route_panel", Vector3(0.08, 1.35, 1.45),
		Vector3(-1.95, 1.25, 0.05), "panel")
	_box(stop, "route_band", Vector3(0.05, 0.22, 1.05),
		Vector3(-2.0, 1.6, 0.05), "route")
	_box(stop, "route_dot", Vector3(0.05, 0.26, 0.26),
		Vector3(-2.0, 1.15, 0.05), "route")


static func _sign(stop: Node3D) -> void:
	_box(stop, "sign_post", Vector3(0.08, 2.9, 0.08),
		Vector3(2.18, 1.45, 1.0), "metal")
	_box(stop, "sign_board", Vector3(0.55, 0.42, 0.06),
		Vector3(2.18, 2.65, 1.0), "route")


static func _light(stop: Node3D) -> void:
	var light := OmniLight3D.new()
	light.name = "ShelterLight"
	light.position = Vector3(0.0, 2.35, 0.0)
	light.light_color = Color(0.78, 0.9, 1.0)
	light.light_energy = 0.8
	light.omni_range = 5.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_length = 12.0
	stop.add_child(light)


static func _collide(stop: Node3D) -> void:
	# Una única caja simple bajo la banca; los postes finos quedan sin cuerpo.
	var body := StaticBody3D.new()
	body.name = "BenchCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.7, 0.85, 0.65)
	var box := CollisionShape3D.new()
	box.shape = shape
	box.position = Vector3(0.0, 0.47, -0.55)
	body.add_child(box)
	stop.add_child(body)


static func _box(stop: Node3D, key: String, size: Vector3, pos: Vector3,
		material_key: String, rot := Vector3.ZERO) -> MeshInstance3D:
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = _mat(material_key)
		_meshes[key] = mesh
	var part := MeshInstance3D.new()
	part.name = key.to_pascal_case()
	part.mesh = _meshes[key] as Mesh
	part.position = pos
	part.rotation = rot
	part.cast_shadow = SHADOW_OFF
	stop.add_child(part)
	return part


static func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	match key:
		"metal":
			material.albedo_color = Color(0.17, 0.2, 0.24)
			material.metallic = 0.75
			material.roughness = 0.35
		"roof":
			material.albedo_color = Color(0.24, 0.3, 0.37)
			material.metallic = 0.85
			material.roughness = 0.28
		"wood":
			material.albedo_color = Color(0.38, 0.23, 0.12)
			material.roughness = 0.7
		"panel":
			material.albedo_color = Color(0.07, 0.11, 0.14)
			material.metallic = 0.45
			material.roughness = 0.18
		"concrete":
			material.albedo_color = Color(0.58, 0.59, 0.61)
			material.roughness = 0.85
		_:
			# Ruta emisiva: su MeshInstance3D lleva la sombra apagada.
			material.albedo_color = Color(0.1, 0.4, 0.46)
			material.emission_enabled = true
			material.emission = Color(0.25, 0.95, 1.0)
			material.emission_energy_multiplier = 3.0
	_mats[key] = material
	return material
