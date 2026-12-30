extends RefCounted
## Herramientas de cantería para los monumentos de Chihuahua: vanos de arco con
## hondura real, molduras corridas, columnas de tres órdenes, nichos y remates.
## Todo se dibuja en el marco actual de la fragua, con el muro en z = 0 y mirando a +Z.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const L := Forge.Layer
const M := Forge.Mode

const WALL := Color(1.0, 0.87, 0.82)
const CARVED := Color(1.0, 0.88, 0.82)
const IRON := Color(0.10, 0.10, 0.11)


static func wall(forge: Forge) -> void:
	forge.paint(L.ASHLAR, WALL)


static func carved(forge: Forge) -> void:
	forge.paint(L.SMOOTH, CARVED)


static func iron(forge: Forge) -> void:
	forge.paint(L.SMOOTH, IRON, M.METAL, 90, 150)


## Malla continua de filas (abajo a arriba) por columnas (izquierda a derecha vista desde
## fuera) con normales suaves: la cuarta parte de vértices que con cuadriláteros sueltos.
static func grid(forge: Forge, rows: Array[PackedVector3Array], flat := false) -> void:
	var base := forge.vertex_count()
	var columns := rows[0].size()
	var last := rows.size() - 1
	for r in rows.size():
		var run := 0.0
		for c in columns:
			var here := rows[r][c]
			var along := rows[r][mini(c + 1, columns - 1)] - rows[r][maxi(c - 1, 0)]
			var up := rows[mini(r + 1, last)][c] - rows[maxi(r - 1, 0)][c]
			if c > 0:
				run += here.distance_to(rows[r][c - 1])
			var rise := here.distance_to(rows[0][c])
			var normal := (forge.xf.basis * along.cross(up)).normalized()
			var uv := forge._planar(forge.xf * here, normal) if flat else Vector2(run, -rise)
			forge._vertex(forge.xf * here, normal, uv, lerpf(forge.ao_low, forge.ao_high, float(r) / last))
	for r in last:
		for c in columns - 1:
			var a := base + r * columns + c
			var d := a + columns
			forge._indices.append_array([a, d + 1, a + 1, a, d, d + 1])


## Torneado de normales continuas: la mitad de vértices que `lathe`, para fustes lejanos.
static func turned(forge: Forge, foot: Vector3, profile: PackedVector2Array, sides: int) -> void:
	var rows: Array[PackedVector3Array] = []
	for p in profile:
		var row := PackedVector3Array()
		for i in sides + 1:
			var angle := TAU * i / sides
			row.append(foot + Vector3(cos(angle) * p.x, p.y, -sin(angle) * p.x))
		rows.append(row)
	grid(forge, rows)


## Contorno de un vano de medio punto, de la jamba izquierda a la derecha.
static func arch_path(radius: float, foot: float, spring: float, z: float, segments: int) -> PackedVector3Array:
	var out := PackedVector3Array([Vector3(-radius, foot, z)])
	for i in segments + 1:
		var angle := PI - PI * i / segments
		out.append(Vector3(cos(angle) * radius, spring + sin(angle) * radius, z))
	out.append(Vector3(radius, foot, z))
	return out


## Corre un perfil (radio, z) por el vano. De dentro hacia fuera: hondura, derrame y arquivolta.
static func arch_sweep(forge: Forge, foot: float, spring: float, profile: PackedVector2Array, segments := 8) -> void:
	for k in profile.size() - 1:
		var p := profile[k]
		var q := profile[k + 1]
		grid(forge, [arch_path(p.x, foot, spring, p.y, segments), arch_path(q.x, foot, spring, q.y, segments)] as Array[PackedVector3Array])


## Paño de muro de x0 a x1 y de foot a top con un vano de medio punto centrado en x = 0.
## Con x0 > x1 el paño mira hacia -Z: sirve de trasdós. `z` es su plano.
static func arch_wall(forge: Forge, x0: float, x1: float, foot: float, top: float, radius: float, spring: float, segments := 6, z := 0.0) -> void:
	var low := arch_path(radius, foot, spring, z, segments)
	if x0 > x1:
		low.reverse()
	low.insert(0, Vector3(x0, foot, z))
	low.append(Vector3(x1, foot, z))
	var high := PackedVector3Array()
	for p in low:
		high.append(Vector3(p.x, top, z))
	grid(forge, [low, high] as Array[PackedVector3Array], true)


