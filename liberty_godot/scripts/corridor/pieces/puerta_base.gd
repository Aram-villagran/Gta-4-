extends RefCounted
## Basamento de la Puerta de Chihuahua: plataforma octagonal de concreto con gradas, zapatas
## de los brazos, arriates en arco, cinta de cantera y reflectores empotrados en el piso.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/cantera_kit.gd")
const Door := preload("res://scripts/corridor/pieces/puerta_chihuahua.gd")

const GROUND := 0.15
const DECK := 0.6
const PAD := 0.8
const APOTHEM := 17.8
const TREAD := 0.4
const BED_IN := 21.5
const BED_OUT := 28.0
const BED_SPAN := 0.72


static func build(forge: Forge) -> void:
	_deck(forge)
	Kit.carved(forge)
	forge.ambient(0.9, 0.9)
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(32.8, GROUND), Vector2(32.7, GROUND + 0.03), Vector2(30.4, GROUND + 0.03), Vector2(30.3, GROUND)]), 48)
	for i in 4:
		var middle := PI * (0.25 + 0.5 * i) + 0.09 * (1.0 if i % 2 == 0 else -1.0)
		Kit.arc_bed(forge, BED_IN, BED_OUT, GROUND, middle - BED_SPAN * 0.5, BED_SPAN, 8)
		for k in 7:
			var angle := middle + BED_SPAN * (k - 3) / 7.6
			var reach := 23.4 if k % 2 == 0 else 26.0
			Kit.agave(forge, Vector3(cos(angle) * reach, 0.48, -sin(angle) * reach), 0.9 + 0.35 * fposmod(k * 0.37 + i * 0.61, 1.0), k * 0.7 + i)
	for turn in 2:
		forge.xf = Door.limb_frame(turn) * Transform3D(Basis.IDENTITY, Vector3(0, -PAD, 0))
		_footing(forge)
	_lights(forge)


## De lejos basta la plataforma: el piso de la isla lo pone el terreno.
static func far(forge: Forge) -> void:
	forge.paint(Kit.L.CONCRETE, Color(0.84, 0.80, 0.74))
	forge.prism(Kit.octagon(APOTHEM), GROUND, DECK)


static func _deck(forge: Forge) -> void:
	for k in 3:
		forge.paint(Kit.L.CONCRETE, Color(0.84, 0.80, 0.74))
		forge.ambient(0.7, 1.0)
		var plan := Kit.octagon(APOTHEM - TREAD * k)
		var y := GROUND * (k + 1)
		forge.prism(plan, y, y + GROUND, false)
		if k == 2:
			forge.paint(Kit.L.SIDEWALK, Color(0.92, 0.82, 0.74))
		forge.ambient(1.0, 1.0)
		forge.polygon(plan, y + GROUND)
	Kit.carved(forge)
	forge.ambient(0.95, 0.95)
	Kit.arc_sweep(forge, PackedVector2Array([Vector2(6.4, DECK), Vector2(6.35, DECK + 0.02), Vector2(5.4, DECK + 0.02), Vector2(5.35, DECK)]), 32)
	forge.paint(Kit.L.CONCRETE, Color(0.72, 0.68, 0.63))
	forge.ambient(0.6, 1.0)
	for side: float in [-1.0, 1.0]:
		# Dado del arco: el rombo de la sección, un palmo más ancho.
		var plan := PackedVector2Array([Vector2(8.3, 0), Vector2(12.32, 6.2), Vector2(16.1, 0), Vector2(12.32, -6.2)])
		for i in plan.size():
			plan[i].x *= side
		if side < 0.0:
			plan.reverse()
		forge.prism(plan, DECK, DECK + 0.14)


