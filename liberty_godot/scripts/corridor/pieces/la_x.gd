extends RefCounted
## Monumento a la Mexicanidad, "La X" de Sebastián: 64 m de acero rojo en Ciudad
## Juárez. Cuatro brazos facetados que se ensanchan hacia los extremos salen de un
## óculo con mirador. La explanada circular vive en la_x_explanada.gd.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Plaza := preload("res://scripts/corridor/pieces/la_x_explanada.gd")

const RED := Color(0.80, 0.055, 0.05)
const HUB_Y := 33.0
const TOP_Y := 64.0
## Nivel de la explanada más alta, de donde nacen las patas.
const FOOT_Y := 0.6
const FOOT_X := 17.5
const HEAD_X := 19.0
const RING_OUT := 6.4
const RING_IN := 4.3
const RING_HALF := 3.4


static func build(forge: Forge, lod: int) -> void:
	if lod == 2:
		_silhouette(forge)
		return
	Plaza.build(forge, lod)
	for side: float in [-1.0, 1.0]:
		_arm(forge, Vector3(side * FOOT_X, FOOT_Y, 0.0), side, lod)
		_arm(forge, Vector3(side * HEAD_X, TOP_Y, 0.0), side, lod)
	if lod == 0:
		_hub(forge)
	else:
		forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.LAMP, 0, 4)
		forge.box(Vector3(0.0, HUB_Y, 0.0), Vector3(10.5, 11.6, 5.0), "")
	forge.ambient(1.0)


static func build_boxes() -> PackedFloat32Array:
	var out := Plaza.build_boxes()
	for side: float in [-1.0, 1.0]:
		# Las patas van inclinadas y las cajas no: se escalonan en tramos.
		for step in 4:
			var t := (step + 0.5) / 4.0
			var x := lerpf(FOOT_X, 3.0, t)
			out.append_array([side * x, lerpf(FOOT_Y, HUB_Y, t), 0.0, 9.0 - 1.6 * t, 8.2, 8.0 - 3.0 * t, 0.0])
			x = lerpf(3.0, HEAD_X, t)
			out.append_array([side * x, lerpf(HUB_Y, TOP_Y, t), 0.0, 7.4 + 1.6 * t, 7.8, 5.0 + 3.0 * t, 0.0])
	return out


static func _silhouette(forge: Forge) -> void:
	forge.ambient(1.0).paint(Forge.Layer.SMOOTH, RED, Forge.Mode.LAMP, 0, 4)
	for side: float in [-1.0, 1.0]:
		for tip: Vector3 in [Vector3(side * FOOT_X, FOOT_Y, 0.0), Vector3(side * HEAD_X, TOP_Y, 0.0)]:
			forge.beam(Vector3(side * 2.0, HUB_Y, 0.0), tip, 6.2, 5.5, Vector3.BACK, 1.45)


## Un brazo del óculo al extremo. La arista frontal cruza de un canto al otro, y
## de ahí salen las facetas triangulares que cambian de tono con el sol.
static func _arm(forge: Forge, tip: Vector3, side: float, lod: int) -> void:
	var up := signf(tip.y - HUB_Y)
	var root := Vector3(side * 2.8, HUB_Y + up * 4.4, 0.0)
	var cuts := 3 if lod == 0 else 1
	var previous := _section(root, side, up, 0.0)
	for i in cuts:
		var t := float(i + 1) / cuts
		var next := _section(root.lerp(tip, t), side, up, t)
		# Los reflectores del piso iluminan más la parte baja (solo de noche).
		var glow := roundi(lerpf(5.0, 2.0, clampf(next[0].y / TOP_Y, 0.0, 1.0)))
		forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.LAMP, 0, glow)
		_loft(forge, previous, next, up * side > 0.0)
		previous = next
	if up > 0.0:
		_lid(forge, previous)


## Hexágono horizontal: dos cantos, y al frente y atrás una arista corrida.
static func _section(center: Vector3, side: float, up: float, t: float) -> PackedVector3Array:
	var wide := lerpf(3.4, 5.4, t * t) if up > 0.0 else lerpf(3.4, 5.0, t * t)
	var deep := lerpf(2.0, 4.2, t)
	var edge := lerpf(0.5, 1.5, t)
	var ridge := side * lerpf(0.55, -0.45, t) * wide
	return PackedVector3Array([
		center + Vector3(wide, 0.0, edge), center + Vector3(wide, 0.0, -edge),
		center + Vector3(ridge, 0.0, -deep), center + Vector3(-wide, 0.0, -edge),
		center + Vector3(-wide, 0.0, edge), center + Vector3(ridge, 0.0, deep),
	])


static func _loft(forge: Forge, from: PackedVector3Array, to: PackedVector3Array, flip: bool) -> void:
	var low := from if from[0].y < to[0].y else to
	var high := to if from[0].y < to[0].y else from
	forge.ambient(1.0)
	for i in 6:
		var j := (i + 1) % 6
		if flip:
			forge.tri(low[i], low[j], high[j])
			forge.tri(low[i], high[j], high[i])
		else:
			forge.tri(low[i], low[j], high[i])
			forge.tri(low[j], high[j], high[i])


static func _lid(forge: Forge, ring: PackedVector3Array) -> void:
	for i in range(1, 5):
		forge.tri(ring[0], ring[i], ring[i + 1])


## Óculo: aro de acero atravesado por el cielo, con piso y vidrio de mirador.
static func _hub(forge: Forge) -> void:
	const SIDES := 24
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.LAMP, 0, 4)
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var p := Vector3(cos(a), sin(a), 0.0)
		var q := Vector3(cos(b), sin(b), 0.0)
		var hub := Vector3(0.0, HUB_Y, 0.0)
		var z := Vector3(0.0, 0.0, RING_HALF)
		forge.ambient(1.0)
		forge.quad(hub + p * RING_OUT + z, hub + p * RING_OUT - z, hub + q * RING_OUT - z, hub + q * RING_OUT + z)
		forge.quad(hub + p * RING_IN + z, hub + p * RING_OUT + z, hub + q * RING_OUT + z, hub + q * RING_IN + z)
		forge.quad(hub + p * RING_OUT - z, hub + p * RING_IN - z, hub + q * RING_IN - z, hub + q * RING_OUT - z)
		forge.ambient(0.55, 0.55)
		forge.quad(hub + p * RING_IN - z, hub + p * RING_IN + z, hub + q * RING_IN + z, hub + q * RING_IN - z)
	_deck(forge)


static func _deck(forge: Forge) -> void:
	var y := HUB_Y - 2.4
	forge.paint(Forge.Layer.CONCRETE, Color(0.75, 0.75, 0.76)).ambient(0.7, 0.9)
	forge.box(Vector3(0.0, y, 0.0), Vector3(7.0, 0.3, 6.0), "ew")
	for z: float in [-2.9, 2.9]:
		forge.paint(Forge.Layer.SMOOTH, Color(0.5, 0.6, 0.65), Forge.Mode.GLASS, 9, 255)
		forge.box(Vector3(0.0, y + 0.75, z), Vector3(7.2, 1.1, 0.05), "btew")
		forge.paint(Forge.Layer.SMOOTH, Color(0.8, 0.8, 0.82), Forge.Mode.METAL, 230, 70)
		forge.box(Vector3(0.0, y + 1.33, z), Vector3(7.4, 0.08, 0.1), "ew")
