extends RefCounted
## Ropa de calle completa sobre el cuerpo de Quaternius, que de fábrica solo
## trae ropa interior pintada: camiseta, pantalón largo, calzado y pelo.
##
## La prenda sale de la propia malla del cuerpo: se toman los triángulos de cada
## zona según el hueso que más pesa, se suavizan para que la tela no marque el
## músculo y se separan de la piel. Comparte esqueleto y skin, así que sigue
## cualquier animación o ragdoll. Una malla por silueta y un material por tono,
## creados la primera vez y reutilizados por todos.

const NODE_NAME := &"StreetClothes"
enum Zone { SHIRT, PANTS, SHOES, HAIR }
## Prefijo del hueso dominante -> zona. Lo que falta (cara, manos) es piel.
const BONES := {
	"spine": Zone.SHIRT, "clavicle": Zone.SHIRT, "upperarm": Zone.SHIRT,
	"lowerarm": Zone.SHIRT,
	"pelvis": Zone.PANTS, "thigh": Zone.PANTS, "calf": Zone.PANTS,
	"foot": Zone.SHOES, "ball": Zone.SHOES,
}
## Separación de la piel (m) y pasadas de suavizado por zona. La camiseta cae
## por encima del pantalón y el pantalón, por encima del calzado.
const GAP: Array[float] = [0.024, 0.015, 0.008, 0.012]
const SMOOTH: Array[int] = [6, 4, 1, 0]
## Largo de manga (m desde el centro, con los brazos en cruz): corte recto.
const SLEEVE := 0.36
## Línea del pelo: altura (m) sobre el hueso de la cabeza y cuánto sube hacia la
## frente por metro, para que baje hasta la nuca.
const HAIR_LIFT := 0.1
const HAIR_SLOPE := 0.85
## Tonos por zona. La semilla del NPC elige uno de cada fila.
const TONES := [
	[Color(0.78, 0.76, 0.7), Color(0.16, 0.3, 0.42), Color(0.5, 0.14, 0.13),
		Color(0.2, 0.33, 0.22), Color(0.72, 0.5, 0.16), Color(0.14, 0.14, 0.16)],
	[Color(0.11, 0.15, 0.25), Color(0.2, 0.2, 0.22), Color(0.36, 0.3, 0.21),
		Color(0.25, 0.32, 0.42)],
	[Color(0.08, 0.07, 0.07), Color(0.7, 0.69, 0.66), Color(0.26, 0.15, 0.09)],
	[Color(0.05, 0.04, 0.035), Color(0.12, 0.075, 0.045), Color(0.3, 0.29, 0.28)],
]

static var _garments := {}  # nombre de la malla del cuerpo -> ArrayMesh
static var _materials := {}  # color -> StandardMaterial3D


## Viste un modelo (de peatón o de ragdoll). La misma semilla, la misma ropa.
static func dress(model: Node3D, seed_id: int) -> void:
	var skeleton := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null or skeleton.has_node(NodePath(NODE_NAME)):
		return
	var body := _body_of(skeleton)
	if body == null:
		return
	var clothes := MeshInstance3D.new()
	clothes.name = NODE_NAME
	clothes.mesh = _garment_for(body)
	clothes.skin = body.skin
	for zone in TONES.size():
		var tones: Array = TONES[zone]
		var pick := posmod(hash(seed_id * 31 + zone), tones.size())
		clothes.set_surface_override_material(zone, _material_for(tones[pick]))
	skeleton.add_child(clothes)
	clothes.skeleton = NodePath("..")


## Malla con más vértices del esqueleto: el cuerpo (las otras son ojos y cejas).
static func _body_of(skeleton: Skeleton3D) -> MeshInstance3D:
	var best: MeshInstance3D = null
	for node in skeleton.get_children():
		var mesh_node := node as MeshInstance3D
		if mesh_node != null and mesh_node.skin != null and (best == null
				or mesh_node.get_aabb().size.y > best.get_aabb().size.y):
			best = mesh_node
	return best


