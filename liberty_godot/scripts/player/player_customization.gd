extends Node
## Personalización de aspecto del jugador sobre el rig visual de Quaternius.
##
## Mallas del rig: el cuerpo (piel), "Eyebrows" (cejas, con su textura de pelo
## neutra), "Eyes" y "StreetClothes", la ropa y el cabello de
## npc_street_clothes.gd. La ropa se colorea por instancia, sin tocar su material.
##
## Piel y cejas reciben un StandardMaterial3D propio (duplicado del que trae el
## rig) por material_override y se guarda el override anterior para restaurar.

const StreetClothes := preload("res://scripts/pedestrian/npc_street_clothes.gd")

const BODY := "cuerpo"
const HAIR := "pelo"
const EYES := "ojos"
const CLOTHES := "prendas"

## Multiplicadores sobre la piel del atlas, que ya parte de un tono tostado.
const SKIN_TONES: Array[Color] = [
	Color(1.0, 1.0, 1.0),
	Color(1.28, 1.4, 1.44),
	Color(1.1, 1.12, 1.06),
	Color(1.16, 1.0, 0.88),
	Color(0.92, 0.76, 0.66),
	Color(0.68, 0.52, 0.45),
	Color(0.46, 0.35, 0.31),
]
## La textura de cejas es gris neutro, pensada para teñirse.
const HAIR_TONES: Array[Color] = [
	Color(1.0, 1.0, 1.0),
	Color(0.18, 0.17, 0.16),
	Color(0.42, 0.3, 0.2),
	Color(0.52, 0.28, 0.16),
	Color(0.78, 0.66, 0.44),
	Color(0.46, 0.47, 0.5),
]
const OUTFIT_TONES: Array[Color] = [
	Color(1.0, 1.0, 1.0),
	Color(0.78, 0.86, 1.02),
	Color(0.9, 0.98, 0.82),
	Color(1.04, 0.84, 0.78),
	Color(1.06, 1.0, 0.86),
	Color(0.82, 0.84, 0.88),
]
## Chamarra y pantalón de cada tono de ropa, en el orden de OUTFIT_TONES. El
## primero es el atuendo de fábrica.
const GARMENTS: Array[Dictionary] = [
	StreetClothes.LOOKS[StreetClothes.PLAYER],
	{"c_top": Color(0.1, 0.15, 0.27), "c_pants": Color(0.09, 0.09, 0.1)},
	{"c_top": Color(0.24, 0.29, 0.16), "c_pants": Color(0.33, 0.28, 0.2)},
	{"c_top": Color(0.36, 0.13, 0.1), "c_pants": Color(0.12, 0.17, 0.27)},
	{"c_top": Color(0.5, 0.4, 0.26), "c_pants": Color(0.2, 0.22, 0.26)},
	{"c_top": Color(0.07, 0.07, 0.08), "c_pants": Color(0.16, 0.17, 0.19)},
]
## Del multiplicador de las cejas al color propio del cabello.
const HAIR_SHADE := 0.6
## Aspectos completos: nombres de calle, tonos apagados y coordinados.
const PRESETS: Array[Dictionary] = [
	{"nombre": "Clásico", "piel": 0, "pelo": 0, "ropa": 0},
	{"nombre": "Cálido", "piel": 3, "pelo": 3, "ropa": 3},
	{"nombre": "Nocturno", "piel": 2, "pelo": 1, "ropa": 1},
	{"nombre": "Claro", "piel": 1, "pelo": 4, "ropa": 4},
	{"nombre": "Canela", "piel": 4, "pelo": 2, "ropa": 2},
	{"nombre": "Ébano", "piel": 6, "pelo": 1, "ropa": 5},
]

var _player: Node = null
## Mallas del rig con su rol, su material de origen y el override anterior.
var _targets: Array[Dictionary] = []
var _preset := 0
var _skin := 0
var _hair := 0
var _outfit := 0
var _retry_queued := false


## Ata la personalización al jugador y aplica el aspecto actual.
func setup(player: Node) -> void:
	_player = player
	_targets.clear()
	_retry_queued = false
	_apply()


## Aplica un preset completo; fuera de rango da la vuelta.
func apply(preset: int) -> void:
	if PRESETS.is_empty():
		return
	_preset = posmod(preset, PRESETS.size())
	var spec: Dictionary = PRESETS[_preset]
	_skin = posmod(int(spec.get("piel", 0)), SKIN_TONES.size())
	_hair = posmod(int(spec.get("pelo", 0)), HAIR_TONES.size())
	_outfit = posmod(int(spec.get("ropa", 0)), OUTFIT_TONES.size())
	_apply()


## Pasa al siguiente estilo del slot indicado y repinta el rig.
func next_style(slot: String) -> void:
	match _slot_key(slot):
		"piel":
			_skin = (_skin + 1) % SKIN_TONES.size()
		"pelo":
			_hair = (_hair + 1) % HAIR_TONES.size()
		"ropa":
			_outfit = (_outfit + 1) % OUTFIT_TONES.size()
		_:
			return
	_apply()


