extends RefCounted
## Viste un coche de tráfico con la carrocería curva: escala el arquetipo Bézier
## a las medidas del modelo, separa chapa, lunas y forro interior y comparte
## la malla entre todos los coches iguales. La abolladura de Hito 6 ya copia la
## malla del coche golpeado, así que aquí no hace falta una copia por coche.

const MeshKit := preload("res://scripts/vehicle/vehicle_mesh_kit.gd")
const BodyDamage := preload("res://scripts/vehicle/vehicle_body_damage.gd")
const NODE_NAME := "BezierShell"
## Modelos con carrocería curva. Camión, grúa y furgón siguen siendo cajas:
## ningún arquetipo del paquete tiene su silueta.
const ARCHETYPES := {
	"sedan": BezierBodyProfile.Archetype.SEDAN,
	"ls400": BezierBodyProfile.Archetype.SEDAN,
	"corolla": BezierBodyProfile.Archetype.SEDAN,
	"hatch_econ": BezierBodyProfile.Archetype.COMPACT,
	"suv": BezierBodyProfile.Archetype.COMPACT,
	"suv_family": BezierBodyProfile.Archetype.COMPACT,
	"sports": BezierBodyProfile.Archetype.COUPE,
	"aston_gt": BezierBodyProfile.Archetype.COUPE,
	"super_exotic": BezierBodyProfile.Archetype.COUPE,
}
## Anillos de la cabina: entre ellos los costados son ventanilla.
const SIDE_GLASS_FIRST := 7
const SIDE_GLASS_LAST := 11
## Pendiente desde la que un tramo superior es luna y no techo, cofre o cajuela.
const GLASS_SLOPE := 0.42
const GLASS_FIRST := 6
const GLASS_LAST := 13

static var _prewarmer := VehicleMeshPrewarmer.new()
static var _meshes: Dictionary = {}


## Deja listas las mallas de todos los arquetipos durante la carga del mundo.
static func prewarm() -> int:
	return _prewarmer.prewarm_all_archetypes()


static func supports(model: String) -> bool:
	return ARCHETYPES.has(model)


## Sustituye la caja del chasis por la carrocería curva. "Chassis" sigue ahí,
## oculto, porque los extras, la policía y el repintado lo leen por nombre.
static func attach(body: Node3D, profile: Dictionary, model: String, center_y: float,
		mats: Dictionary) -> void:
	var size: Vector3 = profile["size"]
	var cabin: Vector3 = profile["cabin"]
	var bottom: float = center_y - size.y * 0.5
	var roof: float = float(profile["cabin_y"]) + cabin.y * 0.5
	var archetype: int = ARCHETYPES[model]
	var box := _prewarmer.prewarm_archetype(archetype).get_aabb()
	var fit := Vector3(size.x, roof - bottom, size.z) / box.size
	var shell := MeshInstance3D.new()
	shell.name = NODE_NAME
	shell.mesh = _shared_mesh(archetype, fit)
	shell.position.y = bottom - box.position.y * fit.y
	shell.set_surface_override_material(0, mats["paint"])
	shell.set_surface_override_material(1, mats["glass"])
	shell.set_surface_override_material(2, mats["trim"])
	body.add_child(shell)
	(body.get_node(^"Chassis") as MeshInstance3D).visible = false
	# Relleno oscuro: sin él se ve la calzada a través de lunas y pasos de rueda.
	MeshKit.box(body, "Underbody", Vector3(0.0, center_y, 0.0),
		Vector3(size.x * 0.62, size.y * 0.7, size.z * 0.7), mats["trim"])


## Pinta solo este coche, lleve carrocería curva o de cajas.
static func tint(vehicle: Node, material: Material) -> void:
	var chassis := vehicle.get_node_or_null(^"Chassis") as MeshInstance3D
	if chassis != null:
		chassis.material_override = material
	var shell := vehicle.get_node_or_null(NODE_NAME) as MeshInstance3D
	if shell != null:
		shell.set_surface_override_material(0, material)


static func _shared_mesh(archetype: int, fit: Vector3) -> ArrayMesh:
	var key := "%d:%s" % [archetype, fit]
	if not _meshes.has(key):
		_meshes[key] = _split_glass(_prewarmer.instantiate_deformable_copy(archetype, fit))
	return _meshes[key]


## Superficie 0 chapa, 1 lunas y 2 la chapa vista desde dentro: sin ese forro el
## techo desaparece al mirar a través del parabrisas.
static func _split_glass(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var paint := PackedInt32Array()
	var glass := PackedInt32Array()
	for quad in range(0, indices.size(), 6):
		var part := indices.slice(quad, quad + 6)
		if _is_glass(verts, quad / 6):
			glass.append_array(part)
		else:
			paint.append_array(part)
	var mesh := ArrayMesh.new()
	var lining := paint.duplicate()
	lining.reverse()
	var surfaces: Array[Array] = []
	for part: PackedInt32Array in [paint, glass, lining]:
		arrays[Mesh.ARRAY_INDEX] = part
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		surfaces.append(arrays.duplicate())
	BodyDamage.remember(mesh, surfaces)
	return mesh


## El constructor emite los paneles por anillos, de izquierda a derecha.
static func _is_glass(verts: PackedVector3Array, quad: int) -> bool:
	var columns := BezierChassisBuilder.CROSS_COLS - 1
	var ring := quad / columns
	var column := quad % columns
	if column == 1 or column == columns - 2:
		return ring >= SIDE_GLASS_FIRST and ring <= SIDE_GLASS_LAST
	if column == 0 or column == columns - 1 or ring < GLASS_FIRST or ring > GLASS_LAST:
		return false
	var front := verts[ring * BezierChassisBuilder.CROSS_COLS + 3]
	var back := verts[(ring + 1) * BezierChassisBuilder.CROSS_COLS + 3]
	return absf(back.y - front.y) > GLASS_SLOPE * absf(back.z - front.z)
