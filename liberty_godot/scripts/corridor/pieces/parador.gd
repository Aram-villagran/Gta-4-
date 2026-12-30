extends RefCounted
## Parador Médano (marca inventada): gasolinera, tienda, comedor con tejabán y patio de
## tráileres. El frente (+Z) da a la carretera, con entradas en |x| = 54..72, z = 55.
## El asfalto lo pone ground/road_surface.gd a y = 0.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")
const Locales := preload("res://scripts/corridor/pieces/parador_locales.gd")
const Bomba := preload("res://scripts/corridor/pieces/parador_bombas.gd")

const CANOPY := Vector3(-16.0, 5.3, 20.0)
const CANOPY_HALF := Vector2(16.0, 9.5)
const FASCIA := 1.25
const TOTEM := Vector3(-40.0, 0.0, 47.0)
const RED := Color(0.78, 0.20, 0.09)
const CREAM := Color(0.96, 0.94, 0.88)
const GLOW := Color(1.0, 0.72, 0.28)
const PRICES: Array[Array] = [["REGULAR", "23.94", Color(0.10, 0.45, 0.22)],
	["SÚPER", "25.61", Color(0.72, 0.12, 0.10)], ["DIÉSEL", "26.08", Color(0.10, 0.10, 0.11)]]


static func build(forge: Forge, lod: int) -> void:
	_canopy(forge, lod)
	_totem(forge, lod)
	Locales.build(forge, lod)
	if lod == 2:
		return
	Bomba.build(forge, CANOPY, lod)
	if lod == 0:
		_parking(forge)
		_yard(forge)


## Marquesina de esquinas redondas: cenefa crema, cinta de luz y filete rojo.
static func _canopy(forge: Forge, lod: int) -> void:
	var middle := Vector2(CANOPY.x, CANOPY.z)
	if lod == 2:
		forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.7, 1.0)
		forge.box(CANOPY + Vector3(0.0, FASCIA * 0.5, 0.0), Vector3(CANOPY_HALF.x * 2.0, FASCIA, CANOPY_HALF.y * 2.0), "")
		return
	var steps := 7 if lod == 0 else 2
	var outer := Kit.round_rect(middle, CANOPY_HALF, 2.2, steps)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT).ambient(0.9, 1.0)
	forge.prism(outer, CANOPY.y, CANOPY.y + 0.32, false)
	forge.paint(Forge.Layer.SMOOTH, GLOW, Forge.Mode.NEON, 0, 45).ambient(1.0, 1.0)
	forge.prism(outer, CANOPY.y + 0.32, CANOPY.y + 0.44, false)
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.9, 1.0)
	forge.prism(outer, CANOPY.y + 0.44, CANOPY.y + FASCIA, true)
	_soffit(forge, outer, lod)
	if lod > 0:
		return
	for side: float in [-1.0, 1.0]:
		_brand(forge, Vector3(CANOPY.x, CANOPY.y + 0.56, CANOPY.z + side * (CANOPY_HALF.y + 0.02)), 0.0 if side > 0.0 else PI, 0.54)
		_brand(forge, Vector3(CANOPY.x + side * (CANOPY_HALF.x + 0.02), CANOPY.y + 0.56, CANOPY.z), side * PI * 0.5, 0.54)


## Plafón: `polygon` solo mira hacia arriba, así que se arma en un marco volteado.
static func _soffit(forge: Forge, plan: PackedVector2Array, lod: int) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, CANOPY.y, CANOPY.z * 2.0))
	# El giro espeja z respecto al centro, y la planta es simétrica.
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.polygon(plan, 0.0)
	if lod == 0:
		for i: int in 5:
			for z: float in [-6.5, -2.2, 2.2, 6.5]:
				forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.97, 0.90), Forge.Mode.NEON, 0, 60)
				forge.box(Vector3(CANOPY.x - 12.0 + i * 6.0, 0.03, CANOPY.z + z), Vector3(0.95, 0.06, 0.95))
	forge.xf = home


