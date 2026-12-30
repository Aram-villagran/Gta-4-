extends RefCounted
## Postes de alumbrado y semáforo. El brazo sale hacia +Z: quien los coloca apunta +Z
## al arroyo.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Hojas := preload("res://scripts/corridor/props/hojas.gd")
const Solidos := preload("res://scripts/corridor/props/solidos.gd")

const FIERRO := Color(0.10, 0.13, 0.12)
const ACERO := Color(0.50, 0.52, 0.54)
const TIBIA := Color(1.0, 0.80, 0.55)
## Cabeza del semáforo: centro de la caja y separación entre luces.
const CABEZA := Vector3(-5.2, 5.35, 0.0)
const PASO_LUZ := 0.34
const FRENTE_LUZ := 0.17


static func _metal(forge: Forge, color: Color, brillo: int = 150) -> void:
	forge.paint(Forge.Layer.SMOOTH, color, Forge.Mode.METAL, 90, brillo)


## Farol de fierro vaciado con linterna de cuatro vidrios. 3.9 m.
static func farol_colonial(forge: Forge, lod: int) -> void:
	_metal(forge, FIERRO)
	forge.ambient(0.6, 1.0)
	if lod > 0:
		Hojas.vara(forge, PackedVector3Array([Vector3.ZERO, Vector3(0.0, 3.1, 0.0)]), PackedFloat32Array([0.09, 0.05]), 3)
	else:
		forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.21, 0.0), Vector2(0.21, 0.14), Vector2(0.11, 0.30), Vector2(0.12, 0.62),
			Vector2(0.055, 0.78), Vector2(0.045, 2.80), Vector2(0.12, 3.02)]), 6)
		forge.beam(Vector3(-0.34, 2.62, 0.0), Vector3(0.34, 2.62, 0.0), 0.035, 0.035)
	forge.paint(Forge.Layer.SMOOTH, TIBIA, Forge.Mode.LAMP, 0, 90).ambient(1.0)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.12, 3.02), Vector2(0.22, 3.46)]), 4)
	_metal(forge, FIERRO)
	forge.lathe(Vector3.ZERO, PackedVector2Array([Vector2(0.29, 3.44), Vector2(0.09, 3.66), Vector2(0.0, 3.9)]), 4)
	if lod > 0:
		return
	for i: int in 4:
		var out := Vector3(cos(i * PI * 0.5), 0.0, sin(i * PI * 0.5))
		var lado := Vector3(-out.z, 0.0, out.x) * 0.016
		var bajo := out * 0.13 + Vector3.UP * 3.02
		var alto := out * 0.232 + Vector3.UP * 3.46
		forge.quad(bajo + lado, bajo - lado, alto - lado, alto + lado)


## Luminaria de camellón: un poste de 10 m con un brazo a cada calzada (+Z y -Z).
static func luminaria_doble(forge: Forge, lod: int) -> void:
	_poste(forge, lod, 9.3, 0.115)
	for lado: float in [1.0, -1.0]:
		_brazo(forge, lod, Vector3(0.0, 9.1, 0.0), Vector3(0.0, 9.95, 2.3 * lado))


## Luminaria de banqueta: 8 m y brazo de 1.8 m sobre el arroyo.
static func luminaria_calle(forge: Forge, lod: int) -> void:
	_poste(forge, lod, 7.5, 0.095)
	_brazo(forge, lod, Vector3(0.0, 7.35, 0.0), Vector3(0.0, 8.0, 1.9))


## Dado de concreto, placa y tubo cónico.
static func _poste(forge: Forge, lod: int, alto: float, radio: float) -> void:
	if lod == 0:
		forge.paint(Forge.Layer.CONCRETE, Color(0.78, 0.76, 0.72)).ambient(0.6, 1.0)
		forge.box(Vector3(0.0, 0.12, 0.0), Vector3(0.46, 0.24, 0.46))
	_metal(forge, ACERO)
	forge.ambient(0.75, 1.0)
	Hojas.vara(forge, PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.9, 0.0), Vector3(0.0, alto, 0.0)]),
		PackedFloat32Array([radio * 1.25, radio, radio * 0.6]), 7 if lod == 0 else 3)
	if lod == 0:
		forge.box(Vector3(0.0, 0.75, radio * 1.02), Vector3(0.10, 0.34, 0.03), "bn")


