extends RefCounted
## Decorados de los encuentros dinámicos, uno por tipo: coche averiado con su
## conductor, puesto de comida, corredor con su salida de neón y caja perdida.
## Se construyen una vez, ocultos y sin procesar. street_encounter.gd los enseña.

const Kind := preload("res://scripts/world/dynamic_encounter_solver.gd").EncounterKind
const Cast := preload("res://scripts/world/the_triangle_cast.gd")
const Props := preload("res://scripts/world/street_race_props.gd")

const ORANGE := Color(1.0, 0.45, 0.08)
const TITLES := {
	Kind.BROKEN_DOWN_MOTORIST: "AVERÍA",
	Kind.STREET_FOOD_RUSH: "PUESTO A TOPE",
	Kind.IMPROVISED_SPRINT_CHALLENGE: "RETO DE SPRINT",
	Kind.LOST_CARGO_CRATE: "CAJA PERDIDA",
}
## Volumen sólido de cada decorado, centrado en el nodo.
const SOLID := {
	Kind.BROKEN_DOWN_MOTORIST: Vector3(1.8, 1.4, 4.0),
	Kind.STREET_FOOD_RUSH: Vector3(2.4, 1.1, 1.0),
	Kind.IMPROVISED_SPRINT_CHALLENGE: Vector3(0.6, 1.8, 0.6),
	Kind.LOST_CARGO_CRATE: Vector3(1.0, 1.0, 1.0),
}


static func build(kind: int, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Scene%d" % kind
	root.visible = false
	root.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(root)
	match kind:
		Kind.BROKEN_DOWN_MOTORIST:
			_broken_car(root)
			_person(root, Vector3(1.6, 0.0, -1.7), true, 0.0)
		Kind.STREET_FOOD_RUSH:
			_food_stall(root)
			_person(root, Vector3(0.0, 0.0, -0.9), false, PI)
		Kind.IMPROVISED_SPRINT_CHALLENGE:
			for side in [-1.2, 1.2]:
				Props.add_box(root, "Post", Vector3(0.12, 2.4, 0.12), Vector3(side, 1.2, 0.0),
					Props.neon_material(ORANGE, 2.4))
			_person(root, Vector3.ZERO, false, PI)
		_:
			Props.add_box(root, "Crate", SOLID[kind], Vector3(0.0, 0.5, 0.0), PbrMaterials.wood())
			Props.add_box(root, "Strap", Vector3(1.04, 0.12, 1.04), Vector3(0.0, 0.5, 0.0),
				Props.neon_material(ORANGE, 1.6))
	Props.add_label(root, TITLES[kind], Vector3(0.0, 3.0, 0.0), 40, ORANGE)
	return root


## Coche parado con el capó levantado y el triángulo de aviso detrás.
static func _broken_car(root: Node3D) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.35, 0.42, 0.55)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	Props.add_box(root, "Body", Vector3(1.8, 0.55, 4.0), Vector3(0.0, 0.6, 0.0), paint)
	Props.add_box(root, "Cabin", Vector3(1.5, 0.5, 2.0), Vector3(0.0, 1.12, 0.3), dark)
	Props.add_box(root, "Hood", Vector3(1.6, 0.05, 1.1), Vector3(0.0, 1.3, -1.05),
		paint).rotation.x = deg_to_rad(55.0)
	for x in [-0.8, 0.8]:
		for z in [-1.3, 1.3]:
			Props.add_box(root, "Wheel", Vector3(0.24, 0.62, 0.62), Vector3(x, 0.31, z), dark)
	Props.add_box(root, "Triangle", Vector3(0.5, 0.45, 0.06), Vector3(0.0, 0.25, 3.0),
		Props.neon_material(ORANGE, 2.0))


static func _food_stall(root: Node3D) -> void:
	var canopy := StandardMaterial3D.new()
	canopy.albedo_color = Color(0.85, 0.3, 0.12)
	Props.add_box(root, "Counter", SOLID[Kind.STREET_FOOD_RUSH], Vector3(0.0, 0.55, 0.0), PbrMaterials.wood())
	Props.add_box(root, "Canopy", Vector3(2.8, 0.12, 2.4), Vector3(0.0, 2.45, -0.4), canopy)
	for side in [-1.25, 1.25]:
		Props.add_box(root, "Post", Vector3(0.08, 2.4, 0.08), Vector3(side, 1.2, 0.4), PbrMaterials.metal())


## Figurante con el rig del juego en reposo. A diferencia del reparto del club,
## aquí la animación avanza sola mientras el decorado está a la vista.
static func _person(root: Node3D, at: Vector3, female: bool, yaw: float) -> void:
	var npc := Cast.make_npc(female, Cast.Role.CLIENT)
	npc.position = at
	npc.rotation.y = yaw
	root.add_child(npc)
	var anim := npc.get_node(^"Anim") as AnimationPlayer
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	anim.play(Cast.IDLE)
