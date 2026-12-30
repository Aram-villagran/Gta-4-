extends RefCounted
## Mallas del relieve: una lejana con las sierras y, dentro de las celdas, las dunas
## y la berma rocosa que cierran el valle. Comparten la función de `terrain_shape.gd`.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")
const Grid := preload("res://scripts/corridor/ground/grid.gd")

const REACH_X := 4500.0
const ROCK_TINT := Color(0.74, 0.79, 0.84)
## Tramos del eje z: { hasta, paso }. Más fino en Franklin, Juárez y Cerro Grande.
const BANDS: Array[Vector2] = [Vector2(-9900, 160), Vector2(-7000, 66), Vector2(-2200, 96), Vector2(3400, 150),
	Vector2(5900, 80), Vector2(6500, 100), Vector2(9500, 160)]
const NORTH_END := -11500.0
## Pasos del eje x hacia afuera: arranca en `x` metros y crece en proporción.
const FIRST_STEP := 26.0
const GROWTH := 1.055
const STEPS: Array[float] = [10.0, 25.0, 62.5]
const SKIRT := 1.2
const FAR_SKIRT := 7.0


static func height(x: float, z: float) -> float:
	return Shape.height(x, z)


## Una sola malla para todo lo que queda fuera del corredor.
static func build_far(forge: Forge) -> void:
	var xs := _columns()
	var zs := _rows()
	var ids := PackedInt32Array()
	ids.resize(xs.size() * zs.size())
	ids.fill(-1)
	for j: int in zs.size() - 1:
		for i: int in xs.size() - 1:
			if _in_corridor((xs[i] + xs[i + 1]) * 0.5, (zs[j] + zs[j + 1]) * 0.5):
				continue
			var corners := PackedInt32Array()
			for k: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0)]:
				var slot := (j + k.y) * xs.size() + i + k.x
				if ids[slot] < 0:
					ids[slot] = _point(forge, Shape.height, xs[i + k.x], zs[j + k.y], 30.0, Forge.Layer.ROCK)
				corners.append(ids[slot])
			Grid.face(forge, corners[0], corners[1], corners[2], corners[3])
	_far_skirt(forge, zs)


static func _in_corridor(x: float, z: float) -> bool:
	return absf(x) < Map.X_LIMIT and z > Map.Z_NORTH and z < Map.Z_SOUTH


static func _columns() -> PackedFloat32Array:
	var side := PackedFloat32Array([Map.X_LIMIT])
	var step := FIRST_STEP
	while side[-1] + step < REACH_X:
		side.append(side[-1] + step)
		step *= GROWTH
	side[-1] = REACH_X
	var out := PackedFloat32Array()
	for i: int in side.size():
		out.append(-side[side.size() - 1 - i])
	for i: int in range(1, 12):
		out.append(-Map.X_LIMIT + i * Map.X_LIMIT / 6.0)
	out.append_array(side)
	return out


static func _rows() -> PackedFloat32Array:
	var out := PackedFloat32Array([NORTH_END])
	for band: Vector2 in BANDS:
		var from := out[-1]
		var count := roundi((band.x - from) / band.y)
		for i: int in range(1, count + 1):
			out.append(lerpf(from, band.x, float(i) / count))
	return out


## Faldón vertical en |x| = 750: tapa la rendija con la berma, que tiene otro muestreo.
static func _far_skirt(forge: Forge, zs: PackedFloat32Array) -> void:
	forge.paint(Forge.Layer.ROCK, ROCK_TINT, Forge.Mode.TERRAIN, 0, 160).ambient(0.7, 1.0)
	for j: int in zs.size() - 1:
		if zs[j] < Map.Z_NORTH or zs[j + 1] > Map.Z_SOUTH:
			continue
		for side: float in [-1.0, 1.0]:
			var x := side * Map.X_LIMIT
			_wall(forge, Vector3(x, Shape.height(x, zs[j]), zs[j]), Vector3(x, Shape.height(x, zs[j + 1]), zs[j + 1]), side < 0.0, FAR_SKIRT)


static func _wall(forge: Forge, a: Vector3, b: Vector3, flip: bool, depth: float) -> void:
	var down := Vector3.DOWN * depth
	if flip:
		forge.quad(b + down, a + down, a, b)
	else:
		forge.quad(a + down, b + down, b, a)


