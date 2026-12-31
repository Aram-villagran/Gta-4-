extends RefCounted
## Patrones de cada prenda sobre un cuerpo (ropa_malla.gd). Medidas en metros del
## cuerpo masculino en cruz, con el frente en +Z.

const Malla := preload("res://scripts/visual/ropa/ropa_malla.gd")
const Tag := Malla.Tag
## Piezas que pinta ropa.gdshader (mismo orden que sus ramas).
enum Part { TEE, SHIRT, JACKET, INNER, PANTS, SHOE, HAIR, LEATHER, METAL, VEST, UNIFORM, FELT }
enum Hair { SHORT, TAIL, BUN, LONG }
const SHORT_SLEEVE := 0.37
const LONG_SLEEVE := 0.69
const RING := 20
const COLLAR := 28

var _m: Malla
var _female := false


func _init(cloth: Malla, female: bool) -> void:
	_m = cloth
	_female = female


## Borde del cuello: baja por delante y sube hacia la nuca y los hombros.
static func neckline(p: Vector3) -> float:
	return 1.488 - 0.3 * (p.z + 0.04) + 0.25 * absf(p.x) + 1.5 * maxf(absf(p.x) - 0.07, 0.0)


## Media abertura de la chamarra: se abre hacia el pecho.
static func opening(y: float) -> float:
	return 0.034 + 0.05 * smoothstep(0.9, 1.45, y)


## Prenda de arriba con su manga y su bajo.
func top(part: int, sleeve: float, hem: float, gap: float, ease_out: float) -> void:
	var open := part == Part.JACKET
	_m.layer(part, gap, _top_shape.bind(ease_out), func(p: Vector3, tag: int) -> float:
		if tag == Tag.HEAD or tag == Tag.FOOT:
			return -1.0
		var keep := minf(p.y - hem, minf(sleeve - absf(p.x), neckline(p) - p.y))
		return minf(keep, absf(p.x) - opening(p.y)) if open and p.z > -0.03 else keep)


## Caída de la tela: ni la cintura ni la manga se pegan al cuerpo.
func _top_shape(p: Vector3, _normal: Vector3, tag: int, ease_out: float) -> Vector3:
	var y := p.y * Malla.NECK / _m.neck
	if absf(p.x) < 0.24 and (tag == Tag.TORSO or tag == Tag.LEG):
		var wide := lerpf(0.198, 0.15 if _female else 0.185, smoothstep(0.92, 1.12, y)) + ease_out
		var deep := (0.112 if _female else 0.12) + ease_out
		if _female and p.z > 0.0:  # la tela cae recta desde el busto
			deep += 0.04 * smoothstep(1.0, 1.2, y)
		elif _female:
			deep += 0.035 * smoothstep(1.16, 1.0, y)
		var flat := Vector2(p.x / wide, (p.z + 0.02) / deep)
		var most := lerpf(1.0, 2.0, smoothstep(1.05, 1.15, y)) if _female and p.z > 0.0 else 1.0
		var grow := 1.0 / clampf(flat.length(), 0.3, most)
		grow = lerpf(grow, 1.0, smoothstep(1.34, 1.44, y))
		return Vector3(p.x * grow, p.y, (p.z + 0.02) * grow - 0.02)
	return _sleeve(p, ease_out) if tag == Tag.ARM or tag == Tag.HAND else p


## Manga: tubo que se afina del codo al puño.
func _sleeve(p: Vector3, ease_out: float) -> Vector3:
	var elbow: Vector3 = _m.joints["lowerarm_l"]
	var hand: Vector3 = _m.joints["hand_l"]
	var x := absf(p.x)
	var down := clampf(inverse_lerp(elbow.x, hand.x, x), 0.0, 1.0)
	var axis := elbow.lerp(hand, down)
	axis.x = p.x
	var least := lerpf(0.046, 0.034, down) * (0.88 if _female else 1.0) + ease_out
	var arm := p - axis
	var length := maxf(arm.length(), 0.01)
	var wanted := clampf(length, least, least + lerpf(0.03, 0.008, down))
	return axis + arm * lerpf(1.0, wanted / length, smoothstep(0.24, 0.34, x))


