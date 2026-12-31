extends RefCounted
## Dónde va cada prop. Todo se calcula por celda y con números estables: la misma celda
## da siempre la misma respuesta, y un punto pertenece a una sola celda.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Open := preload("res://scripts/corridor/ground/explanadas.gd")
const Desierto := preload("res://scripts/corridor/props/prop_desierto.gd")
const Malecon := preload("res://scripts/corridor/ground/malecon.gd")
const Frontera := preload("res://scripts/corridor/ground/frontera.gd")
const Tranvia := preload("res://scripts/corridor/ground/tranvia_calle.gd")
const Explanadas := preload("res://scripts/corridor/ground/explanadas.gd")
const Plazas := preload("res://scripts/corridor/ground/ep_plazas.gd")

## El asfalto pinta un charco de luz cada 40 m, centrado en 20 + 40k de la coordenada
## de mundo: las luminarias caen justo encima.
const PASO := 40.0
const FASE := 20.0
const PARADA := 200.0
## De la guarnición al eje del poste, y de la esquina al primer mueble: libra la rampa.
const ORILLA := 0.95
const ESQUINA := 8.0
## Los magueyes del camellón arrancan a 5 m del tramo y van cada 11 m.
const MAGUEY := 11.0
## Las piezas de cada plaza publican sus anclas en su propio marco: x, z, giro.
const PLAZAS: Dictionary[StringName, String] = {
	&"plaza_armas": "res://scripts/corridor/pieces/plaza_armas.gd",
	&"san_jacinto": "res://scripts/corridor/pieces/san_jacinto.gd",
	&"palacio_gobierno": "res://scripts/corridor/pieces/palacio_gobierno.gd",
	&"plaza_mayor": "res://scripts/corridor/pieces/plaza_mayor.gd",
	&"san_francisco": "res://scripts/corridor/pieces/san_francisco.gd",
	&"quinta_gameros": "res://scripts/corridor/pieces/quinta_gameros.gd",
	&"quinta_luz": "res://scripts/corridor/pieces/quinta_luz.gd",
	&"acueducto": "res://scripts/corridor/pieces/acueducto.gd",
	&"palomar": "res://scripts/corridor/pieces/palomar.gd",
	&"ep_condado": "res://scripts/corridor/pieces/ep_condado.gd",
	&"ep_chavez": "res://scripts/corridor/pieces/ep_chavez.gd",
	&"ep_union_depot": "res://scripts/corridor/pieces/ep_union_depot.gd",
	&"ep_estadio": "res://scripts/corridor/pieces/ep_estadio.gd",
	&"ep_sagrado": "res://scripts/corridor/pieces/ep_sagrado.gd",
	&"ep_campus": "res://scripts/corridor/pieces/ep_campus.gd",
	&"ep_mirador": "res://scripts/corridor/pieces/ep_mirador.gd",
}
const ANCLAS: Dictionary[StringName, StringName] = {
	&"farol": &"farol_colonial", &"arbol": &"encino_urbano", &"palma": &"palma", &"banca": &"banca", &"mata": &"gobernadora",
}
## Predios de pieza única que ya traen su propia banqueta amueblada.
const AJENOS: Array[Rect2] = [Rect2(-95.0, 3295.0, 190.0, 196.0), Rect2(-95.0, 4855.0, 190.0, 340.0), Rect2(-60.0, -5000.0, 320.0, 550.0), Rect2(-420.0, -4450.0, 220.0, 300.0)]


## Nombre del prop -> tramos de x, y, z, giro, escala en coordenadas de mundo.
static func placements(cell: Vector2i) -> Dictionary[StringName, PackedFloat32Array]:
	var out: Dictionary[StringName, PackedFloat32Array] = {}
	var area := Map.cell_rect(cell)
	_camellones(out, area)
	for block: Dictionary in Blocks.all():
		if (block["curb"] as Rect2).intersects(area):
			for lado: int in 4:
				if int(block["sides"]) & (1 << lado):
					_banqueta(out, area, block, lado)
	_plazas(out, area)
	_jardineras(out, area)
	var suelta := func(nombre: StringName, p: Vector3, giro: float) -> void: pon(out, area, nombre, p, giro)
	Malecon.reparte(suelta, area)
	Frontera.reparte(suelta, area)
	Explanadas.autos(suelta, area)
	Plazas.reparte(suelta, area)
	Desierto.siembra(out, area)
	return out


## Añade un prop si su punto cae en la celda. El borde pertenece a la celda siguiente.
static func pon(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, nombre: StringName, p: Vector3, giro: float, escala: float = 1.0) -> void:
	if not area.has_point(Vector2(p.x, p.z)):
		return
	var lista: PackedFloat32Array = out.get(nombre, PackedFloat32Array())
	lista.append_array([p.x, p.y, p.z, giro, escala])
	out[nombre] = lista


