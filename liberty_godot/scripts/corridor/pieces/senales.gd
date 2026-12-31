extends RefCounted
## Señales verdes de carretera. `sct` es una bandera mexicana con el poste en el origen
## y el tablero hacia -X, sobre los carriles. `interstate` es un pórtico centrado en la
## autopista con el tablero sobre los carriles de quien lo lee (+X). La cara mira a +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const GREEN := Color(0.02, 0.31, 0.19)
const ZINC := Color(0.66, 0.68, 0.70)
## Gálibo libre bajo el tablero y medio claro del pórtico.
const CLEAR := 5.6
const SPAN := 15.9
## Escudo de ruta, media silueta derecha de arriba hacia abajo.
const SHIELD: Array[Vector2] = [Vector2(0.0, 0.5), Vector2(0.15, 0.43), Vector2(0.3, 0.47), Vector2(0.42, 0.4),
	Vector2(0.5, 0.15), Vector2(0.46, -0.1), Vector2(0.3, -0.34), Vector2(0.0, -0.5)]
enum Kind {SCT, PORTICO, BANDERA_US}

## [tipo, renglones, ancho, posición, giro]. El tránsito de x > 0 avanza hacia -Z y lee
## caras que miran a +Z. El de x < 0 lee caras giradas media vuelta.
const SIGNS: Array[Array] = [
	[Kind.SCT, ["CD. JUÁREZ", "EL PASO"], 6.6, Vector3(14.3, 0.0, 3130.0), 0.0],
	[Kind.SCT, ["CASETA SACRAMENTO", "1 KM"], 7.4, Vector3(14.3, 0.0, 3000.0), 0.0],
	[Kind.SCT, ["CD. JUÁREZ", "EL PASO"], 6.6, Vector3(14.3, 0.0, 1690.0), 0.0],
	[Kind.SCT, ["PARADOR", "500 M"], 5.4, Vector3(14.3, 0.0, 1130.0), 0.0],
	[Kind.SCT, ["CD. JUÁREZ", "EL PASO"], 6.6, Vector3(14.3, 0.0, -1880.0), 0.0],
	[Kind.SCT, ["CHIHUAHUA"], 6.0, Vector3(-14.3, 0.0, -2130.0), PI],
	[Kind.SCT, ["PARADOR", "500 M"], 5.4, Vector3(-14.3, 0.0, 70.0), PI],
	[Kind.SCT, ["CASETA SACRAMENTO", "1 KM"], 7.4, Vector3(-14.3, 0.0, 1000.0), PI],
	[Kind.SCT, ["CHIHUAHUA"], 6.0, Vector3(-14.3, 0.0, 2310.0), PI],
	[Kind.SCT, ["PUENTE INTERNACIONAL", "EL PASO, TX"], 7.0, Vector3(9.8, 0.0, -3490.0), 0.0],
	[Kind.SCT, ["PUENTE INTERNACIONAL"], 7.0, Vector3(9.8, 0.0, -4390.0), 0.0],
	[Kind.SCT, ["CHIHUAHUA"], 6.0, Vector3(-9.8, 0.0, -3160.0), PI],
	[Kind.PORTICO, ["I-10 WEST", "LAS CRUCES"], 9.0, Vector3(-420.0, 0.0, -5240.0), 0.0],
	[Kind.PORTICO, ["I-10 WEST", "LAS CRUCES"], 9.0, Vector3(-420.0, 0.0, -6260.0), 0.0],
	[Kind.PORTICO, ["I-10 EAST", "DOWNTOWN"], 9.0, Vector3(-420.0, 0.0, -6390.0), PI],
	[Kind.PORTICO, ["I-10 EAST", "DOWNTOWN"], 9.0, Vector3(-420.0, 0.0, -5690.0), PI],
	[Kind.BANDERA_US, ["I-10 WEST", "LAS CRUCES"], 6.8, Vector3(9.8, 0.0, -6040.0), 0.0],
	[Kind.BANDERA_US, ["I-10 EAST", "DOWNTOWN"], 6.8, Vector3(-9.8, 0.0, -6160.0), PI],
	[Kind.BANDERA_US, ["PUENTE INTERNACIONAL", "CD. JUÁREZ"], 6.8, Vector3(-9.8, 0.0, -5240.0), PI],
	[Kind.PORTICO, ["EXIT 19", "MESA STREET"], 9.0, Vector3(-420.0, 0.0, -5560.0), 0.0],
	[Kind.PORTICO, ["JUÁREZ - PUENTE", "NEXT EXIT"], 9.0, Vector3(-420.0, 0.0, -5400.0), PI],
	[Kind.PORTICO, ["EXIT 18", "UNIVERSITY AVE"], 9.0, Vector3(-420.0, 0.0, -5960.0), 0.0],
	[Kind.BANDERA_US, ["DOWNTOWN", "EL PASO"], 6.8, Vector3(9.8, 0.0, -4960.0), 0.0],
]


