class_name NpcAppearance
extends RefCounted
## Variedad paramétrica de peatones a partir de una semilla entera (`seed_id`):
## altura, complexión, silueta (modelo masculino o femenino) y colores de piel,
## ropa y pelo. Todo es determinista: la misma semilla da siempre el mismo NPC.
##
## Los materiales salen de pools estáticos de StandardMaterial3D compartidos por
## todos los peatones: un material por combinación (fuente, piel, ropa) o
## (fuente, pelo), creado la primera vez que se pide. Un NPC nuevo no crea nada.
##
## El cuerpo de Quaternius es una única superficie texturizada (piel y ropa en la
## misma textura), así que la ropa se recolorea con el canal de detalle de
## StandardMaterial3D: una máscara de tela calculada una vez por modelo a partir
## de su textura y una muestra de color por tono de ropa.
##
## Escala visual: altura en Y y complexión en X/Z sobre el Model del rig,
## reanclado para que los pies sigan en la base de la cápsula (y = FOOT_Y). La
## cápsula de colisión no cambia: es un recurso compartido de la escena.

const CityConfig := preload("res://scripts/world/city_config.gd")
const NpcVariety := preload("res://scripts/world/npc_variety_solver.gd")

const HEIGHT_MIN := 0.93
const HEIGHT_MAX := 1.07
const BUILD_MIN := 0.88
const BUILD_MAX := 1.14
## Mismo reparto que tenía el rig: el 40 % de las semillas son femeninas.
const FEMALE_PERCENT := 40
## Base de la cápsula del peatón (1,8 m centrada en el origen del cuerpo).
const FOOT_Y := -0.9
## Parte del ensanche de barrio (torso y piernas) que pasa a la complexión: la
## mitad deja el rango de build dominante y no desordena a los más anchos.
const GIRTH_SHARE := 0.5
## De NpcVarietySolver.solve_walk_speed() a m/s de juego: el COMMUTER medio (1,65)
## camina a los 2,2 m/s nominales del peatón.
const PACE_SCALE := 2.2 / 1.65
## Resolución de la máscara de tela: basta para bordes limpios en 1024 px.
const MASK_SIZE := 256

## Multiplicadores sobre la textura de piel (de clara a oscura).
const SKIN: Array[Color] = [
	Color(1.08, 1.0, 0.97), Color(1.0, 0.9, 0.84), Color(0.9, 0.76, 0.66),
	Color(0.76, 0.6, 0.5), Color(0.6, 0.45, 0.36), Color(0.44, 0.32, 0.26),
]
## Tonos de ropa (sRGB), mezclados sobre la zona de tela de la textura.
const CLOTH: Array[Color] = [
	Color(0.12, 0.16, 0.32), Color(0.46, 0.09, 0.09), Color(0.26, 0.31, 0.16),
	Color(0.36, 0.36, 0.38), Color(0.07, 0.07, 0.08), Color(0.2, 0.31, 0.46),
	Color(0.56, 0.42, 0.12), Color(0.31, 0.13, 0.31),
]
## Multiplicadores sobre la textura de pelo (cejas).
const HAIR: Array[Color] = [
	Color(0.22, 0.19, 0.17), Color(0.5, 0.36, 0.25), Color(1.2, 1.05, 0.72),
	Color(0.9, 0.45, 0.24), Color(0.85, 0.85, 0.86),
]

## Canales independientes del hash para cada rasgo.
enum { CH_HEIGHT_A, CH_HEIGHT_B, CH_BUILD_A, CH_BUILD_B, CH_SKIN, CH_CLOTH, CH_HAIR }

static var _bodies := {}    # "fuente:piel:ropa" -> StandardMaterial3D
static var _hairs := {}     # "fuente:pelo" -> StandardMaterial3D
static var _masks := {}     # id de la fuente -> Texture2D (null si no hay imagen)
static var _swatches: Array[Texture2D] = []
## Materiales creados desde el arranque: solo sube al estrenar una combinación.
static var created := 0


## Semilla del NPC: la fijada en su meta `npc_seed` o, si no hay, el hash de su
## posición redondeada (la convención previa del rig) que se guarda para siempre.
static func seed_of(node: Node) -> int:
	if node == null:
		return 0
	if node.has_meta(&"npc_seed"):
		return int(node.get_meta(&"npc_seed"))
	var anchor := (node as Node3D).global_position if node is Node3D else Vector3.ZERO
	var seed_id := str(anchor.round()).hash()
	node.set_meta(&"npc_seed", seed_id)
	return seed_id


static func is_female(seed_id: int) -> bool:
	return posmod(seed_id, 100) < FEMALE_PERCENT