static func _camellones(out: Dictionary[StringName, PackedFloat32Array], area: Rect2) -> void:
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		var avenida: bool = road[4] == Map.Road.AVENIDA
		if not (avenida or road[4] == Map.Road.INTERESTATAL) or not Map.road_rect(road).intersects(area):
			continue
		for span: PackedFloat32Array in Layout.spans(i):
			var tramo := Layout.body(span) + Vector2(3.0, -3.0)
			_luminarias(out, area, road, tramo)
			if avenida and Map.sector_at(_punto(road, tramo.x).z) != Map.Sector.EL_PASO:
				_palmas(out, area, road, tramo)


static func _punto(road: Array, s: float) -> Vector3:
	var alto := Map.CURB if road[4] == Map.Road.AVENIDA else 0.0
	return Vector3(road[1], alto, s) if road[0] == Map.NS else Vector3(s, alto, road[1])


## Los brazos salen a lo ancho de la vialidad, uno por calzada.
static func _luminarias(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, road: Array, tramo: Vector2) -> void:
	var giro := PI * 0.5 if road[0] == Map.NS else 0.0
	var s := _primero(tramo.x, FASE)
	while s < tramo.y:
		var p := _punto(road, s)
		if not (road[0] == Map.NS and Tranvia.ocupa(p.x, p.z)):
			pon(out, area, &"luminaria_doble", p, giro)
		s += PASO


## Palmas a media distancia entre dos magueyes, cada 22 m y sin pisar una luminaria.
static func _palmas(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, road: Array, tramo: Vector2) -> void:
	var s := tramo.x + 2.0 + MAGUEY * 0.5
	while s < tramo.y:
		if absf(fposmod(s, PASO) - FASE) > 2.5:
			var p := _punto(road, s)
			var azar := Layout.chance(p.x + 1.0, p.z)
			pon(out, area, &"palma", p, azar * TAU, lerpf(0.82, 1.12, azar))
		s += MAGUEY * 2.0


## Primer múltiplo del paso, con su fase, que no queda antes de `desde`.
static func _primero(desde: float, fase: float) -> float:
	return ceilf((desde - fase) / PASO) * PASO + fase


## Un lado de manzana. Los muebles miran al arroyo y se reparten por ranuras de 5 m
## sobre la coordenada de mundo: así dos muebles nunca comparten lugar.
static func _banqueta(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, block: Dictionary, lado: int) -> void:
	var curb: Rect2 = block["curb"]
	var lot: Rect2 = block["lot"]
	var ancho: float = [lot.position.y - curb.position.y, curb.end.y - lot.end.y, lot.position.x - curb.position.x, curb.end.x - lot.end.x][lado]
	# La interestatal no tiene banqueta: ahí la fachada empieza en el acotamiento.
	if ancho < 2.5 or _es_ajeno(curb):
		return
	var a := (curb.position.x if lado < 2 else curb.position.y) + ESQUINA
	var b := (curb.end.x if lado < 2 else curb.end.y) - ESQUINA
	var s := ceilf(a / 5.0) * 5.0
	while s <= b:
		_ranura(out, area, block, lado, s, ancho)
		s += 5.0
	if ancho < 3.2:
		_alto(out, area, block, lado, Vector2(a, b))


static func _es_ajeno(curb: Rect2) -> bool:
	return AJENOS.any(func(r: Rect2) -> bool: return r.has_point(curb.get_center()))


## Punto de la banqueta a `fondo` metros de la guarnición.
static func _en(curb: Rect2, lado: int, s: float, fondo: float) -> Vector3:
	match lado:
		0: return Vector3(s, Map.CURB, curb.position.y + fondo)
		1: return Vector3(s, Map.CURB, curb.end.y - fondo)
		2: return Vector3(curb.position.x + fondo, Map.CURB, s)
	return Vector3(curb.end.x - fondo, Map.CURB, s)


