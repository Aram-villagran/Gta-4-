extends RefCounted
## Plano del corredor Chihuahua – Ciudad Juárez – El Paso: la única fuente de
## vialidades, sectores, agua y sitios de monumentos. El norte es -Z. Todo el
## piso transitable es plano (y = 0) y toda vialidad corre de norte a sur o de
## este a oeste: el tráfico y la policía giran solo en ángulo recto.

const CELL := 250.0
const COL_MIN := -3
const COL_MAX := 2
const ROW_MIN := -28
const ROW_MAX := 25
const X_LIMIT := 750.0
const Z_NORTH := -7000.0
const Z_SOUTH := 6500.0
const CURB := 0.15

enum Sector { CHIHUAHUA, CARRETERA, JUAREZ, EL_PASO }
const SECTOR_NAMES: Array[String] = ["Chihuahua", "Carretera Federal 45", "Ciudad Juárez", "El Paso, Texas"]
const Z_CHIHUAHUA := 3200.0
const Z_JUAREZ := -2200.0
## Límite internacional: el eje del cauce del Río Bravo.
const Z_BORDER := -4760.0

enum Road { CALLE, AVENIDA, CARRETERA, INTERESTATAL, PUENTE }
## Por clase de vialidad: carriles por sentido, medio camellón, medio arroyo
## (del eje a la guarnición o al fin del acotamiento), banqueta y velocidad m/s.
const LANES: Array[int] = [1, 2, 2, 3, 2]
const MEDIAN: Array[float] = [0.0, 1.5, 3.0, 1.0, 0.25]
const HALF: Array[float] = [5.5, 9.0, 12.5, 14.5, 8.0]
const WALK: Array[float] = [3.0, 3.5, 0.0, 0.0, 2.0]
const SPEED: Array[float] = [11.0, 16.0, 28.0, 28.0, 11.0]
const LANE_WIDTH := 3.5

