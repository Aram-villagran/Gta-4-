extends RefCounted
## Pintura sobre el asfalto: pasos peatonales, líneas de alto, flechas, juntas del
## puente, parches y registros. Todo va de 8 a 14 mm sobre el piso.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const Map := preload("res://scripts/corridor/corridor_map.gd")
const Layout := preload("res://scripts/corridor/ground/road_layout.gd")
const Outline := preload("res://scripts/corridor/ground/outline.gd")
const Surface := preload("res://scripts/corridor/ground/road_surface.gd")

const WHITE := Color(0.80, 0.79, 0.74)
const YELLOW := Color(0.86, 0.60, 0.12)
const TAR := Color(0.10, 0.10, 0.11)
const PATCH := Color(0.52, 0.52, 0.55)
const LIFT := 0.014
const BRIDGE_JOINTS: Array[float] = [-42.0, -14.0, 14.0, 42.0]


static func build(forge: Forge, area: Rect2) -> void:
	forge.ambient(1.0, 1.0)
	for i: int in Map.ROADS.size():
		var road: Array = Map.ROADS[i]
		if road[5] == "Glorieta" or not Map.road_rect(road).intersects(area):
			continue
		for span: PackedFloat32Array in Layout.spans(i):
			for end: int in 2:
				if span[2 + end] == Layout.End.JUNCTION:
					_crossing(forge, area, road, span[end], 1.0 if end == 0 else -1.0)
			_wear(forge, area, road, span)
		if road[4] == Map.Road.PUENTE:
			for joint: float in BRIDGE_JOINTS:
				_mark(forge, area, road, Vector2(-8.0, 8.0), Vector2(-4760.0 + joint - 0.12, -4760.0 + joint + 0.12), TAR)
	if Layout.RING.intersects(area):
		_dashes(forge, area, 0.35, 0.16, 1000.0, YELLOW)
		_dashes(forge, area, 5.2, 0.13, 5.0, WHITE)
		_dashes(forge, area, 10.4, 0.14, 1000.0, WHITE)


static func _mark(forge: Forge, area: Rect2, road: Array, across: Vector2, along: Vector2, color: Color) -> void:
	forge.paint(Forge.Layer.ASPHALT, color, Forge.Mode.PAINT)
	var from := minf(along.x, along.y)
	var r := Layout.strip(road, across.x, across.y, from, maxf(along.x, along.y)).intersection(area)
	Surface.floor_quad(forge, r, LIFT)


## Paso de cebra y línea de alto en la boca de un tramo. `inward` se aleja del crucero.
static func _crossing(forge: Forge, area: Rect2, road: Array, edge: float, inward: float) -> void:
	var half: float = Map.HALF[road[4]]
	var bars := floori((half * 2.0 - 1.0) / 1.15)
	var from := -bars * 1.15 * 0.5 + 0.3
	for i: int in bars:
		var x := from + i * 1.15
		_mark(forge, area, road, Vector2(x, x + 0.55), Vector2(edge + inward * 0.8, edge + inward * 3.6), WHITE)
	# Se circula por la derecha: la línea de alto solo cierra los carriles que llegan.
	var side := inward if road[0] == Map.NS else -inward
	var inner := maxf(Map.MEDIAN[road[4]], 0.2) + 0.1
	var outer := inner + Map.LANES[road[4]] * Map.LANE_WIDTH - 0.3
	var stop := Vector2(inner, outer) if side > 0.0 else Vector2(-outer, -inner)
	_mark(forge, area, road, stop, Vector2(edge + inward * 4.7, edge + inward * 5.2), WHITE)
	if not Layout.is_split(road[4]):
		return
	for lane: int in Map.LANES[road[4]]:
		_arrow(forge, area, road, side * Map.lane_offset(road[4], lane), edge + inward * 15.0, inward)


static func _arrow(forge: Forge, area: Rect2, road: Array, x: float, at: float, inward: float) -> void:
	_mark(forge, area, road, Vector2(x - 0.08, x + 0.08), Vector2(at, at - inward * 2.4), WHITE)
	var tip := at - inward * 3.8
	var base := at - inward * 2.4
	var plan := PackedVector2Array([Vector2(x - 0.35, base), Vector2(x + 0.35, base), Vector2(x, tip)])
	for i: int in 3:
		plan[i] = plan[i] + Vector2(road[1], 0.0) if road[0] == Map.NS else Vector2(plan[i].y, plan[i].x + road[1])
	if area.has_point(plan[2]):
		forge.polygon(plan, LIFT)


