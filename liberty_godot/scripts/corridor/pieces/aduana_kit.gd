extends RefCounted
## Equipo de carriles de las dos aduanas: isletas, casetas de inspección, plumas,
## semáforos de carril, barreras y bolardos. El sentido x > 0 avanza hacia -Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

## Isletas [centro x, medio ancho, piso]: camellón, borde de la avenida y laterales.
## Quedan libres los ejes de la avenida (±3.25 y ±6.75) y los laterales ±14.7 y ±20.6.
const ISLANDS: Array[Vector3] = [
	Vector3(0.0, 1.35, 0.0), Vector3(10.8, 1.3, 0.15), Vector3(17.75, 0.9, 0.15), Vector3(23.4, 0.9, 0.15),
]
const LANES: Array[float] = [3.25, 6.75, 14.7, 20.6]
const SLAB_FROM := 12.5
const SLAB_TO := 26.0
const SLAB_HALF := 34.0
const ISLAND_HALF := 13.0
const YELLOW := Color(0.95, 0.68, 0.06)


static func build(forge: Forge, trim: Color) -> void:
	for side: float in [-1.0, 1.0]:
		_slab(forge, side)
		for i in range(1, ISLANDS.size()):
			var island := ISLANDS[i]
			_island(forge, side * island.x, island.y, island.z)
			_booth(forge, Vector3(side * island.x, island.z + 0.15, -side * 1.5), minf(island.y * 2.0 - 0.6, 1.7), trim)
		_booth(forge, Vector3(0.0, 0.2, side * 4.0), 1.7, trim)
	_island(forge, 0.0, ISLANDS[0].y, 0.05)


static func gates(forge: Forge) -> void:
	for side: float in [-1.0, 1.0]:
		var z := -side * 5.9
		_gate(forge, Vector3(0.95 * side, 0.2, z), side, true)
		_gate(forge, Vector3(9.8 * side, 0.3, z), -side, true)
		_gate(forge, Vector3(17.3 * side, 0.3, z), -side, false)
		_gate(forge, Vector3(22.9 * side, 0.3, z), -side, false)


## Losa de los carriles laterales, 15 mm sobre el piso de la manzana para que no
## parpadee contra él, con sus líneas de carril.
static func _slab(forge: Forge, side: float) -> void:
	var middle := side * (SLAB_FROM + SLAB_TO) * 0.5
	forge.paint(Forge.Layer.CONCRETE, Color(0.80, 0.78, 0.74)).ambient(0.6, 1.0)
	forge.box(Vector3(middle, 0.0575, 0.0), Vector3(SLAB_TO - SLAB_FROM, 0.215, SLAB_HALF * 2.0))
	forge.paint(Forge.Layer.CONCRETE, Color(0.92, 0.90, 0.86), Forge.Mode.PAINT).ambient(1.0)
	for x: float in [12.7, 16.7, 18.8, 22.35, 24.45]:
		for end: float in [-1.0, 1.0]:
			var z := end * (ISLAND_HALF + SLAB_HALF) * 0.5
			forge.box(Vector3(side * x, 0.171, z), Vector3(0.12, 0.012, SLAB_HALF - ISLAND_HALF), "bnswe")
	for x: float in [14.7, 20.6]:
		# Raya de alto en la entrada del carril.
		forge.box(Vector3(side * x, 0.171, side * 3.2), Vector3(3.4, 0.012, 0.4), "bnswe")


## Isleta con guarnición amarilla, nariz redondeada y bolardos en los extremos.
static func _island(forge: Forge, x: float, half: float, floor_y: float) -> void:
	var plan := PackedVector2Array()
	for i in 14:
		var angle := PI * (i if i < 7 else i - 1) / 6.0
		var end := ISLAND_HALF - half
		plan.append(Vector2(x + cos(angle) * half, -sin(angle) * half - (end if i < 7 else -end)))
	forge.paint(Forge.Layer.CONCRETE, YELLOW, Forge.Mode.PAINT).ambient(0.55, 1.0)
	forge.prism(plan, floor_y, floor_y + 0.15, false)
	forge.paint(Forge.Layer.CONCRETE, Color(0.86, 0.84, 0.80)).ambient(1.0)
	forge.polygon(plan, floor_y + 0.15)
	var bollard := PackedVector2Array([Vector2(0.11, 0.0), Vector2(0.11, 0.95), Vector2(0.0, 1.04)])
	forge.paint(Forge.Layer.SMOOTH, YELLOW, Forge.Mode.PAINT).ambient(0.55, 1.0)
	for end: float in [-1.0, 1.0]:
		forge.lathe(Vector3(x, floor_y + 0.15, end * (ISLAND_HALF - 0.6)), bollard, 8)
		_jersey(forge, Vector3(x, floor_y + 0.15, end * (ISLAND_HALF - 2.6)), 2.6)