## Brazo curvo con la cabeza plana en la punta y el vidrio hacia abajo.
static func _brazo(forge: Forge, lod: int, desde: Vector3, hasta: Vector3) -> void:
	var out := Vector3(0.0, 0.0, signf(hasta.z))
	var medio := desde.lerp(hasta, 0.5) + Vector3.UP * 0.16
	_metal(forge, ACERO)
	Hojas.vara(forge, PackedVector3Array([desde, medio, hasta]) if lod == 0 else PackedVector3Array([desde, hasta]),
		PackedFloat32Array([0.05, 0.04, 0.032]), 4 if lod == 0 else 3)
	forge.beam(hasta - out * 0.12, hasta + out * 0.62 + Vector3.UP * 0.05, 0.28, 0.13)
	forge.paint(Forge.Layer.SMOOTH, TIBIA, Forge.Mode.LAMP, 0, 110).ambient(1.0)
	var a := hasta - out * 0.02 - Vector3.UP * 0.066
	var b := hasta + out * 0.56 - Vector3.UP * 0.027
	var lado := Vector3.UP.cross(out) * 0.11
	forge.quad(a - lado, a + lado, b + lado, b - lado)


## Semáforo de brazo. Se planta en la banqueta del otro lado del crucero, a la derecha de
## quien llega: la luz mira a +Z y el brazo cruza hacia -X, sobre los carriles.
static func semaforo(forge: Forge, lod: int) -> void:
	_poste(forge, lod, 6.0, 0.13)
	_metal(forge, ACERO)
	Hojas.vara(forge, PackedVector3Array([Vector3(0.0, 5.6, 0.0), Vector3(-2.2, 6.02, 0.0), Vector3(CABEZA.x - 0.35, 6.12, 0.0)]),
		PackedFloat32Array([0.08, 0.06, 0.045]), 5 if lod == 0 else 3)
	forge.paint(Forge.Layer.SMOOTH, Color(0.09, 0.09, 0.09)).ambient(0.9, 1.0)
	forge.box(CABEZA, Vector3(0.34, 1.06, 0.26), "")
	if lod > 0:
		return
	forge.beam(CABEZA + Vector3(0.0, 0.5, 0.0), CABEZA + Vector3(0.0, 0.8, 0.0), 0.05, 0.05)
	_respaldo(forge)
	const APAGADAS: Array[Color] = [Color(0.30, 0.05, 0.04), Color(0.32, 0.20, 0.04), Color(0.04, 0.24, 0.12)]
	var marco := forge.xf
	var luces := semaforo_lamps()
	for i: int in 3:
		forge.paint(Forge.Layer.SMOOTH, APAGADAS[i])
		Solidos.disco(forge, luces[i] - Vector3(0.0, 0.0, 0.02), 0.13, 8)
		# Se acuesta el eje de la visera para que mire a +Z.
		forge.xf = marco * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), luces[i])
		forge.paint(Forge.Layer.SMOOTH, Color(0.07, 0.07, 0.07))
		_visera(forge)
		forge.xf = marco


## Centro de las luces roja, ámbar y verde, en el marco del semáforo y mirando a +Z.
static func semaforo_lamps() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i: int in 3:
		out.append(CABEZA + Vector3(0.0, PASO_LUZ * (1 - i), FRENTE_LUZ))
	return out


## Placa oscura que separa la cabeza del cielo.
static func _respaldo(forge: Forge) -> void:
	forge.paint(Forge.Layer.SMOOTH, Color(0.12, 0.12, 0.12))
	forge.box(CABEZA + Vector3(0.0, 0.0, -0.02), Vector3(0.62, 1.32, 0.02), "")


## Media teja sobre cada luz, vista por fuera y por dentro.
static func _visera(forge: Forge) -> void:
	const LADOS := 4
	var base := forge.vertex_count()
	for i: int in LADOS + 1:
		var angle := PI * i / LADOS
		var dir := Vector3(cos(angle), 0.0, -sin(angle))
		for largo: float in [-0.04, 0.20]:
			Hojas.punto(forge, dir * 0.15 + Vector3.UP * largo, dir, Vector2(angle, largo), 0.8)
	for i: int in LADOS:
		var v := base + i * 2
		forge._indices.append_array([v, v + 1, v + 2, v + 2, v + 1, v + 3, v, v + 2, v + 1, v + 2, v + 3, v + 1])