static func _garment_for(body: MeshInstance3D) -> ArrayMesh:
	if _garments.has(body.name):
		return _garments[body.name]
	var arrays := body.mesh.surface_get_arrays(0)
	var zones := _zones(arrays, body.skin)
	var weld := _weld(arrays[Mesh.ARRAY_VERTEX])
	var mesh := ArrayMesh.new()
	for zone in GAP.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,
			_surface(arrays, zones, weld, zone))
	_garments[body.name] = mesh
	return mesh


## Zona de cada vértice, o -1 si queda a la vista.
static func _zones(arrays: Array, skin: Skin) -> PackedInt32Array:
	var by_bind := PackedInt32Array()
	var head := -1
	for bind in skin.get_bind_count():
		var bone := String(skin.get_bind_name(bind))
		by_bind.append(BONES.get(bone.get_slice("_", 0), -1))
		if bone == "Head":
			head = bind
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var brow: float = -skin.get_bind_pose(head).origin.y + HAIR_LIFT
	var per: int = bones.size() / points.size()
	var out := PackedInt32Array()
	for i in points.size():
		var top := i * per
		for k in range(i * per + 1, i * per + per):
			if weights[k] > weights[top]:
				top = k
		var hair: bool = bones[top] == head and points[i].y > brow + points[i].z * HAIR_SLOPE
		out.append(Zone.HAIR if hair else by_bind[bones[top]])
	return out


## Índice único por posición: las costuras de UV duplican vértices.
static func _weld(points: PackedVector3Array) -> PackedInt32Array:
	var seen := {}
	var out := PackedInt32Array()
	for i in points.size():
		out.append(seen.get_or_add(points[i].snappedf(0.0001), i))
	return out


## Superficie de una zona: sus triángulos, suavizados y separados de la piel.
static func _surface(arrays: Array, zones: PackedInt32Array, weld: PackedInt32Array,
		zone: int) -> Array:
	var source: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var skin_points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index := PackedInt32Array()
	for t in range(0, source.size(), 3):
		var a := zones[source[t]]
		var b := zones[source[t + 1]]
		var c := zones[source[t + 2]]
		if mini(a, mini(b, c)) >= 0 and (a == zone or b == zone or c == zone) \
				and absf(skin_points[source[t]].x) < SLEEVE + 0.03:
			index.append_array(source.slice(t, t + 3))
	var skin_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var points := skin_points.duplicate()
	var normals := skin_normals.duplicate()
	for _pass in SMOOTH[zone]:
		points = _relax(points, index, weld)
		normals = _relax(normals, index, weld)
	# El suavizado hunde la tela en las curvas: se saca hasta la separación. El
	# borde que pisa la zona vecina no encoge, para que no asome la piel.
	for i in points.size():
		if zones[i] != zone:
			points[i] = skin_points[i]
		var lift := (points[i] - skin_points[i]).dot(skin_normals[i])
		points[i] += skin_normals[i] * maxf(GAP[zone] - lift, 0.0)
		points[i].x = clampf(points[i].x, -SLEEVE, SLEEVE)
		normals[i] = normals[i].normalized()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_BONES] = arrays[Mesh.ARRAY_BONES]
	out[Mesh.ARRAY_WEIGHTS] = arrays[Mesh.ARRAY_WEIGHTS]
	out[Mesh.ARRAY_INDEX] = index
	return out


## Una pasada de suavizado: cada vértice va a la media de sus vecinos.
static func _relax(values: PackedVector3Array, index: PackedInt32Array,
		weld: PackedInt32Array) -> PackedVector3Array:
	var sums := PackedVector3Array()
	var counts := PackedInt32Array()
	sums.resize(values.size())
	counts.resize(values.size())
	for t in range(0, index.size(), 3):
		var total := values[index[t]] + values[index[t + 1]] + values[index[t + 2]]
		for k in 3:
			var i := weld[index[t + k]]
			sums[i] += total
			counts[i] += 3
	for i in values.size():
		var w := weld[i]
		if counts[w] > 0:
			values[i] = sums[w] / float(counts[w])
	return values


static func _material_for(tone: Color) -> StandardMaterial3D:
	if not _materials.has(tone):
		var material := StandardMaterial3D.new()
		material.albedo_color = tone
		material.roughness = 0.9
		_materials[tone] = material
	return _materials[tone]
