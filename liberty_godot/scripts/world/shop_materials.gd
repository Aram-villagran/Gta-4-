extends RefCounted
## Materiales de los comercios de banqueta: pintura y cubierta de cada barrio, vitrina
## surtida, lámina de la cortina y letras luminosas. Uno solo de cada, compartido por
## toda la ciudad, para que los lotes por celda no crezcan en llamadas de dibujo.

const RooftopDetails := preload("res://scripts/world/rooftop_details.gd")

## Cubierta y las dos pinturas (rótulo y canto) que se reparten en cada barrio.
const LOOKS := {
	&"centro": {"cover": &"marquesina",
		"paints": [Color(0.42, 0.07, 0.11), Color(0.05, 0.27, 0.19)]},
	&"residencial": {"cover": &"toldo",
		"paints": [Color(0.66, 0.11, 0.09), Color(0.80, 0.49, 0.08)]},
	&"industrial": {"cover": &"lamina",
		"paints": [Color(0.09, 0.22, 0.44), Color(0.76, 0.33, 0.06)]},
	&"puerto": {"cover": &"toldo",
		"paints": [Color(0.04, 0.36, 0.45), Color(0.10, 0.20, 0.42)]},
}
const CREAM := Color(0.86, 0.80, 0.66)
const STRIPES := 7
## Energía de noche: el ciclo solar la baja de día.
const ENERGY := 2.0

## Vitrina (px): marco, repisas con mercancía a la izquierda y puerta a la derecha.
const SHOWCASE_SIZE := Vector2i(64, 48)
const SHELF_ROWS: Array[int] = [14, 27, 40]
const DOOR := Rect2i(44, 6, 16, 40)
const GOODS: Array[Color] = [Color(0.72, 0.24, 0.16), Color(0.82, 0.62, 0.20),
	Color(0.24, 0.46, 0.34), Color(0.30, 0.42, 0.62), Color(0.78, 0.74, 0.66)]
const FRAME := Color(0.45, 0.47, 0.50)
const DARK := Color(0.13, 0.11, 0.10)

## Barrio -> una pareja [pintura, material de la cubierta] por cada pintura.
static var _kits: Dictionary = {}
static var _showcase: StandardMaterial3D
static var _shutter: StandardMaterial3D


static func kit(zone: StringName) -> Array:
	if not _kits.has(zone):
		var looks: Array = []
		for color: Color in LOOKS[zone]["paints"]:
			var skin: Material = RooftopDetails.casing()
			match LOOKS[zone]["cover"]:
				&"marquesina":
					skin = PbrMaterials.concrete()
				&"toldo":
					skin = _canvas(color)
			looks.append([_matte(color), skin])
		_kits[zone] = looks
	return _kits[zone]


## Material luminoso registrado en el ciclo solar. Misma precaución que PbrMaterials:
## en herramientas con -s no hay autoloads.
static func glow(color: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var material := _matte(color)
	material.albedo_texture = texture
	material.emission_enabled = true
	material.emission = color if texture == null else Color.BLACK
	material.emission_texture = texture
	material.emission_energy_multiplier = ENERGY
	var tree := Engine.get_main_loop() as SceneTree
	var clock := tree.root.get_node_or_null(^"DayNight") if tree != null else null
	if clock != null:
		clock.call(&"register_emissive", material, ENERGY)
	return material


## Interior surtido que se ve por el vidrio. El BoxMesh da a cada cara un tercio de la U
## y media V: con esta escala, cada cara muestra la vitrina entera.
static func showcase() -> StandardMaterial3D:
	if _showcase == null:
		var image := Image.create(SHOWCASE_SIZE.x, SHOWCASE_SIZE.y, true, Image.FORMAT_RGB8)
		image.fill(FRAME)
		image.fill_rect(Rect2i(2, 2, 40, 44), DARK)
		image.fill_rect(DOOR, DARK.lightened(0.12))
		image.fill_rect(Rect2i(DOOR.position + Vector2i(1, 18), Vector2i(1, 6)), CREAM)
		for row in SHELF_ROWS:
			image.fill_rect(Rect2i(2, row, 40, 2), FRAME.darkened(0.4))
			for column in 10:
				var pick := hash(Vector2i(column, row))
				var tall := 4 + pick % 5
				image.fill_rect(Rect2i(3 + column * 4, row - tall, 3, tall), GOODS[(pick >> 4) % 5])
		image.generate_mipmaps()
		_showcase = glow(Color.WHITE, ImageTexture.create_from_image(image))
		_showcase.uv1_scale = Vector3(3.0, 2.0, 1.0)
		_showcase.roughness = 0.2
	return _showcase


## Lámina acanalada: bandas horizontales fijas al mundo, así no se estira al moverse.
static func shutter() -> StandardMaterial3D:
	if _shutter == null:
		var image := Image.create(1, 8, true, Image.FORMAT_L8)
		for y in 8:
			image.set_pixel(0, y, Color.WHITE * (0.3 if y == 0 else 0.45 + 0.04 * y))
		image.generate_mipmaps()
		_shutter = _matte(Color.WHITE)
		_shutter.albedo_texture = ImageTexture.create_from_image(image)
		_shutter.uv1_triplanar = true
		_shutter.uv1_world_triplanar = true
		_shutter.uv1_scale = Vector3.ONE * 8.0
	return _shutter


## Lona a rayas: dos píxeles sin filtrar que se repiten en cada cara de la caja.
static func _canvas(color: Color) -> StandardMaterial3D:
	var image := Image.create(2, 1, false, Image.FORMAT_RGB8)
	image.set_pixel(0, 0, color)
	image.set_pixel(1, 0, CREAM)
	var material := _matte(Color.WHITE)
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_scale = Vector3(STRIPES * 1.5, 1.0, 1.0)
	return material


static func _matte(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	return material