## Igual, con vano rectangular `hole` (x, y, ancho, alto).
static func rect_wall(forge: Forge, area: Rect2, hole: Rect2) -> void:
	var left := Rect2(area.position, Vector2(hole.position.x - area.position.x, area.size.y))
	var right := Rect2(Vector2(hole.end.x, area.position.y), Vector2(area.end.x - hole.end.x, area.size.y))
	var below := Rect2(hole.position.x, area.position.y, hole.size.x, hole.position.y - area.position.y)
	var above := Rect2(hole.position.x, hole.end.y, hole.size.x, area.end.y - hole.end.y)
	for piece: Rect2 in [left, right, below, above]:
		if piece.size.x > 0.01 and piece.size.y > 0.01:
			panel(forge, piece, 0.0)


static func panel(forge: Forge, area: Rect2, z: float) -> void:
	var a := area.position
	var b := area.end
	forge.quad(Vector3(a.x, a.y, z), Vector3(b.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, b.y, z))


## Marco poligonal alrededor de `center` (ventana octagonal, reloj): perfil (radio, z) de dentro a fuera.
static func ring_sweep(forge: Forge, center: Vector2, sides: int, profile: PackedVector2Array) -> void:
	for i in sides:
		var a := PI + TAU * (0.5 - i) / sides
		var b := a - TAU / sides
		var da := Vector3(cos(a), sin(a), 0)
		var db := Vector3(cos(b), sin(b), 0)
		var mid := Vector3(center.x, center.y, 0)
		for k in profile.size() - 1:
			var p := profile[k]
			var q := profile[k + 1]
			forge.quad(mid + da * p.x + Vector3(0, 0, p.y), mid + db * p.x + Vector3(0, 0, p.y),
				mid + db * q.x + Vector3(0, 0, q.y), mid + da * q.x + Vector3(0, 0, q.y))


## Disco poligonal vertical (vidrio de la ventana coral, carátula).
static func disc(forge: Forge, center: Vector2, z: float, radius: float, sides: int) -> void:
	for i in sides:
		var a := TAU * (i + 0.5) / sides
		var b := TAU * (i + 1.5) / sides
		forge.tri(Vector3(center.x, center.y, z), Vector3(center.x + cos(a) * radius, center.y + sin(a) * radius, z),
			Vector3(center.x + cos(b) * radius, center.y + sin(b) * radius, z))


## Moldura corrida alrededor de un rectángulo en planta: perfil (vuelo, altura) de abajo a
## arriba, con inglete en las esquinas. `skip` omite lados ("n", "s", "e", "w").
static func moulding(forge: Forge, center: Vector2, half: Vector2, profile: PackedVector2Array, skip := "") -> void:
	for k in profile.size() - 1:
		var p := _corners(center, half + Vector2.ONE * profile[k].x, profile[k].y)
		var q := _corners(center, half + Vector2.ONE * profile[k + 1].x, profile[k + 1].y)
		for i in 4:
			if not skip.contains("senw"[i]):
				var j := (i + 1) % 4
				forge.quad(p[i], p[j], q[j], q[i])


static func _corners(center: Vector2, half: Vector2, y: float) -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(center.x - half.x, y, center.y + half.y), Vector3(center.x + half.x, y, center.y + half.y),
		Vector3(center.x + half.x, y, center.y - half.y), Vector3(center.x - half.x, y, center.y - half.y)])


## Entablamento clásico de altura `h`: sofito, arquitrabe, friso remetido y cornisa volada.
static func entablature(y: float, h: float, carry: float, out: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(0.0, y), Vector2(carry, y), Vector2(carry, y + h * 0.28), Vector2(carry - 0.07, y + h * 0.31),
		Vector2(carry - 0.07, y + h * 0.64), Vector2(out, y + h * 0.82), Vector2(out, y + h), Vector2(0.0, y + h + 0.06)])


## Entablamento de altura: a más de 17 m del suelo el resalte del friso ya no se distingue.
static func high_entablature(y: float, h: float, carry: float, out: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0.0, y), Vector2(carry, y), Vector2(carry, y + h * 0.64), Vector2(out, y + h * 0.82), Vector2(out, y + h), Vector2(0.0, y + h + 0.06)])


## Pirámide baja de cuatro caras: grano de la talla (punta de diamante, flor, roleo).
static func boss(forge: Forge, center: Vector3, half: Vector2, height: float, diamond := false) -> void:
	var p: Array[Vector3] = []
	for i in 4:
		var angle := PI * (1.25 + 0.5 * i) + (PI * 0.25 if diamond else 0.0)
		var reach := 1.0 if diamond else sqrt(2.0)
		p.append(center + Vector3(cos(angle) * half.x * reach, sin(angle) * half.y * reach, 0))
	for i in 4:
		forge.tri(p[i], p[(i + 1) % 4], center + Vector3(0, 0, height))


