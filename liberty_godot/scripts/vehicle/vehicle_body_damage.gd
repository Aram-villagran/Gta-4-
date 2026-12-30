extends RefCounted
## Carrocería de un vehículo: traduce el cambio de velocidad de un choque a daño por
## zona, cristales, dirección torcida, potencia perdida y chapa abollada, y lo deshace
## al reparar. Lo posee VehicleExtras. Las mallas se copian con el primer golpe: hasta
## entonces el coche sigue dibujando la malla compartida de su modelo.

const ImpactFX := preload("res://scripts/visual/impact_fx.gd")
## Por debajo de este cambio horizontal (m/s) no hay golpe: una caída no abolla.
const MIN_DELTA_V := 5.0
const BASE_IMPULSE := 450.0
const IMPULSE_PER_MPS := 160.0
## El vidrio cede antes que la chapa: un lateral a ~55 km/h revienta la ventanilla.
const GLASS_GAIN := 2.5
const DENT_IMPULSE := 900.0
const DENT_PER_MPS := 0.012
const HALF_HEIGHT := 0.72
## shortcut: los golpes más allá de esta distancia no abollan (sí dañan), subirlo si
## se añade una cámara de repetición o prismáticos.
const DENT_VIEW_M := 60.0
## Tramo máximo de chapa sin vértices al subdividir una caja.
const BOX_STEP_M := 0.3
## Cada cuánto se revisan la suciedad y los arañazos de la pintura.
const WEAR_STEP_S := 0.25
const PAINTED_NODES: Array[NodePath] = [^"Chassis", ^"BezierShell", ^"BodyShell"]
const DISTRICT_NAMES := {
	DistrictEconomySolver.CENTRO: "Centro",
	DistrictEconomySolver.RESIDENCIAL: "Residencial",
	DistrictEconomySolver.INDUSTRIAL: "Industrial",
	DistrictEconomySolver.PUERTO: "Puerto",
}
const ENGINE_PROPERTIES: Array[StringName] = [&"engine_factor", &"engine_force_factor"]

## Vértices en reposo por malla compartida, o por tamaño si es una caja: leerlos cuesta milisegundos.
static var _rest_cache: Dictionary = {}

var zones: PackedFloat32Array = VehicleZoneDamage.create_zone_array()
var glass: PackedFloat32Array = VehicleGlassState.create_glass_stress()
var steer_pull := 0.0
## Potencia que deja el agua: 1 en seco, 0 con el motor inundado.
var water_power := 1.0
var wear := VehicleSurfaceWearController.new()
var _painted: Array[GeometryInstance3D] = []
var _wear_time := 0.0
var _half := Vector3(0.95, HALF_HEIGHT, 2.25)
var _shells: Array[Dictionary] = []
var _engine_property := &""
var _engine_base := 0.0
var _damage_power := 1.0


func configure(vehicle: Node3D, size: Vector3) -> void:
	_half = Vector3(size.x * 0.5, HALF_HEIGHT, size.z * 0.5)
	for property in ENGINE_PROPERTIES:
		if vehicle.get(property) != null:
			_engine_property = property


## `change` es el cambio de velocidad del choque, en ejes del mundo.
func hit(vehicle: Node3D, change: Vector3) -> void:
	var push := vehicle.global_basis.orthonormalized().inverse() * change
	push.y = 0.0
	var speed := push.length()
	if not is_finite(speed) or speed < MIN_DELTA_V:
		return
	push /= speed
	var excess := speed - MIN_DELTA_V
	var impulse := BASE_IMPULSE + excess * IMPULSE_PER_MPS
	var point := _contact(push, excess)
	VehicleZoneDamage.apply_impact_impulse(zones, point, impulse, _half)
	_scratch(vehicle)
	var glass_impulse := BASE_IMPULSE + excess * IMPULSE_PER_MPS * GLASS_GAIN
	var shattered: int = VehicleGlassState.apply_impact_to_glass(
		glass, point, glass_impulse, _half)
	_apply_penalties(vehicle)
	_shatter_fx(vehicle, shattered, push)
	if impulse > DENT_IMPULSE and _seen(vehicle):
		var radius := 0.6 + 0.5 * minf(speed / 30.0, 1.0)
		_dent(vehicle, point, push, excess * DENT_PER_MPS, radius)


