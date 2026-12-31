extends RefCounted
## Puntos cotidianos de banqueta alrededor del jugador: parejas platicando,
## espera del camión, gente comiendo en un puesto y revisión de un motor junto a
## los talleres de Juárez. Salen de las banquetas de pedestrian_nav.gd con
## aritmética determinista: el mismo tramo da siempre los mismos puntos.
##
## Cada punto trae varias colocaciones posibles, de preferida a reserva. El
## sitio lo confirma npc_street_life.gd contra la física real, así que un local
## o un mueble en esa banqueta desplaza el punto sin tocar esta tabla.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const Nav := preload("res://scripts/pedestrian/pedestrian_nav.gd")

enum Kind { CHAT, STOP, EAT, MECHANIC }

## Metros entre puntos de una misma banqueta y alcance alrededor del jugador.
const SPACING := 50.0
const REACH := 125.0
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
## Desvíos a lo largo de la banqueta que se prueban en cada punto.
const SHIFTS: Array[float] = [0.0, 5.0, -5.0]
## Distancia (m) del puesto de comida a los clientes: delante, detrás y, si el
## carrito está arrimado a la calzada, en la banqueta de enfrente.
const STALL_SIDES := [[1.6, 0.0], [-1.6, PI], [-3.6, PI]]



## Puntos cercanos a `here`, más sus puestos de comida. Cada uno: id estable,
## tipo, posición de referencia y colocaciones.
static func around(here: Vector3, stalls: Array[Node3D]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in Nav.walks().size():
		var walk := Nav.walks()[i]
		var axis := walk.x == CorridorMap.NS
		if absf(walk.y - (here.x if axis else here.z)) > REACH:
			continue
		var along := here.z if axis else here.x
		var first := ceili(maxf(walk.z + 10.0, along - REACH) / SPACING)
		var last := floori(minf(walk.w - 10.0, along + REACH) / SPACING)
		for step in range(first, last + 1):
			out.append(_walk_spot(i, step * SPACING))
	for stall in stalls:
		if here.distance_to(stall.global_position) < REACH:
			out.append(_spot(Kind.EAT, _stall_options(stall.global_transform)))
	return out


static func _walk_spot(index: int, along: float) -> Dictionary:
	var walk := Nav.walks()[index]
	var face := Basis(Vector3.UP, Nav.street_yaw(index))
	var options: Array[Transform3D] = []
	for shift in SHIFTS:
		options.append(Transform3D(face, Nav.point_on(walk, along + shift)))
	return _spot(_kind_at(options[0].origin), options)


static func _kind_at(at: Vector3) -> int:
	var mix := posmod(hash(at.snappedf(1.0)), 12)
	if mix < 2:
		return Kind.STOP
	if mix < 5 and CorridorMap.sector_at(at.z) == CorridorMap.Sector.JUAREZ:
		return Kind.MECHANIC
	return Kind.CHAT


static func _stall_options(stall: Transform3D) -> Array[Transform3D]:
	var options: Array[Transform3D] = []
	for side: Array in STALL_SIDES:
		options.append(stall * Transform3D(Basis(Vector3.UP, side[1]), Vector3(0, 0, side[0])))
	return options


static func _spot(kind: int, options: Array[Transform3D]) -> Dictionary:
	return {"id": hash(options[0].origin.snappedf(0.1)), "kind": kind,
		"at": options[0].origin, "options": options}
