class_name PbrMaterials
extends RefCounted
## Biblioteca compartida de materiales PBR texturizados del distrito.
## Todas las texturas son CC0, 1K, y se cargan de forma perezosa: cada factory
## devuelve una instancia cacheada para no duplicar materiales ni registros de
## emisión. El mapeo es triplanar en espacio de mundo, así que estos materiales
## están pensados para geometría estática (edificios, suelo, mobiliario fijo).
## Todas comparten las mismas opciones de StandardMaterial3D, salvo las
## fachadas, que añaden emisión; no se crea ningún shader propio por material.

const _POLY := "res://assets/polyhaven/"
const _AMBIENT := "res://assets/ambientcg/"
const FACADE_IDS: Array[String] = ["009", "012", "014"]
const FACADE_EMISSION := 1.4
const FACADE_TILE_METERS := 30.0
const WET_TINT := Color(0.48, 0.49, 0.53)
const WET_ROUGHNESS := 0.5
## F0 dieléctrico del asfalto seco (0,5 = 4 %) y lo que sube con lluvia y de
## noche: el Fresnel de Schlick del motor hace el resto en ángulos rasantes,
## sin SSR ni clearcoat (ningún pase ni lóbulo extra).
const DRY_SPECULAR := 0.5
const WET_SPECULAR_GAIN := 0.3
const NIGHT_SPECULAR_GAIN := 0.12

## Claves: "asphalt", "sidewalk", "concrete", "brick", "block_wall", "plaster",
## "metal", "wood", "roof" y "facade_<fachada>_<ola>".
static var _cache: Dictionary = {}
static var _wet_amount := 0.0
static var _night_amount := 0.0


## Asfalto de calzada: baldosa de 6 m, sin metal, tono gris oscuro enfriado.
static func asphalt() -> StandardMaterial3D:
	if not _cache.has("asphalt"):
		var material := _textured(_POLY + "asphalt_02/", "asphalt_02_diff_1k.jpg",
			"asphalt_02_nor_gl_1k.jpg", "asphalt_02_rough_1k.jpg",
			6.0, 0.0, Color(0.55, 0.56, 0.60))
		_remember_wet_base(material)
		_cache["asphalt"] = material
		_apply_wet(material, _wet_amount)
	return _cache["asphalt"]


## Cada variante de asfalto guarda su propia base seca en metadatos: así
## set_wet() no depende del orden en que se creen los materiales tintados.
static func _remember_wet_base(material: StandardMaterial3D) -> void:
	if not material.has_meta("wet_base"):
		material.set_meta("wet_base", [material.albedo_color, material.roughness])


## Asfalto con UV de malla para la calzada del distrito (un BoxMesh de tamaño
## fijo): mismo aspecto que el triplanar, sin sus tres muestras por mapa.
## `tiles` = lados del suelo / 6 m de baldosa.
static func asphalt_uv(tiles: float) -> StandardMaterial3D:
	var material := _cached_uv("asphalt", _POLY + "asphalt_02/",
		"asphalt_02_diff_1k.jpg", "asphalt_02_nor_gl_1k.jpg",
		"asphalt_02_rough_1k.jpg", tiles, 0.0, Color(0.55, 0.56, 0.60))
	_remember_wet_base(material)
	_apply_wet(material, _wet_amount)
	return material


## Banqueta de losas rectangulares: baldosa de 2 m.
static func sidewalk() -> StandardMaterial3D:
	return _cached("sidewalk", _POLY + "rectangular_paving/",
		"rectangular_paving_diff_1k.jpg", "rectangular_paving_nor_gl_1k.jpg",
		"rectangular_paving_rough_1k.jpg", 2.0, 0.0, Color(0.88, 0.87, 0.84))


## Concreto liso: baldosa de 4 m.
static func concrete() -> StandardMaterial3D:
	return _cached("concrete", _POLY + "concrete/", "concrete_diff_1k.jpg",
		"concrete_nor_gl_1k.jpg", "concrete_rough_1k.jpg",
		4.0, 0.0, Color(0.86, 0.86, 0.87))


## Ladrillo visto: baldosa de 3 m.
static func brick() -> StandardMaterial3D:
	return _cached("brick", _POLY + "brick_4/", "brick_4_diff_1k.jpg",
		"brick_4_nor_gl_1k.jpg", "brick_4_rough_1k.jpg",
		3.0, 0.0, Color.WHITE)


