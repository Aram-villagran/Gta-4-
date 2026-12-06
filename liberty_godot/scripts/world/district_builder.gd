extends Node3D
## Distrito 01: rejilla de 4 × 3 manzanas con calles de 14 m, aceras elevadas,
## edificios con colisión, rampas, pasos de cebra, señalética y mobiliario
## físico. Se genera con semilla fija, así que la escena es idéntica en cada
## ejecución.

const DistrictProps := preload("res://scripts/world/district_props.gd")
const CityGrid := preload("res://scripts/world/city_grid.gd")

const BLOCK_SIZE := 36.0
const STREET_WIDTH := 14.0
## La cuadrícula vive en city_grid.gd; aquí solo se toman sus valores.
const PITCH := CityGrid.PITCH
const COLS := CityGrid.COLS
const ROWS := CityGrid.ROWS
const STREET_X0 := CityGrid.STREET_X0
const STREET_Z0 := CityGrid.STREET_Z0
const SIDEWALK_HEIGHT := 0.18
const ASPHALT_SIZE := 600.0
const SEED := 20261205

var _rng := RandomNumberGenerator.new()
var _asphalt: StandardMaterial3D
var _concrete: StandardMaterial3D
var _paint: StandardMaterial3D
var _facades: Array[StandardMaterial3D] = []
var _neons: Array[StandardMaterial3D] = []
var _light_budget := 8


func _ready() -> void:
	_rng.seed = SEED
	_build_materials()
	_build_ground()
	_build_blocks()
	_build_crosswalks()
	_build_lane_markings()
	_build_ramps()
	_build_props()
	_build_club_facade()


func _street_x(index: int) -> float:
	return STREET_X0 + float(index) * PITCH


func _street_z(index: int) -> float:
	return STREET_Z0 + float(index) * PITCH


func _block_center(col: int, row: int) -> Vector3:
	return CityGrid.block_center(col, row)


func _build_materials() -> void:
	_asphalt = _material(Color(0.045, 0.047, 0.055), 0.92, 0.0)
	_concrete = _material(Color(0.26, 0.26, 0.27), 0.95, 0.0)
	_paint = _material(Color(0.82, 0.82, 0.78), 0.55, 0.0)
	_facades = [
		_material(Color(0.16, 0.17, 0.20), 0.55, 0.15),
		_material(Color(0.22, 0.19, 0.16), 0.65, 0.10),
		_material(Color(0.13, 0.15, 0.18), 0.45, 0.25),
	]
	var neon_colors: Array[Color] = [
		Color(0.95, 0.32, 0.55),
		Color(0.30, 0.78, 1.00),
		Color(1.00, 0.66, 0.28),
	]
	for color in neon_colors:
		var neon := StandardMaterial3D.new()
		neon.albedo_color = Color(0.05, 0.05, 0.06)
		neon.roughness = 0.35
		neon.emission_enabled = true
		neon.emission = color
		neon.emission_energy_multiplier = 3.5
		_neons.append(neon)
		DayNight.register_emissive(neon, 3.5)


func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _build_ground() -> void:
	_add_static_box("Asphalt", Vector3(ASPHALT_SIZE, 0.4, ASPHALT_SIZE),
		Vector3(0.0, -0.2, 0.0), _asphalt)


func _build_blocks() -> void:
	for col in COLS:
		for row in ROWS:
			var center := _block_center(col, row)
			_add_static_box("Sidewalk_%d_%d" % [col, row],
				Vector3(BLOCK_SIZE, SIDEWALK_HEIGHT, BLOCK_SIZE),
				center + Vector3(0.0, SIDEWALK_HEIGHT * 0.5, 0.0), _concrete)
			_build_buildings(center)


func _build_buildings(center: Vector3) -> void:
	var lots: Array = [
		[Vector3(-7.0, 0.0, -7.0), Vector3(20.0, 0.0, 16.0), 10.0, 26.0],
		[Vector3(9.0, 0.0, 8.0), Vector3(12.0, 0.0, 12.0), 6.0, 14.0],
	]
	for index in lots.size():
		var offset: Vector3 = lots[index][0]
		var footprint: Vector3 = lots[index][1]
		var height := _rng.randf_range(lots[index][2], lots[index][3])
		var size := Vector3(footprint.x, height, footprint.z)
		var base := center + offset + Vector3(0.0, SIDEWALK_HEIGHT + height * 0.5, 0.0)
		var facade: StandardMaterial3D = _facades[_rng.randi_range(0, _facades.size() - 1)]
		_add_static_box("Building_%d" % index, size, base, facade)
		_add_box(self, "Roof_%d" % index, Vector3(size.x * 0.35, 1.2, size.z * 0.35),
			base + Vector3(0.0, height * 0.5 + 0.6, 0.0), _concrete)
		_add_neon_band(base, size, index)