## Número en [0, 1) puro a partir de la semilla y un canal.
static func _unit(seed_id: int, channel: int) -> float:
	return float(hash(seed_id * 7919 + channel * 104729) % 65536) / 65536.0


## Rasgos de una semilla. La media de dos uniformes concentra a la mayoría cerca
## del centro y deja los extremos para pocos, como en una calle real.
static func roll(seed_id: int) -> Dictionary:
	var h := (_unit(seed_id, CH_HEIGHT_A) + _unit(seed_id, CH_HEIGHT_B)) * 0.5
	var b := (_unit(seed_id, CH_BUILD_A) + _unit(seed_id, CH_BUILD_B)) * 0.5
	return {
		"height": lerpf(HEIGHT_MIN, HEIGHT_MAX, h),
		"build": lerpf(BUILD_MIN, BUILD_MAX, b),
		"female": is_female(seed_id),
		"skin": int(_unit(seed_id, CH_SKIN) * SKIN.size()),
		"cloth": int(_unit(seed_id, CH_CLOTH) * CLOTH.size()),
		"hair": int(_unit(seed_id, CH_HAIR) * HAIR.size()),
	}


## Aplica la apariencia al peatón ya montado (su Visual construyó el Model en su
## _ready). Deja en metas lo que necesita el ragdoll: sexo y [altura, complexión].
static func apply(ped: Node3D) -> void:
	if ped == null or ped.has_meta(&"npc_body"):
		return
	var visual := ped.get_node_or_null(^"Visual") as Node3D
	var model := visual.get_node_or_null(^"Model") as Node3D if visual != null else null
	if model == null:
		return
	var seed_id := seed_of(ped)
	var traits := roll(seed_id)
	var height: float = traits["height"]
	var build: float = traits["build"] * _district_variety(ped, visual, seed_id, traits)
	# _fit_model dejó los pies en FOOT_Y con escala uniforme: se escala desde ahí.
	var factor := model.scale.y
	model.position.y = (model.position.y - FOOT_Y) * height + FOOT_Y
	model.scale = Vector3(factor * build, factor * height, factor * build)
	ped.set_meta(&"npc_female", 1 if traits["female"] else 0)
	ped.set_meta(&"npc_body", Vector2(height, build))
	var body := dress(model, traits)
	if body != null:
		visual.set(&"_body_material", body)


## Variedad de barrio (NpcVarietySolver), calculada una vez al vestir: fija la
## ropa en la paleta del barrio (meta `npc_cloth`, que también usa el ragdoll),
## deja la cadencia de paso en el rig y devuelve el factor de complexión.
## El modelo es una sola malla: torso y piernas se promedian en un único
## ensanche XZ, del que solo cuenta GIRTH_SHARE para no tapar la complexión.
static func _district_variety(ped: Node3D, visual: Node3D, seed_id: int,
		traits: Dictionary) -> float:
	var district := CityConfig.neighborhood_at(ped.global_position)
	ped.set_meta(&"npc_district", district)
	_district_role(ped, seed_id, district)
	var tones: int = CLOTH.size() / NpcVariety.PALETTE_SLOTS
	var cloth: int = NpcVariety.palette_slot(seed_id, district) * tones \
		+ posmod(int(traits["cloth"]), tones)
	traits["cloth"] = cloth
	ped.set_meta(&"npc_cloth", cloth)
	visual.set(&"_stride", NpcVariety.stride_scale(seed_id, district))
	var girth: float = (NpcVariety.torso_scale_xz(seed_id, district)
		+ NpcVariety.leg_scale_xz(seed_id)) * 0.5
	return lerpf(1.0, girth, GIRTH_SHARE)


## Oficio del NPC según el nivel de su barrio (meta `npc_role`) y el paso que le
## toca. Los figurantes sin `_walk_speed` solo guardan el oficio.
static func _district_role(ped: Node3D, seed_id: int, district: StringName) -> void:
	var level := NpcVariety.Economy.level_of(NpcVariety.district_id(district))
	var role := NpcVariety.solve_role(CityConfig.SEED, seed_id, level)
	ped.set_meta(&"npc_role", role)
	ped.set(&"_walk_speed", PACE_SCALE * NpcVariety.solve_walk_speed(CityConfig.SEED, seed_id, role))


