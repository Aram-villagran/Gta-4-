extends RefCounted
## Suelo de extensión del streaming: el asfalto que rodea la caja de 600 m de
## district_builder.gd, los muros de contención del borde y la franja del
## muelle. Cuelga de un único StaticBody3D "GroundBody" bajo "CityGround".

const CityConfig := preload("res://scripts/world/city_config.gd")

## Coordenada del suelo de extensión y grosor de los muros del borde.
const GROUND_Y := -0.2
const WALL_HEIGHT := 6.0
const CORE_HALF := 300.0


static func build(parent: Node3D) -> void:
	var ground := Node3D.new()
	ground.name = "CityGround"
	parent.add_child(ground)
	var rect := CityConfig.ground_rect()
	var size := rect[0] as Vector3
	var center := rect[1] as Vector3
	var x0 := center.x - size.x * 0.5
	var x1 := center.x + size.x * 0.5
	var z0 := center.z - size.z * 0.5
	var z1 := center.z + size.z * 0.5
	var asphalt := PbrMaterials.asphalt()
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	ground.add_child(body)
	_add_solid(ground, Vector3(-CORE_HALF - x0, 0.4, size.z),
		Vector3((x0 - CORE_HALF) * 0.5, GROUND_Y, center.z), asphalt, body)
	# Al este se respeta la bahía: suelo al norte y al sur del agua, y una
	# orilla al este de ella. Bajo la lámina no hay colisión, así los vehículos
	# se hunden como siempre en harbor_water.gd.
	var harbor_north := -CityConfig.HARBOR_HALF_Z
	var harbor_south := CityConfig.HARBOR_HALF_Z
	_add_solid(ground, Vector3(x1 - CORE_HALF, 0.4, harbor_north - z0),
		Vector3((x1 + CORE_HALF) * 0.5, GROUND_Y, (z0 + harbor_north) * 0.5),
		asphalt, body)
	_add_solid(ground, Vector3(x1 - CORE_HALF, 0.4, z1 - harbor_south),
		Vector3((x1 + CORE_HALF) * 0.5, GROUND_Y, (harbor_south + z1) * 0.5),
		asphalt, body)
	_add_solid(ground, Vector3(x1 - CityConfig.HARBOR_MAX_X, 0.4, harbor_south * 2.0),
		Vector3((x1 + CityConfig.HARBOR_MAX_X) * 0.5, GROUND_Y, 0.0),
		asphalt, body)
	# Franja del muelle: de CORE_HALF al borde oeste del agua en todo el ancho
	# de la bahía. Va bajo el tablero del muelle (y = 0.4) y no invade la
	# lámina: a partir de HARBOR_WATER_X sigue sin suelo para hundirse.
	_add_solid(ground, Vector3(CityConfig.HARBOR_WATER_X - CORE_HALF, 0.4,
		CityConfig.HARBOR_HALF_Z * 2.0),
		Vector3((CORE_HALF + CityConfig.HARBOR_WATER_X) * 0.5, GROUND_Y, 0.0),
		asphalt, body)
	_add_solid(ground, Vector3(CORE_HALF * 2.0, 0.4, -CORE_HALF - z0),
		Vector3(0.0, GROUND_Y, (z0 - CORE_HALF) * 0.5), asphalt, body)
	_add_solid(ground, Vector3(CORE_HALF * 2.0, 0.4, z1 - CORE_HALF),
		Vector3(0.0, GROUND_Y, (z1 + CORE_HALF) * 0.5), asphalt, body)
	var concrete := PbrMaterials.concrete()
	_add_solid(ground, Vector3(2.0, WALL_HEIGHT, size.z),
		Vector3(x0 + 1.0, WALL_HEIGHT * 0.5, center.z), concrete, body)
	_add_solid(ground, Vector3(2.0, WALL_HEIGHT, size.z),
		Vector3(x1 - 1.0, WALL_HEIGHT * 0.5, center.z), concrete, body)
	_add_solid(ground, Vector3(size.x, WALL_HEIGHT, 2.0),
		Vector3(center.x, WALL_HEIGHT * 0.5, z0 + 1.0), concrete, body)
	_add_solid(ground, Vector3(size.x, WALL_HEIGHT, 2.0),
		Vector3(center.x, WALL_HEIGHT * 0.5, z1 - 1.0), concrete, body)


static func _add_solid(root: Node3D, size: Vector3, position3: Vector3,
		material: Material, body: StaticBody3D) -> void:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh_instance.mesh = box
	mesh_instance.position = position3
	root.add_child(mesh_instance)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = position3
	body.add_child(collision)
