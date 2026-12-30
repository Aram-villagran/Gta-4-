extends RefCounted
## Letras de trazo para los rótulos del corredor: A–Z, Ñ, vocales con acento, 0–9,
## guion, diagonal, punto y dos puntos. El texto se apoya en y = 0, centrado en
## x = 0, sobre el plano XY y mirando a +Z. `grosor` es el ancho del trazo.
## Sepáralo unos 3 cm del panel que lo carga para que no peleen por la profundidad.
##   Letras.write(forge, "ADUANA MÉXICO", 0.9, 0.14)   planas, <= 24 vértices por letra
##   Letras.solid(forge, "MÉXICO", 3.0, 0.5, 0.4)      con canto, para letreros exentos

const Forge := preload("res://scripts/corridor/mesh_forge.gd")

## Trazos sobre una retícula de 4 × 6: pares "xy" unidos en línea, "/" levanta la pluma.
const GLYPHS := {
	"A": "00 26/40 26/12 32", "B": "33 44 45 36 06 00 30 41 42 33 03",
	"C": "45 36 16 05 01 10 30 41", "D": "00 06 36 45 41 30 00",
	"E": "46 06 00 40/03 33", "F": "46 06 00/03 33", "G": "45 36 16 05 01 10 30 41 43 23",
	"H": "00 06/40 46/03 43", "I": "00 06", "J": "46 41 30 10 01",
	"K": "00 06/46 02/13 40", "L": "06 00 40", "M": "00 06/60 66/06 31/66 31",
	"N": "00 06/40 46/06 40", "O": "16 05 01 10 30 41 45 36 16", "P": "00 06 36 45 44 33 03",
	"Q": "16 05 01 10 30 41 45 36 16/22 40", "R": "00 06 36 45 44 33 03/23 40",
	"S": "45 36 16 05 04 13 33 42 41 30 10 01", "T": "06 46/20 26",
	"U": "06 01 10 30 41 46", "V": "06 20/46 20", "W": "06 20/35 20/35 40/66 40",
	"X": "00 46/06 40", "Y": "06 23/46 23/20 23", "Z": "06 46/00 40/00 46",
	"Á": "00 26/40 26/12 32/27 38", "É": "46 06 00 40/03 33/27 38", "Í": "00 06/07 18",
	"Ó": "16 05 01 10 30 41 45 36 16/27 38", "Ú": "06 01 10 30 41 46/27 38",
	"Ü": "06 01 10 30 41 46/17 17/37 37", "Ñ": "00 06/40 46/06 40/18 38",
	"0": "16 05 01 10 30 41 45 36 16", "1": "05 16 10", "2": "05 16 36 45 44 00/00 40",
	"3": "06 36 45 44 33 42 41 30 00/13 33", "4": "30 36/36 02/02 42",
	"5": "46 06 03 33 42 41 30 10 01", "6": "45 36 16 05 01 10 30 41 42 33 03",
	"7": "06 46/46 10", "8": "43 45 36 16 05 01 10 30 41 43 03",
	"9": "01 10 30 41 45 36 16 05 04 13 43", "-": "03 33", "/": "00 46",
	".": "00 00", ":": "01 01/04 04",
}
## Proporciones respecto al alto: ancho de letra, separación y espacio en blanco.
const WIDE := 0.62
const GAP := 0.17
const BLANK := 0.36


static func write(forge: Forge, texto: String, alto: float, grosor: float) -> void:
	_line(forge, texto, alto, grosor, 0.0)


## Igual que `write`, con canto de `fondo` metros hacia atrás del frente.
static func solid(forge: Forge, texto: String, alto: float, grosor: float, fondo: float) -> void:
	_line(forge, texto, alto, grosor, fondo)


## Ancho total del renglón, para calcular el panel que lo recibe.
static func width(texto: String, alto: float, grosor: float) -> float:
	var total := -GAP * alto
	for letter in texto.to_upper():
		total += _advance(letter, alto, grosor)
	return maxf(total, 0.0)


