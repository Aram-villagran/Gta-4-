extends RefCounted
## Barrera New Jersey de la interestatal y de la caseta, defensa metálica, fantasmas
## y postes de kilometraje. Dibujo y colisión leen la misma lista de tramos.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

enum Kind { JERSEY, RAIL }
## Media sección New Jersey, de abajo hacia arriba: distancia al eje y altura.
const JERSEY: Array[Vector2] = [Vector2(0.30, 0.0), Vector2(0.30, 0.08), Vector2(0.17, 0.33), Vector2(0.08, 0.81)]
## Perfil doble onda de la defensa: cuánto se asoma al tránsito y altura.
const WAVE: Array[Vector2] = [Vector2(0.0, 0.44), Vector2(0.08, 0.50), Vector2(0.02, 0.595), Vector2(0.08, 0.69), Vector2(0.0, 0.75)]
const CONCRETE := Color(0.90, 0.89, 0.86)
const ZINC := Color(0.62, 0.64, 0.66)
const RAIL_X := 13.1
const RAIL_LONG := 118.0
const TOLL_JERSEY := 150.0
const POST_STEP := 4.0
## Kilometraje de la carretera 45 comprimido a la escala del mapa.
const KM_AT_TOLL := 31.0
const KM_PER_METER := 0.078


static func build(forge: Forge, area: Rect2, lod: int) -> void:
	for run: Dictionary in runs(area):
		if run["kind"] == Kind.JERSEY:
			_jersey(forge, run["x"], run["from"], run["to"])
		else:
			_rail(forge, run["x"], run["from"], run["to"], lod)
	if lod == 0:
		_markers(forge, area)


