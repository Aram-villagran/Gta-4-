extends RefCounted
## Predios sin edificio: baldío tras su barda pintada y estacionamiento de cajones con
## caseta. También las naves y los patios del corazón de las manzanas anchas.

const C := preload("res://scripts/corridor/kit/caras.gd")
const Casco := preload("res://scripts/corridor/lots/casco.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Fachada := preload("res://scripts/corridor/kit/fachada.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")
const BARDA := 2.4


static func planea(l: Dictionary, rng: RandomNumberGenerator) -> void:
	l["tipo"] = &"baldio" if rng.randf() < 0.45 and l["sector"] != 3 else &"estacionamiento"
	l["fondo"] = l["predio"]
	l["niveles"] = 0
	l["h"] = BARDA if l["tipo"] == &"baldio" else 0.0
	l["cajas"] = [[0.0, l["ancho"], 0.0, -0.25, BARDA]]
	if l["tipo"] == &"estacionamiento":
		l["cajas"] = [[0.6, 2.8, -1.0, -3.4, 2.6]]


static func construye(f: F, l: Dictionary) -> void:
	var rng := Casco.dado(l)
	f.xf = l["xf"]
	if l["tipo"] == &"baldio":
		_baldio(f, l, rng)
	else:
		_estacionamiento(f, l, rng)
	f.xf = Transform3D.IDENTITY


static func _baldio(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var pinta := [F.Layer.STUCCO, [Color(0.92, 0.9, 0.84), Color(0.85, 0.7, 0.4), Color(0.6, 0.72, 0.75)][rng.randi() % 3]]
	f.paint(F.Layer.DIRT, Color.WHITE)
	f.ambient(0.85, 0.85)
	C.encima(f, 0.0, ancho, 0.03, -l["fondo"], 0.0)
	Fachada.barda(f, pinta, 0.0, ancho - 3.4, BARDA)
	f.paint(F.Layer.CORRUGATED, Color(0.45, 0.5, 0.5))
	f.ambient(0.5, 0.95)
	f.box(Vector3(ancho - 1.7, 1.1, -0.1), Vector3(3.3, 2.0, 0.08), "")
	Rotulos.letras(f, [F.Layer.SMOOTH, Color(0.65, 0.1, 0.08)], ["SE VENDE", "SE RENTA", "NO ANUNCIAR", "TERRENO"][rng.randi() % 4],
		(ancho - 3.4) * 0.5, 0.85, 0.045, 0.85, ancho - 5.0)
	# Cascajo olvidado al fondo: un par de montones con tierra encima.
	f.paint(F.Layer.ROCK, Color(0.75, 0.68, 0.6))
	f.ambient(0.5, 1.0)
	for i in 2:
		var p := Vector3(rng.randf_range(2.0, ancho - 2.0), 0.0, -rng.randf_range(6.0, l["fondo"] - 4.0))
		f.lathe(p, PackedVector2Array([Vector2(1.9, 0.0), Vector2(1.1, 0.55), Vector2(0.0, 0.85)]), 7)


static func _estacionamiento(f: F, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var ancho: float = l["ancho"]
	var fondo: float = l["fondo"]
	var texano: bool = l["sector"] == 3
	cajones(f, 0.0, ancho, -fondo, 0.0)
	f.paint(F.Layer.STUCCO, Color(0.9, 0.86, 0.75))
	f.ambient(0.55, 1.0)
	f.box(Vector3(1.7, 1.3, -2.2), Vector3(2.2, 2.6, 2.4))
	f.paint(F.Layer.SMOOTH, Color(0.45, 0.55, 0.6), F.Mode.GLASS, 5, 255)
	C.pano(f, 0.95, 2.45, 1.0, 2.0, -0.985)
	C.canto_der(f, 2.815, 1.0, 2.0, -3.1, -1.3)
	f.paint(F.Layer.CONCRETE, Color(0.8, 0.78, 0.74))
	f.box(Vector3(1.7, 2.68, -2.2), Vector3(2.8, 0.16, 3.0), "b")
	var x := ancho - 1.4
	f.paint(F.Layer.SMOOTH, Color(0.3, 0.3, 0.32), F.Mode.METAL, 150, 130)
	C.barra(f, Vector3(x, 0.0, -0.5), Vector3(x, 5.6, -0.5), 0.16)
	var antes := f.xf
	f.xf = antes * Transform3D(Basis.IDENTITY, Vector3(x, 0.0, -0.5))
	Rotulos.tablero(f, rng, "P" if texano else "E", -0.75, 0.75, 4.2, 1.3, false, -0.05)
	f.xf = antes


## Asfalto con cajones de 2.6 m a los dos lados de un pasillo.
static func cajones(f: F, x0: float, x1: float, z0: float, z1: float) -> void:
	f.paint(F.Layer.ASPHALT, Color(0.9, 0.9, 0.9))
	f.ambient(0.9, 0.9)
	C.encima(f, x0, x1, 0.02, z0, z1)
	f.paint(F.Layer.SMOOTH, Color(0.88, 0.86, 0.78), F.Mode.PAINT)
	var n := mini(floori((z1 - z0 - 6.0) / 2.6), 7)
	for i in n + 1:
		var z := z1 - 5.0 - i * 2.6
		C.encima(f, x0 + 0.2, x0 + 5.0, 0.035, z - 0.05, z + 0.05)
		C.encima(f, x1 - 5.0, x1 - 0.2, 0.035, z - 0.05, z + 0.05)


## Nave de lámina a dos aguas con el caballete a lo largo de z, frente en `xf`.
static func nave(f: F, m: Array, ancho: float, fondo: float, alero: float, cumbre: float) -> void:
	C.pinta(f, m)
	f.ambient(0.55, 1.0)
	for lado: int in 4:
		var antes := f.xf
		f.xf = C.cara(antes, ancho, fondo, lado)
		var largo := ancho if lado % 2 == 0 else fondo
		C.pano(f, 0.0, largo, 0.0, alero, 0.0)
		if lado % 2 == 0:
			f.tri(Vector3(0.0, alero, 0.0), Vector3(largo, alero, 0.0), Vector3(largo * 0.5, cumbre, 0.0))
		f.xf = antes
	var medio := ancho * 0.5
	var v := 0.35
	var baja := alero - v * (cumbre - alero) / medio
	f.paint(F.Layer.CORRUGATED, Color(0.8, 0.8, 0.78))
	f.ambient(0.9, 1.0)
	f.quad(Vector3(-v, baja, -fondo - v), Vector3(-v, baja, v), Vector3(medio, cumbre, v), Vector3(medio, cumbre, -fondo - v))
	f.quad(Vector3(ancho + v, baja, v), Vector3(ancho + v, baja, -fondo - v), Vector3(medio, cumbre, -fondo - v), Vector3(medio, cumbre, v))
	f.paint(F.Layer.SMOOTH, Color(0.42, 0.4, 0.38))
	f.ambient(0.4, 0.5)
	f.quad(Vector3(-v, baja - 0.02, v), Vector3(-v, baja - 0.02, -fondo - v), Vector3(medio, cumbre - 0.04, -fondo - v), Vector3(medio, cumbre - 0.04, v))
	f.quad(Vector3(ancho + v, baja - 0.02, -fondo - v), Vector3(ancho + v, baja - 0.02, v), Vector3(medio, cumbre - 0.04, v), Vector3(medio, cumbre - 0.04, -fondo - v))