const NS := 0
const EW := 1
## [eje, coordenada fija, desde, hasta, clase, nombre], desde < hasta siempre.
const ROADS: Array[Array] = [
	# --- Chihuahua: la avenida central se corta en el Centro Histórico (4850..5200)
	[NS, 0.0, 5200.0, 6400.0, Road.AVENIDA, "Av. Independencia"],
	[NS, 0.0, 3455.0, 4850.0, Road.AVENIDA, "Av. Tecnológico"],
	[NS, 0.0, 3200.0, 3345.0, Road.AVENIDA, "Salida a Juárez"],
	[NS, -560.0, 3500.0, 4500.0, Road.CALLE, "Av. Hacienda del Valle"],
	[NS, -560.0, 5500.0, 6400.0, Road.CALLE, "Calle Cerro Coronel"],
	[NS, -420.0, 3500.0, 6400.0, Road.AVENIDA, "Periférico de la Juventud"],
	[NS, -200.0, 3500.0, 6400.0, Road.CALLE, "Calle Aldama"],
	[NS, -100.0, 3290.0, 6400.0, Road.CALLE, "Calle Victoria"],
	[NS, 100.0, 3290.0, 6400.0, Road.CALLE, "Calle Libertad"],
	[NS, 200.0, 3500.0, 6400.0, Road.CALLE, "Calle Ojinaga"],
	[NS, 320.0, 3500.0, 6400.0, Road.CALLE, "Paseo Bolívar"],
	[NS, 440.0, 3500.0, 6400.0, Road.CALLE, "Calle Urquidi"],
	[NS, 560.0, 3500.0, 6400.0, Road.CALLE, "Av. Pacheco"],
	[NS, -55.0, 3345.0, 3455.0, Road.CALLE, "Glorieta"],
	[NS, 55.0, 3345.0, 3455.0, Road.CALLE, "Glorieta"],
	[EW, 3455.0, -55.0, 55.0, Road.CALLE, "Glorieta"],
	[EW, 3345.0, -55.0, 55.0, Road.CALLE, "Glorieta"],
	[EW, 6400.0, -560.0, 560.0, Road.AVENIDA, "Blvd. Fuentes Mares"],
	[EW, 6250.0, -420.0, 560.0, Road.CALLE, "Calle 10a"],
	[EW, 6100.0, -420.0, 560.0, Road.CALLE, "Calle 8a"],
	[EW, 5950.0, -560.0, 560.0, Road.CALLE, "Calle 6a"],
	[EW, 5800.0, -560.0, 560.0, Road.AVENIDA, "Av. Cuauhtémoc"],
	[EW, 5650.0, -200.0, 560.0, Road.CALLE, "Calle 4a"],
	[EW, 5500.0, -560.0, 560.0, Road.CALLE, "Calle Morelos"],
	[EW, 5350.0, -200.0, 560.0, Road.CALLE, "Calle Libertad"],
	[EW, 5200.0, -420.0, 560.0, Road.CALLE, "Calle Doblado"],
	[EW, 5030.0, -420.0, -100.0, Road.CALLE, "Calle Carranza"],
	[EW, 5030.0, 100.0, 560.0, Road.CALLE, "Calle Carranza"],
	[EW, 4850.0, -420.0, 560.0, Road.CALLE, "Calle Allende"],
	[EW, 4700.0, -200.0, 560.0, Road.CALLE, "Calle Jiménez"],
	[EW, 4500.0, -560.0, 560.0, Road.AVENIDA, "Av. Teófilo Borunda"],
	[EW, 4300.0, -560.0, 560.0, Road.CALLE, "Calle Pascual Orozco"],
	[EW, 4100.0, -200.0, 560.0, Road.CALLE, "Calle Deza y Ulloa"],
	[EW, 3900.0, -560.0, 560.0, Road.CALLE, "Calle Nogales"],
	[EW, 3700.0, -200.0, 560.0, Road.CALLE, "Calle Tecnológico"],
	[EW, 3500.0, -560.0, 560.0, Road.AVENIDA, "Av. Homero"],
	[EW, 3290.0, -100.0, 100.0, Road.CALLE, "Calle Sacramento"],
	# --- Carretera Federal 45
	[NS, 0.0, -2200.0, 3200.0, Road.CARRETERA, "Carretera Federal 45"],
	# --- Ciudad Juárez
	[NS, 0.0, -4690.0, -2200.0, Road.AVENIDA, "Av. Juárez"],
	[NS, -420.0, -4450.0, -2500.0, Road.AVENIDA, "Eje Vial Juan Gabriel"],
	[NS, -200.0, -4450.0, -2500.0, Road.CALLE, "Calle Mariscal"],
	[NS, -100.0, -4450.0, -2500.0, Road.CALLE, "Calle Noche Triste"],
	[NS, 100.0, -4450.0, -2500.0, Road.CALLE, "Av. Lerdo"],
	[NS, 200.0, -4690.0, -2500.0, Road.CALLE, "Av. de las Américas"],
	[NS, 320.0, -4450.0, -2500.0, Road.CALLE, "Calle Constitución"],
	[EW, -2500.0, -420.0, 320.0, Road.AVENIDA, "Blvd. Zaragoza"],
	[EW, -2650.0, -200.0, 320.0, Road.CALLE, "Calle Ramón Corona"],
	[EW, -2800.0, -200.0, 320.0, Road.CALLE, "Calle Galeana"],
	[EW, -2950.0, -200.0, 320.0, Road.CALLE, "Calle Mejía"],
	[EW, -3100.0, -420.0, 320.0, Road.AVENIDA, "Av. Vicente Guerrero"],
	[EW, -3250.0, -200.0, 320.0, Road.CALLE, "Calle Abraham González"],
	[EW, -3400.0, -200.0, 320.0, Road.CALLE, "Calle Ugarte"],
	[EW, -3550.0, -200.0, 320.0, Road.CALLE, "Calle La Paz"],
	[EW, -3700.0, -200.0, 320.0, Road.CALLE, "Calle Tlaxcala"],
	[EW, -3850.0, -420.0, 320.0, Road.AVENIDA, "Av. 16 de Septiembre"],
	[EW, -4000.0, -200.0, 320.0, Road.CALLE, "Calle Gardenias"],
	[EW, -4150.0, -200.0, 320.0, Road.CALLE, "Calle Begonias"],
	[EW, -4300.0, -200.0, 320.0, Road.CALLE, "Calle Azucenas"],
	[EW, -4450.0, -420.0, 320.0, Road.AVENIDA, "Blvd. Fronterizo"],
	# --- Puentes internacionales
	[NS, 0.0, -4830.0, -4690.0, Road.PUENTE, "Puente Paso del Norte"],
	[NS, 200.0, -4830.0, -4690.0, Road.PUENTE, "Puente Córdova-Américas"],
	# --- El Paso
	[NS, 0.0, -6900.0, -4830.0, Road.AVENIDA, "El Paso Street"],
	[NS, 200.0, -6700.0, -4830.0, Road.CALLE, "Stanton Street"],
	[NS, -420.0, -6900.0, -5000.0, Road.INTERESTATAL, "Interstate 10"],
	[NS, -200.0, -6100.0, -4880.0, Road.CALLE, "Santa Fe Street"],
	[NS, -100.0, -6100.0, -4880.0, Road.CALLE, "Oregon Street"],
	[NS, 100.0, -6100.0, -5000.0, Road.CALLE, "Mesa Street"],
	[NS, 320.0, -6100.0, -4880.0, Road.CALLE, "Campbell Street"],
	[NS, 450.0, -6100.0, -4880.0, Road.CALLE, "Cotton Street"],
	[NS, 600.0, -6700.0, -4880.0, Road.CALLE, "Piedras Street"],
	[NS, 400.0, -6700.0, -6100.0, Road.CALLE, "Scenic Drive"],
	[NS, -310.0, -6100.0, -5600.0, Road.CALLE, "Durango Street"],
	[NS, -310.0, -5000.0, -4880.0, Road.CALLE, "Durango Street"],
	[NS, -280.0, -6500.0, -6100.0, Road.CALLE, "Porfirio Diaz Street"],
	[NS, -140.0, -6500.0, -6100.0, Road.CALLE, "Prospect Street"],
	[EW, -4880.0, -310.0, -100.0, Road.CALLE, "Border Highway"],
	[EW, -4880.0, 320.0, 600.0, Road.CALLE, "Border Highway"],
	[EW, -5000.0, -420.0, 600.0, Road.AVENIDA, "Paisano Drive"],
	[EW, -5150.0, -200.0, 600.0, Road.CALLE, "Overland Avenue"],
	[EW, -5300.0, -420.0, 600.0, Road.CALLE, "San Antonio Avenue"],
	[EW, -5450.0, -200.0, 600.0, Road.CALLE, "Texas Avenue"],
	[EW, -5600.0, -420.0, 600.0, Road.CALLE, "Mills Avenue"],
	[EW, -5750.0, -310.0, 600.0, Road.CALLE, "Franklin Avenue"],
	[EW, -5900.0, -310.0, 600.0, Road.CALLE, "Missouri Avenue"],
	[EW, -6100.0, -420.0, 600.0, Road.AVENIDA, "Yandell Drive"],
	[EW, -6500.0, -420.0, 600.0, Road.CALLE, "Rim Road"],
	[EW, -6300.0, -280.0, 600.0, Road.CALLE, "Schuster Avenue"],
	[EW, -6700.0, 0.0, 600.0, Road.CALLE, "Alabama Street"],
	[EW, -6900.0, -420.0, 0.0, Road.AVENIDA, "Executive Center Blvd"],
]