static func _ranura(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, block: Dictionary, lado: int, s: float, ancho: float) -> void:
	const GIROS: Array[float] = [PI, 0.0, -PI * 0.5, PI * 0.5]
	var p := _en(block["curb"], lado, s, ORILLA)
	var azar := Layout.chance(p.x, p.z)
	var fase := roundi(fposmod(s, PASO))
	var avenida := ancho > 3.2
	var mexico: bool = block["sector"] != Map.Sector.EL_PASO
	var giro := GIROS[lado]
	if fase == 20:
		# La avenida ya se alumbra desde el camellón.
		if not avenida or Tranvia.ocupa(p.x, p.z):
			pon(out, area, &"luminaria_calle", p, giro)
	elif fase == 0 and not mexico and lado == 3 and not avenida and p.z > -5200.0:
		pon(out, area, &"poste_us", p, 0.0)
	elif fase == 0 and mexico and lado % 2 == 0:
		pon(out, area, &"poste_cfe", p, giro)
	elif fase == 10 or fase == 30:
		_arbol(out, area, p, azar, mexico)
	elif avenida and roundi(fposmod(s, PARADA)) == 85:
		pon(out, area, &"parada_camion", _en(block["curb"], lado, s, 1.75), giro)
	else:
		_mueble(out, area, _en(block["curb"], lado, s, 1.1), giro, azar, mexico)


static func _arbol(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, p: Vector3, azar: float, mexico: bool) -> void:
	if azar > (0.42 if mexico else 0.5):
		return
	var especie := &"mezquite" if mexico and azar < 0.16 else &"encino_urbano"
	pon(out, area, especie, p, azar * 40.0, lerpf(0.72, 0.98, fposmod(azar * 7.0, 1.0)))


static func _mueble(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, p: Vector3, giro: float, azar: float, mexico: bool) -> void:
	if azar < 0.10:
		# La banca da la espalda al arroyo.
		pon(out, area, &"banca", p, giro + PI)
	elif azar < 0.18:
		pon(out, area, &"bote", p, giro)
	elif azar < (0.195 if mexico else 0.21):
		pon(out, area, &"puesto_periodicos" if mexico else &"buzon", p, giro + PI)
	elif azar < 0.27 and not mexico:
		pon(out, area, &"hidrante_us", p, giro)
	elif azar < 0.62 and not mexico and p.z > Map.Z_JUAREZ - 1300.0:
		pon(out, area, &"parquimetro", p, giro)


## Señal de alto donde una calle local llega a la esquina, a la derecha del que llega y
## de cara a él. En las avenidas manda el semáforo que pone el tráfico.
static func _alto(out: Dictionary[StringName, PackedFloat32Array], area: Rect2, block: Dictionary, lado: int, tramo: Vector2) -> void:
	# Lado del crucero al final del recorrido: N va al este, S al oeste, W al norte, E al sur.
	const CRUCE: Array[int] = [3, 2, 0, 1]
	const GIROS: Array[float] = [-PI * 0.5, PI * 0.5, 0.0, PI]
	var curb: Rect2 = block["curb"]
	var lot: Rect2 = block["lot"]
	var cruce := CRUCE[lado]
	var ancho: float = [lot.position.y - curb.position.y, curb.end.y - lot.end.y, lot.position.x - curb.position.x, curb.end.x - lot.end.x][cruce]
	if ancho < 2.5 or ancho > 3.2:
		return
	var s := tramo.y + 1.5 if lado == 0 or lado == 3 else tramo.x - 1.5
	var nombre := &"senal_stop" if block["sector"] == Map.Sector.EL_PASO else &"senal_alto"
	pon(out, area, nombre, _en(curb, lado, s, 0.75), GIROS[lado])


## Un árbol o un farol por jardinera de los predios abiertos.
static func _jardineras(out: Dictionary[StringName, PackedFloat32Array], area: Rect2) -> void:
	for bed: Rect2 in Open.beds(area):
		var c := bed.get_center()
		var azar := Layout.chance(c.x, c.y)
		var especie := &"farol_colonial" if azar < 0.3 else &"encino_urbano"
		if Open.LOT_X.has_point(c) and azar > 0.65:
			especie = &"palma"
		pon(out, area, especie, Vector3(c.x, Map.CURB + Open.BED_TALL, c.y), azar * TAU, 1.0 if azar < 0.3 else lerpf(0.75, 1.0, azar))


static func _plazas(out: Dictionary[StringName, PackedFloat32Array], area: Rect2) -> void:
	for sitio: StringName in PLAZAS:
		var centro: Vector3 = Map.SITES[sitio][0]
		if not area.grow(130.0).has_point(Vector2(centro.x, centro.z)) or not ResourceLoader.exists(PLAZAS[sitio]):
			continue
		var pieza: GDScript = load(PLAZAS[sitio])
		if pieza == null or not pieza.has_method("anchors"):
			continue
		var anclas: Dictionary = pieza.anchors()
		for clave: StringName in anclas:
			var tramos: PackedFloat32Array = anclas[clave]
			for i: int in range(0, tramos.size(), 3):
				pon(out, area, ANCLAS[clave], centro + Vector3(tramos[i], Map.CURB, tramos[i + 1]), tramos[i + 2])
