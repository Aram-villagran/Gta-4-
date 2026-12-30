extends RefCounted
## Planta baja de Wells Fargo Plaza: vestíbulo de vidrio remetido a doble altura, la
## torre apoyada en columnas, y la plaza de granito con jardineras de agaves.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const SOFFIT := 8.3
## Dos centímetros sobre el piso de la manzana para que los planos no se peleen.
const PAD := 0.17
const LOBBY := Vector2(34.0, 18.0)
const STONE := Color(0.78, 0.74, 0.70)
const BRONZE := Color(0.22, 0.17, 0.12)
const PLANTERS: Array[Vector2] = [
	Vector2(-20.0, 19.5), Vector2(20.0, 19.5), Vector2(-20.0, -18.5), Vector2(20.0, -18.5)]


static func build(forge: Forge) -> void:
	_plaza(forge)
	var home := forge.xf
	for i in 4:
		var wide := LOBBY.x if i % 2 == 0 else LOBBY.y
		var out := (LOBBY.y if i % 2 == 0 else LOBBY.x) * 0.5
		forge.xf = Vanos.face(home, Basis(Vector3.UP, i * PI * 0.5) * Vector3(0.0, 0.0, out), i * PI * 0.5)
		_glazing(forge, wide, i)
		if i % 2 == 0:
			_portal(forge)
	forge.xf = home
	_columns(forge)
	_soffit(forge)
	for spot in PLANTERS:
		_planter(forge, spot)
	_sign(forge)


static func boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array([
		0.0, PAD * 0.5, 1.0, 58.0, PAD, 48.0, 0.0,
		0.0, SOFFIT * 0.5, 0.0, LOBBY.x, SOFFIT, LOBBY.y, 0.0,
		0.0, 0.8, 22.0, 13.0, 1.3, 0.9, 0.0,
	])
	for spot in columns():
		out.append_array([spot.x, SOFFIT * 0.5, spot.y, 1.2, SOFFIT, 1.2, 0.0])
	for spot in PLANTERS:
		out.append_array([spot.x, 0.45, spot.y, 9.0, 0.7, 2.6, 0.0])
	return out


static func columns() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z: float in [-12.9, 12.9]:
		for i in 5:
			out.append(Vector2((i - 2) * 9.4, z))
	for x: float in [-20.9, 20.9]:
		for z: float in [-5.0, 5.0]:
			out.append(Vector2(x, z))
	return out


static func _plaza(forge: Forge) -> void:
	forge.paint(Forge.Layer.SIDEWALK, Color(0.80, 0.78, 0.76)).ambient(1.0)
	forge.box(Vector3(0.0, PAD * 0.5, 1.0), Vector3(58.0, PAD, 48.0), "b")
	# Despiece de granito oscuro alineado con los ejes de las columnas.
	forge.paint(Forge.Layer.SMOOTH, Color(0.34, 0.31, 0.30)).ambient(0.9)
	for i in 5:
		forge.box(Vector3((i - 2) * 9.4, PAD + 0.006, 1.0), Vector3(0.5, 0.012, 48.0), "bnswe")
	for z: float in [-20.0, -12.9, 12.9, 17.2]:
		for i in 6:
			var x := (i - 2.5) * 9.4
			forge.box(Vector3(clampf(x, -23.8, 23.8), PAD + 0.006, z), Vector3(8.9 if absf(x) < 20.0 else 9.4, 0.012, 0.5), "bnswe")


## Cancel de piso a plafón: dos hileras de vidrio encendido y manguetería de bronce.
static func _glazing(forge: Forge, wide: float, side: int) -> void:
	var v := Vanos.new(forge, Forge.Layer.SMOOTH, BRONZE, 211 * side)
	v.lit = 1.0
	var count := roundi(wide / 3.4)
	var pitch := wide / count
	for i in count:
		var x := -wide * 0.5 + i * pitch
		v.pane(x, PAD, x + pitch, 4.3, 0.0)
		v.pane(x, 4.3, x + pitch, SOFFIT, 0.0)
	forge.paint(Forge.Layer.SMOOTH, BRONZE, Forge.Mode.METAL, 190, 100).ambient(0.6, 0.9)
	for i in count + 1:
		forge.box(Vector3(-wide * 0.5 + i * pitch, SOFFIT * 0.5, 0.05), Vector3(0.14, SOFFIT, 0.26), "nbt")
	for y: float in [PAD + 0.15, 4.3, SOFFIT - 0.15]:
		forge.box(Vector3(0.0, y, 0.04), Vector3(wide, 0.3 if y != 4.3 else 0.16, 0.18), "nwe")


