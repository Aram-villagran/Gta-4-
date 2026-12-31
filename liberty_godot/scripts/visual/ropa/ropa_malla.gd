extends RefCounted
## Taller de costura: corta prendas de la malla de un cuerpo y las reúne en una
## sola superficie. Cada capa es la malla del cuerpo suavizada, separada de la
## piel y recortada por un campo escalar, así que dobladillos, puños y cuellos
## salen con borde limpio aunque los triángulos sean gruesos. Hereda huesos y
## pesos: sigue cualquier animación o ragdoll.

enum Tag { NONE, TORSO, ARM, HAND, LEG, FOOT, NECK, HEAD }
const TAGS := {
	"pelvis": Tag.TORSO, "spine": Tag.TORSO, "clavicle": Tag.TORSO,
	"upperarm": Tag.ARM, "lowerarm": Tag.ARM, "hand": Tag.HAND, "index": Tag.HAND,
	"middle": Tag.HAND, "ring": Tag.HAND, "pinky": Tag.HAND, "thumb": Tag.HAND,
	"thigh": Tag.LEG, "calf": Tag.LEG, "foot": Tag.FOOT, "ball": Tag.FOOT,
	"neck": Tag.NECK, "Head": Tag.HEAD,
}
const SMOOTH := 5
## Medidas del cuerpo masculino: los patrones y el shader se escriben con ellas.
const NECK := 1.52
const WRIST := 0.706
const BODY_X := 0.2  # a partir de aquí empieza el brazo

## Cuerpo con los vértices soldados (las costuras de UV los duplican).
var points := PackedVector3Array()
var normals := PackedVector3Array()
var soft := PackedVector3Array()  # posición suavizada: no marca el músculo
var tags := PackedInt32Array()
var binds := {}  # nombre del hueso -> índice en el skin
var joints := {}  # nombre del hueso -> posición en reposo
var neck := NECK
var wrist := WRIST
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _index := PackedInt32Array()

## Prenda en construcción.
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _i := PackedInt32Array()


func _init(arrays: Array, skin: Skin) -> void:
	var by_bind := PackedInt32Array()
	for bind in skin.get_bind_count():
		var bone := String(skin.get_bind_name(bind))
		binds[bone] = bind
		joints[bone] = skin.get_bind_pose(bind).affine_inverse().origin
		by_bind.append(TAGS.get(bone.get_slice("_", 0), Tag.NONE))
	_weld(arrays, by_bind)
	neck = joints["neck_01"].y
	wrist = joints["hand_l"].x
	normals = _normals_of(points, _index)
	soft = points.duplicate()
	for _pass in SMOOTH:
		soft = _relax(soft)


func _weld(arrays: Array, by_bind: PackedInt32Array) -> void:
	var source: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var seen := {}
	var remap := PackedInt32Array()
	for i in source.size():
		var key := source[i].snappedf(0.0001)
		if not seen.has(key):
			seen[key] = points.size()
			points.append(source[i])
			_bones.append_array(bones.slice(i * 4, i * 4 + 4))
			_weights.append_array(weights.slice(i * 4, i * 4 + 4))
			tags.append(by_bind[_heaviest(bones, weights, i)])
		remap.append(seen[key])
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		_index.append(remap[i])


## Posición llevada a las medidas del patrón: misma altura de cuello y de muñeca.
func fitted(p: Vector3) -> Vector3:
	var x := absf(p.x)
	if x > BODY_X:
		x = BODY_X + (x - BODY_X) * (WRIST - BODY_X) / (wrist - BODY_X)
	return Vector3(x * signf(p.x), p.y * NECK / neck, p.z)


static func _heaviest(bones: PackedInt32Array, weights: PackedFloat32Array, i: int) -> int:
	var top := i * 4
	for k in range(i * 4 + 1, i * 4 + 4):
		if weights[k] > weights[top]:
			top = k
	return bones[top]


