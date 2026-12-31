extends Node
## Viste un vehículo que ya viene armado en su escena: rellena los nodos vacíos
## (BezierShell, FarBody, ShadowBody) y deja "Chassis" con la chapa curva. La meta
## "variant" del vehículo elige la versión ("tx": patrulla de Texas).

const CurvedSkin := preload("res://scripts/vehicles/visual/curved_skin.gd")
const FleetSpecs := preload("res://scripts/vehicles/visual/fleet_specs.gd")
const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")

@export var kind := "player"
@export var color := Color(0.13, 0.16, 0.22)
@export var paint_class := "sedan"


func _ready() -> void:
	var body := get_parent() as Node3D
	var variant := "%s_%s" % [kind, body.get_meta(&"variant", "")]
	var spec := FleetSpecs.of(variant if FleetSpecs.SPECS.has(variant) else kind)
	var paint := AutomotiveShader.paint({"color": color}, paint_class)
	CurvedSkin.mount(body, body.get_node(^"Chassis") as MeshInstance3D, spec, paint)
	for wheel in body.find_children("*", "VehicleWheel3D", false):
		CurvedSkin.mount_wheel(wheel as VehicleWheel3D, float(spec["radius"]))