## Muro de bloques de concreto: baldosa de 3 m.
static func block_wall() -> StandardMaterial3D:
	return _cached("block_wall", _POLY + "concrete_block_wall_02/",
		"concrete_block_wall_02_diff_1k.jpg",
		"concrete_block_wall_02_nor_gl_1k.jpg",
		"concrete_block_wall_02_rough_1k.jpg", 3.0, 0.0, Color(0.9, 0.9, 0.9))


## Yeso gris de fachada: baldosa de 3 m.
static func plaster() -> StandardMaterial3D:
	return _cached("plaster", _POLY + "grey_plaster_02/",
		"grey_plaster_02_diff_1k.jpg", "grey_plaster_02_nor_gl_1k.jpg",
		"grey_plaster_02_rough_1k.jpg", 3.0, 0.0, Color.WHITE)


## Placa metálica: baldosa de 2 m y metalness alto.
static func metal() -> StandardMaterial3D:
	return _cached("metal", _POLY + "metal_plate_02/",
		"metal_plate_02_diff_1k.jpg", "metal_plate_02_nor_gl_1k.jpg",
		"metal_plate_02_rough_1k.jpg", 2.0, 0.85, Color(0.78, 0.80, 0.84))


## Madera de grano fino; el mapa de color se llama _col_ y no _diff_.
static func wood() -> StandardMaterial3D:
	return _cached("wood", _POLY + "fine_grained_wood/",
		"fine_grained_wood_col_1k.jpg", "fine_grained_wood_nor_gl_1k.jpg",
		"fine_grained_wood_rough_1k.jpg", 2.0, 0.0, Color.WHITE)


## Techo de placa metálica oscurecida: misma configuración que metal().
static func roof() -> StandardMaterial3D:
	return _cached("roof", _POLY + "metal_plate_02/",
		"metal_plate_02_diff_1k.jpg", "metal_plate_02_nor_gl_1k.jpg",
		"metal_plate_02_rough_1k.jpg", 2.0, 0.85, Color(0.22, 0.23, 0.25))


## Fachada con ventanas emisivas; 0 = Facade009, 1 = Facade012, 2 = Facade014.
## La emisión se registra en DayNight para que suba al anochecer, en la ola `wave`.
static func facade(index: int, wave: int) -> StandardMaterial3D:
	var slot := clampi(index, 0, FACADE_IDS.size() - 1)
	var key := "facade_%d_%d" % [slot, wave]
	if not _cache.has(key):
		var id: String = FACADE_IDS[slot]
		var dir := _AMBIENT + "Facade%s/Facade%s_1K-JPG_" % [id, id]
		# Las fotos de ambientCG abarcan una crujía de ~30 m con ventanas de
		# alrededor de un metro; mapearlas cada 8 m convertía las ventanas en
		# un microenrejado blanco.
		var material := _textured(dir, "Color.jpg", "NormalGL.jpg",
			"Roughness.jpg", FACADE_TILE_METERS, 0.0, Color.WHITE)
		material.emission_enabled = true
		material.emission_texture = load(dir + "Emission.jpg")
		# Por defecto la emisión SUMA el color a la textura, y el blanco lavaba
		# toda la fachada; en MULTIPLY solo brillan los píxeles de la textura.
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		material.emission = Color.WHITE
		material.emission_energy_multiplier = FACADE_EMISSION
		# get_node_or_null en lugar del identificador de autoload: así la
		# biblioteca también compila en herramientas con -s (sin autoloads).
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			var day_night := tree.root.get_node_or_null("DayNight")
			if day_night != null and day_night.has_method("register_emissive"):
				day_night.call("register_emissive", material, FACADE_EMISSION, wave)
		_cache[key] = material
	return _cache[key]


## Variantes con UV de malla para objetos que se mueven: el triplanar de mundo
## se queda clavado al suelo al desplazar el objeto, así que estos props usan
## las UV de la malla. `repeat` son repeticiones por cara del BoxMesh.
static func metal_uv(repeat := 2.0) -> StandardMaterial3D:
	return _cached_uv("metal_uv", _POLY + "metal_plate_02/",
		"metal_plate_02_diff_1k.jpg", "metal_plate_02_nor_gl_1k.jpg",
		"metal_plate_02_rough_1k.jpg", repeat, 0.85, Color(0.62, 0.64, 0.68))