static func _jersey(forge: Forge, at: Vector3, length: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.93, 0.91, 0.87)).ambient(0.5, 1.0)
	var z := Vector3(0.0, 0.0, length * 0.5)
	var profile: Array[Vector2] = [Vector2(0.3, 0.0), Vector2(0.24, 0.12), Vector2(0.12, 0.36), Vector2(0.08, 0.8)]
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var a := at + Vector3(profile[i].x * side, profile[i].y, 0.0)
			var b := at + Vector3(profile[i + 1].x * side, profile[i + 1].y, 0.0)
			forge.quad(a + z * side, a - z * side, b - z * side, b + z * side)
			var o := at + Vector3(0.0, profile[i].y, 0.0) + z * side
			var p := at + Vector3(0.0, profile[i + 1].y, 0.0) + z * side
			var u := Vector3(side, 0.0, 0.0)
			forge.quad(o - u * profile[i].x, o + u * profile[i].x, p + u * profile[i + 1].x, p - u * profile[i + 1].x)
	forge.box(at + Vector3(0.0, 0.79, 0.0), Vector3(0.16, 0.02, length), "bnswe")


## Caseta: zócalo, vidrio corrido entre postes, losa volada y mostrador.
static func _booth(forge: Forge, at: Vector3, width: float, trim: Color) -> void:
	var long := 2.8
	forge.paint(Forge.Layer.SMOOTH, trim).ambient(0.5, 1.0)
	forge.box(at + Vector3(0.0, 0.5, 0.0), Vector3(width, 1.0, long), "bt")
	forge.paint(Forge.Layer.SMOOTH, Color(0.55, 0.57, 0.58), Forge.Mode.METAL, 200, 90).ambient(0.8, 1.0)
	forge.box(at + Vector3(0.0, 1.04, 0.0), Vector3(width + 0.24, 0.08, long + 0.1), "")
	forge.paint(Forge.Layer.SMOOTH, Color(0.55, 0.65, 0.68), Forge.Mode.GLASS, 5, 255).ambient(0.8)
	forge.box(at + Vector3(0.0, 1.69, 0.0), Vector3(width - 0.1, 1.22, long - 0.1), "bt")
	forge.paint(Forge.Layer.SMOOTH, Color(0.22, 0.23, 0.25), Forge.Mode.METAL, 180, 110).ambient(0.8, 0.8)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			var skip := "bt" + ("e" if x < 0.0 else "w")
			forge.box(at + Vector3(x * (width - 0.07), 1.69, z * (long - 0.07)), Vector3(0.08, 1.24, 0.08), skip)
	forge.paint(Forge.Layer.SMOOTH, Color(0.94, 0.94, 0.92)).ambient(0.7, 1.0)
	forge.box(at + Vector3(0.0, 2.42, 0.0), Vector3(width + 0.5, 0.2, long + 0.8), "")
	forge.paint(Forge.Layer.SMOOTH, trim).ambient(1.0)
	forge.box(at + Vector3(0.0, 2.58, 0.0), Vector3(width + 0.1, 0.14, long + 0.3))