## Láminas de agua: rectángulo en planta, nivel de la superficie y del fondo.
const EL_REJON := 0
const RIO_BRAVO := 1
const WATER_RECT: Array[Rect2] = [Rect2(-740.0, 4650.0, 250.0, 600.0), Rect2(-750.0, -4770.0, 1500.0, 20.0)]
const WATER_LEVEL: Array[float] = [-0.9, -5.35]
const WATER_BED: Array[float] = [-6.0, -7.6]
## Cauce completo del río, de corona a corona de los taludes de concreto.
const CHANNEL := Rect2(-750.0, -4830.0, 1500.0, 140.0)

## Sitios únicos: posición del centro en planta y giro. A yaw 0 el frente de
## toda pieza mira a +Z (al sur, que es de donde llega el sol y el jugador).
const SITES := {
	&"puerta_chihuahua": [Vector3(0.0, 0.0, 3400.0), 0.0],
	&"catedral": [Vector3(50.0, 0.0, 5290.0), 0.0],
	&"plaza_armas": [Vector3(50.0, 0.0, 5425.0), 0.0],
	&"palacio_gobierno": [Vector3(0.0, 0.0, 5122.0), 0.0],
	&"plaza_mayor": [Vector3(0.0, 0.0, 4975.0), 0.0],
	&"palacio_municipal": [Vector3(-52.0, 0.0, 5425.0), PI * 0.5],
	&"san_francisco": [Vector3(-150.0, 0.0, 5115.0), PI * 0.5],
	&"quinta_gameros": [Vector3(260.0, 0.0, 5725.0), 0.0],
	&"quinta_luz": [Vector3(260.0, 0.0, 6175.0), 0.0],
	&"acueducto": [Vector3(-310.0, 0.0, 5877.0), 0.0],
	&"palomar": [Vector3(260.0, 0.0, 4398.0), 0.0],
	&"caseta_sacramento": [Vector3(0.0, 0.0, 2000.0), 0.0],
	&"parador": [Vector3(75.0, 0.0, 600.0), -PI * 0.5],
	&"la_x": [Vector3(-310.0, 0.0, -4300.0), 0.0],
	&"aduana_mexico": [Vector3(0.0, 0.0, -4640.0), 0.0],
	&"aduana_cbp": [Vector3(0.0, 0.0, -4890.0), PI],
	&"puente_paso_del_norte": [Vector3(0.0, 0.0, -4760.0), 0.0],
	&"puente_arco": [Vector3(0.0, 0.0, -4749.0), 0.0],
	&"puente_cordova": [Vector3(200.0, 0.0, -4760.0), 0.0],
	&"san_jacinto": [Vector3(50.0, 0.0, -5375.0), 0.0],
	&"plaza_hotel": [Vector3(50.0, 0.0, -5520.0), 0.0],
	&"wells_fargo": [Vector3(-50.0, 0.0, -5520.0), 0.0],
	&"estrella": [Vector3(-60.0, 230.0, -8050.0), 0.0],
	&"ep_teatros": [Vector3(-52.0, 0.0, -5375.0), 0.0],
	&"ep_cortez": [Vector3(123.5, 0.0, -5420.5), -PI * 0.5],
	&"ep_bassett": [Vector3(223.5, 0.0, -5574.5), PI],
	&"ep_condado": [Vector3(260.0, 0.0, -5225.0), 0.0],
	&"ep_chavez": [Vector3(-150.0, 0.0, -5225.0), 0.0],
	&"ep_union_depot": [Vector3(-305.0, 0.0, -5150.0), 0.0],
	&"ep_estadio": [Vector3(-305.0, 0.0, -5450.0), 0.0],
	&"ep_sagrado": [Vector3(-150.0, 0.0, -5077.0), 0.0],
	&"ep_campus": [Vector3(-208.0, 0.0, -6610.0), 0.0],
	&"ep_campus_norte": [Vector3(-208.0, 0.0, -6790.0), 0.0],
	&"ep_mirador": [Vector3(300.0, 0.0, -6600.0), 0.0],
	&"cerro_grande": [Vector3(-1900.0, 0.0, 4700.0), 0.0],
}
## Manzanas o predios que ocupan los monumentos: sin edificios genéricos.
const RESERVED: Array[Rect2] = [
	Rect2(-95.0, 3295.0, 190.0, 196.0), Rect2(-95.0, 4855.0, 190.0, 340.0), Rect2(0.0, 5200.0, 100.0, 300.0),
	Rect2(-95.0, 5360.0, 85.0, 130.0), Rect2(-195.0, 5040.0, 90.0, 150.0),
	Rect2(210.0, 5660.0, 100.0, 130.0), Rect2(210.0, 6110.0, 100.0, 130.0),
	Rect2(-405.0, 5815.0, 195.0, 125.0), Rect2(210.0, 4310.0, 100.0, 175.0),
	Rect2(-750.0, 4600.0, 330.0, 700.0), Rect2(20.0, 520.0, 130.0, 160.0),
	Rect2(-420.0, -4450.0, 220.0, 300.0), Rect2(-60.0, -4690.0, 320.0, 240.0),
	Rect2(-750.0, -4830.0, 1500.0, 140.0), Rect2(-60.0, -5000.0, 320.0, 170.0),
	Rect2(-100.0, -5600.0, 200.0, 300.0),
	Rect2(210.0, -5290.0, 100.0, 130.0), Rect2(-190.0, -5290.0, 80.0, 130.0), Rect2(-400.0, -5290.0, 190.0, 280.0),
	Rect2(-400.0, -5590.0, 190.0, 280.0), Rect2(-190.0, -5140.0, 80.0, 125.0), Rect2(-400.0, -6885.0, 385.0, 370.0),
	Rect2(210.0, -6690.0, 180.0, 180.0), Rect2(-90.0, -5890.0, 75.0, 130.0),
	# La línea: franja de la valla, malecón y parque ribereño.
	Rect2(-750.0, -4880.0, 1500.0, 50.0), Rect2(-750.0, -4690.0, 650.0, 38.0), Rect2(325.0, -4690.0, 425.0, 240.0), Rect2(-750.0, -4655.0, 325.0, 205.0),
]
const SPAWN := Vector3(16.0, 0.3, 5440.0)


