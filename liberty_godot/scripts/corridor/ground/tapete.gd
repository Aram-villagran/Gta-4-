extends RefCounted
## Colonias que siguen más allá del límite jugable de Chihuahua: hileras de casas sobre
## la ladera y algunas torres. Solo se ven desde adentro, así que no llevan fachada trasera.

const F := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Lejano := preload("res://scripts/corridor/lots/lejano.gd")

const LARGO := 825.0
## Distancia al límite de cada hilera; las de atrás van más separadas y con casas mayores.
const HILERAS: Array[float] = [14.0, 40.0, 68.0, 98.0, 130.0, 165.0, 205.0, 250.0, 305.0, 370.0, 445.0, 530.0, 630.0, 750.0]
const CUADRA := 96.0
const CALLE := 11.0
## En pendientes mayores no se construye.
const DESNIVEL := 7.0
const EL_PASO_Z := -4500.0
## Cauce del río más allá del límite: ahí no hay casas.
const RIO := Vector2(-4850.0, -4665.0)
## Al norte del río: ladrillo, arena y techos claros, con torres solo de vez en cuando.
const TEXANOS: Array[Color] = [Color(0.66, 0.40, 0.30), Color(0.80, 0.66, 0.50), Color(0.72, 0.52, 0.40), Color(0.88, 0.84, 0.76),
	Color(0.60, 0.46, 0.38), Color(0.78, 0.74, 0.68)]
const COLORES: Array[Color] = [Color(0.93, 0.88, 0.78), Color(0.90, 0.72, 0.50), Color(0.78, 0.48, 0.36), Color(0.62, 0.76, 0.78),
	Color(0.94, 0.92, 0.88), Color(0.86, 0.80, 0.52), Color(0.70, 0.66, 0.62), Color(0.82, 0.60, 0.58), Color(0.66, 0.76, 0.62)]


## Tramos con su marco: x corre a lo largo del borde y +z mira a la ciudad.
static func tramos() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in 4:
		out.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-Map.X_LIMIT, 0.0, 3200.0 + (i + 1) * LARGO)))
		out.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(Map.X_LIMIT, 0.0, 3200.0 + i * LARGO)))
	for i: int in 3:
		out.append(Transform3D(Basis(Vector3.UP, PI), Vector3(-LARGO * 1.5 + (i + 1) * LARGO, 0.0, Map.Z_SOUTH)))
	return out + _el_paso()


static func build(f: F, marco: Transform3D, semilla: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4500 + semilla
	var moderno := marco.origin.x < -700.0 and marco.origin.z < 4900.0 and marco.origin.z > 0.0
	for z: float in HILERAS:
		var x := rng.randf_range(0.0, 8.0)
		while x < LARGO - 12.0:
			var ancho := rng.randf_range(8.0, 13.0) * (1.0 if z < 180.0 else 1.7)
			if fmod(x, CUADRA) > CUADRA - CALLE:
				x += CALLE
				continue
			if rng.randf() > 0.07:
				_casa(f, marco, Vector3(x, 0.0, -z), ancho, rng, moderno)
			x += ancho


static func _casa(f: F, marco: Transform3D, p: Vector3, ancho: float, rng: RandomNumberGenerator, moderno: bool) -> void:
	var tonos := TEXANOS if marco.origin.z < EL_PASO_Z else COLORES
	var fondo := rng.randf_range(9.0, 13.0)
	var bajo := INF
	var alto := -INF
	for q: Vector3 in [p, p + Vector3(ancho, 0, 0), p + Vector3(0, 0, -fondo), p + Vector3(ancho, 0, -fondo)]:
		var w := marco * q
		var y := Shape.height(w.x, w.z)
		bajo = minf(bajo, y)
		alto = maxf(alto, y)
	var torre := -p.z > 90.0 and rng.randf() < (0.07 if moderno else (0.014 if marco.origin.z < EL_PASO_Z else 0.006))
	var pisos := rng.randi_range(8, 17) if torre else (1 + int(rng.randf() < 0.55) + int(rng.randf() < 0.12))
	var mundo := marco * p
	if alto - bajo > DESNIVEL or (mundo.z > RIO.x and mundo.z < RIO.y):
		return
	var color := Color(0.62, 0.72, 0.78) if torre else tonos[rng.randi() % tonos.size()] * rng.randf_range(0.85, 1.05)
	var h := alto - bajo + pisos * 3.2 + 0.5
	f.xf = marco * Transform3D(Basis.IDENTITY, p + Vector3(0.0, bajo - 0.3, 0.0))
	_volumen(f, Vector3(ancho, h, fondo), [F.Layer.STUCCO, color], rng.randf() < 0.3)


## Frente con vanos, azotea y costados; el tinaco rompe la línea del remate.
static func _volumen(f: F, t: Vector3, m: Array, tinaco: bool) -> void:
	Lejano.vanos(f, m, t.x, t.y)
	f.paint(m[0], (m[1] as Color) * 0.86).ambient(0.7, 1.0)
	f.quad(Vector3(t.x, 0, 0), Vector3(t.x, 0, -t.z), Vector3(t.x, t.y, -t.z), Vector3(t.x, t.y, 0))
	f.quad(Vector3(0, 0, -t.z), Vector3.ZERO, Vector3(0, t.y, 0), Vector3(0, t.y, -t.z))
	f.paint(F.Layer.CONCRETE, Color(0.72, 0.68, 0.62)).ambient(0.9, 1.0)
	f.quad(Vector3(0, t.y, 0), Vector3(t.x, t.y, 0), Vector3(t.x, t.y, -t.z), Vector3(0, t.y, -t.z))
	if tinaco:
		f.box(Vector3(t.x * 0.3, t.y + 0.9, -t.z * 0.5), Vector3(2.0, 1.8, 2.0), "bn")


## El Paso sigue más allá del límite: laderas al poniente y oriente y el pie de la sierra al norte.
static func _el_paso() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in 3:
		out.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-Map.X_LIMIT, 0.0, Map.Z_NORTH + (i + 1) * LARGO)))
		out.append(Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(Map.X_LIMIT, 0.0, Map.Z_NORTH + i * LARGO)))
		out.append(Transform3D(Basis.IDENTITY, Vector3(LARGO * (i - 1.5), 0.0, Map.Z_NORTH)))
	return out
