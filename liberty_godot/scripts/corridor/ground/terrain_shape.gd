extends RefCounted
## Relieve del corredor como función pura de (x, z). El valle es plano y las sierras
## se levantan afuera: Cerro Grande, Sierra de Juárez y Franklin Mountains.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")

const EDGE := 700.0
const BERM_END := 760.0
const STAR := Vector2(-60.0, -8050.0)
const STAR_HEIGHT := 230.0
const DUNE_TOP := 2.5
## Lomas que cierran el horizonte.
const HILLS := 95.0
## Crestas: { a, b, height, width }. Un cerro suelto es una cresta corta.
const RIDGES: Array[Dictionary] = [
	{"a": Vector2(-1960, 4560), "b": Vector2(-1840, 4840), "height": 285.0, "width": 980.0},
	{"a": Vector2(-1500, -2300), "b": Vector2(-2700, -3700), "height": 390.0, "width": 950.0},
	{"a": Vector2(-2700, -3700), "b": Vector2(-3300, -5600), "height": 470.0, "width": 1050.0},
	{"a": Vector2(-3000, -8350), "b": Vector2(-900, -8850), "height": 560.0, "width": 1500.0},
	{"a": Vector2(-900, -8850), "b": Vector2(900, -8950), "height": 610.0, "width": 1650.0},
	{"a": Vector2(900, -8950), "b": Vector2(2600, -9400), "height": 520.0, "width": 1500.0},
	{"a": Vector2(3300, -3000), "b": Vector2(3700, 200), "height": 190.0, "width": 900.0},
	{"a": Vector2(-3300, 700), "b": Vector2(-3600, 2400), "height": 230.0, "width": 900.0},
	# Cerro Coronel al oriente y Santa Rosa al sur, dentro de la mancha urbana.
	{"a": Vector2(1330, 4980), "b": Vector2(1420, 5230), "height": 175.0, "width": 560.0},
	{"a": Vector2(-260, 7280), "b": Vector2(80, 7340), "height": 150.0, "width": 620.0},
	{"a": Vector2(2700, 3300), "b": Vector2(3300, 5600), "height": 260.0, "width": 950.0},
]

static var _ridged := _make_noise(FastNoiseLite.FRACTAL_RIDGED, 0.0011, 5)
static var _soft := _make_noise(FastNoiseLite.FRACTAL_FBM, 0.004, 3)
static var _grain := _make_noise(FastNoiseLite.FRACTAL_FBM, 0.03, 2)
## Corrección medida una sola vez para que la estrella quede apoyada en la ladera.
static var _star_fix := STAR_HEIGHT - _mountain(STAR.x, STAR.y)


static func _make_noise(fractal: FastNoiseLite.FractalType, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = 1911
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = fractal
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise


## Suelo físico: 0 en el valle y relieve fuera de él.
static func height(x: float, z: float) -> float:
	var away := _outside(x, z)
	if away <= 0.0:
		return 0.0
	var pin := exp(-Vector2(x, z).distance_squared_to(STAR) / 90000.0)
	return _mountain(x, z) + _star_fix * pin * smoothstep(0.0, 300.0, away)


## Distancia hacia afuera del rectángulo plano.
static func _outside(x: float, z: float) -> float:
	var over := Vector2(maxf(absf(x) - EDGE, 0.0), maxf(maxf(Map.Z_NORTH - z, z - Map.Z_SOUTH), 0.0))
	return over.length()


static func _mountain(x: float, z: float) -> float:
	var away := _outside(x, z)
	var rough := _grain.get_noise_2d(x, z)
	var berm := smoothstep(0.0, BERM_END - EDGE, away) * (4.2 + rough * 3.4)
	var fold := _soft.get_noise_2d(x, z) * 0.5 + 0.5
	var spine := _ridged.get_noise_2d(x, z) * 0.5 + 0.5
	var hills := smoothstep(60.0, 1500.0, away) * HILLS * (0.25 + 0.75 * spine) + smoothstep(40.0, 260.0, away) * fold * 9.0
	var peak := 0.0
	for ridge: Dictionary in RIDGES:
		peak = maxf(peak, _ridge(ridge, x, z, spine))
	# Las faldas mueren antes de llegar al valle para no invadir la ciudad.
	return berm + maxf(hills, peak * smoothstep(40.0, 520.0, away) + hills * 0.35)


static func _ridge(ridge: Dictionary, x: float, z: float, spine: float) -> float:
	var p := Vector2(x, z)
	var near := Geometry2D.get_closest_point_to_segment(p, ridge["a"], ridge["b"])
	var t := 1.0 - p.distance_to(near) / float(ridge["width"])
	if t <= 0.0:
		return 0.0
	# Perfil cóncavo de sierra desértica: abanico tendido abajo y cantil arriba.
	var body := lerpf(t * t, t, 0.35)
	return float(ridge["height"]) * body * (0.64 + 0.66 * spine * (0.4 + 0.6 * (1.0 - absf(t * 2.0 - 1.0))) + 0.16 * spine * t)


## Dunas y lomos bajos junto a la carretera: solo se ven, no se pisan.
static func dune(x: float, z: float) -> float:
	var inset := minf(absf(x) - Layout.FLAT_SIDE, minf(z - Map.Z_JUAREZ, Map.Z_CHIHUAHUA - z))
	var stop := Layout.STOP_PAD
	var gap := Vector2(maxf(maxf(stop.position.x - x, x - stop.end.x), 0.0),
		maxf(maxf(stop.position.y - z, z - stop.end.y), 0.0)).length()
	inset = minf(inset, gap)
	if inset <= 0.0 or absf(x) > EDGE + 50.0:
		return 0.0
	var wave := _soft.get_noise_2d(x * 1.6, z * 0.9) * 0.9 + 0.35
	var ripple := _grain.get_noise_2d(x, z) * 0.28
	return clampf((wave * 1.7 + ripple) * 2.2 - 0.3, 0.0, DUNE_TOP) * smoothstep(0.0, 60.0, inset) * (1.0 - smoothstep(EDGE - 40.0, EDGE + 10.0, absf(x)))


## Lo que se dibuja dentro de las celdas: berma más dunas.
static func near(x: float, z: float) -> float:
	return height(x, z) + dune(x, z)


static func slope_normal(sample: Callable, x: float, z: float, step: float) -> Vector3:
	var dx: float = sample.call(x + step, z) - sample.call(x - step, z)
	var dz: float = sample.call(x, z + step) - sample.call(x, z - step)
	return Vector3(-dx, step * 2.0, -dz).normalized()
