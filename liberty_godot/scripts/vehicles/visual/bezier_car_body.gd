extends RefCounted
## Viste los coches de la fábrica con su carrocería curva y los repinta.
## "Chassis" sigue ahí, oculto, porque los extras, la policía y el repintado lo
## leen por nombre.

const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const FleetSpecs := preload("res://scripts/vehicles/visual/fleet_specs.gd")
const FACTORY := "res://scripts/vehicle/traffic_factory.gd"
## La chapa curva: la que se abolla y la que da la altura del techo.
const NODE_NAME := "BodyShell"
const ARCHETYPES := {
	"sedan": BezierBodyProfile.Archetype.SEDAN,
	"ls400": BezierBodyProfile.Archetype.SEDAN,
	"corolla": BezierBodyProfile.Archetype.SEDAN,
	"hatch_econ": BezierBodyProfile.Archetype.COMPACT,
	"suv": BezierBodyProfile.Archetype.SUV,
	"suv_family": BezierBodyProfile.Archetype.PICKUP,
	"sports": BezierBodyProfile.Archetype.COUPE,
	"aston_gt": BezierBodyProfile.Archetype.COUPE,
	"super_exotic": BezierBodyProfile.Archetype.COUPE,
	"truck": BezierBodyProfile.Archetype.TRUCK,
	"tow": BezierBodyProfile.Archetype.TRUCK,
	"trailer": BezierBodyProfile.Archetype.TRACTOR,
	"van_cargo": BezierBodyProfile.Archetype.VAN,
}
## Cabina (ancho, alto, largo) de los camiones: detrás va la carga.
const CABS := {
	"truck": Vector3(2.2, 2.45, 2.5), "tow": Vector3(2.2, 2.45, 2.5),
	"trailer": Vector3(2.44, 2.95, 4.4),
}
const GRAVITY := 9.8


## Construye durante la carga del mundo todas las mallas que usará el juego y
## devuelve cuántas siluetas distintas quedaron listas.
static func prewarm() -> int:
	var ready := {}
	var factory: Script = load(FACTORY)
	var specs: Array = FleetSpecs.all()
	for model: String in ARCHETYPES:
		specs.append(spec_for(factory.call(&"_profile_for", model), model))
	for spec: Dictionary in specs:
		CurvedSkin.meshes(spec)
		ready[spec["archetype"]] = true
	return ready.size()


static func supports(model: String) -> bool:
	return ARCHETYPES.has(model)


static func attach(body: Node3D, profile: Dictionary, model: String, paint: Material) -> void:
	var shell := MeshInstance3D.new()
	shell.name = NODE_NAME
	body.add_child(shell)
	CurvedSkin.mount(body, shell, spec_for(profile, model), paint)
	(body.get_node(^"Chassis") as MeshInstance3D).visible = false


## Medidas visuales a partir del perfil físico. El suelo es el que deja la
## suspensión asentada: cada rueda carga un cuarto del peso.
static func spec_for(profile: Dictionary, model: String) -> Dictionary:
	var size: Vector3 = profile["size"]
	var radius: float = profile["wheel_radius"]
	var center: float = float(profile["wheel_y"]) - float(profile["rest"]) \
		+ GRAVITY / (4.0 * float(profile["stiffness"]))
	var spec := {
		"model": model, "archetype": int(ARCHETYPES.get(model, 0)),
		"body": Vector3(size.x, float(profile["height"]), size.z),
		"ground": center - radius, "radius": radius, "track": float(profile["track"]),
		"front_z": -float(profile.get("front_axle", profile["axle"])), "rear_z": float(profile["axle"]),
	}
	if CABS.has(model):
		spec["cab"] = CABS[model]
	return spec


## Pinta solo este coche, sea de la fábrica o de escena.
static func tint(vehicle: Node, material: Material) -> void:
	var chassis := vehicle.get_node_or_null(^"Chassis") as MeshInstance3D
	if chassis != null:
		chassis.material_override = material
	for path in CurvedSkin.SKINNED:
		var node := vehicle.get_node_or_null(path) as MeshInstance3D
		if node != null and node.mesh != null and node.mesh.get_surface_count() == 1:
			node.set_surface_override_material(0, material)