## Una pasada de suavizado: cada vértice va a la media de sus vecinos.
func _relax(values: PackedVector3Array) -> PackedVector3Array:
	var sums := PackedVector3Array()
	var counts := PackedInt32Array()
	sums.resize(values.size())
	counts.resize(values.size())
	for t in range(0, _index.size(), 3):
		var total := values[_index[t]] + values[_index[t + 1]] + values[_index[t + 2]]
		for k in 3:
			sums[_index[t + k]] += total
			counts[_index[t + k]] += 3
	for i in values.size():
		sums[i] = sums[i] / float(maxi(counts[i], 1))
	return sums


## Normales suaves; en Godot la cara visible gira en sentido horario.
static func _normals_of(at: PackedVector3Array, index: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(at.size())
	for t in range(0, index.size(), 3):
		var a := at[index[t]]
		var face := (at[index[t + 2]] - a).cross(at[index[t + 1]] - a)
		for k in 3:
			out[index[t + k]] += face
	for i in out.size():
		out[i] = out[i].normalized()
	return out


## Capa de tela. `shape(p, normal, tag)` da la posición final de cada vértice y
## `keep(p, tag)` el campo que la recorta: se conserva lo positivo.
func layer(part: int, gap: float, shape: Callable, keep: Callable, relaxed := true) -> void:
	var at := PackedVector3Array()
	var field := PackedFloat32Array()
	for i in points.size():
		var p := soft[i] if relaxed else points[i]
		p += normals[i] * maxf(gap - (p - points[i]).dot(normals[i]), 0.0)
		p = shape.call(p, normals[i], tags[i])
		at.append(p)
	if relaxed:  # deshace los pliegues que deja la horma al aplastar
		at = _relax(at)
	for i in points.size():
		field.append(keep.call(fitted(at[i]), tags[i]))
	var smooth := _normals_of(at, _index)
	var made := {}
	for t in range(0, _index.size(), 3):
		if maxf(field[_index[t]], maxf(field[_index[t + 1]], field[_index[t + 2]])) > 0.0:
			_clip(t, part, at, smooth, field, made)


## Recorta un triángulo por el campo cero y añade el polígono que queda.
func _clip(t: int, part: int, at: PackedVector3Array, smooth: PackedVector3Array,
		field: PackedFloat32Array, made: Dictionary) -> void:
	var loop := PackedInt32Array()
	for k in 3:
		var a := _index[t + k]
		var b := _index[t + (k + 1) % 3]
		if field[a] > 0.0:
			loop.append(_corner(a, a, 0.0, part, at, smooth, made))
		if (field[a] > 0.0) != (field[b] > 0.0):
			loop.append(_corner(a, b, field[a] / (field[a] - field[b]), part, at, smooth, made))
	for k in range(2, loop.size()):
		_i.append(loop[0])
		_i.append(loop[k - 1])
		_i.append(loop[k])


func _corner(a: int, b: int, mix: float, part: int, at: PackedVector3Array,
		smooth: PackedVector3Array, made: Dictionary) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if made.has(key):
		return made[key]
	var from := (a if mix < 0.5 else b) * 4
	made[key] = _push(at[a].lerp(at[b], mix), smooth[a].lerp(smooth[b], mix), part,
		_bones.slice(from, from + 4), _weights.slice(from, from + 4))
	return made[key]


func _push(p: Vector3, normal: Vector3, part: int, bones: PackedInt32Array,
		weights: PackedFloat32Array) -> int:
	_v.append(p)
	_n.append(normal.normalized())
	var rest := fitted(p)
	_uv.append(Vector2(rest.x, rest.y))
	_uv2.append(Vector2(p.z, part))
	_b.append_array(bones)
	_w.append_array(weights)
	return _v.size() - 1


## Superficie de anillos cerrados (sombrero, zapato, coleta). Cada anillo tiene
## los mismos puntos; `rig` da por anillo [hueso, hueso, peso del segundo].
func rings(part: int, loops: Array, rig: Array) -> void:
	var cols: int = loops[0].size()
	var at := PackedVector3Array()
	var index := PackedInt32Array()
	for loop: PackedVector3Array in loops:
		at.append_array(loop)
	for r in loops.size() - 1:
		for c in cols:
			var a := r * cols + c
			var b := r * cols + (c + 1) % cols
			index.append_array([a, a + cols, b, b, a + cols, b + cols])
	var smooth := _normals_of(at, index)
	if _inward(at, smooth, cols):
		index.reverse()
		smooth = _normals_of(at, index)
	var first := _v.size()
	for i in at.size():
		var link: Array = rig[mini(i / cols, rig.size() - 1)]
		_push(at[i], smooth[i], part, PackedInt32Array([binds[link[0]], binds[link[1]], 0, 0]),
			PackedFloat32Array([1.0 - link[2], link[2], 0.0, 0.0]))
	for i in index:
		_i.append(first + i)


## Si las caras de los anillos miran hacia su propio centro.
static func _inward(at: PackedVector3Array, smooth: PackedVector3Array, cols: int) -> bool:
	var score := 0.0
	for r in range(0, at.size(), cols):
		var center := Vector3.ZERO
		for c in cols:
			center += at[r + c] / float(cols)
		for c in cols:
			score += (at[r + c] - center).dot(smooth[r + c])
	return score < 0.0


## Caja rígida unida a un hueso (funda, radio, hebilla). Sin compartir vértices.
func box(part: int, center: Vector3, size: Vector3, bone: String) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = side
			var w := out.cross(u)
			var first := _v.size()
			for corner: Vector3 in [-u - w, u - w, u + w, -u + w]:
				_push(center + (out + corner) * size * 0.5, out, part,
					PackedInt32Array([binds[bone], 0, 0, 0]), PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			_i.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


## Entrega la prenda y deja el taller listo para la siguiente.
func commit() -> ArrayMesh:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = _v
	out[Mesh.ARRAY_NORMAL] = _n
	out[Mesh.ARRAY_TEX_UV] = _uv
	out[Mesh.ARRAY_TEX_UV2] = _uv2
	out[Mesh.ARRAY_BONES] = _b
	out[Mesh.ARRAY_WEIGHTS] = _w
	out[Mesh.ARRAY_INDEX] = _i
	_v = PackedVector3Array()
	_n = PackedVector3Array()
	_b = PackedInt32Array()
	_w = PackedFloat32Array()
	_uv = PackedVector2Array()
	_uv2 = PackedVector2Array()
	_i = PackedInt32Array()
	return with_lods(out, null)


## Niveles de detalle automáticos: la calle entera va vestida.
static func with_lods(arrays: Array, material: Material) -> ArrayMesh:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, material)
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


## Piel que queda a la vista: el resto del cuerpo no se dibuja, así que no puede
## atravesar la tela en ninguna postura.
static func bare_skin(source: Mesh, visible: PackedByteArray) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var remap := {}
	var index := PackedInt32Array()
	var old: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for t in range(0, old.size(), 3):
		if visible[old[t]] or visible[old[t + 1]] or visible[old[t + 2]]:
			for k in 3:
				index.append(remap.get_or_add(old[t + k], remap.size()))
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	for slot in Mesh.ARRAY_INDEX:
		if arrays[slot] == null or (slot >= Mesh.ARRAY_CUSTOM0 and slot <= Mesh.ARRAY_CUSTOM3):
			arrays[slot] = null
			continue
		var data: Variant = arrays[slot]
		var per: int = data.size() / count
		var kept: Variant = data.slice(0, 0)
		for i: int in remap:
			kept.append_array(data.slice(i * per, i * per + per))
		arrays[slot] = kept
	arrays[Mesh.ARRAY_INDEX] = index
	return with_lods(arrays, source.surface_get_material(0))
