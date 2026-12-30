extends RefCounted
## Catedral Metropolitana de Chihuahua, de frente a la Plaza de Armas: cantera rosada,
## torres gemelas de 52 m, portada barroca, crucero con cúpula octagonal y atrio con reja.
## Origen en el centro de la planta (32 x 62 m) y la fachada hacia +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Towers := preload("res://scripts/corridor/pieces/catedral_torres.gd")
const Portada := preload("res://scripts/corridor/pieces/catedral_portada.gd")
const Nave := preload("res://scripts/corridor/pieces/catedral_nave.gd")
const Atrium := preload("res://scripts/corridor/pieces/catedral_atrio.gd")
const Distant := preload("res://scripts/corridor/pieces/catedral_lejos.gd")

const FRONT := 29.4


static func build(forge: Forge, lod: int) -> void:
	if lod == 1:
		Distant.mid(forge)
		return
	if lod >= 2:
		Distant.far(forge)
		return
	for side: float in [-1.0, 1.0]:
		Towers.build(forge, Vector3(side * 11.2, 0, 25.2), side)
	forge.at(Vector3(0, 0, FRONT))
	Portada.build(forge)
	Nave.build(forge)
	Atrium.build(forge)


## Cajas de colisión: centro, tamaño y giro. Los escalones suben de 0.15 en 0.15.
static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	_solid(out, Vector3(2, 0.0, -15), Vector3(79, 0.34, 133))
	_solid(out, Vector3(0, 0.3, 6), Vector3(38, 0.6, 78))
	for k in 2:
		var top := 0.45 - k * 0.15
		var run := 0.4 * (k + 0.5)
		_solid(out, Vector3(0, top * 0.5, 45.0 + run), Vector3(13.4, top, 0.4))
		for side: float in [-1.0, 1.0]:
			_solid(out, Vector3(side * (19.0 + run), top * 0.5, -8), Vector3(0.4, top, 8))
	for side: float in [-1.0, 1.0]:
		_solid(out, Vector3(side * 11.2, 21.6, 25.2), Vector3(10.2, 42.0, 10.2))
		_solid(out, Vector3(side * 12.85, 1.35, 44.7), Vector3(12.2, 1.5, 0.5))
		_solid(out, Vector3(side * 18.7, 1.35, 39.85), Vector3(0.5, 1.5, 9.7))
	_solid(out, Vector3(0, 12.6, 28.0), Vector3(12.8, 24.0, 2.8))
	_solid(out, Vector3(0, 6.0, 9.2), Vector3(29.6, 11.0, 22.4))
	_solid(out, Vector3(0, 9.6, -1.0), Vector3(12.8, 18.0, 58.0))
	_solid(out, Vector3(0, 8.6, -8), Vector3(32.4, 16.0, 12.0))
	_solid(out, Vector3(0, 22.0, -8), Vector3(12.0, 16.0, 12.0))
	_solid(out, Vector3(0, 4.8, -21), Vector3(24.8, 8.4, 14.0))
	for bed: Vector4 in Atrium.BEDS:
		_solid(out, Vector3(bed.x, 0.3, bed.y), Vector3(bed.z * 2.0, 0.5, bed.w * 2.0))
	return out


static func _solid(out: PackedFloat32Array, center: Vector3, size: Vector3) -> void:
	out.append_array(PackedFloat32Array([center.x, center.y, center.z, size.x, size.y, size.z, 0.0]))
