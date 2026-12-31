extends RefCounted
## Fuste Art Déco del hotel: pilastras corridas de abajo arriba y, entre ellas,
## calles hundidas con ventana, antepecho labrado y repisón por nivel.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")

const BRICK := Color(0.66, 0.62, 0.56)
const STONE := Color(0.88, 0.82, 0.72)
const PIER := 0.95
const SPANDREL_Z := -0.34
const GLASS_Z := -0.5


## Paño centrado en x = 0 del marco de la cara. `rich` añade el peinazo de cada ventana.
static func shaft(v: Vanos, width: float, y0: float, y1: float, floors: int, bays: int, rich: bool) -> void:
	var pitch := (width - PIER) / bays
	for i in bays + 1:
		_pier(v, -width * 0.5 + PIER * 0.5 + pitch * i, y0, y1, i, bays)
	var height := (y1 - y0) / floors
	for i in bays:
		var left := -width * 0.5 + PIER + pitch * i
		var right := left + pitch - PIER
		var from := y0
		if not rich:
			v.masonry(0.8, 0.9, 0.14)
			v.wall(left, y0, right, y1, SPANDREL_Z)
		for f in floors:
			var sill := y0 + f * height + 0.85
			var head := y0 + (f + 1) * height - 0.45
			if not rich:
				v.pane(left, sill, right, head, SPANDREL_Z + 0.03)
			else:
				_spandrel(v, left, right, from, sill, f)
				# El vidrio sube tras el antepecho: desde la calle no queda rendija de cielo.
				v.pane(left, sill, right, head + 0.8, GLASS_Z)
				v.forge.paint(Forge.Layer.SMOOTH, Color(0.20, 0.17, 0.14)).ambient(0.7)
				v.wall(left, (sill + head) * 0.5 - 0.05, right, (sill + head) * 0.5 + 0.05, GLASS_Z + 0.05)
			from = head
		if rich:
			_spandrel(v, left, right, from, y1, 0)


## Las pilastras alternas sobresalen, y sus costados dan el fondo de la calle.
static func _pier(v: Vanos, x: float, y0: float, y1: float, index: int, last: int) -> void:
	var half := PIER * 0.5
	var z := 0.0 if index % 2 == 0 or index == last else -0.14
	v.masonry(0.85, 1.0, 0.0 if z == 0.0 else 0.06)
	v.wall(x - half, y0, x + half, y1, z)
	v.masonry(0.62, 0.72)
	for side: float in ([-1.0, 1.0] if index > 0 and index < last else [1.0] if index == 0 else [-1.0]):
		var a := Vector3(x + side * half, y0, z if side < 0.0 else GLASS_Z)
		var b := Vector3(x + side * half, y0, GLASS_Z if side < 0.0 else z)
		var up := Vector3(0.0, y1 - y0, 0.0)
		v.forge.quad(b, a, a + up, b + up)


static func _spandrel(v: Vanos, left: float, right: float, from: float, sill: float, floor_index: int) -> void:
	# Antepecho más oscuro cada tercer nivel: el dibujo de ladrillo se lee de lejos.
	v.masonry(0.8, 0.9, 0.24 if floor_index % 3 == 1 else 0.12)
	v.wall(left, from, right, sill, SPANDREL_Z)
	v.forge.paint(Forge.Layer.ASHLAR, STONE).ambient(0.95, 0.7)
	v.forge.quad(Vector3(left, sill, SPANDREL_Z), Vector3(right, sill, SPANDREL_Z), Vector3(right, sill, GLASS_Z), Vector3(left, sill, GLASS_Z))


## Pretil del cuerpo, albardilla de piedra, azotea y pináculos en las esquinas.
static func parapet(forge: Forge, width: float, depth: float, y: float) -> void:
	forge.paint(Forge.Layer.CONCRETE, Color(0.62, 0.58, 0.54)).ambient(0.75)
	forge.box(Vector3(0.0, y + 0.25, 0.0), Vector3(width - 0.5, 0.1, depth - 0.5), "bnswe")
	for side: float in [-1.0, 1.0]:
		var long := Vector3(0.0, y + 0.65, side * (depth * 0.5 - 0.25))
		var wide := Vector3(side * (width * 0.5 - 0.25), y + 0.65, 0.0)
		forge.paint(Forge.Layer.BRICK_TAN, BRICK.darkened(0.08)).ambient(0.9, 1.0)
		forge.box(long, Vector3(width, 1.3, 0.5), "bt")
		forge.box(wide, Vector3(0.5, 1.3, depth), "bt")
		forge.paint(Forge.Layer.ASHLAR, STONE).ambient(0.9, 1.0)
		forge.box(long + Vector3(0.0, 0.72, 0.0), Vector3(width + 0.24, 0.24, 0.74))
		forge.box(wide + Vector3(0.0, 0.721, 0.0), Vector3(0.74, 0.24, depth + 0.24))
		for x: float in [-1.0, 1.0]:
			pinnacle(forge, Vector3(x * (width * 0.5 - 0.42), y - 0.9, side * (depth * 0.5 - 0.42)), 4.0)


## Contrafuerte de piedra que nace en el muro y termina en punta sobre el pretil.
static func pinnacle(forge: Forge, foot: Vector3, height: float) -> void:
	forge.paint(Forge.Layer.ASHLAR, STONE).ambient(0.9, 1.0)
	forge.box(foot + Vector3(0.0, height * 0.36, 0.0), Vector3(1.0, height * 0.72, 1.0), "bt")
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI * 0.5)
		var low := foot + Vector3(0.0, height * 0.72, 0.0)
		forge.tri(low + turn * Vector3(-0.5, 0.0, 0.5), low + turn * Vector3(0.5, 0.0, 0.5), foot + Vector3(0.0, height, 0.0))