## Aspecto vigente: preset, nombre, malla y colores aplicados.
func current() -> Dictionary:
	return {
		"preset": _preset,
		"nombre": current_name(),
		"piel": SKIN_TONES[_skin],
		"pelo": HAIR_TONES[_hair],
		"ropa": OUTFIT_TONES[_outfit],
	}


func preset_count() -> int:
	return PRESETS.size()


func preset_name(index: int) -> String:
	if PRESETS.is_empty():
		return ""
	var safe := posmod(index, PRESETS.size())
	return String(PRESETS[safe].get("nombre", ""))


func current_name() -> String:
	return preset_name(_preset)


## Avanza al siguiente aspecto completo y devuelve su nombre.
func next_preset() -> String:
	apply(_preset + 1)
	return current_name()


## Devuelve cada malla a su material original y olvida los destinos. La ropa no
## se quita: vuelve a los colores de fábrica.
func restore() -> void:
	for target in _targets:
		var node := target.get("node") as MeshInstance3D
		if is_instance_valid(node) and target["kind"] == CLOTHES:
			_paint(node, GARMENTS[0])
		elif is_instance_valid(node):
			node.material_override = target.get("override") as Material
	_targets.clear()


func _apply() -> void:
	if not _ensure_targets():
		_retry_later()
		return
	for target in _targets:
		var kind := String(target.get("kind", BODY))
		if kind == EYES:
			continue
		var node := target.get("node") as MeshInstance3D
		if not is_instance_valid(node):
			continue
		if kind == CLOTHES:
			_dye(node)
			continue
		var source := target.get("source") as StandardMaterial3D
		var painted := _tinted(source, SKIN_TONES[_skin] if kind == BODY else Color.WHITE)
		if kind != BODY and _hair > 0:
			painted.albedo_color = HAIR_TONES[_hair]
		node.material_override = painted


## Colores de la ropa y del cabello vigentes sobre la prenda.
func _dye(clothes: MeshInstance3D) -> void:
	_paint(clothes, GARMENTS[0])
	_paint(clothes, GARMENTS[_outfit])
	if _hair > 0:
		clothes.set_instance_shader_parameter("c_hair", HAIR_TONES[_hair] * HAIR_SHADE)


func _paint(clothes: MeshInstance3D, colors: Dictionary) -> void:
	for slot: String in colors:
		clothes.set_instance_shader_parameter(slot, colors[slot])


## Si el rig aún no existe (el Visual se construye en su _ready) se reintenta
## una vez en el siguiente hueco del árbol. Las llamadas posteriores también
## vuelven a intentarlo, porque _targets sigue vacío.
func _retry_later() -> void:
	if _retry_queued:
		return
	_retry_queued = true
	_apply.call_deferred()


func _ensure_targets() -> bool:
	if not _targets.is_empty():
		return true
	if _player == null or not is_instance_valid(_player):
		return false
	var visual := _player.get_node_or_null("Visual") as Node3D
	if visual == null:
		return false
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := child as MeshInstance3D
		if mesh_node == null or mesh_node.mesh == null:
			continue
		var kind := _kind_of(mesh_node)
		if kind == EYES:
			continue
		var source := mesh_node.get_active_material(0) as StandardMaterial3D
		if source == null:
			source = mesh_node.mesh.surface_get_material(0) as StandardMaterial3D
		_targets.append({
			"node": mesh_node,
			"kind": kind,
			"source": source,
			"override": mesh_node.material_override,
		})
	if not _targets.is_empty():
		_retry_queued = false
	return not _targets.is_empty()


## "Eyebrows" contiene "eye": el pelo se mira siempre antes que los ojos.
func _kind_of(mesh_node: MeshInstance3D) -> String:
	if mesh_node.name == StreetClothes.NODE_NAME:
		return CLOTHES
	var label := String(mesh_node.name).to_lower()
	if mesh_node.mesh != null:
		label += " " + mesh_node.mesh.resource_name.to_lower()
	if label.contains("eyebrow") or label.contains("ceja") or label.contains("hair") \
			or label.contains("pelo"):
		return HAIR
	if label.contains("eye") or label.contains("ojo"):
		return EYES
	return BODY


func _tinted(source: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = null
	if source != null:
		material = source.duplicate() as StandardMaterial3D
	if material == null:
		material = StandardMaterial3D.new()
		material.albedo_color = tint
		return material
	material.albedo_color = _multiply(material.albedo_color, tint)
	return material


func _multiply(a: Color, b: Color) -> Color:
	return Color(a.r * b.r, a.g * b.g, a.b * b.b, a.a * b.a)


## Acepta los nombres reales y los del encargo (camiseta, pantalón, zapatos).
func _slot_key(slot: String) -> String:
	var key := slot.to_lower()
	if key.contains("piel"):
		return "piel"
	if key.contains("pelo") or key.contains("cabello"):
		return "pelo"
	if key.contains("ropa") or key.contains("camiseta") or key.contains("pantal") \
			or key.contains("zapat") or key.contains("traje"):
		return "ropa"
	return ""
