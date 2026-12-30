extends RefCounted
## Contornos de lados rectos con esquinas redondeadas: la planta de banquetas,
## camellones e isletas. Un mismo contorno desplazado hacia dentro da la cara de la
## guarnición, el bisel, la corona y el andador, siempre con el mismo número de puntos.
##
## `corners` va en el orden SO, SE, NE, NO visto en planta (norte = -Z). Cada lado i une
## la esquina i con la i+1 y tiene un ancho: 0 = sin banqueta, negativo = corte de celda.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const HEIGHT := 0.15
## Fondo de la rampa de esquina, medido desde la guarnición.
const RAMP := 1.4
const RAMP_LOW := 0.02
const CURB_STEPS: Array[float] = [0.0, 0.0, 0.04, 0.16]
const CURB_RISE: Array[float] = [0.0, 0.72, 1.0, 1.0]


static func rect_corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(r.position.x, r.end.y), r.end,
		Vector2(r.end.x, r.position.y), r.position])


## Tramos con que se redondea una esquina: las glorietas piden más que las banquetas.
static func steps(radius: float) -> int:
	return 6 if radius < 10.0 else 14


## Contorno desplazado `inset` metros hacia dentro, sin pasar del ancho de cada lado.
static func loop(corners: PackedVector2Array, widths: PackedFloat32Array, radii: PackedFloat32Array,
		inset: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners.size()
	for i: int in n:
		var before := corners[(i + n - 1) % n].direction_to(corners[i])
		var after := corners[i].direction_to(corners[(i + 1) % n])
		var d0 := clampf(widths[(i + n - 1) % n], 0.0, inset)
		var d1 := clampf(widths[i], 0.0, inset)
		var q := corners[i] + Vector2(before.y, -before.x) * d0 + Vector2(after.y, -after.x) * d1
		if radii[i] <= 0.0:
			out.append(q)
			continue
		var grow := maxf(d0, d1)
		var r := maxf(radii[i] - grow, 0.0) if before.cross(after) < 0.0 else radii[i] + grow
		var center := q + (after - before) * r
		var count := steps(radii[i])
		for k: int in count + 1:
			var t := PI * 0.5 * k / count
			out.append(center - after * (r * cos(t)) + before * (r * sin(t)))
	return out


## Por punto del contorno: 0, 1, 2… si ahí empieza un tramo de arco, o -(lado + 1) si
## empieza un lado recto.
static func spans(radii: PackedFloat32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i: int in radii.size():
		if radii[i] > 0.0:
			for k: int in steps(radii[i]):
				out.append(k)
		out.append(-(i + 1))
	return out


## Alturas de la guarnición: baja a ras de piso a media esquina para la rampa.
static func heights(kinds: PackedInt32Array, ramps: bool, top: float = HEIGHT) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for kind: int in kinds:
		out.append(RAMP_LOW if ramps and kind >= 2 and kind <= 4 else top)
	return out


## Franja entre dos contornos. `pick` recibe el tipo de tramo y pinta la fragua.
static func band(forge: Forge, low: PackedVector2Array, high: PackedVector2Array, y0: PackedFloat32Array,
		y1: PackedFloat32Array, kinds: PackedInt32Array, widths: PackedFloat32Array, pick: Callable) -> void:
	var n := low.size()
	for i: int in n:
		if kinds[i] < 0 and widths[-kinds[i] - 1] < 0.0:
			continue
		var j := (i + 1) % n
		if y0[i] == y1[i] and low[i].is_equal_approx(high[i]) and low[j].is_equal_approx(high[j]):
			continue
		pick.call(kinds[i])
		forge.quad(Vector3(low[i].x, y0[i], low[i].y), Vector3(low[j].x, y0[j], low[j].y),
			Vector3(high[j].x, y1[j], high[j].y), Vector3(high[i].x, y1[i], high[i].y))


## Guarnición biselada completa. Devuelve las alturas de su corona.
static func curb(forge: Forge, corners: PackedVector2Array, widths: PackedFloat32Array, radii: PackedFloat32Array,
		ramps: bool, pick: Callable, top: float = HEIGHT) -> PackedFloat32Array:
	var kinds := spans(radii)
	var full := heights(kinds, ramps, top)
	var last := loop(corners, widths, radii, 0.0)
	var last_y := scaled(full, 0.0)
	for step: int in range(1, CURB_STEPS.size()):
		var next := loop(corners, widths, radii, CURB_STEPS[step])
		var next_y := scaled(full, CURB_RISE[step])
		forge.ambient(0.65 if step == 1 else 1.0, 1.0)
		band(forge, last, next, last_y, next_y, kinds, widths, pick)
		last = next
		last_y = next_y
	forge.ambient(1.0, 1.0)
	return full


## Banqueta entre la guarnición y el lote, con rampa en las esquinas que la pidan.
static func walk(forge: Forge, corners: PackedVector2Array, widths: PackedFloat32Array, radii: PackedFloat32Array,
		curb_y: PackedFloat32Array, pick: Callable) -> void:
	var kinds := spans(radii)
	var flat := heights(kinds, false)
	var rim := loop(corners, widths, radii, CURB_STEPS[-1])
	var mid := loop(corners, widths, radii, RAMP)
	band(forge, rim, mid, curb_y, flat, kinds, widths, pick)
	band(forge, mid, loop(corners, widths, radii, 1000.0), flat, flat, kinds, widths, pick)


## Asfalto que queda entre la esquina viva y el arco: sin esto habría un agujero.
static func fill_corners(forge: Forge, corners: PackedVector2Array, radii: PackedFloat32Array) -> void:
	var n := corners.size()
	for i: int in n:
		var before := corners[(i + n - 1) % n].direction_to(corners[i])
		var after := corners[i].direction_to(corners[(i + 1) % n])
		if radii[i] <= 0.0 or before.cross(after) >= 0.0:
			continue
		var plan := PackedVector2Array([corners[i]])
		var center := corners[i] + (after - before) * radii[i]
		var count := steps(radii[i])
		for k: int in count + 1:
			var t := PI * 0.5 * k / count
			plan.append(center - after * (radii[i] * cos(t)) + before * (radii[i] * sin(t)))
		forge.polygon(plan, 0.0)


## Recorta un contorno con un rectángulo. Los lados nuevos quedan marcados como corte.
static func clip(shape: Dictionary, area: Rect2) -> Dictionary:
	var out := shape.duplicate()
	for side: int in 4:
		out.merge(_half(out["corners"], out["widths"], out["radii"], area, side), true)
	return out


static func _half(corners: PackedVector2Array, widths: PackedFloat32Array, radii: PackedFloat32Array,
		area: Rect2, side: int) -> Dictionary:
	var pts := PackedVector2Array()
	var w := PackedFloat32Array()
	var r := PackedFloat32Array()
	for i: int in corners.size():
		var p := corners[i]
		var q := corners[(i + 1) % corners.size()]
		var dp := _inside(p, area, side)
		var dq := _inside(q, area, side)
		if dp > 0.001:
			pts.append(p)
			w.append(widths[i])
			r.append(radii[i])
		if (dp > 0.001) != (dq > 0.001):
			pts.append(p.lerp(q, dp / (dp - dq)))
			w.append(-1.0 if dp > 0.001 else widths[i])
			r.append(0.0)
	return {"corners": pts, "widths": w, "radii": r}


static func _inside(p: Vector2, area: Rect2, side: int) -> float:
	match side:
		0:
			return p.x - area.position.x
		1:
			return area.end.x - p.x
		2:
			return p.y - area.position.y
	return area.end.y - p.y


## Contorno sin puntos repetidos, listo para triangular.
static func distinct(plan: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in plan:
		if out.is_empty() or not out[-1].is_equal_approx(p):
			out.append(p)
	if out.size() > 1 and out[0].is_equal_approx(out[-1]):
		out.remove_at(out.size() - 1)
	return out


static func scaled(values: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var out := values.duplicate()
	for i: int in out.size():
		out[i] *= factor
	return out