## Cuello vuelto: una banda cerrada que nace en el borde de la prenda y se arrima
## al cuello. Por delante (`open`, en radianes) se hunde bajo la tela: la abertura.
func collar(part: int, height: float, lean: float, open: float) -> void:
	var loops := []
	for spec: Array in [[0.0, 0.026, -0.7], [lean * 0.4, 0.026, 0.4], [lean, 0.012, 1.0],
			[lean, 0.004, 0.97], [0.0, 0.002, 0.0]]:
		var loop := PackedVector3Array()
		for k in COLLAR:
			var a := wrapf(TAU * k / float(COLLAR), -PI, PI)
			var shut := smoothstep(open, open + 0.35, absf(a))
			var edge := _rim(a)
			var out := Vector3(sin(a), 0.0, cos(a))
			edge += out * (float(spec[1]) - float(spec[0]) - 0.035 * (1.0 - shut))
			edge.y += float(spec[2]) * height * shut - 0.02 * (1.0 - shut)
			loop.append(edge)
		loops.append(loop)
	_m.rings(part, loops, [["spine_03", "neck_01", 0.35], ["spine_03", "neck_01", 0.5],
		["spine_03", "neck_01", 0.65], ["spine_03", "neck_01", 0.65], ["spine_03", "neck_01", 0.35]])


## Punto del borde del cuello en el ángulo `a` (0 = frente), medido en el cuerpo.
func _rim(a: float) -> Vector3:
	var sum := Vector3.ZERO
	var total := 0.0001
	for i in _m.soft.size():
		var p := _m.soft[i]
		if absf(p.x) > 0.15 or absf(p.y - _m.neck) > 0.12:
			continue
		var apart := absf(angle_difference(atan2(p.x, p.z + 0.045), a)) / 0.3
		var q := _m.fitted(p)
		var w := maxf(1.0 - apart, 0.0) * maxf(1.0 - absf(neckline(q) - q.y) / 0.02, 0.0)
		sum += Vector3(Vector2(p.x, p.z + 0.045).length(), p.y, 0.0) * w
		total += w
	var r := sum / total
	var at := Vector3(sin(a) * r.x, r.y, cos(a) * r.x - 0.045)
	var hem := at + Vector3(sin(a), 0.0, cos(a)) * 0.018  # la tela va separada de la piel
	at.y = minf(neckline(hem) * _m.neck / Malla.NECK, r.y + 0.006)
	return at


## Camiseta interior que asoma por la chamarra abierta.
func inner() -> void:
	_m.layer(Part.INNER, 0.01, _top_shape.bind(0.006 if _female else -0.05), func(p: Vector3, tag: int) -> float:
		if tag == Tag.ARM or tag == Tag.HAND or tag == Tag.HEAD:
			return -1.0
		var side := maxf(p.z + 0.06, p.y - 1.38)
		return minf(minf(p.y - 0.9, neckline(p) + 0.012 - p.y), minf(side, 0.17 - absf(p.x))))


func pants(loose: float) -> void:
	_m.layer(Part.PANTS, 0.013, _leg_shape.bind(loose), func(p: Vector3, tag: int) -> float:
		if tag == Tag.ARM or tag == Tag.HAND:
			return -1.0
		return minf(1.026 - p.y, p.y - 0.032))


func _leg_shape(p: Vector3, _normal: Vector3, _tag: int, loose: float) -> Vector3:
	if p.y > 0.8:
		return p
	var calf: Vector3 = _m.joints["calf_l"]
	var foot: Vector3 = _m.joints["foot_l"]
	var down := clampf(inverse_lerp(calf.y, foot.y, p.y), 0.0, 1.0)
	var axis := Vector3(calf.x * signf(p.x), p.y, lerpf(calf.z, foot.z + 0.012, down))
	var radius := lerpf(0.08, 0.07, down) + loose
	var arm := p - axis
	# Sobre el pie la pernera cae recta: no sigue al empeine.
	var most := lerpf(1.0, radius + 0.012, smoothstep(0.58, 0.4, p.y))
	var length := clampf(arm.length(), minf(radius, most), most)
	# El talón del zapato sobresale por detrás del tobillo: el bajo lo cubre.
	axis.z += minf(arm.normalized().z, 0.0) * 0.03 * smoothstep(0.3, 0.1, p.y)
	return axis + arm.normalized() * lerpf(length, arm.length(), smoothstep(0.68, 0.8, p.y))


