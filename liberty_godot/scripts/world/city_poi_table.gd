class_name CityPoiTable
extends RefCounted
## Locales repartidos por los cuatro sectores, en coordenadas de mundo. Los nombres de los
## tipos son los de los módulos de slice7_bootstrap.gd.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const Bootstrap := preload("res://scripts/world/slice7_bootstrap.gd")

## [tipo, x, z]. Los de fachada se apoyan en la línea de predio, de cara a la banqueta: el
## 24/7 en el lado norte de su manzana y el resto en el sur. PayNSpray y Safehouse van al
## fondo de un estacionamiento, y en la carretera, sobre el llano junto al parador. Las
## equis evitan los postes y árboles de prop_layout.gd.
const SITES := [
	# Chihuahua
	["ATM", -35.0, 5491.9], ["HotDogCart", -75.0, 5492.6], ["Store247", 255.0, 5208.2],
	["PayNSpray", 155.3, 5471.5], ["PawnShop", 45.0, 5641.8], ["ATM", 265.0, 5341.9],
	# Carretera 45
	["PayNSpray", 40.0, 760.0], ["ATM", 24.0, 705.0], ["HotDogCart", 24.0, 712.0],
	# Juárez
	["ModGarage", 45.0, -4308.2], ["PayNSpray", 55.0, -4028.5], ["Store247", 45.0, -3991.8],
	["Safehouse", -127.2, -4482.5], ["ATM", 65.0, -4158.1], ["HotDogCart", -55.0, -4157.4],
	# El Paso
	["Store247", 45.0, -5291.8], ["PawnShop", 145.0, -5308.2], ["PayNSpray", 152.0, -5478.5],
	["Safehouse", 251.0, -5178.5], ["ATM", 65.0, -5158.1], ["HotDogCart", -65.0, -5157.4],
	["ModGarage", 145.0, -5158.2],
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


static func entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for site: Array in SITES:
		var at := Vector3(site[1], 0.0, site[2])
		# En la carretera no hay banqueta: el local se apoya en el llano.
		if CorridorMap.sector_at(at.z) != CorridorMap.Sector.CARRETERA:
			at.y = CorridorMap.CURB
		out.append({"kind": site[0], "position": at, "node": null, "saved": {}})
	return out
