extends RefCounted
## Favor que abre cada arco cerrado, distinto por contacto y permanente en la
## sesión. Los cuatro usan sistemas que ya existen: las mejoras del taller, la
## salud y el chaleco del jugador, la flota de tráfico y el nivel de búsqueda.

const Solver := preload("res://scripts/world/contact_arc_solver.gd")

## Mejoras del taller en el orden en que las ofrece Nacho.
const UPGRADES := {
	"motor": "E — Nacho te refuerza el motor (tarifa de taller)",
	"blindaje": "E — Nacho te blinda el coche (tarifa de taller)",
	"goma": "E — Nacho te cambia las llantas (tarifa de taller)",
}
## La mitad de lo más barato de la calle: fonda $25 y casa de empeño $84.
const CURE_COST := 10
const VEST_COST := 50
const VEST_ARMOR := 100.0
const TRUCK := "truck"
## El pitazo de Vale: niveles de Código que baja y espera entre dos avisos.
const TIP_LEVELS := 2
const TIP_COOLDOWN_MS := 180000

## Momento (ms) desde el que Vale puede volver a avisar.
var tip_ready_ms := 0
var _pool: Node3D = null
var _car_id := 0
var _next_upgrade := ""


func _init(pool: Node3D) -> void:
	_pool = pool


## Aviso del favor. Son textos fijos: el hub lo pide diez veces por segundo.
func prompt(id: StringName, player, car) -> String:
	match id:
		&"mecanico":
			return _garage_prompt(car)
		&"comerciante":
			if player.health < player.MAX_HEALTH:
				return "E — Doña Lupe te cura del todo ($10)"
			return "E — Chaleco a precio de amiga ($50)" if player.armor < player.MAX_ARMOR \
				else "Doña Lupe: andas entero, vuelve cuando te haga falta"
		&"muelle":
			return "E — Pedir el camión de trabajo del Capitán Toño"
	if WantedManager.stars == 0:
		return "Vale: andas en Código 0, todo tranquilo"
	return "E — Pedir el pitazo de Vale (baja 2 niveles de Código)" if _tip_ready() \
		else "Vale: la frecuencia sigue caliente, dame unos minutos"


## Hace el favor y devuelve lo que se anuncia.
func use(id: StringName, player, car) -> String:
	match id:
		&"mecanico":
			return _install(player, car)
		&"comerciante":
			return _sell(player)
		&"muelle":
			return _lend_truck()
	return _tip()


# --- Nacho: las mejoras del taller, sin entrar al taller ---------------------

## Mejora que le falta al coche. Solo se consulta al taller al cambiar de coche o
## tras instalar, porque upgrades() duplica un diccionario.
func pending_upgrade(car) -> String:
	if car == null:
		return ""
	if car.get_instance_id() != _car_id:
		_car_id = car.get_instance_id()
		_next_upgrade = ""
		var applied: Dictionary = _garage().upgrades()
		for kind: String in UPGRADES:
			if not applied.has(kind):
				_next_upgrade = kind
				break
	return _next_upgrade


## Sin mejora pendiente o sin dinero no hay aviso: la E vuelve a ser bajarse.
func _garage_prompt(car) -> String:
	if car == null:
		return "Nacho: trae un coche hasta aquí y te lo mejoro"
	var kind := pending_upgrade(car)
	return UPGRADES[kind] if kind != "" and GlobalMoney.can_afford(_garage().price()) else ""


func _install(player, car) -> String:
	var kind := pending_upgrade(car)
	if kind == "":
		return ""
	_car_id = 0
	return _garage().apply_upgrade(kind, player)


func _garage() -> Node:
	return _pool.get_tree().get_first_node_in_group(&"mod_garage")


# --- Doña Lupe, Capitán Toño y Vale ------------------------------------------

func _sell(player) -> String:
	if player.health < player.MAX_HEALTH:
		if not GlobalMoney.spend(CURE_COST):
			return "No te alcanza: la curación cuesta $%d" % CURE_COST
		player.heal(player.MAX_HEALTH)
		return "Doña Lupe te deja como nuevo · -$%d" % CURE_COST
	if player.armor >= player.MAX_ARMOR:
		return ""
	if not GlobalMoney.spend(VEST_COST):
		return "No te alcanza: el chaleco cuesta $%d" % VEST_COST
	player.add_armor(VEST_ARMOR)
	return "Chaleco puesto · -$%d" % VEST_COST


func _lend_truck() -> String:
	var bay: Vector3 = Solver.CONTACTS[&"muelle"]["bay"]
	if not _pool.is_clear(bay):
		return "Capitán Toño: despeja la salida y te saco el camión"
	_pool.lend(&"trabajo", TRUCK, bay)
	return "Camión de trabajo listo en el patio: uno a la vez"


func _tip_ready() -> bool:
	return Time.get_ticks_msec() >= tip_ready_ms


func _tip() -> String:
	if WantedManager.stars == 0 or not _tip_ready():
		return ""
	tip_ready_ms = Time.get_ticks_msec() + TIP_COOLDOWN_MS
	WantedManager.set_stars(maxi(WantedManager.stars - TIP_LEVELS, 0))
	return "Vale desvía a las patrullas: quedas en Código %d" % WantedManager.stars
