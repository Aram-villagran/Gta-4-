extends RefCounted
## Nombres inventados de los comercios de cada barrio y sus letras luminosas. Una
## malla por nombre, compartida por todos los rótulos que lo repiten, y un material
## por barrio registrado en el ciclo solar. Las mallas se generan al arrancar: hacerlo
## al levantar una manzana se comería el presupuesto del streaming.

const ShopMaterials := preload("res://scripts/world/shop_materials.gd")

## Giro y nombre, uno por renglón del rótulo.
const NAMES := {
	&"centro": ["PAPELERÍA\nEl Pizarrón", "ZAPATERÍA\nPaso Firme", "ÓPTICA\nBuena Vista",
		"MERCERÍA\nEl Carretito", "CAFÉ\nLa Sobremesa", "RELOJERÍA\nLa Puntual",
		"TELAS\nLa Madeja", "FOTO ESTUDIO\nSonría"],
	&"residencial": ["TORTILLERÍA\nEl Comalito", "ABARROTES\nLa Esquinita",
		"PANADERÍA\nLa Concha", "ESTÉTICA\nLos Rizos", "FARMACIA\nLa Colonia",
		"CARNICERÍA\nEl Buen Corte", "TLAPALERÍA\nEl Clavito", "LAVANDERÍA\nEspumita"],
	&"industrial": ["TALLER\nEl Pistón", "REFACCIONARIA\nLa Biela", "LLANTERA\nEl Birlo",
		"HOJALATERÍA\nLa Cuarteadura", "MOFLES\nEl Ronquido", "TORNO\nLa Rosca",
		"ELÉCTRICO\nLa Marcha", "FRENOS\nEl Patinazo"],
	&"puerto": ["MARISCOS\nLa Panga", "COCTELERÍA\nEl Caracol", "HIELO\nEl Témpano",
		"PESCADERÍA\nLa Red", "ANZUELOS\nEl Nudo", "FONDA\nLa Marea",
		"MOTORES\nFuera de Borda", "OSTIONERÍA\nLa Concha Azul"],
}
const INKS := {
	&"centro": Color(1.0, 0.86, 0.58), &"residencial": Color(1.0, 0.96, 0.84),
	&"industrial": Color(1.0, 0.90, 0.42), &"puerto": Color(0.80, 0.97, 1.0)}
## Más lejos no se leen.
const VISIBLE_RANGE := 90.0
## Medio desplazamiento (m) entre los dos trazos de cada letra.
const STROKE := Vector3(0.011, 0.007, 0.0)

static var _meshes: Dictionary = {}


## Genera las letras de los cuatro barrios una sola vez.
static func warm_up() -> void:
	for zone: StringName in NAMES:
		if _meshes.has(zone):
			continue
		var ink := ShopMaterials.glow(INKS[zone])
		var meshes: Array[Mesh] = []
		for text: String in NAMES[zone]:
			meshes.append(_make_mesh(text, ink))
		_meshes[zone] = meshes


## Letras del comercio `index`: índices seguidos dan nombres distintos.
static func letters(zone: StringName, index: int) -> MeshInstance3D:
	warm_up()
	var meshes: Array = _meshes[zone]
	var node := MeshInstance3D.new()
	node.name = "Letters"
	node.mesh = meshes[index % meshes.size()]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = VISIBLE_RANGE
	return node


## Se copia a una ArrayMesh porque un TextMesh se regenera entero (0,17 ms) cada vez que
## entra en el árbol un nodo que lo usa. La copia va a doble trazo: el engrosado de
## FontVariation deja sin malla las letras de contorno cruzado (la A, la Q).
static func _make_mesh(text: String, ink: Material) -> ArrayMesh:
	var source := TextMesh.new()
	source.text = text
	source.font = ThemeDB.fallback_font
	source.font_size = 32
	source.pixel_size = 0.011
	source.line_spacing = -10.0
	source.depth = 0.0
	source.curve_step = 2.0
	var tool := SurfaceTool.new()
	tool.append_from(source, 0, Transform3D(Basis(), STROKE))
	tool.append_from(source, 0, Transform3D(Basis(), -STROKE))
	tool.set_material(ink)
	return tool.commit()