static func sector_at(z: float) -> int:
	if z >= Z_CHIHUAHUA:
		return Sector.CHIHUAHUA
	if z >= Z_JUAREZ:
		return Sector.CARRETERA
	return Sector.JUAREZ if z >= Z_BORDER else Sector.EL_PASO


static func cell_at(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(floori(x / CELL), COL_MIN, COL_MAX),
		clampi(floori(z / CELL), ROW_MIN, ROW_MAX))


static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(cell.x * CELL, cell.y * CELL, CELL, CELL)


## Distancia del eje al centro de un carril (0 = el pegado al camellón).
static func lane_offset(road_class: int, lane: int) -> float:
	return MEDIAN[road_class] + LANE_WIDTH * (float(lane) + 0.5)


## Rectángulo del arroyo vehicular, sin banquetas.
static func road_rect(road: Array, extra: float = 0.0) -> Rect2:
	var half: float = HALF[road[4]] + extra
	if road[0] == NS:
		return Rect2(road[1] - half, road[2], half * 2.0, road[3] - road[2])
	return Rect2(road[2], road[1] - half, road[3] - road[2], half * 2.0)


## Volumen de agua bajo un punto en planta, o -1 si es tierra firme.
static func water_at(x: float, z: float, margin: float = 0.0) -> int:
	for i in WATER_RECT.size():
		if WATER_RECT[i].grow(margin).has_point(Vector2(x, z)):
			return i
	return -1
