extends RefCounted
## Nombre de cada prop y el archivo que lo dibuja. `prop_layout.gd` coloca por nombre y
## el horneado pide aquí la malla que repite.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Luminarias := preload("res://scripts/corridor/props/luminarias.gd")
const Arboles := preload("res://scripts/corridor/props/arboles.gd")
const Plantas := preload("res://scripts/corridor/props/plantas.gd")
const Mobiliario := preload("res://scripts/corridor/props/mobiliario.gd")
const Urbano := preload("res://scripts/corridor/props/urbano.gd")
const Frontera := preload("res://scripts/corridor/props/frontera_props.gd")

const PROPS: Dictionary[StringName, GDScript] = {
	&"farol_colonial": Luminarias, &"luminaria_doble": Luminarias, &"luminaria_calle": Luminarias, &"semaforo": Luminarias,
	&"palma": Arboles, &"mezquite": Arboles, &"encino_urbano": Arboles,
	&"ocotillo": Plantas, &"nopal": Plantas, &"yuca": Plantas, &"gobernadora": Plantas,
	&"banca": Mobiliario, &"bote": Mobiliario, &"buzon": Mobiliario, &"puesto_periodicos": Mobiliario, &"parada_camion": Mobiliario,
	&"poste_cfe": Urbano, &"senal_alto": Urbano, &"senal_stop": Urbano, &"hidrante_us": Urbano, &"barda_cruz": Urbano,
	&"valla_tramo": Frontera, &"torre_luz": Frontera, &"poste_us": Frontera, &"parquimetro": Frontera, &"carrizo": Frontera,
	&"auto_sedan": Frontera, &"auto_camioneta": Frontera, &"auto_van": Frontera,
}


## Dibuja el prop `nombre` en la fragua, en el marco vigente.
static func build(forge: Forge, nombre: StringName, lod: int) -> void:
	PROPS[nombre].call(nombre, forge, lod)
