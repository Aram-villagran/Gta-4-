extends RefCounted
## Tienda del parador y comedor con tejabán. Frentes hacia +Z sobre un mismo andador.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Kit := preload("res://scripts/corridor/pieces/carretera_kit.gd")
const Vanos := preload("res://scripts/corridor/pieces/vanos.gd")
const Remates := preload("res://scripts/corridor/kit/remates.gd")
const Tejaban := preload("res://scripts/corridor/pieces/parador_tejaban.gd")

## Tienda y comedor: pie del centro y medidas exteriores.
const SHOP := Vector3(-22.0, 0.15, -14.0)
const SHOP_SIZE := Vector3(24.0, 4.9, 12.0)
const DINER := Vector3(10.0, 0.15, -14.5)
const DINER_SIZE := Vector3(24.0, 4.0, 11.0)
## Andador común: x de -36 a 24, z de -21 a -4.7.
const DECK := Rect2(-36.0, -21.0, 60.0, 16.3)
const RED := Color(0.78, 0.20, 0.09)
const CREAM := Color(0.93, 0.89, 0.79)
const OCHRE := Color(0.86, 0.60, 0.30)
const BLUE := Color(0.10, 0.27, 0.42)


static func build(forge: Forge, lod: int) -> void:
	if lod > 0:
		_far(forge, lod)
		return
	_deck(forge)
	_shop(forge)
	_diner(forge)
	Tejaban.build(forge, DINER + Vector3(0.0, 0.0, DINER_SIZE.z * 0.5), DINER_SIZE.x)


static func _far(forge: Forge, lod: int) -> void:
	forge.paint(Forge.Layer.STUCCO, CREAM).ambient(0.6, 1.0)
	forge.box(SHOP + Vector3(0.0, SHOP_SIZE.y * 0.5, 0.0), SHOP_SIZE)
	forge.paint(Forge.Layer.STUCCO, OCHRE)
	forge.box(DINER + Vector3(0.0, DINER_SIZE.y * 0.5, 0.0), DINER_SIZE)
	forge.paint(Forge.Layer.CORRUGATED, Color(0.70, 0.42, 0.30)).ambient(0.7, 1.0)
	var front := DINER.z + DINER_SIZE.z * 0.5
	forge.quad(Vector3(DINER.x - 12.5, 2.9, front + 4.4), Vector3(DINER.x + 12.5, 2.9, front + 4.4),
		Vector3(DINER.x + 12.5, 3.7, front), Vector3(DINER.x - 12.5, 3.7, front))
	if lod == 1:
		forge.paint(Forge.Layer.SMOOTH, Color(0.42, 0.52, 0.55), Forge.Mode.GLASS, 40, 255).ambient(0.8, 0.8)
		forge.box(SHOP + Vector3(0.0, 1.6, SHOP_SIZE.z * 0.5 + 0.02), Vector3(20.0, 2.6, 0.04), "bntwe")
		forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT)
		forge.box(SHOP + Vector3(0.0, 3.9, SHOP_SIZE.z * 0.5 + 0.1), Vector3(24.2, 1.1, 0.2), "n")
		forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.7, 1.0)
		forge.box(Vector3(DECK.get_center().x, 0.075, DECK.get_center().y), Vector3(DECK.size.x, 0.15, DECK.size.y))


static func _deck(forge: Forge) -> void:
	var center := DECK.get_center()
	forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.6, 1.0)
	forge.box(Vector3(center.x, 0.075, center.y), Vector3(DECK.size.x, 0.15, DECK.size.y))
	forge.paint(Forge.Layer.CONCRETE, RED, Forge.Mode.PAINT).ambient(0.7, 1.0)
	forge.box(Vector3(center.x, 0.08, DECK.end.y), Vector3(DECK.size.x, 0.164, 0.16), "bn")


## Cuatro caras con vanos de una caja: [lado, vanos, repisón, dintel] con lado 0 = frente,
## 1 = oriente, 2 = fondo, 3 = poniente.
static func _shell(forge: Forge, at: Vector3, size: Vector3, v: Vanos, faces: Array[Array]) -> void:
	var home := forge.xf
	for part: Array in faces:
		var side: int = part[0]
		var half := size.x * 0.5 if side % 2 == 0 else size.z * 0.5
		var reach := size.z * 0.5 if side % 2 == 0 else size.x * 0.5
		var yaw := side * PI * 0.5
		forge.xf = Vanos.face(home, at + Vector3(sin(yaw), 0.0, cos(yaw)) * reach, yaw)
		var holes := PackedFloat32Array(part[1])
		v.row(-half, half, 0.0, size.y, holes, part[2], part[3], 0.55)
	forge.xf = home


