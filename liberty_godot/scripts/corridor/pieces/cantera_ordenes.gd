extends RefCounted
## Órdenes y figuras de la cantería: columna estriada, salomónica y estípite, nicho con
## santo, pináculo, campana y cruz. Origen al pie de cada elemento, en el marco actual.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")


## Columna lisa barata para campanarios: basa, fuste con éntasis y capitel.
static func column(forge: Forge, foot: Vector3, radius: float, height: float, sides := 6) -> void:
	var profile := PackedVector2Array([Vector2(radius * 1.4, 0), Vector2(radius, radius * 1.1), Vector2(radius * 0.86, height - radius * 1.9), Vector2(radius * 1.45, height)])
	Kit.turned(forge, foot, profile, sides)


## Columna del primer cuerpo: basa ática, imoscapo tallado, anillo y capitel corintio.
static func rich_column(forge: Forge, foot: Vector3, r: float, h: float) -> void:
	Kit.turned(forge, foot, PackedVector2Array([Vector2(r * 1.4, 0), Vector2(r * 1.4, r * 0.5), Vector2(r * 1.02, r * 0.8),
		Vector2(r * 1.02, h * 0.31), Vector2(r * 1.27, h * 0.33), Vector2(r * 0.96, h * 0.36), Vector2(r * 0.84, h - r * 2.5),
		Vector2(r * 1.08, h - r * 2.2), Vector2(r * 0.95, h - r * 1.9), Vector2(r * 1.55, h - r * 0.4), Vector2(r * 1.55, h)]), 8)
	for i in 5:
		var angle := PI * (0.1 + 0.2 * i)
		var ridge := foot + Vector3(cos(angle), 0, sin(angle)) * r * 1.16
		var side := Vector3(sin(angle), 0, -cos(angle)) * 0.075
		var back := Vector3(cos(angle), 0, sin(angle)) * -0.09
		var low := Vector3(0, r, 0)
		var high := Vector3(0, h * 0.31, 0)
		forge.quad(ridge - side + back + low, ridge + low, ridge + high, ridge - side + back + high)
		forge.quad(ridge + low, ridge + side + back + low, ridge + side + back + high, ridge + high)


## Columna salomónica: el centro del fuste gira en hélice, tres vueltas y media.
static func twisted_column(forge: Forge, foot: Vector3, r: float, h: float) -> void:
	Kit.turned(forge, foot, PackedVector2Array([Vector2(r * 1.4, 0), Vector2(r * 1.4, r * 0.6), Vector2(r * 0.9, r)]), 7)
	Kit.turned(forge, foot + Vector3(0, h - r * 2.2, 0), PackedVector2Array([Vector2(r * 0.85, 0), Vector2(r * 1.05, r * 0.4),
		Vector2(r * 1.55, r * 1.8), Vector2(r * 1.55, r * 2.2)]), 7)
	var rows: Array[PackedVector3Array] = []
	const STEPS := 18
	for k in STEPS + 1:
		var t := float(k) / STEPS
		var turn := t * TAU * 3.5
		var center := foot + Vector3(cos(turn) * r * 0.32, r + t * (h - r * 3.2), sin(turn) * r * 0.32)
		var row := PackedVector3Array()
		for i in 6:
			var angle := TAU * i / 5.0
			row.append(center + Vector3(cos(angle), 0, -sin(angle)) * r * 0.78)
		rows.append(row)
	Kit.grid(forge, rows)


## Estípite: pirámide invertida, cubo, estrangulamiento y capitel. La pieza más churrigueresca.
static func estipite(forge: Forge, foot: Vector3, r: float, h: float) -> void:
	var steps := PackedVector2Array([Vector2(1.35, 0.0), Vector2(1.35, 0.06), Vector2(0.6, 0.09), Vector2(1.15, 0.52),
		Vector2(0.8, 0.56), Vector2(1.25, 0.60), Vector2(1.25, 0.70), Vector2(0.75, 0.75), Vector2(1.5, 0.94), Vector2(1.5, 1.0)])
	for k in steps.size() - 1:
		var low := Vector2.ONE * steps[k].x * r
		var high := Vector2.ONE * steps[k + 1].x * r
		Kit.frustum(forge, foot + Vector3(0, steps[k].y * h, 0), low, high, (steps[k + 1].y - steps[k].y) * h)
	Kit.boss(forge, foot + Vector3(0, h * 0.645, r * 1.25), Vector2(r, h * 0.05), 0.12, true)


