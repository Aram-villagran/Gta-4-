extends RefCounted
## Viste a cualquier personaje sobre el cuerpo de Quaternius, que de fábrica solo
## trae ropa interior pintada: peatones, protagonista y policías.
##
## Cada conjunto es UNA malla con UN material (una llamada de dibujo); los colores
## van por instancia. Se corta de la propia malla del cuerpo, comparte skin y
## esqueleto y por eso sigue animaciones y ragdolls. La piel tapada se quita de
## la malla del cuerpo: no puede atravesar la tela. Mallas en caché por silueta.

const Malla := preload("res://scripts/visual/ropa/ropa_malla.gd")
const Patrones := preload("res://scripts/visual/ropa/ropa_patrones.gd")
const Part := Patrones.Part
const Hair := Patrones.Hair
const CLOTH_SHADER := preload("res://scripts/visual/ropa/ropa.gdshader")

const NODE_NAME := &"StreetClothes"
## Conjuntos de la calle; la semilla elige uno.
const CIVIL: Array[StringName] = [&"camiseta", &"camisa", &"chamarra"]
const PLAYER := &"protagonista"
## Uniformes por país. police_officer.gd elige con su parámetro `country`.
const POLICE := {&"mx": &"policia_mx", &"tx": &"policia_tx"}
## Colores propios de cada conjunto fijo (los civiles salen de TONES).
const LOOKS := {
	&"protagonista": {"c_top": Color(0.135, 0.15, 0.13), "c_inner": Color(0.66, 0.64, 0.6),
		"c_pants": Color(0.12, 0.17, 0.27), "c_shoes": Color(0.42, 0.2, 0.13),
		"c_hair": Color(0.075, 0.05, 0.035), "c_extra": Color(0.2, 0.13, 0.08)},
	&"policia_mx": {"c_top": Color(0.075, 0.1, 0.18), "c_inner": Color(0.05, 0.05, 0.06),
		"c_pants": Color(0.06, 0.075, 0.13), "c_shoes": Color(0.035, 0.034, 0.035),
		"c_hair": Color(0.05, 0.04, 0.035), "c_extra": Color(0.07, 0.085, 0.13)},
	&"policia_tx": {"c_top": Color(0.62, 0.52, 0.36), "c_inner": Color(0.85, 0.84, 0.8),
		"c_pants": Color(0.25, 0.19, 0.13), "c_shoes": Color(0.14, 0.08, 0.05),
		"c_hair": Color(0.16, 0.1, 0.06), "c_extra": Color(0.7, 0.62, 0.48)},
}
## Tonos por zona; la semilla del NPC elige uno de cada fila.
const TONES := {
	"c_top": [Color(0.5, 0.48, 0.44), Color(0.16, 0.3, 0.42), Color(0.45, 0.13, 0.12),
		Color(0.2, 0.33, 0.22), Color(0.62, 0.43, 0.15), Color(0.12, 0.12, 0.14),
		Color(0.36, 0.25, 0.17), Color(0.3, 0.2, 0.34)],
	"c_inner": [Color(0.7, 0.69, 0.66), Color(0.1, 0.1, 0.11), Color(0.45, 0.42, 0.4)],
	"c_pants": [Color(0.11, 0.16, 0.27), Color(0.09, 0.09, 0.1), Color(0.4, 0.33, 0.23),
		Color(0.23, 0.31, 0.42)],
	"c_shoes": [Color(0.07, 0.065, 0.065), Color(0.66, 0.65, 0.62), Color(0.26, 0.15, 0.09),
		Color(0.15, 0.2, 0.33)],
	"c_hair": [Color(0.05, 0.04, 0.035), Color(0.12, 0.075, 0.045), Color(0.34, 0.33, 0.32),
		Color(0.24, 0.13, 0.07)],
	"c_extra": [Color(0.6, 0.52, 0.4), Color(0.12, 0.09, 0.07), Color(0.3, 0.2, 0.13)],
}
## Rótulo "POLICÍA" del chaleco, punto a punto: ni fuentes ni archivos.
const SIGN: Array[String] = [
	".......................#......",
	"..............................",
	".###...##..#....#..###.#..##..",
	".#..#.#..#.#....#.#....#.#..#.",
	".###..#..#.#....#.#....#.####.",
	".#....#..#.#....#.#....#.#..#.",
	".#.....##..####.#..###.#.#..#.",
]

static var _garments := {}  # "malla:conjunto" -> [ArrayMesh ropa, ArrayMesh piel visible]
static var _workshops := {}  # nombre de la malla -> [Malla, cuerpo entero]
static var _material: ShaderMaterial = null


## Viste un modelo civil (peatón o ragdoll). La misma semilla, la misma ropa.
static func dress(model: Node3D, seed_id: int) -> void:
	var clothes := _wear(model, CIVIL[_pick(seed_id, 0, CIVIL.size())])
	if clothes == null:
		return
	var zone := 1
	for slot: String in TONES:
		var tones: Array = TONES[slot]
		clothes.set_instance_shader_parameter(slot, tones[_pick(seed_id, zone, tones.size())])
		zone += 1