## Pluma con mecanismo. `way` es el lado del carril (±1). En la avenida queda
## arriba para no cerrar el paso, y en los laterales baja.
static func _gate(forge: Forge, at: Vector3, way: float, open: bool) -> void:
	forge.paint(Forge.Layer.SMOOTH, YELLOW, Forge.Mode.PAINT).ambient(0.5, 1.0)
	forge.box(at + Vector3(0.0, 0.5, 0.0), Vector3(0.34, 1.0, 0.4))
	forge.paint(Forge.Layer.SMOOTH, Color(0.2, 0.2, 0.22)).ambient(1.0)
	forge.box(at + Vector3(0.0, 0.92, 0.24), Vector3(0.26, 0.26, 0.08), "bn")
	var angle := deg_to_rad(82.0 if open else 0.0)
	var arm := Vector3(cos(angle) * way, sin(angle), 0.0)
	var from := at + Vector3(0.0, 0.92, 0.3) - arm * 0.4
	for i in 7:
		var red := i % 2 == 0
		forge.paint(Forge.Layer.SMOOTH, Color(0.75, 0.05, 0.04) if red else Color(0.95, 0.95, 0.93), Forge.Mode.PAINT)
		_bar(forge, from + arm * 0.55 * i, from + arm * 0.55 * (i + 1), i == 6)


## Tramo de pluma sin tapas intermedias.
static func _bar(forge: Forge, a: Vector3, b: Vector3, tip: bool) -> void:
	var axis := (b - a).normalized()
	var up := axis.cross(Vector3.BACK) * 0.055
	var out := Vector3(0.0, 0.0, 0.03)
	var ring: Array[Vector3] = [-up - out, up - out, up + out, -up + out]
	for i in 4:
		var p := ring[i]
		var q := ring[(i + 1) % 4]
		forge.quad(a + p, a + q, b + q, b + p)
	if tip:
		forge.quad(b + ring[0], b + ring[1], b + ring[2], b + ring[3])


## Semáforo de carril colgado del canto: flecha verde o tache rojo, y el número.
static func signal_head(forge: Forge, at: Vector3, facing: float, open: bool, number: String) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, 0.0 if facing > 0.0 else PI), at)
	forge.paint(Forge.Layer.SMOOTH, Color(0.07, 0.07, 0.08)).ambient(1.0)
	forge.box(Vector3(0.0, 0.0, 0.0), Vector3(1.7, 0.8, 0.24), "")
	forge.box(Vector3(0.0, 0.42, 0.2), Vector3(1.7, 0.04, 0.3), "n")
	var tint := Color(0.1, 1.0, 0.25) if open else Color(1.0, 0.08, 0.05)
	forge.paint(Forge.Layer.SMOOTH, tint, Forge.Mode.NEON, 0, 60)
	forge.xf = home * Transform3D(Basis(Vector3.UP, 0.0 if facing > 0.0 else PI), at) * Transform3D(Basis.IDENTITY, Vector3(-0.42, -0.26, 0.13))
	if open:
		forge.quad(Vector3(-0.05, 0.2, 0.0), Vector3(0.05, 0.2, 0.0), Vector3(0.05, 0.52, 0.0), Vector3(-0.05, 0.52, 0.0))
		forge.tri(Vector3(0.0, 0.0, 0.0), Vector3(0.24, 0.26, 0.0), Vector3(-0.24, 0.26, 0.0))
	else:
		Letras.write(forge, "X", 0.52, 0.1)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.9, 0.7), Forge.Mode.NEON, 0, 30)
	forge.xf = forge.xf * Transform3D(Basis.IDENTITY, Vector3(0.84, 0.0, 0.0))
	Letras.write(forge, number, 0.52, 0.09)
	forge.xf = home


static func boxes(building: PackedFloat32Array) -> PackedFloat32Array:
	var out := building.duplicate()
	var width := SLAB_TO - SLAB_FROM
	for side: float in [-1.0, 1.0]:
		out.append_array([side * (SLAB_FROM + width * 0.5), 0.075, 0.0, width, 0.15, SLAB_HALF * 2.0, 0.0])
		out.append_array([0.0, 1.4, side * 4.0, 1.7, 2.8, 2.8, 0.0])
		for i in range(1, ISLANDS.size()):
			var island := ISLANDS[i]
			out.append_array([side * island.x, 1.5, -side * 1.5, minf(island.y * 2.0 - 0.6, 1.7), 2.8, 2.8, 0.0])
	return out
