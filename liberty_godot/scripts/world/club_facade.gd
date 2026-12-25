extends RefCounted
## Fachada del Club The Triangle, apoyada en la cara de calle (-Z) del solar 0
## de su manzana (FacadeAnchors). Levanta el muro, la tira de neón (en la cara
## de calle), la puerta y la puerta de servicio camuflada, y lleva el nodo
## hermano ClubEntrance a la entrada real. Se llama una vez desde
## district_builder.gd al construir; la malla va a los lotes de StaticBatch.

const FacadeAnchors := preload("res://scripts/world/facade_anchors.gd")
const StaticBatch := preload("res://scripts/world/static_batch.gd")
const TriangleEgg := preload("res://scripts/world/triangle_easter_egg.gd")

const ENTRANCE_NODE := ^"ClubEntrance"
## Tira de neón: tamaño y altura sobre el centro del muro.
const NEON_SIZE := Vector3(11.0, 0.5, 0.12)
const NEON_RISE := 1.6
const NEON_ENERGY := 3.0
const NEON_ALBEDO := Color(0.06, 0.03, 0.08)
const NEON_EMISSION := Color(1.0, 0.35, 0.75)
const DOOR_SIZE := Vector3(2.2, 3.2, 0.3)
const DOOR_ALBEDO := Color(0.05, 0.04, 0.06)
## Acabado (rugosidad, metalizado) del neón apagado y de la puerta.
const NEON_FINISH := Vector2(0.3, 0.1)
const DOOR_FINISH := Vector2(0.5, 0.4)


## Construye la fachada bajo builder con la base a la altura base_y.
static func build(builder: Node3D, base_y: float) -> void:
	var wall_pos := FacadeAnchors.club_wall_center(base_y)
	_static_box(builder, "ClubFacade", FacadeAnchors.CLUB_WALL, wall_pos,
		PbrMaterials.plaster())
	var neon := _material(NEON_ALBEDO, NEON_FINISH)
	neon.emission_enabled = true
	neon.emission = NEON_EMISSION
	neon.emission_energy_multiplier = NEON_ENERGY
	DayNight.register_emissive(neon, NEON_ENERGY, DayNight.wave_at(wall_pos))
	StaticBatch.add(NEON_SIZE, FacadeAnchors.club_point(FacadeAnchors.CLUB_NEON_OUT,
		0.0, wall_pos.y + NEON_RISE), neon)
	_static_box(builder, "ClubDoor", DOOR_SIZE,
		FacadeAnchors.club_point(FacadeAnchors.CLUB_DOOR_OUT, 0.0,
			base_y + DOOR_SIZE.y * 0.5), _material(DOOR_ALBEDO, DOOR_FINISH))
	# Easter egg: puerta de servicio camuflada en el extremo este de la fachada.
	var egg = TriangleEgg.new()
	egg.position = FacadeAnchors.club_point(FacadeAnchors.CLUB_EGG_OUT,
		FacadeAnchors.CLUB_EGG_SHIFT_X, base_y)
	builder.add_child(egg)
	egg.build()
	_move_entrance(builder)


## La entrada de la escena (grupo club_entrance) sigue al frente real del muro.
static func _move_entrance(builder: Node3D) -> void:
	var parent := builder.get_parent()
	if parent == null:
		return
	var entrance := parent.get_node_or_null(ENTRANCE_NODE) as Node3D
	if entrance != null and entrance.is_inside_tree():
		entrance.global_position = FacadeAnchors.club_entrance()


## Caja con colisión: el cuerpo físico cuelga de builder y la malla va al lote.
static func _static_box(builder: Node3D, box_name: String, size: Vector3,
		position3: Vector3, material: Material) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	builder.add_child(body)
	StaticBatch.add(size, position3, material)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)


static func _material(color: Color, finish: Vector2) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = finish.x
	material.metallic = finish.y
	return material