## Viste con un conjunto fijo de LOOKS: protagonista o policía.
static func dress_as(model: Node3D, outfit: StringName) -> void:
	var clothes := _wear(model, outfit)
	if clothes == null:
		return
	for slot: String in LOOKS[outfit]:
		clothes.set_instance_shader_parameter(slot, LOOKS[outfit][slot])


static func _pick(seed_id: int, zone: int, count: int) -> int:
	return posmod(hash(seed_id * 31 + zone), count)


## Cuelga la prenda del esqueleto y deja en el cuerpo solo la piel visible.
static func _wear(model: Node3D, outfit: StringName) -> MeshInstance3D:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.has_node(NodePath(NODE_NAME)):
		return null
	var body := _body_of(skeleton)
	if body == null:
		return null
	var pair := _garment_for(body, outfit)
	var clothes := MeshInstance3D.new()
	clothes.name = NODE_NAME
	clothes.mesh = pair[0]
	clothes.skin = body.skin
	clothes.material_override = _cloth()
	body.mesh = pair[1]
	skeleton.add_child(clothes)
	clothes.skeleton = NodePath("..")
	return clothes


## Malla más alta del esqueleto: el cuerpo (las otras son ojos y cejas).
static func _body_of(skeleton: Skeleton3D) -> MeshInstance3D:
	var best: MeshInstance3D = null
	for node in skeleton.get_children():
		var mesh_node := node as MeshInstance3D
		if mesh_node != null and mesh_node.skin != null and mesh_node.name != NODE_NAME and (best == null
				or mesh_node.get_aabb().size.y > best.get_aabb().size.y):
			best = mesh_node
	return best


static func _garment_for(body: MeshInstance3D, outfit: StringName) -> Array:
	var key := "%s:%s" % [body.name, outfit]
	if not _garments.has(key):
		var female := String(body.name).containsn("female")
		if not _workshops.has(body.name):
			_workshops[body.name] = [Malla.new(body.mesh.surface_get_arrays(0), body.skin), body.mesh]
		var cloth: Malla = _workshops[body.name][0]
		_cut(Patrones.new(cloth, female), outfit, female)
		_garments[key] = [cloth.commit(), _bare(cloth, _workshops[body.name][1], outfit)]
	return _garments[key]


## Piezas de cada conjunto.
static func _cut(p: Patrones, outfit: StringName, female: bool) -> void:
	p.shoes()
	p.pants(0.004 if female else 0.01)
	match outfit:
		&"camiseta":
			p.top(Part.TEE, Patrones.SHORT_SLEEVE, 0.925, 0.022, 0.012)
			p.hair(Hair.TAIL if female else Hair.SHORT, 0.016)
		&"camisa":
			p.top(Part.SHIRT, Patrones.LONG_SLEEVE, 0.905, 0.022, 0.01)
			p.collar(Part.SHIRT, 0.036, 0.016, 0.12)
			p.hair(Hair.BUN if female else Hair.SHORT, 0.004)
			if not female:
				p.cowboy_hat()
		&"chamarra", &"protagonista":
			p.inner()
			p.top(Part.JACKET, Patrones.LONG_SLEEVE, 0.905, 0.03, 0.022)
			p.collar(Part.JACKET, 0.048, 0.012, 0.75)
			p.hair(Hair.LONG if female else Hair.SHORT, 0.018)
		_:
			_uniform(p, outfit)


static func _uniform(p: Patrones, outfit: StringName) -> void:
	p.top(Part.UNIFORM, Patrones.LONG_SLEEVE, 0.98, 0.022, 0.01)
	p.collar(Part.UNIFORM, 0.036, 0.016, 0.12)
	p.hair(Hair.SHORT, 0.002)
	p.duty_belt()
	if outfit == POLICE[&"mx"]:
		p.vest()
		p.cap()
	else:
		p.cowboy_hat()


## Quita del cuerpo lo que la ropa tapa, con un margen por dentro del borde.
static func _bare(cloth: Malla, source: Mesh, outfit: StringName) -> ArrayMesh:
	var sleeve := Patrones.SHORT_SLEEVE if outfit == CIVIL[0] else Patrones.LONG_SLEEVE
	var visible := PackedByteArray()
	for point: Vector3 in source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p := cloth.fitted(point)
		var above := absf(p.x) < 0.13 and p.y > Patrones.neckline(p) - 0.012
		visible.append(1 if above or absf(p.x) > sleeve - 0.035 else 0)
	return Malla.bare_skin(source, visible)


static func _cloth() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = CLOTH_SHADER
		_material.set_shader_parameter("letrero", _sign())
	return _material


static func _sign() -> ImageTexture:
	var wide := SIGN[0].length()
	var image := Image.create_empty(wide, SIGN.size(), false, Image.FORMAT_R8)
	for y in SIGN.size():
		for x in wide:
			if SIGN[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE)
	image.resize(wide * 8, SIGN.size() * 8, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