## Marca: el médano (dos crestas y un sol) y el nombre.
static func _brand(forge: Forge, at: Vector3, yaw: float, high: float) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), at)
	var x := -high * 4.0
	forge.paint(Forge.Layer.SMOOTH, GLOW, Forge.Mode.NEON, 0, 30).ambient(1.0, 1.0)
	for i: int in 12:
		var a := TAU * i / 12.0
		var b := TAU * (i + 1) / 12.0
		var hub := Vector3(x + high * 0.35, high * 0.72, 0.01)
		forge.tri(hub, hub + Vector3(cos(a), sin(a), 0.0) * high * 0.27, hub + Vector3(cos(b), sin(b), 0.0) * high * 0.27)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.NEON, 0, 16)
	for dune: Vector3 in [Vector3(-0.75, 1.15, 0.62), Vector3(0.05, 1.05, 0.44)]:
		var foot := x + dune.x * high
		for i: int in 6:
			var t0 := i / 6.0
			var t1 := (i + 1) / 6.0
			forge.quad(Vector3(foot + t0 * dune.y * high, 0.0, 0.03), Vector3(foot + t1 * dune.y * high, 0.0, 0.03),
				Vector3(foot + t1 * dune.y * high, sin(PI * pow(t1, 1.5)) * dune.z * high, 0.03),
				Vector3(foot + t0 * dune.y * high, sin(PI * pow(t0, 1.5)) * dune.z * high, 0.03))
	forge.xf = home
	forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), at) * Transform3D(Basis.IDENTITY, Vector3(high * 1.2, 0.0, 0.0))
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.NEON, 0, 26)
	Kit.Letras.solid(forge, "MÉDANO", high, high * 0.18, 0.08)
	forge.xf = home


## Tótem de precios de 11 m con cara a los dos sentidos de la carretera.
static func _totem(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, CREAM, Forge.Mode.PAINT).ambient(0.6, 1.0)
	if lod > 0:
		forge.box(TOTEM + Vector3(0.0, 6.9, 0.0), Vector3(0.5, 8.2, 3.6), "")
		forge.box(TOTEM + Vector3(0.0, 1.4, 0.0), Vector3(0.4, 2.8, 2.6), "bt")
		if lod == 1:
			_far_prices(forge)
		return
	var half := Vector2(0.28, 1.85)
	var plan := Kit.round_rect(Vector2(TOTEM.x, TOTEM.z), half, 0.27, 5)
	forge.prism(plan, 2.8, 11.0, true)
	forge.box(TOTEM + Vector3(0.0, 2.75, 0.0), Vector3(0.3, 0.1, 3.3), "t")
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT)
	forge.prism(Kit.round_rect(Vector2(TOTEM.x, TOTEM.z), half + Vector2(0.03, 0.03), 0.3, 5), 8.3, 8.45, false)
	Kit.steel(forge)
	for z: float in [-1.2, 1.2]:
		Kit.tube(forge, TOTEM + Vector3(0.0, 0.3, z), TOTEM + Vector3(0.0, 2.8, z), 0.13, 12)
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.5, 1.0)
	forge.prism(Kit.round_rect(Vector2(TOTEM.x, TOTEM.z), Vector2(1.0, 2.5), 0.5, 5), 0.0, 0.42, true)
	for side: float in [-1.0, 1.0]:
		_prices(forge, side)


## De lejos los precios se reducen a su franja de color.
static func _far_prices(forge: Forge) -> void:
	for i: int in PRICES.size():
		forge.paint(Forge.Layer.SMOOTH, PRICES[i][2], Forge.Mode.PAINT)
		forge.box(TOTEM + Vector3(0.0, 7.4 - i * 1.42, 0.0), Vector3(0.56, 1.2, 3.2), "tbns")