## Deja el coche como salió de fábrica. No revive uno ya explotado: eso lo decide quien llama.
func repair(vehicle: Node3D) -> void:
	VehicleZoneDamage.reset_zones(zones)
	VehicleGlassState.reset_glass(glass)
	steer_pull = 0.0
	_damage_power = 1.0
	water_power = 1.0
	_apply_engine(vehicle)
	for shell in _shells:
		if is_instance_valid(shell["node"]):
			shell["node"].mesh = shell["original"]
	_shells.clear()
	wear.reset_clean()
	_push_wear(vehicle)


## Ensucia la pintura según el barrio y la velocidad.
func step(vehicle: Node3D, speed: float, delta: float) -> void:
	_wear_time += delta
	if _wear_time < WEAR_STEP_S:
		return
	var at := vehicle.global_position
	var district: int = DistrictEconomySolver.district_at(at.x, at.z)
	wear.step_wear(speed, DISTRICT_NAMES.get(district, "Centro"), _wear_time)
	_wear_time = 0.0
	_push_wear(vehicle)


## Las seis zonas de daño pasan a arañazos: el capó cuenta como morro y el maletero
## como zaga, y cada costado raya su lado delante y detrás.
func _scratch(vehicle: Node3D) -> void:
	var left := zones[VehicleZoneDamage.Zone.LEFT_SIDE]
	var right := zones[VehicleZoneDamage.Zone.RIGHT_SIDE]
	var nose := maxf(zones[VehicleZoneDamage.Zone.FRONT_BUMPER], zones[VehicleZoneDamage.Zone.HOOD_ENGINE])
	var tail := maxf(zones[VehicleZoneDamage.Zone.REAR_BUMPER], zones[VehicleZoneDamage.Zone.TRUNK])
	wear.set_zone_damages(left, nose, right, left, tail, right)
	_push_wear(vehicle)


func _push_wear(vehicle: Node3D) -> void:
	_painted.clear()
	for path in PAINTED_NODES:
		var node := vehicle.get_node_or_null(path) as GeometryInstance3D
		if node != null:
			_painted.append(node)
	wear.apply_to_material(_painted)


## Punto de la caja opuesto al empuje. Cuanto más fuerte, más arriba: un toque se queda
## en el parachoques y un choque serio alcanza capó o maletero.
func _contact(push: Vector3, excess: float) -> Vector3:
	var reach_x := _half.x / maxf(absf(push.x), 0.0001)
	var reach_z := _half.z / maxf(absf(push.z), 0.0001)
	var point := -push * minf(reach_x, reach_z)
	point.y = _half.y * 0.5 * clampf(excess / 15.0, 0.0, 1.0)
	return point


func _apply_penalties(vehicle: Node3D) -> void:
	var penalties: Dictionary = VehicleZoneDamage.compute_mechanical_penalties(zones)
	steer_pull = penalties["steer_pull"]
	_damage_power = penalties["engine_power_mult"]
	_apply_engine(vehicle)
	if penalties["radiator_leaking"]:
		var nose := vehicle.to_global(Vector3(0.0, 0.5, -_half.z * 0.85))
		ImpactFX.steam(vehicle.get_tree().root, nose)


func half_extents() -> Vector3:
	return _half


func set_water_power(vehicle: Node3D, value: float) -> void:
	if is_equal_approx(value, water_power):
		return
	water_power = value
	_apply_engine(vehicle)


## Golpes y agua se multiplican sobre la potencia de serie, que se olvida al recuperarla
## entera para que las mejoras del taller partan del valor vigente.
func _apply_engine(vehicle: Node3D) -> void:
	var power := _damage_power * water_power
	if _engine_property == &"" or (_engine_base <= 0.0 and power >= 1.0):
		return
	if _engine_base <= 0.0:
		_engine_base = vehicle.get(_engine_property)
	vehicle.set(_engine_property, _engine_base * power)
	if power >= 1.0:
		_engine_base = 0.0


func _shatter_fx(vehicle: Node3D, shattered: int, push: Vector3) -> void:
	for pane in VehicleGlassState.PANE_COUNT:
		if shattered & (1 << pane):
			var at := vehicle.to_global(VehicleGlassState.pane_anchor_local(pane, _half))
			ImpactFX.glass(vehicle.get_tree().root, at, vehicle.global_basis * -push)


func _seen(vehicle: Node3D) -> bool:
	var camera := vehicle.get_viewport().get_camera_3d()
	return (camera == null
		or camera.global_position.distance_to(vehicle.global_position) < DENT_VIEW_M)