## Pretil con albardilla e impermeabilizante rojo de azotea.
static func _roof(forge: Forge, at: Vector3, size: Vector3, wall: Color) -> void:
	var top := at.y + size.y
	forge.paint(Forge.Layer.CONCRETE, Color(0.66, 0.38, 0.30)).ambient(0.7, 0.7)
	forge.box(Vector3(at.x, top - 0.62, at.z), Vector3(size.x, 0.04, size.z), "bnswe")
	for side: float in [-1.0, 1.0]:
		forge.paint(Forge.Layer.STUCCO, wall).ambient(0.6, 0.9)
		forge.box(Vector3(at.x, top - 0.3, at.z + side * (size.z * 0.5 - 0.1)), Vector3(size.x, 0.6, 0.2), "bt" + ("s" if side > 0.0 else "n"))
		forge.box(Vector3(at.x + side * (size.x * 0.5 - 0.1), top - 0.3, at.z), Vector3(0.2, 0.6, size.z), "bt" + ("e" if side > 0.0 else "w"))
		forge.paint(Forge.Layer.CONCRETE, Kit.PAVED).ambient(0.8, 1.0)
		forge.box(Vector3(at.x, top + 0.05, at.z + side * (size.z * 0.5 - 0.08)), Vector3(size.x + 0.16, 0.1, 0.32), "")
		forge.box(Vector3(at.x + side * (size.x * 0.5 - 0.08), top + 0.05, at.z), Vector3(0.32, 0.1, size.z - 0.48), "ns")


static func _shop(forge: Forge) -> void:
	var v := Vanos.new(forge, Forge.Layer.STUCCO, CREAM, 3)
	v.depth = 0.24
	v.lit = 1.0
	v.glass = Color(0.52, 0.60, 0.62)
	var front := [-9.4, 3.6, -5.4, 3.6, 0.0, 3.4, 5.4, 3.6, 9.4, 3.6]
	_shell(forge, SHOP, SHOP_SIZE, v, [[0, front, 0.12, 2.75], [1, [0.0, 2.2], 1.1, 2.4], [2, [-7.0, 1.4, 7.0, 1.4], 1.9, 2.6], [3, [-2.0, 2.2], 1.1, 2.4]])
	_roof(forge, SHOP, SHOP_SIZE, CREAM)
	var home := forge.xf
	forge.xf = Vanos.face(home, SHOP + Vector3(0.0, 0.0, SHOP_SIZE.z * 0.5), 0.0)
	forge.paint(Forge.Layer.SMOOTH, Color(0.18, 0.19, 0.20), Forge.Mode.METAL, 160, 120)
	for i: int in range(0, front.size(), 2):
		v.bars(front[i] - front[i + 1] * 0.5, front[i] + front[i + 1] * 0.5, 0.12, 2.75, 4 if i == 4 else 3, 1, 0.07)
		forge.box(Vector3(front[i], 2.72, -0.12), Vector3(front[i + 1], 0.08, 0.2), "n")
	_shelves(forge, front)
	# Marquesina roja con cinta de luz: repite la cenefa de la gasolinera.
	forge.paint(Forge.Layer.SMOOTH, RED, Forge.Mode.PAINT).ambient(0.7, 1.0)
	forge.prism(Kit.round_rect(Vector2(0.0, 0.85), Vector2(12.3, 0.98), 0.5, 5), 3.05, 3.3, true)
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT).ambient(0.9, 0.9)
	forge.box(Vector3(0.0, 3.04, 0.9), Vector3(24.0, 0.02, 1.7), "tnswe")
	forge.paint(Forge.Layer.SMOOTH, Color(1.0, 0.72, 0.28), Forge.Mode.NEON, 0, 40).ambient(1.0, 1.0)
	forge.box(Vector3(0.0, 3.35, 0.95), Vector3(23.0, 0.09, 1.55), "bn")
	forge.xf = home
	Kit.sign_letters(forge, "TIENDA MÉDANO", SHOP + Vector3(0.0, 3.52, SHOP_SIZE.z * 0.5 + 0.12), 0.82, 0.0, RED)
	Remates.clima(forge, Vector3(-28.0, SHOP_SIZE.y - 0.45, -15.0), 1.3)
	Remates.clima(forge, Vector3(-16.0, SHOP_SIZE.y - 0.45, -16.0), 1.3)
	Remates.antena(forge, Vector3(-32.6, SHOP_SIZE.y - 0.45, -18.6), 5.0)
	_freezer(forge, Vector3(-19.1, 0.15, -7.45))