static func _prices(forge: Forge, side: float) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, side * PI * 0.5), TOTEM + Vector3(side * 0.3, 0.0, 0.0))
	_brand(forge, Vector3(0.1, 9.35, 0.01), 0.0, 0.36)
	for i: int in PRICES.size():
		var y := 7.2 - i * 1.4
		forge.paint(Forge.Layer.SMOOTH, PRICES[i][2], Forge.Mode.PAINT).ambient(1.0, 1.0)
		forge.box(Vector3(0.0, y + 0.42, 0.0), Vector3(3.1, 1.14, 0.06), "n")
		forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.NEON, 0, 14)
		Kit.text(forge, PRICES[i][0], Vector3(0.0, y + 0.62, 0.05), 0.24, 0.04)
		forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.93, 0.70), Forge.Mode.NEON, 0, 34)
		Kit.text(forge, PRICES[i][1], Vector3(0.0, y - 0.05, 0.05), 0.56, 0.085)
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT)
	Kit.text(forge, "TIENDA - COMEDOR", Vector3(0.0, 3.5, 0.02), 0.24, 0.045)
	Kit.text(forge, "ABIERTO 24 HORAS", Vector3(0.0, 3.05, 0.02), 0.2, 0.036)
	forge.xf = home


## Cajones frente a los locales y batería de tráileres al costado.
static func _parking(forge: Forge) -> void:
	for i: int in 11:
		var x := -36.0 + i * 2.8
		Kit.bay_line(forge, Vector2(x, -4.4), Vector2(x, 0.8), 0.12)
		if i < 10:
			_stop(forge, Vector3(x + 1.4, 0.0, -4.1), 1.8, 0.0)
	for i: int in 7:
		var x := 40.0 + i * 5.0
		Kit.bay_line(forge, Vector2(x, -62.0), Vector2(x + 7.0, -36.0), 0.16)
		if i < 6:
			_stop(forge, Vector3(x + 2.7, 0.0, -61.0), 2.6, 0.0)
	Kit.stripe(forge, Vector2(-16.0, 32.5), Vector2(34.0, 0.15), Kit.YELLOW)
	for arrow: Vector3 in [Vector3(-63.0, 46.0, -1.0), Vector3(63.0, 46.0, 1.0)]:
		var tip := Vector2(arrow.x, arrow.y + arrow.z * 2.0)
		Kit.bay_line(forge, Vector2(arrow.x, arrow.y - arrow.z * 1.8), Vector2(arrow.x, arrow.y + arrow.z * 0.6), 0.22)
		forge.polygon(PackedVector2Array([tip, Vector2(tip.x - 0.55, tip.y - arrow.z * 1.5), Vector2(tip.x + 0.55, tip.y - arrow.z * 1.5)]), 0.012)


static func _stop(forge: Forge, at: Vector3, wide: float, yaw: float) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), at)
	forge.paint(Forge.Layer.CONCRETE, Kit.YELLOW, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.prism(PackedVector2Array([Vector2(-wide * 0.5, -0.09), Vector2(-wide * 0.5, 0.09), Vector2(wide * 0.5, 0.09), Vector2(wide * 0.5, -0.09)]), 0.0, 0.12)
	forge.xf = home


## Luminarias, jardinera de la orilla y aire y agua.
static func _yard(forge: Forge) -> void:
	for spot: Vector2 in [Vector2(-50.0, 36.0), Vector2(36.0, 36.0), Vector2(76.0, -20.0), Vector2(36.0, -48.0)]:
		forge.paint(Forge.Layer.CONCRETE, Kit.YELLOW, Forge.Mode.PAINT).ambient(0.5, 1.0)
		forge.lathe(Vector3(spot.x, 0.0, spot.y), PackedVector2Array([Vector2(0.42, 0.0), Vector2(0.42, 0.8), Vector2(0.0, 0.8)]), 14)
		Kit.lamp_post(forge, Vector3(spot.x, 0.8, spot.y), 9.0)
	Bomba.air_station(forge, Vector3(27.0, 0.0, 26.0))
	Bomba.planter(forge, Vector2(0.0, 51.5), Vector2(33.0, 1.6))


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array([TOTEM.x, 0.21, TOTEM.z, 2.0, 0.42, 5.0, 0.0, TOTEM.x, 1.5, TOTEM.z, 0.3, 3.0, 2.7, 0.0])
	for spot: Vector2 in [Vector2(-50.0, 36.0), Vector2(36.0, 36.0), Vector2(76.0, -20.0), Vector2(36.0, -48.0)]:
		out.append_array([spot.x, 1.5, spot.y, 0.7, 3.0, 0.7, 0.0])
	out.append_array(Bomba.build_boxes(CANOPY))
	out.append_array(Locales.build_boxes())
	return out