func _add_neon_band(base: Vector3, size: Vector3, index: int) -> void:
	var neon: StandardMaterial3D = _neons[_rng.randi_range(0, _neons.size() - 1)]
	var band := Vector3(size.x * 0.62, 0.24, 0.14)
	var position3 := base + Vector3(0.0, -size.y * 0.5 + 3.4, -size.z * 0.5 - 0.09)
	_add_box(self, "Neon_%d" % index, band, position3, neon)
	if _light_budget > 0 and _rng.randf() < 0.45:
		var light := OmniLight3D.new()
		light.name = "NeonLight_%d" % index
		light.position = position3 + Vector3(0.0, 0.6, -0.8)
		light.light_color = neon.emission
		light.light_energy = 1.8
		light.omni_range = 11.0
		light.shadow_enabled = false
		add_child(light)
		DayNight.register_light(light, 1.8)
		_light_budget -= 1


func _build_crosswalks() -> void:
	var transforms: Array[Transform3D] = []
	for col in COLS + 1:
		for row in ROWS + 1:
			var x := _street_x(col)
			var z := _street_z(row)
			for side in [-1.0, 1.0]:
				for bar in range(-2, 3):
					transforms.append(Transform3D(Basis(),
						Vector3(x + float(bar) * 2.4, 0.02, z + side * 8.6)))
					transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5),
						Vector3(x + side * 8.6, 0.02, z + float(bar) * 2.4)))
	_add_multimesh("Crosswalks", Vector3(0.7, 0.02, 3.0), _paint, transforms)


func _build_lane_markings() -> void:
	var transforms: Array[Transform3D] = []
	for col in COLS + 1:
		var x := _street_x(col)
		for k in range(-11, 12):
			var z := float(k) * 7.0
			if _away_from_cross_street(z):
				transforms.append(Transform3D(Basis(), Vector3(x, 0.015, z)))
	for row in ROWS + 1:
		var z := _street_z(row)
		for k in range(-11, 12):
			var x := float(k) * 7.0
			if _away_from_cross_street(x):
				transforms.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, 0.015, z)))
	_add_multimesh("LaneMarkings", Vector3(0.22, 0.02, 3.0), _paint, transforms)


func _away_from_cross_street(value: float) -> bool:
	for row in ROWS + 1:
		if absf(value - _street_z(row)) < 10.0:
			return false
	return true


func _build_ramps() -> void:
	var ramp_rotation := Vector3(-deg_to_rad(12.0), 0.0, 0.0)
	var ramp_z: Array[float] = [-55.0, -5.0, 45.0]
	for z in ramp_z:
		_add_static_box("Ramp_%d" % int(z), Vector3(8.0, 0.4, 6.0),
			Vector3(_street_x(3), 0.55, z), _concrete, ramp_rotation)


func _build_props() -> void:
	DistrictProps.build(self, _concrete)


func _build_club_facade() -> void:
	# Fachada del Club The Triangle en el borde sur de la manzana (25, 0).
	var base_y := SIDEWALK_HEIGHT
	var wall_pos := Vector3(25.0, base_y + 3.5, -16.6)
	_add_static_box("ClubFacade", Vector3(12.0, 7.0, 1.0), wall_pos, _facades[2])

	var neon := _material(Color(0.06, 0.03, 0.08), 0.3, 0.1)
	neon.emission_enabled = true
	neon.emission = Color(1.0, 0.35, 0.75)
	neon.emission_energy_multiplier = 3.0
	DayNight.register_emissive(neon, 3.0)
	_add_box(self, "ClubBand", Vector3(11.0, 0.5, 0.12),
		wall_pos + Vector3(0.0, 1.6, 0.58), neon)

	_add_static_box("ClubDoor", Vector3(2.2, 3.2, 0.3),
		Vector3(25.0, base_y + 1.6, -17.05),
		_material(Color(0.05, 0.04, 0.06), 0.5, 0.4))


func _add_box(parent: Node3D, box_name: String, size: Vector3, position3: Vector3,
		material: Material, rotation3 := Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	instance.position = position3
	instance.rotation = rotation3
	parent.add_child(instance)
	return instance


func _add_static_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material, rotation3 := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	body.rotation = rotation3
	add_child(body)
	var instance := MeshInstance3D.new()
	instance.name = "Mesh"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	instance.mesh = mesh
	body.add_child(instance)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	return body


func _add_multimesh(mesh_name: String, size: Vector3, material: Material,
		transforms: Array[Transform3D]) -> void:
	var instance := MultiMeshInstance3D.new()
	instance.name = mesh_name
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	instance.multimesh = multimesh
	add_child(instance)