func _dent(vehicle: Node3D, point: Vector3, push: Vector3, depth: float, radius: float) -> void:
	if _shells.is_empty():
		for node in _panels(vehicle, vehicle):
			_shells.append({"node": node, "original": node.mesh, "surfaces": _own_copy(_rest(node.mesh))})
	for shell in _shells:
		var node: MeshInstance3D = shell["node"] if is_instance_valid(shell["node"]) else null
		if node == null:
			continue
		var to_node := node.global_transform.affine_inverse() * vehicle.global_transform
		var moved := 0
		for surface in shell["surfaces"]:
			moved += _dent_surface(surface, to_node * point, to_node.basis * push, depth, radius)
		if moved > 0:
			node.mesh = _rebuild(shell)


func _dent_surface(arrays: Array, at: Vector3, push: Vector3, depth: float, radius: float) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_MAX]
	var moved: int = MeshImpactDeformer.deform_vertices_gaussian(
		vertices, rest, at, push, depth, radius)
	if moved == 0:
		return 0
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if arrays[Mesh.ARRAY_INDEX] != null and arrays[Mesh.ARRAY_NORMAL] != null:
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		MeshImpactDeformer.recompute_smooth_normals(vertices, arrays[Mesh.ARRAY_INDEX], normals)
		arrays[Mesh.ARRAY_NORMAL] = normals
	return moved


## Malla nueva en cada golpe: vaciar la que se dibuja borraría los materiales del nodo.
func _rebuild(shell: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var original: Mesh = shell["original"]
	for i in shell["surfaces"].size():
		var arrays: Array = shell["surfaces"][i].slice(0, Mesh.ARRAY_MAX)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(i, original.surface_get_material(i))
	return mesh


## Guarda la forma en reposo de toda la chapa de un coche recién montado.
func prewarm(vehicle: Node3D) -> void:
	if vehicle.is_inside_tree():
		for node in _panels(vehicle, vehicle):
			_rest(node.mesh)


## Ruedas y ocupantes (cuerpos con su propia física) no son chapa. La cabina se protege.
func _panels(vehicle: Node3D, parent: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for child in parent.get_children():
		if child is VehicleWheel3D or child is CollisionObject3D or child is Skeleton3D:
			continue
		var node := child as MeshInstance3D
		if node != null and node.visible and node.mesh != null and _is_panel(vehicle, node):
			found.append(node)
		found.append_array(_panels(vehicle, child))
	return found


func _is_panel(vehicle: Node3D, node: MeshInstance3D) -> bool:
	for i in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_primitive_type(i) \
				!= Mesh.PRIMITIVE_TRIANGLES:
			return false
	var center := node.global_transform * node.mesh.get_aabb().get_center()
	return not MeshImpactDeformer.is_protected_cabin_vertex(vehicle.to_local(center))


static func _rest(mesh: Mesh) -> Array[Array]:
	var key: Variant = (mesh as BoxMesh).size if mesh is BoxMesh else mesh
	if _rest_cache.has(key):
		return _rest_cache[key]
	var read: Array[Array] = []
	if mesh is PrimitiveMesh:  # get_mesh_arrays la calcula en la CPU, sin subirla ni leerla
		var source := _subdivided(mesh as BoxMesh) if mesh is BoxMesh else mesh as PrimitiveMesh
		read.append(source.get_mesh_arrays())
	else:
		for i in mesh.get_surface_count():
			read.append(mesh.surface_get_arrays(i))
	if mesh is ArrayMesh or mesh is BoxMesh:  # otra primitiva puede ser de un solo coche
		_rest_cache[key] = read
	return read


## Guarda la forma en reposo de una malla compartida mientras se construye: sus arreglos
## aún están en la CPU y el primer choque no tiene que pedírselos a la GPU.
static func remember(mesh: ArrayMesh, surfaces: Array[Array]) -> void:
	_rest_cache[mesh] = surfaces


## Copia propia de cada superficie, con su forma en reposo detrás de los canales normales.
func _own_copy(read: Array[Array]) -> Array[Array]:
	var copy: Array[Array] = []
	for arrays in read:
		var own := arrays.duplicate()
		var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		own[Mesh.ARRAY_VERTEX] = rest.duplicate()
		if arrays[Mesh.ARRAY_NORMAL] != null:
			own[Mesh.ARRAY_NORMAL] = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		own.append(rest)
		copy.append(own)
	return copy


## Una caja solo tiene vértices en las esquinas: sin subdividir no puede abollarse.
static func _subdivided(box: BoxMesh) -> BoxMesh:
	var fine := BoxMesh.new()
	fine.size = box.size
	fine.subdivide_width = int(box.size.x / BOX_STEP_M)
	fine.subdivide_height = int(box.size.y / BOX_STEP_M)
	fine.subdivide_depth = int(box.size.z / BOX_STEP_M)
	return fine