## Peatón reciclado en otro barrio: misma persona (altura, piel y pelo), con la
## ropa, complexión, cadencia y oficio de donde aparece.
static func refresh_district(ped: Node3D) -> void:
	if ped == null or not ped.has_meta(&"npc_body") \
			or ped.get_meta(&"npc_district") == CityConfig.neighborhood_at(ped.global_position):
		return
	var visual := ped.get_node(^"Visual") as Node3D
	var model := visual.get_node(^"Model") as Node3D
	var seed_id := seed_of(ped)
	var traits := roll(seed_id)
	var height: float = traits["height"]
	var build: float = traits["build"] * _district_variety(ped, visual, seed_id, traits)
	var girth := model.scale.y / height * build
	model.scale = Vector3(girth, model.scale.y, girth)
	ped.set_meta(&"npc_body", Vector2(height, build))
	var body := dress(model, traits)
	if body != null:
		visual.set(&"_body_material", body)


## Viste un modelo con los materiales del pool y devuelve el del cuerpo.
static func dress(model: Node3D, traits: Dictionary) -> Material:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	var largest: MeshInstance3D = null
	var volume := -1.0
	for node in meshes:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		var size := mesh_node.get_aabb().size
		if size.x * size.y * size.z > volume:
			volume = size.x * size.y * size.z
			largest = mesh_node
	var body: Material = null
	for node in meshes:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for surface in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var pooled: Material = null
			if source.resource_name.begins_with("MI_Hair"):
				pooled = _hair_for(source, traits["hair"])
			elif mesh_node == largest:
				pooled = _body_for(source, traits["skin"], traits["cloth"])
				body = pooled if body == null else body
			if pooled != null:
				mesh_node.set_surface_override_material(surface, pooled)
	return body


## Viste el ragdoll recién creado con los mismos materiales del peatón.
static func dress_ragdoll(ped: Node, ragdoll: Node3D) -> void:
	if ped == null or ragdoll == null or not ped.has_meta(&"npc_body"):
		return
	var model := ragdoll.get_node_or_null(^"Model") as Node3D
	if model != null:
		var traits := roll(seed_of(ped))
		traits["cloth"] = int(ped.get_meta(&"npc_cloth", traits["cloth"]))
		dress(model, traits)


static func is_pooled(material: Material) -> bool:
	return material != null and material.has_meta(&"npc_pool")


static func pool_size() -> int:
	return _bodies.size() + _hairs.size()


static func _body_for(source: StandardMaterial3D, skin: int, cloth: int) -> Material:
	var key := "%d:%d:%d" % [source.get_instance_id(), skin, cloth]
	var material: StandardMaterial3D = _bodies.get(key)
	if material != null:
		return material
	material = source.duplicate() as StandardMaterial3D
	material.albedo_color = source.albedo_color * SKIN[skin]
	var mask := _mask_for(source)
	if mask != null:
		material.detail_enabled = true
		material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		material.detail_mask = mask
		material.detail_albedo = _swatch(cloth)
		# La misma normal que la base: la tela conserva sus pliegues.
		material.detail_normal = source.normal_texture
	_pool(material, key)
	_bodies[key] = material
	return material


static func _hair_for(source: StandardMaterial3D, hair: int) -> Material:
	var key := "%d:%d" % [source.get_instance_id(), hair]
	var material: StandardMaterial3D = _hairs.get(key)
	if material != null:
		return material
	material = source.duplicate() as StandardMaterial3D
	material.albedo_color = source.albedo_color * HAIR[hair]
	_pool(material, key)
	_hairs[key] = material
	return material


static func _pool(material: Material, key: String) -> void:
	material.resource_name = "npc_" + key
	material.set_meta(&"npc_pool", key)
	created += 1


## Máscara de tela de una textura de cuerpo: gris oscuro poco saturado (la ropa)
## frente a la piel, clara y anaranjada. Se calcula una sola vez por fuente.
static func _mask_for(source: StandardMaterial3D) -> Texture2D:
	var id := source.get_instance_id()
	if _masks.has(id):
		return _masks[id]
	var mask: Texture2D = null
	var image: Image = source.albedo_texture.get_image() if source.albedo_texture != null else null
	if image != null and not image.is_empty():
		image = image.duplicate() as Image
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(MASK_SIZE, MASK_SIZE, Image.INTERPOLATE_BILINEAR)
		var out := Image.create_empty(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_L8)
		for y in MASK_SIZE:
			for x in MASK_SIZE:
				var c := image.get_pixel(x, y)
				var w := clampf((0.24 - c.s) / 0.08, 0.0, 1.0) * clampf((0.52 - c.v) / 0.1, 0.0, 1.0)
				out.set_pixel(x, y, Color(w, w, w))
		mask = ImageTexture.create_from_image(out)
	_masks[id] = mask
	return mask


static func _swatch(index: int) -> Texture2D:
	if _swatches.is_empty():
		for color in CLOTH:
			var image := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
			image.fill(color)
			_swatches.append(ImageTexture.create_from_image(image))
	return _swatches[index]
