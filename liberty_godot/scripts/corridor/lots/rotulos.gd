extends RefCounted
## Rótulos inventados por giro y ciudad. El texto son letras de trazo: planas y pintadas
## en los letreros, de neón en cantinas y hoteles.

const C := preload("res://scripts/corridor/kit/caras.gd")
const F := preload("res://scripts/corridor/mesh_forge.gd")
const Letras := preload("res://scripts/corridor/pieces/letras.gd")

const CHIHUAHUA := {
	&"tienda": ["ABARROTES", "MUEBLES", "TELAS", "ZAPATERÍA", "FERRETERÍA", "PAPELERÍA", "BOTAS",
		"JOYERÍA", "CAFÉ SOTOL", "PAN TRIGO", "NEVERÍA", "ÓPTICA LUZ", "DULCES"],
	&"farmacia": ["FARMACIA"],
	&"cantina": ["LA MINA", "BAR EL VENADO"],
	&"hotel": ["HOTEL SIERRA", "HOTEL MINERO"],
}
const JUAREZ := {
	&"tienda": ["CURIOS", "LICORES", "CAMBIO", "ABARROTES", "TACOS TOÑO", "ÓPTICA", "ROPA USADA",
		"BURRITOS", "SARAPES", "TELAS", "DISCOS", "TORTAS", "PELUQUERÍA"],
	&"farmacia": ["FARMACIA", "MEDICINAS"],
	&"dentista": ["DENTISTA", "DENTAL"],
	&"cantina": ["EL GALLO", "LA ÚLTIMA", "BOHEMIO", "TROPICAL", "CLUB AZUL"],
	&"hotel": ["HOTEL FRONTERA", "HOTEL DEL RÍO", "HOTEL CORONA"],
}
const EL_PASO := {
	&"tienda": ["BOOTS", "PAWN SHOP", "BAIL BONDS", "DINER", "RIO CAFE", "BRIDAL", "HARDWARE",
		"LAW OFFICE", "PERFUMES", "DISCOUNT", "RECORDS", "HAT CO.", "BARBER"],
	&"farmacia": ["DRUG STORE"],
	&"cantina": ["LONGHORN", "TAP ROOM"],
	&"hotel": ["HOTEL FRANKLIN", "HOTEL MESILLA"],
}
const ORILLA := {
	&"taller": ["TALLER MECÁNICO", "LLANTAS", "HOJALATERÍA", "FRENOS Y CLUTCH", "YONKE NORTE"],
	&"texano": ["AUTO REPAIR", "TIRES", "BODY SHOP", "STORAGE", "MACHINE SHOP"],
}
const FONDOS: Array[Color] = [Color(0.62, 0.09, 0.08), Color(0.08, 0.2, 0.42), Color(0.86, 0.66, 0.12),
	Color(0.06, 0.33, 0.2), Color(0.88, 0.86, 0.8), Color(0.1, 0.1, 0.11), Color(0.75, 0.32, 0.08)]
const NEONES: Array[Color] = [Color(1.0, 0.08, 0.18), Color(0.05, 0.75, 1.0), Color(1.0, 0.55, 0.05),
	Color(0.15, 1.0, 0.35), Color(1.0, 0.1, 0.75)]


static func nombre(rng: RandomNumberGenerator, sector: int, giro: StringName) -> String:
	var lista: Dictionary = [CHIHUAHUA, CHIHUAHUA, JUAREZ, EL_PASO][sector]
	var nombres: Array = lista.get(giro, lista[&"tienda"])
	return nombres[rng.randi() % nombres.size()]


## Letrero corrido sobre el dintel: tablero saliente y texto en contraste, o de neón.
static func tablero(f: F, rng: RandomNumberGenerator, texto: String, x0: float, x1: float, y: float, alto: float, neon: bool, z := 0.0) -> void:
	var fondo := FONDOS[rng.randi() % FONDOS.size()]
	if neon:
		fondo = Color(0.09, 0.08, 0.09)
	f.paint(F.Layer.SMOOTH, fondo)
	f.ambient(0.85, 1.0)
	C.saliente(f, x0, x1, y, y + alto, z, z + 0.1, "blr")
	if neon:
		f.paint(F.Layer.SMOOTH, NEONES[rng.randi() % NEONES.size()], F.Mode.NEON, 0, 45)
	else:
		f.paint(F.Layer.SMOOTH, Color(0.95, 0.93, 0.86) if fondo.get_luminance() < 0.4 else Color(0.1, 0.1, 0.13))
	_texto(f, texto, (x0 + x1) * 0.5, y + alto * 0.22, z + 0.13, alto * 0.56, x1 - x0 - 0.3)


## Letras sueltas centradas en `x`, encogidas si no caben en `cabe`.
static func _texto(f: F, texto: String, x: float, y: float, z: float, alto: float, cabe: float) -> void:
	var real := Letras.width(texto, alto, alto * 0.16)
	if real > cabe:
		y += alto * (1.0 - cabe / real) * 0.5
		alto *= cabe / real
	var antes := f.xf
	f.xf = antes * Transform3D(Basis.IDENTITY, Vector3(x, y, z))
	Letras.write(f, texto, alto, alto * 0.16)
	f.xf = antes


static func letras(f: F, m: Array, texto: String, x: float, y: float, z: float, alto: float, cabe: float) -> void:
	C.pinta(f, m)
	f.ambient(1.0, 1.0)
	_texto(f, texto, x, y, z, alto, cabe)


## Bandera vertical a dos caras, perpendicular al muro: la de los hoteles y cantinas.
static func bandera(f: F, rng: RandomNumberGenerator, texto: String, x: float, y0: float, y1: float) -> void:
	var neon := NEONES[rng.randi() % NEONES.size()]
	f.paint(F.Layer.SMOOTH, Color(0.13, 0.1, 0.1))
	f.ambient(0.95, 1.0)
	f.box(Vector3(x, (y0 + y1) * 0.5, 0.85), Vector3(0.24, y1 - y0, 1.1), "")
	f.paint(F.Layer.SMOOTH, neon, F.Mode.NEON, 0, 45)
	var paso := (y1 - y0 - 0.4) / texto.length()
	var alto := minf(paso * 0.78, 0.9)
	var antes := f.xf
	for lado: float in [1.0, -1.0]:
		for i in texto.length():
			var p := Vector3(x + 0.15 * lado, y1 - 0.2 - (i + 0.9) * paso, 0.85)
			f.xf = antes * Transform3D(Basis(Vector3.UP, PI * 0.5 * lado), p)
			Letras.write(f, texto[i], alto, alto * 0.16)
	f.xf = antes


## Cruz de farmacia en ménsula, de neón verde por ambos lados.
static func cruz(f: F, x: float, y: float) -> void:
	f.paint(F.Layer.SMOOTH, Color(0.1, 1.0, 0.35), F.Mode.NEON, 0, 35)
	f.ambient(1.0, 1.0)
	f.box(Vector3(x, y, 0.75), Vector3(0.14, 0.34, 1.0), "")
	f.box(Vector3(x, y, 0.75), Vector3(0.15, 1.0, 0.34), "s")
