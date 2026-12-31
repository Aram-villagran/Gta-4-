extends RefCounted
## Arcos de acero a los lados del puente Paso del Norte, con tirantes, travesaños, letreros
## bilingües, banderas de cada país en su mitad y la señal de velocidad de cada sistema.
## El origen queda once metros al sur del centro del puente, en la celda vecina, para
## repartir los vértices. Todo lo dibujado usa z medida desde el centro del puente.

const F := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/ep_kit.gd")
const Aduana := preload("res://scripts/corridor/pieces/aduana.gd")

const CENTRO := -11.0
const LADO := 10.55
const LUZ := 44.0
const FLECHA := 11.5
const ARRANQUE := -0.9
const ACERO := Color(0.90, 0.91, 0.90)
const VERDE := Color(0.02, 0.30, 0.16)
const BLANCO := Color(0.95, 0.95, 0.93)
const ROJO := Color(0.70, 0.03, 0.09)
const PORTICO := 5.9


static func build(f: F, lod: int) -> void:
	var casa := f.xf
	f.xf = casa * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, CENTRO))
	for lado: float in [-1.0, 1.0]:
		_arco(f, lado * LADO, lod)
	_travesanos(f, lod)
	if lod == 0:
		_letreros(f)
		_banderas(f)
		_velocidad(f)
	f.xf = casa


static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for lado: float in [-1.0, 1.0]:
		for punta: float in [-1.0, 1.0]:
			out.append_array([lado * LADO, 1.2, CENTRO + punta * (LUZ - 1.4), 0.9, 4.4, 3.4, 0.0])
	return out


static func _alto(z: float) -> float:
	return ARRANQUE + FLECHA * (1.0 - z * z / (LUZ * LUZ))


static func _arco(f: F, x: float, lod: int) -> void:
	var n: int = [22, 10, 6][lod]
	f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 60, 120).ambient(0.8, 1.0)
	for i: int in n:
		var za := lerpf(-LUZ, LUZ, float(i) / n)
		var zb := lerpf(-LUZ, LUZ, float(i + 1) / n)
		f.beam(Vector3(x, _alto(za), za), Vector3(x, _alto(zb), zb), 0.62, 0.85, Vector3.UP)
	f.box(Vector3(x, -0.55, 0.0), Vector3(0.5, 0.7, LUZ * 2.0), "")
	if lod == 2:
		return
	f.paint(F.Layer.SMOOTH, ACERO.darkened(0.1), F.Mode.METAL, 90, 110)
	for i: int in range(1, 16):
		var z := lerpf(-LUZ, LUZ, i / 16.0)
		if _alto(z) > 1.0 and (lod == 0 or i % 2 == 0):
			f.box(Vector3(x, (_alto(z) - 0.2) * 0.5, z), Vector3(0.13, _alto(z) + 0.2, 0.13), "bt")


## Vigas entre los dos arcos, solo donde dejan más de seis metros libres.
static func _travesanos(f: F, lod: int) -> void:
	f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 60, 120).ambient(0.8, 1.0)
	var puestos: Array[float] = [-26.0, -13.0, 0.0, 13.0, 26.0]
	for z: float in puestos:
		f.box(Vector3(0.0, _alto(z) - 0.1, z), Vector3(LADO * 2.0, 0.6, 0.5), "ew")
	if lod > 0:
		return
	for i: int in puestos.size() - 1:
		var a := puestos[i]
		var b := puestos[i + 1]
		for s: float in [-1.0, 1.0]:
			f.beam(Vector3(-LADO * s, _alto(a), a), Vector3(LADO * s, _alto(b), b), 0.2, 0.2, Vector3.UP)


## Tablero verde en cada boca: cada quien lee la bienvenida del país al que llega.
static func _letreros(f: F) -> void:
	for cara: Array in [[26.4, 0.0, "WELCOME TO THE UNITED STATES", "BIENVENIDOS A ESTADOS UNIDOS", "EL PASO, TEXAS"],
			[-26.4, PI, "BIENVENIDOS A MÉXICO", "WELCOME TO MEXICO", "CIUDAD JUÁREZ, CHIHUAHUA"]]:
		var z: float = cara[0]
		var frente := signf(z)
		f.paint(F.Layer.SMOOTH, VERDE).ambient(0.9, 1.0)
		f.box(Vector3(0.0, PORTICO + 1.05, z), Vector3(15.0, 2.1, 0.16), "")
		f.paint(F.Layer.SMOOTH, ACERO, F.Mode.METAL, 60, 120)
		for x: float in [-6.0, 6.0]:
			f.box(Vector3(x, PORTICO + 1.05, z - frente * 0.2), Vector3(0.18, 2.4, 0.22), "")
		for i: int in 3:
			var tam: float = [0.62, 0.40, 0.34][i]
			var y: float = PORTICO + ([1.30, 0.72, 0.18] as Array[float])[i]
			Kit.texto(f, Vector3(0.0, y, z + frente * 0.14), cara[1], cara[2 + i], tam, BLANCO)


static func _banderas(f: F) -> void:
	var mexico: Array[Color] = [VERDE, BLANCO, ROJO]
	var barras: Array[Color] = []
	for i: int in 13:
		barras.append(ROJO if i % 2 == 0 else BLANCO)
	var casa := f.xf
	for x: float in [-LADO - 0.3, LADO + 0.3]:
		for z: float in [-54.0, 54.0]:
			f.xf = casa * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(x, -0.4, z))
			Aduana._flag(f, Vector3.ZERO, mexico if z > 0.0 else barras, z < 0.0)
	f.xf = casa
	f.ambient(1.0)


## Al salir del puente cambia el sistema: millas al norte, kilómetros al sur.
static func _velocidad(f: F) -> void:
	for s: Array in [[8.15, -50.0, 0.0, false], [-8.15, 50.0, PI, true]]:
		var casa := f.xf
		f.xf = casa * Transform3D(Basis(Vector3.UP, s[2]), Vector3(s[0], 0.0, s[1]))
		f.paint(F.Layer.SMOOTH, ACERO.darkened(0.2), F.Mode.METAL, 120, 120)
		f.box(Vector3(0.0, 1.7, -0.06), Vector3(0.07, 3.4, 0.07), "b")
		f.paint(F.Layer.SMOOTH, BLANCO)
		f.box(Vector3(0.0, 2.85, 0.0), Vector3(0.86, 1.1, 0.04), "")
		var tinta := Color(0.03, 0.03, 0.03)
		if s[3]:
			Kit.texto(f, Vector3(0.0, 3.12, 0.055), 0.0, "MÁXIMA", 0.12, ROJO)
			Kit.texto(f, Vector3(0.0, 2.68, 0.055), 0.0, "40", 0.36, tinta)
			Kit.texto(f, Vector3(0.0, 2.42, 0.055), 0.0, "km/h", 0.14, tinta)
		else:
			Kit.texto(f, Vector3(0.0, 3.18, 0.055), 0.0, "SPEED", 0.13, tinta)
			Kit.texto(f, Vector3(0.0, 2.98, 0.055), 0.0, "LIMIT", 0.13, tinta)
			Kit.texto(f, Vector3(0.0, 2.55, 0.055), 0.0, "25", 0.36, tinta)
			Kit.texto(f, Vector3(0.0, 2.38, 0.055), 0.0, "MPH", 0.11, tinta)
		f.xf = casa
