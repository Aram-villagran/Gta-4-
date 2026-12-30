extends RefCounted
## Caseta de peaje Sacramento, 1:1 sobre la carretera federal. Los carriles con eje en
## x = ±4.75 y ±8.25 quedan libres, y los manuales de ±14.5 tienen la pluma abajo.
## El sentido x > 0 avanza hacia -Z. El asfalto lo pone ground/road_surface.gd.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")
const Techo := preload("res://scripts/corridor/pieces/caseta_techo.gd")
const Servicios := preload("res://scripts/corridor/pieces/caseta_servicios.gd")
## Las casetillas, plumas y semáforos son los mismos de las aduanas.
const Carriles := preload("res://scripts/corridor/pieces/aduana_kit.gd")

## Isletas [centro x, medio ancho, medio largo]: camellón, intermedia y orilla.
const ISLANDS: Array[Vector3] = [Vector3(0.0, 2.7, 17.0), Vector3(11.35, 1.2, 13.0), Vector3(17.75, 1.25, 13.0)]
const LANES: Array[float] = [4.75, 8.25, 14.5]
const TRIM := Color(0.08, 0.30, 0.27)
const DECK := 0.15


static func build(forge: Forge, lod: int) -> void:
	if lod == 2:
		_silhouette(forge)
		return
	for side: float in [-1.0, 1.0]:
		for i: int in ISLANDS.size():
			if i > 0 or side > 0.0:
				Kit.island(forge, Vector3(side * ISLANDS[i].x, 0.0, 0.0), Vector2(ISLANDS[i].y, ISLANDS[i].z), lod)
	Techo.build(forge, lod)
	Servicios.build(forge, lod)
	if lod > 0:
		forge.paint(Forge.Layer.SMOOTH, TRIM).ambient(0.6, 1.0)
		for booth: Vector3 in _booths():
			forge.box(booth + Vector3(0.0, 1.3, 0.0), Vector3(1.9, 2.6, 3.0))
		return
	for booth: Vector3 in _booths():
		Carriles._booth(forge, booth, 1.8, TRIM)
	for side: float in [-1.0, 1.0]:
		_lanes(forge, side)
		_noses(forge, side)


static func _booths() -> Array[Vector3]:
	return [Vector3(0.0, DECK, 1.95), Vector3(0.0, DECK, -1.95), Vector3(11.35, DECK, -1.5), Vector3(-11.35, DECK, 1.5)]


## Plumas, semáforos, tableros y pintura de los tres carriles de un sentido.
static func _lanes(forge: Forge, side: float) -> void:
	var ahead := -side
	Carriles._gate(forge, Vector3(side * 2.25, DECK, ahead * 6.6), side, true)
	Carriles._gate(forge, Vector3(side * 10.75, DECK, ahead * 6.6), -side, true)
	Carriles._gate(forge, Vector3(side * 12.1, DECK, ahead * 6.6), side, false)
	for i: int in LANES.size():
		var x := side * LANES[i]
		Carriles.signal_head(forge, Vector3(x, 5.62, side * 7.55), side, i < 2, str(i + 1))
		_board(forge, x, side, "TAG" if i == 1 else "EFECTIVO")
		Kit.stripe(forge, Vector2(x, side * 5.0), Vector2(3.0, 0.45), Kit.WHITE)
		for k: int in 6:
			Kit.stripe(forge, Vector2(x, side * (24.0 + k * 1.1 + (k / 3) * 4.0)), Vector2(3.1, 0.35), Kit.YELLOW)
	# Reductor solo donde de todos modos hay que parar.
	forge.paint(Forge.Layer.CONCRETE, Kit.YELLOW, Forge.Mode.PAINT).ambient(0.8, 1.0)
	forge.prism(PackedVector2Array([Vector2(side * 14.5 - 1.7, side * 8.6 - 0.2), Vector2(side * 14.5 - 1.7, side * 8.6 + 0.2),
		Vector2(side * 14.5 + 1.7, side * 8.6 + 0.2), Vector2(side * 14.5 + 1.7, side * 8.6 - 0.2)]), 0.0, 0.05)


