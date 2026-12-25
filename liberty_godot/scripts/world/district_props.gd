extends RefCounted
## Mobiliario físico del distrito: farolas, barriles, contenedores y buzones
## repartidos por las aceras como cuerpos rígidos.

const CityConfig := preload("res://scripts/world/city_config.gd")

const OFFSETS: Array[Vector3] = [
	Vector3(-15.0, 0.0, -15.0), Vector3(15.0, 0.0, -15.0),
	Vector3(15.0, 0.0, 15.0), Vector3(-15.0, 0.0, 15.0),
	Vector3(0.0, 0.0, -15.5),
]
const MAX_LAMP_LIGHTS := 10

static var _lamp_materials: Dictionary = {}
static var _lamp_lights := 0


static func build(parent: Node3D, concrete: StandardMaterial3D) -> void:
	var row_count := CityConfig.CORE_ROW_MAX - CityConfig.CORE_ROW_MIN + 1
	for col in range(CityConfig.CORE_COL_MIN, CityConfig.CORE_COL_MAX + 1):
		for row in range(CityConfig.CORE_ROW_MIN, CityConfig.CORE_ROW_MAX + 1):
			var center := CityConfig.block_center(col, row)
			for k in OFFSETS.size():
				var kind := (col * row_count + row + k) % 4
				_add_prop(parent, kind,
					center + OFFSETS[k] + Vector3(0.0, CityConfig.SIDEWALK_HEIGHT, 0.0),
					"%d_%d_%d" % [col, row, k], concrete)


static func _add_prop(parent: Node3D, kind: int, position3: Vector3, tag: String,
		concrete: StandardMaterial3D) -> void:
	match kind:
		0:
			var lamp := _cylinder_prop(parent, position3, 0.16, 5.0, 140.0, concrete, tag)
			_add_lamp_head(lamp)
		1:
			# El barril se mueve: material con UV de malla y tinte rojo propio.
			var red := PbrMaterials.metal_uv(1.0).duplicate() as StandardMaterial3D
			red.albedo_color = Color(0.55, 0.14, 0.12)
			_cylinder_prop(parent, position3, 0.22, 0.75, 45.0, red, tag)
		2:
			_cylinder_prop(parent, position3, 0.32, 0.9, 20.0,
				PbrMaterials.metal_uv(2.0), tag)
		_:
			# Buzón móvil: la copia permite teñirlo sin alterar el metal común.
			var yellow := PbrMaterials.metal_uv(1.5).duplicate() as StandardMaterial3D
			yellow.albedo_color = Color(0.72, 0.53, 0.12)
			_box_prop(parent, position3, Vector3(1.8, 0.9, 0.35), 70.0, yellow, tag)


static func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


## Bombilla de una ola: enciende a la vez que la luz de su farola.
static func _bulb_material(wave: int) -> StandardMaterial3D:
	if not _lamp_materials.has(wave):
		var glow := _material(Color(0.95, 0.86, 0.58), 0.4, 0.0)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.82, 0.45)
		glow.emission_energy_multiplier = 4.0
		DayNight.register_emissive(glow, 4.0, wave)
		_lamp_materials[wave] = glow
	return _lamp_materials[wave]


## Cabeza luminosa de farola: bombilla emisiva y, en las primeras, una luz real
## que el ciclo solar apaga de día y enciende de noche.
static func _add_lamp_head(body: RigidBody3D) -> void:
	var wave: int = DayNight.wave_at(body.global_position)
	var bulb := MeshInstance3D.new()
	bulb.name = "LampBulb"
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.42
	sphere.radial_segments = 10
	sphere.rings = 5
	sphere.material = _bulb_material(wave)
	bulb.mesh = sphere
	bulb.position = Vector3(0.0, 2.62, 0.0)
	body.add_child(bulb)

	if _lamp_lights < MAX_LAMP_LIGHTS:
		_lamp_lights += 1
		var light := OmniLight3D.new()
		light.name = "LampLight"
		light.light_color = Color(1.0, 0.82, 0.5)
		light.omni_range = 18.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 15.0
		light.distance_fade_shadow = 15.0
		light.position = Vector3(0.0, 2.55, 0.0)
		body.add_child(light)
		DayNight.register_light(light, 2.4, wave)


static func _cylinder_prop(parent: Node3D, position3: Vector3, radius: float,
		height: float, mass: float, material: StandardMaterial3D, tag: String) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "PropCylinder_" + tag
	body.mass = mass
	body.position = position3 + Vector3(0.0, height * 0.5, 0.0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	body.add_child(collision)
	body.linear_damp = 0.2
	body.angular_damp = 0.5
	parent.add_child(body)
	# Nace en reposo sobre la acera: dormido no cuesta solver y despierta solo
	# al recibir un golpe.
	body.sleeping = true
	return body


static func _box_prop(parent: Node3D, position3: Vector3, size: Vector3, mass: float,
		material: StandardMaterial3D, tag: String) -> void:
	var body := RigidBody3D.new()
	body.name = "PropBox_" + tag
	body.mass = mass
	body.position = position3 + Vector3(0.0, size.y * 0.5, 0.0)
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	body.linear_damp = 0.2
	body.angular_damp = 0.5
	parent.add_child(body)
	# Igual que los cilindros: reposo inicial sin coste de simulación.
	body.sleeping = true
