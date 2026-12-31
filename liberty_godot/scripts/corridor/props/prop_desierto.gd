extends RefCounted
## Siembra del desierto: rejilla con sacudida, raleada con ruido para que haya manchones
## y claros. Nada cae en vialidad, agua, manzana ni predio de monumento.

const Map := preload("res://scripts/corridor/corridor_map.gd")
const Blocks := preload("res://scripts/corridor/city_blocks.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Shape := preload("res://scripts/corridor/ground/terrain_shape.gd")

const PASO := 12.5
## Deja 4 m entre ejes vecinos: dos plantas nunca se enciman.
const SACUDE := 0.68
const TOPE := 260
## Distancia mínima al eje de la carretera, contada desde el acotamiento de 12.5 m.
const LIBRE := 4.5
const CRUZ_CADA := 900.0

static var _manchas: FastNoiseLite


static func siembra(out: Dictionary[StringName, PackedFloat32Array], area: Rect2) -> void:
	if _manchas == null:
		_manchas = FastNoiseLite.new()
		_manchas.seed = 45
		_manchas.frequency = 0.011
	var vedas := _vedas(area)
	var puestas := 0
	var lado := roundi(Map.CELL / PASO)
	for i: int in lado * lado:
		# Salto coprimo: si se llega al tope, el recorte queda repartido y no es una franja.
		var k := (i * 7) % (lado * lado)
		var x := area.position.x + (k % lado + 0.5) * PASO
		var z := area.position.y + (floorf(float(k) / lado) + 0.5) * PASO
		x += (Layout.chance(x, z) - 0.5) * PASO * SACUDE
		z += (Layout.chance(z, x) - 0.5) * PASO * SACUDE
		var densidad := 0.42 + _manchas.get_noise_2d(x, z) * 0.75
		if puestas < TOPE and Layout.chance(x + 7.0, z) < densidad and not _vedado(vedas, x, z):
			_planta(out, x, z)
			puestas += 1
	_cruces(out, area)


## Rectángulos prohibidos que tocan la celda, ya con su holgura.
static func _vedas(area: Rect2) -> Array[Rect2]:
	var todas: Array[Rect2] = [Map.CHANNEL.grow(3.0), Layout.LAKE.grow(3.0), Layout.STOP_PAD.grow(3.0), Layout.PLAZA,
		Layout.TOLL_PAD.grow_individual(4.0, Layout.TOLL_TAPER, 4.0, Layout.TOLL_TAPER)]
	for agua: Rect2 in Map.WATER_RECT:
		todas.append(agua.grow(3.0))
	for predio: Rect2 in Map.RESERVED:
		todas.append(predio)
	for road: Array in Map.ROADS:
		todas.append(Map.road_rect(road, maxf(LIBRE, Map.WALK[road[4]] + 1.0)))
	for block: Dictionary in Blocks.all():
		todas.append((block["curb"] as Rect2).grow(1.5))
	return todas.filter(func(r: Rect2) -> bool: return r.intersects(area))


static func _vedado(vedas: Array[Rect2], x: float, z: float) -> bool:
	for r: Rect2 in vedas:
		if r.has_point(Vector2(x, z)):
			return true
	return false


## La gobernadora domina. Las demás salen en colonias según otra zona del mismo ruido.
static func _planta(out: Dictionary[StringName, PackedFloat32Array], x: float, z: float) -> void:
	var colonia := _manchas.get_noise_2d(x * 0.6 + 900.0, z * 0.6)
	var azar := Layout.chance(x, z + 3.0)
	var especie := &"gobernadora"
	if azar < 0.08:
		especie = &"mezquite"
	elif azar < 0.40:
		especie = &"nopal" if colonia > 0.12 else (&"ocotillo" if colonia < -0.12 else &"yuca")
	var escala := lerpf(0.7, 1.35, Layout.chance(x + 5.0, z)) * (0.62 if especie == &"mezquite" else 1.0)
	var lista: PackedFloat32Array = out.get(especie, PackedFloat32Array())
	lista.append_array([x, Shape.near(x, z), z, azar * 97.0, escala])
	out[especie] = lista


## Barda con cruz a la orilla de la carretera, de cara al que pasa.
static func _cruces(out: Dictionary[StringName, PackedFloat32Array], area: Rect2) -> void:
	var z := ceilf(area.position.y / CRUZ_CADA) * CRUZ_CADA + 130.0
	z -= CRUZ_CADA if z - CRUZ_CADA >= area.position.y else 0.0
	if z >= area.end.y or z < Map.Z_JUAREZ + 100.0 or z > Map.Z_CHIHUAHUA - 100.0:
		return
	var lado := 1.0 if Layout.chance(z, 1.0) > 0.5 else -1.0
	var p := Vector2(lado * 18.5, z)
	if area.has_point(p) and not _vedado(_vedas(area), p.x, p.y):
		out[&"barda_cruz"] = PackedFloat32Array([p.x, 0.0, p.y, -lado * PI * 0.5, 1.0])
