extends Node2D
## Icono del minimapa: disco de color con un glifo oscuro. Se redibuja solo
## cuando cambia de tipo o de color, y moverlo no cuesta un redibujo.

enum Kind { PUNTO, CONTRATO, DESTINO, ENCUENTRO, TALLER, TIENDA, DINERO, COMIDA, CASA,
	ROPA, PERSONA, CLUB, POLICIA, NORTE }
const KINDS := {
	"Contratos": Kind.CONTRATO, "Destino": Kind.DESTINO, "Encuentro": Kind.ENCUENTRO,
	"ModGarage": Kind.TALLER, "PayNSpray": Kind.TALLER, "Deshuesadero": Kind.TALLER,
	"Store247": Kind.TIENDA, "Mercado Norte": Kind.TIENDA,
	"PawnShop": Kind.DINERO, "ATM": Kind.DINERO,
	"LibertyDiner": Kind.COMIDA, "HotDogCart": Kind.COMIDA,
	"Safehouse": Kind.CASA, "Wardrobe": Kind.ROPA, "Retén Noreste": Kind.POLICIA,
}
const INK := Color(0.05, 0.06, 0.08)
const DISC := 7.5
const FONT_SIZE := 12

static var _page := PackedVector2Array([Vector2(-3, -4), Vector2(3, -4), Vector2(3, 4), Vector2(-3, 4)])
static var _flag := PackedVector2Array([Vector2(-2, -4.5), Vector2(4, -2), Vector2(-2, 0.5)])
static var _bag := PackedVector2Array([Vector2(-3.5, -1), Vector2(3.5, -1), Vector2(3, 4), Vector2(-3, 4)])
static var _roof := PackedVector2Array([Vector2(0, -4.5), Vector2(4.5, 0), Vector2(-4.5, 0)])
static var _shirt := PackedVector2Array([Vector2(-4.5, -3), Vector2(4.5, -3), Vector2(4.5, 0),
	Vector2(2.5, 0), Vector2(2.5, 4), Vector2(-2.5, 4), Vector2(-2.5, 0), Vector2(-4.5, 0)])
static var _triangle := PackedVector2Array([Vector2(0, -4), Vector2(4, 3), Vector2(-4, 3)])
static var _shield := PackedVector2Array([Vector2(-3.5, -4), Vector2(3.5, -4), Vector2(3.5, 0.5),
	Vector2(0, 4.5), Vector2(-3.5, 0.5)])

var source: Node3D = null
var sticky := false
var _kind := Kind.PUNTO
var _color := Color.WHITE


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
	if kind != _kind or color != _color:
		_kind = kind
		_color = color
		queue_redraw()


func release() -> void:
	source = null
	visible = false


func _draw() -> void:
	if _kind == Kind.NORTE:
		_draw_letter("N", _color, 5)
		return
	draw_circle(Vector2.ZERO, DISC + 1.5, INK, true, -1.0, true)
	draw_circle(Vector2.ZERO, DISC, _color, true, -1.0, true)
	match _kind:
		Kind.PUNTO: draw_circle(Vector2.ZERO, 2.5, INK, true, -1.0, true)
		Kind.ENCUENTRO: _draw_letter("!", INK, 0)
		Kind.DINERO: _draw_letter("$", INK, 0)
		Kind.CASA:
			draw_colored_polygon(_roof, INK)
			draw_rect(Rect2(-3, 0, 6, 4), INK)
		Kind.ROPA: draw_colored_polygon(_shirt, INK)
		Kind.CLUB: draw_colored_polygon(_triangle, INK)
		Kind.POLICIA: draw_colored_polygon(_shield, INK)
		_: _draw_detailed()


## Glifos con detalle en el color del disco.
func _draw_detailed() -> void:
	match _kind:
		Kind.CONTRATO:
			draw_colored_polygon(_page, INK)
			for y in [-2.0, 0.0, 2.0]:
				draw_line(Vector2(-1.8, y), Vector2(1.8, y), _color, 0.9)
		Kind.DESTINO:
			draw_line(Vector2(-2, -4.5), Vector2(-2, 4.5), INK, 1.4)
			draw_colored_polygon(_flag, INK)
		Kind.TALLER:
			draw_line(Vector2(-3.5, 3.5), Vector2(1.5, -1.5), INK, 2.4, true)
			draw_arc(Vector2(2.2, -2.2), 2.2, -PI * 0.05, PI * 1.55, 12, INK, 1.8, true)
		Kind.TIENDA:
			draw_colored_polygon(_bag, INK)
			draw_arc(Vector2(0, -1), 2.0, PI, TAU, 8, INK, 1.3, true)
		Kind.COMIDA:
			draw_line(Vector2(-2, -4), Vector2(-2, 4), INK, 1.5)
			draw_arc(Vector2(-2, -3.5), 1.8, 0.0, PI, 8, INK, 1.2)
			draw_line(Vector2(2.3, -4), Vector2(2.3, 4), INK, 2.0)
		Kind.PERSONA:
			draw_circle(Vector2(0, -2), 2.2, INK, true, -1.0, true)
			draw_arc(Vector2(0, 4.2), 2.6, PI, TAU, 10, INK, 2.6, true)


func _draw_letter(text: String, color: Color, outline: int) -> void:
	var font := ThemeDB.fallback_font
	var at := Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x * 0.5, 4.5)
	if outline > 0:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, outline, INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, color)
