extends RefCounted
## Mobiliario que reacciona en las manzanas exteriores: hidrante que revienta,
## farola que se derriba (centro y residencial), barril explosivo y pila de
## cajas sueltas (industria y puerto). city_streaming.gd lo monta al levantar la
## manzana y cuelga de su nodo raíz, así que se libera con ella. Las piezas
## fijas siguen en block_furniture.gd: aquí solo se usan los huecos que deja.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Furniture := preload("res://scripts/world/block_furniture.gd")
const Profile := preload("res://scripts/world/chunk_district_profile.gd")
const Props := preload("res://scripts/world/prop_density_solver.gd")
const StreetDestruction := preload("res://scripts/world/street_destruction.gd")
const StreetLamp := preload("res://scripts/world/street_lamp.gd")
const ExplosiveProp := preload("res://scripts/world/explosive_prop.gd")
const ExplosiveSpawner := preload("res://scripts/world/explosive_spawner.gd")

## Más allá no se dibujan: miden menos de un píxel o los tapa la manzana.
const VISIBLE_RANGE := 140.0
const CRATE_DENSITY := 28.0

static var _crate_meshes: Dictionary = {}


## Como mucho cinco cuerpos por manzana. Se llama una vez por manzana cargada.
static func mount(chunk: Node3D, col: int, row: int) -> void:
	var origin := CityConfig.block_center(col, row) \
		+ Vector3(0.0, CityConfig.SIDEWALK_HEIGHT, 0.0)
	StreetDestruction.spawn_hydrant(chunk,
		origin + Furniture.hydrant_local(Props.hydrant_side(col, row)))
	var slot := free_slot(col, row)
	if slot != Vector3.INF:
		_spawn_slot(chunk, origin + slot, CityConfig.neighborhood(col, row))
	if Props.crate_cluster_count(col, row) > 0:
		_spawn_crates(chunk, origin + Vector3(Furniture.CRATE_X0, 0.0, Furniture.CRATE_Z))
	for body in chunk.get_children():
		for part in body.get_children():
			if part is MeshInstance3D:
				(part as MeshInstance3D).visibility_range_end = VISIBLE_RANGE


## Primer hueco que el perfil del barrio reserva para una farola (posición
## local), o INF si la manzana no tiene ninguno.
static func free_slot(col: int, row: int) -> Vector3:
	for slot in Profile.slot_count(col, row):
		if Profile.slot_kind(col, row, slot) == Props.PropKind.STREETLIGHT:
			return Vector3(Profile.SLOTS[slot].x, 0.0, Profile.SLOTS[slot].y)
	return Vector3.INF


static func _spawn_slot(chunk: Node3D, foot: Vector3, zone: StringName) -> void:
	if zone == &"centro" or zone == &"residencial":
		var lamp := StreetLamp.new()
		lamp.name = "StreetLamp"
		lamp.position = foot
		chunk.add_child(lamp)
		return
	var barrel := ExplosiveProp.new()
	barrel.name = "Barrel"
	barrel.configure("barrel")
	barrel.position = foot + Vector3(0.0, ExplosiveSpawner.BARREL_HEIGHT, 0.0)
	chunk.add_child(barrel)


## Dos cajas sueltas, una sobre otra: un coche, un disparo o un empujón las
## desparrama. No llevan script, la física hace el resto.
static func _spawn_crates(chunk: Node3D, foot: Vector3) -> void:
	var base := Furniture.CRATE_BASE
	var top := Furniture.CRATE_TOP
	_spawn_crate(chunk, base, foot + Vector3(0.0, base.y * 0.5, 0.0))
	_spawn_crate(chunk, top, foot + Vector3(0.0, base.y + top.y * 0.5, 0.0))


static func _spawn_crate(chunk: Node3D, size: Vector3, position3: Vector3) -> void:
	if not _crate_meshes.has(size):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = Furniture.crate_material()
		_crate_meshes[size] = mesh
	var crate := RigidBody3D.new()
	crate.name = "LooseCrate"
	crate.mass = size.x * size.y * size.z * CRATE_DENSITY
	crate.position = position3
	var instance := MeshInstance3D.new()
	instance.mesh = _crate_meshes[size]
	crate.add_child(instance)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	crate.add_child(collision)
	chunk.add_child(crate)