## Nicho de medio punto excavado en el muro, con repisa, concha y santo de cantera.
static func niche(forge: Forge, foot: Vector3, radius: float, height: float, saint := true) -> void:
	var frame := forge.xf
	forge.xf = frame * Transform3D(Basis.IDENTITY, foot)
	var spring := height - radius
	var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for i in 7:
		var angle := PI - PI * i / 6.0
		for r in 2:
			rows[r].append(Vector3(cos(angle) * radius, spring * r, -sin(angle) * radius))
	for k in range(1, 4):
		var lift := PI * 0.5 * k / 3.0
		var row := PackedVector3Array()
		for p in rows[1]:
			row.append(Vector3(p.x * cos(lift), spring + sin(lift) * radius, p.z * cos(lift)))
		rows.append(row)
	forge.ambient(0.45, 0.6)
	Kit.grid(forge, rows)
	forge.ambient(0.7, 1.0)
	Kit.arch_sweep(forge, 0.0, spring, PackedVector2Array([Vector2(radius, 0.0), Vector2(radius + 0.02, 0.14), Vector2(radius + 0.2, 0.0)]), 6)
	Kit.frustum(forge, Vector3(0, -0.34, 0.0), Vector2(radius * 0.5, 0.1), Vector2(radius + 0.25, 0.36), 0.34, true)
	if saint:
		figure(forge, Vector3(0, 0, -radius * 0.25), height * 0.78)
	forge.xf = frame


## Santo de bulto: manto con quiebre, hombros, cabeza y un brazo que carga su atributo.
static func figure(forge: Forge, foot: Vector3, h: float) -> void:
	var robe := PackedVector2Array([Vector2(0.19, 0.0), Vector2(0.15, 0.22), Vector2(0.165, 0.44), Vector2(0.125, 0.58),
		Vector2(0.165, 0.74), Vector2(0.11, 0.80), Vector2(0.05, 0.825), Vector2(0.085, 0.87), Vector2(0.085, 0.95), Vector2(0.0, 1.0)])
	Kit.turned(forge, foot, Transform2D(0.0, Vector2(h, h), 0.0, Vector2.ZERO) * robe, 6)
	_arm(forge, foot + Vector3(0.12, 0.60, 0.19) * h, foot + Vector3(0.17, 0.74, 0.0) * h, 0.045 * h)
	_arm(forge, foot + Vector3(-0.05, 0.55, 0.19) * h, foot + Vector3(-0.17, 0.74, 0.0) * h, 0.045 * h)


## Brazo: prisma de tres caras, sin tapas porque ambos extremos quedan dentro del manto.
static func _arm(forge: Forge, hand: Vector3, shoulder: Vector3, r: float) -> void:
	var rows: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for i in 4:
		var angle := TAU * i / 3.0
		var rim := Vector3(cos(angle), 0, -sin(angle)) * r
		rows[0].append(hand + rim)
		rows[1].append(shoulder + rim)
	Kit.grid(forge, rows)


## Remate de esquina: dado, copa y punta.
static func pinnacle(forge: Forge, foot: Vector3, r: float, h: float) -> void:
	Kit.turned(forge, foot, PackedVector2Array([Vector2(r * 1.2, 0.0), Vector2(r * 1.1, h * 0.28), Vector2(r * 0.45, h * 0.34), Vector2(r * 0.95, h * 0.5), Vector2(0.0, h)]), 4)


## Campana de bronce con su yugo de madera.
static func bell(forge: Forge, crown: Vector3, r: float) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.30, 0.25, 0.14), Forge.Mode.METAL, 200, 110)
	Kit.turned(forge, crown - Vector3(0, r * 2.1, 0), PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.7, r * 0.55), Vector2(r * 0.5, r * 1.7), Vector2(0.0, r * 2.1)]), 7)
	forge.paint(Forge.Layer.SMOOTH, Color(0.24, 0.15, 0.09))
	forge.box(crown + Vector3(0, r * 0.2, 0), Vector3(r * 2.6, r * 0.5, r * 0.5), "")


## Cruz de hierro forjado sobre esfera.
static func cross(forge: Forge, foot: Vector3, h: float) -> void:
	Kit.iron(forge)
	forge.lathe(foot, PackedVector2Array([Vector2(0.0, 0.0), Vector2(h * 0.11, h * 0.1), Vector2(0.03, h * 0.22)]), 6)
	forge.box(foot + Vector3(0, h * 0.6, 0), Vector3(0.09, h * 0.8, 0.09))
	forge.box(foot + Vector3(0, h * 0.72, 0), Vector3(h * 0.46, 0.09, 0.09), "")
