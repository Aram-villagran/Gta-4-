extends RefCounted
## Postes de servicio, señales y piezas de orilla. El frente mira a +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")
const Solidos := preload("res://scripts/corridor/props/solidos.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")


## Poste de concreto de 11 m con dos crucetas, aisladores y transformador. Las crucetas
## van a lo ancho de la calle (eje Z) porque los cables corren a lo largo (eje X).
static func poste_cfe(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.80, 0.78, 0.73)).ambient(0.7, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 11.0, 0.0)]), PackedFloat32Array([0.17, 0.095]), 6 if lod == 0 else 3)
	forge.paint(Forge.Layer.SMOOTH, Color(0.52, 0.50, 0.46), Forge.Mode.METAL, 60, 170)
	for y: float in [10.6, 8.6]:
		forge.beam(Vector3(0.12, y, -1.0), Vector3(0.12, y, 1.0), 0.09, 0.11)
	_transformador(forge, lod)
	if lod > 0:
		return
	forge.paint(Forge.Layer.SMOOTH, Color(0.40, 0.20, 0.12)).ambient(0.8, 1.0)
	for y: float in [10.66, 8.66]:
		for z: float in [-0.9, -0.42, 0.9]:
			Hojas.vara(forge, PackedVector3Array([Vector3(0.12, y, z), Vector3(0.12, y + 0.10, z), Vector3(0.12, y + 0.26, z)]), PackedFloat32Array([0.035, 0.07, 0.0]), 4)


## Bote cilíndrico colgado del lado de la banqueta, con sus dos boquillas.
static func _transformador(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.58, 0.62, 0.62), Forge.Mode.METAL, 60, 150).ambient(0.75, 1.0)
	var centro := Vector3(-0.42, 0.0, 0.0)
	forge.lathe(centro, PackedVector2Array([Vector2(0.0, 6.95), Vector2(0.27, 7.0), Vector2(0.27, 7.85), Vector2(0.0, 7.95)]), 8 if lod == 0 else 4)
	if lod > 0:
		return
	forge.beam(Vector3(-0.2, 7.45, 0.0), Vector3(-0.08, 7.45, 0.0), 0.16, 0.6)
	for z: float in [-0.13, 0.13]:
		Hojas.vara(forge, PackedVector3Array([centro + Vector3(0.0, 7.86, z), centro + Vector3(0.0, 8.15, z * 1.4)]), PackedFloat32Array([0.045, 0.03]), 4)


static func senal_alto(forge: Forge, lod: int) -> void:
	_octagono(forge, lod, "ALTO")


## La misma señal para El Paso.
static func senal_stop(forge: Forge, lod: int) -> void:
	_octagono(forge, lod, "STOP")


static func _octagono(forge: Forge, lod: int, texto: String) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.62, 0.64, 0.65), Forge.Mode.METAL, 120, 130).ambient(0.7, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 2.75, 0.0)]), PackedFloat32Array([0.035, 0.035]), 4 if lod == 0 else 3)
	var centro := Vector3(0.0, 2.45, 0.045)
	forge.ambient(1.0)
	Solidos.disco(forge, centro - Vector3(0.0, 0.0, 0.004), 0.40, 8, -1.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.93))
	Solidos.disco(forge, centro, 0.40, 8)
	forge.paint(Forge.Layer.SMOOTH, Color(0.72, 0.06, 0.07))
	Solidos.disco(forge, centro + Vector3(0.0, 0.0, 0.006), 0.375, 8)
	if lod > 0:
		return
	var marco := forge.xf
	forge.xf = marco * Transform3D(Basis.IDENTITY, centro + Vector3(0.0, -0.1, 0.014))
	forge.paint(Forge.Layer.SMOOTH, Color(0.95, 0.95, 0.93))
	Letras.write(forge, texto, 0.2, 0.036)
	forge.xf = marco


## Hidrante de El Paso: barril con bonete y tres tomas.
static func hidrante_us(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.78, 0.62, 0.10), Forge.Mode.PAINT).ambient(0.6, 1.0)
	if lod > 0:
		forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.13, 0.0), Vector2(0.12, 0.55), Vector2(0.0, 0.74)]), 4)
		return
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.17, 0.0), Vector2(0.17, 0.06), Vector2(0.105, 0.08), Vector2(0.105, 0.48),
		Vector2(0.145, 0.50), Vector2(0.145, 0.55), Vector2(0.09, 0.67), Vector2(0.0, 0.76)]), 7)
	forge.paint(Forge.Layer.SMOOTH, Color(0.80, 0.80, 0.78), Forge.Mode.PAINT)
	for toma: Vector3 in [Vector3(0.0, 0.34, 0.22), Vector3(0.20, 0.38, 0.0), Vector3(-0.20, 0.38, 0.0)]:
		var ancho := 0.065 if toma.x == 0.0 else 0.048
		var pie := Vector3(0.0, toma.y, 0.0)
		Hojas.vara(forge, PackedVector3Array([pie, toma, toma + (toma - pie) * 0.04]), PackedFloat32Array([ancho, ancho, 0.0]), 6)


## Descanso de orilla de carretera: murete encalado con una cruz y flores al pie.
static func barda_cruz(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.STUCCO, Color(0.93, 0.90, 0.84)).ambient(0.6, 1.0)
	forge.box(Vector3(0.0, 0.40, 0.0), Vector3(2.8, 0.8, 0.22))
	forge.box(Vector3(0.0, 0.62, 0.0), Vector3(0.62, 1.24, 0.36))
	forge.paint(Forge.Layer.CONCRETE, Color(0.86, 0.80, 0.72))
	forge.beam(Vector3(0.0, 1.24, 0.0), Vector3(0.0, 2.35, 0.0), 0.13, 0.13)
	forge.beam(Vector3(-0.36, 1.98, 0.0), Vector3(0.36, 1.98, 0.0), 0.128, 0.13)
	if lod > 0:
		return
	forge.box(Vector3(0.0, 0.83, 0.0), Vector3(2.92, 0.07, 0.32))
	forge.ambient(0.8, 1.0)
	for i: int in 9:
		var x := (i - 4) * 0.13
		forge.paint(Forge.Layer.SMOOTH, [Color(0.82, 0.22, 0.30), Color(0.93, 0.72, 0.18), Color(0.30, 0.44, 0.22)][i % 3])
		Hojas.hoja(forge, Vector3(x * 0.6, 0.0, 0.2), Vector3(x, 0.34 + 0.05 * (i % 2), 0.36), 0.14, Vector3(0.0, 0.1, 0.1), i)
