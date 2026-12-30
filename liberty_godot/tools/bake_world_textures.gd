extends SceneTree
## Hornea los .jpg de Poly Haven en dos Texture2DArray comprimidos (BC7) que comparte
## toda la arquitectura del corredor: así un sector entero cabe en un solo material.
##   world_albedo_rough.res: RGB = albedo sRGB, A = rugosidad
##   world_normal_ao.res:    RG = normal (OpenGL), B = oclusión
## Uso: godot --path liberty_godot --resolution 64x64 --script res://tools/bake_world_textures.gd (con ventana: en headless el recurso sale vacío)

const SIZE := 1024
const SRC := "res://assets/pbr/src/"
const OUT := "res://assets/pbr/"
## El orden es el índice de capa: debe coincidir con MeshForge.Layer.
const LAYERS: Array[String] = [
	"asphalt_02", "concrete_pavement", "concrete_floor_worn_001", "gravelly_sand",
	"brown_mud_dry", "rock_face_03", "sandstone_blocks_08", "painted_plaster_wall",
	"red_bricks_04", "brick_wall_003", "painted_metal_shutter", "corrugated_iron",
	"clay_roof_tiles_02", "cliff_side", "beige_wall_001",
]


func _init() -> void:
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	for i in LAYERS.size():
		var maps := _sources(LAYERS[i], i)
		albedo.append(_pack(maps[0], maps[2], 1, true))
		normal.append(_pack(maps[1], maps[2], 0, false))
		print("capa ", i, " ", LAYERS[i])
	_store(albedo, OUT + "world_albedo_rough.res")
	_store(normal, OUT + "world_normal_ao.res")
	quit()


func _store(images: Array[Image], path: String) -> void:
	var array := Texture2DArray.new()
	var error := array.create_from_images(images)
	if error == OK:
		error = ResourceSaver.save(array, path, ResourceSaver.FLAG_COMPRESS)
	print(path, " error=", error)


## [albedo, normal, arm]; si falta una descarga se sustituye por ruido de 5 octavas.
func _sources(id: String, layer: int) -> Array[Image]:
	var out: Array[Image] = []
	for map: String in ["Diffuse", "nor_gl", "arm"]:
		var image := Image.new()
		var path := SRC + "%s_%s.jpg" % [id, map]
		if not FileAccess.file_exists(path) or image.load(ProjectSettings.globalize_path(path)) != OK:
			push_warning("Sin %s: uso textura procedural" % path)
			image = _procedural(map, layer)
		image.convert(Image.FORMAT_RGBA8)
		if image.get_width() != SIZE:
			image.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		out.append(image)
	return out


func _procedural(map: String, layer: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 100 + layer
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var height := noise.get_seamless_image(SIZE, SIZE)
	if map == "nor_gl":
		height.convert(Image.FORMAT_RGBA8)
		height.bump_map_to_normal_map(4.0)
	return height


## Une el color (o la normal) con el canal pedido del mapa ARM.
func _pack(base: Image, arm: Image, channel: int, to_alpha: bool) -> Image:
	var pixels := base.get_data()
	var extra := arm.get_data()
	var target := 3 if to_alpha else 2
	for i in range(0, pixels.size(), 4):
		pixels[i + target] = extra[i + channel]
	var out := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, pixels)
	out.generate_mipmaps()
	out.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
	return out
