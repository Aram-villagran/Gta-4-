extends Node2D
## Hoja con todos los glifos del minimapa, dibujada una sola vez en un SubViewport.
## Van en blanco y tinta: el color lo pone quien los usa. Como comparten textura, la
## tarjeta agrupa todos los iconos en una orden de dibujo.

enum Kind { PUNTO, CONTRATO, DESTINO, ENCUENTRO, TALLER, TIENDA, DINERO, COMIDA, CASA,
	ROPA, PERSONA, CLUB, POLICIA, NORTE, JUGADOR }

const INK := Color(0.05, 0.06, 0.08)
const PAPER := Color.WHITE
const DISC := 7.5
const FONT_SIZE := 12
## Medio lado de cada casilla y píxeles por unidad: cubre pantallas de hasta 4K.
const HALF := 14.0
const DETAIL := 3.0
const COLUMNS := 4
const PAGE: Array[Vector2] = [Vector2(-3, -4), Vector2(3, -4), Vector2(3, 4), Vector2(-3, 4)]
const FLAG: Array[Vector2] = [Vector2(-2, -4.5), Vector2(4, -2), Vector2(-2, 0.5)]
const BAG: Array[Vector2] = [Vector2(-3.5, -1), Vector2(3.5, -1), Vector2(3, 4), Vector2(-3, 4)]
const ROOF: Array[Vector2] = [Vector2(0, -4.5), Vector2(4.5, 0), Vector2(-4.5, 0)]
const SHIRT: Array[Vector2] = [Vector2(-4.5, -3), Vector2(4.5, -3), Vector2(4.5, 0),
	Vector2(2.5, 0), Vector2(2.5, 4), Vector2(-2.5, 4), Vector2(-2.5, 0), Vector2(-4.5, 0)]
const TRIANGLE: Array[Vector2] = [Vector2(0, -4), Vector2(4, 3), Vector2(-4, 3)]
const SHIELD: Array[Vector2] = [Vector2(-3.5, -4), Vector2(3.5, -4), Vector2(3.5, 0.5),
	Vector2(0, 4.5), Vector2(-3.5, 0.5)]
const ARROW: Array[Vector2] = [Vector2(0, -8), Vector2(5.5, 6), Vector2(0, 3), Vector2(-5.5, 6)]


static func build(parent: Node) -> Texture2D:
	var view := SubViewport.new()
	view.name = "Glifos"
	view.size = Vector2i.ONE * int(HALF * 2.0 * DETAIL * COLUMNS)
	view.transparent_bg = true
	view.disable_3d = true
	view.msaa_2d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(new())
	parent.add_child(view)
	return view.get_texture()


static func region(kind: Kind) -> Rect2:
	var side := HALF * 2.0 * DETAIL
	return Rect2(kind % COLUMNS * side, kind / COLUMNS * side, side, side)


func _draw() -> void:
	for kind: Kind in Kind.values():
		draw_set_transform(region(kind).get_center(), 0.0, Vector2.ONE * DETAIL)
		if kind < Kind.NORTE:
			draw_circle(Vector2.ZERO, DISC + 1.5, INK)
			draw_circle(Vector2.ZERO, DISC, PAPER)
		_draw_glyph(kind)


func _draw_glyph(kind: Kind) -> void:
	match kind:
		Kind.PUNTO: draw_circle(Vector2.ZERO, 2.5, INK)
		Kind.ENCUENTRO: _draw_letter(kind, "!", INK, 0)
		Kind.DINERO: _draw_letter(kind, "$", INK, 0)
		Kind.NORTE: _draw_letter(kind, "N", PAPER, 5)
		Kind.CASA:
			draw_colored_polygon(ROOF, INK)
			draw_rect(Rect2(-3, 0, 6, 4), INK)
		Kind.ROPA: draw_colored_polygon(SHIRT, INK)
		Kind.CLUB: draw_colored_polygon(TRIANGLE, INK)
		Kind.POLICIA: draw_colored_polygon(SHIELD, INK)
		Kind.JUGADOR:
			draw_colored_polygon(Transform2D(0.0, Vector2.ONE * 1.6, 0.0, Vector2.ZERO) * PackedVector2Array(ARROW), INK)
			draw_colored_polygon(Transform2D(0.0, Vector2.ONE * 1.1, 0.0, Vector2.ZERO) * PackedVector2Array(ARROW), PAPER)
		_: _draw_detailed(kind)


## Glifos con detalle en el color del disco.
func _draw_detailed(kind: Kind) -> void:
	match kind:
		Kind.CONTRATO:
			draw_colored_polygon(PAGE, INK)
			for y: float in [-2.0, 0.0, 2.0]:
				draw_line(Vector2(-1.8, y), Vector2(1.8, y), PAPER, 0.9)
		Kind.DESTINO:
			draw_line(Vector2(-2, -4.5), Vector2(-2, 4.5), INK, 1.4)
			draw_colored_polygon(FLAG, INK)
		Kind.TALLER:
			draw_line(Vector2(-3.5, 3.5), Vector2(1.5, -1.5), INK, 2.4)
			draw_arc(Vector2(2.2, -2.2), 2.2, -PI * 0.05, PI * 1.55, 12, INK, 1.8)
		Kind.TIENDA:
			draw_colored_polygon(BAG, INK)
			draw_arc(Vector2(0, -1), 2.0, PI, TAU, 8, INK, 1.3)
		Kind.COMIDA:
			draw_line(Vector2(-2, -4), Vector2(-2, 4), INK, 1.5)
			draw_arc(Vector2(-2, -3.5), 1.8, 0.0, PI, 8, INK, 1.2)
			draw_line(Vector2(2.3, -4), Vector2(2.3, 4), INK, 2.0)
		Kind.PERSONA:
			draw_circle(Vector2(0, -2), 2.2, INK)
			draw_arc(Vector2(0, 4.2), 2.6, PI, TAU, 10, INK, 2.6)


## A tamaño real de la hoja: escalar la letra ya dibujada la deja borrosa.
func _draw_letter(kind: Kind, text: String, color: Color, outline: int) -> void:
	draw_set_transform(region(kind).get_center())
	var font := ThemeDB.fallback_font
	var size := int(FONT_SIZE * DETAIL)
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	var at := Vector2(-wide * 0.5, 4.5 * DETAIL)
	if outline > 0:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, int(outline * DETAIL), INK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
