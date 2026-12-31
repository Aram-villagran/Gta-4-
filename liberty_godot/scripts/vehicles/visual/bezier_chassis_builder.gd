class_name BezierChassisBuilder
extends RefCounted
## Levanta la carrocería por estaciones a lo largo del coche: cada estación es
## media sección (faldón, costado, cintura, luna, techo) que se refleja al otro
## lado. Chapa, lunas, faros, juntas de puerta y pasos de rueda salen de la
## misma malla, marcados con el color de vértice de BodySink.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const FaceBuilder := preload("res://scripts/vehicles/visual/body_face_builder.gd")
const ROWS := 10
const ARCH_GAP := 1.16
const ARCH_STEPS := 8
const LAMP_BAND := 0.15
const LAMP_WRAP := 0.2
const SEAM := 0.007
const MIN_GAP := 0.012
const MAX_GAP := 0.32
## Coseno a partir del cual dos paneles vecinos comparten sombreado suave.
const SMOOTH_DOT := 0.62


static func build_chassis_mesh(profile: BezierBodyProfile) -> ArrayMesh:
	var sink := BodySink.new()
	append_to(sink, profile)
	return sink.commit()


static func append_to(sink: BodySink, profile: BezierBodyProfile) -> void:
	var stations := _stations(profile)
	var grid: Array[PackedVector3Array] = []
	for z in stations:
		grid.append(section(profile, z))
	_append_skin(sink, profile, stations, grid)
	_append_floor(sink, profile, grid)
	FaceBuilder.append(sink, profile, grid[0], -1.0)
	FaceBuilder.append(sink, profile, grid[grid.size() - 1], 1.0)


## Estaciones: puntos de la silueta, bordes de luna y puerta y arcos de rueda.
static func _stations(profile: BezierBodyProfile) -> PackedFloat32Array:
	var forced := PackedFloat32Array()
	var hl := profile.half_length_m
	for axle: float in [profile.front_axle_z, profile.rear_axle_z]:
		if absf(axle) < hl:
			forced.append_array(_arch_stations(axle, profile.wheel_radius_m * ARCH_GAP))
	for window: Array in profile.shape["windows"]:
		forced.append_array([float(window[0]) * hl, float(window[1]) * hl])
	for seam: float in profile.shape["seams"]:
		forced.append_array([seam * hl - SEAM, seam * hl + SEAM])
	for edge: float in profile.shape.get("bed", []):
		forced.append_array([edge * hl - 0.02, edge * hl + 0.02])
	forced.append_array([-hl, -hl + LAMP_WRAP, hl - LAMP_WRAP, hl])
	var loose := PackedFloat32Array()
	var line := profile.line_points()
	for i in range(3, line.size() - 1, 3):
		loose.append(line[i].x)
	for i in range(BezierBodyProfile.LINE_STEPS, line.size() - 1, BezierBodyProfile.LINE_STEPS):
		loose.append(line[i].x)
	return _merge(forced, loose)


static func _arch_stations(axle: float, radius: float) -> PackedFloat32Array:
	var points := PackedFloat32Array([axle - radius - 0.004, axle + radius + 0.004])
	for i in ARCH_STEPS + 1:
		points.append(axle - radius * cos(PI * float(i) / float(ARCH_STEPS)))
	return points


static func _merge(forced: PackedFloat32Array, loose: PackedFloat32Array) -> PackedFloat32Array:
	forced.sort()
	for z in loose:
		var near := forced.bsearch(z)
		if (near > 0 and z - forced[near - 1] < MIN_GAP) \
				or (near < forced.size() and forced[near] - z < MIN_GAP):
			continue
		forced.insert(near, z)
	var result := PackedFloat32Array()
	for z in forced:
		if not result.is_empty():
			var gap := z - result[result.size() - 1]
			if gap < 0.002:
				continue
			for extra in int(gap / MAX_GAP):
				result.append(z - gap + gap * float(extra + 1) / float(int(gap / MAX_GAP) + 1))
		result.append(z)
	return result


## Borde inferior: faldón recto y arco circular sobre cada eje.
static func lower_edge(profile: BezierBodyProfile, z: float) -> float:
	var radius := profile.wheel_radius_m * ARCH_GAP
	var low := profile.sill_m
	for axle: float in [profile.front_axle_z, profile.rear_axle_z]:
		var dz := absf(z - axle)
		if dz <= radius + 0.001:
			low = maxf(low, profile.axle_height_m + sqrt(maxf(radius * radius - dz * dz, 0.0)))
	return low