## Tronco de pirámide de base rectangular, con tapa opcional.
static func frustum(forge: Forge, center: Vector3, low: Vector2, high: Vector2, height: float, cap := false) -> void:
	var flat := Vector2(center.x, center.z)
	var p := _corners(flat, low, center.y)
	var q := _corners(flat, high, center.y + height)
	for i in 4:
		var j := (i + 1) % 4
		forge.quad(p[i], p[j], q[j], q[i])
	if cap:
		forge.quad(q[0], q[1], q[2], q[3])


## Corre un perfil (radio, y) por un arco en planta, de fuera hacia dentro para tapas y de
## abajo hacia arriba para paños exteriores. Arriates, brocales, cintas y banquetas curvas.
static func arc_sweep(forge: Forge, profile: PackedVector2Array, sides: int, from := 0.0, span := TAU) -> void:
	for k in profile.size() - 1:
		var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
		for i in sides + 1:
			var angle := from + span * i / sides
			for r in 2:
				var p := profile[k + r]
				rows[r].append(Vector3(cos(angle) * p.x, p.y, -sin(angle) * p.x))
		grid(forge, rows, is_equal_approx(profile[k].y, profile[k + 1].y))


## Arriate en arco entre dos radios: brocal labrado con tapas, tierra adentro.
static func arc_bed(forge: Forge, inner: float, outer: float, ground: float, from: float, span: float, sides: int) -> void:
	var top := ground + 0.42
	carved(forge)
	forge.ambient(0.6, 1.0)
	arc_sweep(forge, PackedVector2Array([Vector2(outer, ground), Vector2(outer, top), Vector2(outer - 0.35, top), Vector2(outer - 0.35, top - 0.1)]), sides, from, span)
	arc_sweep(forge, PackedVector2Array([Vector2(inner + 0.35, top - 0.1), Vector2(inner + 0.35, top), Vector2(inner, top), Vector2(inner, ground)]), sides, from, span)
	for end in 2:
		var dir := Vector3(cos(from + span * end), 0, -sin(from + span * end))
		var near := dir * (inner if end == 0 else outer)
		var far := dir * (outer if end == 0 else inner)
		var low := Vector3(0, ground, 0)
		var high := Vector3(0, top, 0)
		forge.quad(near + low, far + low, far + high, near + high)
	forge.paint(L.DIRT, Color(0.74, 0.70, 0.46))
	forge.ambient(0.85, 0.85)
	arc_sweep(forge, PackedVector2Array([Vector2(outer - 0.35, top - 0.08), Vector2(inner + 0.35, top - 0.08)]), sides, from, span)


## Maguey: roseta de pencas de tres caras que se abren y curvan hacia afuera.
static func agave(forge: Forge, foot: Vector3, height: float, turn: float) -> void:
	forge.paint(L.SMOOTH, Color(0.44, 0.54, 0.44))
	forge.ambient(0.45, 1.0)
	for i in 9:
		var angle := turn + TAU * i / 9.0
		var out := Vector3(cos(angle), 0, -sin(angle))
		var side := Vector3(-out.z, 0, out.x) * height * 0.13
		var tip := foot + out * height * (0.75 if i % 2 == 0 else 0.4) + Vector3(0, height * (0.7 if i % 2 == 0 else 1.0), 0)
		var root := foot + out * height * 0.06
		var spine := root + out * height * 0.14 + Vector3(0, -0.02, 0)
		forge.tri(root - side, root + side, tip)
		forge.tri(root + side, spine, tip)
		forge.tri(spine, root - side, tip)


## Planta octagonal con una cara mirando a +Z, en el sentido que pide `prism`.
static func octagon(apothem: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 8:
		var angle := PI * (0.125 + 0.25 * i)
		out.append(Vector2(cos(angle), -sin(angle)) * apothem / cos(PI * 0.125))
	return out


## Corre un perfil (apotema, y) por las ocho caras: basamentos, brocales y techos ochavados.
static func octo_sweep(forge: Forge, profile: PackedVector2Array) -> void:
	var frame := forge.xf
	var spread := tan(PI * 0.125)
	for i in 8:
		forge.xf = frame * Transform3D(Basis(Vector3.UP, PI * 0.25 * i), Vector3.ZERO)
		for k in profile.size() - 1:
			var p := profile[k]
			var q := profile[k + 1]
			forge.quad(Vector3(-p.x * spread, p.y, p.x), Vector3(p.x * spread, p.y, p.x), Vector3(q.x * spread, q.y, q.x), Vector3(-q.x * spread, q.y, q.x))
	forge.xf = frame