static func wood_uv(repeat := 2.0) -> StandardMaterial3D:
	return _cached_uv("wood_uv", _POLY + "fine_grained_wood/",
		"fine_grained_wood_col_1k.jpg", "fine_grained_wood_nor_gl_1k.jpg",
		"fine_grained_wood_rough_1k.jpg", repeat, 0.0, Color(0.72, 0.6, 0.45))


static func concrete_uv(repeat := 2.0) -> StandardMaterial3D:
	return _cached_uv("concrete_uv", _POLY + "concrete/", "concrete_diff_1k.jpg",
		"concrete_nor_gl_1k.jpg", "concrete_rough_1k.jpg", repeat, 0.0,
		Color(0.8, 0.8, 0.82))


## Humedad del asfalto: 0 seco, 1 encharcado. Oscurece el albedo y baja la
## rugosidad multiplicando la textura. Al crearse el asfalto se guardan el
## color y la rugosidad base para poder volver al estado seco. `night` (0..1)
## sube el especular para recoger farolas y faros; solo escribe si cambia.
static func set_wet(amount: float, night := 0.0) -> void:
	var wet := clampf(amount, 0.0, 1.0)
	var dark := clampf(night, 0.0, 1.0)
	if is_equal_approx(wet, _wet_amount) and is_equal_approx(dark, _night_amount):
		return
	_wet_amount = wet
	_night_amount = dark
	# Cubre tanto el asfalto triplanar como su variante con UV de malla.
	for key in _cache:
		if String(key).begins_with("asphalt"):
			_apply_wet(_cache[key], _wet_amount)


## Especular del asfalto para una humedad y una noche dadas (0,5..0,92).
static func asphalt_specular(wet: float, night: float) -> float:
	return clampf(DRY_SPECULAR + WET_SPECULAR_GAIN * wet
		+ NIGHT_SPECULAR_GAIN * night * (0.5 + 0.5 * wet), 0.0, 1.0)


static func _apply_wet(material: StandardMaterial3D, amount: float) -> void:
	if not material.has_meta("wet_base"):
		return
	var base: Array = material.get_meta("wet_base")
	var color: Color = base[0]
	material.albedo_color = color.lerp(color * WET_TINT, amount)
	material.roughness = lerpf(base[1], WET_ROUGHNESS, amount)
	material.metallic_specular = asphalt_specular(amount, _night_amount)


static func _cached(key: String, dir: String, diff: String, normal: String,
		rough: String, meters: float, metallic: float, tint: Color) -> StandardMaterial3D:
	if not _cache.has(key):
		_cache[key] = _textured(dir, diff, normal, rough, meters, metallic, tint)
	return _cache[key]


## Igual que _cached, pero con UV de malla (sin triplanar) para props móviles.
## La clave incluye `repeat`: metal_uv(1) y metal_uv(2) son materiales distintos.
static func _cached_uv(key: String, dir: String, diff: String, normal: String,
		rough: String, repeat: float, metallic: float, tint: Color) -> StandardMaterial3D:
	var cache_key := "%s_%.2f" % [key, repeat]
	if not _cache.has(cache_key):
		var material := _textured(dir, diff, normal, rough, 1.0, metallic, tint)
		material.uv1_triplanar = false
		material.uv1_world_triplanar = false
		material.uv1_scale = Vector3.ONE * repeat
		_cache[cache_key] = material
	return _cache[cache_key]


## Punto único de construcción: idénticas opciones para todos los materiales,
## cambiando solo texturas, tinte y metallic. La escala de UV1 en triplanar de
## mundo son repeticiones por metro, así que se invierte el tamaño de baldosa
## pedido (6 m de baldosa -> uv1_scale 1/6).
static func _textured(dir: String, diff: String, normal: String, rough: String,
		meters: float, metallic: float, tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(dir + diff)
	material.albedo_color = tint
	material.normal_enabled = true
	material.normal_texture = load(dir + normal)
	material.roughness_texture = load(dir + rough)
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness = 1.0
	material.metallic = metallic
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.uv1_triplanar_sharpness = 4.0
	material.uv1_scale = Vector3.ONE * (1.0 / maxf(meters, 0.01))
	return material
