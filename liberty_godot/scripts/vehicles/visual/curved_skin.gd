extends RefCounted
## Monta la carrocería curva sobre cualquier vehículo. De cerca son dos mallas
## (chapa y piezas) más cuatro ruedas, de lejos una sola, y la sombra la da otra
## aparte. Todas comparten la pintura del coche y las comparten los coches iguales.
##
## `spec`: model, archetype, body (ancho, alto desde el suelo, largo), cab (solo si
## la cabina es más corta que el vehículo), ground, radius, track, front_z, rear_z.

const BodySink := preload("res://scripts/vehicles/visual/body_sink.gd")
const BodyDetails := preload("res://scripts/vehicles/visual/body_details.gd")
const WheelMesh := preload("res://scripts/vehicles/visual/wheel_mesh.gd")
const RestShapes := preload("res://scripts/vehicle/rest_shapes.gd")
const DETAILS := "BezierShell"
const FAR := "FarBody"
const SHADOW := "ShadowBody"
## Metros a los que un coche pasa a dibujarse con una llamada.
const FAR_FROM := 25.0
const FAR_MARGIN := 2.0
## Metros a partir de los que su sombra ya no se distingue.
const SHADOW_TO := 45.0
## Nodos que llevan la pintura del coche.
const SKINNED: Array[NodePath] = [^"BezierShell", ^"BodyShell", ^"FarBody"]

static var _meshes: Dictionary = {}


## `shell` es el nodo que recibe la chapa curva, ya dentro de `body`. Las piezas
## (parachoques, faros, espejos) van en el nodo DETAILS.
static func mount(body: Node3D, shell: MeshInstance3D, spec: Dictionary, paint: Material) -> void:
	var parts := meshes(spec)
	shell.mesh = parts[0]
	_near(shell, paint)
	_near(_child(body, DETAILS, parts[1]), paint)
	var far := _child(body, FAR, parts[2])
	far.set_surface_override_material(0, paint)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far.visibility_range_begin = FAR_FROM
	far.visibility_range_begin_margin = FAR_MARGIN
	var shadow := _child(body, SHADOW, parts[2])
	shadow.set_surface_override_material(0, paint)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shadow.visibility_range_end = SHADOW_TO


## Rueda de una pieza con el nombre que leen los extras y las pruebas.
static func mount_wheel(wheel: Node3D, radius: float) -> void:
	var tire := wheel.get_node_or_null(^"Tire") as MeshInstance3D
	if tire == null:
		tire = MeshInstance3D.new()
		tire.name = "Tire"
		wheel.add_child(tire)
	tire.mesh = WheelMesh.wheel(radius)
	tire.material_override = null
	tire.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	_near(tire, null)


## Mallas [chapa, piezas, conjunto lejano], una vez por modelo y medida.
static func meshes(spec: Dictionary) -> Array:
	var key := str(spec)
	if not _meshes.has(key):
		_meshes[key] = _build(spec)
	return _meshes[key]


## Mallas con lámparas de un coche: en los de escena la chapa curva es "Chassis".
static func lamp_nodes(body: Node) -> Array[GeometryInstance3D]:
	var nodes: Array[GeometryInstance3D] = []
	for path: NodePath in SKINNED + ([^"Chassis"] as Array[NodePath]):
		var node := body.get_node_or_null(path) as GeometryInstance3D
		if node != null and node.visible:
			nodes.append(node)
	return nodes


static func _build(spec: Dictionary) -> Array:
	var size: Vector3 = spec["body"]
	var cab: Vector3 = spec.get("cab", size)
	var radius: float = spec["radius"]
	var profile := BezierBodyProfile.new()
	profile.configure(int(spec["archetype"]))
	profile.origin = Vector3(0.0, float(spec["ground"]), (cab.z - size.z) * 0.5)
	profile.fit(cab, radius, float(spec["front_z"]) - profile.origin.z,
		float(spec["rear_z"]) - profile.origin.z)
	var shell := BodySink.new()
	BezierChassisBuilder.append_to(shell, profile)
	var details := BodySink.new()
	BodyDetails.append(details, profile, str(spec["model"]), size)
	var whole := BodySink.new()
	whole.absorb(shell)
	whole.absorb(details)
	for z: float in [spec["front_z"], spec["rear_z"]]:
		for side: float in [-1.0, 1.0]:
			WheelMesh.append_far(whole,
				Vector3(float(spec["track"]) * side, float(spec["ground"]) + radius, z), radius)
	# Las piezas finas (costillas, manijas) se rompen al simplificar: van sin LOD.
	var parts := [shell.commit(), details.commit(null, false), whole.commit()]
	RestShapes.remember(parts[0], [shell.committed])
	RestShapes.remember(parts[1], [details.committed])
	return parts


static func _near(node: MeshInstance3D, paint: Material) -> void:
	if paint != null:
		node.set_surface_override_material(0, paint)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = FAR_FROM
	node.visibility_range_end_margin = FAR_MARGIN


## Las escenas ya traen estos nodos vacíos: un hijo no puede añadir hermanos.
static func _child(body: Node3D, node_name: String, mesh: Mesh) -> MeshInstance3D:
	var node := body.get_node_or_null(NodePath(node_name)) as MeshInstance3D
	if node == null:
		node = MeshInstance3D.new()
		node.name = node_name
		body.add_child(node)
	node.mesh = mesh
	return node
