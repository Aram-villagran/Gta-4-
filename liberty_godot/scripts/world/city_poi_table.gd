class_name CityPoiTable
extends RefCounted
## Locales de fuera del núcleo: qué hay en cada manzana y dónde se apoya. El barrio
## de cada uno es el de CityConfig.neighborhood(). Los nombres de los tipos son los
## de los módulos de slice7_bootstrap.gd.

const Solver := preload("res://scripts/world/facade_anchor_solver.gd")
const Bootstrap := preload("res://scripts/world/slice7_bootstrap.gd")

## [tipo, columna, fila], uno por manzana. El 24/7 va en la cara norte: su manzana
## no puede tener portal ni un solar 0 tan hondo que saque la losa a la calzada. El
## taller de pintura y el piso franco piden el patio sin bancos ni hidrante al sur.
const SITES := [
	# Residencial oeste y norte
	["Store247", -5, 1], ["PayNSpray", -5, -3], ["Safehouse", -8, -4],
	["ATM", -5, 2], ["HotDogCart", -6, -1],
	["Store247", 0, -6], ["ModGarage", -1, -7], ["ATM", 2, -5], ["HotDogCart", 1, -6],
	# Industrial
	["ModGarage", 2, 7], ["PayNSpray", -2, 8], ["PawnShop", 4, 7],
	["ATM", 1, 6], ["HotDogCart", 3, 8],
	# Puerto, al oeste de la bahía
	["Store247", 7, 3], ["Safehouse", 7, -2], ["ATM", 7, 1], ["HotDogCart", 7, 0],
]

## Color del punto en el minimapa. Los tipos del núcleo conservan el suyo.
const COLORS := {
	"Store247": Bootstrap.MARKERS["Store247"],
	"ModGarage": Bootstrap.MARKERS["ModGarage"],
	"PawnShop": Bootstrap.MARKERS["PawnShop"],
	"PayNSpray": Color(0.3, 0.92, 0.42),
	"Safehouse": Color(1.0, 0.28, 0.58),
	"ATM": Color(0.12, 0.62, 0.3),
	"HotDogCart": Color(1.0, 0.55, 0.1),
}

## El 24/7 y el taller miran a la calle: media fachada de contacto y su umbral.
const STREET_FIT := Vector2(Bootstrap.HALF_FACADE, Bootstrap.THRESHOLD_REACH)
## Medio fondo de la base del cajero y radio de la sombrilla del carrito.
const ATM_FIT := Vector2(0.375, 0.375)
const CART_FIT := Vector2(1.1, 1.1)
## Mismo sitio dentro de la manzana que sus gemelos del núcleo.
const SPRAY_YARD := Vector2(-7.0, 10.0)
const SAFEHOUSE_YARD := Vector2(-9.0, 11.5)


static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site: Array in SITES:
		var block := Vector2i(site[1], site[2])
		out.append({"kind": site[0], "block": block, "position": spot(site[0], block),
			"node": null, "saved": {}})
	return out


## Ancla del local. Ningún tipo necesita girar: la cara elegida es la de su frente.
static func spot(kind: String, block: Vector2i) -> Vector3:
	match kind:
		"Store247":
			return Solver.at_face(block, Solver.NORTH, STREET_FIT)
		"ModGarage":
			return Solver.at_face(block, Solver.SOUTH, STREET_FIT)
		"PawnShop":
			return Solver.at_face(block, Solver.SOUTH, Bootstrap.FACADE_FIT["PawnShop"])
		"ATM":
			return Solver.at_face(block, Solver.SOUTH, ATM_FIT)
		"HotDogCart":
			return Solver.at_face(block, Solver.SOUTH, CART_FIT)
		"PayNSpray":
			return Solver.in_yard(block, SPRAY_YARD)
	return Solver.in_yard(block, SAFEHOUSE_YARD)