static func _board(forge: Forge, x: float, side: float, line: String) -> void:
	var at := Vector3(x, 6.62, side * 7.5)
	forge.paint(Forge.Layer.SMOOTH, Color(0.02, 0.27, 0.17), Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.box(at, Vector3(2.9, 0.86, 0.1), "")
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
	Kit.text(forge, line, at + Vector3(0.0, -0.22, side * 0.075), 0.44, 0.075, 0.0 if side > 0.0 else PI)


## Remate de cada isleta hacia el tránsito que llega: amortiguador a franjas, barrera
## de concreto, bolardos y tablero de tarifas.
static func _noses(forge: Forge, side: float) -> void:
	for i: int in ISLANDS.size():
		var spot := ISLANDS[i]
		var x := side * spot.x
		var tip := side * (spot.z - spot.y)
		Kit.banded(forge, Vector3(x, DECK, tip), minf(spot.y * 0.7, 1.1), 0.24, 5, 14)
		if i == 0:
			for off: float in [-1.6, 1.6]:
				Carriles._jersey(forge, Vector3(off, DECK, tip - side * 4.6), 4.4)
			_rates(forge, Vector3(0.0, DECK, tip - side * 2.4), side)
		else:
			Carriles._jersey(forge, Vector3(x, DECK, tip - side * 2.6), 2.8)
			for z: float in [2.0, -4.2] if i == 1 else [0.0, 3.0, -3.0, -6.0]:
				Kit.bollard(forge, Vector3(x, DECK, side * z))


## Tablero de tarifas en el camellón.
static func _rates(forge: Forge, at: Vector3, side: float) -> void:
	Kit.steel(forge)
	for x: float in [-1.15, 1.15]:
		forge.box(at + Vector3(x, 1.7, 0.0), Vector3(0.12, 3.4, 0.12), "b")
	forge.paint(Forge.Layer.SMOOTH, Color(0.05, 0.16, 0.34), Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.box(at + Vector3(0.0, 2.55, 0.0), Vector3(2.3, 1.9, 0.09), "")
	var yaw := 0.0 if side > 0.0 else PI
	var lines: Array[String] = ["TARIFAS", "AUTO 98", "CAMIÓN 212", "TRÁILER 305"]
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
	for i: int in lines.size():
		Kit.text(forge, lines[i], at + Vector3(0.0, 3.12 - i * 0.44, side * 0.07), 0.24 if i > 0 else 0.28, 0.04, yaw)


static func _silhouette(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, Techo.SKIN).ambient(0.7, 1.0)
	forge.box(Vector3(0.0, 7.6, 0.0), Vector3(Techo.HALF * 1.4, 1.6, Techo.DEEP * 2.0), "")
	for x: float in [-11.35, 0.0, 11.35]:
		forge.box(Vector3(x, 3.4, 0.0), Vector3(1.2, 6.8, 9.0), "bt")
	Servicios.build(forge, 2)


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for side: float in [-1.0, 1.0]:
		for i: int in ISLANDS.size():
			var spot := ISLANDS[i]
			if i > 0 or side > 0.0:
				out.append_array([side * spot.x, 0.075, 0.0, spot.y * 2.0, 0.15, (spot.z - spot.y * 0.4) * 2.0, 0.0])
			var tip := side * (spot.z - spot.y)
			if i > 0:
				out.append_array([side * spot.x, 0.7, tip - side * 1.6, 1.5, 1.4, 4.8, 0.0])
				continue
			out.append_array([0.0, 0.75, tip, 2.2, 1.5, 2.2, 0.0])
			out.append_array([0.0, 0.55, tip - side * 4.6, 3.6, 1.1, 4.4, 0.0])
		out.append_array([side * 14.2, 1.05, -side * 6.3, 3.9, 0.4, 0.2, 0.0])
	for booth: Vector3 in _booths():
		out.append_array([booth.x, 1.4, booth.z, 1.9, 2.8, 2.9, 0.0])
	out.append_array(Techo.build_boxes())
	out.append_array(Servicios.build_boxes())
	return out
