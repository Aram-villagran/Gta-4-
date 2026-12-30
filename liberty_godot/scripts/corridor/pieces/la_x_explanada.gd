extends RefCounted
## Explanada de La X: tres plataformas circulares de 90 m de diámetro, pavimento
## radial en dos tonos, muretes curvos, zapatas de las patas y reflectores.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")

## Radio y nivel de cada plataforma: peldaños de 15 cm, transitables a pie.
const RADII: Array[float] = [45.0, 38.0, 31.0]
const RISE := 0.15
## Piso de la manzana, que ya viene pavimentada a la altura de la banqueta.
const BASE := 0.15
const HOLE := 5.0
const WALL_R := 34.5
const PALE := Color(0.95, 0.90, 0.82)
const DARK := Color(0.62, 0.40, 0.34)


static func build(forge: Forge, lod: int) -> void:
	var sides := 48 if lod == 0 else 10
	forge.ambient(1.0)
	for i in RADII.size():
		var inner := RADII[i + 1] if i + 1 < RADII.size() else 0.0
		_terrace(forge, RADII[i], inner, BASE + RISE * (i + 1), sides, lod == 0)
	if lod > 0:
		return
	_medallion(forge)
	for quarter in 4:
		_wall(forge, quarter * PI * 0.5 + PI * 0.25)
	for side: float in [-1.0, 1.0]:
		_footing(forge, side)
	for i in 12:
		_floodlight(forge, TAU * (i + 0.5) / 12.0)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in RADII.size():
		var r := RADII[i] * 0.985
		var y := BASE + RISE * (i + 1)
		# Tres rectángulos girados 60° cubren la plataforma: la orilla del círculo
		# solo sobresale donde el peldaño de 15 cm ya no se nota.
		for turn in 3:
			out.append_array([0.0, y * 0.5, 0.0, r * 2.0, y, r * 1.155, turn * PI / 3.0])
	return out


static func _spoke(angle: float, radius: float, y: float) -> Vector3:
	return Vector3(cos(angle) * radius, y, -sin(angle) * radius)


static func _terrace(forge: Forge, radius: float, inner: float, y: float, sides: int, detail: bool) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var stone := DARK if detail and i % 4 == 0 else PALE
		if detail:
			forge.paint(Forge.Layer.ASHLAR, PALE.darkened(0.15)).ambient(0.5, 1.0)
			forge.quad(_spoke(a, radius, y - RISE), _spoke(b, radius, y - RISE), _spoke(b, radius, y), _spoke(a, radius, y))
			forge.ambient(1.0)
		if inner <= 0.0:
			_wedge(forge, a, b, radius, y, stone, detail)
			continue
		if detail:
			# Nariz clara del peldaño y anillo de tono contrastado.
			forge.paint(Forge.Layer.CONCRETE, Color(0.98, 0.95, 0.9))
			_ring(forge, a, b, radius, radius - 0.6, y)
			forge.paint(Forge.Layer.SIDEWALK, stone)
			_ring(forge, a, b, radius - 0.6, inner, y)
		else:
			forge.paint(Forge.Layer.SIDEWALK, stone)
			_ring(forge, a, b, radius, inner, y)


static func _ring(forge: Forge, a: float, b: float, outer: float, inner: float, y: float) -> void:
	forge.quad(_spoke(a, outer, y), _spoke(b, outer, y), _spoke(b, inner, y), _spoke(a, inner, y))


static func _wedge(forge: Forge, a: float, b: float, radius: float, y: float, stone: Color, detail: bool) -> void:
	forge.paint(Forge.Layer.SIDEWALK, stone)
	if not detail:
		forge.tri(_spoke(a, radius, y), _spoke(b, radius, y), Vector3(0.0, y, 0.0))
		return
	_ring(forge, a, b, radius, 20.0, y)
	forge.paint(Forge.Layer.SIDEWALK, PALE if stone == DARK else DARK.lightened(0.35))
	_ring(forge, a, b, 20.0, 12.0, y)
	forge.paint(Forge.Layer.SIDEWALK, stone)
	_ring(forge, a, b, 12.0, HOLE, y)


