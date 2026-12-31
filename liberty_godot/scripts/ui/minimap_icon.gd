extends Node2D
## Icono del minimapa: una casilla de la hoja de glifos teñida. Se redibuja solo cuando
## cambia de tipo, y moverlo o teñirlo no cuesta un redibujo.

const Atlas := preload("res://scripts/ui/minimap_atlas.gd")
const Kind := Atlas.Kind
const DISC := Atlas.DISC
const KINDS: Dictionary[String, Kind] = {
	"Contratos": Kind.CONTRATO, "Destino": Kind.DESTINO, "Encuentro": Kind.ENCUENTRO,
	"ModGarage": Kind.TALLER, "PayNSpray": Kind.TALLER, "Deshuesadero": Kind.TALLER,
	"Store247": Kind.TIENDA, "Mercado Norte": Kind.TIENDA,
	"PawnShop": Kind.DINERO, "ATM": Kind.DINERO,
	"LibertyDiner": Kind.COMIDA, "HotDogCart": Kind.COMIDA,
	"Safehouse": Kind.CASA, "Wardrobe": Kind.ROPA, "Retén Noreste": Kind.POLICIA,
}

var sheet: Texture2D = null
var source: Node3D = null
var sticky := false
var _kind := Kind.PUNTO


## Los objetivos fuera de alcance se pegan al borde y los comercios se ocultan.
static func is_sticky(kind: Kind) -> bool:
	return kind == Kind.CONTRATO or kind == Kind.DESTINO or kind == Kind.ENCUENTRO


static func kind_for(node: Node) -> Kind:
	var label: String = node.get_meta(&"map_label", "")
	if KINDS.has(label):
		return KINDS[label]
	return Kind.PERSONA if node.is_in_group(&"pedestrians") else Kind.PUNTO


func assign(node: Node3D, kind: Kind, color: Color) -> void:
	source = node
	sticky = is_sticky(kind)
	self_modulate = color
	if kind != _kind:
		_kind = kind
		queue_redraw()


func release() -> void:
	source = null
	visible = false


func _draw() -> void:
	var half := Vector2.ONE * Atlas.HALF
	draw_texture_rect_region(sheet, Rect2(-half, half * 2.0), Atlas.region(_kind))
