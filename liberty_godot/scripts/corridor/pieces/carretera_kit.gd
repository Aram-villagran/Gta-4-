extends RefCounted
## Piezas que comparten la caseta, el parador y las señales de carretera.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const YELLOW := Color(0.96, 0.70, 0.06)
const BLACK := Color(0.06, 0.06, 0.07)
const WHITE := Color(0.95, 0.95, 0.93)
const STEEL := Color(0.62, 0.64, 0.66)
const PAVED := Color(0.86, 0.84, 0.80)


static func steel(forge: Forge, color := STEEL) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 170, 110).ambient(0.7, 1.0)


## Rótulo plano con el pie en `at`, girado `yaw` respecto al marco actual de la pieza.
static func text(forge: Forge, line: String, at: Vector3, high: float, stroke: float, yaw := 0.0) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), at)
	Letras.write(forge, line, high, stroke)
	forge.xf = home


## Letras con canto y luz propia, para letreros exentos sobre techumbres.
static func sign_letters(forge: Forge, line: String, at: Vector3, high: float, yaw: float, color: Color) -> void:
	var home := forge.xf
	forge.xf = home * Transform3D(Basis(Vector3.UP, yaw), at)
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.NEON, 0, 26).ambient(1.0, 1.0)
	Letras.solid(forge, line, high, high * 0.17, 0.16)
	forge.xf = home


## Isleta de tránsito a lo largo de Z: guarnición amarilla biselada y narices redondas.
static func island(forge: Forge, center: Vector3, half: Vector2, lod: int) -> void:
	var steps := 6 if lod == 0 else 2
	var outer := capsule(center, half, steps)
	var inner := capsule(center, half - Vector2(0.12, 0.12), steps)
	forge.paint(Forge.Layer.CONCRETE, YELLOW, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.prism(outer, center.y, center.y + 0.1, false)
	for i: int in outer.size():
		var j := (i + 1) % outer.size()
		forge.quad(_lift(outer[i], center.y + 0.1), _lift(outer[j], center.y + 0.1),
			_lift(inner[j], center.y + 0.15), _lift(inner[i], center.y + 0.15))
	forge.paint(Forge.Layer.CONCRETE, PAVED).ambient(1.0, 1.0)
	forge.polygon(inner, center.y + 0.15)


static func _lift(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func capsule(center: Vector3, half: Vector2, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for end: float in [-1.0, 1.0]:
		for i: int in steps + 1:
			var angle := PI * i / steps
			out.append(Vector2(center.x - end * cos(angle) * half.x,
				center.z + end * (half.y - half.x) + end * sin(angle) * half.x))
	return out


static func bollard(forge: Forge, at: Vector3, color := YELLOW) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.lathe(at, PackedVector2Array([Vector2(0.1, 0.0), Vector2(0.1, 0.92), Vector2(0.0, 1.0)]), 8)


## Tubo redondo entre dos puntos. `beam` da sección cuadrada, que delata la pieza de cerca.
static func tube(forge: Forge, a: Vector3, b: Vector3, radius: float, sides := 8) -> void:
	var home := forge.xf
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	forge.xf = home * Transform3D(Basis(side, axis, side.cross(axis)), a)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(radius, 0.0), Vector2(radius, a.distance_to(b))]), sides)
	forge.xf = home


## Franja de pintura sobre el pavimento, a 12 mm para no pelear con él.
static func stripe(forge: Forge, center: Vector2, size: Vector2, color: Color, y := 0.0) -> void:
	forge.paint(Forge.Layer.CONCRETE, color, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.box(Vector3(center.x, y + 0.006, center.y), Vector3(size.x, 0.012, size.y), "bnswe")


## Luminaria de poste con dos brazos.
static func lamp_post(forge: Forge, at: Vector3, high: float) -> void:
	steel(forge)
	forge.lathe(at, PackedVector2Array([Vector2(0.28, 0.0), Vector2(0.28, 0.3), Vector2(0.11, 0.35), Vector2(0.07, high)]), 8)
	for side: float in [-1.0, 1.0]:
		steel(forge)
		tube(forge, at + Vector3(0.0, high - 0.1, 0.0), at + Vector3(side * 1.6, high + 0.25, 0.0), 0.04, 6)
		forge.box(at + Vector3(side * 1.9, high + 0.28, 0.0), Vector3(0.8, 0.12, 0.32), "b")
		forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.90, 0.72), Forge.Mode.LAMP, 0, 90)
		forge.box(at + Vector3(side * 1.9, high + 0.21, 0.0), Vector3(0.7, 0.02, 0.26), "tnswe")


## Bandas alternadas de un poste o de una pluma, de abajo hacia arriba.
static func banded(forge: Forge, at: Vector3, radius: float, band: float, count: int, sides := 10) -> void:
	for i: int in count:
		forge.paint(Forge.Layer.SMOOTH, YELLOW if i % 2 == 0 else BLACK, Forge.Mode.PAINT).ambient(0.7, 1.0)
		forge.lathe(at + Vector3(0.0, i * band, 0.0), PackedVector2Array([Vector2(radius, 0.0), Vector2(radius, band)]), sides)
	forge.paint(Forge.Layer.SMOOTH, BLACK).ambient(1.0, 1.0)
	forge.lathe(at + Vector3(0.0, count * band, 0.0), PackedVector2Array([Vector2(radius, 0.0), Vector2(0.0, 0.05)]), sides)


## Rectángulo de esquinas redondas, en el orden que piden `prism` y `polygon`.
static func round_rect(center: Vector2, half: Vector2, radius: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for corner: int in 4:
		var sign_x := -1.0 if corner < 2 else 1.0
		var sign_z := -1.0 if corner == 0 or corner == 3 else 1.0
		var hub := center + Vector2(sign_x * (half.x - radius), sign_z * (half.y - radius))
		for i: int in steps + 1:
			var angle := PI * 1.5 - PI * 0.5 * (corner + float(i) / steps)
			out.append(hub + Vector2(cos(angle), sin(angle)) * radius)
	return out


## Banda plana girada libremente en planta: cajones de estacionamiento y flechas.
static func bay_line(forge: Forge, a: Vector2, b: Vector2, wide: float, color := WHITE) -> void:
	var side := (b - a).normalized().orthogonal() * wide * 0.5
	forge.paint(Forge.Layer.CONCRETE, color, Forge.Mode.PAINT).ambient(1.0, 1.0)
	forge.polygon(PackedVector2Array([a - side, a + side, b + side, b - side]), 0.012)