## Calzado completo: empeine, puntera y suela en anillos de talón a punta.
func shoes() -> void:
	var at := [-0.16, -0.152, -0.125, -0.06, 0.0, 0.06, 0.11, 0.142, 0.158, 0.161]
	var wide := [0.001, 0.034, 0.041, 0.04, 0.044, 0.051, 0.049, 0.038, 0.02, 0.001]
	var tall := [0.04, 0.08, 0.1, 0.112, 0.094, 0.07, 0.058, 0.048, 0.036, 0.02]
	var size := 0.95 if _female else 1.0
	for side: String in ["l", "r"]:
		var foot: Vector3 = _m.joints["foot_" + side]
		var loops := []
		var rig := []
		for i in at.size():
			var loop := PackedVector3Array()
			var lift: float = tall[i]
			for k in 16:
				var c := cos(TAU * k / 16.0)
				var s := sin(TAU * k / 16.0)
				var x: float = wide[i] * signf(c) * pow(absf(c), 0.6) * (1.06 if s < -0.3 else 1.0)
				loop.append(Vector3(foot.x + x * size,
					-0.0095 + lift * (0.5 + 0.5 * signf(s) * pow(absf(s), 0.6)), at[i] * size))
			loops.append(loop)
			rig.append(["foot_" + side, "ball_" + side, smoothstep(0.02, 0.09, at[i])])
		_m.rings(Part.SHOE, loops, rig)


## Línea del pelo: frente, sien, patilla y nuca, respecto al hueso de la cabeza.
func _hairline(p: Vector3) -> float:
	var y: float = p.y - _m.joints["Head"].y
	var edge := lerpf(0.035, 0.105, smoothstep(-0.055, -0.025, p.z))
	edge = lerpf(edge, 0.15, smoothstep(-0.005, 0.035, p.z))
	edge = lerpf(edge, 0.168, smoothstep(0.04, 0.075, p.z))
	return y - edge


func hair(kind: int, volume: float) -> void:
	var low := kind == Hair.LONG
	var shape := func(p: Vector3, normal: Vector3, _tag: int) -> Vector3:
		var edge := _hairline(p)
		var wave := sin(p.x * 95.0 + p.z * 40.0) * sin(p.z * 80.0) * 0.003
		var crown := smoothstep(0.02, 0.11, edge) * (0.6 + 0.4 * smoothstep(-0.06, 0.06, p.z))
		return p + normal * (smoothstep(-0.002, 0.022, edge) * (0.006 + volume * crown) + wave * crown)
	_m.layer(Part.HAIR, 0.0, shape, func(p: Vector3, tag: int) -> float:
		return _hairline(p * Vector3(1.0, _m.neck / Malla.NECK, 1.0)) if tag == Tag.HEAD else -1.0, false)
	if low:
		_drape([[0.13, 0.09, 0.075], [0.06, 0.1, 0.085], [-0.03, 0.105, 0.085], [-0.12, 0.09, 0.07], [-0.15, 0.06, 0.055]])
	elif kind == Hair.TAIL:
		_lock([[0.14, -0.085, 0.012], [0.145, -0.115, 0.024], [0.11, -0.145, 0.034],
			[0.03, -0.155, 0.036], [-0.06, -0.15, 0.028], [-0.12, -0.145, 0.008]])
	elif kind == Hair.BUN:
		_lock([[0.115, -0.115, 0.01], [0.125, -0.12, 0.038], [0.155, -0.13, 0.048],
			[0.185, -0.12, 0.036], [0.195, -0.11, 0.008]])


## Mechón cerrado que cuelga de la cabeza: [altura, fondo, radio] por anillo.
func _lock(path: Array) -> void:
	var loops := []
	for knot: Array in path:
		loops.append(_ellipse(knot[0], knot[2], knot[2], knot[1], 10))
	_m.rings(Part.HAIR, loops, [["Head", "Head", 0.0]])


## Melena suelta por detrás del cuello: [altura, semiancho, fondo] por anillo.
func _drape(path: Array) -> void:
	var loops := []
	for knot: Array in path:
		loops.append(_ellipse(knot[0], knot[1], knot[2] * 0.62, -0.075, 14))
	_m.rings(Part.HAIR, loops, [["Head", "Head", 0.0], ["Head", "Head", 0.0],
		["Head", "neck_01", 0.3], ["neck_01", "spine_03", 0.4], ["neck_01", "spine_03", 0.6]])