static func _advance(letter: String, alto: float, grosor: float) -> float:
	if not GLYPHS.has(letter):
		return BLANK * alto
	var widest := 0
	var code: String = GLYPHS[letter]
	for i in range(0, code.length(), 3):
		widest = maxi(widest, int(code[i]))
	return widest * (alto * WIDE - grosor) / 4.0 + grosor + GAP * alto


static func _line(forge: Forge, texto: String, alto: float, grosor: float, fondo: float) -> void:
	var pen := Vector2(-width(texto, alto, grosor) * 0.5 + grosor * 0.5, grosor * 0.5)
	var unit := Vector2((alto * WIDE - grosor) / 4.0, (alto - grosor) / 6.0)
	for letter in texto.to_upper():
		if GLYPHS.has(letter):
			for stroke: String in (GLYPHS[letter] as String).split("/"):
				var line := PackedVector2Array()
				for pair in stroke.split(" "):
					line.append(pen + Vector2(int(pair[0]), int(pair[1])) * unit)
				_stroke(forge, _edges(line, grosor * 0.5), fondo)
		pen.x += _advance(letter, alto, grosor)


## Orillas izquierda y derecha del trazo, alternadas: dos puntos por vértice de la línea.
static func _edges(line: PackedVector2Array, half: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := line.size() - 1
	var closed := last > 1 and line[0].is_equal_approx(line[last])
	for i in line.size():
		var from := line[last - 1] if closed and i == 0 else line[maxi(i - 1, 0)]
		var to := line[1] if closed and i == last else line[mini(i + 1, last)]
		var before := (line[i] - from).normalized()
		var after := (to - line[i]).normalized()
		if before == Vector2.ZERO or after == Vector2.ZERO:
			_cap(out, line[i], before, after, half)
			continue
		var left := (before + after).normalized().orthogonal() * -1.0
		left *= half / maxf(left.dot(before.orthogonal() * -1.0), 0.5)
		out.append(line[i] + left)
		out.append(line[i] - left)
	return out


## Remate: a escuadra en trazos rectos y con corte horizontal en las diagonales.
static func _cap(out: PackedVector2Array, tip: Vector2, before: Vector2, after: Vector2, half: float) -> void:
	var way := before if after == Vector2.ZERO else after
	if way == Vector2.ZERO:
		way = Vector2.RIGHT
	var outward := way if after == Vector2.ZERO and out.size() > 0 else -way
	var left := way.orthogonal() * -half
	var reach := half
	if absf(way.x) > 0.05 and absf(way.y) > 0.05:
		reach = half / absf(way.y)
		left = Vector2(-signf(way.y) * reach, 0.0)
	out.append(tip + outward * reach + left)
	out.append(tip + outward * reach - left)


static func _stroke(forge: Forge, edges: PackedVector2Array, fondo: float) -> void:
	var base := forge.vertex_count()
	var normal := forge.xf.basis.z.normalized()
	for p in edges:
		forge._vertex(forge.xf * Vector3(p.x, p.y, 0.0), normal, Vector2(p.x, -p.y), forge.ao_high)
	for i in range(base, base + edges.size() - 2, 2):
		# Orden horario visto desde +Z, como en MeshForge._quad_indices.
		forge._indices.append_array([i + 1, i + 2, i + 3, i + 1, i, i + 2])
	if fondo > 0.0:
		_rim(forge, edges, Vector3(0.0, 0.0, -fondo))


static func _rim(forge: Forge, edges: PackedVector2Array, back: Vector3) -> void:
	var front := PackedVector3Array()
	for p in edges:
		front.append(Vector3(p.x, p.y, 0.0))
	for i in range(0, front.size() - 2, 2):
		forge.quad(front[i + 1], front[i + 1] + back, front[i + 3] + back, front[i + 3])
		forge.quad(front[i] + back, front[i], front[i + 2], front[i + 2] + back)
	var n := front.size()
	if front[0].is_equal_approx(front[n - 2]):
		return
	forge.quad(front[0] + back, front[1] + back, front[1], front[0])
	forge.quad(front[n - 2], front[n - 1], front[n - 1] + back, front[n - 2] + back)