## Cubo de acceso: marco grueso de bronce, dos hojas y su marquesina iluminada.
static func _portal(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, BRONZE, Forge.Mode.METAL, 190, 100).ambient(0.5, 1.0)
	for x: float in [-3.2, 3.2]:
		forge.box(Vector3(x, 1.75, 1.1), Vector3(0.4, 3.2, 2.2), "bn")
	forge.box(Vector3(0.0, 3.5, 1.35), Vector3(7.6, 0.4, 2.9), "n")
	for x: float in [-1.5, 0.0, 1.5]:
		forge.box(Vector3(x, 1.7, 0.2), Vector3(0.12, 3.1, 0.12), "nbt")
	for x: float in [-0.25, 0.25]:
		forge.beam(Vector3(x, 1.0, 0.34), Vector3(x, 1.7, 0.34), 0.05, 0.05, Vector3.RIGHT)
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.90, 0.74), Forge.Mode.LAMP, 0, 60).ambient(1.0)
	forge.box(Vector3(0.0, 3.29, 1.3), Vector3(5.6, 0.02, 0.5), "tnswe")


static func _columns(forge: Forge) -> void:
	for spot in columns():
		var plan := PackedVector2Array()
		for i in 8:
			var angle := (floorf(i * 0.5) + (0.09 if i % 2 == 0 else 0.41) * 2.0) * PI * 0.5
			plan.append(spot + Vector2(cos(angle), -sin(angle)) * 0.72)
		forge.paint(Forge.Layer.CONCRETE, STONE).ambient(0.45, 0.85)
		forge.prism(plan, PAD, SOFFIT, false)
		forge.paint(Forge.Layer.SMOOTH, BRONZE, Forge.Mode.METAL, 190, 100).ambient(0.4, 0.6)
		forge.box(Vector3(spot.x, PAD + 0.12, spot.y), Vector3(1.56, 0.24, 1.56), "b")


## Plafón bañado por la luz del vestíbulo: LAMP muy bajo, más los focos empotrados.
static func _soffit(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.86, 0.80, 0.70), Forge.Mode.LAMP, 0, 3).ambient(0.7)
	forge.box(Vector3(0.0, SOFFIT + 0.1, 0.0), Vector3(40.0, 0.2, 28.0), "tnswe")
	for x: float in [-21.0, 21.0]:
		forge.box(Vector3(x, SOFFIT + 0.1, 0.0), Vector3(2.0, 0.2, 24.0), "tnswe")
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.92, 0.78), Forge.Mode.LAMP, 0, 110).ambient(1.0)
	for i in 10:
		for z: float in [-11.0, 11.0]:
			forge.box(Vector3((i - 4.5) * 4.2, SOFFIT - 0.02, z), Vector3(0.45, 0.02, 0.45), "tnswe")


## Jardinera de granito con agaves: rosetas de pencas a dos caras.
static func _planter(forge: Forge, spot: Vector2) -> void:
	var foot := Vector3(spot.x, 0.0, spot.y)
	forge.paint(Forge.Layer.CONCRETE, STONE).ambient(0.5, 1.0)
	for z: float in [-1.15, 1.15]:
		forge.box(foot + Vector3(0.0, 0.47, z), Vector3(9.0, 0.65, 0.3), "b")
	for x: float in [-4.35, 4.35]:
		forge.box(foot + Vector3(x, 0.47, 0.0), Vector3(0.3, 0.65, 2.0), "bns")
	forge.paint(Forge.Layer.DIRT, Color(0.75, 0.68, 0.60)).ambient(0.6)
	forge.box(foot + Vector3(0.0, 0.4, 0.0), Vector3(8.4, 0.5, 2.0), "bnswe")
	for p in 4:
		agave(forge, foot + Vector3((p - 1.5) * 2.1, 0.62, 0.0), p, 1.0)


## Roseta de ocho pencas a dos caras. La usan también los arriates de San Jacinto.
static func agave(forge: Forge, root: Vector3, phase: float, size: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.30, 0.42, 0.30)).ambient(0.45, 1.0)
	for i in 8:
		var turn := Basis(Vector3.UP, i * 2.4 + phase).scaled(Vector3.ONE * size)
		var tip := root + turn * Vector3(0.0, 0.55 + 0.05 * i, 0.85 - 0.07 * i)
		var a := root + turn * Vector3(-0.13, 0.0, 0.05)
		var b := root + turn * Vector3(0.13, 0.0, 0.05)
		forge.tri(a, b, tip)
		forge.tri(b, a, tip)


## Muro bajo con el nombre del edificio frente a la banqueta.
static func _sign(forge: Forge) -> void:
	forge.paint(Forge.Layer.CONCRETE, STONE.darkened(0.45)).ambient(0.5, 1.0)
	forge.box(Vector3(0.0, 0.8, 22.0), Vector3(13.0, 1.3, 0.6), "b")
	forge.box(Vector3(0.0, 0.25, 22.0), Vector3(13.6, 0.2, 0.9), "b")
	var home := forge.xf
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.92, 0.78), Forge.Mode.LAMP, 0, 40).ambient(1.0)
	forge.xf = home * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 22.31))
	Letras.write(forge, "WELLS FARGO PLAZA", 0.7, 0.11)
	forge.xf = home
