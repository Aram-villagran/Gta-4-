extends Node3D
## Distrito 01: rejilla de 4 × 3 manzanas con calles de 14 m, aceras elevadas,
## edificios con colisión, rampas, pasos de cebra, señalética y mobiliario
## físico. Se genera con semilla fija, así que la escena es idéntica en cada
## ejecución.

const DistrictProps := preload("res://scripts/world/district_props.gd")
const CityGrid := preload("res://scripts/world/city_grid.gd")
const RoadWear := preload("res://scripts/world/road_wear.gd")
const StaticBatch := preload("res://scripts/world/static_batch.gd")
const Occluders := preload("res://scripts/world/occluders.gd")
const RenderOpt := preload("res://scripts/world/render_optimizer.gd")
const Economy := preload("res://scripts/world/district_economy_solver.gd")
const FacadeAccess := preload("res://scripts/world/facade_access.gd")
const TriangleEgg := preload("res://scripts/world/triangle_easter_egg.gd")
const Building := preload("res://scripts/world/building_variety_solver.gd")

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
## Alto del volumen técnico de azotea y probabilidad de que un neón dé luz.
const ROOFTOP_HEIGHT := 1.2
const NEON_LIGHT_CHANCE := 0.45

var _asphalt: StandardMaterial3D
var _concrete: StandardMaterial3D
var _roof: StandardMaterial3D
var _paint: StandardMaterial3D
var _facades: Array[StandardMaterial3D] = []
var _neons: Array[StandardMaterial3D] = []
var _light_budget := 8


func _ready() -> void:
	StaticBatch.reset()
	_build_materials()
	_build_ground()
	_build_blocks()
	_build_crosswalks()
	_build_lane_markings()
	RoadWear.build(self, SEED)
	_build_ramps()
	_build_props()
	_build_club_facade()
	StaticBatch.flush(self)
	RenderOpt.optimize_world(self)


func _street_x(index: int) -> float:
	return STREET_X0 + float(index) * PITCH


func _street_z(index: int) -> float:
	return STREET_Z0 + float(index) * PITCH


func _block_center(col: int, row: int) -> Vector3:
	return CityGrid.block_center(col, row)