static func sct(forge: Forge, lineas: PackedStringArray, ancho: float, lod := 0) -> void:
	_flag(forge, ancho, lod)
	_panel(forge, lineas, Vector2(-ancho * 0.5 - 0.5, _middle(lineas)), ancho, "45", lod)


static func interstate(forge: Forge, lineas: PackedStringArray, ancho: float, lod := 0) -> void:
	_portico(forge, lod)
	_panel(forge, lineas, Vector2(SPAN * 0.5 + 0.4, _middle(lineas)), ancho, "10", lod)


static func interstate_flag(forge: Forge, lineas: PackedStringArray, ancho: float, lod := 0) -> void:
	_flag(forge, ancho, lod)
	_panel(forge, lineas, Vector2(-ancho * 0.5 - 0.5, _middle(lineas)), ancho, "10", lod)


static func placements(cell: Vector2i) -> Array[Array]:
	var area := Rect2(Vector2(cell) * Map.CELL, Vector2.ONE * Map.CELL)
	return SIGNS.filter(func(entry: Array) -> bool: return area.has_point(Vector2(entry[3].x, entry[3].z)))


static func build_cell(forge: Forge, cell: Vector2i, lod: int) -> void:
	var home := forge.xf
	for entry: Array in placements(cell):
		forge.xf = home * Transform3D(Basis(Vector3.UP, entry[4]), entry[3])
		var lines := PackedStringArray(entry[1])
		match entry[0]:
			Kind.SCT:
				sct(forge, lines, entry[2], lod)
			Kind.PORTICO:
				interstate(forge, lines, entry[2], lod)
			Kind.BANDERA_US:
				interstate_flag(forge, lines, entry[2], lod)
	forge.xf = home


## Solo los postes: los tableros quedan por encima de cualquier vehículo.
static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for entry: Array in placements(cell):
		var at: Vector3 = entry[3]
		for side: float in [-SPAN, SPAN] if entry[0] == Kind.PORTICO else [0.0]:
			out.append_array([at.x + side, 2.0, at.z, 0.5, 4.0, 0.5, 0.0])
	return out


static func _high(lineas: PackedStringArray) -> float:
	return 1.0 + lineas.size() * 0.78


static func _middle(lineas: PackedStringArray) -> float:
	return CLEAR + _high(lineas) * 0.5


## Poste cónico con placa de anclaje y cartelas.
static func _mast(forge: Forge, x: float, high: float, radius: float, lod: int) -> void:
	Kit.steel(forge, ZINC)
	if lod > 0:
		forge.box(Vector3(x, high * 0.5, 0.0), Vector3(radius * 1.7, high, radius * 1.7), "bt")
		return
	var foot := Vector3(x, 0.0, 0.0)
	forge.lathe(foot, PackedVector2Array([Vector2(radius, 0.25), Vector2(radius * 0.8, high), Vector2(0.0, high + 0.06)]), 14)
	forge.box(foot + Vector3(0.0, 0.23, 0.0), Vector3(0.78, 0.05, 0.78), "b")
	for i: int in 4:
		var out := Vector3(cos(i * PI * 0.5), 0.0, sin(i * PI * 0.5))
		forge.beam(foot + out * radius * 0.9 + Vector3(0.0, 0.62, 0.0), foot + out * 0.36 + Vector3(0.0, 0.25, 0.0), 0.03, 0.12)
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.5, 1.0)
	forge.prism(Kit.round_rect(Vector2(x, 0.0), Vector2(0.55, 0.55), 0.1, 2), 0.0, 0.2, true)


## Armadura de dos tubos con celosía entre `from` y `to`.
static func _truss(forge: Forge, from: float, to: float, low: float, high: float) -> void:
	Kit.steel(forge, ZINC)
	Kit.tube(forge, Vector3(from, low, 0.0), Vector3(to, low, 0.0), 0.09, 10)
	Kit.tube(forge, Vector3(from, high, 0.0), Vector3(to, high, 0.0), 0.09, 10)
	var bays := maxi(2, roundi(absf(to - from) / 1.6))
	for i: int in bays:
		var a := lerpf(from, to, float(i) / bays)
		var b := lerpf(from, to, float(i + 1) / bays)
		Kit.tube(forge, Vector3(a, low if i % 2 == 0 else high, 0.0), Vector3(b, high if i % 2 == 0 else low, 0.0), 0.04, 6)
		Kit.tube(forge, Vector3(b, low, 0.0), Vector3(b, high, 0.0), 0.035, 6)


static func _flag(forge: Forge, ancho: float, lod: int) -> void:
	_mast(forge, 0.0, CLEAR + 1.95, 0.2, lod)
	if lod == 0:
		_truss(forge, 0.0, -ancho - 0.2, CLEAR + 0.45, CLEAR + 1.35)


