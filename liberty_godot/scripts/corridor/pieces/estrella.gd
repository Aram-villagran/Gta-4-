extends RefCounted
## Estrella en la Montaña, sobre las Franklin: cinco puntas dibujadas con focos en
## postes cortos, 140 m de ancho. Los focos se proyectan desde la ciudad sobre la
## ladera real, así que en el cerro queda estirada y desde abajo se ve regular.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Relieve := preload("res://scripts/corridor/ground/terrain_forge.gd")

const OUTER := 73.6
const INNER := 28.1
const PER_EDGE := 8
const SPILL_CUTS := 3
const BULB := 1.6
const POST := 3.0
## Distancia desde donde la figura sale perfecta: el puente, a mitad del rango útil.
const EYE := Vector3(60.0, -228.0, 3300.0)
const WARM := Color(1.0, 0.90, 0.66)


## Igual en los tres lod: ya nace para verse a kilómetros. `forge.xf` debe traer el
## sitio de `Map.SITES`, porque las alturas se leen de la sierra en ese punto.
static func build(forge: Forge, _lod: int) -> void:
	var site: Vector3 = Map.SITES[&"estrella"][0]
	var ground := _patch(site)
	var bulbs := PackedVector3Array()
	for i in 10:
		var from := _corner(i)
		for k in PER_EDGE:
			bulbs.append(_land(ground, from.lerp(_corner(i + 1), float(k) / PER_EDGE), POST))
	_spill(forge, ground)
	forge.paint(Forge.Layer.SMOOTH, Color(0.30, 0.29, 0.27), Forge.Mode.METAL, 120, 160).ambient(0.7, 1.0)
	for at in bulbs:
		var foot := at + Vector3(0.0, -POST - 2.0, -0.05)
		forge.tri(foot + Vector3(-0.2, 0.0, 0.0), foot + Vector3(0.2, 0.0, 0.0), at + Vector3(0.0, 0.0, -0.05))
	forge.paint(Forge.Layer.SMOOTH, WARM, Forge.Mode.LAMP, 0, 255).ambient(1.0)
	var r := BULB * 0.5
	for at in bulbs:
		forge.quad(at + Vector3(-r, -r, 0.0), at + Vector3(r, -r, 0.0), at + Vector3(r, r, 0.0), at + Vector3(-r, r, 0.0))


static func _corner(index: int) -> Vector2:
	var radius := OUTER if index % 2 == 0 else INNER
	return Vector2(0.0, radius).rotated(-index * TAU / 10.0)


## Suelo encendido entre foco y foco. A 3 km un foco mide menos de un píxel y sin esta
## franja la figura parpadea. De día tiene el color de la tierra y se pierde en ella.
static func _spill(forge: Forge, ground: Dictionary) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.46, 0.34, 0.23), Forge.Mode.LAMP, 0, 34).ambient(1.0)
	for i in 10:
		for k in SPILL_CUTS:
			var a := _corner(i).lerp(_corner(i + 1), float(k) / SPILL_CUTS)
			var b := _corner(i).lerp(_corner(i + 1), float(k + 1) / SPILL_CUTS)
			forge.quad(_land(ground, a * 0.76, 1.0), _land(ground, b * 0.76, 1.0), _land(ground, b * 1.04, 1.0), _land(ground, a * 1.04, 1.0))


## Avanza por la línea de vista hasta quedar a `lift` metros del suelo.
static func _land(ground: Dictionary, mark: Vector2, lift: float) -> Vector3:
	var goal := Vector3(mark.x, mark.y, 0.0)
	var at := goal
	for i in 600:
		at = EYE.lerp(goal, 0.92 + 0.0003 * i)
		if at.y <= _floor_at(ground, at) + lift:
			break
	return at


## Alturas de la malla lejana alrededor del sitio. Se usa su propia retícula, y no la
## función del relieve, porque entre nodos de 66 m una difiere de la otra varios metros.
static func _patch(site: Vector3) -> Dictionary:
	var xs := _near(Relieve._columns(), site.x, 200.0)
	var zs := _near(Relieve._rows(), site.z, 500.0)
	var tops := PackedFloat32Array()
	for z in zs:
		for x in xs:
			tops.append(Relieve.height(x, z) - site.y)
	for i in xs.size():
		xs[i] -= site.x
	for i in zs.size():
		zs[i] -= site.z
	return {"xs": xs, "zs": zs, "tops": tops}


static func _near(cuts: PackedFloat32Array, middle: float, reach: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in cuts.size():
		if absf(cuts[i] - middle) < reach:
			out.append(cuts[i])
	out.sort()
	return out


## Misma diagonal que elige `ground/grid.gd` en cada cuadro, para no enterrar focos.
static func _floor_at(ground: Dictionary, at: Vector3) -> float:
	var xs: PackedFloat32Array = ground["xs"]
	var zs: PackedFloat32Array = ground["zs"]
	var tops: PackedFloat32Array = ground["tops"]
	var i := clampi(xs.bsearch(at.x) - 1, 0, xs.size() - 2)
	var j := clampi(zs.bsearch(at.z) - 1, 0, zs.size() - 2)
	var u := (at.x - xs[i]) / (xs[i + 1] - xs[i])
	var v := (at.z - zs[j]) / (zs[j + 1] - zs[j])
	var row := j * xs.size() + i
	var nw := tops[row]
	var ne := tops[row + 1]
	var sw := tops[row + xs.size()]
	var se := tops[row + xs.size() + 1]
	if absf(sw - ne) <= absf(se - nw):
		if u + v < 1.0:
			return nw + u * (ne - nw) + v * (sw - nw)
		return se + (1.0 - u) * (sw - se) + (1.0 - v) * (ne - se)
	if u > v:
		return nw + u * (ne - nw) + v * (se - ne)
	return nw + v * (sw - nw) + u * (se - sw)