func _build_materials() -> void:
	# La calzada es una sola caja grande: con UV de malla ahorra las tres muestras
	# del triplanar y sus caras laterales quedan bajo tierra. La banqueta sigue
	# en triplanar porque el BoxMesh da UV 0..1 por cara y el cordón de 0,18 m
	# salía con la baldosa comprimida.
	_asphalt = PbrMaterials.asphalt_uv(ASPHALT_SIZE / 6.0)
	_concrete = PbrMaterials.sidewalk()
	_roof = PbrMaterials.roof()
	_paint = _material(Color(0.82, 0.82, 0.78), 0.55, 0.0)
	_facades = [
		PbrMaterials.facade(0),
		PbrMaterials.facade(1),
		PbrMaterials.facade(2),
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
			_build_buildings(center, col, row)


## Dos solares con planta, altura, azotea, neón y fachada de
## BuildingVarietySolver: los mismos que levanta chunk_builder.gd en streaming.
func _build_buildings(center: Vector3, col: int, row: int) -> void:
	var level := Economy.level_of(Economy.district_of(col, row))
	var cornice := Economy.cornice_height(level)
	var overhang := Economy.cornice_overhang(level)
	for index in Building.LOT_OFFSETS.size():
		var plan: Vector2 = Building.footprint(col, row, index)
		var height: float = Building.height(col, row, index)
		var size := Vector3(plan.x, height, plan.y)
		var base := center + Building.LOT_OFFSETS[index] \
			+ Vector3(0.0, SIDEWALK_HEIGHT + height * 0.5, 0.0)
		var facade: StandardMaterial3D = _facades[Building.facade_slot(col, row, index)]
		_add_static_box("Building_%d" % index, size, base, facade)
		# Misma caja maciza que el edificio, solo para occlusion culling.
		Occluders.add_box(self, size, base)
		var roof_frac: float = Building.rooftop_scale(col, row, index)
		_add_box(Vector3(size.x * roof_frac, ROOFTOP_HEIGHT, size.z * roof_frac),
			base + Vector3(0.0, (height + ROOFTOP_HEIGHT) * 0.5, 0.0), _roof)
		_add_box(Vector3(size.x * overhang, cornice, size.z * overhang),
			base + Vector3(0.0, height * 0.5 + cornice * 0.5, 0.0), _roof)
		if Building.has_neon(col, row, index, height):
			_add_neon_band(base, size, Vector3i(col, row, index))
		if index == 0 and Economy.has_access(col, row):
			_add_access(base, size, col, row)


## Portal funcional en la cara sur del lote: el resto de la fachada va batcheada.
func _add_access(base: Vector3, size: Vector3, col: int, row: int) -> void:
	var access = FacadeAccess.new()
	access.name = "FacadeAccess_%d_%d" % [col, row]
	access.position = base + Vector3(0.0, -size.y * 0.5 + 1.05, -size.z * 0.5 - 0.06)
	add_child(access)
	access.setup(Economy.access_kind(col, row))


## `lot` = (col, row, solar): el color y la luz salen del hash del solar.
func _add_neon_band(base: Vector3, size: Vector3, lot: Vector3i) -> void:
	var tint: float = Building.hash01(lot.x, lot.y, lot.z, Building.SALT_NEON_COLOR)
	var neon: StandardMaterial3D = _neons[int(tint * float(_neons.size())) % _neons.size()]
	var band := Vector3(size.x * 0.62, 0.24, 0.14)
	var position3 := base + Vector3(0.0, -size.y * 0.5 + 3.4, -size.z * 0.5 - 0.09)
	_add_box(band, position3, neon)
	var lit: float = Building.hash01(lot.x, lot.y, lot.z, Building.SALT_NEON_LIGHT)
	if _light_budget > 0 and lit < NEON_LIGHT_CHANCE:
		var light := OmniLight3D.new()
		light.name = "NeonLight_%d" % lot.z
		light.position = position3 + Vector3(0.0, 0.6, -0.8)
		light.light_color = neon.emission
		light.light_energy = 1.8
		light.omni_range = 11.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 45.0
		light.distance_fade_length = 15.0
		light.distance_fade_shadow = 15.0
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
			Vector3(_street_x(3), 0.55, z), PbrMaterials.concrete(), ramp_rotation)


func _build_props() -> void:
	DistrictProps.build(self, PbrMaterials.concrete_uv())


func _build_club_facade() -> void:
	# Fachada del Club The Triangle en el borde sur de la manzana (25, 0).
	var base_y := SIDEWALK_HEIGHT
	var wall_pos := Vector3(25.0, base_y + 3.5, -16.6)
	_add_static_box("ClubFacade", Vector3(12.0, 7.0, 1.0), wall_pos,
		PbrMaterials.plaster())

	var neon := _material(Color(0.06, 0.03, 0.08), 0.3, 0.1)
	neon.emission_enabled = true
	neon.emission = Color(1.0, 0.35, 0.75)
	neon.emission_energy_multiplier = 3.0
	DayNight.register_emissive(neon, 3.0)
	_add_box(Vector3(11.0, 0.5, 0.12), wall_pos + Vector3(0.0, 1.6, 0.58), neon)

	_add_static_box("ClubDoor", Vector3(2.2, 3.2, 0.3),
		Vector3(25.0, base_y + 1.6, -17.05),
		_material(Color(0.05, 0.04, 0.06), 0.5, 0.4))

	# Easter egg: puerta de servicio camuflada en el extremo este de la fachada.
	var egg = TriangleEgg.new()
	egg.position = Vector3(30.0, base_y, -17.15)
	add_child(egg)
	egg.build()


## Caja solo visual: entra en el lote estático de su material.
func _add_box(size: Vector3, position3: Vector3, material: Material,
		rotation3 := Vector3.ZERO) -> void:
	StaticBatch.add(size, position3, material, rotation3)


## Caja con colisión: el cuerpo físico se queda aquí y la malla va al lote.
func _add_static_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material, rotation3 := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	body.rotation = rotation3
	add_child(body)
	StaticBatch.add(size, position3, material, rotation3)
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
	# Marcas viales a ras de suelo: su sombra no se ve y cuesta en cada split.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