## Bacheo, grietas selladas y tapas de registro repartidas sin repetirse.
static func _wear(forge: Forge, area: Rect2, road: Array, span: PackedFloat32Array) -> void:
	var body := Layout.body(span)
	var gap := 90.0 if road[4] == Map.Road.CARRETERA else 45.0
	var s := body.x + 9.0
	while s < body.y - 6.0:
		var pick := Layout.chance(road[1] + road[0] * 31.0, s)
		var lane := Map.lane_offset(road[4], 0) * (1.0 if pick > 0.5 else -1.0)
		if pick < 0.42:
			_patch(forge, area, road, lane, s, pick)
		elif pick < 0.78:
			_crack(forge, area, road, s, pick)
		elif road[4] != Map.Road.PUENTE:
			_manhole(forge, area, road, lane, s)
		s += gap * (0.6 + pick * 0.8)


static func _patch(forge: Forge, area: Rect2, road: Array, x: float, s: float, pick: float) -> void:
	forge.paint(Forge.Layer.ASPHALT, PATCH)
	var wide := 0.7 + pick * 1.4
	Surface.floor_quad(forge, Layout.strip(road, x - wide, x + wide * 0.6, s, s + 1.2 + pick * 9.0).intersection(area), 0.008)


static func _crack(forge: Forge, area: Rect2, road: Array, s: float, pick: float) -> void:
	var half: float = Map.HALF[road[4]] - 0.3
	var inner: float = Map.MEDIAN[road[4]] + 0.1
	for i: int in 4:
		var x := inner + (half - inner) * i * 0.25
		var bend := s + sin(i * 2.4 + pick * 40.0) * 0.16
		_mark(forge, area, road, Vector2(x, x + (half - inner) * 0.25), Vector2(bend, bend + 0.05), TAR)


static func _manhole(forge: Forge, area: Rect2, road: Array, x: float, s: float) -> void:
	var c := Vector2(road[1] + x, s) if road[0] == Map.NS else Vector2(s, road[1] + x)
	if not area.has_point(c):
		return
	var plan := PackedVector2Array()
	for i: int in 8:
		plan.append(c + Vector2.from_angle(TAU * i / 8.0) * 0.36)
	forge.paint(Forge.Layer.SMOOTH, Color(0.22, 0.21, 0.20), Forge.Mode.METAL, 150, 150)
	forge.polygon(plan, LIFT)


## Raya que da la vuelta a la isla de la glorieta a `off` metros de su guarnición.
static func _dashes(forge: Forge, area: Rect2, off: float, width: float, dash: float, color: Color) -> void:
	var corners := Outline.rect_corners(Layout.ISLAND.grow(off))
	var radius := Layout.ISLAND_RADIUS + off
	var radii := PackedFloat32Array([radius, radius, radius, radius])
	var wide := PackedFloat32Array([9.0, 9.0, 9.0, 9.0])
	var outer := Outline.loop(corners, wide, radii, 0.0)
	var inner := Outline.loop(corners, wide, radii, width)
	forge.paint(Forge.Layer.ASPHALT, color, Forge.Mode.PAINT)
	# El patrón se mide a lo largo del contorno para que la curva no parta las rayas.
	var run := 0.0
	for i: int in outer.size():
		var j := (i + 1) % outer.size()
		var length := outer[i].distance_to(outer[j])
		var at := 0.0
		while at < length - 0.001:
			var phase := fposmod(run + at, dash * 2.0)
			var on := phase < dash or dash > 100.0
			var next := minf(length, at + minf(dash, 5.0) - fposmod(phase, minf(dash, 5.0)))
			next = maxf(next, at + 0.01)
			var a := at / length
			var b := next / length
			var mid := outer[i].lerp(outer[j], (a + b) * 0.5)
			# La raya de la orilla se abre frente a las dos bocas de la avenida.
			var mouth := off > 8.0 and absf(mid.x) < Map.HALF[Map.Road.AVENIDA] + 2.0
			if on and not mouth and area.has_point(mid):
				_ribbon(forge, outer[i].lerp(outer[j], a), outer[i].lerp(outer[j], b), inner[i].lerp(inner[j], b), inner[i].lerp(inner[j], a))
			at = next
		run += length


static func _ribbon(forge: Forge, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	forge.quad(Vector3(a.x, LIFT, a.y), Vector3(b.x, LIFT, b.y), Vector3(c.x, LIFT, c.y), Vector3(d.x, LIFT, d.y))