## Media sección derecha en z, del faldón al centro del techo.
static func section(profile: BezierBodyProfile, z: float) -> PackedVector3Array:
	var top := profile.height_at(z)
	var shoulder := minf(profile.belt_height_m + z * 0.012, top - 0.035)
	var low := minf(lower_edge(profile, z), shoulder - LAMP_BAND - 0.04)
	var width := profile.half_width_m * _plan(profile, z)
	var rise := top - shoulder
	var cabin := clampf(rise / maxf(profile.height_m - profile.belt_height_m, 0.1), 0.0, 1.0)
	var rail := width * lerpf(0.90, float(profile.shape["tumble"]), cabin)
	var base := width * 0.95
	var crown := profile.roof_crown_m * (1.0 - 0.35 * cabin)
	var lamp := shoulder - LAMP_BAND
	var points := PackedVector3Array([
		Vector3(width * 0.955, low, z), Vector3(width * 0.997, lerpf(low, lamp, 0.55), z),
		Vector3(width, lamp, z), Vector3(width * 0.978, shoulder, z),
		Vector3(lerpf(base, rail, 0.10), shoulder + rise * 0.10, z),
		Vector3(lerpf(base, rail, 0.86), shoulder + rise * 0.86, z),
		Vector3(rail * 0.985, top - 0.022 * cabin - 0.006, z),
		Vector3(rail * 0.88, top + crown * 0.35, z),
		Vector3(rail * 0.45, top + crown * 0.85, z), Vector3(0.0, top + crown, z)])
	if _in_bed(profile, z):
		_sink_bed(points, profile, width, top)
	for i in points.size():
		points[i] += profile.origin
	return points


## Caja de la pickup: pared interior y piso hundidos entre las bordas.
static func _sink_bed(points: PackedVector3Array, profile: BezierBodyProfile, width: float,
		top: float) -> void:
	var z := points[0].z
	var floor_y := profile.axle_height_m + profile.wheel_radius_m * 0.75
	points[6] = Vector3(width * 0.93, top, z)
	points[7] = Vector3(width * 0.84, top, z)
	points[8] = Vector3(width * 0.83, floor_y, z)
	points[9] = Vector3(0.0, floor_y, z)


static func _in_bed(profile: BezierBodyProfile, z: float) -> bool:
	var bed: Array = profile.shape.get("bed", [])
	return not bed.is_empty() and z > float(bed[0]) * profile.half_length_m \
		and z < float(bed[1]) * profile.half_length_m


## Vista en planta: las esquinas se cierran hacia el morro y la cola.
static func _plan(profile: BezierBodyProfile, z: float) -> float:
	var taper: float = profile.shape.get("taper", 0.13)
	var reach := profile.half_length_m * 0.30
	var s := clampf((absf(z) - profile.half_length_m + reach) / reach, 0.0, 1.0)
	return 1.0 - taper * (1.0 if z < 0.0 else 0.7) * pow(s, 2.4)


static func _append_skin(sink: BodySink, profile: BezierBodyProfile,
		stations: PackedFloat32Array, grid: Array[PackedVector3Array]) -> void:
	var faces := _face_normals(grid)
	for i in grid.size() - 1:
		var mid := (stations[i] + stations[i + 1]) * 0.5
		for r in ROWS - 1:
			var part := _part(profile, mid, r, stations[i + 1] - stations[i])
			var p := PackedVector3Array([grid[i][r], grid[i + 1][r], grid[i + 1][r + 1], grid[i][r + 1]])
			var n := PackedVector3Array([_smooth(faces, i, r, 0, 0), _smooth(faces, i, r, 1, 0),
				_smooth(faces, i, r, 1, 1), _smooth(faces, i, r, 0, 1)])
			sink.quad(p, n, part)
			sink.quad(_mirror(p), _mirror(n), BodySink.LEFT if part == BodySink.RIGHT else part)


static func _mirror(points: PackedVector3Array) -> PackedVector3Array:
	var result := points.duplicate()
	for i in result.size():
		result[i].x = -result[i].x
	return result


