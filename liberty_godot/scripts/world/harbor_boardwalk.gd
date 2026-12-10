extends RefCounted
## Paseo marítimo del muelle este: bolardos con cuerda, bancas, farolas
## náuticas, contenedores y barandales. Todo es estático y procedural.
## Mallas y materiales se comparten dentro de build(); sin trabajo por frame.
##
## Huella: las dos franjas libres del muelle (x 297..329, |z| 24.6..39.4),
## sobre la cubierta (y 0.4). Pool Party (312, 0) ocupa |z| < 23.1 y queda
## libre; tierra adentro (x < 296) hay manzanas y calzadas, así que nada sale
## del muelle. La escalera sur (313, -40.6) conserva su hueco en el barandal.

const DECK_Y := 0.4
const PROM_X0 := 297.0
const PROM_X1 := 328.0
const PROM_HALF_Z := 39.4
const STRIP_Z := 24.6
const BOLLARD_X := 328.4
const SHADOW_OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func build(parent: Node3D) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	root.name = "HarborBoardwalk"
	parent.add_child(root)

	# Mallas unitarias compartidas: se escalan por instancia, sin duplicarlas.
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 1

	var wood := _mat(Color(0.34, 0.22, 0.13), 0.86, 0.0)
	var steel := _mat(Color(0.30, 0.34, 0.37), 0.42, 0.78)
	var rope := _mat(Color(0.54, 0.44, 0.27), 1.0, 0.0)
	var lamp := _mat(Color(0.98, 0.89, 0.65), 0.35, 0.0)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.84, 0.52)
	lamp.emission_energy_multiplier = 3.4
	var cargo: Array[StandardMaterial3D] = [
		_mat(Color(0.56, 0.20, 0.14), 0.72, 0.18),
		_mat(Color(0.13, 0.36, 0.38), 0.68, 0.22),
		_mat(Color(0.62, 0.48, 0.16), 0.75, 0.15),
	]

	_bollards(root, box, cyl, wood, steel, rope)
	_benches(root, box, wood, steel)
	_lamps(root, box, cyl, steel, lamp)
	_containers(root, box, steel, cargo)
	_railings(root, box, steel, wood)


static func _bollards(root: Node3D, box: BoxMesh, cyl: CylinderMesh,
		wood: StandardMaterial3D, steel: StandardMaterial3D,
		rope: StandardMaterial3D) -> void:
	for z in [-35.0, -27.0, 27.0, 35.0]:
		_mesh(root, cyl, wood, Vector3(BOLLARD_X, DECK_Y + 0.45, z),
			Vector3(0.24, 0.9, 0.24))
		_mesh(root, cyl, steel, Vector3(BOLLARD_X, DECK_Y + 0.93, z),
			Vector3(0.30, 0.10, 0.30))
		_mesh(root, box, steel, Vector3(BOLLARD_X, DECK_Y + 0.74, z),
			Vector3(0.36, 0.05, 0.36))
	for z in [-35.0, 27.0]:
		_rope_span(root, box, rope,
			Vector3(BOLLARD_X, DECK_Y + 0.88, z),
			Vector3(BOLLARD_X, DECK_Y + 0.88, z + 8.0), 0.22, 0.045)