## Dunas y berma de una celda, en una retícula común a todas sus partes.
static func build_cell(forge: Forge, cell: Vector2i, lod: int) -> void:
	var area := Map.cell_rect(cell)
	var step: float = STEPS[clampi(lod, 0, 2)]
	forge.xf = Transform3D.IDENTITY
	for r: Rect2 in Layout.wild(area):
		var xs := _cuts(r.position.x, r.end.x, step)
		var zs := _cuts(r.position.y, r.end.y, step)
		var base := forge.vertex_count()
		for z: float in zs:
			for x: float in xs:
				_point(forge, Shape.near, x, z, step * 0.6, Forge.Layer.SAND)
		Grid.fill(forge, base, xs.size(), zs.size())
		_skirts(forge, area, xs, zs)


## Múltiplos del paso dentro del intervalo, con sus extremos exactos.
static func _cuts(from: float, to: float, step: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([from])
	var next := (floorf(from / step) + 1.0) * step
	while next < to - 0.01:
		if next > from + 0.01:
			out.append(next)
		next += step
	out.append(to)
	return out


## Faldón en los lados que caen justo en la orilla de la celda: la vecina puede tener
## otro nivel de detalle.
static func _skirts(forge: Forge, area: Rect2, xs: PackedFloat32Array, zs: PackedFloat32Array) -> void:
	forge.paint(Forge.Layer.SAND, Layout.SAND_TINT, Forge.Mode.TERRAIN).ambient(0.8, 1.0)
	for z: float in [area.position.y, area.end.y]:
		if z != zs[0] and z != zs[-1]:
			continue
		for i: int in xs.size() - 1:
			_wall(forge, _ground(xs[i], z), _ground(xs[i + 1], z), z == area.position.y, SKIRT)
	for x: float in [area.position.x, area.end.x]:
		if (x != xs[0] and x != xs[-1]) or absf(x) >= Map.X_LIMIT:
			continue
		for j: int in zs.size() - 1:
			_wall(forge, _ground(x, zs[j]), _ground(x, zs[j + 1]), x == area.end.x, SKIRT)


static func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, Shape.near(x, z), z)


## Escribe un vértice compartido con normal suave. La roca asoma según la pendiente.
static func _point(forge: Forge, sample: Callable, x: float, z: float, reach: float, layer: Forge.Layer) -> int:
	var y: float = sample.call(x, z)
	var normal := Shape.slope_normal(sample, x, z, reach)
	var steep := 1.0 - normal.y
	var rock := clampf(steep * 5.5 + smoothstep(60.0, 380.0, y) * 0.45, 0.0, 1.0)
	if layer == Forge.Layer.SAND:
		rock = clampf(steep * 14.0, 0.0, 0.85) * smoothstep(Shape.EDGE - 15.0, Shape.EDGE + 12.0, absf(x))
	forge.paint(Forge.Layer.SAND, Layout.SAND_TINT.lerp(ROCK_TINT, rock), Forge.Mode.TERRAIN, 0, roundi(rock * 255.0))
	# El recuadro cerrado de una cañada se oscurece un poco: da volumen a lo lejos.
	forge._vertex(Vector3(x, y, z), normal, Vector2(x, z), lerpf(1.0, 0.72, clampf(steep * 2.0, 0.0, 1.0)))
	return forge.vertex_count() - 1


## Escalones que detienen un coche contra la berma sin dejar un muro invisible.
static func boxes_cell(cell: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var area := Map.cell_rect(cell)
	for r: Rect2 in Layout.wild(area):
		if maxf(absf(r.position.x), absf(r.end.x)) <= Layout.BERM:
			continue
		var side := signf(r.get_center().x)
		for start: float in [718.0, 734.0]:
			for i: int in 5:
				var z := lerpf(r.position.y, r.end.y, (i + 0.5) / 5.0)
				var x0 := side * start
				var width := Map.X_LIMIT - start
				Layout.push_box(out, Rect2(minf(x0, x0 + side * width), z - r.size.y * 0.1, width, r.size.y * 0.2),
					Shape.height(side * (start + 4.0), z), 3.0)
	return out