static func _portico(forge: Forge, lod: int) -> void:
	for side: float in [-1.0, 1.0]:
		_mast(forge, side * SPAN, CLEAR + 2.05, 0.24, lod)
	if lod == 0:
		_truss(forge, -SPAN, SPAN, CLEAR + 0.4, CLEAR + 1.75)
	elif lod == 1:
		Kit.steel(forge, ZINC)
		forge.box(Vector3(0.0, CLEAR + 1.1, 0.0), Vector3(SPAN * 2.0, 0.5, 0.2), "we")


## Tablero de esquinas redondas con filete blanco, escudo de ruta y renglones.
static func _panel(forge: Forge, lineas: PackedStringArray, center: Vector2, ancho: float, route: String, lod: int) -> void:
	var size := Vector2(ancho, _high(lineas))
	if lod > 0:
		forge.paint(Forge.Layer.SMOOTH, GREEN, Forge.Mode.PAINT).ambient(1.0, 1.0)
		forge.box(Vector3(center.x, center.y, 0.2), Vector3(size.x, size.y, 0.06), "tbwe" if lod == 2 else "")
		if lod == 1:
			forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
			for i: int in lineas.size():
				var wide := minf(lineas[i].length() * 0.42, ancho * 0.8)
				forge.box(Vector3(center.x, center.y + (lineas.size() * 0.5 - i - 0.5) * 0.78, 0.24), Vector3(wide, 0.2, 0.02), "ntbwe")
		return
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(center.x, center.y, 0.2))
	_plate(forge, size * 0.5, 0.0, 0.05, ZINC, true)
	_plate(forge, size * 0.5 - Vector2(0.05, 0.05), 0.05, 0.055, Kit.WHITE, false)
	_plate(forge, size * 0.5 - Vector2(0.11, 0.11), 0.055, 0.062, GREEN, false)
	forge.xf = home * Transform3D(Basis.IDENTITY, Vector3(center.x, center.y, 0.27))
	_lines(forge, lineas, size, route)
	Kit.steel(forge, ZINC)
	for x: float in [-0.3, 0.3]:
		forge.box(Vector3(x * size.x, 0.0, -0.12), Vector3(0.07, size.y * 0.96, 0.09), "s")
	forge.xf = home


static func _plate(forge: Forge, half: Vector2, y0: float, y1: float, color: Color, back: bool) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.prism(Kit.round_rect(Vector2.ZERO, half, 0.22, 4), y0, y1, true)
	if back:
		forge.box(Vector3(0.0, y0, 0.0), Vector3(half.x * 2.0 - 0.2, 0.01, half.y * 2.0 - 0.2), "tnswe")


static func _lines(forge: Forge, lineas: PackedStringArray, size: Vector2, route: String) -> void:
	var shield := lineas[0].begins_with("I-10 ") or (route == "45" and lineas.size() > 1 and size.x > 6.0 and size.x < 7.0)
	var left := -size.x * 0.5 + (1.75 if shield else 0.35)
	var right := size.x * 0.5 - 0.35
	if shield:
		_route(forge, Vector2(-size.x * 0.5 + 1.0, 0.0), minf(size.y - 0.6, 1.45), route)
	for i: int in lineas.size():
		var line := lineas[i].trim_prefix("I-10 ")
		var high := 0.5
		high *= minf(1.0, (right - left) / Letras.width(line, high, high * 0.16))
		forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.NEON, 0, 10).ambient(1.0, 1.0)
		Kit.text(forge, line, Vector3((left + right) * 0.5, (lineas.size() * 0.5 - i - 0.5) * 0.78 - high * 0.5, 0.0), high, high * 0.16)


## Escudo de ruta: blanco para la federal 45, rojo y azul para la interestatal.
static func _route(forge: Forge, at: Vector2, high: float, number: String) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(at.x, at.y, 0.0))
	var us := number == "10"
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.polygon(_shield(high, 1.0, 0.5), 0.004)
	forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.17, 0.45) if us else Kit.BLACK, Forge.Mode.PAINT)
	forge.polygon(_shield(high, 0.92, 0.5), 0.008)
	forge.paint(Forge.Layer.SMOOTH, Color(0.68, 0.08, 0.10) if us else Kit.WHITE, Forge.Mode.PAINT)
	forge.polygon(_shield(high, 0.92 if us else 0.86, 0.2 if us else -0.5), 0.012)
	forge.xf = home
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE if us else Kit.BLACK, Forge.Mode.PAINT)
	Kit.text(forge, number, Vector3(at.x, at.y - high * (0.32 if us else 0.28), 0.02), high * 0.44, high * 0.075)


## Contorno del escudo. `floor_y` recorta la parte baja, para la franja superior.
static func _shield(high: float, scale: float, floor_y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cut := floor_y if floor_y < 0.45 and floor_y > -0.5 else -1.0
	for i: int in SHIELD.size() * 2 - 2:
		var p := SHIELD[i] if i < SHIELD.size() else SHIELD[SHIELD.size() * 2 - 2 - i] * Vector2(-1.0, 1.0)
		out.append(Vector2(p.x, -maxf(p.y, cut)) * high * scale)
	return out
