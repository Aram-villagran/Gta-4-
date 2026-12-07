extends RefCounted
## Desgaste de la calzada: manchas de aceite y rodadura como calcomanías Decal
## con tope fijo. Se reparten por los cruces de la cuadrícula con semilla
## determinista y se desvanecen con la distancia para no costar de lejos.

const CityGrid := preload("res://scripts/world/city_grid.gd")

const MAX_DECALS := 24
const DECAL_SIZE := 7.0
const DECAL_HEIGHT := 0.6


static func build(parent: Node3D, rng_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var texture := _wear_texture(rng_seed)
	var placed := 0
	for col in CityGrid.COLS + 1:
		for row in CityGrid.ROWS + 1:
			for k in 2:
				if placed >= MAX_DECALS:
					return
				var site := Vector3(
					CityGrid.STREET_X0 + float(col) * CityGrid.PITCH, 0.32,
					CityGrid.STREET_Z0 + float(row) * CityGrid.PITCH)
				site += Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-7.0, 7.0))
				_add_decal(parent, "Wear_%d" % placed, site, texture)
				placed += 1


## Una textura de manchas basta para las 24 calcomanías: ruido determinista
## con alfa suave, generado en memoria (sin assets nuevos).
static func _wear_texture(rng_seed: int) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.seed = rng_seed
	noise.frequency = 0.055
	noise.fractal_octaves = 3
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var value := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var alpha := smoothstep(0.55, 0.8, value) * 0.55
			image.set_pixel(x, y, Color(0.16, 0.14, 0.12, alpha))
	return ImageTexture.create_from_image(image)


static func _add_decal(parent: Node3D, decal_name: String, position3: Vector3,
		texture: Texture2D) -> void:
	var decal := Decal.new()
	decal.name = decal_name
	decal.texture_albedo = texture
	decal.size = Vector3(DECAL_SIZE, DECAL_HEIGHT, DECAL_SIZE)
	decal.albedo_mix = 0.7
	decal.position = position3
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 70.0
	decal.distance_fade_length = 20.0
	parent.add_child(decal)