static func _benches(root: Node3D, box: BoxMesh, wood: StandardMaterial3D,
		steel: StandardMaterial3D) -> void:
	# Mirando al agua (respaldo hacia -X), entre bolardos y contenedores.
	for z in [-33.0, -28.0, 28.0, 33.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(325.0, DECK_Y, z)
		root.add_child(pivot)
		_mesh(pivot, box, wood, Vector3(0.0, 0.46, 0.0),
			Vector3(0.56, 0.08, 2.2))
		_mesh(pivot, box, wood, Vector3(-0.27, 0.74, 0.0),
			Vector3(0.08, 0.42, 2.2))
		for side in [-0.85, 0.85]:
			_mesh(pivot, box, steel, Vector3(0.0, 0.23, side),
				Vector3(0.52, 0.46, 0.07))
		for x in [-0.2, 0.2]:
			_mesh(pivot, box, steel, Vector3(x, 0.30, 0.0),
				Vector3(0.06, 0.06, 2.1))


static func _lamps(root: Node3D, box: BoxMesh, cyl: CylinderMesh,
		steel: StandardMaterial3D, lamp: StandardMaterial3D) -> void:
	for z in [-37.0, -26.0, 26.0, 37.0]:
		_lamp(root, box, cyl, steel, lamp, 298.5, z)
	for z in [-31.0, 31.0]:
		_lamp(root, box, cyl, steel, lamp, 326.8, z)


static func _lamp(root: Node3D, box: BoxMesh, cyl: CylinderMesh,
		steel: StandardMaterial3D, lamp: StandardMaterial3D,
		x: float, z: float) -> void:
	_mesh(root, cyl, steel, Vector3(x, DECK_Y + 0.18, z),
		Vector3(0.34, 0.36, 0.34))
	_mesh(root, cyl, steel, Vector3(x, DECK_Y + 1.9, z),
		Vector3(0.11, 3.4, 0.11))
	_mesh(root, box, steel, Vector3(x, DECK_Y + 3.62, z),
		Vector3(0.92, 0.08, 0.08))
	for side in [-0.36, 0.36]:
		_mesh(root, box, lamp, Vector3(x + side, DECK_Y + 3.5, z),
			Vector3(0.2, 0.26, 0.2))
	# Balizamiento emisivo con luz de apoyo sin sombras (coste fijo).
	var light := OmniLight3D.new()
	light.position = Vector3(x, DECK_Y + 3.5, z)
	light.light_color = Color(1.0, 0.84, 0.55)
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 35.0
	light.distance_fade_length = 12.0
	root.add_child(light)


static func _containers(root: Node3D, box: BoxMesh, steel: StandardMaterial3D,
		mats: Array[StandardMaterial3D]) -> void:
	var body := StaticBody3D.new()
	body.name = "CargoCollision"
	root.add_child(body)
	var size := Vector3(7.2, 2.6, 2.8)
	var centers: Array[Vector3] = [
		Vector3(302.5, DECK_Y + 1.3, 30.0),
		Vector3(310.5, DECK_Y + 1.3, 35.5),
		Vector3(318.5, DECK_Y + 1.3, 30.0),
	]
	for i in centers.size():
		var center: Vector3 = centers[i]
		_mesh(root, box, mats[i], center, size)
		_mesh(root, box, steel,
			center + Vector3(0.0, 0.0, size.z * 0.5 + 0.02),
			Vector3(0.08, size.y * 0.88, 0.04))
		_add_solid(body, center, size)


static func _add_solid(body: StaticBody3D, center: Vector3,
		size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = center
	body.add_child(collision)


static func _railings(root: Node3D, box: BoxMesh, steel: StandardMaterial3D,
		wood: StandardMaterial3D) -> void:
	# Extremo sur con hueco para la escalera (x 313); el norte ya tiene barandal.
	_railing(root, box, steel, wood, Vector3(PROM_X0, DECK_Y, -PROM_HALF_Z),
		Vector3(311.0, DECK_Y, -PROM_HALF_Z))
	_railing(root, box, steel, wood, Vector3(315.0, DECK_Y, -PROM_HALF_Z),
		Vector3(PROM_X1, DECK_Y, -PROM_HALF_Z))
	# Separadores con Pool Party, abiertos por ambos extremos.
	for z in [-STRIP_Z, STRIP_Z]:
		_railing(root, box, steel, wood, Vector3(301.0, DECK_Y, z),
			Vector3(323.0, DECK_Y, z))


static func _railing(root: Node3D, box: BoxMesh, post_mat: StandardMaterial3D,
		top_mat: StandardMaterial3D, a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var yaw := atan2(b.x - a.x, b.z - a.z)
	var posts := maxi(2, int(length / 3.0) + 1)
	for i in posts:
		var point := a.lerp(b, float(i) / float(posts - 1))
		_mesh(root, box, post_mat, point + Vector3(0.0, 0.55, 0.0),
			Vector3(0.09, 1.1, 0.09), yaw)
	var middle := (a + b) * 0.5
	_mesh(root, box, top_mat, middle + Vector3(0.0, 1.08, 0.0),
		Vector3(0.10, 0.09, length), yaw)
	_mesh(root, box, post_mat, middle + Vector3(0.0, 0.58, 0.0),
		Vector3(0.05, 0.05, length), yaw)


static func _mesh(parent: Node3D, mesh: Mesh, material: Material,
		position3: Vector3, size3: Vector3, yaw := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position3
	instance.rotation.y = yaw
	instance.scale = size3
	instance.cast_shadow = SHADOW_OFF
	parent.add_child(instance)
	return instance


static func _rope(parent: Node3D, mesh: BoxMesh, material: Material,
		a: Vector3, b: Vector3, thickness: float) -> void:
	var delta := b - a
	if delta.length_squared() < 0.0001:
		return
	var forward := delta.normalized()
	var side := Vector3.UP.cross(forward)
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
	var up := forward.cross(side).normalized()
	var basis := Basis(side * thickness, up * thickness, forward * delta.length())
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.transform = Transform3D(basis, (a + b) * 0.5)
	instance.cast_shadow = SHADOW_OFF
	parent.add_child(instance)


static func _rope_span(parent: Node3D, mesh: BoxMesh, material: Material,
		a: Vector3, b: Vector3, sag: float, thickness: float) -> void:
	var middle := (a + b) * 0.5
	middle.y -= sag
	_rope(parent, mesh, material, a, middle, thickness)
	_rope(parent, mesh, material, middle, b, thickness)


static func _mat(color: Color, roughness: float,
		metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