## Rosa central de cantera, justo bajo el óculo.
static func _medallion(forge: Forge) -> void:
	var y := BASE + RISE * 3.0
	for i in 16:
		forge.paint(Forge.Layer.ASHLAR, DARK if i % 2 == 0 else PALE)
		forge.tri(_spoke(TAU * i / 16.0, HOLE, y), _spoke(TAU * (i + 1) / 16.0, HOLE, y), Vector3(0.0, y, 0.0))


## Murete-banca curvo de 45 cm, con remate volado y franja de luz bajo el asiento.
static func _wall(forge: Forge, middle: float) -> void:
	const PIECES := 8
	var y := BASE + RISE * 2.0
	for i in PIECES:
		var a := middle + (float(i) / PIECES - 0.5) * 1.05
		var b := middle + (float(i + 1) / PIECES - 0.5) * 1.05
		forge.paint(Forge.Layer.STUCCO, Color(0.92, 0.86, 0.78)).ambient(0.45, 0.85)
		_curb(forge, a, b, WALL_R + 0.25, WALL_R - 0.25, y, y + 0.38)
		forge.paint(Forge.Layer.CONCRETE, PALE).ambient(0.8, 1.0)
		_curb(forge, a, b, WALL_R + 0.32, WALL_R - 0.32, y + 0.38, y + 0.48)
		_ring(forge, a, b, WALL_R + 0.32, WALL_R - 0.32, y + 0.48)
		forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.82, 0.6), Forge.Mode.LAMP, 0, 30)
		forge.quad(_spoke(a, WALL_R + 0.26, y + 0.3), _spoke(b, WALL_R + 0.26, y + 0.3),
			_spoke(b, WALL_R + 0.26, y + 0.36), _spoke(a, WALL_R + 0.26, y + 0.36))


static func _curb(forge: Forge, a: float, b: float, outer: float, inner: float, y0: float, y1: float) -> void:
	forge.quad(_spoke(a, outer, y0), _spoke(b, outer, y0), _spoke(b, outer, y1), _spoke(a, outer, y1))
	forge.quad(_spoke(b, inner, y0), _spoke(a, inner, y0), _spoke(a, inner, y1), _spoke(b, inner, y1))


## Zapata de concreto con chaflán donde nace cada pata.
static func _footing(forge: Forge, side: float) -> void:
	var y := BASE + RISE * 3.0
	var x := side * 17.5
	forge.paint(Forge.Layer.CONCRETE, Color(0.86, 0.84, 0.8)).ambient(0.4, 0.9)
	forge.box(Vector3(x, y + 0.35, 0.0), Vector3(12.6, 0.7, 11.0))
	forge.ambient(0.7, 0.9)
	forge.box(Vector3(x, y + 0.85, 0.0), Vector3(11.6, 0.3, 10.0))


static func _floodlight(forge: Forge, angle: float) -> void:
	var spot := _spoke(angle, 26.5, BASE + RISE * 3.0)
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, angle - PI * 0.5), spot)
	forge.paint(Forge.Layer.CONCRETE, Color(0.7, 0.7, 0.7)).ambient(0.45, 0.9)
	forge.box(Vector3(0.0, 0.12, 0.0), Vector3(0.9, 0.24, 0.6))
	forge.paint(Forge.Layer.SMOOTH, Color(0.12, 0.12, 0.13), Forge.Mode.METAL, 200, 110)
	# Cabezal inclinado hacia el monumento, con el cristal hundido en la carcasa.
	forge.beam(Vector3(0.0, 0.45, -0.25), Vector3(0.0, 0.8, 0.12), 0.8, 0.5)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.9, 0.75), Forge.Mode.LAMP, 0, 120)
	forge.quad(Vector3(-0.33, 0.68, 0.33), Vector3(0.33, 0.68, 0.33), Vector3(0.33, 0.97, 0.03), Vector3(-0.33, 0.97, 0.03))
	forge.xf = home