## Anaqueles tras el vidrio: siluetas de color que dan fondo al escaparate.
static func _shelves(forge: Forge, front: Array) -> void:
	var tones: Array[Color] = [Color(0.75, 0.26, 0.16), Color(0.90, 0.66, 0.18), Color(0.20, 0.42, 0.58), Color(0.30, 0.52, 0.26)]
	for i: int in range(0, front.size(), 2):
		if i == 4:
			continue
		for k: int in 9:
			forge.paint(Forge.Layer.SMOOTH, tones[(k + i) % 4], Forge.Mode.PAINT).ambient(0.6, 0.9)
			var tall := 0.34 + 0.12 * ((k * 5 + i) % 3)
			forge.box(Vector3(front[i] - 1.5 + k * 0.375, 0.12 + tall * 0.5, -0.17), Vector3(0.3, tall, 0.1), "bn")


## Congelador de hielo junto a la puerta.
static func _freezer(forge: Forge, at: Vector3) -> void:
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT).ambient(0.6, 1.0)
	forge.prism(Kit.round_rect(Vector2(at.x, at.z), Vector2(0.95, 0.42), 0.06, 3), at.y + 0.1, at.y + 1.9, true)
	forge.paint(Forge.Layer.SMOOTH, BLUE, Forge.Mode.PAINT)
	forge.box(at + Vector3(0.0, 1.62, 0.43), Vector3(1.7, 0.42, 0.02), "n")
	for x: float in [-0.45, 0.45]:
		forge.box(at + Vector3(x, 0.78, 0.43), Vector3(0.82, 1.1, 0.03), "n")
	forge.paint(Forge.Layer.SMOOTH, Kit.WHITE, Forge.Mode.PAINT)
	Kit.text(forge, "HIELO", at + Vector3(0.0, 1.49, 0.455), 0.27, 0.05)


static func _diner(forge: Forge) -> void:
	var v := Vanos.new(forge, Forge.Layer.STUCCO, OCHRE, 21)
	v.lit = 0.9
	var front := [-9.0, 2.0, -5.0, 2.0, 5.0, 2.0, 9.0, 2.0]
	_shell(forge, DINER, DINER_SIZE, v, [[0, front, 0.95, 2.25], [1, [-2.5, 1.6, 2.5, 1.6], 0.95, 2.25], [2, [-8.0, 1.0, 0.0, 1.0, 8.0, 1.0], 1.6, 2.3], [3, [2.5, 1.6], 0.95, 2.25]])
	_roof(forge, DINER, DINER_SIZE, OCHRE)
	var home := forge.xf
	forge.xf = Vanos.face(home, DINER + Vector3(0.0, 0.0, DINER_SIZE.z * 0.5), 0.0)
	forge.paint(Forge.Layer.SMOOTH, BLUE, Forge.Mode.PAINT)
	for i: int in range(0, front.size(), 2):
		v.bars(front[i] - 1.0, front[i] + 1.0, 0.95, 2.25, 4, 2, 0.05)
		for part: Array in [[0.0, 0.88, 2.4, 0.14], [0.0, 2.33, 2.4, 0.16], [-1.1, 1.6, 0.2, 1.3], [1.1, 1.6, 0.2, 1.3]]:
			forge.box(Vector3(front[i] + part[0], part[1], 0.03), Vector3(part[2], part[3], 0.07), "n")
	Tejaban.door(forge, Vector3.ZERO, BLUE)
	# Guardapolvo azul de fonda, en los cuatro muros.
	forge.paint(Forge.Layer.STUCCO, BLUE).ambient(0.5, 0.9)
	for x: float in [-6.55, 6.55]:
		forge.box(Vector3(x, 0.4, 0.015), Vector3(10.9, 0.8, 0.03), "bn")
	forge.xf = home
	for side: float in [-1.0, 1.0]:
		forge.box(DINER + Vector3(side * (DINER_SIZE.x * 0.5 + 0.015), 0.4, 0.0), Vector3(0.03, 0.8, DINER_SIZE.z), "b")
	Remates.tinaco(forge, Vector3(18.5, DINER_SIZE.y - 0.45, -18.0), true)
	Remates.clima(forge, Vector3(3.0, DINER_SIZE.y - 0.45, -15.5), 1.1)
	Tejaban.chimney(forge, Vector3(13.0, DINER_SIZE.y - 0.45, -17.6))
	Kit.sign_letters(forge, "COMEDOR DOÑA CHELO", DINER + Vector3(0.0, DINER_SIZE.y + 0.1, DINER_SIZE.z * 0.5 - 0.1), 0.72, 0.0, Color(0.95, 0.86, 0.62))


static func build_boxes() -> PackedFloat32Array:
	var center := DECK.get_center()
	var out := PackedFloat32Array([center.x, 0.075, center.y, DECK.size.x, 0.15, DECK.size.y, 0.0])
	for part: Array in [[SHOP, SHOP_SIZE], [DINER, DINER_SIZE]]:
		var at: Vector3 = part[0]
		var size: Vector3 = part[1]
		out.append_array([at.x, at.y + size.y * 0.5, at.z, size.x, size.y, size.z, 0.0])
	return out
