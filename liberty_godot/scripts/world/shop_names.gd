extends RefCounted
## Nombres inventados de los comercios de cada barrio y sus letras luminosas. Una lámina
## por barrio con sus ocho nombres y un solo material registrado en el ciclo solar. Las
## letras van en textura con mipmaps, no en malla: a 15 m un trazo de 2 cm ocupa menos de
## un píxel y se rompe. Se generan al arrancar: hacerlo al levantar una manzana se comería
## el presupuesto del streaming.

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
## Más lejos el nombre es un borrón de pocos píxeles.
const VISIBLE_RANGE := 90.0
## Hueco de cada nombre en la lámina (px) y lo que mide en el rótulo (m).
const CELL := Vector2i(512, 120)
const QUAD := Vector2(3.4, 0.8)
const FONT_SIZE := 54
## Línea base del giro y del nombre dentro del hueco (px).
const BASELINES: Array[int] = [57, 106]
const BOLD := 0.6

static var _meshes: Dictionary = {}


## Genera las letras de los cuatro barrios una sola vez.
static func warm_up() -> void:
	for zone: StringName in NAMES:
		if _meshes.has(zone):
			continue
		var ink := ShopMaterials.glow(INKS[zone])
		ink.albedo_texture = _make_sheet(NAMES[zone])
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var meshes: Array[Mesh] = []
		for i in NAMES[zone].size():
			meshes.append(_make_mesh(i, NAMES[zone].size(), ink))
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


## Los nombres de un barrio, uno debajo de otro, en blanco sobre transparente.
static func _make_sheet(names: Array) -> ImageTexture:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = BOLD
	var sheet := Image.create(CELL.x, CELL.y * names.size(), false, Image.FORMAT_LA8)
	sheet.fill(Color(1.0, 1.0, 1.0, 0.0))
	for i in names.size():
		var lines: PackedStringArray = names[i].split("\n")
		for j in lines.size():
			_write(sheet, lines[j], font, Vector2(CELL.x * 0.5, CELL.y * i + BASELINES[j]))
	sheet.generate_mipmaps()
	return ImageTexture.create_from_image(sheet)


## Copia un renglón centrado en `pen` glifo a glifo desde la caché de la fuente: así
## no hace falta un SubViewport, que en headless no dibuja.
static func _write(sheet: Image, text: String, font: Font, pen: Vector2) -> void:
	var server := TextServerManager.get_primary_interface()
	var line := TextLine.new()
	line.add_string(text, font, FONT_SIZE)
	pen.x -= line.get_size().x * 0.5
	for glyph in server.shaped_text_get_glyphs(line.get_rid()):
		var rid: RID = glyph["font_rid"]
		var size := Vector2i(glyph["font_size"], 0)
		var page := server.font_get_glyph_texture_idx(rid, size, glyph["index"])
		if page >= 0:
			sheet.blend_rect(server.font_get_texture_image(rid, size, page),
				Rect2i(server.font_get_glyph_uv_rect(rid, size, glyph["index"])),
				Vector2i(pen + server.font_get_glyph_offset(rid, size, glyph["index"])))
		pen.x += glyph["advance"]


## Plano mirando a +Z con el hueco `index` de la lámina.
static func _make_mesh(index: int, count: int, ink: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(ink)
	tool.set_normal(Vector3.BACK)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1),
			Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		tool.set_uv(Vector2(corner.x, (index + corner.y) / count))
		tool.add_vertex(Vector3((corner.x - 0.5) * QUAD.x, (0.5 - corner.y) * QUAD.y, 0.0))
	return tool.commit()