## Elipse horizontal alrededor de la cabeza, `up` metros sobre su hueso.
func _ellipse(up: float, rx: float, rz: float, z: float, count := RING) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in count:
		var a := TAU * k / float(count)
		out.append(Vector3(sin(a) * rx, _m.joints["Head"].y + up, cos(a) * rz + z))
	return out


## Sombrero vaquero de fieltro, con ala levantada a los lados y copa hundida.
func cowboy_hat() -> void:
	var loops := []
	# [altura, semiancho, semifondo, cuánto sube el lado]
	for knot: Array in [[0.148, 0.086, 0.108, 0.0], [0.146, 0.13, 0.155, 0.012],
			[0.146, 0.168, 0.2, 0.052], [0.151, 0.17, 0.202, 0.053], [0.153, 0.13, 0.155, 0.013],
			[0.156, 0.091, 0.113, 0.0], [0.215, 0.085, 0.108, 0.0], [0.262, 0.072, 0.095, 0.0],
			[0.268, 0.058, 0.08, 0.0], [0.25, 0.03, 0.05, 0.0], [0.248, 0.002, 0.03, 0.0]]:
		var loop := _ellipse(knot[0], knot[1], knot[2], -0.006)
		for i in loop.size():
			loop[i].y += knot[3] * pow(absf(loop[i].x) / knot[1], 2.0) - knot[3] * 0.25
		loops.append(loop)
	_m.rings(Part.FELT, loops, [["Head", "Head", 0.0]])
	_m.rings(Part.LEATHER, [_ellipse(0.157, 0.094, 0.116, -0.006), _ellipse(0.176, 0.092, 0.114, -0.006)],
		[["Head", "Head", 0.0]])


## Gorra con visera al frente.
func cap() -> void:
	var loops := []
	for knot: Array in [[0.142, 0.087, 0.108, 0.0], [0.13, 0.088, 0.11, 0.088], [0.135, 0.089, 0.111, 0.088],
			[0.146, 0.09, 0.111, 0.0], [0.185, 0.089, 0.109, 0.0], [0.215, 0.078, 0.094, 0.0],
			[0.236, 0.05, 0.06, 0.0], [0.242, 0.004, 0.005, 0.0]]:
		var loop := _ellipse(knot[0], knot[1], knot[2], -0.006)
		for i in loop.size():
			var ahead := maxf(cos(TAU * i / float(RING)), 0.0)
			loop[i].z += knot[3] * minf(ahead * 1.5, 1.0) * smoothstep(0.1, 0.45, ahead)
			loop[i].y -= 0.0 if knot[3] == 0.0 else 0.012 * (1.0 - ahead)
		loops.append(loop)
	_m.rings(Part.FELT, loops, [["Head", "Head", 0.0]])


## Cinturón de servicio con funda, radio y portacargadores.
func duty_belt() -> void:
	_m.layer(Part.LEATHER, 0.03, _top_shape.bind(0.012), func(p: Vector3, tag: int) -> float:
		return minf(p.y - 0.965, 1.022 - p.y) if tag == Tag.TORSO or tag == Tag.LEG else -1.0)
	var k := _m.neck / Malla.NECK
	_m.box(Part.LEATHER, Vector3(-0.232, 0.935 * k, -0.02), Vector3(0.036, 0.17, 0.07), "pelvis")
	_m.box(Part.LEATHER, Vector3(-0.236, 1.03 * k, -0.035), Vector3(0.026, 0.05, 0.04), "pelvis")
	_m.box(Part.LEATHER, Vector3(0.23, 1.0 * k, -0.03), Vector3(0.036, 0.11, 0.055), "pelvis")
	_m.box(Part.LEATHER, Vector3(0.115, 0.99 * k, 0.107), Vector3(0.075, 0.07, 0.03), "pelvis")
	_m.box(Part.METAL, Vector3(0.0, 0.993 * k, 0.137), Vector3(0.05, 0.04, 0.008), "pelvis")


## Chaleco balístico sobre la camisa, con tirantes en los hombros.
func vest() -> void:
	_m.layer(Part.VEST, 0.04, _top_shape.bind(0.03), func(p: Vector3, tag: int) -> float:
		if tag == Tag.HAND or tag == Tag.HEAD:
			return -1.0
		var wide := lerpf(0.26, 0.165, smoothstep(1.2, 1.36, p.y))
		var hole := maxf(neckline(p) - 0.035 - p.y, absf(p.x) - 0.125)
		return minf(minf(p.y - 1.04, hole), wide - absf(p.x)))