static func _face_normals(grid: Array[PackedVector3Array]) -> Array[PackedVector3Array]:
	var faces: Array[PackedVector3Array] = []
	for i in grid.size() - 1:
		var row := PackedVector3Array()
		for r in ROWS - 1:
			row.append((grid[i + 1][r + 1] - grid[i][r]).cross(grid[i][r + 1] - grid[i + 1][r]) * -1.0)
		faces.append(row)
	return faces


## Media ponderada de los paneles que tocan la esquina, salvo aristas vivas.
static func _smooth(faces: Array[PackedVector3Array], i: int, r: int, di: int, dr: int) -> Vector3:
	var own := faces[i][r].normalized()
	var total := faces[i][r]
	for a: int in [i + di - 1, i + di]:
		for b: int in [r + dr - 1, r + dr]:
			if a < 0 or a >= faces.size() or b < 0 or (a == i and b == r):
				continue
			var other := faces[a][mini(b, ROWS - 2)]
			if b == ROWS - 1:
				other.x = -other.x
			if other.normalized().dot(own) > SMOOTH_DOT:
				total += other
	return total.normalized() if total.length_squared() > 1.0e-12 else Vector3.UP


## Pieza a la que pertenece cada panel del costado o del techo.
static func _part(profile: BezierBodyProfile, z: float, row: int, gap: float) -> Color:
	var hl := profile.half_length_m
	if row < 4 and gap < SEAM * 2.5:
		for seam: float in profile.shape["seams"]:
			if absf(z - seam * hl) < SEAM:
				return BodySink.DARK
	if row == 2 and absf(z) > hl - LAMP_WRAP and hl < 9.0:
		return _wrap_lamp(profile, z)
	if row == 0 and profile.shape.get("cladding", false):
		return BodySink.TRIM
	if _in_bed(profile, z):
		return BodySink.PAINT if row < 6 else BodySink.TRIM
	if row == 4:
		return _side_glass(profile, z)
	if row >= 7:
		return _screen(profile, z)
	return BodySink.PAINT


static func _wrap_lamp(profile: BezierBodyProfile, z: float) -> Color:
	var layout: Dictionary = profile.shape["front" if z < 0.0 else "rear"]
	var letter := str(layout["rows"][3]).substr(3, 1)
	return FaceBuilder.color_of(letter, 1.0)


static func _side_glass(profile: BezierBodyProfile, z: float) -> Color:
	var windows: Array = profile.shape["windows"]
	var u := z / profile.half_length_m
	for window: Array in windows:
		if u > float(window[0]) and u < float(window[1]):
			return BodySink.GLASS
	var inside: bool = u > float(windows[0][0]) and u < float(windows[-1][1])
	return BodySink.DARK if inside else BodySink.PAINT


static func _screen(profile: BezierBodyProfile, z: float) -> Color:
	for seg: int in profile.shape["glass"]:
		if seg >= 0 and z > profile.joint_z(seg) + 0.01 and z < profile.joint_z(seg + 1) - 0.01:
			return BodySink.GLASS
	return BodySink.PAINT


## Fondo oscuro de lado a lado: cierra los bajos y forma los pasos de rueda.
static func _append_floor(sink: BodySink, profile: BezierBodyProfile,
		grid: Array[PackedVector3Array]) -> void:
	for i in grid.size() - 1:
		var a := grid[i][0]
		var b := grid[i + 1][0]
		var hint := Vector3.DOWN
		if absf(a.y - b.y) > absf(a.z - b.z):
			hint = Vector3(0.0, 0.0, signf(b.y - a.y))
		sink.flat(Vector3(-a.x, a.y, a.z), a, b, Vector3(-b.x, b.y, b.z), hint, BodySink.DARK)
	var front := maxf(profile.front_axle_z, -profile.half_length_m) - 0.1
	var back := minf(profile.rear_axle_z, profile.half_length_m - 0.3) + 0.1
	# Bloque central: sin él se ve la calle a través de los pasos de rueda.
	var tall := maxf(profile.belt_height_m - profile.sill_m - 0.3, 0.2)
	sink.box(profile.origin + Vector3(0.0, profile.sill_m + tall * 0.5, (front + back) * 0.5),
		Vector3(profile.half_width_m * 1.05, tall, back - front), BodySink.DARK, 0.0)
