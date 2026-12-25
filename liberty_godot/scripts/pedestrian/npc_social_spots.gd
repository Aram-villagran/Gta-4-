extends RefCounted
## Puntos cotidianos de banqueta alrededor de una manzana: parejas platicando,
## espera en la parada, gente comiendo en un puesto y revisión de un motor en
## Industrial. Aritmética determinista sobre la rejilla de CityConfig: la misma
## manzana da siempre los mismos puntos. Se consulta al cambiar de manzana.
##
## Cada punto trae varias colocaciones posibles, de preferida a reserva. El
## sitio lo confirma npc_street_life.gd contra la física real, así que un local
## o un mueble nuevo en esa acera desplaza el punto sin tocar esta tabla.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Shelters := preload("res://scripts/world/transit_shelters.gd")

enum Kind { CHAT, STOP, EAT, MECHANIC }

## Manzanas a cada lado de la del jugador que ofrecen punto.
const REACH := 2
## Puestos por tipo: [lugar, a dónde mira, clip]. El frente (-Z) da a la calle,
## al puesto o al motor. Metros locales de la colocación.
const POSTS := {
	Kind.CHAT: [
		[Vector3(-0.55, 0, 0), Vector3(0.55, 0, 0), &"Idle_Talking"],
		[Vector3(0.55, 0, 0), Vector3(-0.55, 0, 0), &"Idle"]],
	Kind.STOP: [
		[Vector3(-0.9, 0, -0.4), Vector3(-0.9, 0, -9), &"Idle"],
		[Vector3(0.75, 0, -0.3), Vector3(0.2, 0, -9), &"Idle_Talking"]],
	Kind.EAT: [
		[Vector3(-0.85, 0, 0), Vector3(0, 0, -1.6), &"Idle_Torch"],
		[Vector3(0.85, 0, 0), Vector3(0, 0, -1.6), &"Idle_Torch"]],
	Kind.MECHANIC: [
		[Vector3(0, 0, 0.35), Vector3(0, 0, -0.6), &"Fixing_Kneeling"],
		[Vector3(1.05, 0, -0.1), Vector3(0, 0, -0.6), &"Idle_Talking"]],
}
## Motor en su soporte, delante del mecánico.
const ENGINE := Vector3(0, 0, -0.6)
## Aceras anchas y libres de la manzana (locales) y rumbo de su frente: franja
## norte frente al patio, franja este junto al solar 1 y franja sur entre bancas.
const STRIPS := [
	[Vector3(5.7, 0, -16.3), 0.0],
	[Vector3(-0.6, 0, 15.8), PI],
	[Vector3(17.1, 0, 4.5), -PI * 0.5]]
## El motor no cabe en la franja este, de solo 2 m.
const MECHANIC_STRIPS := 2
## Distancia (m) del puesto de comida a los clientes: delante, detrás y, si el
## carrito está arrimado a la calzada, en la banqueta de enfrente.
const STALL_SIDES := [[1.6, 0.0], [-1.6, PI], [-3.6, PI]]


## Puntos de las manzanas cercanas a `home`, más sus paradas y puestos.
## Cada uno: id estable, tipo, posición de referencia y colocaciones.
static func around(home: Vector2i, stalls: Array[Node3D]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for col in range(home.x - REACH, home.x + REACH + 1):
		for row in range(home.y - REACH, home.y + REACH + 1):
			if CityConfig.in_bounds(col, row) and not CityConfig.is_harbor(col, row):
				out.append(_block_spot(col, row))
	var center := CityConfig.block_center(home.x, home.y)
	var limit := (REACH + 0.5) * CityConfig.PITCH
	for i in Shelters.anchors().size():
		if center.distance_to(Shelters.anchors()[i]) < limit:
			out.append(_spot(Kind.STOP, [Transform3D(
				Basis(Vector3.UP, Shelters.YAWS[i] + PI), Shelters.anchors()[i])]))
	for stall in stalls:
		if center.distance_to(stall.global_position) < limit:
			out.append(_spot(Kind.EAT, _stall_options(stall.global_transform)))
	return out


static func block_kind(col: int, row: int) -> int:
	var workshop := CityConfig.neighborhood(col, row) == &"industrial" and _mix(col, row) % 3 > 0
	return Kind.MECHANIC if workshop else Kind.CHAT


static func _block_spot(col: int, row: int) -> Dictionary:
	var kind := block_kind(col, row)
	var count: int = MECHANIC_STRIPS if kind == Kind.MECHANIC else STRIPS.size()
	var center := CityConfig.block_center(col, row) + Vector3.UP * CityConfig.SIDEWALK_HEIGHT
	var options: Array[Transform3D] = []
	for i in count:
		var strip: Array = STRIPS[(_mix(col, row) + i) % count]
		options.append(Transform3D(Basis(Vector3.UP, strip[1]), center + strip[0]))
	return _spot(kind, options)


static func _stall_options(stall: Transform3D) -> Array[Transform3D]:
	var options: Array[Transform3D] = []
	for side: Array in STALL_SIDES:
		options.append(stall * Transform3D(Basis(Vector3.UP, side[1]), Vector3(0, 0, side[0])))
	return options


static func _spot(kind: int, options: Array[Transform3D]) -> Dictionary:
	return {"id": hash(options[0].origin.snappedf(0.1)), "kind": kind,
		"at": options[0].origin, "options": options}


## Entero estable por manzana.
static func _mix(col: int, row: int) -> int:
	return posmod(hash(Vector2i(col, row)) + CityConfig.SEED, 9973)