## Zapata del brazo: dado ataludado, placa de asiento, cartelas y pernos de anclaje.
static func _footing(forge: Forge) -> void:
	forge.paint(Kit.L.CONCRETE, Color(0.78, 0.74, 0.68))
	forge.ambient(0.55, 1.0)
	Kit.frustum(forge, Vector3(2.4, GROUND, 0), Vector2(3.7, 4.3), Vector2(3.4, 4.0), PAD - GROUND - 0.06, true)
	forge.paint(Kit.L.SMOOTH, Door.SEAM, Kit.M.METAL, 60, 150)
	forge.ambient(0.7, 1.0)
	forge.box(Vector3(2.4, PAD - 0.03, 0), Vector3(5.8, 0.07, 6.9))
	for side: float in [-1.0, 1.0]:
		for i in 9:
			var foot := Vector3(0.1 + i * 0.58, PAD, side * 3.28)
			forge.lathe(foot, PackedVector2Array([Vector2(0.09, 0), Vector2(0.09, 0.09), Vector2(0.0, 0.1)]), 6)
	for i in 9:
		forge.lathe(Vector3(-0.3, PAD, -2.8 + i * 0.7), PackedVector2Array([Vector2(0.09, 0), Vector2(0.09, 0.09), Vector2(0.0, 0.1)]), 6)


## Reflectores a ras de piso, con aro de acero, apuntando a los brazos y al arco.
static func _lights(forge: Forge) -> void:
	var spots: Array[Vector3] = []
	for i in 16:
		var angle := TAU * (i + 0.5) / 16.0
		spots.append(Vector3(cos(angle) * 19.8, GROUND, sin(angle) * 19.8))
	for side: float in [-1.0, 1.0]:
		for x: float in [-7.0, 7.0]:
			spots.append(Vector3(x, DECK, side * 9.0))
		for x: float in [-29.0, 29.0]:
			spots.append(Vector3(x, GROUND, side * 3.0))
	for spot in spots:
		forge.at(spot)
		forge.ambient(0.8, 1.0)
		Kit.iron(forge)
		Kit.arc_sweep(forge, PackedVector2Array([Vector2(0.42, 0), Vector2(0.38, 0.04), Vector2(0.28, 0.04), Vector2(0.26, 0.02)]), 10)
		forge.paint(Kit.L.SMOOTH, Color(1.0, 0.84, 0.62), Kit.M.LAMP, 0, 14)
		Kit.arc_sweep(forge, PackedVector2Array([Vector2(0.27, 0.02), Vector2(0.0, 0.03)]), 10)
	forge.at(Vector3.ZERO)


## Gradas como cuatro cajas cruzadas por nivel: su unión es justo el octágono.
static func build_boxes() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in 3:
		var reach := APOTHEM - TREAD * k
		var y := GROUND * (k + 1.5)
		for i in 4:
			_solid(out, Vector3(0, y, 0), Vector3(reach * 2.0, GROUND, reach * 2.0 * tan(PI * 0.125)), PI * 0.25 * i)
	for side: float in [-1.0, 1.0]:
		_solid(out, Vector3(side * 12.2, 7.0, 0), Vector3(3.8, 13.0, 6.4), 0.0)
		_solid(out, Vector3(side * 12.2, 7.0, 0), Vector3(6.6, 13.0, 2.4), 0.0)
	for turn in 2:
		var frame := Door.limb_frame(turn)
		var yaw := atan2(-frame.basis.x.z, frame.basis.x.x)
		var pad := frame * Vector3(2.4, 0, 0)
		_solid(out, Vector3(pad.x, 0.45, pad.z), Vector3(7.4, 0.7, 8.6), yaw)
		var leg := frame * Vector3(3.0, 0, 0)
		_solid(out, Vector3(leg.x, 3.0, leg.z), Vector3(5.6, 6.0, 4.6), yaw)
	for i in 4:
		var middle := PI * (0.25 + 0.5 * i) + 0.09 * (1.0 if i % 2 == 0 else -1.0)
		for half: float in [-0.25, 0.25]:
			var angle := middle + BED_SPAN * half
			var reach := (BED_IN + BED_OUT) * 0.5
			_solid(out, Vector3(cos(angle) * reach, 0.35, -sin(angle) * reach), Vector3(BED_OUT - BED_IN, 0.44, reach * BED_SPAN * 0.5), angle)
	return out


static func _solid(out: PackedFloat32Array, center: Vector3, size: Vector3, yaw: float) -> void:
	out.append_array(PackedFloat32Array([center.x, center.y, center.z, size.x, size.y, size.z, yaw]))