static func boxes(area: Rect2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for run: Dictionary in runs(area):
		var wide := 0.5 if run["kind"] == Kind.JERSEY else 0.24
		var r := Rect2(run["x"] - wide * 0.5, run["from"], wide, run["to"] - run["from"])
		Layout.push_box(out, r, 0.81, 0.81)
	return out


## Tramos de barrera del área: { kind, x, from, to }.
static func runs(area: Rect2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		if road[4] == Map.Road.INTERESTATAL and Map.road_rect(road).intersects(area):
			for span: PackedFloat32Array in Layout.spans(i):
				var body := Layout.body(span)
				_run(out, area, Kind.JERSEY, road[1], body.x + 1.0, body.y - 1.0)
	var toll := Layout.TOLL_PAD
	_run(out, area, Kind.JERSEY, 0.0, toll.position.y - TOLL_JERSEY, toll.position.y - 4.0)
	_run(out, area, Kind.JERSEY, 0.0, toll.end.y + 4.0, toll.end.y + TOLL_JERSEY)
	var row := floori(area.position.y / Map.CELL)
	if area.position.y >= Map.Z_JUAREZ and area.end.y <= Map.Z_CHIHUAHUA and not row in [2, 7, 8]:
		var side := 1.0 if posmod(row, 2) == 0 else -1.0
		_run(out, area, Kind.RAIL, side * RAIL_X, area.position.y + 70.0, area.position.y + 70.0 + RAIL_LONG)
	return out


static func _run(out: Array[Dictionary], area: Rect2, kind: Kind, x: float, from: float, to: float) -> void:
	var a := maxf(from, area.position.y)
	var b := minf(to, area.end.y)
	if b - a > 1.0 and area.has_point(Vector2(x, (a + b) * 0.5)):
		out.append({"kind": kind, "x": x, "from": a, "to": b})


static func _jersey(forge: Forge, x: float, z0: float, z1: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, CONCRETE)
	for i: int in JERSEY.size() - 1:
		var p := JERSEY[i]
		var q := JERSEY[i + 1]
		forge.ambient(0.45 + p.y * 0.6, 0.45 + q.y * 0.65)
		forge.quad(Vector3(x + p.x, p.y, z1), Vector3(x + p.x, p.y, z0), Vector3(x + q.x, q.y, z0), Vector3(x + q.x, q.y, z1))
		forge.quad(Vector3(x - p.x, p.y, z0), Vector3(x - p.x, p.y, z1), Vector3(x - q.x, q.y, z1), Vector3(x - q.x, q.y, z0))
	var top := JERSEY[-1]
	forge.ambient(1.0, 1.0)
	forge.quad(Vector3(x - top.x, top.y, z1), Vector3(x + top.x, top.y, z1), Vector3(x + top.x, top.y, z0), Vector3(x - top.x, top.y, z0))
	for end: float in [-1.0, 1.0]:
		var z := z1 if end > 0.0 else z0
		for i: int in JERSEY.size() - 1:
			var p := JERSEY[i] * Vector2(end, 1.0)
			var q := JERSEY[i + 1] * Vector2(end, 1.0)
			forge.ambient(0.6, 1.0)
			forge.quad(Vector3(x - p.x, p.y, z), Vector3(x + p.x, p.y, z), Vector3(x + q.x, q.y, z), Vector3(x - q.x, q.y, z))


static func _rail(forge: Forge, x: float, z0: float, z1: float, lod: int) -> void:
	var face := -signf(x)
	forge.paint(Forge.Layer.SMOOTH, ZINC, Forge.Mode.METAL, 200, 105)
	for i: int in WAVE.size() - 1:
		var p := WAVE[i]
		var q := WAVE[i + 1]
		forge.ambient(0.65 if i % 2 == 0 else 0.95, 0.95 if i % 2 == 0 else 0.65)
		_strip(forge, x + face * (0.10 + p.x), x + face * (0.10 + q.x), p.y, q.y, z0, z1, face)
	forge.ambient(0.6, 0.8)
	_strip(forge, x + face * 0.08, x + face * 0.08, 0.44, 0.75, z0, z1, -face)
	if lod > 0:
		return
	for end: float in [z0, z1]:
		var away := signf(end - (z0 + z1) * 0.5)
		forge.beam(Vector3(x + face * 0.1, 0.6, end), Vector3(x - face * 0.5, 0.12, end + away * 3.2), 0.07, 0.3, Vector3.UP, 0.7)
	var z := z0 + 1.0
	while z < z1:
		forge.paint(Forge.Layer.SMOOTH, ZINC.darkened(0.15), Forge.Mode.METAL, 180, 130).ambient(0.4, 0.95)
		forge.box(Vector3(x, 0.38, z), Vector3(0.14, 0.76, 0.16))
		z += POST_STEP


## Cara larga entre dos perfiles, viendo hacia `face`.
static func _strip(forge: Forge, xa: float, xb: float, ya: float, yb: float, z0: float, z1: float, face: float) -> void:
	var near := z1 if face > 0.0 else z0
	var far := z0 if face > 0.0 else z1
	forge.quad(Vector3(xa, ya, near), Vector3(xa, ya, far), Vector3(xb, yb, far), Vector3(xb, yb, near))


## Fantasmas reflejantes cada 50 m y un poste de kilometraje cada 500 m.
static func _markers(forge: Forge, area: Rect2) -> void:
	if area.position.y < Map.Z_JUAREZ or area.end.y > Map.Z_CHIHUAHUA + 60.0 or absf(area.get_center().x) > Map.CELL:
		return
	var side := signf(area.get_center().x)
	var z := area.position.y + 25.0
	while z < area.end.y:
		if absf(z - Layout.TOLL_PAD.get_center().y) > 100.0 and not Layout.STOP_PAD.grow(12.0).has_point(Vector2(side * 21.0, z)):
			_post(forge, Vector3(side * 12.9, 0.0, z), side)
		z += 50.0
	if posmod(floori(area.position.y / Map.CELL), 2) == 0:
		_kilometer(forge, Vector3(side * 14.6, 0.0, area.position.y + 48.0), side)


static func _post(forge: Forge, at: Vector3, side: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.88, 0.87, 0.84)).ambient(0.5, 1.0)
	forge.box(at + Vector3(0.0, 0.45, 0.0), Vector3(0.12, 0.9, 0.05))
	var red := Color(0.95, 0.72, 0.20) if side > 0.0 else Color(0.9, 0.9, 0.9)
	forge.paint(Forge.Layer.SMOOTH, red, Forge.Mode.LAMP, 0, 24)
	forge.box(at + Vector3(0.0, 0.76, 0.0), Vector3(0.09, 0.14, 0.07), "btwe")


static func _kilometer(forge: Forge, at: Vector3, side: float) -> void:
	var before := forge.xf
	# Mira al tránsito que llega: hacia el sur del lado derecho, hacia el norte del otro.
	forge.at(at, 0.0 if side > 0.0 else PI)
	forge.paint(Forge.Layer.SMOOTH, ZINC, Forge.Mode.METAL, 180, 120).ambient(0.5, 1.0)
	forge.box(Vector3(0.0, 1.1, -0.05), Vector3(0.07, 2.2, 0.07))
	forge.paint(Forge.Layer.SMOOTH, Color(0.93, 0.93, 0.90)).ambient(0.9, 1.0)
	forge.box(Vector3(0.0, 1.85, 0.0), Vector3(0.62, 0.9, 0.03), "")
	forge.paint(Forge.Layer.SMOOTH, Color(0.06, 0.06, 0.07))
	forge.at(at + Vector3(0.0, 1.98, 0.02 * side), 0.0 if side > 0.0 else PI)
	Letras.write(forge, "KM", 0.17, 0.03)
	forge.at(at + Vector3(0.0, 1.55, 0.02 * side), 0.0 if side > 0.0 else PI)
	Letras.write(forge, str(roundi(KM_AT_TOLL + (Layout.TOLL_PAD.get_center().y - at.z) * KM_PER_METER)), 0.28, 0.045)
	forge.xf = before
