extends RefCounted
## Planta baja comercial de las tres ciudades: aparadores, cortinas, puertas, marquesina o
## toldos y rótulo según el giro. Las plantas altas las pone cada familia.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Rotulos := preload("res://scripts/corridor/lots/rotulos.gd")
const Vanos := preload("res://scripts/corridor/kit/vanos.gd")


## Vanos de la planta: crujías de unos 4 m con un tipo cada una. La fachada principal
## siempre tiene por dónde entrar.
static func vanos(rng: RandomNumberGenerator, ancho: float, giro: StringName, principal: bool, holgura := 1.0) -> Array:
	var n := maxi(1, roundi(ancho / (4.7 * holgura if principal else 7.2)))
	var crujia := ancho / n
	var entrada := rng.randi() % n
	var out := []
	for i in n:
		var x0 := i * crujia + 0.28
		var x1 := (i + 1) * crujia - 0.28
		if principal and i == entrada:
			if giro == &"cantina":
				out.append([x0, x0 + 1.4, "cantina"])
				out.append([x0 + 2.1, x1, "ventana"])
			else:
				out.append([x0, x1, "local"])
			continue
		var suerte := rng.randf()
		if not principal and suerte < 0.5:
			continue
		if giro == &"cantina":
			out.append([x0 + 0.7, x1 - 0.7, "ventana"])
		else:
			out.append([x0, x1, "cortina" if suerte > 0.72 else "aparador"])
	return out


## Planta baja completa de una cara. `cara` viene de Casco.calles.
static func planta_baja(f: F, l: Dictionary, rng: RandomNumberGenerator, cara: Array) -> void:
	var e: Dictionary = l["e"]
	var ancho: float = cara[1]
	var pb: float = l["pb"]
	var dintel := minf(pb - 1.15, 3.1)
	var huecos := vanos(rng, ancho, l["giro"], cara[2], l["holgura"] * (1.15 if l["sector"] == 3 else 1.0))
	Vanos.planta(f, e, rng, ancho, 0.0, pb, dintel, huecos)
	var neon: bool = false
	var suerte := rng.randf()
	if cara[2]:
		neon = _anuncia(f, l, rng, ancho, dintel, suerte < l["marquesina"])
	_cubre(f, l, rng, ancho, dintel, huecos, neon, suerte)


static func _anuncia(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, dintel: float, techada: bool) -> bool:
	var giro: StringName = l["giro"]
	var pb: float = l["pb"]
	var neon: bool = giro == &"cantina" or (l["sector"] == 2 and rng.randf() < 0.35)
	if rng.randf() < (0.68 if l["avenida"] else 0.16) or giro in [&"cantina", &"hotel"]:
		var medio := minf(ancho * 0.42, 4.6)
		var x := rng.randf_range(medio + 0.2, ancho - medio - 0.2) if ancho > medio * 2.0 + 0.4 else ancho * 0.5
		var alto := minf(pb - dintel - 0.3, 0.95)
		# Con marquesina el rótulo va parado en su canto: pegado al muro, desde la
		# banqueta de enfrente la propia marquesina lo taparía.
		var z := 1.28 if techada else 0.0
		Rotulos.tablero(f, rng, Rotulos.nombre(rng, l["sector"], giro), x - medio, x + medio, dintel + (0.17 if techada else 0.22), alto, neon, z)
	if giro == &"farmacia":
		Rotulos.cruz(f, ancho - 0.8, pb + 0.7)
	return neon


## Marquesina corrida, toldos por vano o nada: cada calle alterna sombra.
static func _cubre(f: F, l: Dictionary, rng: RandomNumberGenerator, ancho: float, dintel: float, huecos: Array, neon: bool, suerte: float) -> void:
	var color := Rotulos.FONDOS[rng.randi() % Rotulos.FONDOS.size()]
	if suerte < l["marquesina"]:
		var filo := Rotulos.NEONES[rng.randi() % Rotulos.NEONES.size()] if neon else Color.BLACK
		Remates.marquesina(f, [F.Layer.SMOOTH, color.lerp(Color(0.7, 0.68, 0.62), 0.45)], 0.15, ancho - 0.15, dintel - 0.28, 1.5, filo)
	elif suerte < l["marquesina"] + 0.25:
		for v: Array in huecos:
			if v[2] in ["aparador", "local"]:
				Remates.toldo(f, color, v[0] - 0.1, v[1] + 0.1, dintel + 0.12)
